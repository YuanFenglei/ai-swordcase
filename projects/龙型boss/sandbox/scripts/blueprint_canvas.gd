extends Control

signal node_requested(id: String)
signal edge_selected(id: String)

const NODE_SIZE := Vector2(118, 44)
const LIVE := Color("#85edbe")
const QUEUED := Color("#71cdd7")
const ACTIVE := Color("#ffc578")
const WIRED := Color("#78bda7")
const FAINT := Color("#566d75")
var layer: Dictionary
var nodes: Dictionary
var tags: Dictionary
var active_state := ""
var active_edge := ""
var transition_progress := 0.0
var _cross_target := ""
var queued: Array = []
var selected := ""
var rejected := ""
var _flash_serial := 0


func set_layer(data: Dictionary) -> void:
	layer = data
	nodes.clear()
	tags.clear()
	for item in data.get("nodes", []):
		var pos: Array = item.pos
		nodes[str(item.id)] = Rect2(Vector2(pos[0], pos[1]), NODE_SIZE)
	queue_redraw()


func highlight(state: String, edge: String, queue: Array, selection: String, progress: float = 0.0, cross_target: String = "") -> void:
	if [active_state, active_edge, queued, selected, transition_progress, _cross_target] == [state, edge, queue, selection, progress, cross_target]:
		return
	active_state = state
	active_edge = edge
	queued = queue.duplicate()
	selected = selection
	transition_progress = progress
	_cross_target = cross_target
	queue_redraw()


func reject_node(id: String) -> void:
	rejected = id
	_flash_serial += 1
	var serial := _flash_serial
	queue_redraw()
	await get_tree().create_timer(0.55).timeout
	if serial == _flash_serial:
		rejected = ""
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		for id in nodes:
			if nodes[id].has_point(event.position):
				node_requested.emit(id)
				accept_event()
				return
		for id in tags:
			if tags[id].has_point(event.position):
				edge_selected.emit(id)
				accept_event()
				return


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101d23"))
	for x in range(8, int(size.x), 16):
		for y in range(8, int(size.y), 16):
			draw_circle(Vector2(x, y), 0.75, Color("#2a3a41"))
	tags.clear()
	var edges: Array = layer.get("edges", [])
	for i in edges.size():
		_draw_wire(edges[i], i)
	for i in edges.size():
		var edge: Dictionary = edges[i]
		var id := str(edge.id)
		if tags.has(id):
			var rect: Rect2 = tags[id]
			var explicit := not str(edge.transition_clip).is_empty()
			var color := _wire_color(id, explicit)
			_card(rect, Color("#16262c"), color, 5)
			_write(rect.position + Vector2(0, 13), str(i + 1), 17, 12, color)
			if explicit:
				var mark := rect.position + Vector2(20, 8.5)
				draw_colored_polygon(PackedVector2Array([mark + Vector2.UP * 3.5, mark + Vector2.RIGHT * 3.5,
					mark + Vector2.DOWN * 3.5, mark + Vector2.LEFT * 3.5]), color)
	if not _cross_target.is_empty():
		_write(Vector2(5, 20), "跨层", 52, 12, ACTIVE)
		var start := Vector2(61, 16)
		var end := Vector2(size.x - 104, 16)
		draw_line(start, end, WIRED, 2, true)
		_draw_flow(start, end)
		_write(Vector2(size.x - 102, 20), _cross_target, 96, 12, ACTIVE)
	for item in layer.get("nodes", []):
		var id := str(item.id)
		var rect: Rect2 = nodes[id]
		var border := LIVE if id == active_state else Color("#52696f")
		if id == selected and id != active_state:
			border = QUEUED
		if id == rejected:
			border = Color("#ff6974")
		_card(rect, Color("#1c3932") if id == active_state else Color("#1b2b32"), border, 7)
		_write(rect.position + Vector2(3, 19), str(item.label), rect.size.x - 6, 14, Color.WHITE)
		_write(rect.position + Vector2(2, 35), id, rect.size.x - 4, 10, border.lightened(0.24))


func _draw_wire(edge: Dictionary, index: int) -> void:
	var id := str(edge.id)
	if not nodes.has(edge.from) or not nodes.has(edge.to):
		return
	var a: Vector2 = nodes[edge.from].get_center()
	var b: Vector2 = nodes[edge.to].get_center()
	var d := a.direction_to(b)
	if d.is_zero_approx():
		return
	var offset := Vector2(-d.y, d.x) * 11.0
	var start := a + offset
	var finish := b + offset
	var ra: Rect2 = nodes[edge.from]
	var rb: Rect2 = nodes[edge.to]
	# Find the intersections with the actual card borders, including the lane offset.
	while ra.has_point(start):
		start += d
	while rb.has_point(finish):
		finish -= d
	var explicit := not str(edge.transition_clip).is_empty()
	var color := _wire_color(id, explicit)
	if explicit:
		draw_line(start, finish, color, 2.5, true)
	else:
		draw_dashed_line(start, finish, color, 1.5, 4, true, true)
	if id == active_edge and explicit:
		_draw_flow(start, finish)
	var wing := Vector2(-d.y, d.x) * 3.7
	draw_colored_polygon(PackedVector2Array([finish, finish - d * 9 + wing, finish - d * 9 - wing]), color)
	var dim := Vector2(26 if explicit else 18, 17)
	for ratio: float in [0.45, 0.30, 0.68, 0.18, 0.80]:
		var tag := Rect2(start.lerp(finish, ratio) - dim * 0.5, dim)
		var blocked := false
		for previous: Rect2 in tags.values():
			if previous.grow(2).intersects(tag):
				blocked = true
				break
		if not blocked or ratio == 0.80:
			tags[id] = tag
			break


func _draw_flow(start: Vector2, finish: Vector2) -> void:
	var tip := start.lerp(finish, transition_progress)
	var trail := start.lerp(finish, maxf(0.0, transition_progress - 0.26))
	draw_line(trail, tip, Color("#ffe5bc"), 4, true)
	draw_circle(tip, 4, Color("#fff5df"), true, -1.0, true)


func _wire_color(id: String, explicit: bool) -> Color:
	if id == active_edge:
		return ACTIVE
	if queued.has(id) or id == selected:
		return QUEUED
	return WIRED if explicit else FAINT


func _write(pos: Vector2, value: String, width: float, font_size: int, color: Color) -> void:
	draw_string(get_theme_default_font(), pos, value, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


func _card(rect: Rect2, fill: Color, border: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	draw_style_box(style, rect)
