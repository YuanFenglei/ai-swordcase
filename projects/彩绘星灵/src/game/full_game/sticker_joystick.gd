extends "res://通用组件/joystick.gd"
## Scene-origin movement; mouse and touch share the same gesture lifecycle.
const BASE := preload("res://full_game/art/ui/探索水彩/摇杆底环.png")
const KNOB := preload("res://full_game/art/ui/探索水彩/摇杆拨片.png")
var point_allowed: Callable
var _origin := Vector2.ZERO


func _ready() -> void:
	super._ready()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	get_viewport().size_changed.connect(release)


func _gui_input(event: InputEvent) -> void:
	if not point_allowed.is_valid():
		super._gui_input(event)


func _input(event: InputEvent) -> void:
	if not point_allowed.is_valid():
		super._input(event)
		return
	if not input_enabled or not is_visible_in_tree():
		release()
		return
	if event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag and held and event.index == touch_id:
		_drag_to(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if touch_id >= 0 or event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed:
			_begin(event.position, -1)
		elif held:
			release()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and held and touch_id < 0:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			release()
		else:
			_drag_to(event.position)


func _touch(event: InputEventScreenTouch) -> void:
	if held and event.index == touch_id:
		if not event.pressed or event.canceled:
			release()
		get_viewport().set_input_as_handled()
	elif event.pressed and not event.canceled:
		_begin(event.position, event.index)


func _begin(point: Vector2, pointer_id: int) -> void:
	if held or not point_allowed.call(point):
		return
	_origin = point
	touch_id = pointer_id
	held = true
	knob = Vector2.ZERO
	direction = Vector2.ZERO
	queue_redraw()
	get_viewport().set_input_as_handled()


func _drag_to(point: Vector2) -> void:
	# Crossing UI cancels this gesture; returning requires a fresh press.
	if not point_allowed.call(point):
		release()
	else:
		var inverse := get_global_transform_with_canvas().affine_inverse()
		knob = ((inverse * point) - (inverse * _origin)).limit_length(radius)
		direction = knob / radius
		queue_redraw()
	get_viewport().set_input_as_handled()


func _base_rect() -> Rect2:
	var center := size / 2.0
	if held and point_allowed.is_valid():
		center = get_global_transform_with_canvas().affine_inverse() * _origin
	var extent := Vector2.ONE * (radius + 8) * 2
	return Rect2(center - extent * 0.5, extent)


func _knob_rect(base: Rect2) -> Rect2:
	var extent := base.size * 0.44
	return Rect2(base.get_center() + knob - extent * 0.5, extent)


func artwork_rect() -> Rect2:
	var base := _base_rect()
	return get_global_transform() * base.merge(_knob_rect(base))


func _draw() -> void:
	var base := _base_rect()
	draw_texture_rect(BASE, base, false, Color(1, 1, 1, 0.51))
	draw_texture_rect(KNOB, _knob_rect(base), false, Color(1, 1, 1, 0.68))
