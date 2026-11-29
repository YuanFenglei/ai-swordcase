extends RefCounted
## Read-only cutout poses. Original artwork and authoritative brush geometry stay intact.
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")


static func current(effects: Array, source: int) -> Dictionary:
	# Reverse release order also handles an active cast interrupting an ordinary pose.
	for i in range(effects.size() - 1, -1, -1):
		var effect: Dictionary = effects[i]
		if effect.get("kind", "") == "brush" and int(effect.source) == source:
			return effect
	return {}


static func neutral() -> Dictionary:
	return {
		"stretch": Vector2.ONE,
		"lean": 0.0,
		"offset": Vector2.ZERO,
		"action": "idle",
		"lateral": false
	}


static func pulse(time: float, start: float, peak: float, end: float) -> float:
	if time < start or time >= end:
		return 0.0
	if time < peak:
		return smoothstep(start, peak, time)
	return 1.0 - smoothstep(peak, end, time)


static func _pose_family(species: String, effect: Dictionary) -> String:
	if not effect.has("spray"):
		return species
	return ["fox", "squirrel", "fox", "turtle"][int(effect.spray.kind)]


static func sample(species: String, stage: int, effect: Dictionary) -> Dictionary:
	var pose := neutral()
	if effect.is_empty():
		return pose
	var age: float = effect.age
	var draw := Motion.draw_time(effect)
	var rank := float(clampi(stage, 1, C.STAGE_POWER.size()) - 1) / 3.0
	var settle := lerpf(0.20, 0.32, rank)
	if age < 0 or age >= draw + settle:
		return pose
	pose.action = "attack"
	# Large bodies have a smaller proportional excursion and a longer, heavier settle.
	var amplitude := lerpf(1.0, 0.78, rank) * (1.12 if effect.active else 1.0)
	var charge := pulse(age, 0.0, 0.055, 0.13)
	var drive := pulse(age, 0.055, 0.16, draw + settle)
	var recovery := pulse(age, draw, draw + settle * 0.42, draw + settle)
	var stretch := Vector2.ONE
	var lean := 0.0
	var offset := Vector2.ZERO
	match _pose_family(species, effect):
		"fox":
			# Crouch, forward flick and a small tail-like counter-swing for the fan.
			stretch += Vector2(0.09, -0.10) * charge + Vector2(0.09, -0.035) * drive
			lean = -0.09 * charge + 0.17 * drive - 0.05 * recovery * rank
			offset.x = 0.13 * drive - 0.035 * charge
		"squirrel", "fusion":
			# Sweep from one side of the real horizontal brush to the other.
			pose.lateral = true
			var progress := clampf((age - 0.10) / (draw - 0.10), 0, 1)
			var sweep := sin(lerpf(-PI * 0.5, PI * 0.5, progress)) * drive
			lean = sweep * (0.22 if species == "squirrel" else 0.15) - recovery * 0.04 * rank
			stretch += Vector2(0.09, -0.065) * drive
			offset.x = sweep * 0.10
		"ray":
			# Compress the broad silhouette, then recoil along the narrow jet.
			stretch += Vector2(-0.09, 0.06) * charge + Vector2(0.12, -0.09) * drive
			lean = 0.10 * drive - 0.055 * charge
			offset.x = -0.09 * drive
			offset.y = 0.045 * drive
		"bird":
			# Open the silhouette once as the target-centred ring expands.
			stretch += Vector2(-0.08, -0.07) * charge + Vector2(0.16, 0.07) * drive
			lean = -0.06 * drive + 0.035 * recovery * rank
			offset.y = 0.13 * drive
		"turtle":
			# Hold the weight until the authoritative delayed stamp lands.
			var lift := pulse(age, 0.0, minf(0.16, draw * 0.5), draw)
			var impact := pulse(age, draw - 0.055, draw, draw + settle)
			stretch += Vector2(-0.045, 0.065) * lift + Vector2(0.13, -0.14) * impact
			lean = -0.045 * lift
			offset.y = 0.075 * lift
		"moth":
			# Exactly three wing/body beats, one for each actual contact timestamp.
			var beat := 0.0
			for i in 3:
				var at := Motion.arrival(
					effect,
					Motion.world_point(effect, C.centers("triple", effect.mods, effect.active)[i])
				)
				var tap := pulse(age, maxf(0, at - 0.07), at, at + 0.18)
				beat += tap
				lean += tap * [-0.09, 0.09, -0.05][i]
			stretch += Vector2(0.15, -0.065) * beat
			offset.y = 0.075 * beat
	pose.stretch = Vector2.ONE + (stretch - Vector2.ONE) * amplitude
	pose.lean = lean * amplitude
	pose.offset = offset * amplitude
	return pose


static func apply(
	sprite: Sprite3D,
	camera: Camera3D,
	pose: Dictionary,
	scale: Vector3,
	anchor: Vector3,
	height: float,
	screen_direction: Vector2,
	screen_lateral: Vector2
) -> void:
	var side := -1.0 if screen_direction.x < -0.01 else 1.0
	var facing := (
		screen_direction.normalized()
		if screen_direction.length_squared() > 0.00001
		else Vector2.RIGHT
	)
	if pose.lateral and screen_lateral.length_squared() > 0.00001:
		facing = screen_lateral.normalized()
	var lean: float = pose.lean * side
	var local_basis := Basis(Vector3.FORWARD, lean).scaled(
		Vector3(pose.stretch.x, pose.stretch.y, 1)
	)
	sprite.global_basis = camera.global_basis * local_basis.scaled(scale)
	# Only the artwork moves. Logical feet, attack origin, orbit and hit tests do not.
	var travel: Vector2 = facing * float(pose.offset.x) * height
	travel.y -= float(pose.offset.y) * height
	sprite.global_position = (
		anchor + camera.global_basis.x * travel.x - camera.global_basis.y * travel.y
	)
	sprite.set_meta("action", pose.action)
	sprite.set_meta("attack_pose", pose)
