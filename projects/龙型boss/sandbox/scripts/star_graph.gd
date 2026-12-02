extends Control

signal node_clicked(id: String)

const BG := Color("#101d23")
const DOT := Color("#2a3a41")
const PAPER := Color("#edf2ee")
const JADE := Color("#80debe")
const LIVE := Color("#85edbe")
const AMBER := Color("#ffcf91")
const EDGE_IDLE := Color("#466068")
const NODE_FILL := Color("#1b2b31")
const NODE_HOVER := Color("#253a42")
const HUB_FILL := Color("#1d373b")

const HUB_ID := "Idle_Anchor"
const HUB_LABEL := "待机锚点"
const OUTER_SPECS := [
	["Atk_00_001", "00 腾跃"],
	["Atk_01", "01 升空"],
	["Atk_02", "02 缠斗"],
	["Atk_06", "06 180°连招"],
	["Atk_07", "07 疾甩尾"],
	["Atk_08", "08 昂首连段"],
	["Atk_09", "09 俯冲拉升"],
]

var _current_id := HUB_ID
var _phase := "IDLE"
var _active_edge_node := ""
var _edge_direction := 0
var _blend_progress := 0.0
var _queued_id := ""
var _hover_id := ""
var _rects: Dictionary = {}


func _ready() -> void:
	mouse_exited.connect(func() -> void:
		if _hover_id != "":
			_hover_id = ""
			queue_redraw())


func set_view_state(current_id: String, phase: String, active_edge_node: String,
		edge_direction: int, blend_progress: float, queued_id: String) -> void:
	if [_current_id, _phase, _active_edge_node, _edge_direction, _blend_progress, _queued_id] == [
			current_id, phase, active_edge_node, edge_direction, blend_progress, queued_id]:
		return
	_current_id = current_id
	_phase = phase
	_active_edge_node = active_edge_node
	_edge_direction = edge_direction
	_blend_progress = clampf(blend_progress, 0.0, 1.0)
	_queued_id = queued_id
	queue_redraw()


func _compute_layout() -> Dictionary:
	var w := maxf(240.0, size.x)
	var h := maxf(240.0, size.y)
	var center := Vector2(w * 0.5, h * 0.5)
	var rx := w * 0.355
	var ry := h * 0.38
	var layout := {}
	layout[HUB_ID] = {
		"label": HUB_LABEL,
		"center": center,
		"rect": Rect2(center - Vector2(47.0, 19.0), Vector2(94.0, 38.0)),
		"hub": true,
	}
	var count := OUTER_SPECS.size()
	for i in count:
		var angle := -PI * 0.5 + TAU * float(i) / float(count)
		var pos := center + Vector2(cos(angle) * rx, sin(angle) * ry)
		var spec: Array = OUTER_SPECS[i]
		layout[spec[0]] = {
			"label": spec[1],
			"center": pos,
			"rect": Rect2(pos - Vector2(43.0, 16.0), Vector2(86.0, 32.0)),
			"hub": false,
		}
	return layout


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _hit_test(event.position)
		if hit != _hover_id:
			_hover_id = hit
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var hit := _hit_test(event.position)
		if hit != "":
			node_clicked.emit(hit)
			accept_event()


func _hit_test(pos: Vector2) -> String:
	for id in _rects:
		if _rects[id].has_point(pos):
			return id
	return ""


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	for x in range(8, int(size.x), 16):
		for y in range(8, int(size.y), 16):
			draw_circle(Vector2(x, y), 0.75, DOT)
	var layout := _compute_layout()
	_rects.clear()
	for id in layout:
		_rects[id] = layout[id].rect
	var hub_pos: Vector2 = layout[HUB_ID].center
	var font := get_theme_default_font()

	# Draw radial spokes first
	for spec in OUTER_SPECS:
		var id: String = spec[0]
		var dst: Vector2 = layout[id].center
		var is_active_edge := (_active_edge_node == id and _edge_direction != 0)
		if is_active_edge:
			var edge_col := LIVE if _edge_direction > 0 else AMBER
			draw_line(hub_pos, dst, edge_col, 3.0, true)
			var p0 := hub_pos if _edge_direction > 0 else dst
			var p1 := dst if _edge_direction > 0 else hub_pos
			var dir := (p1 - p0).normalized()
			var dot_pos := p0.lerp(p1, _blend_progress)
			draw_circle(dot_pos, 5.0, edge_col)
			var tip := p0.lerp(p1, 0.74)
			var perp := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([
				tip + dir * 6.0,
				tip - dir * 4.0 + perp * 4.5,
				tip - dir * 4.0 - perp * 4.5,
			]), edge_col)
		else:
			draw_line(hub_pos, dst, EDGE_IDLE, 1.5, true)

	# Draw nodes
	for id: String in layout:
		var info: Dictionary = layout[id]
		var rect: Rect2 = info.rect
		var is_hub: bool = info.hub
		var is_active: bool = (_current_id == id)
		var is_queued: bool = (_queued_id == id)
		var is_hover: bool = (_hover_id == id)

		var fill := HUB_FILL if is_hub else NODE_FILL
		if is_hover:
			fill = NODE_HOVER
		if is_active:
			fill = Color("#214d42") if _edge_direction == 0 else Color("#2f4339")

		var border := JADE if is_hub else Color("#4b636a")
		var border_w := 1.5
		if is_active:
			border = LIVE if _edge_direction >= 0 else AMBER
			border_w = 2.4
		elif is_queued:
			border = AMBER
			border_w = 2.0

		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = border
		style.set_border_width_all(int(roundf(border_w)))
		style.set_corner_radius_all(18 if is_hub else 8)
		style.draw(get_canvas_item(), rect)

		if is_queued:
			var outer := rect.grow(3.5)
			draw_dashed_line(outer.position, Vector2(outer.end.x, outer.position.y), AMBER, 1.4, 4.0)
			draw_dashed_line(Vector2(outer.end.x, outer.position.y), outer.end, AMBER, 1.4, 4.0)
			draw_dashed_line(outer.end, Vector2(outer.position.x, outer.end.y), AMBER, 1.4, 4.0)
			draw_dashed_line(Vector2(outer.position.x, outer.end.y), outer.position, AMBER, 1.4, 4.0)
			if font:
				var tag_rect := Rect2(Vector2(rect.end.x - 30.0, rect.position.y - 10.0), Vector2(32.0, 14.0))
				draw_rect(tag_rect, Color("#3a2b17"))
				draw_rect(tag_rect, AMBER, false, 1.0)
				draw_string(font, tag_rect.position + Vector2(4.0, 11.0), "待切", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, AMBER)

		if font:
			var fs := 13 if is_hub else 12
			var col := Color("#d8fff0") if is_active else PAPER
			draw_string(font, Vector2(rect.position.x + 4.0, rect.get_center().y + fs * 0.36),
				str(info.label), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8.0, fs, col)
