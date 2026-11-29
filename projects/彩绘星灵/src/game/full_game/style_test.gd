extends SceneTree
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		push_error(description)


func run() -> void:
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/comic_style_test.json"
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 8402})
	var snapshot: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	check(snapshot == game.run.data, "rendering preserves simulation and random state")
	check(
		is_equal_approx(rad_to_deg(game.pitch), 64.0),
		"style preserves approved wide spherical camera"
	)
	check(game.hero.sprite.visible, "hero always uses 2D artwork in the full game")
	game.hero.advance(0.2, Vector3.RIGHT, game.camera)
	check(game.hero.moving and game.hero.walk_time > 0, "simulation delta advances 2D walk frames")
	game.hero.advance(0.1, Vector3.ZERO, game.camera)
	check(not game.hero.moving and game.hero.sprite.frame == 1, "stopping returns to 2D idle frame")
	var source = load("res://art/models/hero.glb").instantiate()
	for part in source.find_children("*", "MeshInstance3D", true, false):
		check(
			part.material_override == null and part.get_surface_override_material(0) == null,
			"model styling does not leak into imported resource instances"
		)
	source.free()
	var sprite: Sprite3D = game.hero.sprite
	check(
		sprite.material_override.get_shader_parameter("atlas") == Vector2(3, 2),
		"six-frame atlas bounds supplied"
	)
	check(
		sprite.material_override.get_shader_parameter("art") == sprite.texture,
		"sticker retains original character art"
	)
	var s = game.run
	s.data.ground = {
		"-1,0": {"pos": Vector2(-0.25, 0.25), "color": 0, "life": 8.0},
		"0,0": {"pos": Vector2(0.25, 0.25), "color": 2, "life": 8.0}
	}
	game.world._build_ground()
	var paint = game.world.paint_surface
	var pixels: Image = paint.coverage_image
	check(
		pixels.get_size() == Vector2i(6, 5),
		"negative cells and two-cell padding are mapped correctly"
	)
	check(
		pixels.get_pixel(0, 0) == Color(0, 0, 0, 0),
		"transparent edge is black premultiplied padding, without white halo"
	)
	check(
		pixels.get_pixel(2, 2).a == 1 and pixels.get_pixel(3, 2).a == 1,
		"adjacent pigments share one continuous coverage map"
	)
	check(
		paint.identity_texture.get_image().get_pixel(3, 2).r > 0.39,
		"colour-assist pattern preserves blue identity"
	)
	var vertices: PackedVector3Array = game.world.ground_mesh.mesh.surface_get_arrays(0)[
		Mesh.ARRAY_VERTEX
	]
	var on_sphere := true
	for point in vertices:
		on_sphere = on_sphere and absf(point.length() - game.radius - 0.065) < 0.002
	check(on_sphere, "paint geometry remains on spherical surface")
	var before: Color = pixels.get_pixel(2, 2)
	s.data.ground["-1,0"].life = 0.5
	game.world._build_ground()
	check(paint.coverage_image.get_pixel(2, 2) != before, "paint still shows lifetime decay")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(
			paint.texture.get_image().get_pixel(2, 2) == paint.coverage_image.get_pixel(2, 2),
			"GPU texture upload contains the latest lifetime colour"
		)
	s.settings.low_fx = true
	game.world._build_ground()
	check(paint.material.get_shader_parameter("low_fx"), "low-effects setting reaches paint shader")
	check(paint.coverage_image.get_pixel(2, 2).a == 1, "low-effects retains coverage")
	s.data.ground.erase("-1,0")
	game.world._build_ground()
	check(paint.texture.get_width() == 5, "erased cells shrink coverage without stale pixels")
	s.data.ground.clear()
	game.world._build_ground()
	check(
		game.world.ground_mesh.mesh.get_surface_count() == 0,
		"cleared paint has no invisible residual triangles"
	)
	var enemy: Node3D = game.world._make_actor("chaos", 1, true)
	var enemy_sprite: Sprite3D = enemy.get_meta("sprite")
	check(
		(
			(
				enemy_sprite.material_override.shader
				== preload("res://full_game/actor_foreground.gdshader")
			)
			and enemy_sprite.material_override.get_shader_parameter("painted_body")
		),
		"foreground enemy retains shared body coverage"
	)
	check(
		enemy_sprite.material_override.get_shader_parameter("atlas") == Vector2(3, 2),
		"enemy atlas does not sample neighboring frames"
	)
	enemy.free()
	var shape: ArrayMesh = game.world.district.rounded_box(Vector3(2, 2, 2))
	var normals: PackedVector3Array = shape.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var valid_normals := true
	for normal in normals:
		valid_normals = valid_normals and normal.is_finite() and absf(normal.length() - 1.0) < 0.01
	check(valid_normals, "rounded model normals are finite and normalized")
	check(shape == game.world.district.rounded_box(Vector3(2, 2, 2)), "repeated geometry is cached")
	var theme = preload("res://full_game/paper_theme.tres").duplicate()
	theme.primary = Color("a780da")
	check(
		theme.primary != game.render_palette.primary,
		"theme resources can vary without mutating active world"
	)
	check(
		game.world.style.surface(Color.WHITE).next_pass != null,
		"3D material includes the pixel-width outline pass"
	)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	game.queue_free()
	await process_frame
	await process_frame
	print("COMIC_STYLE ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
