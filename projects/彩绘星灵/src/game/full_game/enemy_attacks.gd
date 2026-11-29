extends RefCounted
## Pure, serializable attack geometry shared by damage, escape checks and rendering.
const WALK_SPEED := 5.24
const PLAYER_RADIUS := 0.38


static func create(
	kind: String, origin: Vector2, target: Vector2, boss: bool = false
) -> Dictionary:
	var direction := origin.direction_to(target)
	if direction.is_zero_approx():
		direction = Vector2.UP
	var attack := {
		"kind": kind,
		"origin": origin,
		"target": target,
		"direction": direction,
		"age": 0.0,
		"delay": 1.2,
		"duration": 0.1,
		"recover": 1.0,
		"hit": false,
		"radius": 3.0 if boss else 2.1,
		"width": 0.65,
		"range": 8.0,
		"angle": deg_to_rad(55),
		"gap": deg_to_rad(65),
		"speed": 3.0,
		"resolved": false
	}
	match kind:
		"fan":
			attack.radius = 4.0 if boss else 2.2
			attack.angle = deg_to_rad(65 if boss else 50)
			attack.target = origin
		"heavy_fan":
			attack.radius = 3.6
			attack.angle = deg_to_rad(65)
			attack.target = origin
			attack.recover = 1.5
		"dash":
			attack.range = 10.0 if boss else 7.0
			attack.target = origin + direction * attack.range
			attack.duration = 0.55
			attack.recover = 1.2
		"shot":
			attack.duration = 4.0
			attack.radius = 0.45
			attack.range = 12.0
			attack.recover = 0.8
		"stamp":
			attack.delay = 1.4
			attack.recover = 1.2
		"gap_ring":
			attack.delay = 1.8
			attack.duration = 2.0
			attack.radius = 8.0
			attack.width = 0.55
			attack.target = origin
			attack.recover = 1.4
	return attack


static func direction_to(attack: Dictionary, point: Vector2) -> Vector2:
	return Vector2(attack.origin).direction_to(point)


static func extent(attack: Dictionary, age: float) -> float:
	return clampf((age - float(attack.delay)) / float(attack.duration), 0, 1)


static func projectile_position(attack: Dictionary, age: float) -> Vector2:
	return (
		Vector2(attack.origin)
		+ Vector2(attack.direction) * maxf(0, age - float(attack.delay)) * float(attack.speed)
	)


static func footprint(attack: Dictionary, point: Vector2, padding: float = 0.0) -> bool:
	var relative := point - Vector2(attack.origin)
	match str(attack.kind):
		"fan", "heavy_fan":
			return (
				relative.length() <= float(attack.radius) + padding
				and (
					relative.length() <= padding
					or (
						absf(relative.angle_to(attack.direction))
						<= float(attack.angle) + padding / maxf(relative.length(), 0.1)
					)
				)
			)
		"dash":
			return (
				(
					Geometry2D
					. get_closest_point_to_segment(point, attack.origin, attack.target)
					. distance_to(point)
				)
				<= float(attack.width) + padding
			)
		"stamp":
			return point.distance_to(attack.target) <= float(attack.radius) + padding
		"gap_ring":
			return (
				relative.length() <= float(attack.radius) + float(attack.width) + padding
				and (
					absf(relative.angle_to(attack.direction))
					>= float(attack.gap) - padding / maxf(relative.length(), 0.1)
				)
			)
		"shot":
			var end := Vector2(attack.origin) + Vector2(attack.direction) * float(attack.range)
			return (
				Geometry2D.get_closest_point_to_segment(point, attack.origin, end).distance_to(
					point
				)
				<= float(attack.radius) + padding
			)
	return false


static func touches(
	attack: Dictionary, point: Vector2, before: float, after: float, padding: float = PLAYER_RADIUS
) -> bool:
	if after < float(attack.delay) or before > float(attack.delay) + float(attack.duration):
		return false
	if not footprint(attack, point, padding):
		return false
	match str(attack.kind):
		"shot":
			var a := projectile_position(attack, before)
			var b := projectile_position(attack, after)
			return (
				Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point)
				<= float(attack.radius) + padding
			)
		"gap_ring":
			var distance := point.distance_to(attack.origin)
			var inner := (
				extent(attack, before) * float(attack.radius) - float(attack.width) - padding
			)
			var outer := (
				extent(attack, after) * float(attack.radius) + float(attack.width) + padding
			)
			return distance >= inner and distance <= outer
		"dash":
			var a := Vector2(attack.origin).lerp(attack.target, extent(attack, before))
			var b := Vector2(attack.origin).lerp(attack.target, extent(attack, after))
			return (
				Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point)
				<= float(attack.width) + padding
			)
	return before <= float(attack.delay) and after >= float(attack.delay)


static func escape_path(start: Vector2, hazards: Array, walk_clear: Callable, attack: Dictionary) -> Array[Vector2]:
	# Conservative straight walking witnesses at base speed, including other threats.
	# If no witness exists we defer the attack; never assume dash, jump or invulnerability.
	var horizon := float(attack.delay) + float(attack.duration) + 0.15
	for i in range(33):
		var direction := Vector2.ZERO if i == 32 else Vector2.from_angle(float(i) * TAU / 32.0)
		var path: Array[Vector2] = [start]
		var valid := true
		var point := start
		var clock := 0.0
		while clock < horizon and valid:
			var next := point + direction * WALK_SPEED * 0.1
			valid = walk_clear.call(point, next)
			if touches(attack, next, clock, clock + 0.1):
				valid = false
			for threat in hazards:
				if touches(threat, next, threat.age + clock, threat.age + clock + 0.1):
					valid = false
			path.append(next)
			point = next
			clock += 0.1
		if valid:
			return path
	return []
