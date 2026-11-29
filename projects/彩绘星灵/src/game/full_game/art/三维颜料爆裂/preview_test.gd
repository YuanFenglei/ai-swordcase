extends SceneTree
## Real Compatibility renderer preview and closed-mesh validation.
const Visual = preload("res://full_game/paint_burst_visual.gd")
const Style = preload("res://full_game/render_style.gd")
const Generator = preload("res://full_game/art/三维颜料爆裂/generate_assets.gd")
var failures: Array[String] = []
var geometry: Array = []


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for kind in 4:
		validate_mesh(load(Generator.DEST + Generator.ASSETS[kind] + ".tres"), kind)
	if DisplayServer.get_name() != "headless":
		await preview()
	var report := {
		"geometry": geometry, "failures": failures,
		"gpu": DisplayServer.get_name() != "headless", "mobile": "not tested"
	}
	var output := ProjectSettings.globalize_path("res://../../_local/paint-burst-assets")
	DirAccess.make_dir_recursive_absolute(output)
	var file := FileAccess.open(output + "/qa.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)


func validate_mesh(mesh: ArrayMesh, kind: int) -> void:
	var data := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var edges := {}
	var volume := 0.0
	for offset in range(0, indices.size(), 3):
		var a := indices[offset]
		var b := indices[offset + 1]
		var c := indices[offset + 2]
		var cross := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if cross.length_squared() < 0.000000000001:
			failures.append("degenerate triangle " + str(kind))
		volume -= vertices[a].dot(vertices[b].cross(vertices[c])) / 6.0
		for pair in [[a, b], [b, c], [c, a]]:
			var key := str(mini(pair[0], pair[1])) + ":" + str(maxi(pair[0], pair[1]))
			edges[key] = int(edges.get(key, 0)) + 1
	for key in edges:
		if edges[key] != 2:
			failures.append("non-manifold edge " + str(kind))
	for normal in normals:
		if absf(normal.length() - 1.0) > 0.001:
			failures.append("invalid normal " + str(kind))
	if volume <= 0.0:
		failures.append("invalid signed volume " + str(kind))
	geometry.append({"asset": Generator.ASSETS[kind], "triangles": indices.size() / 3,
		"bounds_m": str(mesh.get_aabb().size), "volume_m3": volume, "closed_edges": edges.size()})


func preview() -> void:
	root.size = Vector2i(960, 720)
	var scene := Node3D.new()
	root.add_child(scene)
	var style := Style.new()
	var world_environment := WorldEnvironment.new()
	world_environment.environment = Environment.new()
	world_environment.environment.background_mode = Environment.BG_COLOR
	world_environment.environment.background_color = Color("e8eee9")
	world_environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_environment.environment.ambient_light_color = Color.WHITE
	world_environment.environment.ambient_light_energy = 0.35
	scene.add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -38, 0)
	light.shadow_enabled = true
	scene.add_child(light)
	add_box(scene, Vector3(8, 0.1, 8), Vector3(0, -0.15, 0), style.surface(Color("bcc8ae")))
	add_box(scene, Vector3(3, 3.2, 0.2), Vector3(0, 1.5, -0.65), style.surface(Color("d5d2c9")))
	var visual := Visual.new()
	scene.add_child(visual)
	visual.setup(style)
	var projectile := MeshInstance3D.new()
	projectile.mesh = visual.projectile_mesh()
	projectile.material_override = visual.material(Color("87c993"))
	projectile.position = Vector3(-1.55, 1.2, 0.6)
	projectile.scale = Vector3.ONE * 1.6
	scene.add_child(projectile)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 5.0
	camera.current = true
	var directions: Array = []
	for index in 96:
		var direction := visual.sample_direction([], index, 96)
		direction.z = absf(direction.z)
		directions.append(direction.normalized())
	var event := {"id": "preview", "position": Vector3(0, 1.5, -0.5),
		"normal": Vector3.FORWARD * -1.0, "color": 4, "started": 0.0, "directions": directions}
	check_playback(visual, event)
	var output := ProjectSettings.globalize_path("res://../../_local/paint-burst-assets")
	DirAccess.make_dir_recursive_absolute(output)
	for angle in 2:
		camera.position = Vector3(4.3 if angle == 0 else -4.0, 3.2, 6.5 if angle == 0 else 3.7)
		camera.look_at(Vector3(0, 1.45, 0))
		for frame in 3:
			visual.update_bursts([event], [0.07, 0.19, 0.38][frame])
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output + "/burst-" + str(angle) + "-" + str(frame) + ".png")
	visual.update_bursts([], 1.0)
	await process_frame
	if not visual.bursts.is_empty():
		failures.append("expired burst leaked")


func check_playback(visual: Node3D, event: Dictionary) -> void:
	var snapshot := event.duplicate(true)
	visual.update_bursts([event], 0.19)
	var original: Transform3D = visual.bursts.preview.petals.get_instance_transform(0)
	visual.update_bursts([event], 0.19)
	if visual.bursts.preview.petals.get_instance_transform(0) != original:
		failures.append("paused clock changed visual pose")
	visual.update_bursts([event], 0.38)
	visual.update_bursts([event], 0.19)
	if visual.bursts.preview.petals.get_instance_transform(0) != original:
		failures.append("rewound clock did not restore pose")
	visual.update_bursts([event], 0.19, true)
	if visual.bursts.preview.petals.visible_instance_count != 12:
		failures.append("low effects density incorrect")
	if event != snapshot:
		failures.append("visual mutated simulation event")
	var changed := event.duplicate(true)
	changed.color = 2
	visual.update_bursts([changed], 0.19)
	if visual.bursts.preview.color != 2:
		failures.append("same id reused old color after load")
	changed.directions[0] = Vector3.UP
	visual.update_bursts([changed], 0.19)
	var changed_pose: Transform3D = visual.bursts.preview.petals.get_instance_transform(0)
	if changed_pose.basis.y.normalized().dot(Vector3.UP) < 0.99:
		failures.append("same id reused old direction after load")


func add_box(parent: Node3D, size: Vector3, position: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
