extends SceneTree
## Boundary settlement uses a real activated node with cleared guard queues.
const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Restoration = preload("res://full_game/node_restoration.gd")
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


func fresh(boss: bool = false) -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/restoration.json"
	run.new_run(171117)
	run.data.spawn_clock = 10000.0
	if boss:
		run.data.planet_clears = 3
		run.data.node = run.data.map_nodes[6]
	check(Fixture.open_node(run), "real node activation")
	run.data.enemies = []
	run.data.waves = []
	return run


func gameplay(state: Dictionary) -> Dictionary:
	var copy := state.duplicate(true)
	copy.erase("restoration")
	return copy


func drop(run: RefCounted, offset: Vector2, color: int, amount: int) -> int:
	var id: int = run.characters.allocate_id()
	run.data.fragments.append({"id": id, "pos": run.data.player + offset, "color": color, "amount": amount})
	return id


func absorption_checks(choice: int) -> void:
	var run := fresh()
	var starter_color := int(Run.C.SPECIES[run.data.slots[0].species].color)
	var reward_color := int(Run.C.SPECIES[run.data.node.reward_choices[0]].color)
	drop(run, Vector2.ZERO, starter_color, 12)
	drop(run, Vector2(80, 50), reward_color, 12)
	run.complete_node()
	var stock := PackedInt64Array([0, 0, 0, 0, 0, 0])
	for item in run.data.fragments:
		stock[item.color] += item.amount
	var origins: Array = run.data.fragments.duplicate(true)
	for frame in 14:
		run.advance(0.1)
	run._tick_fragments()
	check(run.data.fragments == origins and run.data.xp == 0 and run.data.level == 1,
		"near, far and stele drops retain origins and credit nothing before arrival")
	run.advance(0.1)
	check(run.data.fragments.is_empty() and PackedInt64Array(run.data.fragment_received) == stock
		and PackedInt64Array(run.data.color_fragments) == stock,
		"all drops arrive together and credit each colour once")
	check(run.data.level == 3 and run.data.pending_levels == 2 and run.data.xp == 0 and run.data.panel == "",
		"two XP thresholds queued without opening cards during the hold")
	check(run.save_game() and run.load_game(), "restore the credited hold")
	Fixture.finish_restoration(run)
	var token := int(run.data.decision_id)
	check(not run.choose_reward(0, token - 1) and not run.choose_reward(100, token), "invalid choices leave pet pending")
	run.progression.auto_grow()
	check(run.data.slots[0].stage == 1 and PackedInt64Array(run.data.color_fragments) == stock,
		"no growth on reward page or rejected choice")
	check(run.choose_reward(choice, token), "resolve the stele choice once")
	var expected := stock.duplicate()
	expected[starter_color] -= 12
	check(run.data.slots[0].stage == 2, "existing pet grows on both selection and skip")
	if choice >= 0:
		expected[reward_color] -= 12
		check(run.data.slots.size() == 2 and run.data.slots[1].stage == 2, "selected teammate participates in growth")
	check(PackedInt64Array(run.data.color_fragments) == expected
		and run.data.panel == "upgrades" and run.data.pending_levels == 1,
		"spend only growth costs before opening first earned XP choice")
	check(not run.choose_reward(choice, token) and run.save_game() and run.load_game(),
		"reject repeated reward and reload XP decision")
	check(PackedInt64Array(run.data.color_fragments) == expected and PackedInt64Array(run.data.fragment_received) == stock,
		"reload cannot repeat credit or cost")
	for i in 2:
		check(run.skip_upgrade(int(run.data.decision_id)), "each earned level gives one decision")
	check(run.data.panel == "" and run.data.pending_levels == 0, "two decisions drain the queue")


func boss_absorption() -> void:
	var run := fresh(true)
	drop(run, Vector2(-65, 37), int(Run.C.SPECIES[run.data.slots[0].species].color), 12)
	run.complete_node()
	# An older restoring save can already be in the hold with uncollected drops.
	run.data.restoration.elapsed = 1.6
	check(run.save_game() and run.load_game(), "load old-style hold with ground drops")
	run.advance(0.1)
	check(run.data.fragments.is_empty() and run.data.slots[0].stage == 1 and run.data.pending_levels == 1,
		"outstanding drops settle once before final stele hold ends")
	Fixture.finish_restoration(run)
	check(run.data.phase == "explore" and run.data.panel == "upgrades" and run.data.slots[0].stage == 2,
		"Boss settles growth without a pet choice and opens only earned XP")
	check("传送门" in run.message and "进化至2阶" in run.message,
		"final stele publishes both departure and growth messages")
	check(not run.next_planet() and run.skip_upgrade(int(run.data.decision_id)) and Fixture.enter_portal(run),
		"final travel waits for earned choice")


func flow_checks() -> void:
	var run := fresh()
	var locked: Array = run.data.node.reward_choices.duplicate()
	var xp: int = run.data.xp
	run._simulate(0.1)
	check(run.data.phase == "restoring" and run.data.panel == "", "settlement enters unobscured restoration")
	check(run.data.xp == xp and run.data.fragments.any(func(drop): return drop.amount == 6),
		"same tick cannot pick up newly settled node reward")
	check(not run.allows_simulation() and not run.safe(), "gameplay and roster mutations blocked")
	check(not run.choose_reward(0, int(run.data.decision_id)), "early reward request rejected")
	check(not run.next_planet(), "departure blocked during restoration")
	run.data.pending_levels = 1
	var before := gameplay(run.data)
	var random_state: int = run.rng.state
	var motion_called := [false]
	for frame in 9:
		run.advance(0.1, false, func(_dt, _speed):
			motion_called[0] = true
			return Vector2.ONE)
	check(not motion_called[0], "system pause never calls player motion")
	check(gameplay(run.data) == before, "actors, attacks, damage, pickups, timers and RNG fields remain frozen")
	check(run.rng.state == random_state, "presentation consumes no random draws")
	check(is_equal_approx(run.data.restoration.elapsed, 0.9), "main loop continues presentation time")
	var visible := Restoration.regions(run.data)
	check(visible.back().radius > 0.0 and visible.back().radius < 22.0, "visual radius expands while logical radius is full")
	check(run.data.restored.back().radius == 22.0, "presentation does not alter protected-area authority")
	var progress: float = run.data.restoration.elapsed
	run.advance(0.1, true)
	run.advance(NAN)
	run.advance(-1.0)
	check(run.data.restoration.elapsed == progress, "external pause and invalid delta cannot advance presentation")
	run.open_pending_upgrade()
	check(run.data.pending_levels == 1 and run.data.panel == "", "XP selection waits behind restoration")
	check(run.save_game(), "save mid restoration")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load mid restoration")
	check(loaded.data.phase == "restoring" and loaded.data.panel == "", "resume before reward")
	check(is_equal_approx(loaded.data.restoration.elapsed, progress), "resume exact presentation progress")
	check(loaded.data.reward_choices == locked, "resume fixed candidates")
	for frame in 6:
		loaded.advance(0.1)
	check(loaded.data.panel == "" and loaded.data.phase == "restoring", "full colour holds before cards")
	check(is_equal_approx(Restoration.regions(loaded.data).back().radius, 22.0), "full colour reached before hold finishes")
	var frozen_elapsed: float = loaded.data.elapsed
	Fixture.finish_restoration(loaded)
	check(loaded.data.phase == "reward" and loaded.data.panel == "pet_reward", "cards open after full reveal and hold")
	check(loaded.data.elapsed == frozen_elapsed, "transition never runs gameplay between stages")
	var token := int(loaded.data.decision_id)
	var drops: int = loaded.data.fragments.size()
	loaded.complete_node()
	loaded.advance(0.1)
	check(loaded.data.decision_id == token and loaded.data.fragments.size() == drops, "late updates cannot repeat settlement or reward")
	check(loaded.choose_reward(-1, token), "skip after restoration")
	check(loaded.data.panel == "upgrades" and loaded.data.pending_levels == 0, "deferred XP choice follows node choice")
	check(not loaded.allows_simulation(), "deferred XP keeps systems paused")
	check(loaded.skip_upgrade(int(loaded.data.decision_id)), "finish deferred XP")
	loaded.advance(0.1, true)
	check(loaded.data.elapsed == frozen_elapsed, "other pause remains after reward")
	loaded.advance(0.1)
	check(loaded.data.elapsed > frozen_elapsed, "gameplay resumes only after all choices and pauses")
	check(not loaded.choose_reward(0, token), "stale reward rejected")


func compatibility_checks() -> void:
	var run := fresh(true)
	run.complete_node()
	check(run.data.planet_won and run.data.phase == "restoring", "Boss completion also shows restoration")
	check(not run.departure_offer().available, "Boss cannot depart during reveal")
	var reveal := Restoration.planet_reveal(run.data, run.world_radius)
	check(reveal.w == 0.0 and Vector3(reveal.x, reveal.y, reveal.z).is_normalized(), "Boss reveal begins at the stele on the sphere")
	run.advance(0.1)
	var advancing := Restoration.planet_reveal(run.data, run.world_radius)
	check(advancing.w > 0.0 and advancing.w < 1.0, "planet reveal advances on presentation time")
	run.advance(0.1, true)
	check(advancing == Restoration.planet_reveal(run.data, run.world_radius), "planet reveal freezes with external pause")
	Fixture.finish_restoration(run)
	check(run.data.phase == "explore" and run.data.panel == "", "Boss returns to explore without invented pet reward")
	check(Restoration.planet_reveal(run.data, run.world_radius).w == 1.0, "won planet stays fully restored in exploration")
	check(run.data.restored.size() == 1 and run.data.restored[0].radius == 22.0, "planet reveal does not enlarge painted protection")
	check(run.save_game(), "save ordinary completed state without restoration field")
	var victory := Run.new()
	victory.save_path = run.save_path
	check(victory.load_game() and Restoration.planet_reveal(victory.data, victory.world_radius).w == 1.0,
		"completed planet resumes fully coloured without a new save field")
	check(Fixture.enter_portal(victory) and Restoration.planet_reveal(victory.data, victory.world_radius).w == -1.0,
		"next planet is polluted again")
	var normal := fresh()
	normal.complete_node()
	var payload: Dictionary = normal.SaveRepository.Codec.payload(normal.data, {}, normal.profile, normal.settings)
	check(normal.valid_save(payload), "new restoring save schema accepted")
	for bad in [-0.1, NAN, 999.0, "invalid"]:
		var candidate: Dictionary = payload.duplicate(true)
		candidate.run.restoration.elapsed = bad
		check(not normal.valid_save(candidate), "invalid presentation elapsed rejected")
	var mismatched: Dictionary = payload.duplicate(true)
	mismatched.run.restoration.node_id = -900
	check(not normal.valid_save(mismatched), "wrong presentation node rejected")
	Fixture.finish_restoration(normal)
	check(normal.save_game(), "save pending reward")
	var loaded := Run.new()
	loaded.save_path = normal.save_path
	check(loaded.load_game() and loaded.data.panel == "pet_reward", "old-style pending reward stays pending without replay")
	while loaded.data.slots.size() < 6:
		loaded.characters.join(loaded.instance("fox"))
	check(not loaded.allows_simulation(), "restored reward remains paused before choice")
	check(loaded.choose_reward(0, int(loaded.data.decision_id)), "restored node reward is selected")
	check(loaded.data.slots.size() == 7 and loaded.data.panel != "reward",
		"a restored reward joins directly beyond the old cap")


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for frame in 3:
		await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png("user://tests/restoration-" + label + ".png") == OK,
		"capture " + label)


func find_button(node: Node, label: String) -> Button:
	if node is Button and node.text == label:
		return node
	for child in node.get_children():
		var found := find_button(child, label)
		if found != null:
			return found
	return null


func tap_skip() -> void:
	var button := find_button(game.hud._content, "跳过本次奖励")
	check(button != null, "post-reveal skip is touch reachable")
	if button == null:
		return
	for frame in 3:
		await process_frame
	var scroll: ScrollContainer = game.hud._content.get_parent()
	scroll.ensure_control_visible(button)
	await process_frame
	check(scroll.get_global_rect().has_point(button.get_global_rect().get_center()),
		"skip button is visible after scrolling")
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	check(game.run.data.phase == "explore" and game.run.data.panel == "", "native touch skip resumes exploration")


# Draw the production shader functions to a tiny viewport, including samples that
# cannot be seen from the default camera. Red = original colour, green = paint visibility.
func sample_environment(center: Vector3, radius: float) -> Array[Color]:
	var points := PackedVector3Array()
	var tangent := center.cross(Vector3.UP).normalized()
	for chord: float in [5.0, 19.0, 29.0, 41.0, radius * 2.0]:
		var angle := 2.0 * asin(chord / (radius * 2.0))
		points.append(center.rotated(tangent, angle) * radius)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(120, 12)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var strip := ColorRect.new()
	strip.size = Vector2(120, 12)
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
#include "res://full_game/environment_state.gdshaderinc"
uniform vec3 points[5];
void fragment() {
	vec3 p = points[min(4, int(UV.x * 5.0))];
	COLOR = vec4(environment_recovery(p), environment_paint_visibility(p), 0.0, 1.0);
}"""
	var probe := ShaderMaterial.new()
	probe.shader = shader
	probe.set_shader_parameter("points", points)
	for key: String in ["environment_surface", "planet_radius", "restored_count", "restored_regions", "restored_visual_radii", "planet_reveal"]:
		probe.set_shader_parameter(key, game.planet_material.get_shader_parameter(key))
	strip.material = probe
	viewport.add_child(strip)
	await process_frame
	RenderingServer.force_draw(false)
	var image := viewport.get_texture().get_image()
	var samples: Array[Color] = []
	for i in points.size():
		samples.append(image.get_pixel(i * 24 + 12, 6))
	viewport.free()
	return samples


func flora_mesh() -> MeshInstance3D:
	return game.world.static_root.get_node("SpringDecor/SpringDecorMesh")


func check_flora(before: Dictionary) -> void:
	var mesh := flora_mesh()
	var trees: Array = mesh.get_meta("tree_points")
	var shrubs: Array = mesh.get_meta("shrub_points")
	var added: Array = mesh.get_meta("restored_shrub_points")
	check(trees.size() < before.trees.size(), "clearing a normal stele thins the decorative trees")
	check(trees.all(func(point: Vector2) -> bool: return point in before.trees), "retained trees stay in place")
	check(shrubs.slice(0, before.shrubs.size()) == before.shrubs and added.size() >= 4,
		"restoration adds shrubs without relocating the original meadow")
	check(shrubs.slice(before.shrubs.size()) == added and added.size() <= 7, "new shrubs are bounded and rendered")
	for i in added.size():
		for j in i:
			check(added[i].distance_to(added[j]) >= 2.64, "restoration shrubs keep clean spacing")


func gpu_planet_checks() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var run: RefCounted = game.run
	game.ui_action("new_run", {"seed": 171117})
	game.hud._resume()
	run.data.planet_clears = 3
	run.data.node = run.data.map_nodes[6]
	check(Fixture.open_node(run), "final stele starts through its proximity timer")
	var center: Vector3 = game.world.normal(run.data.node.pos)
	var opposite := Restoration.Coordinates.planar(-center, game.radius)
	var player: Vector2 = run.data.player
	run.data.player = opposite
	game._restore_position()
	game.world.tick()
	game.refresh_ui()
	await capture("planet-antipode-before")
	game.hud._resume()
	run.data.player = player
	run.data.enemies.clear()
	run.data.waves.clear()
	game._restore_position()
	run.complete_node()
	game.world.tick()
	game.refresh_ui()
	var first := await sample_environment(center, game.radius)
	check(first[1].r < 0.03 and first[4].r < 0.03, "Boss win does not pop in distant colours on frame zero")
	for frame in 7:
		run.advance(0.1)
	game.world.tick()
	var middle := await sample_environment(center, game.radius)
	check(middle[1].r > 0.95 and middle[4].r < 0.03, "whole-planet wash moves outward before reaching opposite hemisphere")
	for frame in 8:
		run.advance(0.1)
	game.world.tick()
	var full := await sample_environment(center, game.radius)
	check(full.all(func(sample: Color) -> bool: return sample.r > 0.95), "antipode and near shore have full original colour by the hold")
	check(full[0].g < 0.03 and full[4].g > 0.95, "whole-planet colour does not disable distant paint")
	Fixture.finish_restoration(run)
	run.data.player = opposite
	game._restore_position()
	game.world.tick()
	game.hud._resume()
	game.refresh_ui()
	await capture("planet-antipode")
	check(Fixture.enter_portal(run), "leave the fully coloured planet via its portal")
	game.world.tick()
	var landing := await sample_environment(center, game.radius)
	check(landing[4].r < 0.03, "new world material does not inherit the won planet's colour")


func scene_checks() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/restoration-scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	for frame in 4:
		await process_frame
	game.set_physics_process(false)
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 171117})
		game.hud._resume()
		game.run.data.spawn_clock = 10000.0
		var original := flora_mesh()
		var before := {"trees": original.get_meta("tree_points"), "shrubs": original.get_meta("shrub_points")}
		check(original.get_meta("restored_shrub_points").is_empty(), "unsettled meadow does not add restoration shrubs")
		check(Fixture.open_node(game.run), "scene node starts")
		game.run.data.enemies = []
		game.run.data.waves = []
		game._restore_position()
		var first_remains := remains()
		game.run.data.corpses = [first_remains]
		var left := drop(game.run, Vector2(-5, 0), 1, 1)
		var right := drop(game.run, Vector2(6, 0), 2, 1)
		if width == 540:
			game.world.tick()
			game.refresh_ui()
			await capture("meadow-before")
			game.hud._resume()
		game.run.complete_node()
		game.world.tick()
		game.refresh_ui()
		check(not game.hud.modal_open and not game.hud.joystick.input_enabled, "no cards and no touch movement during reveal")
		check_flora(before)
		var display = game.world.fragment_display
		var target: Vector3 = game.world.position_on(game.run.data.player, 0.8)
		var start_left: Vector3 = display.markers[left].position
		var start_right: Vector3 = display.markers[right].position
		check(start_left.distance_to(start_right) > 9, "drops start at separate real positions")
		await capture("start-%d" % width)
		game.hud._resume()
		game.simulation_enabled = true
		var frozen: float = game.run.data.elapsed
		for frame in 8:
			game._physics_process(0.1)
		check(game.run.data.phase == "restoring" and game.run.data.restoration.elapsed > 0.7,
			"actual host dispatches main loop while gameplay paused")
		var regions: PackedVector4Array = game.planet_material.get_shader_parameter("restored_regions")
		check(regions[0].w > 0.0 and regions[0].w < 22.0, "terrain shader receives intermediate restoration radius")
		check(not game.hud.modal_open and game.run.data.elapsed == frozen, "mid reveal leaves view clear and gameplay frozen")
		display.align(game.world)
		for sample in [[left, start_left], [right, start_right]]:
			var marker: MeshInstance3D = display.markers[sample[0]]
			check(marker.visible and marker.position.distance_to(target) < sample[1].distance_to(target) * 0.8
				and marker.position.distance_to(target) > 0.4, "both sides converge during colour spread")
		await capture("middle-%d" % width)
		game.hud._resume()
		for frame in 8:
			game._physics_process(0.1)
		check(game.run.data.phase == "restoring", "full-colour hold precedes panel in host")
		check(not display.markers.has(left) and not display.markers.has(right), "markers disappear before selection")
		if width == 540 and DisplayServer.get_name() != "headless":
			var center: Vector3 = game.world.normal(game.run.data.node.pos)
			var colours := await sample_environment(center, game.radius)
			check(colours[1].r > 0.95 and colours[1].g < 0.05, "normal at 19m is fully coloured and protected")
			check(colours[2].r > 0.05 and colours[2].r < 0.95 and colours[2].g > 0.95 and colours[3].r < 0.03,
				"normal wash is soft and paintable at 29m and is gone by 41m")
		await capture("full-%d" % width)
		game.hud._resume()
		for frame in 2:
			game._physics_process(0.1)
		game.refresh_ui()
		check(game.hud._page == "pet_reward" and game.hud.modal_open, "actual host opens pet cards after reveal")
		await capture("cards-%d" % width)
		game.simulation_enabled = false
		await tap_skip()
		if width == 540:
			await second_node_checks(first_remains.id)
	await gpu_planet_checks()
	game.queue_free()
	await process_frame


func remains() -> Dictionary:
	return {"id": game.run.characters.allocate_id(), "pos": game.run.data.node.pos + Vector2(3, 0),
		"converted": false, "major": 2, "boss": false}


func ecology_sprites(id: int) -> Array:
	return get_nodes_in_group("full_decoration").filter(func(sprite):
		return sprite.get_meta("paint_actor_id", 0) == -3000000000 - id)


func second_node_checks(first_id: int) -> void:
	var world: Node3D = game.world
	var path := NodePath("SpringDecor/SpringDecorMesh")
	var mesh := world.static_root.get_node_or_null(path) as MeshInstance3D
	var first_sprites := ecology_sprites(first_id)
	check(mesh != null and first_sprites.size() == 1, "first node retains vegetation and converted remains")
	if mesh == null or first_sprites.size() != 1:
		return
	var first_position: Vector3 = first_sprites[0].global_position
	var creek: Mesh = world.restored_mesh.mesh
	game.run.data.player = game.run.data.map_nodes[1].pos
	game.run.level.focus_node()
	check(Fixture.open_node(game.run), "activate a second distinct node")
	game.run.data.enemies = []
	game.run.data.waves = []
	var second_remains := remains()
	game.run.data.corpses = [second_remains]
	var started := Time.get_ticks_usec()
	game.run.complete_node()
	world.tick()
	print("SECOND_NODE settlement_and_view_ms=", (Time.get_ticks_usec() - started) / 1000.0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		print("SECOND_NODE through_frame_post_draw_ms=", (Time.get_ticks_usec() - started) / 1000.0)
	await process_frame
	check(game.run.data.restored.size() == 2, "both node regions remain permanently restored")
	check(is_instance_valid(mesh) and mesh.is_visible_in_tree() and world.restored_mesh.mesh == creek,
		"second settlement retains the live vegetation and creek meshes")
	check(is_instance_valid(first_sprites[0]) and first_sprites[0].global_position == first_position,
		"first node ecology keeps the same instance and placement")
	world.tick()
	check(ecology_sprites(second_remains.id).size() == 1, "second node adds its own converted ecology once")
	if not is_instance_valid(mesh):
		return
	var revealed: PackedVector4Array = mesh.material_override.get_shader_parameter("restored_regions")
	check(revealed[0].w == 22.0 and revealed[1].w == 0.0, "first grove stays in colour when second reveal begins")
	game.run.settings.low_fx = true
	world.tick()
	check(world.static_root.get_node(path) == mesh and not world.extra_flowers.visible,
		"lower effects hide optional flowers without rebuilding the grove")
	var layout: Array = mesh.get_meta("shrub_points")
	check(game.run.save_game() and game.run.load_game(), "round trip two restored regions with second node focused")
	var loaded_mesh: MeshInstance3D = world.static_root.get_node(path)
	check(loaded_mesh.get_meta("shrub_points") == layout, "reload reconstructs the same planted positions")
	check(ecology_sprites(first_id).size() == 1 and ecology_sprites(second_remains.id).size() == 1,
		"reloaded map has one sprite for each saved converted remain")
	game.run.new_run(171117)
	check(ecology_sprites(first_id).is_empty() and ecology_sprites(second_remains.id).is_empty(),
		"new run with the same seed clears the previous run's ecology")


func execute() -> void:
	absorption_checks(0)
	absorption_checks(-1)
	boss_absorption()
	flow_checks()
	compatibility_checks()
	await scene_checks()
	print("NODE_RESTORATION checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
