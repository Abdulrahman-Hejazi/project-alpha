#!/usr/bin/env python3
"""
import_art.py - bring finished (Blender / hand-made) PNGs into project-alpha/assets.

Each PNG must be named exactly like the game file it replaces, e.g. an export
folder holding `player_idle.png` replaces `assets/sprites/player/player_idle.png`.
The destination is found by that file name; use --dest for a new file that has
no placeholder yet.

Every PNG is checked before anything is copied:
  * exact pixel size: the size of the file it replaces (or --size WxH)
  * RGBA mode
  * every opaque pixel is one of pixelforge's palette colours (PAL_HEX)
  * alpha is only 0 or 255 (no partial transparency)
If any file fails, nothing is copied and the reasons are printed.

Imported files are added to assets/handmade.txt, so pixelforge.py stops
overwriting them. The Godot .import sidecar is left alone; Godot re-imports
the changed PNG on its next start.

Usage (from project-alpha/):
  python assets/tools/import_art.py <folder-or-png> [...]           # import
  python assets/tools/import_art.py <folder-or-png> --dry-run       # check only
  python assets/tools/import_art.py new_thing.png --dest sprites/objects/new_thing.png --size 16x16
  python assets/tools/import_art.py --remove sprites/player/player_idle.png
      (un-registers a file; the next pixelforge run regenerates the placeholder)

Folders are searched non-recursively for *.png, e.g.
  ../blender/project-alpha/player-body/v001/   or   .../player-body/export/
"""

import argparse
import os
import shutil
import sys

from PIL import Image

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import pixelforge  # noqa: E402  (palette + manifest helpers; main() is not run)

ROOT = pixelforge.ROOT  # assets/
MANIFEST = pixelforge.MANIFEST
PALETTE = {pixelforge.rgba(k)[:3]: k for k in pixelforge.PAL_HEX}

MANIFEST_HEADER = """\
# Hand-made art: pixelforge.py will NOT overwrite the files listed here.
# One assets/-relative path per line; '#' starts a comment.
# Maintained by tools/import_art.py (add with an import, drop with --remove).
"""


def index_assets():
    """basename (lower-case) -> list of assets/-relative paths of existing PNGs."""
    idx = {}
    for dirpath, dirnames, files in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in ("tools", ".godot")]
        for f in files:
            if f.lower().endswith(".png") and f != "preview_all.png":
                rel = os.path.relpath(os.path.join(dirpath, f), ROOT).replace("\\", "/")
                idx.setdefault(f.lower(), []).append(rel)
    return idx


def parse_size(text):
    try:
        w, h = text.lower().split("x")
        return int(w), int(h)
    except ValueError:
        raise argparse.ArgumentTypeError("size must look like 128x32")


def check_png(src, size):
    """Return a list of problems (empty = OK)."""
    problems = []
    try:
        im = Image.open(src)
        im.load()
    except Exception as exc:  # unreadable / not a PNG
        return ["cannot open as an image (%s)" % exc]
    if im.format != "PNG":
        problems.append("is %s, not PNG" % im.format)
    if im.mode != "RGBA":
        problems.append("mode is %s, must be RGBA" % im.mode)
    if size and im.size != size:
        problems.append("size is %dx%d, must be %dx%d" % (im.size + size))
    rgba = im.convert("RGBA")
    partial, off = 0, {}
    first_partial = None
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, a = rgba.getpixel((x, y))
            if a == 0:
                continue
            if a != 255:
                partial += 1
                first_partial = first_partial or (x, y, a)
                continue
            if (r, g, b) not in PALETTE:
                key = "%02x%02x%02x" % (r, g, b)
                if key not in off:
                    off[key] = (x, y, 0)
                off[key] = off[key][:2] + (off[key][2] + 1,)
    if partial:
        x, y, a = first_partial
        problems.append("%d pixel(s) with partial alpha (first at %d,%d alpha %d); "
                        "alpha must be 0 or 255" % (partial, x, y, a))
    if off:
        shown = ", ".join("#%s x%d (first at %d,%d)" % (k, n, x, y)
                          for k, (x, y, n) in sorted(off.items(), key=lambda i: -i[1][2])[:6])
        more = "" if len(off) <= 6 else " and %d more" % (len(off) - 6)
        problems.append("%d colour(s) not in the palette: %s%s" % (len(off), shown, more))
    return problems


def read_manifest_lines():
    if not os.path.exists(MANIFEST):
        return MANIFEST_HEADER.splitlines()
    with open(MANIFEST, encoding="utf-8") as fh:
        return fh.read().splitlines()


def write_manifest_lines(lines):
    with open(MANIFEST, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines).rstrip("\n") + "\n")


def collect_sources(inputs):
    out = []
    for p in inputs:
        if os.path.isdir(p):
            out += sorted(os.path.join(p, f) for f in os.listdir(p)
                          if f.lower().endswith(".png"))
        elif os.path.isfile(p):
            out.append(p)
        else:
            sys.exit("not found: %s" % p)
    if not out:
        sys.exit("no PNG files found in: %s" % ", ".join(inputs))
    return out


def do_remove(paths, dry):
    lines = read_manifest_lines()
    keys = {pixelforge.manifest_key(p) for p in paths}
    kept = [l for l in lines
            if pixelforge.manifest_key(l.split("#", 1)[0]) not in keys
            or not l.split("#", 1)[0].strip()]
    gone = len(lines) - len(kept)
    print("%s %d entr%s from handmade.txt" % ("would remove" if dry else "removed",
                                              gone, "y" if gone == 1 else "ies"))
    if not dry:
        write_manifest_lines(kept)
        print("run pixelforge.py to regenerate the placeholder(s)")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("inputs", nargs="*", help="PNG files or folders of PNGs")
    ap.add_argument("--dry-run", "-n", action="store_true",
                    help="check and report, copy nothing")
    ap.add_argument("--dest", help="assets/-relative destination (single PNG only)")
    ap.add_argument("--size", type=parse_size,
                    help="required WxH; default is the size of the file being replaced")
    ap.add_argument("--remove", nargs="+", metavar="PATH",
                    help="drop paths from handmade.txt instead of importing")
    args = ap.parse_args()

    if args.remove:
        return do_remove(args.remove, args.dry_run)
    if not args.inputs:
        ap.error("give PNG files or folders to import (or --remove PATH)")

    sources = collect_sources(args.inputs)
    if args.dest and len(sources) != 1:
        ap.error("--dest works with exactly one PNG")

    idx = index_assets()
    plan, failed = [], 0
    for src in sources:
        name = os.path.basename(src)
        if args.dest:
            rel = pixelforge.manifest_key(args.dest)
        else:
            hits = idx.get(name.lower(), [])
            if len(hits) != 1:
                why = ("no file called %s under assets/; use --dest for a new asset" % name
                       if not hits else "ambiguous, matches %s; use --dest" % ", ".join(hits))
                print("FAIL  %s\n      %s" % (src, why))
                failed += 1
                continue
            rel = hits[0]
        dst = os.path.join(ROOT, rel)
        size = args.size
        if size is None and os.path.exists(dst):
            with Image.open(dst) as cur:
                size = cur.size
        if size is None:
            print("FAIL  %s\n      %s is new; give --size WxH" % (src, rel))
            failed += 1
            continue
        problems = check_png(src, size)
        if problems:
            print("FAIL  %s -> %s" % (src, rel))
            for p in problems:
                print("      " + p)
            failed += 1
        else:
            print("OK    %s -> %s (%dx%d)" % (src, rel, size[0], size[1]))
            plan.append((src, dst, rel))

    if failed:
        print("\n%d file(s) failed; nothing was copied." % failed)
        return 1
    if args.dry_run:
        print("\ndry run: %d file(s) would be imported; nothing was copied." % len(plan))
        return 0

    lines = read_manifest_lines()
    present = {pixelforge.manifest_key(l.split("#", 1)[0]) for l in lines
               if l.split("#", 1)[0].strip()}
    for src, dst, rel in plan:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)
        if pixelforge.manifest_key(rel) not in present:
            lines.append(rel)
            present.add(pixelforge.manifest_key(rel))
    write_manifest_lines(lines)
    print("\nimported %d file(s); handmade.txt updated. Godot re-imports them on next open."
          % len(plan))
    return 0


if __name__ == "__main__":
    sys.exit(main() or 0)
