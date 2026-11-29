extends SceneTree
## Regression: JSON-loaded ID counters must allow pending and future enemy spawns.
const Run = preload("res://full_game/run_state.gd")
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
const SAVE_PATH := "user://tests/save_spawn_regression.json"
var checks := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	var run = Run.new()
	run.save_path = SAVE_PATH
	run.new_run(1501)
	# Match the reported second-node encounter without depending on combat damage.
	run.data.map_nodes[0].cleared = true
	run.data.planet_clears = 1
	run.data.node = run.data.map_nodes[1]
	run.data.player = run.data.node.pos
	run.data.color = run.data.node.schemes[0].color
	PaintFixture.coat(run)
	PaintFixture.open_node(run)
	run.data.battle_time += 20.0
	for wave in run.data.waves:
		wave.warn = 0.0
	run.checkpoint = run.data.duplicate(true)
	check(run.data.waves.size() == 6, "second node queues six guards")
	check(run.save_game(), "save pending second-node encounter")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	check(typeof(raw.run.next_id) == TYPE_FLOAT, "fixture exercises JSON numeric conversion")
	var resumed = Run.new()
	resumed.save_path = SAVE_PATH
	check(resumed.load_game(), "load pending encounter")
	check(typeof(resumed.data.next_id) == TYPE_INT, "restore live ID counter as integer")
	check(typeof(resumed.checkpoint.next_id) == TYPE_INT, "restore checkpoint ID counter as integer")
	check(resumed.data.next_id == run.data.next_id, "preserve ID counter value")
	check(resumed.data.node.id == 1 and resumed.data.phase == "battle", "preserve second-node battle")
	check(resumed.data.waves.size() == 6, "preserve all pending guards")
	check(resumed.data.enemies.size() == 1, "preserve dormant resident Boss")
	var previous_id: int = int(resumed.data.next_id)
	resumed._tick_waves(0.1)
	check(resumed.data.waves.is_empty(), "loaded encounter drains its ready spawn queue")
	check(resumed.data.enemies.size() == 7, "all six guards spawn alongside resident Boss")
	check(resumed.data.next_id == previous_id + 6, "one ID per spawned guard")
	var ids: Array = []
	for enemy in resumed.data.enemies:
		check(not enemy.id in ids, "spawned enemy IDs remain unique")
		ids.append(enemy.id)
		if enemy.get("dormant", false):
			continue
		check(enemy.encounter and enemy.entering, "guard retains encounter and entry protection")
		check(is_equal_approx(enemy.clean, 3.5 + float(int(enemy.id) % 4) * 0.2), "slower cleanup timing survives JSON reload")
	check(resumed.save_game(), "save again after pending spawns")
	var again = Run.new()
	again.save_path = SAVE_PATH
	check(again.load_game(), "reload spawned encounter")
	check(typeof(again.data.next_id) == TYPE_INT, "integer counter survives repeated save-load")
	check(again.data.enemies.size() == resumed.data.enemies.size(), "preserve spawned enemies")
	# Both fresh ambient waves and checkpoint compatibility must use the same spawn path.
	again.data.spawn_clock = 0.0
	again._tick_ambient(0.1)
	check(again.data.waves.size() == 1, "ambient spawner still queues after reload")
	again.data.waves[0].warn = 0.0
	var before: int = again.data.enemies.size()
	again._tick_waves(0.1)
	check(again.data.enemies.size() == before + 1 and again.data.waves.is_empty(), "ambient spawn after reload")
	again.data = again.checkpoint.duplicate(true)
	again._tick_waves(0.1)
	check(again.data.waves.is_empty() and again.data.enemies.size() == 7, "checkpoint encounter spawns")
	# A damaged primary save must also normalize the fallback backup.
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	check(again.load_game(), "recover previous encounter from backup")
	check(typeof(again.data.next_id) == TYPE_INT, "backup restores integer ID counter")
	again._tick_waves(0.1)
	check(again.data.waves.is_empty() and again.data.enemies.size() == 7, "backup encounter spawns")
	# Keep the spawn calculation compatible with legacy in-memory numeric dictionaries.
	again.data.next_id = float(again.data.next_id)
	again.data.spawn_clock = 0.0
	again._tick_ambient(0.1)
	again.data.waves[0].warn = 0.0
	before = again.data.enemies.size()
	again._tick_waves(0.1)
	check(again.data.enemies.size() == before + 1, "legacy float counter cannot interrupt spawn")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(SAVE_PATH + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + suffix))
	print("SAVE_SPAWN_TEST checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
