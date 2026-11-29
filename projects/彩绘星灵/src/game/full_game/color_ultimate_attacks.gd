extends RefCounted
## Direct coloured damage and forced movement; no brush effects, ground paint or view state.
const Rules = preload("res://full_game/color_ultimate_rules.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const Protection = preload("res://full_game/paint_protection.gd")
const Entry = preload("res://full_game/enemy_entry.gd")


static func release(state: Dictionary, spatial: Spatial, damage: Callable, color: int,
	source: int, origin: Vector2, direction: Vector2) -> Dictionary:
	var first := _nearest(state.enemies, spatial, origin, Rules.BLUE_FIRST_RANGE, {}, origin)
	var center := _center(first, spatial, origin, direction)
	var points: Array[Vector2] = []
	var radius := 0.0
	var duration := 0.0
	match color:
		0:
			radius = Rules.RED_RADIUS
			points = _strike_area(state.enemies, spatial, damage, center)
		1:
			radius = Rules.YELLOW_RADIUS
			duration = Rules.YELLOW_DURATION
			state.color_ultimate_field = {"center": center, "source": source, "round": int(state.color_ultimate_round),
				"planet": int(state.planet), "started": float(state.elapsed), "remaining": duration, "pulses": 0}
		2:
			points = _chain(state.enemies, spatial, damage, origin, first)
	var hits := points.size()
	if points.is_empty():
		points.append(center)
	if not origin.is_equal_approx(center):
		direction = origin.direction_to(center)
	return {"id": Rules.IDS[color], "color": color, "source": source, "origin": origin,
		"direction": direction, "center": center, "radius": radius, "duration": duration,
		"points": points, "hits": hits, "round": int(state.color_ultimate_round)}


static func tick_field(state: Dictionary, dt: float, spatial: Spatial, damage: Callable) -> void:
	var field: Dictionary = state.get("color_ultimate_field", {})
	if field.is_empty():
		return
	if int(field.planet) != int(state.planet):
		state.erase("color_ultimate_field")
		return
	field.remaining = maxf(0.0, float(field.remaining) - dt)
	var age := Rules.YELLOW_DURATION - float(field.remaining)
	var due := mini(Rules.YELLOW_PULSES, floori((age + Rules.EPSILON) / Rules.YELLOW_PULSE))
	while int(field.pulses) < due:
		field.pulses = int(field.pulses) + 1
		_pulse(state.enemies, spatial, damage, field.center)
	if float(field.remaining) <= Rules.EPSILON:
		state.erase("color_ultimate_field")


static func _center(first: Dictionary, spatial: Spatial, origin: Vector2, direction: Vector2) -> Vector2:
	if not first.is_empty():
		return first.pos
	var ahead := origin + direction * (Rules.BLUE_FIRST_RANGE * 0.5)
	if not spatial.line_clear(origin, ahead):
		return origin
	return spatial.constrain_motion(origin, ahead)


static func _strike_area(enemies: Array, spatial: Spatial, damage: Callable, center: Vector2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for enemy in enemies.duplicate():
		if _reachable(enemy, spatial, center, Rules.RED_RADIUS):
			points.append(enemy.pos)
			damage.call(enemy, Rules.RED_DAMAGE, 0, center)
	return points


static func _pulse(enemies: Array, spatial: Spatial, damage: Callable, center: Vector2) -> void:
	for enemy in enemies.duplicate():
		if not _reachable(enemy, spatial, center, Rules.YELLOW_RADIUS):
			continue
		if not bool(enemy.get("boss", false)):
			var position: Vector2 = enemy.pos
			var requested := position.move_toward(center, Rules.YELLOW_PULL)
			enemy.pos = spatial.constrain_enemy_motion(position, requested)
		damage.call(enemy, Rules.YELLOW_DAMAGE, 1, center)


static func _chain(enemies: Array, spatial: Spatial, damage: Callable, origin: Vector2,
	first: Dictionary) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var seen := {}
	var current := first
	for index in Rules.BLUE_MAX_HITS:
		if current.is_empty():
			break
		var previous: Vector2 = origin if points.is_empty() else points.back()
		var point: Vector2 = current.pos
		points.append(point)
		seen[int(current.id)] = true
		damage.call(current, Rules.BLUE_DAMAGE * pow(Rules.BLUE_FALLOFF, index), 2, previous)
		if index < Rules.BLUE_MAX_HITS - 1:
			current = _nearest(enemies, spatial, point, Rules.BLUE_JUMP_RANGE, seen, origin)
	return points


static func _nearest(enemies: Array, spatial: Spatial, from: Vector2, distance: float,
	seen: Dictionary, origin: Vector2) -> Dictionary:
	var result := {}
	var best := distance * distance
	for enemy in enemies:
		var position: Vector2 = enemy.pos
		var squared := from.distance_squared_to(position)
		if (seen.has(int(enemy.id)) or squared > best or not _vulnerable(enemy)
			or origin.distance_squared_to(position) > Rules.BLUE_MAX_RANGE * Rules.BLUE_MAX_RANGE):
			continue
		if squared == best and not result.is_empty() and int(enemy.id) >= int(result.id):
			continue
		if spatial.line_clear(from, position):
			best = squared
			result = enemy
	return result


static func _reachable(enemy: Dictionary, spatial: Spatial, from: Vector2, distance: float) -> bool:
	return (_vulnerable(enemy) and from.distance_squared_to(enemy.pos) <= distance * distance
		and spatial.line_clear(from, enemy.pos))


static func _vulnerable(enemy: Dictionary) -> bool:
	return float(enemy.hp) > 0.0 and not Entry.locked(enemy) and not Protection.immune(enemy)
