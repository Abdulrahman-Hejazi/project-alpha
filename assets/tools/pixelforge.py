#!/usr/bin/env python3
"""
pixelforge.py - procedural pixel art generator for project-alpha (Alchemist RPG POC).

Everything here is deterministic: re-running regenerates byte-identical art.
Style rules enforced throughout:
  * fixed 40-colour palette (see PAL below), no anti-aliasing, no alpha blending
  * hard 1px ink outlines on every readable silhouette
  * 16px tile grid, 24x24 character canvas (1.5 tiles tall); the player alone is 32x32
  * characters are built from a paper-doll rig (head/torso/arms/legs) so poses
    stay consistent across the cast and new frames are cheap to add

Run:  python assets/tools/pixelforge.py

Files listed in assets/handmade.txt (hand-made / Blender art) are skipped, never
overwritten. Bring such art in with assets/tools/import_art.py.
"""

import math
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # assets/


# ---------------------------------------------------------------- palette ---

PAL_HEX = {
    # neutrals / structure
    "void":     "0d0a14",
    "ink":      "1b1526",
    "stone_d":  "2e2a3d",
    "stone_m":  "494465",
    "stone_l":  "6d6a8c",
    "stone_h":  "9a97b8",
    "bone":     "d9d5e8",
    "white":    "f4f2fb",
    # skin
    "skin_sh":  "96593a",
    "skin":     "d19267",
    "skin_hi":  "f0bf9a",
    # player coat (indigo)
    "coat_sh":  "22254d",
    "coat":     "333770",
    "coat_hi":  "4a4f9c",
    # create / alchemy gold
    "gold_sh":  "b06e1c",
    "gold":     "f5b43c",
    "gold_hi":  "ffe9a3",
    # disintegrate / arcane cyan
    "cyan_sh":  "1f7f9e",
    "cyan":     "5ee0e6",
    "cyan_hi":  "d6fbff",
    # fire / blood / melee human
    "red_sh":   "8c2b28",
    "red":      "d94f3d",
    "red_hi":   "ff9a6e",
    # gunner olive
    "olive_sh": "3f5426",
    "olive":    "6d8a3f",
    "olive_hi": "a8bf6a",
    # mage purple
    "pur_sh":   "4a2a73",
    "pur":      "7a4bab",
    "pur_hi":   "b07fd6",
    # earth / wood
    "brown_sh": "573418",
    "brown":    "8a5a2a",
    "brown_hi": "c08a4a",
    # wind
    "wind_sh":  "3f8a63",
    "wind":     "6bbf8a",
    "wind_hi":  "b9f0c8",
    # hair
    "hair_sh":  "3a3550",
    "hair":     "5d5878",
    "hair_hi":  "cfc9e0",
}


def rgba(name):
    h = PAL_HEX[name]
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


P = {k: rgba(k) for k in PAL_HEX}


# ------------------------------------------------------------- primitives ---

def new(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def px(im, x, y, c):
    if c is None:
        return
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((int(x), int(y)), c)


def get(im, x, y):
    if 0 <= x < im.width and 0 <= y < im.height:
        return im.getpixel((int(x), int(y)))
    return (0, 0, 0, 0)


def blit(dst, src, x, y):
    """Alpha-composite src onto dst at (x, y); tolerates out-of-bounds."""
    layer = new(dst.width, dst.height)
    layer.paste(src, (int(x), int(y)))
    dst.alpha_composite(layer)


def rect(im, x, y, w, h, c):
    for j in range(h):
        for i in range(w):
            px(im, x + i, y + j, c)


def hline(im, x, y, w, c):
    rect(im, x, y, w, 1, c)


def vline(im, x, y, h, c):
    rect(im, x, y, 1, h, c)


def disc(im, cx, cy, r, c):
    rr = r * r + r * 0.4
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            if (x - cx) ** 2 + (y - cy) ** 2 <= rr:
                px(im, x, y, c)


def ring(im, cx, cy, r, c, thickness=1.0):
    for y in range(int(cy - r) - 2, int(cy + r) + 3):
        for x in range(int(cx - r) - 2, int(cx + r) + 3):
            d = math.hypot(x - cx, y - cy)
            if r - thickness <= d <= r:
                px(im, x, y, c)


def line(im, x0, y0, x1, y1, c, thick=1):
    """Bresenham with a square brush (thick x thick)."""
    x0, y0, x1, y1 = int(x0), int(y0), int(x1), int(y1)
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    off = thick // 2
    while True:
        for j in range(thick):
            for i in range(thick):
                px(im, x0 + i - off, y0 + j - off, c)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def outline(im, c=None, diagonal=False):
    """Wrap every opaque cluster in a 1px outline. Returns a new image."""
    c = c or P["ink"]
    out = new(im.width, im.height)
    n4 = [(-1, 0), (1, 0), (0, -1), (0, 1)]
    n8 = n4 + [(-1, -1), (1, -1), (-1, 1), (1, 1)]
    neigh = n8 if diagonal else n4
    for y in range(im.height):
        for x in range(im.width):
            if get(im, x, y)[3] != 0:
                continue
            if any(get(im, x + dx, y + dy)[3] != 0 for dx, dy in neigh):
                px(out, x, y, c)
    out.alpha_composite(im)
    return out


def recolor(im, mapping):
    """Swap exact colours; mapping is {from_rgba: to_rgba}."""
    out = im.copy()
    w, h = out.size
    pxls = out.load()
    for y in range(h):
        for x in range(w):
            cur = pxls[x, y]
            if cur in mapping:
                pxls[x, y] = mapping[cur]
    return out


def strip(frames, fw, fh):
    """Horizontal sprite strip - the layout Godot's SpriteFrames importer likes."""
    sheet = new(fw * len(frames), fh)
    for i, f in enumerate(frames):
        blit(sheet, f, i * fw, 0)
    return sheet


def grid_art(rows, slots):
    """Text grid -> image. '.' is transparent, any other char indexes `slots`."""
    h = len(rows)
    w = max(len(r) for r in rows)
    im = new(w, h)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            px(im, x, y, slots.get(ch))
    return im


# Hand-made art (e.g. Blender exports brought in by tools/import_art.py) is listed
# in assets/handmade.txt, one assets/-relative path per line, '#' for comments.
# Listed files are never overwritten here; everything else is still generated,
# so placeholders keep existing for art that is not drawn yet.
MANIFEST = os.path.join(ROOT, "handmade.txt")


def manifest_key(entry):
    """Normalise a manifest line or path to the form 'sprites/player/x.png'."""
    entry = entry.strip().replace("\\", "/")
    for prefix in ("res://assets/", "res://", "assets/"):
        if entry.startswith(prefix):
            entry = entry[len(prefix):]
            break
    return entry.lstrip("./").lower()


def load_manifest(path=MANIFEST):
    keys = set()
    if os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.split("#", 1)[0].strip()
                if line:
                    keys.add(manifest_key(line))
    return keys


HANDMADE = load_manifest()
SKIPPED = []


def save(im, *parts):
    path = os.path.join(ROOT, *parts)
    rel = os.path.relpath(path, ROOT)
    if manifest_key(rel) in HANDMADE:
        SKIPPED.append(rel)
        print("  %-52s SKIPPED (hand-made, see handmade.txt)" % rel)
        return path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)
    print("  %-52s %dx%d" % (rel, im.width, im.height))
    return path


# ------------------------------------------------------------ character rig ---
#
# 24x24 canvas, character faces RIGHT. Flip horizontally in-engine for left.
# Body part anchors (canvas-space top-left):
#     head (8, 0)   torso (8, 7)   back arm (6, 8)   front arm (14, 8)
#     back leg (8, 16)   front leg (12, 16)
# Shoulder pivot for the aim-arm overlay is (16, 11).

CHAR_W = CHAR_H = 24
SHOULDER = (16, 11)

# The player is drawn on a larger 32x32 canvas so the real art can carry more
# detail than the enemies. The placeholder is the 24px rig scaled up by 4/3 with
# nearest-neighbour *before* outlining, so the outline stays 1px.
# PLAYER_SHOULDER is the pixel the aim arm pivots on in the 32x32 frame (set by
# the Blender arm design, lower and further back than the rig's own shoulder).
# It has to agree with SHOULDER in scripts/player.gd, which stores it relative
# to the feet origin (16, 32) as (2, -15); facing left the flipped body puts it
# on pixel 31 - 18 = 13, i.e. x = -3 (SHOULDER_LEFT_X).
# The gameplay hitbox is unchanged (10x20) - only the art got bigger.
PLAYER_W = PLAYER_H = 32
PLAYER_SHOULDER = (18, 17)

HEAD_HAIR = [
    "..kkkk..",
    ".khhhhk.",
    "khhhhhhk",
    "khhhssak",
    "khhsseak",
    ".ksssak.",
    "..kssk..",
    "...kk...",
]

HEAD_HOOD = [
    "..kkkk..",
    ".khhhhk.",
    "khhhhhhk",
    "khhhhhhk",
    "khhhsssk",
    ".khsseak",
    "..khssk.",
    "...kkk..",
]

HEAD_HELM = [
    "..kkkk..",
    ".khhhhk.",
    "khhhhhhk",
    "kkkkkkkk",
    "khhsseak",
    ".ksssak.",
    "..kssk..",
    "...kk...",
]

TORSO = [
    "..kaak..",
    ".kaaaak.",
    "kaaacaak",
    "kaaacaak",
    "kaabcaak",
    "kabbcabk",
    "kabbbabk",
    ".kbbbbk.",
    ".kbbbbk.",
    "..kkkk..",
]

ARM_DOWN = [
    "kak",
    "kak",
    "kak",
    "kbk",
    "kbk",
    "kbk",
    "kgk",
    ".k.",
]

LEG = [
    "kppk",
    "kppk",
    "kppk",
    "kppk",
    "kqqk",
    "kqqk",
    "kvvk",
    "kkkk",
]


def slots(skin, cloth, cloth_sh, accent, hair, pants, pants_sh, boot, glove):
    return {
        "k": P["ink"],
        "s": P[skin],
        "a": P[cloth],
        "b": P[cloth_sh],
        "c": P[accent],
        "h": P[hair],
        "e": P["ink"],
        "p": P[pants],
        "q": P[pants_sh],
        "v": P[boot],
        "g": P[glove],
    }


# Each cast member is a slot map + a head shape.
CAST = {
    "player": dict(
        head=HEAD_HAIR,
        sl=slots("skin", "coat_hi", "coat", "gold", "hair_hi",
                 "coat", "coat_sh", "stone_d", "gold"),
        front_glove="cyan",   # right hand = disintegrate
        back_glove="gold",    # left hand  = create
    ),
    "human_melee": dict(
        head=HEAD_HAIR,
        sl=slots("skin", "red", "red_sh", "bone", "brown_sh",
                 "stone_m", "stone_d", "ink", "brown"),
        front_glove="brown", back_glove="brown",
    ),
    "human_ranged": dict(
        head=HEAD_HELM,
        sl=slots("skin", "olive", "olive_sh", "stone_h", "stone_d",
                 "stone_m", "stone_d", "ink", "stone_d"),
        front_glove="stone_d", back_glove="stone_d",
    ),
    "mage_fire": dict(
        head=HEAD_HOOD,
        sl=slots("skin_hi", "pur", "pur_sh", "red", "pur",
                 "pur_sh", "ink", "ink", "red"),
        front_glove="red", back_glove="red",
    ),
}

# Elemental mages are palette swaps of the fire mage.
ELEMENT_SWAP = {
    "water": {P["red"]: P["cyan"], P["red_sh"]: P["cyan_sh"], P["red_hi"]: P["cyan_hi"]},
    "earth": {P["red"]: P["brown_hi"], P["red_sh"]: P["brown"], P["red_hi"]: P["bone"]},
    "wind":  {P["red"]: P["wind"], P["red_sh"]: P["wind_sh"], P["red_hi"]: P["wind_hi"]},
}


def build_parts(spec):
    sl = dict(spec["sl"])
    head = grid_art(spec["head"], sl)
    torso = grid_art(TORSO, sl)
    leg = grid_art(LEG, sl)
    front = grid_art(ARM_DOWN, dict(sl, g=P[spec["front_glove"]]))
    back_sl = dict(sl, g=P[spec["back_glove"]])
    # the far arm sits in shadow: cloth reads one step darker
    back_sl["a"] = sl["b"]
    back = grid_art(ARM_DOWN, back_sl)
    return dict(head=head, torso=torso, leg=leg, fa=front, ba=back)


def pose(parts, off=None):
    """Compose one 24x24 frame. `off` maps part name -> (dx, dy)."""
    off = off or {}
    im = new(CHAR_W, CHAR_H)

    def o(name):
        return off.get(name, (0, 0))

    # painter's order: far limbs, body, near limbs
    d = o("ba"); blit(im, parts["ba"], 6 + d[0], 8 + d[1])
    d = o("bl"); blit(im, parts["leg"], 8 + d[0], 16 + d[1])
    d = o("fl"); blit(im, parts["leg"], 12 + d[0], 16 + d[1])
    d = o("torso"); blit(im, parts["torso"], 8 + d[0], 7 + d[1])
    d = o("head"); blit(im, parts["head"], 8 + d[0], 0 + d[1])
    fx, fy = parts.get("fa_at", (14, 8))
    d = o("fa"); blit(im, parts["fa"], fx + d[0], fy + d[1])
    return im


# Shared animation poses. dy on the whole upper body sells weight shift.
def up(dy, **extra):
    o = {"head": (0, dy), "torso": (0, dy), "ba": (0, dy), "fa": (0, dy)}
    o.update(extra)
    return o


ANIM = {
    "idle": [
        up(0),
        up(0),
        up(1),
        up(1),
    ],
    "run": [
        up(-1, bl=(-3, 1), fl=(3, 0), ba=(2, -1), fa=(-2, -1)),
        up(0, bl=(-1, 0), fl=(1, 0), ba=(1, 0), fa=(-1, 0)),
        up(-1, bl=(3, 0), fl=(-3, 1), ba=(-2, -1), fa=(2, -1)),
        up(0, bl=(1, 0), fl=(-1, 0), ba=(-1, 0), fa=(1, 0)),
    ],
    "jump": [up(-1, bl=(1, -2), fl=(-1, -1), ba=(0, -2), fa=(0, -2))],
    "hurt": [up(1, head=(-1, 2), bl=(-2, 0), fl=(2, 0), ba=(-2, 1), fa=(2, 1))],
    "cast": [
        up(0, fa=(1, -1)),
        up(-1, fa=(2, -2)),
        up(0, fa=(1, -1)),
    ],
    # Guard: weight dropped a pixel, head tucked, front arm hauled back across
    # the chest and raised. Frame 0 is the braced hold and frame 1 breathes, so
    # a held block does not read as a freeze-frame. The parry flash is a
    # modulate in-engine, not a third frame - it has to fire on a 0.18s window
    # and a sheet cannot be trusted to land on the right frame that fast.
    "block": [
        up(1, head=(0, 1), fa=(-3, -1), ba=(-2, 0), bl=(-1, 0), fl=(1, 0)),
        up(1, head=(0, 1), fa=(-3, 0), ba=(-2, 0), bl=(-1, 0), fl=(1, 0)),
    ],
}


# The player's AimArm overlay is the front arm only while a hand is in use.
# At rest the body draws both arms; while aiming, player.gd swaps idle/run/jump
# to a one-armed `<name>_<anim>_aim.png`. Cast only plays while aiming, so its
# one sheet is one-armed. Hurt and block stay two-armed.
PLAYER_ONE_ARMED_ANIMS = ("cast",)
PLAYER_AIM_VARIANTS = ("idle", "run", "jump")


def character_sheets(name, spec, outdir, size=CHAR_W, one_armed=(), aim_variants=(),
                     cap_at=None):
    """Every ANIM strip for one cast member. `size` is the square frame edge:
    24 for enemies, PLAYER_W for the player, whose 24px rig is scaled up.
    Anims in `one_armed` are drawn without the near arm (just a shoulder cap);
    anims in `aim_variants` also get a one-armed `<anim>_aim` sheet."""
    parts = build_parts(spec)
    # one-armed: keep the top two rows of the near arm as a shoulder cap, so the
    # overlay arm has something to attach to and the coat is not cut open.
    # `cap_at` (frame-space pixel) moves the cap onto the aim arm's anchor.
    cap = parts["fa"].crop((0, 0, parts["fa"].width, 2))
    capped = dict(parts, fa=cap)
    if cap_at is not None:
        k = CHAR_W / float(size)  # frame space -> 24px rig space
        capped["fa_at"] = (round(cap_at[0] * k - cap.width / 2.0),
                           round(cap_at[1] * k - cap.height / 2.0))
    made = {}

    def sheet(poses, rig):
        frames = []
        for o in poses:
            im = pose(rig, o)
            if size != CHAR_W:
                im = im.resize((size, size), Image.NEAREST)
            frames.append(outline(im))
        return strip(frames, size, size)

    for anim, poses in ANIM.items():
        made[anim] = sheet(poses, capped if anim in one_armed else parts)
        save(made[anim], outdir, "%s_%s.png" % (name, anim))
        if anim in aim_variants:
            save(sheet(poses, capped), outdir, "%s_%s_aim.png" % (name, anim))
    return made


# ------------------------------------------------- 32-directional aim arms ---
#
# Aiming is handled as a separate arm sprite layered over the body, rather than
# baking the arms into every body frame. One 16x16 cell per direction, pivot
# dead centre (8, 8) -> place at the body's SHOULDER anchor.
#
# 32 directions, 11.25 degrees apart, counter-clockwise from east. The step is
# finer than the 16px cell obviously supports, but it does survive rasterising:
# at the 6px glove radius every one of the 32 frames lands a distinct
# elbow/glove pixel pair, so no two frames come out identical. Neighbouring
# frames differ by about a pixel, which is what makes the aim read as a sweep
# rather than as a snap.

AIM_DIRS = 32

AIM_W = AIM_H = 16
AIM_PIVOT = (8, 8)

# The player's arms match the 32px body: 4/3 the reach and thickness, in a 24x24
# cell pivoting on its centre (12, 12). Reach 7 is HAND_REACH in player.gd - the
# beam and the Create throw leave from where the glove is drawn.
PLAYER_AIM = dict(cell=24, reach=7.0, thick=4, glove_r=2.9, glow_r=1.6)


def aim_arm(sleeve, sleeve_sh, glove, glow,
            cell=AIM_W, reach=6.0, thick=3, glove_r=2.2, glow_r=1.2):
    """One AIM_DIRS-frame strip: an arm extended along each aim direction.
    Square `cell` px frames, pivot at the cell centre."""
    frames = []
    for i in range(AIM_DIRS):
        # negated angle: the sheet runs counter-clockwise while the engine's Y
        # axis points down, so frame i is i steps clockwise in image space.
        th = -i * (2.0 * math.pi / AIM_DIRS)
        im = new(cell, cell)
        cx = cy = cell // 2
        ux, uy = math.cos(th), math.sin(th)
        elbow = reach / 2.0
        ex, ey = cx + ux * reach, cy + uy * reach
        # upper arm reads darker, forearm lighter -> cheap sense of volume
        line(im, cx, cy, cx + ux * elbow, cy + uy * elbow, P[sleeve_sh], thick=thick)
        line(im, cx + ux * elbow, cy + uy * elbow, ex, ey, P[sleeve], thick=thick)
        disc(im, ex, ey, glove_r, P[glove])
        # charged palm: the alchemical circle sits in the hand
        disc(im, ex + ux, ey + uy, glow_r, P[glow])
        frames.append(outline(im))
    return strip(frames, cell, cell)


# ------------------------------------------------------------ created stuff ---

def stone_face(im, x, y, w, h, base, hi, sh, seed=0):
    """A block face with dither, bevel and deterministic speckle."""
    rect(im, x, y, w, h, P[base])
    for j in range(h):
        for i in range(w):
            if (i * 7 + j * 13 + seed) % 11 == 0:
                px(im, x + i, y + j, P[sh])
            elif (i * 5 + j * 3 + seed) % 17 == 0:
                px(im, x + i, y + j, P[hi])
    hline(im, x, y, w, P[hi])
    hline(im, x, y + h - 1, w, P[sh])
    vline(im, x, y, h, P[hi])
    vline(im, x + w - 1, y, h, P[sh])


def created_wall():
    """16x16 transmuted block - stone with gold alchemical seams."""
    im = new(16, 16)
    stone_face(im, 0, 0, 16, 16, "stone_m", "stone_l", "stone_d", seed=3)
    # seam cross + corner ticks mark it as player-made, not level geometry
    hline(im, 2, 7, 12, P["gold_sh"])
    hline(im, 2, 8, 12, P["gold"])
    vline(im, 7, 2, 12, P["gold_sh"])
    vline(im, 8, 2, 12, P["gold"])
    for cx, cy in ((3, 3), (12, 3), (3, 12), (12, 12)):
        px(im, cx, cy, P["gold_hi"])
    return outline(im)


def created_floor():
    """32x16 transmuted platform - same language, wider silhouette."""
    im = new(32, 16)
    stone_face(im, 0, 0, 32, 12, "stone_m", "stone_l", "stone_d", seed=7)
    hline(im, 1, 3, 30, P["gold_sh"])
    hline(im, 1, 4, 30, P["gold"])
    for i in range(2, 30, 6):
        vline(im, i, 5, 6, P["stone_d"])
        px(im, i, 2, P["gold_hi"])
    return outline(im)


def breakable_wall(stages=4):
    """16x16 x N: a wall tile cracking apart, frame 0 pristine.

    Keyed to health rather than played on a clock, so the player can read how
    much beam is left to spend before committing more. Built from the same
    stone_face() language as the level tileset so a breakable tile reads as part
    of the wall it sits in - the cracks are the only thing that says otherwise.
    """
    # Crack seeds, drawn cumulatively: stage N shows every crack up to N, so
    # damage only ever adds. Hand-placed rather than random, because a crack
    # that moves between frames reads as noise instead of as breakage.
    cracks = [
        [(8, 0), (8, 4), (7, 7)],
        [(7, 7), (4, 10), (3, 15)],
        [(7, 7), (11, 9), (13, 14)],
        [(0, 6), (4, 5), (7, 7)],
    ]
    frames = []
    for i in range(stages):
        im = new(16, 16)
        stone_face(im, 0, 0, 16, 16, "stone_m", "stone_l", "stone_d", seed=5)
        # a dull iron band marks it as the breakable kind at a glance
        hline(im, 0, 7, 16, P["brown_sh"])
        hline(im, 0, 8, 16, P["brown"])
        for c in range(i):
            pts = cracks[c % len(cracks)]
            for j in range(len(pts) - 1):
                x0, y0 = pts[j]
                x1, y1 = pts[j + 1]
                line(im, x0, y0, x1, y1, P["void"])
        if i >= stages - 1:
            # last stage: punch the corners out so it reads as about to go.
            # A transparent pixel, not P["void"] - px() ignores a None colour,
            # and a dark pixel would read as shadow rather than as a hole.
            for cx, cy in ((0, 0), (15, 0), (0, 15), (15, 15)):
                disc(im, cx, cy, 1.9, (0, 0, 0, 0))
        frames.append(im)
    return strip(frames, 16, 16)


def cannon():
    """24x16, 2 frames: idle, then recoiled. Drawn pointing RIGHT and flipped or
    rotated in-engine, same contract as every other directional sprite here.

    Built out of the stone/brown language rather than the gold one on purpose:
    gold is the player's Create colour, and a cannon is level furniture the
    player did not make. It is destructible, so it carries the stone body that
    the Disintegrate beam is already taught to eat."""
    frames = []
    for recoil in (0, 2):
        im = new(24, 16)
        # carriage: a squat wooden block the barrel sits on
        rect(im, 2, 10, 13, 5, P["brown"])
        hline(im, 2, 10, 13, P["brown_hi"])
        hline(im, 2, 14, 13, P["brown_sh"])
        for i in range(3, 15, 4):
            vline(im, i, 11, 3, P["brown_sh"])
        # barrel, shifted back on the recoil frame
        bx = 5 - recoil
        rect(im, bx, 4, 15, 7, P["stone_m"])
        hline(im, bx, 4, 15, P["stone_h"])
        hline(im, bx, 10, 15, P["stone_d"])
        # reinforcing bands
        for i in (bx + 3, bx + 9):
            vline(im, i, 4, 7, P["stone_l"])
        # muzzle ring and bore
        vline(im, bx + 14, 3, 9, P["stone_h"])
        rect(im, bx + 12, 6, 2, 3, P["void"])
        # breech glow: the charge sitting in the chamber reads as "armed"
        glow = "red_hi" if recoil else "red"
        disc(im, bx + 2, 7, 1.6, P[glow])
        frames.append(outline(im))
    return strip(frames, 24, 16)


def scale_post():
    """16x32 pedestal for the balance in level 5: a stone column with a brass
    pivot cap. Stone and brown rather than gold, for the same reason the cannon
    is - gold is the player's Create colour, and the scale is furniture they
    found rather than something they made."""
    im = new(16, 32)
    # splayed base, so a tall thin column does not read as floating
    rect(im, 2, 28, 12, 4, P["stone_m"])
    hline(im, 2, 28, 12, P["stone_l"])
    hline(im, 1, 31, 14, P["stone_d"])
    # shaft
    stone_face(im, 5, 6, 6, 23, "stone_m", "stone_l", "stone_d", seed=11)
    vline(im, 5, 6, 23, P["stone_l"])
    vline(im, 10, 6, 23, P["stone_d"])
    # collar and pivot cap - the one part that is not stone, so the eye lands on
    # the thing that actually moves
    rect(im, 3, 4, 10, 2, P["brown"])
    hline(im, 3, 4, 10, P["brown_hi"])
    disc(im, 7.5, 2.5, 2.6, P["brown_sh"])
    disc(im, 7.5, 2.5, 1.6, P["brown"])
    px(im, 7, 1, P["brown_hi"])
    return outline(im)


def scale_pan():
    """48x16 tray that hangs off the balance beam. An open box drawn in wood,
    because the player has to read at a glance that things go *in* it - a flat
    platform would read as terrain, and terrain is the one thing in this game
    that never moves.

    Three tiles wide and deep-sided for physical reasons rather than visual
    ones: the blocks that go in it stay loose bodies, so a narrow tray makes
    four of them a tower that topples, and a shallow one lets a block that rides
    up over another roll straight out."""
    im = new(48, 16)
    # floor
    rect(im, 1, 11, 46, 4, P["brown"])
    hline(im, 1, 11, 46, P["brown_hi"])
    hline(im, 1, 14, 46, P["brown_sh"])
    # sides, tall enough to keep a pile in
    for x in (1, 45):
        rect(im, x, 1, 2, 11, P["brown"])
        vline(im, x, 1, 11, P["brown_hi"])
    # iron bands where the hangers attach, and planking across the floor
    for x in (4, 43):
        vline(im, x, 11, 4, P["stone_l"])
    for x in range(10, 40, 8):
        vline(im, x, 12, 2, P["brown_sh"])
    px(im, 1, 0, P["stone_h"])
    px(im, 46, 0, P["stone_h"])
    return outline(im)


def scale_beam():
    """16x6 tileable segment for the balance's arm, drawn along the Line2D the
    scale builds between its two pans. A sprite would have to be rotated to an
    arbitrary angle, and this project does not rotate sprites - the beam, the
    one line in the game that is already drawn this way, is the precedent."""
    im = new(16, 6)
    hline(im, 0, 1, 16, P["brown_hi"])
    hline(im, 0, 2, 16, P["brown"])
    hline(im, 0, 3, 16, P["brown"])
    hline(im, 0, 4, 16, P["brown_sh"])
    for x in range(1, 16, 5):
        px(im, x, 2, P["stone_l"])
        px(im, x, 3, P["stone_d"])
    return im


def crate():
    """16x16 loose crate - the one block that never freezes. Wood, not stone:
    it has to read as an *object* beside terrain and created blocks at a
    glance, because it behaves like neither - it is pushed, stacked and falls.
    A plank face inside a dark frame, with a diagonal brace."""
    im = new(16, 16)
    rect(im, 0, 0, 16, 16, P["brown_sh"])
    rect(im, 2, 2, 12, 12, P["brown"])
    for y in (5, 9):
        hline(im, 2, y, 12, P["brown_sh"])
    for y in (2, 6, 10):
        hline(im, 2, y, 12, P["brown_hi"])
    line(im, 2, 13, 13, 2, P["brown_sh"], thick=2)
    hline(im, 0, 0, 16, P["brown_hi"])
    vline(im, 0, 0, 16, P["brown_hi"])
    for cx, cy in ((1, 1), (14, 1), (1, 14), (14, 14)):
        px(im, cx, cy, P["stone_l"])
    return outline(im)


def potion():
    """16x16, 4 frames of a slow bob. A pickup has to read as collectable from
    across a room, so it is the only red object that glows: enemies use red for
    threat, and the bob plus the highlight are what separate the two."""
    frames = []
    for i, dy in enumerate((0, -1, 0, 1)):
        im = new(16, 16)
        y = 4 + dy
        # flask body
        disc(im, 8, y + 6, 4.2, P["red_sh"])
        disc(im, 8, y + 6, 3.4, P["red"])
        disc(im, 7, y + 5, 1.4, P["red_hi"])
        # neck and cork
        rect(im, 7, y + 1, 3, 3, P["red_sh"])
        rect(im, 6, y - 1, 5, 2, P["brown"])
        hline(im, 6, y - 1, 5, P["brown_hi"])
        # liquid line, so it reads as a container rather than a ball
        hline(im, 5, y + 5, 7, P["red_hi"])
        # sparkle, offset per frame so the bob reads even against a flat wall
        px(im, 11 if i % 2 else 4, y + 3, P["white"])
        frames.append(outline(im))
    return strip(frames, 16, 16)


def create_form_anim():
    """4 frames: gold circle flashes, block materialises inside it."""
    block = created_wall()
    frames = []
    for i in range(4):
        im = new(16, 16)
        r = 7.5 - i * 0.9
        ring(im, 7.5, 7.5, r, P["gold_hi"] if i < 2 else P["gold"], 1.2)
        if i >= 1:
            # reveal the block from the middle outwards
            reveal = new(16, 16)
            cut = [1, 3, 5, 8][i]
            blit(reveal, block, 0, 0)
            for y in range(16):
                for x in range(16):
                    if abs(x - 7.5) > cut or abs(y - 7.5) > cut:
                        px(reveal, x, y, (0, 0, 0, 0))
            im.alpha_composite(reveal)
        frames.append(im)
    frames.append(block)
    return strip(frames, 16, 16)


def debris_anim():
    """4 frames of disintegration motes - what Create-blocks and enemies leave."""
    frames = []
    for i in range(4):
        im = new(16, 16)
        for k in range(7):
            ang = k * (math.tau / 7) + i * 0.3
            d = 1.5 + i * 2.0
            x = 8 + math.cos(ang) * d
            y = 8 + math.sin(ang) * d - i * 0.5
            c = P["cyan_hi"] if i < 2 else P["cyan_sh"]
            px(im, x, y, c)
            if i < 2:
                px(im, x + 1, y, P["cyan"])
        frames.append(im)
    return strip(frames, 16, 16)


# --------------------------------------------------------------- beam / fx ---

def beam_core():
    """16x8 tileable beam segment. Tile along X, stretch nothing."""
    im = new(16, 8)
    hline(im, 0, 2, 16, P["cyan_sh"])
    hline(im, 0, 3, 16, P["cyan"])
    hline(im, 0, 4, 16, P["cyan_hi"])
    hline(im, 0, 5, 16, P["cyan"])
    for x in range(0, 16, 4):
        px(im, x, 1, P["cyan_sh"])
        px(im, x + 2, 6, P["cyan_sh"])
        px(im, x, 4, P["white"])
    return im


def beam_muzzle():
    im = new(8, 8)
    disc(im, 3.5, 3.5, 3.2, P["cyan_sh"])
    disc(im, 3.5, 3.5, 2.2, P["cyan"])
    disc(im, 3.5, 3.5, 1.2, P["white"])
    return im


def beam_impact_anim():
    """4 frames of the hitscan terminus - a starburst, not a puff."""
    frames = []
    for i in range(4):
        im = new(16, 16)
        r = 2 + i * 1.6
        disc(im, 8, 8, max(1.0, 3.5 - i), P["white"] if i < 2 else P["cyan"])
        for k in range(8):
            ang = k * (math.tau / 8) + (0.4 if i % 2 else 0.0)
            line(im, 8, 8, 8 + math.cos(ang) * r, 8 + math.sin(ang) * r,
                 P["cyan_hi"] if i < 2 else P["cyan_sh"])
        frames.append(im)
    return strip(frames, 16, 16)


def transmute_circle_anim():
    """6 frames, 32x32 - the FMA-style circle that telegraphs Create."""
    frames = []
    for i in range(6):
        im = new(32, 32)
        cx = cy = 15.5
        grow = min(1.0, (i + 1) / 4.0)
        r = 13.5 * grow
        c_out = P["gold_hi"] if i < 3 else P["gold"]
        c_in = P["gold"] if i < 3 else P["gold_sh"]
        ring(im, cx, cy, r, c_out, 1.2)
        if i >= 1:
            ring(im, cx, cy, r * 0.72, c_in, 1.0)
        if i >= 2:
            # inscribed triangle
            pts = [(cx + math.cos(a) * r * 0.62, cy + math.sin(a) * r * 0.62)
                   for a in (-math.pi / 2, math.pi / 6, math.pi * 5 / 6)]
            for a in range(3):
                b = (a + 1) % 3
                line(im, pts[a][0], pts[a][1], pts[b][0], pts[b][1], c_out)
        if i >= 3:
            for k in range(6):
                ang = k * (math.tau / 6)
                px(im, cx + math.cos(ang) * r * 0.86, cy + math.sin(ang) * r * 0.86,
                   P["gold_hi"])
        frames.append(im)
    return strip(frames, 32, 32)


# ------------------------------------------------------------ projectiles ---

def bullet_anim():
    """8x8, 2 frames. Gunner rounds - fast, small, high contrast."""
    frames = []
    for i in range(2):
        im = new(8, 8)
        rect(im, 2, 3, 4, 2, P["bone"])
        px(im, 6, 3, P["white"])
        px(im, 6, 4, P["white"])
        rect(im, 0, 3 + (i % 2), 2, 1, P["stone_h"])
        frames.append(outline(im))
    return strip(frames, 8, 8)


def muzzle_flash_anim():
    frames = []
    for i in range(2):
        im = new(8, 8)
        r = 3.0 - i
        disc(im, 2, 4, r, P["gold"])
        disc(im, 2, 4, r - 1, P["gold_hi"])
        for k in (-1, 0, 1):
            px(im, 4 + i, 4 + k, P["gold_hi"])
        frames.append(im)
    return strip(frames, 8, 8)


def elemental_orb_anim():
    """16x16, 4 frames. Fire by default; recoloured per element."""
    frames = []
    for i in range(4):
        im = new(16, 16)
        wob = math.sin(i * math.tau / 4)
        disc(im, 8, 8, 4.4, P["red_sh"])
        disc(im, 8 - wob * 0.6, 8, 3.2, P["red"])
        disc(im, 7.5 - wob, 7.5, 1.8, P["red_hi"])
        px(im, 7, 7, P["white"])
        # trailing sparks
        for k in range(3):
            px(im, 2 + k, 8 + int(math.sin((i + k) * 1.4) * 2), P["red"])
        frames.append(outline(im))
    return strip(frames, 16, 16)


# ---------------------------------------------------------------- tileset ---
#
# 16 tiles in a 4x4 sheet, indexed by a 4-bit neighbour mask:
#   bit0 = solid above, bit1 = right, bit2 = below, bit3 = left
# Sheet position: col = idx % 4, row = idx // 4. Feed straight into a
# Godot TileSet with terrain bits set to match.

TILE = 16


def stone_tile(mask, base="stone_m", hi="stone_l", top="stone_h", dark="stone_d"):
    n, e, s, w = mask & 1, mask & 2, mask & 4, mask & 8
    im = new(TILE, TILE)
    rect(im, 0, 0, TILE, TILE, P[base])
    for y in range(TILE):
        for x in range(TILE):
            v = (x * 7 + y * 13 + mask * 3) % 13
            if v == 0:
                px(im, x, y, P[dark])
            elif v == 5:
                px(im, x, y, P[hi])
    # brick coursing keeps large fills from reading flat
    for y in range(3, TILE, 6):
        hline(im, 0, y, TILE, P[dark])
    for y in range(3, TILE, 12):
        vline(im, 5, y, 6, P[dark])
    for y in range(9, TILE, 12):
        vline(im, 11, y, min(6, TILE - y), P[dark])

    if not n:                       # exposed top: lit lip
        hline(im, 0, 0, TILE, P["ink"])
        hline(im, 0, 1, TILE, P[top])
        hline(im, 0, 2, TILE, P[hi])
    if not s:                       # exposed bottom: falls into shadow
        hline(im, 0, TILE - 1, TILE, P["ink"])
        hline(im, 0, TILE - 2, TILE, P[dark])
    if not w:
        vline(im, 0, 0, TILE, P["ink"])
        vline(im, 1, 0, TILE, P[hi])
    if not e:
        vline(im, TILE - 1, 0, TILE, P["ink"])
        vline(im, TILE - 2, 0, TILE, P[dark])
    if not n and not w:
        px(im, 1, 1, P["ink"])
    if not n and not e:
        px(im, TILE - 2, 1, P["ink"])
    return im


def tileset_sheet(**kw):
    sheet = new(TILE * 4, TILE * 4)
    for idx in range(16):
        blit(sheet, stone_tile(idx, **kw), (idx % 4) * TILE, (idx // 4) * TILE)
    return sheet


def bg_tile():
    """16x16 tileable back wall. Deliberately darker than every character colour:
    at stone_d it matched the humans' trouser shade exactly and their legs
    disappeared into the wall."""
    im = new(TILE, TILE)
    rect(im, 0, 0, TILE, TILE, P["ink"])
    for y in range(0, TILE, 8):
        hline(im, 0, y, TILE, P["void"])
    for y in range(0, TILE, 16):
        vline(im, 3, y, 8, P["void"])
        vline(im, 11, y + 8, 8, P["void"])
    for y in range(TILE):
        for x in range(TILE):
            if (x * 5 + y * 11) % 23 == 0:
                px(im, x, y, P["stone_d"])
    return im


# --------------------------------------------------------------------- ui ---

def hp_bar():
    """Two files' worth in one: 64x10 frame, plus a 60x4 fill to clip."""
    frame = new(64, 10)
    rect(frame, 0, 0, 64, 10, P["ink"])
    rect(frame, 1, 1, 62, 8, P["stone_d"])
    rect(frame, 2, 2, 60, 6, P["void"])
    hline(frame, 2, 2, 60, P["stone_d"])
    fill = new(60, 6)
    rect(fill, 0, 0, 60, 6, P["red_sh"])
    hline(fill, 0, 0, 60, P["red"])
    hline(fill, 0, 1, 60, P["red_hi"])
    hline(fill, 0, 2, 60, P["red"])
    return frame, fill


def ability_icon(kind):
    """16x16 HUD icons: Create (gold, building up) / Disintegrate (cyan, cutting down)."""
    im = new(16, 16)
    if kind == "create":
        ring(im, 7.5, 7.5, 6.5, P["gold_sh"], 1.2)
        ring(im, 7.5, 7.5, 5.2, P["gold"], 1.0)
        pts = [(7.5, 3.2), (11.6, 10.5), (3.4, 10.5)]
        for a in range(3):
            b = (a + 1) % 3
            line(im, pts[a][0], pts[a][1], pts[b][0], pts[b][1], P["gold_hi"])
        rect(im, 6, 7, 4, 3, P["stone_l"])
    else:
        ring(im, 7.5, 7.5, 6.5, P["cyan_sh"], 1.2)
        ring(im, 7.5, 7.5, 5.2, P["cyan"], 1.0)
        pts = [(7.5, 11.8), (11.6, 4.5), (3.4, 4.5)]
        for a in range(3):
            b = (a + 1) % 3
            line(im, pts[a][0], pts[a][1], pts[b][0], pts[b][1], P["cyan_hi"])
        line(im, 3.4, 4.5, 11.6, 11.0, P["white"])
    return outline(im)


def enemy_hp_bar():
    """A 18x5 frame and a 16x3 fill, sized to sit over a 24px-wide character.
    Kept separate from the player's 64px bar: at this size a border plus three
    rows of fill is all that stays legible."""
    frame = new(18, 5)
    rect(frame, 0, 0, 18, 5, P["ink"])
    rect(frame, 1, 1, 16, 3, P["void"])
    fill = new(16, 3)
    hline(fill, 0, 0, 16, P["red"])
    hline(fill, 0, 1, 16, P["red_hi"])
    hline(fill, 0, 2, 16, P["red_sh"])
    return frame, fill


def palette_swatch():
    names = list(PAL_HEX.keys())
    cols = 8
    rows = (len(names) + cols - 1) // cols
    im = new(cols * 8, rows * 8)
    for i, n in enumerate(names):
        rect(im, (i % cols) * 8, (i // cols) * 8, 8, 8, P[n])
    return im


def door_frames():
    """16x32, 2 frames: a sealed transmutation gate, then the same gate active.
    Gold because passage is a Create-side idea - the door is made, not unmade."""
    frames = []
    for state in range(2):
        im = new(16, 32)
        # stone jamb with an arched head
        rect(im, 0, 2, 16, 30, P["stone_m"])
        for y in range(2):
            rect(im, 2 - y * 2, y, 12 + y * 4, 1, P["stone_m"])
        stone_face(im, 1, 3, 14, 28, "stone_m", "stone_l", "stone_d", seed=5)
        # recessed panel
        inner = P["void"] if state == 0 else P["gold_sh"]
        rect(im, 3, 5, 10, 25, inner)
        vline(im, 3, 5, 25, P["stone_d"])
        hline(im, 3, 5, 10, P["stone_d"])
        # inscribed circle, lit when open
        c_ring = P["gold_sh"] if state == 0 else P["gold_hi"]
        ring(im, 7.5, 14, 4.2, c_ring, 1.1)
        pts = [(7.5, 10.4), (11.0, 16.4), (4.0, 16.4)]
        for a in range(3):
            b = (a + 1) % 3
            line(im, pts[a][0], pts[a][1], pts[b][0], pts[b][1], c_ring)
        if state == 1:
            disc(im, 7.5, 14, 2.0, P["gold"])
            disc(im, 7.5, 14, 1.0, P["gold_hi"])
            for y in range(18, 30):
                if (y % 3) != 0:
                    hline(im, 5, y, 6, P["gold"])
                    px(im, 7, y, P["gold_hi"])
        # threshold
        hline(im, 2, 30, 12, P["stone_d"])
        hline(im, 1, 31, 14, P["ink"])
        frames.append(outline(im))
    return strip(frames, 16, 32)



# ------------------------------------------------------------- pixel font ---
#
# A 5x7 bitmap face (plus one descender row) covering printable ASCII, emitted
# as a BMFont .fnt + page PNG so Godot imports it as a real Font resource.
# The menus used Godot's default vector font, which fights the pixel art at
# 480x270 - every label was resampled, this one never is.
#
# Each glyph is 8 rows of 5 columns. Rows 0-6 sit above the baseline, row 7 is
# the descender row (g j p q y, and the comma's tail). Glyphs are trimmed to
# their own ink on export, so the face is proportional rather than fixed-pitch.

GLYPH_H = 8
GLYPH_BASE = 7  # baseline sits directly below row 6

GLYPHS = {
    " ": ("     ",) * 8,
    "!": ("..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#..", "....."),
    '"': (".#.#.", ".#.#.", ".....", ".....", ".....", ".....", ".....", "....."),
    "#": (".#.#.", ".#.#.", "#####", ".#.#.", "#####", ".#.#.", ".#.#.", "....."),
    "$": ("..#..", ".####", "#.#..", ".###.", "..#.#", "####.", "..#..", "....."),
    "%": ("##...", "##..#", "...#.", "..#..", ".#...", "#..##", "...##", "....."),
    "&": (".##..", "#..#.", "#.#..", ".#...", "#.#.#", "#..#.", ".##.#", "....."),
    "'": ("..#..", "..#..", ".....", ".....", ".....", ".....", ".....", "....."),
    "(": ("...#.", "..#..", ".#...", ".#...", ".#...", "..#..", "...#.", "....."),
    ")": (".#...", "..#..", "...#.", "...#.", "...#.", "..#..", ".#...", "....."),
    "*": (".....", "#.#.#", ".###.", "#####", ".###.", "#.#.#", ".....", "....."),
    "+": (".....", "..#..", "..#..", "#####", "..#..", "..#..", ".....", "....."),
    ",": (".....", ".....", ".....", ".....", ".....", "..##.", "..##.", ".#..."),
    "-": (".....", ".....", ".....", ".###.", ".....", ".....", ".....", "....."),
    ".": (".....", ".....", ".....", ".....", ".....", "..##.", "..##.", "....."),
    "/": ("....#", "....#", "...#.", "..#..", ".#...", "#....", "#....", "....."),
    "0": (".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###.", "....."),
    "1": ("..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###.", "....."),
    "2": (".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####", "....."),
    "3": ("#####", "...#.", "..##.", "....#", "....#", "#...#", ".###.", "....."),
    "4": ("...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#.", "....."),
    "5": ("#####", "#....", "####.", "....#", "....#", "#...#", ".###.", "....."),
    "6": ("..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###.", "....."),
    "7": ("#####", "#...#", "....#", "...#.", "..#..", "..#..", "..#..", "....."),
    "8": (".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###.", "....."),
    "9": (".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##..", "....."),
    ":": (".....", ".....", "..#..", ".....", ".....", "..#..", ".....", "....."),
    ";": (".....", ".....", "..#..", ".....", ".....", "..#..", "..#..", ".#..."),
    "<": ("...#.", "..#..", ".#...", "#....", ".#...", "..#..", "...#.", "....."),
    "=": (".....", ".....", "#####", ".....", "#####", ".....", ".....", "....."),
    ">": (".#...", "..#..", "...#.", "....#", "...#.", "..#..", ".#...", "....."),
    "?": (".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#..", "....."),
    "@": (".###.", "#...#", "#.###", "#.#.#", "#.###", "#....", ".###.", "....."),
    "A": (".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#", "....."),
    "B": ("####.", "#...#", "#...#", "####.", "#...#", "#...#", "####.", "....."),
    "C": (".###.", "#...#", "#....", "#....", "#....", "#...#", ".###.", "....."),
    "D": ("####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####.", "....."),
    "E": ("#####", "#....", "#....", "####.", "#....", "#....", "#####", "....."),
    "F": ("#####", "#....", "#....", "####.", "#....", "#....", "#....", "....."),
    "G": (".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###.", "....."),
    "H": ("#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#", "....."),
    "I": (".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###.", "....."),
    "J": ("....#", "....#", "....#", "....#", "#...#", "#...#", ".###.", "....."),
    "K": ("#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#", "....."),
    "L": ("#....", "#....", "#....", "#....", "#....", "#....", "#####", "....."),
    "M": ("#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#", "....."),
    "N": ("#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#", "....."),
    "O": (".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###.", "....."),
    "P": ("####.", "#...#", "#...#", "####.", "#....", "#....", "#....", "....."),
    "Q": (".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#", "....."),
    "R": ("####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#", "....."),
    "S": (".###.", "#...#", "#....", ".###.", "....#", "#...#", ".###.", "....."),
    "T": ("#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#..", "....."),
    "U": ("#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###.", "....."),
    "V": ("#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#..", "....."),
    "W": ("#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#", "....."),
    "X": ("#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#", "....."),
    "Y": ("#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#..", "....."),
    "Z": ("#####", "....#", "...#.", "..#..", ".#...", "#....", "#####", "....."),
    "[": ("..##.", "..#..", "..#..", "..#..", "..#..", "..#..", "..##.", "....."),
    "\\": ("#....", "#....", ".#...", "..#..", "...#.", "....#", "....#", "....."),
    "]": (".##..", "..#..", "..#..", "..#..", "..#..", "..#..", ".##..", "....."),
    "^": ("..#..", ".#.#.", "#...#", ".....", ".....", ".....", ".....", "....."),
    "_": (".....", ".....", ".....", ".....", ".....", ".....", "#####", "....."),
    "`": (".#...", "..#..", ".....", ".....", ".....", ".....", ".....", "....."),
    "a": (".....", ".....", ".###.", "....#", ".####", "#...#", ".####", "....."),
    "b": ("#....", "#....", "####.", "#...#", "#...#", "#...#", "####.", "....."),
    "c": (".....", ".....", ".###.", "#....", "#....", "#...#", ".###.", "....."),
    "d": ("....#", "....#", ".####", "#...#", "#...#", "#...#", ".####", "....."),
    "e": (".....", ".....", ".###.", "#...#", "#####", "#....", ".###.", "....."),
    "f": ("..##.", ".#..#", ".#...", "###..", ".#...", ".#...", ".#...", "....."),
    "g": (".....", ".....", ".###.", "#...#", "#...#", ".####", "....#", ".###."),
    "h": ("#....", "#....", "####.", "#...#", "#...#", "#...#", "#...#", "....."),
    "i": ("..#..", ".....", ".##..", "..#..", "..#..", "..#..", ".###.", "....."),
    "j": ("...#.", ".....", "...#.", "...#.", "...#.", "...#.", "...#.", ".##.."),
    "k": ("#....", "#....", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "....."),
    "l": (".##..", "..#..", "..#..", "..#..", "..#..", "..#..", "..##.", "....."),
    "m": (".....", ".....", "##.#.", "#.#.#", "#.#.#", "#.#.#", "#.#.#", "....."),
    "n": (".....", ".....", "####.", "#...#", "#...#", "#...#", "#...#", "....."),
    "o": (".....", ".....", ".###.", "#...#", "#...#", "#...#", ".###.", "....."),
    "p": (".....", ".....", "####.", "#...#", "#...#", "####.", "#....", "#...."),
    "q": (".....", ".....", ".####", "#...#", "#...#", ".####", "....#", "....#"),
    "r": (".....", ".....", "#.##.", "##..#", "#....", "#....", "#....", "....."),
    "s": (".....", ".....", ".####", "#....", ".###.", "....#", "####.", "....."),
    "t": (".#...", ".#...", "###..", ".#...", ".#...", ".#..#", "..##.", "....."),
    "u": (".....", ".....", "#...#", "#...#", "#...#", "#...#", ".####", "....."),
    "v": (".....", ".....", "#...#", "#...#", "#...#", ".#.#.", "..#..", "....."),
    "w": (".....", ".....", "#...#", "#...#", "#.#.#", "#.#.#", ".#.#.", "....."),
    "x": (".....", ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "....."),
    "y": (".....", ".....", "#...#", "#...#", "#...#", ".####", "....#", ".###."),
    "z": (".....", ".....", "#####", "...#.", "..#..", ".#...", "#####", "....."),
    "{": ("...#.", "..#..", "..#..", ".#...", "..#..", "..#..", "...#.", "....."),
    "|": ("..#..", "..#..", "..#..", "..#..", "..#..", "..#..", "..#..", "....."),
    "}": (".#...", "..#..", "..#..", "...#.", "..#..", "..#..", ".#...", "....."),
    "~": (".....", ".....", ".#..#", "#.#.#", "#..#.", ".....", ".....", "....."),
}


def _glyph_ink(rows):
    """Trimmed ink columns of a glyph: (first column, width). (0, 0) if blank."""
    cols = [x for x in range(5) if any(r[x] == "#" for r in rows)]
    if not cols:
        return 0, 0
    return cols[0], cols[-1] - cols[0] + 1


def pixel_font(name="pixel_font"):
    """Render every glyph onto one page image; return (page, .fnt text)."""
    order = sorted(GLYPHS)
    per_row = 16
    cell_w, cell_h = 6, GLYPH_H
    page_w = per_row * cell_w
    page_h = ((len(order) + per_row - 1) // per_row) * cell_h
    page = new(page_w, page_h)

    chars = []
    for i, ch in enumerate(order):
        rows = GLYPHS[ch]
        cx = (i % per_row) * cell_w
        cy = (i // per_row) * cell_h
        x0, w = _glyph_ink(rows)
        for y, row in enumerate(rows):
            for x in range(5):
                if row[x] == "#":
                    px(page, cx + x - x0, cy + y, P["white"])
        # Space carries no ink, so it needs an advance of its own.
        advance = 3 if ch == " " else w + 1
        chars.append(
            "char id=%d x=%d y=%d width=%d height=%d xoffset=0 yoffset=0 "
            "xadvance=%d page=0 chnl=15"
            % (ord(ch), cx, cy, w, GLYPH_H if w else 0, advance)
        )

    fnt = [
        'info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 '
        "stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0" % (name, GLYPH_H),
        "common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0"
        % (GLYPH_H + 2, GLYPH_BASE, page_w, page_h),
        'page id=0 file="%s.png"' % name,
        "chars count=%d" % len(chars),
    ] + chars
    return page, "\n".join(fnt) + "\n"


def save_text(text, *parts):
    path = os.path.join(ROOT, *parts)
    rel = os.path.relpath(path, ROOT)
    if manifest_key(rel) in HANDMADE:
        SKIPPED.append(rel)
        print("  %-52s SKIPPED (hand-made, see handmade.txt)" % rel)
        return path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print("  %-52s %d bytes" % (os.path.relpath(path, ROOT), len(text)))
    return path


def energy_bar():
    """Create's transmute-energy gauge. Same 60x6 clip geometry as the HP fill so
    the two stack cleanly in the HUD, but gold - energy is a Create resource."""
    fill = new(60, 6)
    rect(fill, 0, 0, 60, 6, P["gold_sh"])
    hline(fill, 0, 0, 60, P["gold"])
    hline(fill, 0, 1, 60, P["gold_hi"])
    hline(fill, 0, 2, 60, P["gold"])
    return fill


# -------------------------------------------------------------------- main ---

def main():
    print("palette + ui")
    save(palette_swatch(), "palette.png")
    frame, fill = hp_bar()
    save(frame, "ui", "hp_bar_frame.png")
    save(fill, "ui", "hp_bar_fill.png")
    ef, efill = enemy_hp_bar()
    save(ef, "ui", "enemy_hp_frame.png")
    save(efill, "ui", "enemy_hp_fill.png")
    save(ability_icon("create"), "ui", "icon_create.png")
    save(ability_icon("disintegrate"), "ui", "icon_disintegrate.png")
    save(energy_bar(), "ui", "energy_bar_fill.png")

    print("pixel font")
    page, fnt = pixel_font()
    save(page, "ui", "pixel_font.png")
    save_text(fnt, "ui", "pixel_font.fnt")

    print("player")
    character_sheets("player", CAST["player"], "sprites/player", size=PLAYER_W,
                     one_armed=PLAYER_ONE_ARMED_ANIMS,
                     aim_variants=PLAYER_AIM_VARIANTS, cap_at=PLAYER_SHOULDER)
    save(aim_arm("coat_hi", "coat", "gold", "gold_hi", **PLAYER_AIM),
         "sprites", "player", "player_arm_create.png")
    save(aim_arm("coat_hi", "coat", "cyan", "cyan_hi", **PLAYER_AIM),
         "sprites", "player", "player_arm_disintegrate.png")

    print("enemies")
    for name in ("human_melee", "human_ranged"):
        character_sheets(name, CAST[name], "sprites/enemies")
    save(aim_arm("olive", "olive_sh", "stone_d", "stone_h"),
         "sprites", "enemies", "human_ranged_arm_aim.png")

    mage = character_sheets("mage_fire", CAST["mage_fire"], "sprites/enemies")
    mage_arm = aim_arm("pur", "pur_sh", "red", "red_hi")
    save(mage_arm, "sprites", "enemies", "mage_fire_arm_cast.png")
    for element, swap in ELEMENT_SWAP.items():
        for anim, sheet in mage.items():
            save(recolor(sheet, swap),
                 "sprites", "enemies", "mage_%s_%s.png" % (element, anim))
        save(recolor(mage_arm, swap),
             "sprites", "enemies", "mage_%s_arm_cast.png" % element)

    print("created objects (left hand)")
    save(created_wall(), "sprites", "objects", "created_wall.png")
    save(created_floor(), "sprites", "objects", "created_floor.png")
    save(create_form_anim(), "sprites", "objects", "created_form.png")
    save(transmute_circle_anim(), "sprites", "fx", "transmute_circle.png")
    save(door_frames(), "sprites", "objects", "door.png")

    print("level furniture")
    save(cannon(), "sprites", "objects", "cannon.png")
    save(breakable_wall(), "sprites", "objects", "breakable_wall.png")
    save(scale_post(), "sprites", "objects", "scale_post.png")
    save(scale_pan(), "sprites", "objects", "scale_pan.png")
    save(scale_beam(), "sprites", "objects", "scale_beam.png")
    save(potion(), "sprites", "objects", "potion.png")
    save(crate(), "sprites", "objects", "crate.png")

    print("disintegrate fx (right hand)")
    save(beam_core(), "sprites", "fx", "beam_core.png")
    save(beam_muzzle(), "sprites", "fx", "beam_muzzle.png")
    save(beam_impact_anim(), "sprites", "fx", "beam_impact.png")
    save(debris_anim(), "sprites", "fx", "debris.png")

    print("projectiles")
    save(bullet_anim(), "sprites", "projectiles", "bullet.png")
    save(muzzle_flash_anim(), "sprites", "projectiles", "muzzle_flash.png")
    orb = elemental_orb_anim()
    save(orb, "sprites", "projectiles", "orb_fire.png")
    for element, swap in ELEMENT_SWAP.items():
        save(recolor(orb, swap), "sprites", "projectiles", "orb_%s.png" % element)

    print("tiles")
    save(tileset_sheet(), "tiles", "tileset_stone.png")
    save(tileset_sheet(base="brown", hi="brown_hi", top="wind", dark="brown_sh"),
         "tiles", "tileset_earth.png")
    save(bg_tile(), "tiles", "bg_brick.png")

    print("preview")
    build_preview()

    if SKIPPED:
        print("\nkept %d hand-made file(s) listed in handmade.txt:" % len(SKIPPED))
        for rel in SKIPPED:
            print("  " + rel)
    missing = sorted(k for k in HANDMADE
                     if not os.path.exists(os.path.join(ROOT, k)))
    for k in missing:
        print("WARNING: handmade.txt lists %s but the file does not exist" % k)


PREVIEW_ROWS = [
    ("player idle / run / cast / block", ["sprites/player/player_idle.png",
                                          "sprites/player/player_run.png",
                                          "sprites/player/player_cast.png",
                                          "sprites/player/player_block.png"]),
    ("player one-armed aim sheets  idle / run / jump",
     ["sprites/player/player_idle_aim.png", "sprites/player/player_run_aim.png",
      "sprites/player/player_jump_aim.png"]),
    ("player aim arms  create // disintegrate",
     ["sprites/player/player_arm_create.png",
      "sprites/player/player_arm_disintegrate.png"]),
    ("humans  melee idle/run  ::  ranged idle/run",
     ["sprites/enemies/human_melee_idle.png",
      "sprites/enemies/human_melee_run.png",
      "sprites/enemies/human_ranged_idle.png",
      "sprites/enemies/human_ranged_run.png"]),
    ("elemental mages  fire / water / earth / wind",
     ["sprites/enemies/mage_fire_cast.png",
      "sprites/enemies/mage_water_cast.png",
      "sprites/enemies/mage_earth_cast.png",
      "sprites/enemies/mage_wind_cast.png"]),
    ("create: circle, forming block, wall, floor, door",
     ["sprites/objects/door.png",
      "sprites/fx/transmute_circle.png",
      "sprites/objects/created_form.png",
      "sprites/objects/created_wall.png",
      "sprites/objects/created_floor.png"]),
    ("level furniture: cannon, potion, breakable wall, crate",
     ["sprites/objects/cannon.png",
      "sprites/objects/potion.png",
      "sprites/objects/breakable_wall.png",
      "sprites/objects/crate.png"]),
    ("disintegrate: beam, muzzle, impact, debris",
     ["sprites/fx/beam_core.png", "sprites/fx/beam_muzzle.png",
      "sprites/fx/beam_impact.png", "sprites/fx/debris.png"]),
    ("projectiles + ui", ["sprites/projectiles/bullet.png",
                          "sprites/projectiles/muzzle_flash.png",
                          "sprites/projectiles/orb_fire.png",
                          "sprites/projectiles/orb_water.png",
                          "ui/icon_create.png", "ui/icon_disintegrate.png",
                          "ui/hp_bar_frame.png"]),
    ("tiles: stone 16-mask, earth 16-mask, bg",
     ["tiles/tileset_stone.png", "tiles/tileset_earth.png", "tiles/bg_brick.png"]),
    ("palette (40)", ["palette.png"]),
]


def build_preview(scale=4):
    from PIL import ImageDraw

    pad, gap, label_h = 12, 10, 14
    rows = []
    for title, paths in PREVIEW_ROWS:
        imgs = [Image.open(os.path.join(ROOT, p)).convert("RGBA") for p in paths]
        imgs = [i.resize((i.width * scale, i.height * scale), Image.NEAREST)
                for i in imgs]
        w = sum(i.width for i in imgs) + gap * (len(imgs) - 1)
        h = max(i.height for i in imgs)
        rows.append((title, imgs, w, h))

    width = max(r[2] for r in rows) + pad * 2
    height = sum(r[3] + label_h + gap for r in rows) + pad * 2

    canvas = Image.new("RGBA", (width, height), P["void"])
    draw = ImageDraw.Draw(canvas)
    y = pad
    for title, imgs, w, h in rows:
        draw.text((pad, y), title, fill=P["stone_h"])
        y += label_h
        x = pad
        for im in imgs:
            canvas.alpha_composite(im, (x, y + (h - im.height) // 2))
            x += im.width + gap
        y += h + gap
    save(canvas, "preview_all.png")


if __name__ == "__main__":
    main()
