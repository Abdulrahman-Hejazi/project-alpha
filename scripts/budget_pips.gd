extends Control
class_name BudgetPips
## The level's Create budget as a row of pips: lit for each block left, hollow
## for each one spent. PLACEHOLDER ART - drawn in code until the designers draw
## a pip sprite (see LEVEL_PLAN.md, "Placeholder art").

const LIT := Color(0.961, 0.706, 0.235)
const SPENT := Color(0.302, 0.278, 0.4)
const EDGE := Color(0.106, 0.082, 0.149)
const STEP := 7.0

var budget := -1
var used := 0


func _draw() -> void:
	if budget < 0:
		return
	for i in budget:
		var r := Rect2(Vector2(i * STEP, 0), Vector2(5, 5))
		draw_rect(r.grow(1.0), EDGE)
		draw_rect(r, LIT if i < budget - used else SPENT)
