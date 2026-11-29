extends "res://full_game/surface_depth_test.gd"
## Pixel fixtures plus real B-profile houses, isolated from the user's save.


func snapshot(viewport: Viewport) -> Image:
	for i in 4:
		await process_frame
		if (
			is_instance_valid(game)
			and not game.simulation_enabled
			and (game.paused or game.hud._page == "pause")
		):
			game.hud._resume()
	# Fresh offscreen readback even when the desktop occludes this test window.
	RenderingServer.force_draw(false)
	return viewport.get_texture().get_image()


func white_count(image: Image) -> int:
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.r > 0.7 and pixel.g > 0.7 and pixel.b > 0.5:
				count += 1
	return count


func difference(a: Image, b: Image) -> int:
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			var delta := a.get_pixel(x, y) - b.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 0.02:
				count += 1
	return count


func extended_pixels() -> void:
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
	camera.position.z = 12
	camera.current = true
	stage.add_child(camera)
	var actor := marker(stage, Color.RED, 5.3)
	var mat: ShaderMaterial = actor.material_override
	var blocker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3, 3, 0.4)
	blocker.mesh = box
	blocker.position = Vector3(-1.5, 0, 7.5)
	blocker.material_override = solid_material(Color.BLUE)
	stage.add_child(blocker)
	var half := await snapshot(viewport)
	check(
		half.get_pixel(116, 128).b > 0.8 and half.get_pixel(116, 128).r < 0.1,
		"half occlusion hides only the blocked interior"
	)
	check(half.get_pixel(140, 128).r > 0.5, "half occlusion preserves exposed art")
	check(half.get_pixel(127, 128).r < 0.1, "building cut edge does not create a false outline")
	check(white_count(half) > 20, "half occlusion retains silhouette edges")
	blocker.position.x = 0
	var full := await snapshot(viewport)
	check(
		difference(full, await snapshot(viewport)) == 0,
		"stationary occlusion does not flicker across frames"
	)
	check(
		full.get_pixel(140, 128).r < 0.1 and difference(full, half) > 100,
		"full occlusion removes the previously exposed artwork"
	)
	check(
		(
			difference(
				full.get_region(Rect2i(96, 96, 24, 64)), half.get_region(Rect2i(96, 96, 24, 64))
			)
			== 0
		),
		"unchanged blocked half keeps the same silhouette"
	)
	mat.set_shader_parameter("occlusion_outline", false)
	var corpse := await snapshot(viewport)
	check(
		white_count(corpse) == 0 and corpse.get_pixel(128, 128).b > 0.8,
		"corpse is fully hidden without outline"
	)
	mat.set_shader_parameter("occlusion_outline", true)
	actor.modulate.a = 0
	check(
		difference(await snapshot(viewport), corpse) == 0,
		"transparent actor cannot leak an outline"
	)
	actor.modulate.a = 1
	# A front actor must cover the farther outline, not merely its interior.
	var nearer := marker(stage, Color.GREEN, 8.3)
	var overlapping := await snapshot(viewport)
	actor.hide()
	check(
		difference(overlapping, await snapshot(viewport)) == 0,
		"near actor covers all farther outline pixels"
	)
	nearer.queue_free()
	actor.show()
	# A second farther wall does not cause multiple outlines.
	var second := blocker.duplicate() as MeshInstance3D
	second.position.z = 6.5
	stage.add_child(second)
	check(difference(full, await snapshot(viewport)) == 0, "multiple walls produce one silhouette")
	second.queue_free()
	# Real alpha-tested holes behave like tree foliage or open architecture.
	blocker.hide()
	var foliage := Sprite3D.new()
	var foliage_image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	foliage_image.fill(Color.BLUE)
	for y in 64:
		for x in 64:
			if Vector2(x - 32, y - 32).length() < 8:
				foliage_image.set_pixel(x, y, Color.TRANSPARENT)
	foliage.texture = ImageTexture.create_from_image(foliage_image)
	foliage.pixel_size = 0.05
	foliage.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	foliage.shaded = false
	foliage.position.z = 7.5
	stage.add_child(foliage)
	var hole := await snapshot(viewport)
	check(hole.get_pixel(128, 128).r > 0.5, "foliage transparent hole exposes artwork")
	check(
		hole.get_pixel(108, 128).b > 0.8 and hole.get_pixel(108, 128).r < 0.1,
		"solid foliage hides artwork beside hole"
	)
	foliage.queue_free()
	blocker.show()
	# Alpha contours follow animation frames without bleeding from adjacent cells.
	var atlas := Image.create(192, 64, false, Image.FORMAT_RGBA8)
	atlas.fill(Color.TRANSPARENT)
	atlas.blit_rect(actor.texture.get_image(), Rect2i(0, 0, 64, 64), Vector2i.ZERO)
	atlas.fill_rect(Rect2i(80, 16, 32, 32), Color.RED)
	actor.texture = ImageTexture.create_from_image(atlas)
	actor.hframes = 3
	mat.set_shader_parameter("art", actor.texture)
	mat.set_shader_parameter("atlas", Vector2(3, 1))
	actor.frame = 0
	var circle := await snapshot(viewport)
	actor.frame = 1
	var square := await snapshot(viewport)
	check(
		white_count(circle) > 40 and white_count(square) > 40 and difference(circle, square) > 80,
		"animation updates the occluded silhouette"
	)
	actor.frame = 2
	check(
		white_count(await snapshot(viewport)) == 0,
		"blank frame does not sample its opaque neighbour"
	)
	actor.frame = 0
	mat.set_shader_parameter("painted_body", true)
	mat.set_shader_parameter("coverage", 1.0)
	mat.set_shader_parameter("bands", game.world.body_texture([{"color": 2, "end": 1.0}]))
	check(
		difference(circle, await snapshot(viewport)) == 0,
		"body paint never fills or recolours occluded silhouette"
	)
	mat.set_shader_parameter("painted_body", false)
	# Screen-space widths stay approximately constant as viewport resolution doubles.
	var count_small := white_count(circle)
	viewport.size = Vector2i(512, 512)
	var large := await snapshot(viewport)
	var ratio := float(white_count(large)) / maxi(1, count_small)
	check(ratio > 1.4 and ratio < 2.7, "outline area scales with perimeter, not sprite area")
	viewport.size = Vector2i(256, 256)
	actor.hide()
	var label := Label3D.new()
	label.font = game.world.font
	label.text = "TEST"
	label.font_size = 64
	label.pixel_size = 0.012
	label.position.z = 5.3
	label.no_depth_test = false
	label.render_priority = Style.ACTOR_PRIORITY + 1
	stage.add_child(label)
	var hidden_label := await snapshot(viewport)
	label.hide()
	check(
		difference(hidden_label, await snapshot(viewport)) == 0,
		"space label is occluded by building"
	)
	label.show()
	label.position.z = 8.5
	check(
		difference(hidden_label, await snapshot(viewport)) > 40,
		"space label is visible in front of building"
	)
	label.hide()
	# Opaque-looking effects must not contribute occluder depth either.
	blocker.hide()
	actor.show()
	var clear := await snapshot(viewport)
	blocker.material_override = game.world.material(Color.BLUE, true)
	blocker.show()
	check(
		(await snapshot(viewport)).get_pixel(128, 128).is_equal_approx(clear.get_pixel(128, 128)),
		"non-depth-writing solid FX cannot hide actor"
	)
	viewport.queue_free()
	await process_frame


func runtime_checks() -> void:
	check(
		game.hero.sprite.material_override.get_shader_parameter("occlusion_outline"),
		"hero enables outline"
	)
	check(
		(
			game.facing_arrow.material_override.shader
			== preload("res://full_game/surface_overlay.gdshader")
		),
		"facing indicator does not occlude the hero"
	)
	check(
		(
			game.world.warning_mesh.material_override.depth_draw_mode
			== BaseMaterial3D.DEPTH_DRAW_DISABLED
		),
		"friendly warning never writes scene depth"
	)
	check(
		(
			game.world.brush_fx.tip_node.material_override.depth_draw_mode
			== BaseMaterial3D.DEPTH_DRAW_DISABLED
		),
		"brush handle never writes scene depth"
	)
	check(
		(
			game.world.restored_mesh.material_override.shader
			== preload("res://full_game/surface_overlay.gdshader")
		),
		"restored ground uses non-occluding surface shader"
	)
	var enemy := {
		"id": 9901,
		"archetype": "charger",
		"pos": Vector2(1, -1),
		"facing": Vector2.DOWN,
		"hp": 70.0,
		"max_hp": 100.0,
		"boss": false,
		"elite": false,
		"bands": [{"color": 2, "end": 0.3}],
		"ai_state": "approach"
	}
	game.run.data.enemies = [enemy]
	game.world.tick()
	var visual: Node3D = game.world.actors.enemy_9901
	check(
		visual.sprite.material_override.get_shader_parameter("occlusion_outline"),
		"living enemy enables outline"
	)
	check(not visual.label.no_depth_test, "enemy name respects scene depth")
	var corpse: Dictionary = enemy.duplicate(true)
	corpse.erase("hp")
	corpse.died_at = game.run.data.elapsed
	game.run.data.enemies = []
	game.run.data.corpses = [corpse]
	game.world.tick()
	check(
		not game.world.actors.corpse_9901.sprite.material_override.get_shader_parameter(
			"occlusion_outline"
		),
		"death disables outline on actual corpse"
	)
	check(not game.world.actors.has("enemy_9901"), "death removes live outlined actor")
	game.run.data.elapsed += 1.0
	game.world.tick()
	check(is_equal_approx(game.world.actors.corpse_9901.paint_material.get_shader_parameter("corpse_opacity"), 0.5),
		"corpse foreground material reaches half opacity after one second")
	game.run.data.elapsed += 1.0
	game.world.tick()
	check(not game.world.actors.has("corpse_9901"), "corpse renderer released after two seconds")
	game.run.data.corpses = []
	game.world.tick()
	check(not game.world.actors.has("corpse_9901"), "ecology conversion removes corpse renderer")
	var reward: Node3D = game.world._make_actor("fox", 2)
	game.world.add_child(reward)
	check(
		reward.get_meta("sprite").material_override.get_shader_parameter("occlusion_outline"),
		"reward companion factory enables outline"
	)
	reward.queue_free()
	for actor in game.world.actors.values():
		if actor.has_meta("sprite"):
			check(
				actor.get_meta("sprite").material_override.get_shader_parameter(
					"occlusion_outline"
				),
				"orbiting companion enables outline"
			)
	for decoration in get_nodes_in_group("full_decoration"):
		if game.world.is_ancestor_of(decoration):
			check(
				is_equal_approx(decoration.modulate.a, 1.0), "ecology retains opacity near player"
			)


func real_house_views() -> void:
	var house: Node3D = game.world.district.add_model(
		game.world, game.world.environment_root, "AF_micro_home", Vector2(0, -1.5)
	)
	var tree: Node3D = game.world.district.add_model(
		game.world, game.world.environment_root, "AF_tree", Vector2(3, -2)
	)
	game.run.data.effects = []
	game.run.data.ground = {}
	game.run.ground_revision += 1
	game.run.message = "绕过房屋 · 露出原画 / 遮挡细轮廓"
	for size in [Vector2i(360, 800), Vector2i(540, 960)]:
		root.size = size
		await process_frame
		for low in [false, true]:
			game.run.settings.low_fx = low
			for index in 4:
				var points := [
					Vector2(0, -3.0), Vector2(1.8, -2.5), Vector2(3.5, -0.5), Vector2(0, 1.5)
				]
				game.run.data.player = points[index]
				game._restore_position()
				game.yaw = 0.0 if index < 3 else 0.35
				game.update_camera(0, true)
				var before: Dictionary = game.run.data.duplicate(true)
				game.world.tick()
				check(before == game.run.data, "house walk render does not mutate simulation")
				game.refresh_ui()
				await capture("house-%d-%s-%d" % [size.x, "low" if low else "full", index])
				if index == 0 and DisplayServer.get_name() != "headless":
					var with_outline := await snapshot(root)
					game.hero.sprite.material_override.set_shader_parameter(
						"occlusion_outline", false
					)
					check(
						difference(with_outline, await snapshot(root)) > 5,
						"real GLB house occludes hero and produces silhouette"
					)
					game.hero.sprite.material_override.set_shader_parameter(
						"occlusion_outline", true
					)
		game.run.data.restored = [{"pos": Vector2.ZERO, "radius": 20.0}]
		game.run.data.player = Vector2(0, -3)
		game._restore_position()
		game.yaw = 0.0
		game.update_camera(0, true)
		game.world.tick()
		game.refresh_ui()
		await capture("house-%d-colour" % size.x)
		game.run.data.restored = []
	house.queue_free()
	tree.queue_free()


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/actor_occlusion.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 851})
	game.run.data.firing = false
	game.run.data.spawn_clock = 10000.0
	game.run.data.waves = []
	game.run.data.enemies = []
	runtime_checks()
	await extended_pixels()
	await real_house_views()
	var report := {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"captures": captures,
		"scope":
		"pixel occlusion and scripted real GLB walk/camera fixtures; no phone, human or performance acceptance",
		"hashes": {}
	}
	for file in [
		"actor_foreground.gdshader",
		"render_style.gd",
		"world.gd",
		"enemy_visual.gd",
		"occlusion_test.gd",
		"comic_surface.gdshaderinc",
		"surface_overlay.gdshader"
	]:
		report.hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var path := (
		"res://full_game/occlusion-verification"
		+ ("-headless" if DisplayServer.get_name() == "headless" else "")
		+ ".json"
	)
	var output := FileAccess.open(path, FileAccess.WRITE)
	output.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	output.close()
	game.queue_free()
	await process_frame
	print("OCCLUSION ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
