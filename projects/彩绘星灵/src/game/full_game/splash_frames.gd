extends RefCounted
## Asset choices and UV projection. Cosmetic sequences never consume gameplay randomness.
const C = preload("res://full_game/catalog.gd")
const Motion = preload("res://full_game/brush_motion.gd")
static var config: Dictionary = JSON.parse_string(
	FileAccess.get_file_as_string("res://full_game/art/颜料攻击/manifest.json"))


static func asset(effect: Dictionary, part: int = 0) -> String:
	var pool: Array = config.pools.get(effect.brush, [])
	if pool.is_empty():
		return ""
	var sequence := int(effect.get("visual_variant", effect.get("round", 0)))
	return str(pool[posmod(sequence + part, pool.size())])


static func frame(effect: Dictionary, id: String, part: int = 0) -> int:
	var entry: Dictionary = config.assets[id]
	var start := contact_start(effect, part)
	var progress := clampf((float(effect.age) - start) / frame_span(effect), 0.0, 1.0)
	return mini(int(entry.end_frame), int(progress * (int(entry.end_frame) + 1)))


static func frame_span(effect: Dictionary) -> float:
	if effect.brush in ["circle", "triple"]:
		return 0.30
	return maxf(0.08, Motion.draw_time(effect) - 0.10)


static func projection(effect: Dictionary, id: String, part: int) -> Transform2D:
	var origin := uv(effect, Vector2.ZERO, id, part)
	return Transform2D(uv(effect, Vector2.RIGHT, id, part) - origin,
		uv(effect, Vector2.DOWN, id, part) - origin, origin)


static func contact_start(effect: Dictionary, part: int = 0) -> float:
	if effect.brush == "circle":
		return Motion.draw_time(effect)
	if effect.brush == "triple":
		return 0.10 + float(part) * 0.26
	return 0.10


static func local_center(effect: Dictionary, part: int = 0) -> Vector2:
	if effect.brush in ["bucket", "vertical"]:
		return Vector2.ZERO
	return C.centers(effect.brush, effect.mods, effect.active)[part]


static func uv(effect: Dictionary, point: Vector2, id: String, part: int = 0) -> Vector2:
	var entry: Dictionary = config.assets[id]
	var g := C.geometry(effect.brush, effect.mods, effect.active)
	var q := Motion.local_point(effect, point) - local_center(effect, part)
	var bounds: Array = entry.bounds
	var source := Vector2.ZERO
	match effect.brush:
		"bucket":
			source.x = q.y / maxf(0.01, float(g.reach)) * float(bounds[2])
			var side := maxf(absf(float(bounds[1])), absf(float(bounds[3])))
			source.y = q.x / maxf(0.01, float(g.reach) * sin(float(g.angle))) * side
		"vertical":
			source = _fit(q, Vector2(g.width, g.reach * 0.5), bounds, g.reach * 0.5)
		"horizontal":
			source = _fit(q, Vector2(g.length, g.width), bounds)
		"ring":
			var radius: float = effect.get("visual_radius", g.ring_radius + g.ring_width)
			source = _fit(q, Vector2.ONE * radius, bounds)
		_:
			var radius: float = g.radius if effect.brush == "circle" else g.point_radius
			source = _fit(q, Vector2.ONE * radius, bounds)
	source = source.rotated(deg_to_rad(float(entry.rotation_degrees)))
	return source / Vector2(1.0, float(entry.frame_size[1]) / float(entry.frame_size[0])) + Vector2(
		entry.anchor[0], entry.anchor[1])


static func _fit(q: Vector2, half_size: Vector2, bounds: Array, offset: float = 0.0) -> Vector2:
	return Vector2(
		lerpf(bounds[0], bounds[2], (q.y - offset) / maxf(0.01, 2.0 * half_size.y) + 0.5),
		lerpf(bounds[1], bounds[3], q.x / maxf(0.01, 2.0 * half_size.x) + 0.5))
