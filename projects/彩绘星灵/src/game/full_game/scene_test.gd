extends SceneTree
var count = 0
var failures = []


func check(value: bool, label: String) -> void:
	count += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://full_game_scene_test.json"
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 8402})
	check(
		(
			game.run.data.player.distance_to(game.run.data.node.pos) > 7
			and game.run.data.player.distance_to(game.run.data.node.pos) < 13
		),
		"B-profile core is visible but outside charge range at landing"
	)
	game.run.data.player = game.run.data.node.pos + Vector2(0, 2.6)
	game._restore_position()
	for i in 38:
		game._physics_process(0.1)
	check(
		game.run.data.phase == "battle",
		"actual main physics ordinary attacks charge and auto start"
	)
	check(game.run.data.ink[0] == 44, "actual main charges two paid rounds")
	check(game.run.attack_visible.is_valid(), "scene binds actual camera attack visibility")
	check(
		game.run.attack_visible.call(game.run.data.node.pos + Vector2(0, -0.8)),
		"enemy in playable camera field can telegraph"
	)
	check(
		not game.run.attack_visible.call(game.run.data.node.pos + Vector2(20, -0.8)),
		"offscreen side enemy cannot attack unseen"
	)
	check(
		not game.run.attack_visible.call(game.run.data.node.pos + Vector2(0, 15.2)),
		"behind camera cannot attack unseen"
	)
	for i in 10:
		game._physics_process(0.1)
	check(game.run.data.enemies.size() == 2, "actual first wave spawns after warning")
	var enemy: Dictionary = game.run.data.enemies[0]
	enemy.pos = game.run.data.node.pos + Vector2(0, -0.8)
	enemy.kind = 1
	enemy.grace = 0
	enemy.clean = 3
	enemy.cooldown = 0
	enemy.rethink = 0
	game.run.data.ground = {}
	game.run._tick_enemies(0.1)
	check(enemy.attack > 0, "visible enemy starts real attack windup")
	enemy.pos = game.run.data.node.pos + Vector2(20, -0.8)
	enemy.attack = 0
	enemy.cooldown = 0
	enemy.rethink = 0
	game.run._tick_enemies(0.1)
	check(enemy.attack == 0, "offscreen enemy remains unable to begin damaging action")
	var frozen = game.run.data.elapsed
	game.set_paused(true)
	for i in 10:
		game._physics_process(0.1)
	check(game.run.data.elapsed == frozen, "main pause freezes complete simulation")
	game.set_paused(false)
	game._physics_process(0.1)
	check(game.run.data.elapsed > frozen, "main resume advances complete simulation")
	game.world.tick()
	check(
		game.world.ground_mesh != null and game.world.warning_mesh != null,
		"actual paint and warning rendering connected"
	)
	game.queue_free()
	await process_frame
	print("FULL_GAME_SCENE ", count, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
