extends RefCounted
## Starling pose projection receives only read data, a camera and a coordinate adapter.
const MovementFrames = preload("res://full_game/movement_frames.gd")
const PetAttackMotion = preload("res://full_game/pet_attack_motion.gd")
var _camera: Camera3D
var _project: Callable
var _clock := 0.0
var _effects: Array = []


func _init(camera: Camera3D, project: Callable) -> void:
	_camera = camera
	_project = project


func update(actor: Node3D, slot: Dictionary, point: Vector2, clock: float, effects: Array,
	settings: Dictionary = {}) -> void:
	_clock = clock
	_effects = effects
	_update_pet(actor, slot, point)
	_growth_feedback(actor, slot, settings)


func _update_pet(actor: Node3D, slot: Dictionary, point: Vector2) -> void:
	var sprite: Sprite3D = actor.get_meta("sprite")
	if sprite.has_meta("missing_pet_resource"):
		return
	if not sprite.has_meta("final_pet"):
		_update_legacy_pet(actor, slot, point)
		return
	var clock: float = _clock
	var previous_time: float = actor.get_meta("sample_time", clock)
	var effect := _pet_effect(slot)
	var signature := hash([effect.get("age", -1.0), effect.get("active", false),
		effect.get("round", -1), effect.get("direction", Vector2.ZERO)])
	# A newly released automatic skill can replace the pose at the same simulation time.
	# Re-sample that release with zero motion delta; unchanged paused frames still freeze.
	if (actor.has_meta("sample_time") and is_equal_approx(clock, previous_time)
		and actor.get_meta("sample_effect", -1) == signature):
		return
	actor.set_meta("sample_effect", signature)
	var previous: Vector2 = actor.get_meta("sample_point", point)
	_update_final_pet(actor, slot, point, previous, maxf(0, clock - previous_time), effect)


func _update_legacy_pet(actor: Node3D, slot: Dictionary, point: Vector2) -> void:
	var clock: float = _clock
	var previous_time: float = actor.get_meta("sample_time", clock)
	var previous: Vector2 = actor.get_meta("sample_point", point)
	var sprite: Sprite3D = actor.get_meta("sprite")
	if clock > previous_time:
		var direction := point - previous
		var screen_motion = (
			_camera.unproject_position(_project.call(point))
			- _camera.unproject_position(_project.call(previous))
		)
		if direction.length_squared() < 0.000001:
			var facing: Vector2 = slot.get("facing", Vector2.DOWN)
			screen_motion = (_camera.unproject_position(_project.call(point + facing * 0.1))
				- _camera.unproject_position(_project.call(point)))
		_sample_pet_motion(
			sprite, slot.species, screen_motion, direction.length(), clock - previous_time
		)
	var effect := _pet_effect(slot)
	var pose := PetAttackMotion.sample(slot.species, int(slot.stage), effect)
	var screen := Vector2.RIGHT
	var lateral := Vector2.RIGHT
	if pose.action == "attack":
		var direction: Vector2 = effect.direction
		screen = (
			_camera.unproject_position(_project.call(point + direction * 0.1))
			- _camera.unproject_position(_project.call(point))
		)
		var side := Vector2(-direction.y, direction.x)
		lateral = (
			_camera.unproject_position(_project.call(point + side * 0.1))
			- _camera.unproject_position(_project.call(point))
		)
		_sample_pet_motion(sprite, slot.species, screen, 0, 0)
	else:
		pose.action = sprite.get_meta("action", "idle")
		if pose.action == "attack":
			pose.action = "idle"
	sprite.position = actor.get_meta("rest_position", Vector3.ZERO)
	actor.set_meta("attack_pose", pose)
	actor.set_meta("attack_screen_direction", screen)
	actor.set_meta("attack_screen_lateral", lateral)
	actor.set_meta("sample_point", point)
	actor.set_meta("sample_time", clock)


func _sample_pet_motion(
	sprite: Sprite3D, species: String, screen: Vector2, distance: float, delta: float
) -> void:
	if species != "fusion":
		MovementFrames.sample(sprite, screen, distance, delta)
		return
	# Fusion has its own six-frame artwork; never reinterpret it as an eight-way atlas.
	var phase: float = sprite.get_meta("move_phase", 0.0)
	var moving := distance > 0.00001 and delta > 0
	if moving:
		phase = fposmod(phase + delta * 9.0, 6.0)
	sprite.frame = int(phase) if moving else 1
	if absf(screen.x) > 0.01:
		sprite.flip_h = screen.x < 0
	MovementFrames.Blend.sample(sprite, _clock, {
		"next": (int(phase) + 1) % 6 if moving else 1,
		"weight": fposmod(phase, 1.0) if moving else 0.0,
		"key": "%s:%s" % ["walk" if moving else "idle", sprite.flip_h]
	})
	sprite.set_meta("move_phase", phase)
	sprite.set_meta("action", "walk" if moving else "idle")


func _update_final_pet(actor: Node3D, slot: Dictionary, point: Vector2, previous: Vector2,
	delta: float, effect: Dictionary) -> void:
	var sprite: Sprite3D = actor.get_meta("sprite")
	var direction := point - previous
	if direction.length_squared() < 0.000001:
		direction = slot.get("facing", Vector2.DOWN)
	if not effect.is_empty():
		direction = effect.direction
	var screen: Vector2 = (
		_camera.unproject_position(_project.call(point + direction * 0.1))
		- _camera.unproject_position(_project.call(point))
	)
	var facing := MovementFrames.direction_index(screen, int(sprite.get_meta("move_direction", 0)))
	MovementFrames.Final.sample(sprite, _clock, {
		"direction": facing, "distance": point.distance_to(previous), "delta": delta
	}, effect)
	actor.set_meta("sample_point", point)
	actor.set_meta("sample_time", _clock)


func _pet_effect(slot: Dictionary) -> Dictionary:
	var effect := PetAttackMotion.current(_effects, int(slot.id))
	var age := float(_clock) - float(slot.get("attack_started", -10.0))
	if slot.get("attack_delivery", "") == "paint_bullet" and age >= 0 and age < 0.75:
		if effect.is_empty() or float(effect.age) > age:
			return {"age": age, "brush": "bucket", "active": false, "mods": {},
				"direction": slot.attack_direction, "source": slot.id}
	return effect


func _growth_feedback(actor: Node3D, slot: Dictionary, settings: Dictionary) -> void:
	var age := _clock - float(slot.get("growth_started", -100.0))
	var visible := age >= 0 and age < 1.2
	if not actor.has_node("Growth") and not visible:
		return
	var effect := actor.get_node_or_null("Growth") as Node3D
	if effect == null:
		effect = _make_growth(actor)
	effect.visible = visible
	if not visible:
		return
	var quiet := bool(settings.get("low_fx", false)) or bool(settings.get("reduce_flash", false))
	var badge := effect.get_node("Badge") as Sprite3D
	badge.scale = Vector3.ONE * (1.0 if quiet else 1.0 + 0.22 * sin(PI * age / 1.2))
	badge.modulate.a = clampf((1.2 - age) / 0.3, 0, 1)
	var label := effect.get_node("Label") as Label3D
	label.text = "升阶 %d → %d" % [int(slot.get("growth_from", 1)), int(slot.stage)]
	label.modulate.a = badge.modulate.a
	var pixels := maxf(0.01, _camera.unproject_position(actor.global_position).distance_to(
		_camera.unproject_position(actor.global_position + _camera.global_basis.y)))
	effect.global_basis = _camera.global_basis
	var rise := 82.0 + (0.0 if quiet else age * 8.0)
	effect.global_position = actor.global_position + _camera.global_basis.y * rise / pixels
	label.pixel_size = 16.0 / (float(label.font_size) * pixels)
	badge.pixel_size = 28.0 / (float(badge.texture.get_width()) * pixels)
	badge.position.y = 26.0 / pixels


func _make_growth(actor: Node3D) -> Node3D:
	var effect := Node3D.new()
	effect.name = "Growth"
	actor.add_child(effect)
	var badge := Sprite3D.new()
	badge.name = "Badge"
	badge.texture = preload("res://full_game/art/ui/icon-evolve.svg")
	badge.pixel_size = 0.7 / float(badge.texture.get_width())
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.shaded = false
	badge.render_priority = 103
	badge.position.y = 0.65
	effect.add_child(badge)
	var label := Label3D.new()
	label.name = "Label"
	label.font = preload("res://球面基础/fonts/NotoSansSC.ttf")
	label.font_size = 48
	label.render_priority = 104
	label.outline_render_priority = 103
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("fff3a6")
	effect.add_child(label)
	return effect
