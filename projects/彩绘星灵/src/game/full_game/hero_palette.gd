extends Control
## Right-edge three-colour hero brush palette: red, yellow, blue strokes without text.
## Unlocked strokes match rostered starling colours; tapping a locked stroke shows a single-line hint.
signal color_selected(color: int)
signal locked_tapped(color: int, hint: String)
const HeroInk = preload("res://full_game/hero_ink.gd")
const SWATCH_COLORS: Array[Color] = [
	Color("ef696f"),
	Color("f4cf67"),
	Color("69bde7"),
]
const LOCKED_FILL := Color("8d9199", 0.82)
const LOCKED_OUTLINE := Color("434750", 0.85)
const UNSELECTED_OUTLINE := Color("2e2228", 0.78)
const SELECTED_OUTLINE := Color("fff8e8")
const PANEL_WIDTH := 88.0
const SLOT_COUNT := 3
const SLOT_GAP := 14.0
const NORMAL_WIDTH := 46.0
const NORMAL_HEIGHT := 34.0
const SELECTED_WIDTH := 66.0
const SELECTED_HEIGHT := 44.0
const HINT_DURATION := 1.8
var selected_color := -1
var unlocked: Array[bool] = [false, false, false]
var input_enabled := true
var _hint_label: Label
var _hint_timer := 0.0
var _hint_color := -1
var _active_touch := -1


func _init() -> void:
	name = "HeroPalette"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _ready() -> void:
	_hint_label = Label.new()
	_hint_label.name = "LockedHint"
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.add_theme_font_size_override("font_size", 16)
	_hint_label.add_theme_color_override("font_color", Color("fff7e6"))
	_hint_label.add_theme_color_override("font_outline_color", Color("261822"))
	_hint_label.add_theme_constant_override("outline_size", 5)
	_hint_label.hide()
	add_child(_hint_label)


func sync(state: Dictionary, enabled: bool) -> void:
	var next_selected := int(state.get("selected", -1))
	var raw_unlocked: Array = state.get("unlocked", [false, false, false])
	var next_unlocked: Array[bool] = [
		bool(raw_unlocked[0]) if raw_unlocked.size() > 0 else false,
		bool(raw_unlocked[1]) if raw_unlocked.size() > 1 else false,
		bool(raw_unlocked[2]) if raw_unlocked.size() > 2 else false,
	]
	input_enabled = enabled
	if next_selected != selected_color or next_unlocked != unlocked:
		selected_color = next_selected
		unlocked = next_unlocked
		queue_redraw()


func clear_hint() -> void:
	_hint_timer = 0.0
	_hint_color = -1
	if is_instance_valid(_hint_label):
		_hint_label.text = ""
		_hint_label.hide()


func hint_text() -> String:
	return _hint_label.text if is_instance_valid(_hint_label) and _hint_label.visible else ""


func layout_in(viewport_size: Vector2) -> void:
	var total_height := SELECTED_HEIGHT + NORMAL_HEIGHT * 2.0 + SLOT_GAP * 2.0 + 28.0
	size = Vector2(PANEL_WIDTH, total_height)
	position = Vector2(viewport_size.x - PANEL_WIDTH, (viewport_size.y - total_height) * 0.5)
	_position_hint()
	queue_redraw()


func swatch_local_rect(color: int) -> Rect2:
	var is_selected := color == selected_color and color >= 0 and color < unlocked.size() and unlocked[color]
	var w := SELECTED_WIDTH if is_selected else NORMAL_WIDTH
	var h := SELECTED_HEIGHT if is_selected else NORMAL_HEIGHT
	var step := (size.y - 24.0) / float(SLOT_COUNT)
	var center_y := 12.0 + step * (float(color) + 0.5)
	return Rect2(size.x - w, center_y - h * 0.5, w, h)


func swatch_touch_rect(color: int) -> Rect2:
	var local := swatch_local_rect(color)
	var pad := Vector2(12.0, 8.0) if (color == selected_color and unlocked[color]) else Vector2(6.0, 4.0)
	local = Rect2(local.position - pad, local.size + pad * 2.0)
	local.position.x = maxf(0.0, local.position.x)
	local.size.x = size.x - local.position.x
	return Rect2(global_position + local.position, local.size)


func point_hits(screen_point: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	for color in HeroInk.PALETTE_COLORS:
		if swatch_touch_rect(color).has_point(screen_point):
			return true
	return false


func hit_color(screen_point: Vector2) -> int:
	if not is_visible_in_tree():
		return -1
	for color in HeroInk.PALETTE_COLORS:
		if swatch_touch_rect(color).has_point(screen_point):
			return color
	return -1


func tap_color(color: int) -> Dictionary:
	if color not in HeroInk.PALETTE_COLORS:
		return {"ok": false, "hint": ""}
	if unlocked[color]:
		clear_hint()
		color_selected.emit(color)
		return {"ok": true, "color": color, "hint": ""}
	var hint := HeroInk.locked_hint(color)
	_show_hint(color, hint)
	locked_tapped.emit(color, hint)
	return {"ok": false, "color": selected_color, "hint": hint}


func _show_hint(color: int, text: String) -> void:
	if not is_instance_valid(_hint_label):
		return
	_hint_color = color
	_hint_timer = HINT_DURATION
	_hint_label.text = text
	_hint_label.modulate = Color.WHITE
	_hint_label.show()
	_position_hint()


func _position_hint() -> void:
	if not is_instance_valid(_hint_label) or not _hint_label.visible or _hint_color not in HeroInk.PALETTE_COLORS:
		return
	var rect := swatch_local_rect(_hint_color)
	var min_size := _hint_label.get_minimum_size()
	_hint_label.size = min_size
	_hint_label.position = Vector2(
		rect.position.x - min_size.x - 10.0,
		rect.get_center().y - min_size.y * 0.5
	)


func _process(delta: float) -> void:
	if _hint_timer <= 0.0 or not is_instance_valid(_hint_label):
		return
	_hint_timer = maxf(0.0, _hint_timer - delta)
	if _hint_timer <= 0.0:
		clear_hint()
		return
	var fade := clampf(_hint_timer / 0.35, 0.0, 1.0)
	_hint_label.modulate = Color(1.0, 1.0, 1.0, fade)


func _input(event: InputEvent) -> void:
	if not input_enabled or not is_visible_in_tree():
		_active_touch = -1
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			var color := hit_color(touch.position)
			if color >= 0:
				_active_touch = touch.index
				tap_color(color)
				get_viewport().set_input_as_handled()
		elif touch.index == _active_touch:
			_active_touch = -1
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			var color := hit_color(mouse.position)
			if color >= 0:
				tap_color(color)
				get_viewport().set_input_as_handled()


func _draw() -> void:
	for color in HeroInk.PALETTE_COLORS:
		var rect := swatch_local_rect(color)
		var is_unlocked := unlocked[color]
		var is_selected := is_unlocked and color == selected_color
		var fill := SWATCH_COLORS[color] if is_unlocked else LOCKED_FILL
		var outline := SELECTED_OUTLINE if is_selected else (UNSELECTED_OUTLINE if is_unlocked else LOCKED_OUTLINE)
		var border_width := 3.5 if is_selected else 1.8
		var poly := _brush_stroke_polygon(rect, color)
		draw_colored_polygon(poly, fill)
		if is_selected:
			var highlight := PackedVector2Array([
				Vector2(rect.position.x + rect.size.x * 0.28, rect.position.y + rect.size.y * 0.24),
				Vector2(rect.end.x - 2.0, rect.position.y + rect.size.y * 0.18),
				Vector2(rect.end.x - 2.0, rect.position.y + rect.size.y * 0.42),
				Vector2(rect.position.x + rect.size.x * 0.36, rect.position.y + rect.size.y * 0.36),
			])
			draw_colored_polygon(highlight, Color(1.0, 1.0, 1.0, 0.28))
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, outline, border_width, true)


func _brush_stroke_polygon(rect: Rect2, seed_index: int) -> PackedVector2Array:
	var left := rect.position.x
	var right := rect.end.x + 2.0
	var top := rect.position.y
	var bottom := rect.end.y
	var h := rect.size.y
	var w := rect.size.x
	var tip_shift := (seed_index - 1) * 2.0
	# Split-tip watercolour brush stroke anchored flush to the right screen edge.
	return PackedVector2Array([
		Vector2(right, top + h * 0.08),
		Vector2(left + w * 0.26, top + h * 0.05),
		Vector2(left + 2.0, top + h * 0.20 + tip_shift * 0.4),
		Vector2(left + w * 0.16, top + h * 0.36),
		Vector2(left, top + h * 0.50 + tip_shift * 0.5),
		Vector2(left + w * 0.15, top + h * 0.64),
		Vector2(left + 3.0, bottom - h * 0.18 + tip_shift * 0.3),
		Vector2(left + w * 0.28, bottom - h * 0.05),
		Vector2(right, bottom - h * 0.08),
	])
