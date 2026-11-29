extends RefCounted
## Pure obstacle geometry shared by simulation and detached presentation queries.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const Stele = preload("res://full_game/stele.gd")
const WALK_MARGIN := 0.38


static func line_clear(obstacles: Array, start: Vector2, end: Vector2, margin: float = 0.1) -> bool:
	for obstacle in obstacles:
		var closest := Geometry2D.get_closest_point_to_segment(obstacle.pos, start, end)
		if closest.distance_to(obstacle.pos) < float(obstacle.radius) + margin:
			return false
	return true


static func buildings_clear(frames: Array[Transform3D], radius: float, start: Vector2, end: Vector2,
	margin: float = 0.0, allow_exit: bool = false) -> bool:
	var a := Coordinates.position(start, radius, 0.5)
	var b := Coordinates.position(end, radius, 0.5)
	return _blocking_frame(frames, _building_box(margin), a, b, allow_exit) < 0


static func _building_box(margin: float) -> AABB:
	var half := Stele.HALF_WIDTH + margin
	return AABB(Vector3(-half, -2, -half), Vector3(half * 2.0, 9, half * 2.0))


static func _blocking_frame(frames: Array[Transform3D], box: AABB, a: Vector3, b: Vector3,
	allow_exit: bool) -> int:
	for index in frames.size():
		var inverse := frames[index]
		var first := inverse * a
		var last := inverse * b
		if not box.has_point(first) and box.intersects_segment(first, last) == null:
			continue
		# Resident bosses wake inside the core. They can walk out before taking aim.
		if allow_exit and box.has_point(first) and Vector2(last.x, last.z).length_squared() > Vector2(
			first.x, first.z).length_squared():
			continue
		return index
	return -1


static func slide_buildings(frames: Array[Transform3D], radius: float, start: Vector2, end: Vector2) -> Vector2:
	var a := Coordinates.position(start, radius, 0.5)
	var b := Coordinates.position(end, radius, 0.5)
	var box := _building_box(WALK_MARGIN)
	var index := _blocking_frame(frames, box, a, b, true)
	if index < 0:
		return end
	var inverse := frames[index]
	var first := inverse * a
	if box.has_point(first):
		return start
	var hit: Vector3 = box.intersects_segment(first, inverse * b)
	if is_equal_approx(hit.y, box.position.y) or is_equal_approx(hit.y, box.end.y):
		return start
	var axis := Vector3.RIGHT * signf(hit.x) if absf(hit.x) >= absf(hit.z) else Vector3.BACK * signf(hit.z)
	var normal := inverse.basis.transposed() * axis
	# The wall plane cuts the sphere in a circle. Keep the endpoint on both surfaces,
	# just outside the face so that the next tick can travel along it in either direction.
	var offset := box.end.x + 0.0001
	var along := b.slide(normal).normalized() * sqrt(b.length_squared() - offset * offset)
	return Coordinates.planar_near(normal * offset + along, radius, start)
