extends SceneTree
## Reproduce release bounds and retained-mesh regressions in the real formal scene.
const C = preload("res://full_game/catalog.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const Frames = preload("res://full_game/splash_frames.gd")
const Stamps = preload("res://full_game/paint_stamps.gd")
var game
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fixture() -> void:
	game.run.settings.low_fx = false
	game.ui_action("new_run", {"seed": 111052})
	game.run.choose_starter(0)
	game.hud._resume()
	game.run.data.spawn_clock = 10000.0
	game.run.data.node.obstacles = []
	game.run.data.enemies = []
	game.run.data.slots = [game.run.instance("fox")]
	game._restore_position()
	game.update_camera(0, true)


func advance(seconds: float) -> void:
	for i in ceili(seconds * 120.0):
		var dt := seconds / ceili(seconds * 120.0)
		game.run.data.elapsed += dt
		game.run._tick_paint(dt)
		Stamps.prune(game.run.data)
	game.world.tick()


func reference_cells(effect: Dictionary) -> Array:
	# The original broad scan is an independent oracle for the narrowed search bounds.
	var cells: Array = []
	var bound := 22.0 if effect.active else 17.0
	for x in range(floori((effect.pos.x - bound) * 2), ceili((effect.pos.x + bound) * 2) + 1):
		for y in range(floori((effect.pos.y - bound) * 2), ceili((effect.pos.y + bound) * 2) + 1):
			var point := Vector2(x + 0.5, y + 0.5) * 0.5
			if C.ground_inside(effect.brush, point, effect.pos, effect.direction, effect.mods, effect.active):
				if game.run.spatial.line_clear(effect.pos, point):
					cells.append(point)
	cells.sort_custom(func(a, b): return Motion.arrival(effect, a) < Motion.arrival(effect, b))
	return cells


func bounds_contracts() -> void:
	fixture()
	for brush in C.BRUSH_NAMES:
		for active in [false, true]:
			for direction in [Vector2.UP, Vector2(-0.6, 0.8)]:
				game.run.data.effects.clear()
				game.run.data.paint.stamps = {}
				game.run.paint(brush, Vector2(0.17, -0.31), direction, 0, 24, 4, 8,
					game.run.data.slots[0].id, active, {"reach": 2, "width": 1, "ring": 2,
					"ring_width": 2, "circle": 1, "triple": 1, "spacing": 2, "sweep_length": 2,
					"base_reach": 7.0, "target_distance": 4.5, "fan_angle": 3})
				var effect: Dictionary = game.run.data.effects.back()
				check(effect.cells == reference_cells(effect),
					"exact footprint and contact ordering " + brush + str(active) + str(direction))
	game.run.data.node.obstacles = [{"pos": Vector2(0.5, -1), "radius": 0.6}]
	game.run.paint("bucket", Vector2.ZERO, Vector2.UP, 0, 24, 4, 8,
		game.run.data.slots[0].id, false)
	var blocked: Dictionary = game.run.data.effects.back()
	check(blocked.cells == reference_cells(blocked), "obstacle clipping is unchanged")


func mesh_contracts() -> void:
	for brush in Frames.config.pools:
		fixture()
		game.run.paint(brush, Vector2(-0.6, -0.5), Vector2.UP, 0, 24, 4, 8,
			game.run.data.slots[0].id, false, {"target_distance": 2.6})
		advance(0.70)
		var pages = game.world.paint_pages
		check(not pages.strokes.slots.is_empty(), brush + " registers its atlas projections")
		var original: Dictionary = game.run.data.duplicate(true)
		var ground_keys: Array = game.run.data.ground.keys()
		advance(0.10)
		var count: int = pages.uploads
		var texture: Texture2DArray = pages.texture
		game.run.data.elapsed += 120.0
		game.run.data.effects.clear()
		game.run.PaintSystem.State.tick_ground(game.run.paint_system, 120.0)
		game.run.paint_system.tick(0.0)
		game.world.tick()
		check(texture == pages.texture and pages.uploads == count,
			brush + " shader clock settles without rewriting pages")
		check(game.run.data.ground.keys() == ground_keys
			and game.run.data.ground.values().all(func(tile): return float(tile.life) == 0.0),
			brush + " permanent colour retains the same ground cells")
		check(game.run.data.ground.values().all(func(tile):
			return float(tile.damage) == 0.0 and float(tile.damage_life) == 0.0),
			brush + " finite ground damage expires independently of visible colour")
		game.run.data = original
		game.world.tick()
		var before: Dictionary = game.run.data.duplicate(true)
		game.run.settings.low_fx = true
		game.world.tick()
		check(not pages.strokes.slots.is_empty(), brush + " low quality preserves paint")
		check(before == game.run.data, brush + " renderer keeps authoritative records detached")
		game.run.PaintSystem.State.clear_ground(game.run.paint_system, Vector2(0, -2), 50.0)
		game.world.tick()
		check(game.world.paint_pages.strokes.slots.is_empty(),
			brush + " erased paint releases meshes and cache entries")
		await process_frame
	fixture()
	game.world.tick()
	check(game.world.brush_fx.frames.nodes.is_empty(), "same-seed new run has no retained meshes")


func overlap_budget() -> void:
	fixture()
	for i in 40:
		game.run.paint("bucket", Vector2(-0.6, -0.5), Vector2.UP, i % 6, 24, 4, 0,
			game.run.data.slots[0].id, false, {"base_reach": 3.0})
		advance(1.10)
	var renderer = game.world.brush_fx.frames
	check(game.run.data.paint.stamps.size() == 2, "forty real overlaid strokes retain only the latest two snapshots")
	check(game.world.paint_pages.strokes.slots.size() == 2 and renderer.nodes.is_empty(),
		"forty real overlaid strokes retain two paint descriptors and no geometry batches")
	check(not game.world.ground_mesh.visible and game.world.ground_mesh.mesh == null
		and game.world.paint_surface.coverage_image == null,
		"atlas-only ground never allocates a transparent fallback mesh or coverage image")
	var upload_count: int = game.world.paint_pages.uploads
	var coverage_mesh: Mesh = game.world.ground_mesh.mesh
	var before: Dictionary = game.run.data.duplicate(true)
	for i in 12:
		game.run.data.elapsed += 0.25
		game.world.tick()
	check(upload_count == game.world.paint_pages.uploads,
		"settled overlapping strokes keep their meshes throughout idle display updates")
	check(coverage_mesh == game.world.ground_mesh.mesh,
		"settled overlapping strokes do not rebuild the full coverage mesh four times a second")
	before.elapsed = game.run.data.elapsed
	check(before == game.run.data, "layer-aware rendering remains read-only")
	game.run.PaintSystem.State.clear_ground(game.run.paint_system, Vector2.ZERO, 50.0)
	Stamps.prune(game.run.data)
	game.world.tick()
	check(game.world.paint_pages.strokes.slots.is_empty(),
		"clearing releases both layers and their render cache entries")
	snapshot_budget()


func snapshot_budget() -> void:
	game.run.paint("bucket", Vector2.ZERO, Vector2.UP, 0, 24, 4, 0,
		game.run.data.slots[0].id, false, {"base_reach": 3.0})
	advance(1.10)
	var provider: Callable = game.world.read_model.snapshot_provider
	var captures := [0]
	game.world.read_model.snapshot_provider = func():
		captures[0] += 1
		return provider.call()
	game.draw_clock = 0.0
	game.simulation_enabled = true
	game._physics_process(0.1)
	game._process(0.1)
	game.simulation_enabled = false
	game.world.read_model.snapshot_provider = provider
	check(captures[0] == 1, "one physics/render pair captures the full detached world once")
	check(["paint", "ground", "effects", "enemies", "corpses", "hazards"].all(
		func(field): return not game.hud.snapshot.has(field)), "HUD never copies unused per-cell paint records")
	var authoritative: Dictionary = game.run.data.duplicate(true)
	check(not authoritative.ground.is_empty() and not authoritative.paint.stamps.is_empty(),
		"snapshot ownership probe contains real retained paint")
	game.world.read_model.data.ground.clear()
	game.world.read_model.data.paint.stamps.clear()
	check(authoritative == game.run.data, "reused presentation snapshot still cannot mutate authoritative paint")
	game.world.tick()


func flat_coverage_budget() -> void:
	fixture()
	game.run.paint("bucket", Vector2.ZERO, Vector2.UP, 0, 24, 4, 0,
		game.run.data.slots[0].id, false, {"base_reach": 3.0})
	advance(1.10)
	var state = game.run.PaintSystem.State
	var point := Vector2(40.25, 40.25)
	state.ground(game.run.paint_system, point, {"color": 2, "damage": 0.0,
		"source": game.run.data.slots[0].id, "round": 1})
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	var pages = game.world.paint_pages
	var index: int = (pages.half_grid + 1) * pages.half_grid * 2 + pages.half_grid + 1
	var map: Image = pages.pages[index]
	check(map.get_size() == Vector2i(64, 64) and map.get_pixel(16, 16).r == 3,
		"a distant blue flat cell is encoded in its own fixed page")
	check(before == game.run.data, "building pages is read-only")
	state.clear_ground(game.run.paint_system, point, 0.5)
	game.world.tick()
	check(map.get_pixel(16, 16).r == 0, "clearing the flat cell removes its colour")
	check(not game.run.data.ground.is_empty(), "flat cleanup leaves actual atlas paint intact")
	var uploads: int = pages.uploads
	for colour in [0, 1]:
		state.ground(game.run.paint_system, point, {"color": colour, "damage": 0.0,
			"source": game.run.data.slots[0].id, "round": 1})
	game.world.tick()
	check(map.get_pixel(16, 16).g == 2 and pages.uploads == uploads + 1,
		"two writes to a distant cell upload one page with both layers")


func benchmark() -> void:
	fixture()
	game.run.data.slots.clear()
	game.run.data.capacity = 6
	for species in ["fox", "bird", "squirrel", "ray", "fox", "bird"]:
		game.run.data.slots.append(game.run.instance(species))
	var enemy = game.run.ActorFactory.enemy(99101, {"archetype": "scraper", "pos": Vector2(0, -3),
		"health": 1000000.0, "boss": false, "elite": false}, Vector2.ZERO)
	enemy.grace = 0.0
	enemy.entering = false
	enemy.ai_state = "approach"
	enemy.cooldown = 10000.0
	enemy.clean = 10000.0
	game.run.data.enemies = [enemy]
	game.run.data.next_id = 99102
	game.run.data.invulnerable = 10000.0
	game.world.tick()
	game.simulation_enabled = true
	Engine.max_fps = 60
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var gpu: Array = []
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var physics: Array = []
	var frames: Array = []
	var last := Time.get_ticks_usec()
	for i in 600:
		if game.paused or game.hud._page == "pause":
			game.hud._resume()
		var start := Time.get_ticks_usec()
		game._physics_process(1.0 / 60.0)
		var duration := (Time.get_ticks_usec() - start) / 1000.0
		game._process(1.0 / 60.0)
		await process_frame
		var now := Time.get_ticks_usec()
		if i >= 60:
			var measured := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			if measured > 0.0:
				gpu.append(measured)
			physics.append(duration)
			frames.append((now - last) / 1000.0)
		last = now
	check(not game.run.data.ground.is_empty(), "benchmark really deposits paint")
	check(enemy.hp < 1000000.0, "benchmark really damages its moving target")
	var report := {"display": DisplayServer.get_name(), "physics": statistics(physics),
		"frame": statistics(frames), "viewport_gpu": statistics(gpu) if not gpu.is_empty() else {}, "seed": 111052, "simulation_seconds": 10,
		"warmup_frames": 60, "render_limit_fps": 60, "checks": checks, "failures": failures}
	if DisplayServer.get_name() != "headless":
		report.adapter = RenderingServer.get_video_adapter_name()
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png("user://tests/performance-benchmark.png")
	FileAccess.open("user://tests/performance-benchmark.json", FileAccess.WRITE).store_string(
		JSON.stringify(report, "\t") + "\n")
	print("PERFORMANCE_BENCHMARK ", JSON.stringify(report))


func static_resource_lifecycle() -> void:
	fixture()
	for frame in 3:
		await process_frame
	var registered: int = game.world.style.environment_materials.size()
	for cycle in 6:
		var stele: MeshInstance3D = game.world.paint_view.instances.get("scene:landing:0")
		check(is_instance_valid(stele), "landing stele uses paint view geometry")
		if not is_instance_valid(stele):
			return
		var old_material: WeakRef = weakref(stele.material_override)
		fixture()
		for frame in 3:
			await process_frame
		check(game.world.style.environment_materials.size() == registered,
			"same-seed reset releases all old registered static materials " + str(cycle))
		check(old_material.get_ref() == null, "old landmark material is really freed " + str(cycle))
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.style.sync_restoration([], game.radius)
	check(before == game.run.data, "material cleanup never changes authority")


func legacy_garden_visuals() -> void:
	fixture()
	game.world.tick()
	var meshes := {}
	for node in game.world.find_children("*", "MeshInstance3D", true, false):
		meshes[node] = node.mesh
	game.run.data.gardens = [{"pos": Vector2(2, 3), "life": 4.0}]
	game.world.tick()
	var current: Array[Node] = game.world.find_children("*", "MeshInstance3D", true, false)
	check(current.size() == meshes.size() and current.all(func(node): return meshes.get(node) == node.mesh),
		"legacy garden data neither creates a mesh nor replaces existing geometry")
	check(get_nodes_in_group("full_supply").is_empty(), "retired supply sprites are absent")
	game.run.data.gardens.clear()


func statistics(values: Array) -> Dictionary:
	values.sort()
	var total := 0.0
	var slow := 0
	for value in values:
		total += value
		if value > 33.33:
			slow += 1
	return {"n": values.size(), "mean_ms": total / values.size(),
		"p99_ms": values[int(values.size() * 0.99)], "p95_ms": values[int(values.size() * 0.95)], "max_ms": values.back(), "over_33ms": slow}


func execute() -> void:
	root.size = Vector2i(540, 960)
	DirAccess.make_dir_recursive_absolute("user://tests")
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/performance.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	if OS.get_cmdline_user_args().has("--benchmark"):
		await benchmark()
	else:
		bounds_contracts()
		await mesh_contracts()
		overlap_budget()
		flat_coverage_budget()
		await static_resource_lifecycle()
		legacy_garden_visuals()
	game.queue_free()
	game = null
	for i in 3:
		await process_frame
	print("PERFORMANCE ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
