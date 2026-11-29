extends SceneTree
## Regressions from the 5 → 6 → 1 first-planet route. Tests use an isolated run.
const Config = preload("res://full_game/enemy_config.gd")
const Attacks = preload("res://full_game/enemy_attacks.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
var game
var checks := 0
var failures: Array[String] = []
var folder := ProjectSettings.globalize_path("res://../../_local/playability-1118").simplify_path()


func _initialize() -> void:
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for frame in 3:
		await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, label)


func move_to(point: Vector2) -> void:
	game.run.data.player = point
	game.run.focus_node()
	game._restore_position()
	game.world.tick()
	game.refresh_ui()


func guards(node: Dictionary) -> void:
	var run = game.run
	move_to(node.pos + Vector2(0, -2.8))
	check(Fixture.open_node(run), "two seconds at node " + str(node.id))
	check(run.snapshot().guards_remaining == 6, "six queued guards")
	var ambient: Dictionary = run.characters.create_enemy(Config.spawn(
		{"pos": node.pos + Vector2(4, -5), "archetype": "scraper", "boss": false, "elite": false},
		1, run.data.boss_type))
	ambient.grace = 0
	ambient.ai_state = "approach"
	# Advance actual entrance queues, so a guard is never counted in both forms.
	run.data.battle_time += 30.0
	for step in 48:
		run._tick_waves(0.5)
		if run.data.waves.is_empty():
			break
	check(run.data.waves.is_empty() and run.snapshot().guards_remaining == 6, "six live, mob excluded")
	for enemy in run.data.enemies.duplicate():
		if enemy.get("encounter", false):
			enemy.grace = 0
			enemy.ai_state = "approach"
			if run.snapshot().guards_remaining == 1:
				enemy.pos = run.data.player + Vector2(1.7, -2.0)
				game.world.tick()
				game.refresh_ui()
				var actor = game.world.actors["enemy_" + str(enemy.id)]
				check(actor.label.visible and actor.label.text.contains("守卫"), "last guard marked")
				check(not game.world.actors["enemy_" + str(ambient.id)].label.visible, "ambient unmarked")
				check(game.hud._coverage.text.contains("剩余 1"), "last guard shown in HUD")
				if node.id == 4:
					await capture("last-guard")
			run.damage_enemy(enemy, 100000, 0)
	run.complete_node()
	check(run.data.phase == "restoring", "ambient enemies do not block settlement")
	Fixture.finish_restoration(run)
	check(run.choose_reward(0, int(run.data.decision_id)), "one reward from " + node.title)
	finish_xp_choices()


func finish_xp_choices() -> void:
	var run = game.run
	for i in int(run.data.pending_levels) + 1:
		if run.data.panel != "upgrades":
			break
		check(run.skip_upgrade(int(run.data.decision_id)), "resolve the earned XP choice before exploring")
	check(run.data.panel == "" and run.data.pending_levels == 0, "earned XP choices fully settled")


func tracking() -> void:
	var run = game.run
	var final_node: Dictionary = run.data.map_nodes[6]
	var nearby: Dictionary = run.data.map_nodes[2]
	for size in [Vector2i(360, 800), Vector2i(540, 960)]:
		root.size = size
		await process_frame
		move_to(nearby.pos + Vector2(0, -2.6))
		game.ui_action("track_node", {"id": final_node.id})
		var ui = game.hud
		var goal: Dictionary = ui.snapshot.guidance
		check(goal.id == final_node.id and goal.pos == final_node.pos, "manual final node")
		check(ui._node_label.text == "%s · %.1f米" % ["最终彩碑",
			Vector2(run.data.player).distance_to(final_node.pos)], "HUD distance to selected node")
		check(ui.snapshot.edge_warnings.size() == 1 and ui.snapshot.edge_warnings[0].text == "最终彩碑",
			"edge arrow names same node")
		check(ui._coverage.text.contains("彩碑 3") and not ui._coverage.text.contains("回彩碑")
			and ui._charge.visible, "separate nearby offer uses the current name")
		game.ui_action("track_node", {"id": nearby.id})
		check(ui.snapshot.guidance.id == nearby.id, "unlocked Boss does not override manual small node")
		game.ui_action("track_node", {"id": final_node.id})
		# The new terrain can put a 2.8m approach and the marker on different slopes.
		move_to(final_node.pos + Vector2(0, -1.0))
		check(ui.snapshot.edge_warnings.is_empty() and ui._node_pin.visible, "offscreen arrow becomes pin")
		var rings := 0
		for label in game.world.node_labels:
			var ring: MeshInstance3D = label.get_meta("activation_ring")
			check(ring.visible, "each stele keeps its own ground ring")
			if label.get_meta("navigation_id") == final_node.id:
				check(label.visible, "tracking highlights the final stele label only")
			rings += 1
		check(rings == run.data.map_nodes.size(), "one activation perimeter per stele")
		await capture("tracked-final-%d" % size.x)


func building_cover() -> void:
	var run = game.run
	var centre: Vector2 = run.data.map_nodes[6].pos
	# Check the remaining central stele, not one of the retired side silhouettes.
	var from := centre + Vector2(-3.2, 0)
	var behind := centre + Vector2(3.2, 0)
	var clear := from + Vector2(0, -4.0)
	move_to(behind)
	var enemy: Dictionary = run.characters.create_enemy(Config.spawn(
		{"pos": from, "archetype": "hollow", "boss": false, "elite": false}, 1, run.data.boss_type))
	enemy.grace = 0
	enemy.ai_state = "approach"
	run.spatial.enemy_viewport = func(_p): return true
	check(not run.spatial.enemy_attack_clear(from, behind), "scenic stele blocks target")
	check(not run.enemy_combat.start_attack(enemy) and run.data.hazards.is_empty(), "no warning through stele")
	for i in 160:
		run.enemy_ai.move_enemy(enemy, 0.05)
		if run.spatial.enemy_attack_clear(enemy.pos, behind):
			break
	check(run.spatial.enemy_attack_clear(enemy.pos, behind), "guard can move around blocked approach")
	enemy.pos = from
	move_to(clear)
	check(run.enemy_combat.start_attack(enemy), "exposed target starts warning")
	run.data.hazards.clear()
	var area := Attacks.create("stamp", from, behind)
	area.id = 8888
	area.owner = enemy.id
	area.age = area.delay - 0.05
	run.data.hazards = [area]
	move_to(behind)
	var fx: MeshInstance3D = game.world.enemy_fx.nodes["attack_8888"]
	check(fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 3,
		"fully screened stamp has only the empty triangle")
	var hearts: float = run.data.health
	run.enemy_combat.tick_hazards(0.1)
	check(run.data.health == hearts and not area.hit, "same cover protects at impact")
	run.data.hazards.clear()
	run.data.enemies.erase(enemy)


func warning_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var data: Dictionary = game.run.data
	var centre: Vector2 = data.map_nodes[6].pos
	var player_point := centre + Vector2(0, -2.2)
	var origin := player_point + Vector2(-3.5, 0)
	var danger := Attacks.create("dash", origin, player_point)
	danger.id = 9999
	danger.owner = -1
	danger.age = 0.78
	data.hazards = [danger]
	move_to(player_point)
	var fx: MeshInstance3D = game.world.enemy_fx.nodes["attack_9999"]
	var foot: Vector2 = game.camera.unproject_position(game.world.position_on(player_point))
	var region := Rect2i(Vector2i(foot) - Vector2i(55, 45), Vector2i(110, 90))
	await capture("warning-through-foreground")
	var revealed := warning_difference(fx, region)
	for id: String in game.world.paint_view.instances:
		var mat: ShaderMaterial = game.world.paint_view.instances[id].material_override
		if game.world.read_model.surfaces.surfaces[id].kind == "stele":
			mat.set_shader_parameter("stele_focus", Vector4.ZERO)
			mat.next_pass.set_shader_parameter("stele_focus", Vector4.ZERO)
	var opaque := warning_difference(fx, region)
	print("Warning pixels near feet: faded=", revealed, " opaque=", opaque)
	check(revealed > opaque + 15, "foreground cutout exposes warning pixels near feet")
	data.hazards.clear()
	game.world.tick()


func warning_difference(fx: MeshInstance3D, region: Rect2i) -> int:
	RenderingServer.force_draw(false)
	var shown := root.get_texture().get_image().get_region(region)
	fx.hide()
	RenderingServer.force_draw(false)
	var hidden := root.get_texture().get_image().get_region(region)
	fx.show()
	var count := 0
	for y in shown.get_height():
		for x in shown.get_width():
			var delta := shown.get_pixel(x, y) - hidden.get_pixel(x, y)
			if maxf(absf(delta.r), absf(delta.b)) > 0.09:
				count += 1
	return count


func execute() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/node_guidance.json"
	if "--measure-click" in OS.get_cmdline_user_args():
		await measure_click()
		return
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 1118})
	for index in [4, 5, 0]:
		await guards(game.run.data.map_nodes[index])
	check(game.run.data.planet_clears == 3 and game.run.data.slots.size() == 4, "three nodes and four pets")
	await tracking()
	building_cover()
	await warning_pixels()
	var run = game.run
	var final_node: Dictionary = run.data.map_nodes[6]
	move_to(final_node.pos + Vector2(0, -2.8))
	check(Fixture.open_node(run), "resident Boss awakens after exactly three nodes")
	for enemy in run.data.enemies.duplicate():
		if enemy.boss:
			run.damage_enemy(enemy, 100000, 0)
	run.complete_node()
	Fixture.finish_restoration(run)
	finish_xp_choices()
	game.world.tick()
	game.refresh_ui()
	check(run.data.planet_won and run.data.planet_clears == 3, "first Boss settlement, exactly three nodes")
	var hint: Label = game.hud._collection_hint
	check(hint.text.contains("星旅传送门"), "departure instruction shown")
	await process_frame
	check(game.hud._top_panel.get_global_rect().encloses(hint.get_global_rect()),
		"departure notice inside reserved HUD")
	await capture("three-node-boss-settlement")
	game.queue_free()
	await process_frame
	print("NODE_GUIDANCE ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func measure_click() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Click timing requires a rendering window")
		quit(1)
		return
	root.size = Vector2i(540, 960)
	root.add_child(game)
	for frame in 12:
		await RenderingServer.frame_post_draw
	var last_draw := Time.get_ticks_usec()
	await process_frame
	var button: Button = game.hud.root.find_child("StartButton", true, false)
	var clicked := Time.get_ticks_usec()
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
	await RenderingServer.frame_post_draw
	var drawn := Time.get_ticks_usec()
	print("CLICK ", JSON.stringify({"click_ms": (drawn - clicked) / 1000.0,
		"frame_ms": (drawn - last_draw) / 1000.0, "phase": game.run.data.get("phase")}))
	quit(1 if game.menu_visible or game.run.data.get("phase") != "explore" else 0)
