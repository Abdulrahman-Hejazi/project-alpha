extends StaticBody2D
class_name Crystal
## A crystal switch: unmaking it doesn't break it, it flips it. Lit or dark, it
## drives its gates the way a plate does (`Gate` asks every source `is_active()`).
##
## The beam finds it because it has `disintegrate()`, and so does a parried shot
## (`Projectile` deals `PARRIED_BREAK` to anything with it). Either one charges
## it; at `CHARGE` it flips. A held beam flips it **once**: after a flip it
## ignores hits until the beam has been off it for `REARM` seconds, so holding
## the button can't strobe a gate. An ordinary cannon shot does nothing - only
## the beam and a parried shot carry the energy.
##
## It is solid terrain (layer 1): a block, a shot or the player stops at it, and
## the beam stops at the first thing in line, so a block in front of a crystal
## shields it.
##
## `invert`: the crystal's gates follow "dark" instead of "lit" - a gate that
## stands open until the crystal is lit, which is how a level makes a crystal
## you must *not* hit. `once` makes the first flip final.
##
## Placeholder art, drawn in code (LEVEL_PLAN.md §10 lists it).

const CHARGE := 30.0
const REARM := 0.3
const COLOUR_DARK := Color(0.33, 0.27, 0.5)
const COLOUR_LIT := Color(0.75, 0.55, 1.0)
const COLOUR_EDGE := Color(0.95, 0.9, 1.0)

var invert := false
var lit := false
## `once`: it flips the first time and never again - a mistake that sticks.
var once := false
## The gates it drives, filled in by the level; used only to draw their marks.
var gates: Array[Node] = []

var _charge := 0.0
var _quiet := 0.0
var _armed := true
var _flipped := false


func _ready() -> void:
	add_to_group("crystal")
	collision_layer = 1
	collision_mask = 0
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(12, 14)
	col.shape = shape
	add_child(col)


func _physics_process(delta: float) -> void:
	_quiet += delta
	if _quiet >= REARM:
		_armed = true
		_charge = 0.0


func disintegrate(amount: float) -> void:
	_quiet = 0.0
	if not _armed or (once and _flipped):
		return
	_charge += amount
	if _charge >= CHARGE:
		lit = not lit
		_flipped = true
		_armed = false
		_charge = 0.0
		queue_redraw()


## For gates: whether this crystal is holding them open.
func is_active() -> bool:
	return lit != invert


func _draw() -> void:
	# Origin is the cell centre: a cut gem on a dark socket.
	var c := COLOUR_LIT if lit else COLOUR_DARK
	draw_rect(Rect2(-6, 5, 12, 3), Color(0.15, 0.13, 0.2))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, -7), Vector2(5, -2), Vector2(4, 5), Vector2(-4, 5), Vector2(-5, -2)]), c)
	draw_line(Vector2(0, -7), Vector2(0, 5), COLOUR_EDGE if lit else c.lightened(0.25), 1.0)
	if lit:
		draw_rect(Rect2(-1, -4, 2, 2), COLOUR_EDGE)
	# The pips of the gates it drives, above the gem (see `Gate.mark`).
	var y := -11.0
	for g in gates:
		if is_instance_valid(g) and g.mark > 0:
			Gate.draw_mark(self, Vector2(0, y), g.mark)
			y -= 6.0
