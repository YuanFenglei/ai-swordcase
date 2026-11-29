extends Node2D
## Screen-space hearts follow a fixed head anchor with the interpolated actor and camera.
const Art = preload("res://full_game/ui_art.gd")
const HEART := preload("res://full_game/art/ui/探索水彩/护心.png")
const EXTENT := 18.0
const STEP := 19.0
const PER_ROW := 8
const GAP := 3.0
var health := 0
var compact := false


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func follow(sprite: Sprite3D, camera: Camera3D, remaining: int, top_margin: float) -> void:
	if remaining <= 0 or not sprite.has_meta("art_clip"):
		hide()
		return
	var art: Dictionary = sprite.get_meta("character_art")
	var height := float(art.hud_head_height_m) * float(sprite.get_meta("display_scale", 1.0))
	var head := sprite.to_global(Vector3.UP * height)
	visible = not camera.is_position_behind(head)
	if not visible:
		return
	var screen := camera.unproject_position(head) - Vector2(0, GAP)
	position = get_parent().get_global_transform_with_canvas().affine_inverse() * screen
	var needs_compact := ceili(float(remaining) / PER_ROW) * EXTENT > screen.y - top_margin
	if health != remaining or compact != needs_compact:
		health = remaining
		compact = needs_compact
		queue_redraw()


func _draw() -> void:
	if compact:
		var font := ThemeDB.fallback_font
		var count := "×%d" % health
		var width := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var left := -(EXTENT + 2.0 + width) * 0.5
		draw_texture_rect(HEART, Rect2(left, -EXTENT, EXTENT, EXTENT), false)
		var baseline := Vector2(left + EXTENT + 2.0, -3.0)
		draw_string_outline(font, baseline, count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Art.INK)
		draw_string(font, baseline, count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		return
	var rows := ceili(float(health) / PER_ROW)
	for row in rows:
		var count := mini(PER_ROW, health - row * PER_ROW)
		var left := -(EXTENT + STEP * (count - 1)) * 0.5
		for column in count:
			draw_texture_rect(HEART, Rect2(left + column * STEP, (row - rows) * EXTENT, EXTENT, EXTENT), false)
