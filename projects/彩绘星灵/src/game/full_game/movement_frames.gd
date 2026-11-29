extends RefCounted
## Camera-relative character art; presentation only, no gameplay state.
const Final = preload("res://full_game/final_pet_frames.gd")
const Blend = preload("res://full_game/frame_blend.gd")
const COLUMNS := 4
const ROWS := 8
const FPS := 10.0
const HERO_SCALE := 1.4
const PET_SCALE := 1.2


static func setup(sprite: Sprite3D, species: String, stage: int, height: float) -> void:
	if species == "hero" or species in Final.NAMES:
		Final.setup(sprite, species, stage, HERO_SCALE if species == "hero" else PET_SCALE)
		return
	for key in ["character_art", "art_clip", "final_pet", "missing_pet_resource",
		"blend_sample", "blend_previous", "blend_started"]:
		if sprite.has_meta(key):
			sprite.remove_meta(key)
	sprite.show()
	sprite.texture = load("res://full_game/art/movement/%s.png" % species)
	sprite.hframes = COLUMNS
	sprite.vframes = ROWS
	sprite.frame = 0
	sprite.flip_h = false
	sprite.pixel_size = height * PET_SCALE / 224.0
	sprite.offset = Vector2(0, 112)
	sprite.set_meta("move_direction", 0)
	sprite.set_meta("move_phase", 0.0)


static func direction_index(direction: Vector2, previous: int = 0) -> int:
	if absf(direction.x) <= 0.01:
		return clampi(previous, 0, 1)
	return 1 if direction.x < 0 else 0


static func legacy_direction(direction: Vector2, previous: int) -> int:
	if direction.length_squared() < 0.000001:
		return previous
	var angle := fposmod(atan2(direction.x, direction.y), TAU)
	# A small hysteresis prevents joystick noise flickering at sector boundaries.
	var old_angle := float(previous) * TAU / ROWS
	if absf(wrapf(angle - old_angle, -PI, PI)) < PI / 8.0 + deg_to_rad(5):
		return previous
	return posmod(int(round(angle / (TAU / ROWS))), ROWS)


static func sample(sprite: Sprite3D, screen_motion: Vector2, distance: float, delta: float) -> void:
	if sprite.has_meta("missing_pet_resource"):
		return
	var previous := int(sprite.get_meta("move_direction", 0))
	var clock: float = sprite.get_meta("animation_clock", 0.0)
	clock += delta
	sprite.set_meta("animation_clock", clock)
	if sprite.has_meta("character_art"):
		var direction := direction_index(screen_motion, previous)
		Final.sample(sprite, clock, {"direction": direction, "distance": distance, "delta": delta}, {})
		return
	var direction := legacy_direction(screen_motion, previous)
	var phase: float = sprite.get_meta("move_phase", 0.0)
	var moving := distance > 0.00001 and delta > 0.0
	if moving:
		# Slow analogue motion slows the gait; no animation from the input alone.
		phase = fposmod(phase + delta * FPS * clampf(distance / delta / 5.0, 0.15, 1.6), COLUMNS)
	sprite.frame = direction * COLUMNS + (int(phase) if moving else 1)
	# 主角/旧伙伴移动保持单帧：用户确认关闭叠帧后脚部幻影改善；不要为平滑移动重新开启。
	Blend.sample(sprite, clock, {
		"next": direction * COLUMNS + ((int(phase) + 1) % COLUMNS if moving else 1),
		"weight": fposmod(phase, 1.0) if moving else 0.0,
		"key": "%s:%d" % ["walk" if moving else "idle", direction], "blend": false
	})
	sprite.flip_h = false
	sprite.set_meta("move_direction", direction)
	sprite.set_meta("move_phase", phase)
	sprite.set_meta("action", "walk" if moving else "idle")
