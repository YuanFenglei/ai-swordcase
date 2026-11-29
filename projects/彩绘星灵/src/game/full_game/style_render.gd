extends SceneTree
## Reproducible art fixtures, not player-playthrough evidence. No player save is used.
var output := (
	ProjectSettings.globalize_path("res://").path_join("../../_local/comic-style").simplify_path()
)


func _initialize() -> void:
	call_deferred("run")


func capture(name: String) -> void:
	for frame in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(output + "/" + name + ".png")
	print("STYLE_CAPTURE ", name, " ", error)
	assert(error == OK)


func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/comic_style_render.json"
	root.add_child(game)
	game.ui_action("new_run", {"seed": 8402})
	game.simulation_enabled = false
	game.set_physics_process(false)
	game.run.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	await capture("01-exploration")
	root.size = Vector2i(360, 800)
	await capture("09-narrow-screen")
	root.size = Vector2i(540, 960)
	for frame in 45:
		game.run.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	await capture("02-battle")
	# Explicit multi-colour/body fixture checks frozen bands and overlapping pigment edges.
	for index in game.run.data.enemies.size():
		var enemy: Dictionary = game.run.data.enemies[index]
		enemy.pos = Vector2(-1.6 + float(index) * 3.2, -2.5)
		game.run.damage_enemy(enemy, float(enemy.max_hp) * 0.28, 0)
		game.run.damage_enemy(enemy, float(enemy.max_hp) * 0.22, 2)
	game.run.paint("horizontal", Vector2(-1.5, -2.0), Vector2.UP, 2, 0.0, 0.0, 8.0, -1, false)
	game.run.paint("circle", Vector2(1.5, -1.5), Vector2.UP, 5, 0.0, 0.0, 8.0, -1, false)
	game.world.tick()
	await capture("08-paint-and-body")
	# Inspect later-node blockers and architecture in the actual world presentation.
	game.run.data.step = 2
	game.run.prepare_node(0)
	game.run.data.effects = []
	game.run.data.player = game.run.data.node.pos + Vector2(0, 3.2)
	game._restore_position()
	game.run.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	await capture("03-district")
	game.run.settings.low_fx = true
	game.world.tick()
	await capture("04-low-effects")
	game.queue_free()
	await process_frame
	# An alternate theme is injected as a Resource, leaving gameplay colour IDs intact.
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/comic_style_alt_render.json"
	var alternate = preload("res://full_game/paper_theme.tres").duplicate()
	alternate.ground = Color("cfcae6")
	alternate.primary = Color("ad83d4")
	alternate.secondary = Color("e1bfee")
	alternate.pavement = Color("e6dced")
	alternate.accent = Color("8edbd9")
	game.render_palette = alternate
	root.add_child(game)
	game.ui_action("new_run", {"seed": 8402})
	game.simulation_enabled = false
	game.set_physics_process(false)
	game.run.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	await capture("05-alternate-theme")
	game.queue_free()
	await process_frame
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/comic_style_model_render.json"
	root.add_child(game)
	game.ui_action("new_run", {"seed": 8402})
	game.simulation_enabled = false
	game.set_physics_process(false)
	await capture("06-2d-hero-in-game")
	# The following isolated model-material gallery is historical asset inspection only.
	game.hud.hide()
	game.world.hide()
	game.player.hide()
	root.size = Vector2i(960, 540)
	game.pitch = deg_to_rad(38.0)
	game.distance = 14.0
	game.update_camera(0, true)
	var names = ["hero", "fox", "bird", "ray", "boss"]
	for index in names.size():
		var model = preload("res://full_game/toon_model.gd").new()
		game.add_child(model)
		model.setup("res://art/models/" + names[index] + ".glb", game.render_style, 2.4)
		game.world.place(model, Vector2(float(index - 2) * 2.8, 0.0))
		model.rotate_object_local(Vector3.UP, PI)
		var label = Label3D.new()
		label.text = names[index]
		label.font_size = 48
		label.pixel_size = 0.008
		label.position.y = 3.1
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		model.add_child(label)
	await capture("07-model-materials")
	game.queue_free()
	await process_frame
	quit()
