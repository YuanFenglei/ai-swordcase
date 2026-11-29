extends RefCounted
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const REGION_RADIUS := 22.0


static func node_radius(node: Dictionary) -> float:
	# An existing planet retains its saved layout until travel generates the next one.
	return float(node.get("region_radius", 10.0))


static func battle_position(state: Dictionary, point: Vector2, radius: float) -> Vector2:
	if state.get("phase") != "battle":
		return point
	var center := Coordinates.normal(state.node.pos, radius)
	var requested := Coordinates.normal(point, radius)
	var angle := center.angle_to(requested)
	var limit := node_radius(state.node) / radius
	if angle <= limit:
		return point
	return Coordinates.planar(center.slerp(requested, limit / angle), radius)


static func restored(state: Dictionary, point: Vector2, radius: float) -> bool:
	return region_at(state, point, radius) >= 0


static func region_at(state: Dictionary, point: Vector2, radius: float) -> int:
	var regions: Array = state.get("restored", [])
	if regions.is_empty():
		return -1
	var normal := Coordinates.normal(point, radius)
	for i in regions.size():
		var region: Dictionary = regions[i]
		if normal.angle_to(Coordinates.normal(region.pos, radius)) * radius <= float(region.radius) + 0.00001:
			return i
	return -1


static func enemy_path(state: Dictionary, start: Vector2, end: Vector2, radius: float) -> bool:
	if state.get("restored", []).is_empty():
		return true
	var a := Coordinates.normal(start, radius)
	var b := Coordinates.normal(end, radius)
	for region in state.get("restored", []):
		var center := Coordinates.normal(region.pos, radius)
		if crosses_cap(a, b, center, cos(float(region.radius) / radius)):
			return false
	return true


static func crosses_cap(a: Vector3, b: Vector3, center: Vector3, threshold: float) -> bool:
	if maxf(a.dot(center), b.dot(center)) >= threshold:
		return true
	var axis := a.cross(b)
	if axis.length_squared() < 1e-14:
		return a.dot(b) < 0.0
	if axis.cross(a).dot(center) <= 0.0 or b.cross(axis).dot(center) <= 0.0:
		return false
	var height := center.dot(axis.normalized())
	return 1.0 - height * height >= threshold * threshold


static func immune(target: Dictionary) -> bool:
	return (
		bool(target.get("dormant", false)) or bool(target.get("invincible", false))
		or float(target.get("invulnerable", 0.0)) > 0.0 or float(target.get("grace", 0.0)) > 0.00001
	)
