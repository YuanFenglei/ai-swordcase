extends "res://通用组件/touch_button.gd"


## Keep the existing gesture/cancel/scroll contract, replace the rectangular touch highlight.
func _draw() -> void:
	var held_inside := touch_id >= 0 and touch_inside and not disabled
	self_modulate = Color("d2e9dd") if held_inside else Color.WHITE
	if held_inside:
		draw_style_box(get_theme_stylebox("focus"), Rect2(Vector2.ZERO, size))
