extends Button
## A held radial selector. The host owns pause/resume; this control owns one gesture.
const Catalog = preload("res://通用组件/catalog.gd")
const COLOR_ORDER := ["red", "orange", "yellow", "green", "blue", "purple"]
signal opened
signal closed(color_id: String, committed: bool)
var color_id := "red":
	set(value):
		color_id = value if Catalog.COLORS.has(value) else "red"
		queue_redraw()
var available_colors: Array = COLOR_ORDER.duplicate():
	set(value):
		available_colors = value.duplicate()
		queue_redraw()
var touch_allowed: Callable
var is_open := false
var preview_color := ""
var touch_id := -3
var outer_radius := 112.0
var inner_radius := 35.0
var _start_point := Vector2.ZERO
var _moved := false
var _keyboard_index := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = false
	if size.x < 10 or size.y < 10:
		size = Vector2(105, 56)
	visibility_changed.connect(
		func():
			if not is_visible_in_tree():
				cancel()
	)
	queue_redraw()


func _can_open() -> bool:
	return (
		not disabled
		and is_visible_in_tree()
		and (not touch_allowed.is_valid() or touch_allowed.call())
	)


func wheel_center_global() -> Vector2:
	var transform := get_global_transform_with_canvas()
	var center := transform * Vector2(size.x * 0.5, -130)
	var viewport_rect := get_viewport_rect()
	var padding := outer_radius * maxf(transform.get_scale().x, transform.get_scale().y) + 8.0
	center.x = clampf(center.x, viewport_rect.position.x + padding, viewport_rect.end.x - padding)
	center.y = clampf(center.y, viewport_rect.position.y + padding, viewport_rect.end.y - padding)
	return center


func sector_point_global(id: String, distance: float = 77.0) -> Vector2:
	var index := COLOR_ORDER.find(id)
	if index < 0:
		return wheel_center_global()
	var local_direction := Vector2.from_angle(-PI / 2.0 + float(index) * TAU / 6.0) * distance
	return wheel_center_global() + get_global_transform_with_canvas().basis_xform(local_direction)


func selection_at(global_point: Vector2) -> String:
	var local_delta := get_global_transform_with_canvas().affine_inverse().basis_xform(
		global_point - wheel_center_global()
	)
	var distance := local_delta.length()
	if distance < inner_radius or distance > outer_radius:
		return ""
	var angle := fposmod(local_delta.angle() + PI / 2.0 + PI / 6.0, TAU)
	return COLOR_ORDER[int(floor(angle / (TAU / 6.0))) % 6]


func _button_contains(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(
		get_global_transform_with_canvas().affine_inverse() * point
	)


func _begin(owner: int, point: Vector2) -> void:
	if is_open or not _can_open():
		return
	touch_id = owner
	_start_point = point
	_moved = false
	preview_color = ""
	_keyboard_index = maxi(0, COLOR_ORDER.find(color_id))
	is_open = true
	queue_redraw()
	opened.emit()


func _preview(point: Vector2) -> void:
	if point.distance_to(_start_point) >= 8.0:
		_moved = true
	preview_color = selection_at(point) if _moved else ""
	queue_redraw()


func _finish(point: Vector2, canceled: bool = false) -> void:
	if not is_open:
		return
	var selected := selection_at(point) if _moved and not canceled else ""
	var committed := not selected.is_empty() and selected in available_colors
	if committed:
		color_id = selected
	is_open = false
	touch_id = -3
	preview_color = ""
	_moved = false
	queue_redraw()
	closed.emit(color_id, committed)


func open_keyboard() -> void:
	_begin(-2, get_global_rect().get_center())


func release_keyboard() -> void:
	if is_open and touch_id == -2:
		_finish(
			(
				sector_point_global(preview_color)
				if not preview_color.is_empty()
				else wheel_center_global()
			)
		)


func cancel() -> void:
	_finish(wheel_center_global(), true)


func release_touch() -> void:
	cancel()


func _input(event: InputEvent) -> void:
	if is_open:
		if not is_visible_in_tree() or disabled:
			cancel()
			return
		if (
			event is InputEventScreenTouch
			and event.index == touch_id
			and (not event.pressed or event.canceled)
		):
			_finish(event.position, event.canceled)
			get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag and event.index == touch_id:
			_preview(event.position)
			get_viewport().set_input_as_handled()
		elif (
			event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT
			and touch_id == -1
			and not event.pressed
		):
			_finish(event.position)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and touch_id in [-1, -2]:
			_preview(event.position)
			get_viewport().set_input_as_handled()
		elif (
			event is InputEventKey
			and touch_id == -2
			and event.physical_keycode == KEY_C
			and not event.pressed
		):
			# Finish the held gesture before GUI focus can consume the key release.
			release_keyboard()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and touch_id == -2 and event.pressed:
			if event.physical_keycode == KEY_ESCAPE:
				cancel()
				get_viewport().set_input_as_handled()
			elif event.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
				_keyboard_index = posmod(
					_keyboard_index + (-1 if event.physical_keycode in [KEY_LEFT, KEY_UP] else 1), 6
				)
				_moved = true
				preview_color = COLOR_ORDER[_keyboard_index]
				queue_redraw()
				get_viewport().set_input_as_handled()
		return
	if not _can_open():
		return
	if (
		event is InputEventScreenTouch
		and event.pressed
		and not event.canceled
		and _button_contains(event.position)
	):
		_begin(event.index, event.position)
		get_viewport().set_input_as_handled()
	elif (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and event.pressed
		and _button_contains(event.position)
	):
		_begin(-1, event.position)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		cancel()


func _draw() -> void:
	var button_rect := Rect2(Vector2.ZERO, size)
	draw_rect(button_rect, Color("213c4b"))
	draw_rect(button_rect.grow(-1), Color("9bbdb0"), false, 2.0)
	var font := get_theme_font("font")
	var label_text := text if not text.is_empty() else str(Catalog.COLOR_NAMES[color_id]) + " [C]"
	var label_size := 17
	var label_width := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	draw_string(
		font,
		Vector2((size.x - label_width) / 2.0, size.y / 2.0 + 6.0),
		label_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		label_size,
		Catalog.COLORS[color_id].lightened(0.2)
	)
	if not is_open:
		return
	var center := get_global_transform_with_canvas().affine_inverse() * wheel_center_global()
	draw_circle(center, outer_radius + 5.0, Color("142a3b"))
	for i in 6:
		var id: String = COLOR_ORDER[i]
		var angle := -PI / 2.0 + float(i) * TAU / 6.0
		var points := PackedVector2Array()
		for j in 15:
			points.append(
				center + Vector2.from_angle(angle - PI / 6.0 + float(j) * PI / 42.0) * outer_radius
			)
		for j in range(14, -1, -1):
			points.append(
				center + Vector2.from_angle(angle - PI / 6.0 + float(j) * PI / 42.0) * inner_radius
			)
		var unlocked: bool = id in available_colors
		var hue: Color = Catalog.COLORS[id].darkened(0.15) if unlocked else Color("43545c")
		draw_colored_polygon(points, hue)
		var border := PackedVector2Array(points)
		border.append(points[0])
		draw_polyline(border, Color("192e3a"), 3.0)
		if id == color_id:
			draw_arc(
				center,
				outer_radius - 6.0,
				angle - PI / 6.0 + 0.06,
				angle + PI / 6.0 - 0.06,
				14,
				Color("fff2c3"),
				3.0
			)
		if id == preview_color:
			draw_polyline(border, Color("f9f5d5"), 3.0)
		var label: String = (
			Catalog.COLOR_NAMES[id] if unlocked else str(Catalog.COLOR_NAMES[id]).left(1) + " 锁"
		)
		var at := center + Vector2.from_angle(angle) * 77.0
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(
			font,
			at + Vector2(-width / 2.0, 5),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			16,
			Color("112b3a") if unlocked else Color("c1c5bd")
		)
	draw_circle(center, inner_radius - 2.0, Color("142b3b"))
	var center_text := (
		"取消"
		if preview_color.is_empty()
		else (
			str(Catalog.COLOR_NAMES[preview_color]).left(1)
			if preview_color in available_colors
			else "未解锁"
		)
	)
	var center_width := font.get_string_size(center_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	draw_string(
		font,
		center + Vector2(-center_width / 2.0, 6),
		center_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		17,
		Color("f2efd3")
	)
