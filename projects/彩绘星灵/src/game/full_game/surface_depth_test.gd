extends SceneTree
const Patch = preload("res://full_game/surface_patch.gd")
const Style = preload("res://full_game/render_style.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
		# Rendering fixtures freeze simulation explicitly; desktop focus is unrelated.
		if (
			is_instance_valid(game)
			and not game.simulation_enabled
			and (game.paused or game.hud._page == "pause")
		):
			game.hud._resume()
	# Fresh offscreen readback even when the desktop occludes this test window.
	RenderingServer.force_draw(false)
	var path := "res://full_game/evidence/occlusion-" + name + ".png"
	check(
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"capture " + name
	)
	captures.append(path)


func surface_checks() -> void:
	for point in [Vector2.ZERO, Vector2(45, 20), Vector2(-80, -50)]:
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		Patch.append(
			game.world, mesh, point, Vector2(0.6, -0.8), Vector2(14, 4), 0.12, Color.WHITE, 5
		)
		mesh.surface_end()
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var on_shell := true
		var radial := true
		var above_ground := true
		var in_frame := true
		for i in vertices.size():
			on_shell = on_shell and absf(vertices[i].length() - game.radius - 0.12) < 0.0001
			radial = radial and normals[i].dot(vertices[i].normalized()) > 0.9999
			in_frame = (
				in_frame
				and uvs[i].x >= 0.25
				and uvs[i].x <= 0.5
				and uvs[i].y >= 0.5
				and uvs[i].y <= 1.0
			)
		for i in range(0, vertices.size(), 3):
			above_ground = (
				above_ground
				and (
					((vertices[i] + vertices[i + 1] + vertices[i + 2]) / 3.0).length()
					> game.radius + 0.11
				)
			)
		check(vertices.size() > 100, "large patch subdivides at " + str(point))
		check(
			on_shell and radial and above_ground,
			"vertices, normals and triangle interiors follow sphere at " + str(point)
		)
		check(in_frame, "subdivision preserves chosen atlas cell")
		var before := vertices.duplicate()
		game.camera.rotate_y(0.8)
		var rotated := ImmediateMesh.new()
		rotated.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		Patch.append(
			game.world, rotated, point, Vector2(0.6, -0.8), Vector2(14, 4), 0.12, Color.WHITE, 5
		)
		rotated.surface_end()
		check(
			before == rotated.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			"camera cannot rotate a paint patch"
		)
	game.update_camera(0, true)


func effect_checks() -> void:
	for brush in ["bucket", "horizontal", "vertical", "ring", "circle", "triple"]:
		for low in [false, true]:
			game.run.settings.low_fx = low
			game.run.settings.reduce_flash = low
			game.run.data.effects = []
			game.run.paint(brush, Vector2.ZERO, Vector2.UP, 2, 24, 4, 8, -1, false)
			var visible := false
			for age in [0.18, 0.4, 0.7]:
				game.run.data.effects[0].age = age
				var before: Dictionary = game.run.data.duplicate(true)
				game.world.brush_fx.update(game.world, game.run.data.effects, game.run.settings)
				game.world._build_warnings()
				check(before == game.run.data, brush + " drawing leaves rules unchanged")
				var nodes: Array = game.world.brush_fx.styles.nodes.values()
				nodes.append(game.world.brush_fx.splash_node)
				var on_surface := true
				for node in nodes:
					if not node.visible:
						continue
					var vertices: PackedVector3Array = node.mesh.surface_get_arrays(0)[
						Mesh.ARRAY_VERTEX
					]
					for vertex in vertices:
						var altitude: float = vertex.length() - game.radius
						if altitude < 0:
							continue  # hidden placeholder triangles
						visible = true
						on_surface = on_surface and altitude >= 0.10 and altitude <= 0.17
				check(on_surface, brush + " full/low FX never stands vertically")
				var warning_vertices: PackedVector3Array = (
					game.world.warning_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				)
				var warnings_follow := true
				for vertex in warning_vertices:
					if vertex.length() > game.radius:
						warnings_follow = (
							warnings_follow and absf(vertex.length() - game.radius - 0.18) < 0.001
						)
				check(warnings_follow, brush + " friendly damage warnings follow sphere")
			check(
				visible or brush == "ring",
				brush + " actual runtime effect has surface geometry or ring warning"
			)
	game.run.settings.low_fx = false
	game.run.settings.reduce_flash = false


func solid_material(color: Color, transparent: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func marker(parent: Node3D, color: Color, depth: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for x in 64:
		for y in 64:
			if Vector2(x - 32, y - 32).length() < 20:
				image.set_pixel(x, y, color)
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.pixel_size = 0.05
	sprite.position.z = depth
	parent.add_child(sprite)
	var style := Style.new()
	style.sticker(sprite)
	style.actor_foreground(sprite, 5.0)
	return sprite


func read_pixel(viewport: SubViewport, point := Vector2i(128, 128)) -> Color:
	for i in 4:
		await process_frame
	# Fresh offscreen readback even when the desktop occludes this test window.
	RenderingServer.force_draw(false)
	return viewport.get_texture().get_image().get_pixelv(point)


func depth_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 12)
	camera.current = true
	stage.add_child(camera)
	var globe := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 5
	sphere.height = 10
	globe.mesh = sphere
	globe.material_override = solid_material(Color(0.2, 0.2, 0.2))
	stage.add_child(globe)
	var actor := marker(stage, Color.RED, 5.3)
	var blocker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3, 3, 0.4)
	blocker.mesh = box
	blocker.position.z = 7.5
	blocker.material_override = solid_material(Color.BLUE)
	stage.add_child(blocker)
	blocker.hide()
	var clear_actor: Color = await read_pixel(viewport)
	check(
		clear_actor.r > clear_actor.g + 0.4, "GPU fixture: red artwork is visible before occlusion"
	)
	blocker.show()
	var pixel: Color = await read_pixel(viewport)
	check(pixel.b > 0.8 and pixel.r < 0.1, "GPU: building hides actor interior")
	var blocked := viewport.get_texture().get_image()
	var outline_pixels := 0
	for y in 256:
		for x in 256:
			var sample := blocked.get_pixel(x, y)
			if sample.r > 0.7 and sample.g > 0.7:
				outline_pixels += 1
	check(
		outline_pixels > 40 and outline_pixels < 1000,
		"GPU: occluded actor retains only a thin warm outline"
	)
	var regular := Style.new()
	regular.sticker(actor)
	pixel = await read_pixel(viewport)
	check(
		pixel.b > 0.8 and pixel.r < 0.1, "GPU negative control: ordinary depth really is occluded"
	)
	regular.actor_foreground(actor, 5.0)
	blocker.hide()
	var fx := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(3, 3)
	fx.mesh = quad
	fx.position.z = 8.2
	fx.material_override = solid_material(Color(0, 1, 0, 0.75), true)
	stage.add_child(fx)
	pixel = await read_pixel(viewport)
	check(pixel.is_equal_approx(clear_actor), "GPU: transparent 3D FX also stays behind actor")
	var outside: Color = await read_pixel(viewport, Vector2i(170, 170))
	actor.hide()
	var without: Color = await read_pixel(viewport, Vector2i(170, 170))
	check(outside.is_equal_approx(without), "GPU: transparent sprite corners do not cover scenery")
	actor.show()
	blocker.hide()
	fx.hide()
	var nearer := marker(stage, Color.GREEN, 5.6)
	pixel = await read_pixel(viewport)
	check(pixel.g > 0.8 and pixel.r < 0.1, "GPU: nearer 2D actor sorts over farther actor")
	nearer.queue_free()
	actor.position.z = -5.3
	pixel = await read_pixel(viewport)
	check(
		absf(pixel.r - pixel.g) < 0.05 and pixel.r < 0.5,
		"GPU: far-side actor remains hidden by planet"
	)
	viewport.queue_free()
	await process_frame


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/surface_depth.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 851})
	game.run.data.firing = false
	game.run.data.spawn_clock = 10000.0
	game.run.data.waves = []
	game.run.data.enemies = []
	game.run.data.node.obstacles = []
	surface_checks()
	effect_checks()
	await depth_pixels()
	game.run.data.effects = []
	for brush in ["vertical", "circle", "horizontal"]:
		game.run.paint(
			brush,
			Vector2(-2 if brush == "vertical" else 1, 0),
			Vector2.UP,
			2 if brush == "vertical" else 5,
			24,
			4,
			8,
			-1,
			false
		)
		game.run.data.effects.back().age = 0.7 if brush == "circle" else 0.4
	game.run.paint(
		"ring", Vector2.ZERO, Vector2.UP, 1, 24, 4, 8, -1, false, {"target_distance": 3.0}
	)
	game.run.data.effects.back().age = 0.35
	game.run.data.enemies = [
		{
			"id": 9001,
			"archetype": "charger",
			"pos": Vector2(1.5, -1.4),
			"facing": Vector2.DOWN,
			"hp": 70.0,
			"max_hp": 100.0,
			"boss": false,
			"elite": false,
			"bands": [{"color": 2, "end": 0.3}],
			"ai_state": "approach"
		}
	]
	game.run.message = "颜料沿球面展开 · 实体遮挡保留角色轮廓"
	game.world.tick()
	game.refresh_ui()
	await capture("surface-540")
	root.size = Vector2i(360, 800)
	await process_frame
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	await capture("surface-360")
	# Actual hero behind a near opaque blocker, with the same live scene materials.
	var blocker := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(2.8, 2.8, 0.4)
	blocker.mesh = cube
	blocker.material_override = solid_material(Color("777991"))
	game.add_child(blocker)
	blocker.global_position = game.hero.sprite.global_position.lerp(
		game.camera.global_position, 0.15
	)
	blocker.global_basis = game.camera.global_basis
	await capture("actor-behind-wall")
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"passed": failures.is_empty(),
		"scope":
		"spherical geometry, read-only clocks, GPU occlusion fixtures; no phone or human acceptance",
		"hashes": {}
	}
	for file in [
		"surface_patch.gd",
		"brush_fx.gd",
		"paint_style_fx.gd",
		"render_style.gd",
		"actor_foreground.gdshader",
		"body.gdshaderinc",
		"world.gd",
		"surface_depth_test.gd"
	]:
		report.hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var output := FileAccess.open(
		(
			"res://full_game/surface-depth-verification"
			+ ("-headless" if DisplayServer.get_name() == "headless" else "")
			+ ".json"
		),
		FileAccess.WRITE
	)
	output.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	game.queue_free()
	await process_frame
	print("SURFACE_DEPTH ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
