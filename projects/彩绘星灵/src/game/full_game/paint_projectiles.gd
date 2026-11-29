extends RefCounted
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const State = preload("res://full_game/paint_state.gd")
const STEP := 1.0 / 60.0
const SPEED := 14.0
const DROPLET_COUNT := 96
const SPLASH_RANGE := 2.5
const DROPLET_LIFE := 0.8
const GRAVITY := 9.8
const STAMP_RADIUS := 0.46


static func launch(paint: RefCounted, origin: Vector3, target: Vector3, source: Dictionary) -> void:
	var state: Dictionary = paint.data.paint
	var id := int(state.next_id)
	state.next_id = id + 1
	state.projectiles.append({"id": id, "pos": origin, "velocity": origin.direction_to(target) * SPEED,
		"target": target, "source": int(source.id), "color": int(paint.C.SPECIES[source.species].color),
		"life": origin.distance_to(target) / SPEED + 0.4, "round": int(paint.data.round)})
	paint.dirty = true


static func tick(paint: RefCounted, space: RefCounted, delta: float) -> void:
	if not paint.data.paint.has("bursts"):
		paint.data.paint.bursts = []
	var bursts: Array = paint.data.paint.bursts
	if not bursts.is_empty():
		# An external reader may still hold the previous burst array.
		paint.data.paint.bursts = bursts.filter(
			func(event: Dictionary): return float(paint.data.elapsed) - float(event.started) < 0.7)
	paint.data.paint.accumulator += delta
	var flying: bool = not paint.data.paint.droplets.is_empty() or not paint.data.paint.projectiles.is_empty()
	if flying:
		paint.begin_flight_updates()
	while float(paint.data.paint.accumulator) + 0.0000001 >= STEP:
		paint.data.paint.accumulator = maxf(0.0, float(paint.data.paint.accumulator) - STEP)
		_step(paint, space, "droplets")
		_step(paint, space, "projectiles")
	if flying:
		paint.publish_flight_updates()


static func _step(paint: RefCounted, space: RefCounted, key: String) -> void:
	var items: Array = paint.data.paint[key]
	if items.is_empty():
		return
	var drops := key == "droplets"
	# A collision query may edit the live list. Advance only this substep's original records.
	for item in items.duplicate():
		var hit := _move(item, space, drops)
		if hit.is_empty() and item.life > 0.0:
			continue
		paint.data.paint[key].erase(item)
		if not hit.is_empty():
			_apply_impact(paint, space, item, hit, drops)


static func _move(item: Dictionary, space: RefCounted, drops: bool) -> Dictionary:
	if drops:
		item.velocity -= Vector3(item.pos).normalized() * GRAVITY * STEP
	var end: Vector3 = item.pos + item.velocity * STEP
	if drops and end.distance_to(item.origin) > SPLASH_RANGE:
		end = Vector3(item.origin) + Vector3(item.origin).direction_to(end) * SPLASH_RANGE
		item.life = 0.0
	var hit: Dictionary
	if drops:
		hit = space.trace(item.pos, end)
	else:
		hit = space.trace(item.pos, end, int(item.source))
	item.life -= STEP
	if hit.is_empty() and item.life > 0.0:
		item.pos = end
	return hit


static func _apply_impact(paint: RefCounted, space: RefCounted, item: Dictionary, hit: Dictionary, drops: bool) -> void:
	if drops:
		State.apply_hit(paint, space, hit, item, STAMP_RADIUS)
	else:
		_explode(paint, space, item, hit)


static func _explode(paint: RefCounted, space: RefCounted, bullet: Dictionary, hit: Dictionary) -> void:
	State.apply_hit(paint, space, hit, bullet, STAMP_RADIUS)
	var origin: Vector3 = hit.position + hit.normal * 0.025
	var directions: Array[Vector3] = []
	# Deterministic spherical sampling: no gameplay RNG or rendering-quality dependence.
	for i in DROPLET_COUNT:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / DROPLET_COUNT
		var angle := float(i) * 2.39996323 + float(int(bullet.id) % 17) * 0.13
		var ring := sqrt(maxf(0.0, 1.0 - y * y))
		var direction := Vector3(cos(angle) * ring, y, sin(angle) * ring)
		directions.append(direction)
		paint.data.paint.droplets.append({"pos": origin, "origin": origin,
			"velocity": direction * (3.5 + float(i % 7) * 0.35), "life": DROPLET_LIFE,
			"source": int(bullet.source), "color": int(bullet.color), "round": int(bullet.round)})
	paint.data.paint.explosions = int(paint.data.paint.get("explosions", 0)) + 1
	if not paint.data.paint.has("bursts"):
		paint.data.paint.bursts = []
	paint.data.paint.bursts.append({"id": int(bullet.id), "position": hit.position,
		"normal": hit.normal, "color": int(bullet.color), "started": float(paint.data.elapsed),
		"directions": directions})
	paint.dirty = true
