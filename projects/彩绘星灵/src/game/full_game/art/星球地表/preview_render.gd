extends SceneTree
var game
var output := ProjectSettings.globalize_path("res://../../_local/terrain-preview").simplify_path()

func _initialize() -> void:
	call_deferred("execute")

func capture(label: String) -> void:
	for frame in 12:
		await process_frame
		game.hud._focus_lost = false
		game.hud._resume()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var error := image.save_png(output.path_join(label + ".png"))
	print("TERRAIN_CAPTURE ", label, " ", error)
	assert(error == OK)
	if label == "after-grey":
		var pixel := image.get_pixel(270, 720)
		assert(absf(pixel.r - pixel.g) < 0.02 and absf(pixel.g - pixel.b) < 0.02)
	if label in ["after-restored", "after-colour"]:
		var pixel := image.get_pixel(270, 720)
		assert(pixel.g - pixel.b > 0.08)

func execute() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/terrain-preview.json"
	root.add_child(game)
	game.ui_action("new_run", {"seed": 1500})
	game.run.choose_starter(0)
	game.hud._resume()
	game.simulation_enabled = false
	game.set_physics_process(false)
	game.run.data.spawn_clock = 100000.0
	game.world.tick()
	game.refresh_ui()
	var district = preload("res://full_game/paper_district.gd").new(game.render_style)
	var tree = load("res://art/small-planets/scale_b_tree.glb").instantiate()
	var bounds: AABB = district._bounds(tree, Transform3D.IDENTITY)
	tree.free()
	print("TERRAIN_SCALE radius=", game.radius, " hero=", game.world_profile.actors.hero_height_m, " tree=", bounds)
	assert(is_equal_approx(game.radius, 50.0))
	assert(is_equal_approx(float(game.world_profile.actors.hero_height_m), 1.8))
	assert(is_equal_approx(bounds.size.y, 2.8))
	assert(absf(bounds.size.x - 1.640434) < 0.00001)
	var texture: Texture2D = game.planet_material.get_shader_parameter("ground_texture")
	var style := preload("res://full_game/render_style.gd")
	var expected := Vector2(8192, 4096) if style.supports_ground_8k() else Vector2(4096, 2048)
	assert(texture.get_size() == expected)
	assert(game.render_style.ground_image().get_size() == Vector2i(1774, 887))
	assert(game.planet_material.get_shader_parameter("use_ground_texture"))
	for argument in OS.get_cmdline_user_args():
		if argument == "--baseline":
			game.planet_material.set_shader_parameter("use_ground_texture", false)
			await capture("before-grey")
			game.planet_material.set_shader_parameter("restoration_override", 1.0)
			await capture("before-colour")
			quit()
			return
	await capture("after-grey")
	game.run.data.restored = [{"id": -1, "pos": Vector2(0, -5), "radius": 10.0}]
	game.world.tick()
	assert(game.planet_material.get_shader_parameter("restored_count") == 1)
	await capture("after-restored")
	game.planet_material.set_shader_parameter("restoration_override", 1.0)
	await capture("after-colour")
	var longitude := (0.18 - 0.5) * TAU
	var latitude := 0.54 * PI
	var normal := Vector3(sin(latitude) * cos(longitude), -sin(latitude) * sin(longitude), cos(latitude))
	var polar_angle := acos(normal.y)
	game.run.data.player = Vector2(normal.x, normal.z).normalized() * polar_angle * game.radius
	game._restore_position()
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	await capture("after-stream")
	if "--preview" in OS.get_cmdline_user_args():
		for material in game.world.style.environment_materials:
			material.set_shader_parameter("restoration_override", 1.0)
		game.get_window().title = "彩绘星灵 · 正式版地表候选预览（独立试玩存档）"
		game.simulation_enabled = true
		game.set_physics_process(true)
		game.hud._resume()
		return
	game.run.data.player = game.run.data.node.pos + Vector2(0, 8)
	game._restore_position()
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	await capture("after-district")
	root.size = Vector2i(360, 800)
	await capture("after-narrow")
	game.hud.hide()
	game.player.hide()
	root.size = Vector2i(960, 720)
	game.camera.global_position = Vector3(0, 0, 155)
	game.camera.look_at(Vector3.ZERO, Vector3.UP)
	game.camera.fov = 44
	game.camera.h_offset = 0
	game.camera.v_offset = 0
	await capture("after-globe")
	game.camera.global_position = Vector3(0, 0, -155)
	game.camera.look_at(Vector3.ZERO, Vector3.UP)
	await capture("after-globe-back")
	game.queue_free()
	await process_frame
	quit()
