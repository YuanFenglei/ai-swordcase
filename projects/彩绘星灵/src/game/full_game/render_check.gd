extends SceneTree


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://full_game_render_test.json"
	root.add_child(game)
	game.ui_action("new_run", {"seed": 8402})
	for i in 10:
		await process_frame
	await capture("full-game-exploration.png")
	game.simulation_enabled = false
	# Sample actual simulation by normal rounds and elapsed time, not fake visuals.
	for i in 45:
		game.run.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	for i in 5:
		await process_frame
	await capture("full-game-battle.png")
	game.run.select_color(2)
	for i in 60:
		game.run.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	for i in 5:
		await process_frame
	await capture("full-game-body-paint.png")
	game.queue_free()
	await process_frame
	quit()


func capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://full_game/evidence")
	var error = root.get_texture().get_image().save_png("res://full_game/evidence/" + name)
	print("RENDER_CAPTURE ", name, " ", error)
