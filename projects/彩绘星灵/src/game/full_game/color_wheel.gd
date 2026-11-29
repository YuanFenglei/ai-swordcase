extends "res://通用组件/color_wheel.gd"
## The proven gesture ownership is reused; this view adds names and live ink.
const INDEX_COLORS := ["red", "yellow", "blue", "orange", "green", "purple"]
const NAMES := ["红 △", "黄 ◇", "蓝 ≈", "橙 ⬡", "绿 ♧", "紫 ☆"]
const Art = preload("res://full_game/ui_art.gd")
var ink: Array = [60, 60, 60, 60, 60, 60]
var symbols := true


func _ready() -> void:
	super._ready()
	outer_radius = 134.0
	inner_radius = 40.0
	z_index = 100


func _draw() -> void:
	draw_style_box(Art.frame("button-paper", true), Rect2(Vector2.ZERO, size))
	draw_line(
		Vector2(20, size.y - 10), Vector2(size.x - 20, size.y - 11), Catalog.COLORS[color_id], 4
	)
	var font := get_theme_font("font")
	var index := INDEX_COLORS.find(color_id)
	var label_text := "%s  %d" % [_name(index), int(ink[index])]
	_centered(font, label_text, Vector2(size.x / 2.0, size.y / 2.0 - 3), 17, Art.INK)
	_centered(font, "按住滑选", Vector2(size.x / 2.0, size.y / 2.0 + 14), 12, Art.MUTED)
	if not is_open:
		return
	var center := get_global_transform_with_canvas().affine_inverse() * wheel_center_global()
	draw_circle(center, outer_radius + 10, Art.PAPER)
	draw_circle(center, outer_radius + 6, Art.INK)
	for i in 6:
		var id: String = COLOR_ORDER[i]
		var color_index := INDEX_COLORS.find(id)
		var angle := -PI / 2.0 + float(i) * TAU / 6.0
		var points := PackedVector2Array()
		for j in 17:
			points.append(
				center + Vector2.from_angle(angle - PI / 6.0 + float(j) * PI / 48.0) * outer_radius
			)
		for j in range(16, -1, -1):
			points.append(
				center + Vector2.from_angle(angle - PI / 6.0 + float(j) * PI / 48.0) * inner_radius
			)
		draw_colored_polygon(points, Catalog.COLORS[id].darkened(0.12))
		var border := PackedVector2Array(points)
		border.append(points[0])
		draw_polyline(border, Color("17171e"), 3.0)
		if id == color_id:
			draw_arc(
				center,
				outer_radius - 5,
				angle - PI / 6 + 0.04,
				angle + PI / 6 - 0.04,
				16,
				Color("fff1be"),
				4
			)
		if id == preview_color:
			draw_polyline(border, Color("fffbe8"), 4)
		var point := center + Vector2.from_angle(angle) * 88.0
		_centered(font, _name(color_index), point + Vector2(0, -3), 18, Color("142738"))
		_centered(
			font, "%d / 100" % int(ink[color_index]), point + Vector2(0, 17), 13, Color("142738")
		)
	draw_circle(center, inner_radius - 2, Color("17171e"))
	_centered(
		font,
		"取消" if preview_color.is_empty() else _name(INDEX_COLORS.find(preview_color)),
		center + Vector2(0, 5),
		17,
		Color("faf3df")
	)


func _name(index: int) -> String:
	return NAMES[index] if symbols else NAMES[index].left(1)


func _centered(font: Font, value: String, point: Vector2, font_size: int, color: Color) -> void:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(
		font,
		point - Vector2(width / 2.0, 0),
		value,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		color
	)
