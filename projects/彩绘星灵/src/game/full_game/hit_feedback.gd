extends RefCounted
## One accepted damage event drives both pose and camera; no gameplay state lives here.
const Config = preload("res://full_game/hit_feedback_config.gd")
const Blend = preload("res://full_game/frame_blend.gd")
const Frames = preload("res://full_game/final_pet_frames.gd")
enum State { IDLE, IMPACT, RECOVER }
var config: Config = preload("res://full_game/hit_feedback.tres")
var state: State = State.IDLE
var age: float = 0.0
var direction: int = 0
var walk_texture: Texture2D
var walk_frame: int = 1
var walk_action: String = "idle"
var walk_pose: Dictionary = {}


func remember_pose(sprite: Sprite3D) -> void:
	walk_texture = sprite.texture
	walk_frame = sprite.frame
	walk_action = str(sprite.get_meta("action", "idle"))
	walk_pose = {"columns": sprite.hframes, "rows": sprite.vframes,
		"pixel_size": sprite.pixel_size, "offset": sprite.offset,
		"clip": sprite.get_meta("art_clip"), "flip_h": sprite.flip_h}


func trigger(sprite: Sprite3D) -> void:
	age = 0.0
	direction = int(sprite.get_meta("move_direction", 0))
	state = State.IMPACT


func reset() -> void:
	age = 0.0
	state = State.IDLE


func advance(delta: float) -> void:
	if state == State.IDLE:
		return
	age += maxf(delta, 0.0)
	if age >= config.animation_seconds:
		state = State.IDLE
	elif age >= config.animation_seconds * 0.5:
		state = State.RECOVER


func restore_pose(sprite: Sprite3D) -> void:
	if walk_texture == null:
		return
	sprite.frame = 0
	sprite.texture = walk_texture
	sprite.hframes = int(walk_pose.columns)
	sprite.vframes = int(walk_pose.rows)
	sprite.pixel_size = float(walk_pose.pixel_size)
	sprite.offset = walk_pose.offset
	sprite.frame = walk_frame
	sprite.flip_h = bool(walk_pose.flip_h)
	sprite.set_meta("art_clip", walk_pose.clip)
	sprite.set_meta("action", walk_action)


func apply_pose(sprite: Sprite3D) -> void:
	restore_pose(sprite)
	if state != State.IDLE:
		var item: Dictionary = sprite.get_meta("character_art")
		var animation := Frames.clip(item, "hurt", direction)
		var progress := age / maxf(config.animation_seconds, 0.001)
		Frames.apply_frame(sprite, animation, int(progress * float(animation.frame_count)))
		sprite.set_meta("action", "hurt")
	# Single frame rendering preserves the existing no-ghosting movement rule.
	Blend.sample(sprite, float(sprite.get_meta("animation_clock", 0.0)), {
		"next": sprite.frame, "weight": 0.0, "key": str(sprite.get_meta("action", "idle")),
		"blend": false
	})


func camera_offset() -> Vector2:
	if state == State.IDLE or age >= config.shake_seconds:
		return Vector2.ZERO
	var envelope := pow(1.0 - age / maxf(config.shake_seconds, 0.001), 2.0)
	var phase := TAU * config.shake_frequency_hz * age
	return Vector2(sin(phase), sin(phase + PI * 0.5) * 0.65) * config.shake_amplitude_m * envelope
