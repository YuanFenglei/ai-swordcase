extends SceneTree
## Layout checks use the actual spherical camera and movement, with isolated saves.
var game
var checks = 0
var failures = []
var captures = []
var reveal_distances = []
var output = ProjectSettings.globalize_path("res://../../_local/layout-review")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func core_in_frame() -> bool:
	var center: Vector2 = game.run.data.node.pos
	var rect = root.get_visible_rect()
	for x in [-1.0, 0.0, 1.0]:
		for height in [0.0, 1.8]:
			var p = game.world.position_on(center + Vector2(x, 0), height)
			if (
				not game.camera.is_position_behind(p)
				and rect.has_point(game.camera.unproject_position(p))
			):
				return true
	return false


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.world.tick()
	game.refresh_ui()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var path = output + "/" + label + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + label)
	captures.append(label + ".png")


func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/layout_review.json"
	root.add_child(game)
	game.set_physics_process(false)
	for size in [Vector2i(540, 960), Vector2i(360, 800)]:
		root.size = size
		await process_frame
		game.ui_action("new_run", {"seed": 8402})
		game.run.data.firing = false
		game._restore_position()
		var s = game.run
		check(
			s.data.color == 0 and s.data.node.schemes[0].color == 0,
			"initial pigment and first scheme stay red"
		)
		check(
			core_in_frame() and game.world.core_label.visible,
			"B-profile core and label visible from landing " + str(size)
		)
		await capture("layout-" + str(size.x) + "-01-landing")
		var origin: Vector2 = s.data.player
		var first_seen = -1.0
		for i in 100:
			if core_in_frame() and first_seen < 0:
				first_seen = origin.distance_to(s.data.player)
			if s.data.player.distance_to(s.data.node.pos) < 6:
				break
			game.joystick.direction = (
				(s.data.node.pos + Vector2(0, 3.2) - s.data.player).normalized()
			)
			game._physics_process(0.1)
		game.joystick.direction = Vector2.ZERO
		reveal_distances.append({"size": str(size), "walk_metres": first_seen})
		check(
			is_zero_approx(first_seen), "B-profile core visible without approach " + str(first_seen)
		)
		check(
			s.data.phase == "explore" and s.data.node.charge == 0,
			"walking alone never activates core"
		)
		check(core_in_frame(), "core can be found by approaching landing landmarks")
		await capture("layout-" + str(size.x) + "-02-first-core")
		var first: Vector2 = s.data.node.pos
		# Layout-only history fixture; wave completion rules have separate regressions.
		s.data.nodes = [s.data.node.duplicate(true)]
		s.data.restored = [{"id": 0, "pos": first, "radius": 10.0}]
		s.data.step = 1
		s.prepare_node(1)
		game.world.tick()
		check(
			(
				s.data.node.pos.distance_to(first) >= 40
				and (
					s.small_world_normal(s.data.node.pos).angle_to(s.small_world_normal(first)) * 50
					>= 37.99
				)
			),
			"next district separated by at least 38 m on the sphere"
		)
		check(not core_in_frame(), "next core outside current arena sightline")
		check(game.world.district.districts.size() == 2, "visited district persists")
		var models = game.world.district.districts[1].get_children().filter(
			func(node): return node.get_meta("source_model", "") == "AF_micro_home"
		)
		check(models.size() == 2, "two spaced houses replace six-house rows")
		for model in models:
			check(
				(
					model.get_meta("fixed_scale_b", false)
					and model.get_child(0).scale.is_equal_approx(Vector3.ONE)
				),
				"houses reuse fixed B-profile assets at unit scale"
			)
		await capture("layout-" + str(size.x) + "-03-next-route")
		for i in 140:
			if s.data.player.distance_to(s.data.node.pos) < 6:
				break
			game.joystick.direction = (
				(s.data.node.pos + Vector2(0, 3.2) - s.data.player).normalized()
			)
			game._physics_process(0.1)
		game.joystick.direction = Vector2.ZERO
		check(
			s.data.player.distance_to(s.data.node.pos) < 6 and core_in_frame(),
			"next core reachable with real movement"
		)
		await capture("layout-" + str(size.x) + "-04-second-core")
		check(s.save_game(), "layout save writes")
		var copy = load("res://full_game/run_state.gd").new()
		copy.save_path = s.save_path
		check(
			(
				copy.load_game()
				and copy.data.node.pos == s.data.node.pos
				and copy.data.nodes[0].pos == first
			),
			"save retains current and visited placements"
		)
	# Both branches and all generated stages must remain separated from every visited node.
	for branch in 2:
		var s = load("res://full_game/run_state.gd").new()
		s.new_run(37)
		var separated = true
		for stage in range(1, 12):
			s.data.nodes.append(s.data.node.duplicate(true))
			s.data.player = s.data.node.pos + Vector2(1.5, 1.5)
			s.data.step = stage
			s.prepare_node(branch)
			for old in s.data.nodes:
				separated = (
					separated
					and s.data.node.pos.distance_to(old.pos) >= 40
					and (
						(
							s.small_world_normal(s.data.node.pos).angle_to(
								s.small_world_normal(old.pos)
							)
							* 50
						)
						>= 37.99
					)
				)
		check(separated, "all twelve stages separated on branch " + str(branch))
	var report = {
		"date": "2026-11-09",
		"checks": checks,
		"failures": failures,
		"renderer": DisplayServer.get_name(),
		"reveal_distances": reveal_distances,
		"captures": captures,
		"scope":
		"Real camera and joystick movement, two portrait sizes, both route branches, sparse models and save roundtrip; history injected only for next-route views. No human or phone acceptance."
	}
	report.engine = Engine.get_version_info().string
	report.sources = {}
	for source in ["run_state.gd", "world.gd", "paper_district.gd", "layout_test.gd"]:
		report.sources[source] = FileAccess.get_sha256("res://full_game/" + source)
	var file = FileAccess.open(
		(
			"res://full_game/layout-verification"
			+ ("-headless" if DisplayServer.get_name() == "headless" else "")
			+ ".json"
		),
		FileAccess.WRITE
	)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("LAYOUT ", checks, " checks; failures: ", failures, " reveal: ", reveal_distances)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
