extends SceneTree
const C = preload("res://full_game/catalog.gd")
var game
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []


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
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://full_game/evidence/surface-paint-" + name + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "GPU capture " + name)
	captures.append(path)


func advance(seconds: float) -> void:
	for i in int(round(seconds / 0.02)):
		game.run.tick(0.02)
	game.world.tick()
	game.refresh_ui()


func fixture(species: String) -> void:
	game.ui_action("new_run", {"seed": 8402})
	game.hud._resume()
	game.run.data.firing = false
	game.run.data.slots = [game.run.instance(species)]
	game.run.data.facing = Vector2(0.25, -0.968246)
	game.run.select_color(int(C.SPECIES[species].color))
	game._restore_position()
	# Explicit visual event: current automatic attacks require an actual target.
	game.run.data.node.obstacles = []
	game.run.data.enemies = []
	game.run.data.waves = []
	game.run.data.spawn_clock = 10000.0
	game.run.paint(
		C.SPECIES[species].brush,
		Vector2.ZERO,
		game.run.data.facing,
		int(C.SPECIES[species].color),
		0,
		0,
		8,
		-1,
		false
	)


func run() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/paint_style_test.json"
	root.add_child(game)
	game.set_physics_process(false)
	game.simulation_enabled = false
	var styles = game.world.brush_fx.styles
	for family in ["burst", "jet", "sweep"]:
		var path: String = "res://full_game/art/paint-" + family + ".png"
		var texture := Image.load_from_file(ProjectSettings.globalize_path(path))
		check(texture.get_size() == Vector2i(1024, 512), family + " atlas dimensions")
		var distinct := {}
		for i in 8:
			var frame := texture.get_region(
				Rect2i(Vector2i(i % 4, i / 4) * 256, Vector2i(256, 256))
			)
			var bounds := frame.get_used_rect()
			check(
				(
					bounds.has_area()
					and bounds.position.x > 0
					and bounds.position.y > 0
					and bounds.end.x < 256
					and bounds.end.y < 256
				),
				family + " frame %d is populated with transparent padding" % i
			)
			distinct[hash(frame.get_data())] = true
		check(distinct.size() == 8, family + " contains eight distinct frames")
		check(
			(
				FileAccess.get_sha256(path)
				== FileAccess.get_sha256("res://../../assets/ui/二维笔触/" + family + "-atlas.png")
			),
			family + " runtime copy matches shared source"
		)
	for species in ["turtle", "moth", "ray", "squirrel"]:
		fixture(species)
		var family: String = (
			"burst" if species in ["turtle", "moth"] else ("jet" if species == "ray" else "sweep")
		)
		# The current circle stamp contacts at 0.62s; do not expect a pre-impact burst.
		advance(0.68 if species == "turtle" else 0.30)
		check(styles.counts[family] > 0, species + " renders its assigned effect family")
		var before = game.run.data.duplicate(true)
		var vertices: PackedVector3Array = styles.nodes[family].mesh.surface_get_arrays(0)[
			Mesh.ARRAY_VERTEX
		]
		var uvs: PackedVector2Array = styles.nodes[family].mesh.surface_get_arrays(0)[
			Mesh.ARRAY_TEX_UV
		]
		styles.update(game.world, game.run.data.effects, game.run.settings)
		check(game.run.data == before, species + " FX leaves authoritative state untouched")
		check(
			(
				vertices == styles.nodes[family].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				and uvs == styles.nodes[family].mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			),
			species + " frozen simulation clock produces identical geometry and frame"
		)
		await capture(species + "-contact")
		advance(0.18)
		check(
			(
				vertices != styles.nodes[family].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				or uvs != styles.nodes[family].mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			),
			species + " contact geometry or texture frame advances with simulation"
		)
		await capture(species + "-spread")
		game.run.settings.low_fx = true
		game.run.settings.reduce_flash = true
		var current = game.run.data.duplicate(true)
		game.world.tick()
		check(game.run.data == current, species + " low FX does not change contacts or cells")
		check(styles.counts[family] <= 3, species + " low FX limits family to three stamps")
		await capture(species + "-low")
		game.run.settings.low_fx = false
		game.run.settings.reduce_flash = false
		advance(0.62)
		check(
			styles.counts.values().all(func(n): return n == 0),
			species + " completes without stale effect geometry"
		)
	fixture("ray")
	game.run.data.effects = []
	game.run.data.node.obstacles = [{"pos": game.run.data.facing * 3.0, "radius": 1.0}]
	game.run.data.cooldown = 0
	game.run.paint("vertical", Vector2.ZERO, game.run.data.facing, 2, 0, 0, 8, -1, false)
	advance(0.48)
	check(
		styles.anchors.all(func(p): return p.dot(game.run.data.facing) < 3.0),
		"jet never displays contact anchors behind blocking wall"
	)
	game.run.data.effects = []
	styles.update(game.world, [], game.run.settings)
	check(
		styles.nodes.values().all(func(n): return not n.visible),
		"empty event list hides all three texture batches"
	)
	fixture("bird")
	advance(0.30)
	check(
		styles.counts.values().all(func(n): return n == 0),
		"current expanding ring uses ground range geometry rather than old sweep texture"
	)
	var ring_vertices: PackedVector3Array = game.world.warning_mesh.mesh.surface_get_arrays(0)[
		Mesh.ARRAY_VERTEX
	]
	check(ring_vertices.size() > 6, "current ring wavefront has actual spherical range geometry")
	await capture("bird-ring")
	fixture("squirrel")
	advance(0.30)
	check(game.world.brush_fx.tip_node.visible, "calligraphy tuft and bamboo shaft are connected")
	root.size = Vector2i(360, 800)
	await capture("sweep-narrow")
	var hashes := {}
	for path in [
		"brush_fx.gd",
		"paint_style_fx.gd",
		"surface_patch.gd",
		"brush_motion.gd",
		"run_state.gd",
		"catalog.gd",
		"paint_style_test.gd"
	]:
		hashes[path] = FileAccess.get_sha256("res://full_game/" + path)
	var report := {
		"date": "2026-11-10",
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"source_sha256": hashes,
		"renderer": DisplayServer.get_name(),
		"scope":
		"24-frame assets and explicit current brush events, spherical geometry, pause, clipping, low FX; no phone/human acceptance"
	}
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var file := FileAccess.open(
		"res://full_game/paint-style-verification" + suffix + ".json", FileAccess.WRITE
	)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("PAINT_STYLE ", checks, " checks; failures: ", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
