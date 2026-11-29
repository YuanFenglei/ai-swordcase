extends RefCounted
## Small reusable rounded primitives; all placement follows the existing spherical frame.
var style: RefCounted
var rounded_meshes: Dictionary = {}
var districts: Dictionary = {}
var module_cache: Dictionary = {}
var run_seed := ""


func _init(render_style: RefCounted) -> void:
	style = render_style


func rounded_box(size: Vector3) -> ArrayMesh:
	var key := str(size)
	if rounded_meshes.has(key):
		return rounded_meshes[key]
	var source := BoxMesh.new()
	source.size = size
	source.subdivide_width = 4
	source.subdivide_height = 4
	source.subdivide_depth = 4
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bevel := minf(0.12, minf(size.x, minf(size.y, size.z)) * 0.23)
	var inner := size * 0.5 - Vector3.ONE * bevel
	for index in vertices.size():
		var point := vertices[index]
		var nearest := point.clamp(-inner, inner)
		var normal := (point - nearest).normalized()
		vertices[index] = nearest + normal * bevel
		normals[index] = normal
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	rounded_meshes[key] = mesh
	return mesh


func box(parent: Node3D, size: Vector3, point: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = rounded_box(size)
	instance.material_override = style.environment(color)
	instance.position = point
	parent.add_child(instance)
	return instance


func building(parent: Node3D, size: float, variant: int) -> Node3D:
	var node := Node3D.new()
	node.name = "PaperKiosk"
	parent.add_child(node)
	var p: Resource = style.palette
	var color: Color = p.primary if variant % 2 == 0 else p.secondary
	box(node, Vector3(size, 1.9, size), Vector3(0, 0.95, 0), color)
	box(node, Vector3(size + 0.17, 0.16, size + 0.17), Vector3(0, 1.98, 0), p.paper)
	box(node, Vector3(size * 0.68, 0.09, size * 0.64), Vector3(0, 2.10, 0), p.accent)
	box(node, Vector3(size * 0.8, 0.15, 0.35), Vector3(0, 1.24, size * 0.52), p.accent)
	for x in [-0.25, 0.25]:
		box(node, Vector3(size * 0.32, 0.63, 0.08), Vector3(x * size, 0.72, size * 0.51), p.paper)
		box(
			node,
			Vector3(size * 0.25, 0.50, 0.09),
			Vector3(x * size, 0.74, size * 0.53),
			p.primary.darkened(0.22)
		)
	box(node, Vector3(size * 0.33, 0.24, size * 0.23), Vector3(size * 0.18, 2.25, 0), p.paper)
	return node


func templates(world: Node3D) -> Array:
	var result: Dictionary = {}
	for node in world.read_model.data.map_nodes:
		if node.has("id"):
			result[int(node.id)] = node
	var current: Dictionary = world.read_model.data.node
	if current.has("id"):
		result[int(current.id)] = current
	return result.values()


func populate(world: Node3D, parent: Node3D, _origin: Vector2, _low_fx: bool) -> void:
	var seed_key = "%s:%s:%s" % [world.read_model.data.seed,
		world.read_model.data.planet, world.read_model.surfaces.generation]
	if seed_key != run_seed or templates(world).size() < districts.size():
		for node in districts.values():
			node.queue_free()
		districts.clear()
		run_seed = seed_key
	for template in templates(world):
		var id = int(template.id)
		if districts.has(id):
			continue
		var group = Node3D.new()
		group.name = "PlanetDistrict_%d" % id
		group.set_meta("node_id", id)
		group.set_meta("point", template.pos)
		parent.add_child(group)
		districts[id] = group
		# Fixed steles and trees are rendered once by paint_view from the
		# collision registry. District groups only retain placement metadata.


func add_model(world: Node3D, parent: Node3D, module: String, point: Vector2) -> Node3D:
	if not module_cache.has(module):
		var fixed = {"AF_micro_home": "house", "AF_tree": "tree", "AF_11_mast": "tower"}
		module_cache[module] = load("res://art/small-planets/scale_b_" + fixed[module] + ".glb")
	var model: Node3D = module_cache[module].instantiate()
	var anchor = Node3D.new()
	anchor.name = module
	anchor.set_meta("source_model", module)
	anchor.set_meta("point", point)
	parent.add_child(anchor)
	anchor.add_child(model)
	# B-profile assets already contain metre-sized vertices; never renormalize them.
	anchor.set_meta("fixed_scale_b", true)
	_register_environment(model)
	world.place(anchor, point)
	return anchor


func _bounds(node: Node3D, parent_transform: Transform3D) -> AABB:
	var transform = parent_transform * node.transform
	var result = AABB()
	var found = false
	if node is MeshInstance3D and node.mesh != null:
		result = transform * node.get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var bounds = _bounds(child, transform)
			if bounds.size.length_squared() > 0:
				result = result.merge(bounds) if found else bounds
				found = true
	return result


func _shade_model(node: Node, colour: Color, tree: bool) -> void:
	if node is MeshInstance3D:
		var original = colour
		if "Structure" in node.name:
			original = style.palette.accent.darkened(0.3) if tree else colour.darkened(0.32)
		elif "Detail" in node.name:
			original = colour.lightened(0.3)
		node.material_override = style.environment(original)
	for child in node.get_children():
		_shade_model(child, colour, tree)


func _register_environment(node: Node) -> void:
	if node is MeshInstance3D:
		for index in node.mesh.get_surface_count():
			var original = node.get_active_material(index)
			var colour = original.albedo_color if original is BaseMaterial3D else Color.WHITE
			var mat = style.environment(colour).duplicate()
			if original is BaseMaterial3D:
				mat.set_shader_parameter("use_vertex_color", original.vertex_color_use_as_albedo)
			style.register_environment(mat, node)
			node.set_surface_override_material(index, mat)
	for child in node.get_children():
		_register_environment(child)
