extends RefCounted
## Deterministic, display-only shrub sites in completed normal stele districts.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const TREE_CLEAR_CHORD := 24.0
const SHRUB_MARGIN := 0.95
const SHRUB_SPACING := 2.65

var centres: Array[Vector3] = []
var districts: Array[Dictionary] = []
var obstacles := PackedVector3Array()
var creek_origins := PackedVector2Array()
var selected: Array[Vector2] = []
var terrain: Image
var radius: float


func _init(world: Node3D, templates: Array) -> void:
	radius = world.game.radius
	var state: Dictionary = world.read_model.data
	for region in state.get("restored", []):
		var stele_id: int = int(region.get("id", -1))
		if stele_id < 0:
			continue
		for template in templates:
			if int(template.id) == stele_id and template.type != "boss":
				centres.append(Coordinates.position(region.pos, radius))
				districts.append(template)
				break
	if districts.is_empty():
		return
	if world.game.planet_material.get_shader_parameter("use_ground_texture"):
		terrain = world.style.ground_image()
	for template in templates:
		creek_origins.append(template.pos)
		_keep_clear(template.pos, 3.45)
		_keep_clear(template.get("rest_pos", template.pos), 2.5)
		for supply in template.get("supplies", []):
			_keep_clear(supply.pos, 1.12)
	for item in world.read_model.surfaces.surfaces.values():
		var bounds: AABB = item.geometry.bounds
		var placement: Transform3D = item.transform
		var mid := Coordinates.planar(placement * bounds.get_center(), radius)
		_keep_clear(mid, Vector2(bounds.size.x, bounds.size.z).length() * 0.65)
	for deco in state.get("ecology", []):
		_keep_clear(deco.pos, 1.2 if deco.get("boss", false) else 0.85)


func replace_tree(index: int, point: Vector2) -> bool:
	if index % 2 == 0 or centres.is_empty():
		return false
	var world_point := Coordinates.position(point, radius)
	for centre in centres:
		if world_point.distance_squared_to(centre) <= TREE_CLEAR_CHORD * TREE_CLEAR_CHORD:
			return true
	return false


func shrub_sites(
	seed_key: String, footprints: PackedVector3Array, shrubs: Array[Vector2], low_fx: bool
) -> Array[Vector2]:
	if districts.is_empty():
		return selected
	# Large grass clumps, rocks, structures and shrub silhouettes stay separate.
	for point in shrubs:
		_keep_clear(point, 0.72)
	for mark in footprints:
		if mark.z >= 0.50:
			obstacles.append(mark)
	var limit := 4 if low_fx else 7
	for district in districts:
		var rng := RandomNumberGenerator.new()
		# JSON can deserialize integer IDs as floats; normalize before deriving the seed.
		rng.seed = hash("%s:%d:restored-shrub-sites" % [seed_key, int(district.id)])
		var count := 0
		for _candidate in 240:
			var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.5, 20.0)
			# Keep the existing approach to the stele open.
			if offset.y > 0.0 and absf(offset.x) < 1.65:
				continue
			var point: Vector2 = district.pos + offset
			if _clear_site(point):
				selected.append(point)
				count += 1
				if count >= limit:
					break
	return selected


func _clear_site(point: Vector2) -> bool:
	for obstacle in obstacles:
		var separation := obstacle.z + SHRUB_MARGIN
		if point.distance_squared_to(Vector2(obstacle.x, obstacle.y)) < separation * separation:
			return false
	for planted in selected:
		if point.distance_squared_to(planted) < SHRUB_SPACING * SHRUB_SPACING:
			return false
	for start in creek_origins:
		var relative := point - start
		if absf(relative.x) > 10.0 or relative.y < 0.0 or relative.y > 6.0:
			continue
		for segment in 16:
			var bank := Geometry2D.get_closest_point_to_segment(relative, _creek(segment), _creek(segment + 1))
			var gap := SHRUB_MARGIN + 0.48
			if relative.distance_squared_to(bank) < gap * gap:
				return false
	if not _grass(Coordinates.normal(point, radius)):
		return false
	for index in 8:
		var edge := point + Vector2.from_angle(float(index) * TAU / 8.0) * SHRUB_MARGIN
		if not _grass(Coordinates.normal(edge, radius)):
			return false
	return true


func _keep_clear(point: Vector2, margin: float) -> void:
	obstacles.append(Vector3(point.x, point.y, margin))


func _creek(segment: int) -> Vector2:
	# Same ribbon as World._build_static(), sampled as actual line segments.
	return Vector2(float(segment) - 8.0, sin(float(segment) * 0.55) * 1.2 + 3.0)


func _grass(up: Vector3) -> bool:
	if terrain == null or terrain.is_empty():
		return asin(absf(up.x)) * radius > 1.62
	if absf(up.z) > 0.96:
		return false
	var u := atan2(-up.y, up.x) / TAU + 0.5
	var v := acos(clampf(up.z, -1.0, 1.0)) / PI
	var width := terrain.get_width()
	var height := terrain.get_height()
	var pixel := terrain.get_pixel(posmod(floori(u * width), width), clampi(floori(v * height), 0, height - 1))
	# Same grass colour direction as the shader; reject mint streams and sandy paths.
	return pixel.g > pixel.r + 0.035 and pixel.r > pixel.b + 0.09
