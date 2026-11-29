extends RefCounted
## Walkable perimeter samples form a small visibility graph on the sphere.
const Protection = preload("res://full_game/paint_protection.gd")
const Coords = Protection.Coordinates
const SAMPLES := 16
var _stamp := 0
var _centers: Array[Vector3] = []
var _limits: Array[float] = []
var _points: Array[Vector3] = []
var _rings: Array[PackedInt32Array] = []
var _links: Array[PackedInt32Array] = []
var _fields: Dictionary = {}
var _surfaces: RefCounted


func prepare(regions: Array, surfaces: RefCounted) -> void:
	var radius: float = surfaces.radius
	var stamp := hash([regions, radius, surfaces.generation])
	if stamp == _stamp and not _rings.is_empty():
		return
	_stamp = stamp
	_surfaces = surfaces
	_centers.clear()
	_limits.clear()
	_points.clear()
	_rings.clear()
	_links.clear()
	_fields.clear()
	for region in regions:
		_centers.append(Coords.normal(region.pos, radius))
		_limits.append(cos(float(region.radius) / radius))
	for region in regions:
		var frame := Coords.frame(region.pos, radius).basis
		var ring := PackedInt32Array()
		for i in SAMPLES:
			var offset := Vector2.from_angle(i * TAU / SAMPLES) * (float(region.radius) + 1.3)
			var normal := (frame * Coords.normal(offset, radius)).normalized()
			if _clear(normal, normal):
				ring.append(_points.size())
				_points.append(normal)
		_rings.append(ring)


func _clear(a: Vector3, b: Vector3) -> bool:
	for i in _centers.size():
		if Protection.crosses_cap(a, b, _centers[i], _limits[i]):
			return false
	return _surfaces.walk_clear(Coords.planar(a, _surfaces.radius), Coords.planar(b, _surfaces.radius))


func _connect_points() -> void:
	if not _links.is_empty():
		return
	for i in _points.size():
		_links.append(PackedInt32Array())
		for j in i:
			if _clear(_points[i], _points[j]):
				_links[i].append(j)
				_links[j].append(i)


func _field(key: int, goal: Vector3, radius: float) -> Dictionary:
	var field: Dictionary = _fields.get(key, {})
	if not field.is_empty() and goal.distance_to(field.goal) * radius < 0.75:
		return field
	_connect_points()
	var costs := PackedFloat64Array()
	var onward := PackedInt32Array()
	var pending := PackedInt32Array()
	for i in _points.size():
		costs.append(_points[i].angle_to(goal) if _clear(_points[i], goal) else INF)
		onward.append(-1)
		pending.append(i)
	while not pending.is_empty():
		var best := 0
		for j in range(1, pending.size()):
			if costs[pending[j]] < costs[pending[best]]:
				best = j
		var u := pending[best]
		if is_inf(costs[u]):
			break
		pending.remove_at(best)
		for v in _links[u]:
			var cost := costs[u] + _points[u].angle_to(_points[v])
			if cost < costs[v]:
				costs[v] = cost
				onward[v] = u
	field = {"goal": goal, "costs": costs, "onward": onward}
	_fields[key] = field
	return field


func _waypoint(start: Vector3, goal: Vector3, key: int, radius: float) -> Vector3:
	var field := _field(key, goal, radius)
	var best := -1
	var shortest := INF
	for i in _points.size():
		var cost: float = start.angle_to(_points[i]) + field.costs[i]
		if cost < shortest and _clear(start, _points[i]):
			shortest = cost
			best = i
	if best < 0:
		return start
	if start.distance_to(_points[best]) * radius < 0.02:
		var next: int = field.onward[best]
		return _points[next] if next >= 0 else goal
	return _points[best]


func next_step(origin: Vector2, target: Vector2, guard_ring: int, id: int, radius: float, step: float) -> Vector2:
	var start := Coords.normal(origin, radius)
	var goal := Coords.normal(target, radius)
	var key := -1
	if guard_ring >= 0 and not _rings[guard_ring].is_empty():
		var ring := _rings[guard_ring]
		key = ring[posmod(id, ring.size())]
		goal = _points[key]
	var next := goal if _clear(start, goal) else _waypoint(start, goal, key, radius)
	# A closed chain can separate hemispheres. Guard a reachable side of the same stele.
	if guard_ring >= 0 and next == start and start.distance_to(goal) * radius > 0.02:
		var nearest := INF
		for i in _rings[guard_ring]:
			var gap := start.distance_squared_to(_points[i])
			if gap < nearest and _clear(start, _points[i]):
				nearest = gap
				next = _points[i]
	var distance := start.angle_to(next) * radius
	if distance < 0.0001:
		return origin
	return Coords.planar_near(start.slerp(next, minf(step / distance, 1.0)), radius, origin)
