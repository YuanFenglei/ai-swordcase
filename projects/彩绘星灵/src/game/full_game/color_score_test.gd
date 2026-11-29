extends SceneTree
const Run = preload("res://full_game/game_world.gd")
const Paint = preload("res://full_game/paint_state.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Scene = preload("res://full_game/main.tscn")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	print("COLOR_SCORE user_dir=", OS.get_user_data_dir())
	_ground_and_saves()
	_spray_and_damage()
	_kills_and_cleanup()
	_route(false)
	_route(true)
	await _hud_and_album()
	print("COLOR_SCORE checks=%d failures=%s" % [checks, failures])
	quit(0 if failures.is_empty() else 1)


func deposit(run: Run, index: int, color := 0) -> bool:
	var point := Vector2(index % 10, floori(index / 10.0)) * 0.5 + Vector2(0.25, 0.25)
	return Paint.ground(run.paint_system, point, {"color": color, "damage": 0.0,
		"source": run.data.slots[0].id, "round": 1})


func _ground_and_saves() -> void:
	var run := Run.new()
	run.new_run(20261127)
	run.save_path = "user://tests/color-score-ground.json"
	check(run.data.color_score == 0, "new exploration starts at zero")
	for i in 39:
		deposit(run, i)
	check(run.data.color_score == 0 and run.data.color_score_cells.size() == 39, "9.75 m²")
	deposit(run, 39)
	check(run.data.color_score == 1, "10 m²")
	for i in 79:
		deposit(run, i)
		deposit(run, i, 2)
	check(run.data.color_score == 1 and run.data.color_score_cells.size() == 79, "repeat and recolour")
	Paint.clear_ground(run.paint_system, Vector2.ZERO, 10.0)
	check(run.data.ground.is_empty() and run.data.color_score == 1, "swallow retains score")
	run.checkpoint = run.data.duplicate(true)
	check(run.save_game(), "save cleared ground and partial area")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	if not loaded.load_game():
		check(false, "load independent world")
		return
	check(loaded.data.color_score == 1 and loaded.data.color_score_cells.size() == 79
		and loaded.checkpoint.color_score_cells == loaded.data.color_score_cells, "restore run and checkpoint")
	for i in 79:
		deposit(loaded, i, 1)
	check(loaded.data.color_score == 1, "all swallowed cells still known after load")
	deposit(loaded, 79)
	check(loaded.data.color_score == 2, "20 m² after restored fractional remainder")
	var first := Vector2(0.25, 0.25)
	var folded := first - first.normalized() * TAU * loaded.world_radius
	Paint.ground(loaded.paint_system, folded, {"color": 1, "source": 1, "round": 1, "damage": 0})
	check(loaded.data.color_score_cells.size() == 80, "opposite chart of same location")
	loaded.data.restored.append({"id": 1, "pos": Vector2(20, 0), "radius": 2.0})
	check(not Paint.ground(loaded.paint_system, Vector2(20, 0), {"color": 0, "damage": 0})
		and loaded.data.color_score_cells.size() == 80, "protected ground rejected")
	check(not loaded.snapshot().has("color_score_cells")
		and not loaded.presentation_snapshot().data.has("color_score_cells"), "history excluded from views")
	var legacy := Run.SaveRepository.Codec.payload(run.checkpoint, {}, run.profile, run.settings)
	legacy.run.erase("color_score")
	legacy.run.erase("color_score_cells")
	check(run._prepare_saved_payload(legacy) and legacy.run.color_score == 0, "legacy v3 without score")
	for source in ["run", "checkpoint"]:
		var bad := Run.SaveRepository.Codec.payload(run.data, run.checkpoint, run.profile, run.settings)
		bad[source].color_score = 1.5
		check(not run.valid_save(bad), "reject fractional score " + source)
		bad[source].color_score = 1
		bad[source].color_score_cells["bad"] = true
		check(not run.valid_save(bad), "reject corrupt history " + source)


func spawn(run: Run, pos: Vector2, elite := false, guard := false, boss := false) -> Dictionary:
	var request := Run.EnemyConfig.spawn({"pos": pos, "elite": elite, "encounter": guard,
		"boss": boss}, int(run.data.planet), run.data.boss_type)
	var actor := run.characters.create_enemy(request)
	actor.grace = 0.0
	return actor


func _spray_and_damage() -> void:
	var run := Run.new()
	run.new_run(20261127)
	var slot := run.instance("fox")
	run.data.slots = [slot]
	run.characters.adopt_roster()
	run.data.facing = Vector2.RIGHT
	check(run.hero_attack(), "real hero spray")
	var damage: float = run.data.effects.back().instant
	for i in 16:
		run._tick_paint(0.05)
	var first: int = run.data.ground.size()
	check(first >= 40 and run.data.color_score == floori(first / 40.0), "hero paint crosses actual threshold")
	run.release_brush(slot, Vector2.LEFT)
	for i in 16:
		run._tick_paint(0.05)
	var combined: int = run.data.ground.size()
	check(combined > first and run.data.color_score_cells.size() == combined
		and run.data.color_score == floori(combined / 40.0), "pet and hero share ground history")
	run.combat.tick_timers(1.0)
	check(run.hero_attack() and run.data.effects.back().instant == damage, "scoring keeps attack damage constant")
	print("COLOR_SCORE spray hero_cells=%d combined_cells=%d score=%d damage=%s" % [
		first, combined, run.data.color_score, damage])


func _kills_and_cleanup() -> void:
	var run := Run.new()
	run.new_run(132)
	var origin: Vector2 = run.data.node.pos
	for flags in [[false, false], [true, false], [false, true]]:
		var victim := spawn(run, origin, flags[0], flags[1])
		var before: int = run.data.color_score
		run.damage_enemy(victim, 1, 0)
		check(run.data.color_score == before, "surviving hit")
		run.damage_enemy(victim, victim.max_hp, 0)
		run.defeat_enemy(victim, 0)
		check(run.data.color_score == before + 2, "one combat award " + str(flags))
	var wild := spawn(run, origin)
	run.data.restored = [{"id": run.data.node.id, "pos": origin, "radius": 2.0}]
	var drops: int = run.data.fragments.size()
	var candidate := Run.SaveRepository.Codec.payload(run.data, run.data, run.profile, run.settings)
	check(run._prepare_saved_payload(candidate), "restore protected occupant in both candidates")
	for state in [candidate.run, candidate.checkpoint]:
		check(state.color_score == 6 and state.fragments.size() == drops + 1,
			"load-time cleanup grants drop only")
	run.level.restore_regions()
	run.level.restore_regions()
	check(run.characters.find_enemy(wild.id).is_empty() and run.data.color_score == 6
		and run.data.fragments.size() == drops + 1, "live cleanup retains exactly one drop")


func _route(double_boss: bool) -> void:
	var run := Run.new()
	run.new_run(504)
	if double_boss:
		run.data.planet = 5
		run.prepare_planet()
	for i in 4:
		run.data.node = run.data.map_nodes[i]
		check(Fixture.open_node(run), "open ordinary stele")
		var before: int = run.data.color_score
		run.complete_node()
		check(run.data.color_score == before and run.data.waves.size() == 6, "queued guards block stele score")
		for wave in run.data.waves:
			var guard := run.characters.create_enemy(Run.EnemyConfig.spawn(wave, run.data.planet, run.data.boss_type))
			guard.grace = 0.0
			run.damage_enemy(guard, guard.max_hp, 0)
		run.data.waves.clear()
		spawn(run, run.data.node.pos)
		run.complete_node()
		run.complete_node()
		check(run.data.phase == "restoring" and run.data.color_score == before + 62,
			"six guards plus one stele, no score for cleared wildlife or repeated completion")
		Fixture.finish_restoration(run)
		run.choose_reward(-1, run.data.decision_id)
		while run.data.panel == "upgrades":
			run.skip_upgrade(run.data.decision_id)
	run.data.node = run.data.map_nodes.back()
	check(Fixture.open_node(run), "open final stele")
	if double_boss:
		spawn(run, run.data.node.pos, false, true, true)
	var bosses: Array = run.data.enemies.filter(func(e): return e.boss)
	check(bosses.size() == (2 if double_boss else 1), "number of final bosses in fixture")
	for i in bosses.size():
		run.damage_enemy(bosses[i], bosses[i].max_hp, 0)
		run.complete_node()
		if i + 1 < bosses.size():
			check(run.data.color_score == 448 and not run.data.node.cleared, "first boss of pair")
	var total := 698 if double_boss else 498
	check(run.data.color_score == total and run.data.planet_won, "mandatory route " + str(total))
	print("COLOR_SCORE route bosses=%d guards=24 steles=5 score=%d" % [bosses.size(), run.data.color_score])
	Fixture.finish_restoration(run)
	while run.data.panel == "upgrades":
		run.skip_upgrade(run.data.decision_id)
	for i in 79:
		deposit(run, i)
	check(run.data.color_score == total + 1, "before portal, 39 cells towards next point")
	check(Fixture.enter_portal(run), "real two-second portal transition")
	check(run.data.color_score == total + 1 and run.data.color_score_cells.is_empty(), "carry points only")
	for i in 39:
		deposit(run, i)
	check(run.data.color_score == total + 1, "partial area does not carry between planets")
	deposit(run, 39)
	check(run.data.color_score == total + 2, "same ground coordinates count on new planet")
	run.new_run(504)
	check(run.data.planet == 1 and run.data.color_score == 0 and run.data.color_score_cells.is_empty(),
		"new exploration resets score and history")


func _hud_and_album() -> void:
	root.size = Vector2i(540, 960)
	var game = Scene.instantiate()
	game.injected_save_path = "user://tests/color-score-album.json"
	game.simulation_enabled = false
	root.add_child(game)
	game.ui_action("new_run", {"seed": 204})
	var run: Run = game.run
	var label: Label = game.hud._top_panel.get_node("ScoreMargins/ColorScore")
	check(label.is_visible_in_tree() and label.text == "上色积分 0", "fresh HUD")
	for i in 40:
		deposit(run, i)
	var mob := spawn(run, Vector2.ZERO)
	run.damage_enemy(mob, mob.max_hp, 0)
	game.refresh_ui()
	await process_frame
	await process_frame
	var level: Rect2 = game.hud._level_label.get_global_rect()
	var stele: Rect2 = game.hud._top_panel.get_node("StatusMargins/Status/Stele").get_global_rect()
	var score := label.get_global_rect()
	check(label.text == "上色积分 3" and run.snapshot(false).color_score == 3, "live score text and integer")
	check(is_equal_approx(level.position.x, score.position.x) and is_equal_approx(score.position.x, stele.position.x)
		and level.end.y <= score.position.y and score.end.y <= stele.position.y, "left-aligned rows in order")
	print("COLOR_SCORE HUD level=%s score=%s stele=%s text=%s" % [level, score, stele, label.text])
	game.ui_action("menu")
	game.ui_action("continue")
	check(label.is_visible_in_tree() and label.text == "上色积分 3", "in-process cover and resume")
	game.ui_action("abandon")
	check(run.profile.albums.back().color_score == 3 and not label.is_visible_in_tree(), "settled score and hidden HUD")
	check(game.hud._content.find_children("*", "Label", true, false).any(func(l): return l.text == "上色积分 3"),
		"settlement page shows awarded total")
	var path: String = game.injected_save_path
	game.free()
	var restarted = Scene.instantiate()
	restarted.injected_save_path = path
	restarted.simulation_enabled = false
	root.add_child(restarted)
	check(restarted.run.data.is_empty() and restarted.run.profile.albums.back().color_score == 3,
		"cold launch restores album only")
	restarted.ui_action("new_run", {"seed": 204})
	check(restarted.hud._color_score.text == "上色积分 0", "new HUD resets while album remains")
	restarted.free()
