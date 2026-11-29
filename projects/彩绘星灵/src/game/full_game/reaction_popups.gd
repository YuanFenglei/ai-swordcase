extends Node2D
## Screen-space top-layer floating text for colour reactions: large bold italic with dark outline,
## popping in then drifting up-right and fading out.
const DURATION := 0.85
const BASE_FONT_SIZE := 28
const OUTLINE_SIZE := 7
const OUTLINE_COLOR := Color("20101a")
const REACTION_COLORS := {
	"rich": [Color("ff6f78"), Color("ffe066"), Color("6bd3ff")],
	"bloom": Color("d582ff"),
	"splash": Color("ff9e57"),
	"sticky": Color("7fe38c"),
}
var active_popups: Array[Dictionary] = []
var _font: FontVariation


func _init() -> void:
	name = "ReactionPopups"
	z_index = 90


func _ready() -> void:
	_font = FontVariation.new()
	_font.base_font = preload("res://球面基础/fonts/NotoSansSC.ttf")
	_font.variation_opentype = {"wght": 900.0}
	_font.variation_embolden = 0.75
	_font.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.22, 1.0), Vector2.ZERO)


func reset() -> void:
	active_popups.clear()
	queue_redraw()


func spawn(payload: Dictionary) -> void:
	var id := str(payload.get("id", ""))
	var text := str(payload.get("name", ""))
	if text.is_empty():
		return
	var color := _color_for(id, int(payload.get("trigger_color", 0)))
	active_popups.append({
		"id": id,
		"name": text,
		"world_pos": Vector2(payload.get("pos", Vector2.ZERO)),
		"age": 0.0,
		"duration": DURATION,
		"color": color,
		"screen_pos": Vector2.ZERO,
		"visible": false,
		"scale": 1.0,
		"alpha": 1.0,
	})
	queue_redraw()


func advance(world: Node3D, camera: Camera3D, delta: float, active: bool) -> void:
	if active_popups.is_empty():
		return
	var to_local: Transform2D = get_parent().get_global_transform_with_canvas().affine_inverse() if get_parent() is CanvasItem else Transform2D.IDENTITY
	for i in range(active_popups.size() - 1, -1, -1):
		var item: Dictionary = active_popups[i]
		if active and delta > 0.0:
			item.age = float(item.age) + delta
		var progress := float(item.age) / float(item.duration)
		if progress >= 1.0:
			active_popups.remove_at(i)
			continue
		if world != null and camera != null:
			var anchor: Vector3 = world.position_on(item.world_pos, 1.85)
			if camera.is_position_behind(anchor):
				item.visible = false
			else:
				var base_screen: Vector2 = to_local * camera.unproject_position(anchor)
				var drift := Vector2(28.0 * ease(progress, 0.7), -58.0 * ease(progress, 0.55))
				item.screen_pos = base_screen + drift
				item.visible = true
		if progress < 0.18:
			var t := progress / 0.18
			item.scale = lerpf(0.68, 1.24, smoothstep(0.0, 1.0, t))
		elif progress < 0.34:
			var t := (progress - 0.18) / 0.16
			item.scale = lerpf(1.24, 1.0, smoothstep(0.0, 1.0, t))
		else:
			item.scale = 1.0
		item.alpha = 1.0 - smoothstep(0.55, 1.0, progress)
	queue_redraw()


func _color_for(id: String, trigger_color: int) -> Color:
	if id == "rich":
		var list: Array = REACTION_COLORS.rich
		return list[clampi(trigger_color, 0, list.size() - 1)]
	return REACTION_COLORS.get(id, Color.WHITE)


func _draw() -> void:
	if _font == null:
		return
	for item in active_popups:
		if not bool(item.get("visible", false)):
			continue
		var text: String = str(item.name)
		var alpha: float = float(item.alpha)
		if alpha <= 0.01:
			continue
		var s: float = float(item.scale)
		var pos: Vector2 = item.screen_pos
		var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BASE_FONT_SIZE)
		var origin := Vector2(-text_size.x * 0.5, text_size.y * 0.25)
		draw_set_transform(pos, 0.0, Vector2(s, s))
		var outline := Color(OUTLINE_COLOR.r, OUTLINE_COLOR.g, OUTLINE_COLOR.b, alpha)
		var fill: Color = item.color
		fill.a = alpha
		draw_string_outline(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, BASE_FONT_SIZE, OUTLINE_SIZE, outline)
		draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, BASE_FONT_SIZE, fill)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
