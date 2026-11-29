extends SceneTree
const Lens = preload("res://通用组件/wide_lens.gd")
var game
var checks = 0
var failures = []
var captures = []
var visited = []
var output = ProjectSettings.globalize_path("res://../../_local/scale-b-full")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.world.tick()
	game.refresh_ui()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	check(
		root.get_texture().get_image().save_png(output + "/" + name + ".png") == OK,
		"capture " + name
	)
	captures.append(name + ".png")


func horizon() -> float:
	var size = root.get_visible_rect().size
	for y in int(size.y):
		var ray = Lens.ray(game.camera, Vector2(size.x * 0.5, y), size)
		var origin = game.camera.global_position
		var b = origin.dot(ray)
		var disc = b * b - origin.length_squared() + game.radius * game.radius
		if disc >= 0 and -b - sqrt(disc) > 0:
			return float(y) / size.y
	return -1


func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/full_scale_b.json"
	root.add_child(game)
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 8402})
	game.run.data.firing = false
	await process_frame
	var profile = JSON.parse_string(
		FileAccess.get_file_as_string("res://art/small-planets/wide_b.json")
	)
	check(
		game.radius == profile.expected_radius_m and game.radius == 50,
		"same 100 m planet as accepted B demo"
	)
	check(
		game.WIDE_CAMERA == profile.wide_camera,
		"all four wide camera settings share exact B source"
	)
	var clip: Dictionary = game.hero.sprite.get_meta("art_clip")
	check(is_equal_approx(game.hero.sprite.pixel_size * float(clip.reference_height_px), 1.8 * 1.4),
		"formal hero art uses the enlarged display height")
	check(
		(
			game.Scale.CAMERA_FOCUS_HEIGHT == profile.camera.focus_height_m
			and game.Scale.CAMERA_FOLLOW_SPEED == profile.camera.follow_speed
		),
		"focus and follow speed copied"
	)
	check(game.run.data.node.pos == Vector2(0.8, -12), "same initial core coordinate")
	check(horizon() > 0.22 and horizon() < 0.26, "horizon restored to approximately 24 percent")
	var group = game.world.district.districts[0]
	var homes = group.get_children().filter(
		func(node): return node.get_meta("source_model", "") == "AF_micro_home"
	)
	var trees = group.get_children().filter(
		func(node): return node.get_meta("source_model", "") == "AF_tree"
	)
	for index in homes.size():
		var home = homes[index]
		var bounds = game.world.district._bounds(home.get_child(0), Transform3D.IDENTITY)
		check(
			home.get_child(0).scale == Vector3.ONE and absf(bounds.size.y - 3) < 0.001,
			"baked 3 m house at unit scale"
		)
		check(
			home.get_meta("point").is_equal_approx(Vector2(-3.1 if index == 0 else 3.1, -9)),
			"same B house position"
		)
	for tree in trees:
		var bounds = game.world.district._bounds(tree.get_child(0), Transform3D.IDENTITY)
		check(
			absf(bounds.size.y - 2.8) < 0.001 and tree.get_child(0).scale == Vector3.ONE,
			"baked 2.8 m tree at unit scale"
		)
	await capture("scale-b-full-landing")
	var up = game.surface_frame.y
	game.joystick.direction = Vector2.RIGHT
	for i in 10:
		game._physics_process(0.1)
	game.joystick.release()
	check(
		absf(up.angle_to(game.surface_frame.y) * 50 - 5.24) < 0.01,
		"actual unboosted movement is B 5.24 m per second"
	)
	check(
		not game.world_point_visible(-game.player.global_position),
		"opposite hemisphere never treated as visible"
	)
	game.run.data.player = game.run.data.node.pos + Vector2(0, 2.6)
	game._restore_position()
	game.run.data.firing = true
	for i in 50:
		game._physics_process(0.1)
	check(
		game.run.data.phase == "battle" and game.run.data.enemies.size() > 0,
		"real paid core charge starts battle"
	)
	for actor in game.world.actors.values():
		check(
			is_equal_approx(actor.get_meta("sprite").pixel_size * 224, 1.6),
			"normal enemies use B 1.6 m height"
		)
	await capture("scale-b-full-battle")
	# Restored visual fixture only; natural complete-run rules are tested separately.
	game.run.data.restored = [{"id": 0, "pos": game.run.data.node.pos, "radius": 10.0}]
	game.world.tick()
	await capture("scale-b-full-colour")
	# Real spherical joystick motion, with route-history fixtures to isolate all 12 destinations.
	game.ui_action("new_run", {"seed": 8402})
	game.run.data.firing = false
	for stage in 12:
		if stage > 0:
			game.run.data.nodes.append(game.run.data.node.duplicate(true))
			game.run.data.step = stage
			game.run.prepare_node(stage % 2)
		game.run.data.panel = ""
		game.run.data.phase = "explore"
		game.hud._resume()
		var target: Vector2 = game.run.data.node.pos + Vector2(0, 3.2)
		var travelled = 0.0
		var detour = Vector2.INF
		for step in 1800:
			if game.run.data.player.distance_to(target) < 0.6:
				break
			if detour.is_finite() and game.run.data.player.distance_to(detour) < 0.8:
				detour = Vector2.INF
			if not detour.is_finite() and not game.run.line_clear(game.run.data.player, target):
				var cost = INF
				for obstacle in game.run.data.node.get("obstacles", []):
					for index in 16:
						var point: Vector2 = (
							obstacle.pos + Vector2.from_angle(index * TAU / 16.0) * 3.5
						)
						if (
							game.run.line_clear(game.run.data.player, point)
							and game.run.line_clear(point, target)
						):
							var length = (
								game.run.data.player.distance_to(point) + point.distance_to(target)
							)
							if length < cost:
								cost = length
								detour = point
			var destination = detour if detour.is_finite() else target
			var direction = game.surface_frame.inverse() * game.world.position_on(destination)
			game.joystick.direction = Vector2(direction.x, direction.z).normalized()
			var previous = game.surface_frame.y
			game._physics_process(0.1)
			travelled += previous.angle_to(game.surface_frame.y) * 50
		game.joystick.release()
		check(
			game.run.data.player.distance_to(target) < 0.6,
			"actual movement reaches stage " + str(stage)
		)
		check(
			absf(game.player.position.length() - 50) < 0.001 and game.camera.position.length() > 50,
			"physical player/camera stay on/outside small sphere " + str(stage)
		)
		var normal = game.world.normal(game.run.data.node.pos)
		for old in visited:
			check(
				normal.angle_to(game.world.normal(old)) * 50 > 37.9,
				"distinct physical district " + str(stage)
			)
		visited.append(game.run.data.node.pos)
		if stage in [3, 8, 11]:
			await capture("scale-b-full-stage-" + str(stage))
		print(
			"SCALE_B_ROUTE ",
			stage,
			" distance=",
			travelled,
			" remaining=",
			game.run.data.player.distance_to(target)
		)
	check(game.run.save_game(), "small-world save writes")
	var copy = load("res://full_game/run_state.gd").new()
	copy.save_path = game.run.save_path
	check(
		copy.load_game() and copy.data.player == game.run.data.player,
		"small-world exploration position restores"
	)
	check(
		(
			load("res://full_game/run_state.gd").new().save_path
			== "user://painted_star_full_scale_b_v2.json"
		),
		"old large-world default save remains untouched"
	)
	var report = {
		"date": "2026-11-09",
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"visited": visited.map(func(p): return [p.x, p.y]),
		"sources": {},
		"scope":
		"B profile identity, physical sizes, horizon, actual speed, paid charge/battle, all 12 real movement destinations with fixture route progression, distinct sphere regions and isolated saves. Colour view is a restoration fixture; no phone/human acceptance."
	}
	for source in [
		"main.gd",
		"world.gd",
		"paper_district.gd",
		"run_state.gd",
		"ground.gdshader",
		"scale_b_test.gd",
		"../art/small-planets/wide_b.json"
	]:
		report.sources[source] = FileAccess.get_sha256("res://full_game/" + source)
	var file = FileAccess.open(
		(
			"res://full_game/scale-b-verification"
			+ ("-headless" if DisplayServer.get_name() == "headless" else "")
			+ ".json"
		),
		FileAccess.WRITE
	)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("SCALE_B_FULL ", checks, " checks; failures=", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
