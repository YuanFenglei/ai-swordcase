extends Control
## One owned touch (or a real mouse), released on cancel, hide and focus loss.
var input_enabled := true
var direction := Vector2.ZERO
var held := false
var knob := Vector2.ZERO
var radius := 57.0
var touch_id := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(
		func():
			if not is_visible_in_tree():
				release()
	)


func _gui_input(event: InputEvent) -> void:
	if touch_id >= 0 or not input_enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		held = event.pressed
		_update_knob(event.position)
		accept_event()
	elif event is InputEventMouseMotion and held:
		_update_knob(event.position)
		accept_event()


func _input(event: InputEvent) -> void:
	if not input_enabled:
		release()
		return
	if event is InputEventScreenTouch:
		if event.index == touch_id and (not event.pressed or event.canceled):
			release()
			get_viewport().set_input_as_handled()
		elif (
			event.pressed
			and not event.canceled
			and touch_id < 0
			and not held
			and is_visible_in_tree()
			and get_global_rect().has_point(event.position)
		):
			touch_id = event.index
			held = true
			_update_knob(get_global_transform_with_canvas().affine_inverse() * event.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == touch_id:
		_update_knob(get_global_transform_with_canvas().affine_inverse() * event.position)
		get_viewport().set_input_as_handled()
	elif (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and not event.pressed
		and touch_id < 0
	):
		release()
	elif event is InputEventMouseMotion and held and touch_id < 0:
		_update_knob(get_global_transform_with_canvas().affine_inverse() * event.position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		release()


func release() -> void:
	touch_id = -1
	held = false
	direction = Vector2.ZERO
	knob = Vector2.ZERO
	queue_redraw()


func _update_knob(point: Vector2) -> void:
	knob = (point - size / 2.0).limit_length(radius) if held else Vector2.ZERO
	direction = knob / radius
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	draw_circle(center, radius + 8, Color("#172b3e"))
	draw_arc(center, radius + 8, 0, TAU, 48, Color("#49677c"), 2)
	draw_line(
		center - Vector2(radius - 12, 0), center + Vector2(radius - 12, 0), Color("#31495d"), 2
	)
	draw_line(
		center - Vector2(0, radius - 12), center + Vector2(0, radius - 12), Color("#31495d"), 2
	)
	draw_circle(center + knob, 24, Color("#99d4ce"))
	draw_circle(center + knob - Vector2(4, 5), 12, Color("#c4f2dc"))
