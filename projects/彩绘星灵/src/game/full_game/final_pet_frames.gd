extends RefCounted
## Manifest-sized, two-facing artwork; simulation directions remain continuous.
const Blend = preload("res://full_game/frame_blend.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const StartupTrace = preload("res://full_game/startup_trace.gd")
const Resources = preload("res://full_game/pet_resources.gd")
const NAMES = Resources.NAMES
const DIRECTIONS = Resources.DIRECTIONS
const ROOT = Resources.ROOT
const TEXTURE_CACHE_LIMIT := 64
static var textures: Dictionary = {}


static func entry(species: String, stage: int) -> Dictionary:
	return Resources.entry(species, stage)


static func available(species: String, stage: int) -> bool:
	return Resources.available(species, stage)


static func clip(item: Dictionary, action: String, direction: int) -> Dictionary:
	if action == "idle" and not item.actions.has("idle"):
		action = "walk"
	return item.actions[action][DIRECTIONS[clampi(direction, 0, 1)]]


static func setup(sprite: Sprite3D, species: String, stage: int, display_scale: float = 1.0) -> void:
	var _startup_span := StartupTrace.scope("final_pet_frames.gd:setup")
	for key in ["blend_sample", "blend_previous", "blend_started",
			"character_art", "missing_pet_resource", "idle_elapsed"]:
		if sprite.has_meta(key):
			sprite.remove_meta(key)
	if sprite.has_meta("final_pet"):
		sprite.remove_meta("final_pet")
	var item := entry(species, stage)
	if not available(species, stage):
		sprite.texture = null
		sprite.hide()
		sprite.set_meta("missing_pet_resource", true)
		return
	sprite.show()
	sprite.set_meta("display_scale", display_scale)
	sprite.set_meta("character_art", item)
	if species != "hero":
		sprite.set_meta("final_pet", item)
	sprite.set_meta("move_direction", 0)
	sprite.set_meta("move_phase", 0.0)
	sprite.set_meta("action", "idle")
	apply_frame(sprite, clip(item, "idle", 0), int(item.get("idle_frame", 1)))


static func texture(file: String) -> Texture2D:
	var _startup_span := StartupTrace.scope("final_pet_frames.gd:texture")
	if not textures.has(file):
		# Sprites retain their active texture even when its shared cache entry is evicted.
		if textures.size() >= TEXTURE_CACHE_LIMIT:
			textures.erase(textures.keys()[0])
		textures[file] = load(ROOT + file)
	return textures[file]


static func apply_frame(sprite: Sprite3D, animation: Dictionary, frame: int) -> void:
	sprite.frame = 0
	sprite.texture = texture(animation.file)
	sprite.hframes = int(animation.columns)
	sprite.vframes = int(animation.rows)
	var unit := float(animation.world_height) / float(animation.reference_height_px)
	sprite.pixel_size = unit * float(sprite.get_meta("display_scale", 1.0))
	sprite.offset = Vector2(float(animation.frame_width) * 0.5 - float(animation.anchor[0]),
		float(animation.anchor[1]) - float(animation.frame_height) * 0.5)
	sprite.frame = clampi(frame, 0, int(animation.frame_count) - 1)
	sprite.flip_h = false
	sprite.set_meta("art_clip", animation)


static func sample(sprite: Sprite3D, clock: float, motion: Dictionary, effect: Dictionary) -> void:
	var item: Dictionary = sprite.get_meta("character_art")
	var direction := clampi(int(motion.direction), 0, 1)
	var phase: float = sprite.get_meta("move_phase", 0.0)
	var moving: bool = motion.distance > 0.00001 and motion.delta > 0.0
	var speed: float = motion.distance / maxf(0.00001, motion.delta)
	var action := "walk" if moving else "idle"
	var animation := clip(item, action, direction)
	var walk_count := int(item.get("walk_frame_count", animation.frame_count))
	var idle_frame := sample_idle(sprite, item, 0.0 if moving else float(motion.delta))
	if moving:
		phase = fposmod(phase + motion.delta * float(animation.preview_fps)
			* clampf(speed / 5.0, 0.15, 1.6), float(walk_count))
	var cursor := phase if moving else float(idle_frame)
	if not effect.is_empty() and item.actions.has("attack"):
		var draw := Motion.draw_time(effect)
		var settle := lerpf(0.20, 0.32, float(clampi(int(item.stage), 1, 3) - 1) / 2.0)
		if float(effect.age) >= 0 and float(effect.age) < draw + settle:
			action = "attack"
			animation = clip(item, action, direction)
			cursor = 3.0 * clampf(effect.age / maxf(draw, 0.001), 0.0, 1.0)
			if effect.age >= draw:
				cursor = minf(7.0, 3.0 + 5.0 * clampf((effect.age - draw) / settle, 0.0, 1.0))
	apply_frame(sprite, animation, int(cursor))
	var next := mini(int(animation.frame_count) - 1, int(cursor) + 1)
	if action == "walk":
		next = (int(cursor) + 1) % walk_count
	Blend.sample(sprite, clock, {"next": next, "weight": fposmod(cursor, 1.0),
		"key": "%s:%d" % [action, direction], "blend": action == "attack"})
	sprite.set_meta("action", action)
	sprite.set_meta("move_direction", direction)
	sprite.set_meta("move_phase", phase)


static func sample_idle(sprite: Sprite3D, item: Dictionary, delta: float) -> int:
	var first := int(item.get("idle_frame", 1))
	var seconds: Array = item.get("idle_frame_seconds", [])
	if seconds.is_empty():
		return first
	var open_seconds := float(seconds[0])
	var elapsed := 0.0
	if delta > 0.0:
		elapsed = fposmod(float(sprite.get_meta("idle_elapsed", 0.0)) + delta, open_seconds + float(seconds[1]))
	sprite.set_meta("idle_elapsed", elapsed)
	return first + int(elapsed >= open_seconds)
