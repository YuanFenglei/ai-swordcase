extends RefCounted
## Builds scene records from the supplied random stream; never attaches or advances a world.
const C = preload("res://full_game/catalog.gd")
const Protection = preload("res://full_game/paint_protection.gd")
const SPECIES_POOL = ["fox", "bird", "ray", "squirrel", "turtle", "moth"]


static func nodes(planet: int, rng: RandomNumberGenerator, radius: float) -> Array:
	var nodes: Array = []
	var rotation = rng.randf() * TAU
	# Adjacent centres on this latitude subtend exactly two region radii at the planet core.
	var ring_distance := radius * asin(sin(Protection.REGION_RADIUS / radius) / sin(PI / 7.0))
	# Rotate the whole layout so the first stele keeps its 32–45 m approach from landing.
	var first := Vector2.from_angle(rotation)
	var axis := Vector3.UP.cross(Vector3(first.x, 0.0, first.y)).normalized()
	var tilt := Basis(axis, (rng.randf_range(32.0, 45.0) - ring_distance) / radius)
	for i in 7:
		var angle = rotation + float(i) * TAU / 7.0
		var normal := Protection.Coordinates.normal(Vector2.from_angle(angle) * ring_distance, radius)
		var origin := Protection.Coordinates.planar(tilt * normal, radius)
		var color = rng.randi_range(0, 5)
		var kind = "boss" if i == 6 else "normal"
		nodes.append(
			{
				"id": (int(planet) - 1) * 7 + i,
				"title": "最终彩碑" if i == 6 else "彩碑 %d" % (i + 1),
				"type": kind,
				"pos": origin,
				"region_radius": Protection.REGION_RADIUS,
				"charge": 0.0,
				"schemes":
				[
					{
						"color": color,
						"species": SPECIES_POOL[color],
						"label": C.COLOR_NAMES[color] + "色核心"
					}
				],
				"locked": {},
				"supplies": [], # Empty v3 compatibility field; pigment supply is retired.
				"obstacles": [],
				"cleared": false,
				"reward_claimed": false,
				"rest_pos": origin,
				"risk": "Boss沉睡中；激活后苏醒" if i == 6 else "彩碑守卫；周围持续来敌",
				"branch": 0
			}
		)
	return nodes


static func ecology_position(node: Dictionary, original: Vector2) -> Vector2:
	var point = original
	if point.distance_to(node.pos) > 11.0:
		point = node.pos + (point - node.pos).normalized() * 11.0
	if ecology_legal(node, point):
		return point
	for ring in range(1, 49):
		for i in 32:
			var candidate = point + Vector2.from_angle(float(i) * TAU / 32.0) * float(ring) * 0.25
			if ecology_legal(node, candidate):
				return candidate
	return node.pos + Vector2(0, -3)

static func ecology_legal(node: Dictionary, point: Vector2) -> bool:
	if point.distance_to(node.pos) < 2.0 or point.distance_to(node.pos) > 11.0:
		return false
	if point.distance_to(node.pos + Vector2(1.5, 1.5)) < 1.0:
		return false
	# Keep the south approach corridor clear of tall decoration.
	var relative = point - Vector2(node.pos)
	if relative.y > 0 and absf(relative.x) < 0.75:
		return false
	for obstacle in node.get("obstacles", []):
		if point.distance_to(obstacle.pos) < float(obstacle.radius) + 0.5:
			return false
	return true
