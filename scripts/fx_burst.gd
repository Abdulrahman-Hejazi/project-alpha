extends Sprite2D
## One-shot sprite-strip effect that frees itself when the strip runs out.

@export var fps := 20.0

var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	var f := int(_t * fps)
	if f >= hframes:
		queue_free()
	else:
		frame = f
