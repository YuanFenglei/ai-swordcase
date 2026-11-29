extends RefCounted
## Fixed surface samples own disjoint micro-triangles; display and area use the same ownership.
const SPACING := 0.24
var positions := PackedVector3Array()
var normals := PackedVector3Array()
var weights := PackedFloat32Array()
var vertices := PackedVector3Array()
var vertex_normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var sample_ids := PackedInt32Array()
var collision := TriangleMesh.new()
var bounds := AABB()
var area := 0.0
var mesh: ArrayMesh
var buckets: Dictionary = {}


func bake(arrays: Array, transform: Transform3D, exclusions: Array = []) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for i in points.size():
			indices.append(i)
	var faces := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		var a := transform * points[indices[i]]
		var b := transform * points[indices[i + 1]]
		var c := transform * points[indices[i + 2]]
		var normal := -(b - a).cross(c - a).normalized()
		if normal.is_zero_approx():
			continue
		faces.append_array([a, b, c])
		var colour := Color.WHITE
		if arrays[Mesh.ARRAY_COLOR] != null and not arrays[Mesh.ARRAY_COLOR].is_empty():
			colour = arrays[Mesh.ARRAY_COLOR][indices[i]]
		_subdivide(a, b, c, normal, colour, exclusions)
	if not faces.is_empty():
		var collision_arrays := []
		collision_arrays.resize(Mesh.ARRAY_MAX)
		collision_arrays[Mesh.ARRAY_VERTEX] = faces
		var collision_mesh := ArrayMesh.new()
		collision_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, collision_arrays)
		collision = collision_mesh.generate_triangle_mesh()
	if not positions.is_empty():
		bounds = AABB(positions[0], Vector3.ZERO)
		for point in positions:
			bounds = bounds.expand(point)
		bounds = bounds.grow(SPACING)


func _subdivide(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, colour: Color, exclusions: Array) -> void:
	var steps := clampi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / SPACING), 1, 64)
	var ab := (b - a) / float(steps)
	var ac := (c - a) / float(steps)
	for y in steps:
		for x in steps - y:
			var p := a + ab * x + ac * y
			_emit([p, p + ab, p + ac], normal, colour, exclusions)
			if x + y < steps - 1:
				_emit([p + ab, p + ab + ac, p + ac], normal, colour, exclusions)


func _emit(triangle: Array, normal: Vector3, colour: Color, exclusions: Array) -> void:
	var center: Vector3 = (triangle[0] + triangle[1] + triangle[2]) / 3.0
	for box in exclusions:
		if box.has_point(center + normal * 0.001):
			return
	var weight: float = (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]).length() * 0.5
	if weight <= 0.000001:
		return
	var id := positions.size()
	positions.append(center)
	normals.append(normal)
	weights.append(weight)
	area += weight
	var key := Vector3i(center.floor())
	if not buckets.has(key):
		buckets[key] = []
	buckets[key].append(id)
	for point in triangle:
		vertices.append(point)
		vertex_normals.append(normal)
		colors.append(colour)
		sample_ids.append(id)


func nearby(center: Vector3, radius: float) -> Array[int]:
	var result: Array[int] = []
	var low := Vector3i((center - Vector3.ONE * radius).floor())
	var high := Vector3i((center + Vector3.ONE * radius).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				_append_nearby(result, Vector3i(x, y, z), center, radius)
	return result


func _append_nearby(result: Array[int], key: Vector3i, center: Vector3, radius: float) -> void:
	for id in buckets.get(key, []):
		if positions[id].distance_squared_to(center) <= radius * radius:
			result.append(id)


func render_mesh() -> ArrayMesh:
	if mesh != null:
		return mesh
	mesh = ArrayMesh.new()
	if vertices.is_empty():
		return mesh
	var height := maxi(1, ceili(float(positions.size()) / 256.0))
	for id in sample_ids:
		uvs.append(Vector2(float(id % 256) + 0.5, float(id / 256) + 0.5) / Vector2(256, height))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = vertex_normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
