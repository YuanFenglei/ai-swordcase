extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Ring = preload("res://full_game/stele_activation_ring.gd")
var checks := 0
var failures: Array[String] = []
var game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh() -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/node-auto.json"
	run.new_run(1500)
	run.choose_starter(0)
	run.data.slots = []
	run.data.enemies = []
	run.data.waves = []
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	run.data.player = run.data.node.pos + Vector2(0.0, -3.0)
	return run


func advance(run: RefCounted, count: int) -> void:
	for frame in count:
		run.tick(0.1)


func timer_rules() -> void:
	var run := fresh()
	check(not run.activate_node(), "click cannot bypass countdown")
	advance(run, 19)
	check(run.data.phase == "explore", "1.9 seconds cannot open")
	check(is_equal_approx(run.NodeActivation.progress(run.data.node), 0.95), "node fill tracks real elapsed time")
	run.tick(0.1)
	check(run.data.phase == "battle", "exact 2 seconds auto opens without party or pigment")
	check(run.data.waves.size() == 6 and run.data.cycle == 1, "exactly one guardian plan")
	var waves: Array = run.data.waves.duplicate(true)
	run.tick_node_activation(2.0)
	check(not run.activate_node() and waves == run.data.waves, "repeated timer and click cannot duplicate guardians")
	var blocked := fresh()
	Fixture.coat(blocked, 1.0)
	blocked.data.player = blocked.data.node.pos + Vector2(0, -4)
	advance(blocked, 25)
	check(blocked.data.phase == "explore", "100 percent paint cannot start a distant node")
	check(blocked.NodeActivation.progress(blocked.data.node) == 0.0, "paint does not create countdown progress")
	blocked.data.player = blocked.data.node.pos + Vector2(0, -3.01)
	advance(blocked, 20)
	check(blocked.data.phase == "explore", "3.01 metres remains outside")
	blocked.data.player = blocked.data.node.pos + Vector2(0, -3)
	blocked.data.node.obstacles = [{"pos": blocked.data.node.pos + Vector2(0, -1.5), "radius": 0.4}]
	advance(blocked, 20)
	check(blocked.NodeActivation.progress(blocked.data.node) == 0.0, "existing line-of-sight rule retained")
	var boss := fresh()
	boss.data.node = boss.data.map_nodes[6]
	boss.data.player = boss.data.node.pos + Vector2(0, -2.8)
	for frame in 25:
		boss.tick_node_activation(0.1)
	check(boss.data.phase == "explore", "Boss remains locked before three victories")
	boss.data.planet_clears = 3
	check(Fixture.open_node(boss), "unlocked Boss uses same two-second timer")
	check(not boss.activate_node() and boss.data.cycle == 1, "Boss cannot open twice")


func interruption_and_save() -> void:
	var run := fresh()
	advance(run, 8)
	var elapsed: float = run.data.node.activation_elapsed
	run.data.panel = "upgrades"
	advance(run, 25)
	check(run.data.node.activation_elapsed == elapsed, "modal freezes timer")
	run.data.panel = ""
	run.damage_player()
	check(run.data.node.activation_elapsed == elapsed, "hit does not reset timer")
	run.data.player = run.data.node.pos + Vector2(0, -3.01)
	run.tick(0.1)
	check(run.NodeActivation.progress(run.data.node) == 0.0, "leaving range resets immediately")
	run.data.player = run.data.node.pos + Vector2(0, -2.8)
	advance(run, 8)
	run.checkpoint = run.data.duplicate(true)
	check(run.save_game(), "save partial countdown")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "reload partial countdown")
	check(is_equal_approx(restored.data.node.activation_elapsed, 0.8), "elapsed round trip preserved")
	check(is_equal_approx(restored.checkpoint.node.activation_elapsed, 0.8), "checkpoint elapsed preserved")
	advance(restored, 11)
	check(restored.data.phase == "explore", "load does not complete early")
	restored.tick(0.1)
	check(restored.data.phase == "battle", "remaining duration completes after reload")
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(run.save_path))
	payload = run.decode(payload)
	for invalid in [-0.1, 2.1, "bad", INF]:
		var malformed: Dictionary = payload.duplicate(true)
		malformed.run.node.activation_elapsed = invalid
		check(not run.valid_save(malformed), "invalid current countdown rejected: " + str(invalid))
		malformed = payload.duplicate(true)
		malformed.checkpoint.map_nodes[0].activation_elapsed = invalid
		check(not run.valid_save(malformed), "invalid checkpoint countdown rejected: " + str(invalid))
	for state in [payload.run, payload.checkpoint]:
		state.node.erase("activation_elapsed")
		for node in state.map_nodes:
			node.erase("activation_elapsed")
	check(run.valid_save(payload), "legacy v3 without countdown remains valid")
	var switched := fresh()
	advance(switched, 8)
	var old: Dictionary = switched.data.node
	switched.data.player = switched.data.map_nodes[1].pos + Vector2(0, -2.8)
	switched.tick(0.1)
	check(switched.NodeActivation.progress(old) == 0.0, "switching focus resets prior node")
	check(is_equal_approx(switched.data.node.activation_elapsed, 0.1), "new node begins independently")


func check_ring(id: int, expected: int) -> void:
	for label in game.world.node_labels:
		if int(label.get_meta("navigation_id")) != id:
			continue
		var ring: Ring = label.get_meta("activation_ring")
		check(ring.visible and ring.lit_count == expected, "stele %d displays %d lit dots" % [id, expected])
		check(int(ring.ink.get_shader_parameter("lit_count")) == expected, "ring sets its actual shader count")
		if DisplayServer.get_name() != "headless":
			check(ring.mesh.get_surface_count() == 1, "ring uses one surface")
		return
	check(false, "planned stele has no ring: %d" % id)


func check_geometry(state: Dictionary) -> void:
	var surfaces: Dictionary = game.world.read_model.surfaces.surfaces
	for node in state.map_nodes:
		var inner := "node:%d:" % node.id
		var retired := "scene:%d:house:" % node.id
		check(surfaces.keys().filter(func(id): return id.begins_with(inner)).size() == 4,
			"one central stele with all four parts")
		check(not surfaces.keys().any(func(id): return id.begins_with(retired)), "no retired side-stele surface")
		check_ring(node.id, 0)
	check(game.world.node_labels.size() == state.map_nodes.size(), "one ring per stele")
	check(surfaces.has("scene:landing:0"), "independent landmark tower stays")


func check_stele(node_id: int, progress: float) -> void:
	for part in 4:
		var id := "node:%d:%d" % [node_id, part]
		var material: ShaderMaterial = game.world.paint_view.instances[id].material_override
		check(material.shader.resource_path == "res://full_game/stele_surface.gdshader", "central stele keeps its material")
		check(is_equal_approx(float(material.get_shader_parameter("node_fill_progress")), progress),
			"the rainbow reveal and ring share the clock")
		var centre: Vector2 = material.get_shader_parameter("node_fill_half_size")
		check(centre.distance_to(Vector2(1.505, 3.1825)) < 0.001, "the four parts share the same face centre")


func scene_checks() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/node-auto-scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	for frame in 4:
		await process_frame
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 1500})
		game.run.choose_starter(0)
		game.hud._resume()
		game.run.data.slots = []
		game.run.data.enemies = []
		game.run.data.spawn_clock = 10000.0
		var state: Dictionary = game.run.data
		var node: Dictionary = state.node
		node.schemes[0].color = 2
		var node_id := int(node.id)
		move_to(node.pos + Vector2(0, -2.8))
		check_geometry(state)
		check_stele(node_id, 0.0)
		game.simulation_enabled = true
		game.set_physics_process(false)
		advance_host(10)
		var elapsed: float = node.get("activation_elapsed", 0.0)
		check(is_equal_approx(elapsed, 1.0), "host drives the same two-second clock")
		check_ring(node_id, 12)
		check_stele(node_id, 0.5)
		check_ring(int(state.map_nodes[1].id), 0)
		game.set_paused(true)
		advance_host(25)
		check(node.activation_elapsed == elapsed, "host pause freezes activation")
		check_ring(node_id, 12)
		game.hud._resume()
		check(game.hud._top_panel.find_children("*", "Button", true, false) == [game.hud._pause_button],
			"auto-opening never shows a manual button")
		check(game.hud._stele_count.text == "0/6", "half-open stele has not activated")
		await capture(width, elapsed)
		move_to(node.pos + Vector2(0, -3.5))
		advance_host(1)
		check_ring(node_id, 0)
		move_to(node.pos + Vector2(0, -2.8))
		advance_host(19)
		check_ring(node_id, 22)
		advance_host(1)
		check(game.run.data.phase == "battle", "host auto opens without input")
		check(node.locked.color == 2, "visual design does not replace the encounter scheme")
		check(game.hud._stele_count.text == "1/6", "stele counts as soon as guards appear")
		check_ring(node_id, 24)
		check_stele(node_id, 1.0)
		state.enemies.clear()
		state.waves.clear()
		game.run.complete_node()
		game.world.tick()
		check(game.run.data.phase == "restoring", "host enters restoration")
		check_ring(node_id, 24)
		Fixture.finish_restoration(game.run)
		game.world.tick()
		check(game.run.data.panel == "pet_reward", "original reward flow completes")
		check_ring(node_id, 24)
	game.queue_free()
	await process_frame


func move_to(point: Vector2) -> void:
	game.run.data.player = point
	game._restore_position()
	game.world.tick_actors()


func advance_host(frames: int) -> void:
	for frame in frames:
		game._physics_process(0.1)
	game.world.tick_actors()
	game.refresh_ui()


func capture(width: int, elapsed: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.simulation_enabled = false
	for frame in 3:
		await process_frame
	game.hud._resume()
	check(is_equal_approx(game.run.data.node.activation_elapsed, elapsed),
		"capture wait preserves the countdown")
	RenderingServer.force_draw(false)
	var path := "user://tests/node-auto-%d.png" % width
	check(root.get_texture().get_image().save_png(path) == OK, "capture actual half-lit ring")
	game.simulation_enabled = true


func ring_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.0
	root.add_child(viewport)
	viewport.add_child(camera)
	camera.position = Vector3.UP * 10.0
	camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	camera.current = true
	var ring := Ring.new()
	ring.setup(func(point: Vector2, height: float) -> Vector3:
		return Vector3(point.x, height, point.y), Vector2.ZERO)
	viewport.add_child(ring)
	ring.set_progress(0.0, 1.0)
	await process_frame
	RenderingServer.force_draw(false)
	var empty := viewport.get_texture().get_image()
	ring.set_progress(0.5, 1.0)
	RenderingServer.force_draw(false)
	var half := viewport.get_texture().get_image()
	ring.set_progress(1.0, 1.0)
	RenderingServer.force_draw(false)
	var full := viewport.get_texture().get_image()
	for index in Ring.DOT_COUNT:
		var point: Vector2 = Ring.dot_offset(index)
		var pixel := Vector2i(camera.unproject_position(Vector3(point.x, 0.048, point.y)))
		var first_half: bool = index < 12
		check(changed_pixel(full, empty, pixel), "GPU shows lit dot %d" % index)
		check(changed_pixel(half, empty, pixel) == first_half, "GPU lights the clockwise prefix: %d" % index)
	viewport.queue_free()


func changed_pixel(a: Image, b: Image, pixel: Vector2i) -> bool:
	var diff := a.get_pixelv(pixel) - b.get_pixelv(pixel)
	return maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) > 0.12


func execute() -> void:
	timer_rules()
	interruption_and_save()
	check(Ring.dot_offset(0).is_equal_approx(Vector2(0, -3)), "ring starts at north")
	check(Ring.dot_offset(6).is_equal_approx(Vector2(3, 0)), "quarter turn moves clockwise toward east")
	check(Ring.dot_offset(12).is_equal_approx(Vector2(0, 3)), "half turn reaches south")
	await scene_checks()
	await ring_pixels()
	print("NODE_AUTO checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
