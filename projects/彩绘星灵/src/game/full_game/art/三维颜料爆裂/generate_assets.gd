extends SceneTree
## Deterministic, closed native meshes. No raster planes or external art dependency.
const DEST := "res://full_game/art/三维颜料爆裂/"
const ASSETS := ["颜料弹体", "爆裂核心", "喷溅瓣", "液滴"]


func _initialize() -> void:
	for kind in ASSETS.size():
		var mesh := make_mesh(kind)
		var error := ResourceSaver.save(mesh, DEST + ASSETS[kind] + ".tres")
		if error != OK:
			push_error("Mesh save failed: " + ASSETS[kind])
			quit(1)
			return
	print("Generated four closed volumetric paint meshes")
	quit()


static func shape(kind: int, theta: float, phi: float) -> Vector3:
	var radial := sin(theta)
	var up := cos(theta)
	var direction := Vector3(radial * cos(phi), up, radial * sin(phi))
	match kind:
		0:
			var ripple := 1.0 + 0.045 * sin(phi * 3.0 + up * 4.0) * radial
			return direction * Vector3(0.17, 0.21, 0.17) * ripple
		1:
			var lobe := 1.0 + 0.16 * sin(phi * 5.0 + up * 3.0) * radial
			lobe += 0.1 * cos(theta * 6.0 + phi * 2.0) * radial
			return direction * lobe
		2:
			var progress := (up + 1.0) * 0.5
			var width := radial * (0.09 + 0.16 * progress)
			var curl := 0.12 * progress * progress
			return Vector3(width * cos(phi) + curl, progress, width * sin(phi) * 0.78)
		_:
			var taper := 1.0 - up * 0.35
			return Vector3(direction.x * 0.065 * taper, up * 0.12, direction.z * 0.065 * taper)


static func make_mesh(kind: int) -> ArrayMesh:
	var segments := 24 if kind == 1 else 16
	var rings := 14 if kind == 1 else 12
	var vertices := PackedVector3Array([shape(kind, 0.0, 0.0)])
	var indices := PackedInt32Array()
	for ring in range(1, rings):
		for segment in segments:
			vertices.append(shape(kind, PI * ring / rings, TAU * segment / segments))
	var bottom := vertices.size()
	vertices.append(shape(kind, PI, 0.0))
	for segment in segments:
		var next := (segment + 1) % segments
		indices.append_array(PackedInt32Array([0, 1 + segment, 1 + next]))
		for ring in range(rings - 2):
			var upper := 1 + ring * segments
			var lower := upper + segments
			indices.append_array(PackedInt32Array([
				upper + segment, lower + segment, upper + next,
				upper + next, lower + segment, lower + next
			]))
		var last := 1 + (rings - 2) * segments
		indices.append_array(PackedInt32Array([last + segment, bottom, last + next]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = smooth_normals(vertices, indices)
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.resource_name = ASSETS[kind]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func smooth_normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for triangle in range(0, indices.size(), 3):
		var a := indices[triangle]
		var b := indices[triangle + 1]
		var c := indices[triangle + 2]
		var normal := -(vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
	for index in normals.size():
		normals[index] = normals[index].normalized()
	return normals
