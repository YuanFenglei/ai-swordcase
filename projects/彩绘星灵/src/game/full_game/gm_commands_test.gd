extends SceneTree
## Developer commands preserve the real admission, budget, entry and save contracts.
const Run = preload("res://full_game/game_world.gd")
const GM = preload("res://full_game/gm_commands.gd")
var checks := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	call_deferred("execute")


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var run := Run.new()
	run.save_path = "user://tests/gm_contracts.json"
	check(not GM.execute(run, "enemy").is_empty() and run.data.is_empty(), "empty session rejects writes")
	run.new_run(111052)
	var before: Dictionary = run.data.duplicate(true)
	var rng_before: int = run.rng.state
	for command in ["pet missing", "pet fox -1", "pet random 7", "enemy -1",
		"enemy 61", "enemy 1.2", "capacity 0", "capacity 7", "protect nan", "protect 3601", "unknown"]:
		GM.execute(run, command)
		check(before == run.data and rng_before == run.rng.state, "invalid request is atomic: " + command)
	GM.execute(run, "stats")
	GM.execute(run, "help")
	check(before == run.data and rng_before == run.rng.state, "diagnostic queries do not mutate simulation")
	check("不限人数" in GM.execute(run, "capacity 4") and before == run.data
		and rng_before == run.rng.state, "retired capacity command is read-only")
	GM.execute(run, "pet random 3")
	GM.execute(run, "pet fox 3")
	check(run.data.slots.size() == 7 and run.data.capacity == 0, "GM adds beyond the old cap")
	var ids: Dictionary = {}
	for slot in run.data.slots:
		ids[slot.id] = true
		check(slot.join_order > 0 and slot.rostered and slot.active_cooldown == 10.0,
			"normal admission owns order, formation and skill timer")
		check(Run.C.pet_resources_ready(slot.species), "only complete species can join")
	check(ids.size() == 7, "unique IDs with no eviction")
	GM.execute(run, "protect 600")
	check(run.data.invulnerable == 600.0, "existing protection timer")
	GM.execute(run, "enemy 60")
	check(run.encounters.occupied(run.data) <= 54, "GM respects reserve and shared weighted budget")
	check(not run.data.waves.is_empty() and run.data.waves.all(func(w): return w.warn == 0.8 and not w.encounter),
		"GM enemies retain warnings and are not node guards")
	for index in 12:
		run.data.battle_time += 0.1
		run.encounters.tick_waves(0.1)
	check(run.data.enemies.size() > 1 and run.data.enemies.any(func(e): return e.entering),
		"normal entrance creates actual enemies")
	check(run.save_game(), "GM fixture saves")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game() and loaded.data.slots.size() == 7 and loaded.data.capacity == 0,
		"GM fixture loads through the unlimited roster schema")
	await console_contracts()
	print("GM_COMMANDS checks=%d failures=%s" % [checks, failures])
	quit(0 if failures.is_empty() else 1)


func console_contracts() -> void:
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/gm_scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	check(game.get_children().all(func(n): return n.get_script() != preload("res://full_game/gm_console.gd")),
		"normal launch has no GM console")
	game.ui_action("new_run", {"seed": 111052})
	var console := preload("res://full_game/gm_console.gd").new()
	game.add_child(console)
	console.setup(game)
	console.toggle()
	check(game.paused and console.panel.visible, "opening console pauses gameplay")
	console.submit("pet random 3")
	check(game.run.data.slots.size() == 4, "console dispatches same transactions")
	console.toggle()
	check(not game.paused and not console.panel.visible, "closing restores prior play state")
	check(not game.hud.modal_open and game.joystick.input_enabled, "closing clears its pause overlay and restores controls")
	game.set_paused(true)
	console.toggle()
	console.toggle()
	check(game.paused, "closing preserves pre-existing pause")
	for width in [360, 540]:
		root.size = Vector2i(width, width * 16 / 9)
		console.toggle()
		console.submit("help")
		for frame in 3:
			await process_frame
		check(console.panel.position.x + console.panel.size.x <= width,
			"GM console fits narrow screen " + str(width))
		if DisplayServer.get_name() != "headless":
			root.get_texture().get_image().save_png("user://tests/gm-console-%d.png" % width)
		console.toggle()
	game.queue_free()
	for flush in 3:
		await process_frame
