extends SceneTree
## Headless integration checks use the same travel, save and display entry points as the game.
const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Main = preload("res://full_game/main.tscn")
const TITLES := {"spring": "春日平原", "summer": "夏季平原", "autumn": "秋日平原"}
# Captured before seasons were introduced, seed 20261127, eight ambient batches per planet.
const BEFORE_BOSSES := ["crown", "erosion", "erosion", "erosion", "erosion",
	"crown", "devourer", "devourer", "erosion", "crown"]
const BEFORE_WAVES := [2867921380, 327216106, 1038575996, 662476542, 1404740063,
	3925031991, 342147382, 2548048641, 1098077440, 3714353916]
var checks := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	_distribution_and_travel()
	_encounter_replay()
	_fourth_stele()
	_save_compatibility()
	await _scene()
	print("PLANET_SEASONS checks=%d failures=%s" % [checks, failures])
	quit(0 if failures.is_empty() else 1)


func travel(run: Run) -> bool:
	run.data.planet_won = true
	return Fixture.enter_portal(run)


func _distribution_and_travel() -> void:
	var run := Run.new()
	var replay := Run.new()
	var counts := {"spring": 0, "summer": 0, "autumn": 0}
	var transitions := {}
	var repeats := 0
	for seed_value in range(1, 97):
		run.new_run(seed_value)
		var candidates := replay.begin_starter_encounter(seed_value)
		check(replay.start_with_candidate(candidates[0]), "formal departure after starter selection")
		var first: String = run.data.planet_season
		check(counts.has(first), "known first season seed %d" % seed_value)
		if not counts.has(first):
			return
		counts[first] += 1
		check(run.snapshot().planet_theme == TITLES[first], "first title")
		check(not run.next_planet() and run.data.planet_season == first, "closed portal preserves season")
		for hop in 3:
			var previous: String = run.data.planet_season
			check(previous == replay.data.planet_season, "deterministic before hop %d" % hop)
			if not travel(run) or not travel(replay):
				check(false, "both real portals advance")
				return
			var current: String = run.data.planet_season
			check(current == replay.data.planet_season and TITLES.has(current), "deterministic arrival")
			if current == previous:
				repeats += 1
			var pair := previous + ">" + current
			transitions[pair] = transitions.get(pair, 0) + 1
	check(0 not in counts.values(), "all three starting seasons reached")
	check(repeats == 0 and transitions.size() == 6, "both alternative seasons reachable from each")
	print("SEASON_DISTRIBUTION seeds=96 starts=", counts, " transitions=", transitions, " repeats=", repeats)


func _encounter_replay() -> void:
	var run := Run.new()
	run.new_run(20261127)
	for index in BEFORE_BOSSES.size():
		run.data.elapsed = 120.0
		for batch in 8:
			run.encounters.tick_ambient(4.0)
		var boss: String = BEFORE_BOSSES[index]
		check(run.data.boss_type == boss and run.data.planet_theme == Run.EnemyConfig.THEMES[boss],
			"original combat theme at planet %d" % (index + 1))
		check(run.data.enemies[0].boss and run.data.enemies[0].archetype == boss, "resident boss baseline")
		var waves: Array = run.data.waves.map(func(w): return w.archetype)
		check(waves.hash() == BEFORE_WAVES[index], "original normal/elite queue at planet %d" % (index + 1))
		if index + 1 < BEFORE_BOSSES.size():
			check(travel(run), "replay travels")


func _fourth_stele() -> void:
	var reference: Array = []
	for season in TITLES:
		var run := Run.new()
		run.new_run(504)
		run.data.planet_season = season
		for index in 4:
			run.data.node = run.data.map_nodes[index]
			check(Fixture.open_node(run), "open ordinary stele")
			run.data.waves.clear()
			run.complete_node()
			Fixture.finish_restoration(run)
			run.choose_reward(-1, run.data.decision_id)
			while run.data.panel == "upgrades":
				run.skip_upgrade(run.data.decision_id)
		check(run.data.planet_clears == 4, "four ordinary steles settled")
		var actual := [run.data.boss_type, run.data.enemies.duplicate(true), run.data.waves.duplicate(true)]
		run.data.node = run.data.map_nodes.back()
		check(Fixture.open_node(run), "final stele activates")
		actual.append_array([run.data.enemies.duplicate(true), run.data.waves.duplicate(true), run.rng.state])
		if reference.is_empty():
			reference = actual
		check(actual == reference, "fourth settlement and final encounter identical for " + season)


func _save_compatibility() -> void:
	var run := Run.new()
	run.new_run(703)
	run.checkpoint = run.data.duplicate(true)
	run.save_path = "user://tests/season-roundtrip.json"
	var loaded := Run.new()
	loaded.save_path = run.save_path
	for season in TITLES:
		run.data.planet_season = season
		check(run.save_game() and loaded.load_game(), "disk round trip " + season)
		check(loaded.data.planet_season == season and loaded.snapshot().planet_theme == TITLES[season],
			"season and title restored")
		check(loaded.checkpoint.planet_season == run.checkpoint.planet_season, "checkpoint independently preserved")
		check(travel(loaded) and travel(run) and loaded.data.planet_season == run.data.planet_season
			and loaded.data.planet_season != season, "reloaded and uninterrupted travel agree")
		run.new_run(703)
		run.checkpoint = run.data.duplicate(true)
	var legacy := Run.SaveRepository.Codec.payload(run.data, run.checkpoint, run.profile, run.settings)
	for field in ["run", "checkpoint"]:
		legacy[field].erase("planet_season")
		legacy[field].planet_theme = "秋季林地"
	check(run.valid_save(legacy) and run.saves.write(legacy) and loaded.load_game(), "load fieldless v3 file")
	check(loaded.saves.recovered_backup_path.is_empty() and loaded.data.planet_season == "spring"
		and loaded.checkpoint.planet_season == "spring" and loaded.snapshot().planet_theme == "春日平原"
		and loaded.rng.state == int(legacy.run.rng) and loaded.data.boss_type == legacy.run.boss_type,
		"old primary and checkpoint become spring, regardless of combat theme")
	check(loaded.save_game() and loaded.load_game() and loaded.data.planet_season == "spring",
		"migrated season persists")
	check(travel(loaded) and loaded.data.planet_season != "spring", "departure excludes migrated spring")
	for field in ["run", "checkpoint"]:
		for bad in ["winter", "", 1, null, []]:
			var invalid := legacy.duplicate(true)
			invalid[field].planet_season = bad
			check(not run.valid_save(invalid), "reject explicit invalid season in " + field)


func _scene() -> void:
	var game = Main.instantiate()
	game.injected_save_path = "user://tests/season-scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 711})
	var run: Run = game.run
	var template := Run.SaveRepository.Codec.payload(run.data, {}, run.profile, run.settings)
	var observed_ground := []
	var observed_canopies := []
	var observed_fixed := []
	var texture = game.planet_material.get_shader_parameter("ground_texture")
	var mesh_sizes := []
	# Same map and seed on every load, including a return to the legacy spring palette.
	for season in ["summer", "autumn", "spring"]:
		if season == "spring":
			template.run.erase("planet_season")
		else:
			template.run.planet_season = season
		check(run.saves.write(template) and run.load_game(), "load scene " + season)
		game.refresh_ui()
		game.hud._show_page("objective")
		var heading := "星球 1 · " + str(TITLES[season])
		var labels: Array = game.hud._content.find_children("*", "Label", true, false)
		check(labels.any(func(label): return label.text == heading), "displayed map title " + heading)
		var decor: Node = game.world.static_root.get_node("SpringDecor")
		var mesh: MeshInstance3D = decor.get_node("SpringDecorMesh")
		var tint: Vector3 = game.planet_material.get_shader_parameter("meadow_tint")
		var canopy = decor.get_meta("plant_builder").trees[0].bloom
		var fixed_color: Color
		for id in game.world.paint_view.instances:
			if run.paint_system.space.surfaces[id].kind == "tree":
				fixed_color = game.world.paint_view.instances[id].material_override.get_shader_parameter("base_color")
				break
		check(tint == mesh.material_override.get_shader_parameter("meadow_tint"), "grass and terrain palette agree")
		check(game.planet_material.get_shader_parameter("ground_texture") == texture and texture != null,
			"same illustrated ground texture")
		check(tint not in observed_ground and canopy not in observed_canopies and fixed_color not in observed_fixed,
			"distinct ground, grove and stele trees " + season)
		observed_ground.append(tint)
		observed_canopies.append(canopy)
		observed_fixed.append(fixed_color)
		var sizes := [mesh.mesh.surface_get_array_len(0), decor.get_node("SpringCanopy").mesh.surface_get_array_len(0)]
		if mesh_sizes.is_empty():
			mesh_sizes = sizes
		check(sizes == mesh_sizes and sizes.min() > 0, "season preserves geometry budget")
		var revision: int = game.world.static_revision
		for frame in 10:
			game.world.tick()
		check(game.world.static_revision == revision, "ten presentation ticks reuse built landscape")
		print("SEASON_SCENE season=", season, " meadow=", tint, " canopy=", canopy.to_html(false),
			" stele_tree=", fixed_color.to_html(false), " vertices=", sizes)
	game.hud._resume()
	check(travel(run), "cross the portal in the loaded spring scene")
	game.refresh_ui()
	game.hud._show_page("objective")
	var next: String = run.data.planet_season
	var labels: Array = game.hud._content.find_children("*", "Label", true, false)
	check(labels.any(func(label): return label.text == "星球 2 · " + str(TITLES[next])),
		"live portal arrival updates the map heading")
	var meadow: MeshInstance3D = game.world.static_root.get_node("SpringDecor/SpringDecorMesh")
	var arrival_tint: Vector3 = game.planet_material.get_shader_parameter("meadow_tint")
	check(arrival_tint != Vector3.ONE and arrival_tint == meadow.material_override.get_shader_parameter("meadow_tint"),
		"live portal arrival updates terrain and vegetation together")
	game.queue_free()
	await process_frame
