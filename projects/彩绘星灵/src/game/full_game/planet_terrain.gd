extends RefCounted
## Per-planet ground in metres. The spherical chart still owns movement and paint coordinates.
const Coords = preload("res://full_game/paint_coordinates.gd")
const Geometry = preload("res://full_game/spatial_geometry.gd")
const MAX_HEIGHT := 1.55
const ROCK_COUNT := 3
const SURFACE_MEMO_LIMIT := 4096
const NO_SURFACE: Array = []
var radius := 50.0
var rock_points: Array[Vector2] = []
var rock_frames: Array[Transform3D] = []
var _noise: FastNoiseLite
# Planar point -> [surface normal, radius + height]. Placement, culling, projection and paint
# traces query the same points at several lifts within one frame; results stay bit-identical.
var _surface_memo: Dictionary = {}


func setup(state: Dictionary, planet_radius: float) -> void:
	radius = planet_radius
	_surface_memo.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:slopes" % [int(state.seed), int(state.planet)])
	_noise = FastNoiseLite.new()
	_noise.seed = rng.randi()
	_noise.frequency = 0.043
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var clearings := PackedVector3Array([Vector3.UP * radius, Coords.position(Vector2(-3.5, -22), radius)])
	for node in state.map_nodes:
		clearings.append(Coords.position(node.pos, radius))
		for obstacle in node.get("obstacles", []):
			clearings.append(Coords.position(obstacle.pos, radius))
	for attempt in 96:
		var angle := rng.randf_range(0.0, TAU)
		var arc := rng.randf_range(14.0, 23.0) if rock_points.is_empty() else acos(rng.randf_range(-1, 1)) * radius
		var point := Vector2.from_angle(angle) * arc
		var base := Coords.frame(point, radius)
		if _clear_site(base.origin, clearings):
			rock_points.append(point)
			rock_frames.append(base.affine_inverse())
			clearings.append(base.origin)
		if rock_points.size() == ROCK_COUNT:
			break


func _clear_site(point: Vector3, clearings: PackedVector3Array) -> bool:
	for center in clearings:
		if center.distance_squared_to(point) < 13.0 * 13.0:
			return false
	return true


func height(up: Vector3) -> float:
	if _noise == null:
		return 0.0
	var ground := up * radius
	var start_blend := smoothstep(6.0, 15.0, ground.distance_to(Vector3.UP * radius))
	return MAX_HEIGHT * start_blend * smoothstep(-0.22, 0.72, _noise.get_noise_3dv(ground))


func position(point: Vector2, lift := 0.0) -> Vector3:
	var surface: Array = _surface_memo.get(point, NO_SURFACE)
	if surface.is_empty():
		var up := Coords.normal(point, radius)
		surface = [up, radius + height(up)]
		if _surface_memo.size() >= SURFACE_MEMO_LIMIT:
			_surface_memo.clear()
		_surface_memo[point] = surface
	var normal: Vector3 = surface[0]
	return normal * (float(surface[1]) + lift)


func lift_point(flat: Vector3) -> Vector3:
	var up := flat.normalized()
	return flat + up * height(up)


func frame(point: Vector2) -> Transform3D:
	var base := Coords.frame(point, radius)
	base.origin = lift_point(base.origin)
	return base


func surface_normal(up: Vector3) -> Vector3:
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.UP).normalized()
	var ahead := up.cross(side)
	var base := up * radius
	var dx := height((base + side * 0.08).normalized()) - height((base - side * 0.08).normalized())
	var dz := height((base + ahead * 0.08).normalized()) - height((base - ahead * 0.08).normalized())
	return (up - (side * dx + ahead * dz) / 0.16).normalized()


func ground_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 288
	sphere.rings = 143
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# SphereMesh stores latitude rings consecutively. Start at the landing pole (+Y).
	var from_north := vertices[0].y >= vertices[-1].y
	var first := 0 if from_north else vertices.size() - 1
	var end := vertices.size() if from_north else -1
	for index in range(first, end, 1 if from_north else -1):
		var up := vertices[index].normalized()
		vertices[index] = up * (radius + height(up))
		normals[index] = surface_normal(up)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func rocks_clear(start: Vector2, end: Vector2) -> bool:
	return Geometry.buildings_clear(rock_frames, radius, start, end)


func height_image() -> Image:
	# Metre heights sampled at texel centres for wide ground-projected attack meshes.
	var size := Vector2i(256, 128)
	var values := PackedFloat32Array()
	values.resize(size.x * size.y)
	for y in size.y:
		var latitude := (y + 0.5) / size.y * PI
		for x in size.x:
			var angle := ((x + 0.5) / size.x - 0.5) * TAU
			var up := Vector3(sin(latitude) * cos(angle), cos(latitude), sin(latitude) * sin(angle))
			values[y * size.x + x] = height(up)
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, values.to_byte_array())


func _clearance(point: Vector3) -> float:
	return point.length() - radius - height(point.normalized())


func ground_hit(start: Vector3, end: Vector3) -> Dictionary:
	var delta := end - start
	var length_sq := delta.length_squared()
	if length_sq < 0.00000001:
		return {}
	var closest := start + delta * clampf(-start.dot(delta) / length_sq, 0.0, 1.0)
	if closest.length_squared() > (radius + MAX_HEIGHT) * (radius + MAX_HEIGHT):
		return {}
	# Skip empty space above the highest possible hill before testing the surface.
	var length := sqrt(length_sq)
	var axis := delta / length
	var b := start.dot(axis)
	var shell := radius + MAX_HEIGHT + 0.002
	var root := sqrt(maxf(0.0, b * b - start.length_squared() + shell * shell))
	var entry := start + axis * clampf(-b - root, 0.0, length)
	var exit_point := start + axis * clampf(-b + root, 0.0, length)
	var previous := entry
	var last := _clearance(entry)
	var steps := maxi(1, ceili(entry.distance_to(exit_point) / 0.5))
	for step in range(1, steps + 1):
		var point := entry.lerp(exit_point, float(step) / steps)
		var clearance := _clearance(point)
		if last >= -0.00001 and clearance <= 0.00001 and clearance < last:
			for iteration in 12:
				var middle := (previous + point) * 0.5
				if _clearance(middle) > 0.0:
					previous = middle
				else:
					point = middle
			var up := point.normalized()
			return {"surface": "ground", "position": up * (radius + height(up)),
				"normal": surface_normal(up), "actor": 0}
		previous = point
		last = clearance
	return {}
