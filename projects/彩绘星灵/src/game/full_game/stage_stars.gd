extends Node3D
## Read-only world marker for one companion. Authored bounds omit transparent atlas padding.
const TEXTURE := preload("res://full_game/art/ui/探索水彩/星级.png")
const PRIORITY := preload("res://full_game/render_style.gd").ACTOR_PRIORITY - 1
const Blend := preload("res://full_game/frame_blend.gd")
const C := preload("res://full_game/catalog.gd")
var legacy_bounds: Array[Rect2i] = []
var clips_by_file: Dictionary = {}


func setup(stage: int, sprite: Sprite3D) -> void:
	name = "StageStars"
	var count := clampi(stage, 1, C.STAGE_POWER.size())
	for index in count:
		var star := Sprite3D.new()
		star.texture = TEXTURE
		star.pixel_size = 1.0 / float(maxi(TEXTURE.get_width(), TEXTURE.get_height()))
		star.position.x = (index - (count - 1) * 0.5) * 1.12
		star.shaded = false
		star.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		star.render_priority = PRIORITY
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(star)
	if sprite.has_meta("character_art"):
		for action in sprite.get_meta("character_art").actions.values():
			for clip in action.values():
				clips_by_file[clip.file] = clip
	else:
		var sheet := sprite.texture.get_image()
		var size := sheet.get_size() / Vector2i(sprite.hframes, sprite.vframes)
		for frame in sprite.hframes * sprite.vframes:
			var origin := Vector2i(frame % sprite.hframes, frame / sprite.hframes) * size
			legacy_bounds.append(sheet.get_region(Rect2i(origin, size)).get_used_rect())


func clip_bounds(clip: Dictionary, frame: int) -> Rect2:
	var box: Array = clip.bounds[frame]
	var first := Vector2(float(box[0]), float(box[1]))
	return Rect2(first, Vector2(float(box[2]), float(box[3])) - first)


func sample_bounds(clip: Dictionary, sample: Dictionary) -> Rect2:
	var area := clip_bounds(clip, int(sample.frame))
	if float(sample.weight) > 0.0:
		area = area.merge(clip_bounds(clip, int(sample.next)))
	return area


func frame_bounds(sprite: Sprite3D) -> Rect2:
	if not sprite.has_meta("art_clip"):
		return Rect2(legacy_bounds[sprite.frame])
	var clip: Dictionary = sprite.get_meta("art_clip")
	if sprite.get_meta("action", "idle") != "attack":
		return clip_bounds(clip, sprite.frame)
	var current: Dictionary = sprite.get_meta("blend_sample")
	var area := sample_bounds(clip, current)
	var age := float(current.clock) - float(sprite.get_meta("blend_started"))
	if age < Blend.TRANSITION:
		# The shader crossfades the previous clip in the current cell's UV space.
		var previous: Dictionary = sprite.get_meta("blend_previous")
		var old_clip: Dictionary = clips_by_file[previous.texture.resource_path.get_file()]
		var cell := Vector2(clip.frame_width, clip.frame_height)
		var ratio := cell / Vector2(old_clip.frame_width, old_clip.frame_height)
		var old := sample_bounds(old_clip, previous)
		area = area.merge(Rect2(old.position * ratio, old.size * ratio))
	return area


func align(sprite: Sprite3D, camera: Camera3D, on_near_side: bool) -> void:
	visible = on_near_side and sprite.visible
	if not visible:
		return
	var bounds := frame_bounds(sprite)
	var size := sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
	var x := bounds.get_center().x - size.x * 0.5
	if sprite.flip_h:
		x = -x
	var center := sprite.to_global(Vector3(x + sprite.offset.x,
		size.y * 0.5 - bounds.get_center().y + sprite.offset.y, 0) * sprite.pixel_size)
	# A legacy cutout can lean in screen space during an attack.
	var up := camera.global_basis.y
	var height := (bounds.size.x * absf(up.dot(sprite.global_basis.x))
		+ bounds.size.y * absf(up.dot(sprite.global_basis.y))) * sprite.pixel_size
	var head := center + up * (height * 0.5)
	var pixels := maxf(0.01, camera.unproject_position(head).distance_to(
		camera.unproject_position(head + up)))
	var icon_size := clampf(height * pixels * 0.25, 12.0, 17.0)
	global_basis = camera.global_basis.scaled(Vector3.ONE * icon_size / pixels)
	global_position = head + up * (4.0 + icon_size * 0.5) / pixels
