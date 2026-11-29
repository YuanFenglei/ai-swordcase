extends SceneTree
## Real death/pickup fixtures; renderer never owns currency, clocks or combat.
const C = preload("res://full_game/catalog.gd")
const Style = preload("res://full_game/render_style.gd")
const Display = preload("res://full_game/fragment_display.gd")
var game
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var folder := "res://../../_local/fragments-balance-20261111"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, title: String) -> void:
	checks += 1
	if not value:
		failures.append(title)
		push_error(title)


func settle() -> void:
	for frame in 4:
		await process_frame


func arena(seed_value: int) -> void:
	game.ui_action("new_run", {"seed": seed_value})
	game.run.data.player = game.run.data.node.pos + Vector2(0, 5)
	game.run.data.enemies = []
	game.run.data.waves = []
	game.run.data.spawn_clock = 10000.0
	game.run.data.xp_required = 10000
	game._restore_position()
	game.update_camera(0, true)
	game.world.tick()
	game.run.data.node.obstacles = []
	game.world.environment_root.hide()
	game.world.static_root.hide()
	# Isolate corpse-overlap visibility; the depth test below installs its own opaque building.
	game.world.paint_view.hide()
	game.refresh_ui()
	game.hud._resume()
	await settle()


func spawn_enemy(point: Vector2) -> Dictionary:
	check(game.run.encounters.queue("scraper", point, false), "queue actual enemy")
	game.run.data.waves.back().warn = 0.0
	game.run._tick_waves(0.1)
	var enemy: Dictionary = game.run.data.enemies.back()
	enemy.entering = false
	enemy.grace = 0.0
	return enemy


func six_drops() -> void:
	var center: Vector2 = game.run.data.player + Vector2(0, -7)
	var spacing: float = game.run.fragment_pickup_radius() + 0.7
	for color in 6:
		var point := center + Vector2(float(color % 3 - 1) * spacing, -float(color / 3) * (spacing + 0.8))
		var enemy := spawn_enemy(point)
		game.run.damage_enemy(enemy, 1000000.0, color, point)
	check(game.run.data.fragments.size() == 6 and game.run.data.corpses.size() == 6, "six real deaths produce six coloured drops and corpses")
	game.run._tick_fragments()
	check(game.run.data.fragments.size() == 6, "drops beyond the real pickup radius remain on the ground")
	game.world.tick()
	check(game.world.fragment_display.markers.size() == 6, "renderer tracks every actual drop")


func snapshot() -> Image:
	await settle()
	RenderingServer.force_draw(false)
	return root.get_texture().get_image()


func save_capture(image: Image, title: String) -> void:
	var path := folder.path_join(title + ".png")
	check(image.save_png(path) == OK, "capture " + title)
	captures.append(path)


func changed_pixels(a: Image, b: Image, point: Vector2, radius: int = 16) -> int:
	var count := 0
	for y in range(maxi(0, int(point.y) - radius), mini(a.get_height(), int(point.y) + radius)):
		for x in range(maxi(0, int(point.x) - radius), mini(a.get_width(), int(point.x) + radius)):
			var delta := a.get_pixel(x, y) - b.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 0.08:
				count += 1
	return count


func marker_checks(width: int, low: bool) -> void:
	game.run.settings.low_fx = low
	game.world.tick()
	var display: Node3D = game.world.fragment_display
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	check(before == game.run.data, "fragment rendering is read-only %d low=%s" % [width, low])
	for drop in game.run.data.fragments:
		var marker: MeshInstance3D = display.markers[int(drop.id)]
		check(marker.visible and marker.get_meta("color") == int(drop.color), "colour %d stays visible %d low=%s" % [drop.color, width, low])
		check(marker.material_override.render_priority > Style.ACTOR_PRIORITY, "fragment draws after corpse")
		check(not marker.material_override.no_depth_test, "fragment keeps scene-depth testing")
	if DisplayServer.get_name() != "headless":
		var visible := await snapshot()
		for marker in display.markers.values():
			marker.hide()
		var hidden := await snapshot()
		for drop in game.run.data.fragments:
			var marker: MeshInstance3D = display.markers[int(drop.id)]
			var screen: Vector2 = game.camera.unproject_position(marker.position)
			check(changed_pixels(visible, hidden, screen) > 45, "real corpse cannot conceal colour %d at %d low=%s" % [drop.color, width, low])
		display.align(game.world)
		save_capture(visible, "fragments-%d-%s" % [width, "low" if low else "full"])


func pickup_and_planet_checks() -> void:
	var run: RefCounted = game.run
	var display: Node3D = game.world.fragment_display
	var drop: Dictionary = run.data.fragments[0]
	var id: int = drop.id
	var original: Vector2 = drop.pos
	drop.pos = Vector2(PI * game.radius, 0)
	game.world.tick()
	check(not display.markers[id].visible, "fragment on far side never leaks through planet")
	drop.pos = original
	game.world.tick()
	check(display.markers[id].visible, "front-side fragment reappears")
	var before: int = run.data.color_fragments[int(drop.color)]
	run.data.player = original
	run._tick_fragments()
	game.world.tick()
	check(not display.markers.has(id), "picked-up drop renderer is removed immediately")
	check(int(run.data.color_fragments[int(drop.color)]) == before + int(drop.amount), "rendering never delays actual pickup accounting")
	check(display.feedback.has(int(drop.color)), "pickup creates a colour-and-amount confirmation")
	check(display._meshes.size() <= 6, "six-colour meshes are cached instead of rebuilt per frame")


func building_depth_check() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var display: Node3D = game.world.fragment_display
	var marker: MeshInstance3D = display.markers.values()[0]
	var blocker := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(3, 3)
	blocker.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("52667a")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	blocker.material_override = material
	game.world.add_child(blocker)
	blocker.global_basis = game.camera.global_basis
	blocker.position = marker.position + (game.camera.position - marker.position).normalized() * 1.5
	var covered := await snapshot()
	marker.hide()
	var hidden := await snapshot()
	var screen: Vector2 = game.camera.unproject_position(marker.position)
	check(changed_pixels(covered, hidden, screen) == 0, "opaque architecture still correctly occludes world fragments")
	blocker.queue_free()
	display.align(game.world)
	await process_frame


func inventory_feedback_checks() -> void:
	await arena(17200)
	var run: RefCounted = game.run
	var display: Node3D = game.world.fragment_display
	var replacement: Dictionary = run.data.duplicate(true)
	replacement.color_fragments[2] = 100
	run.data = replacement
	game.world.tick()
	check(display.feedback.is_empty(), "loaded inventory establishes a silent baseline")
	run.data.color_fragments[2] -= 12
	game.world.tick()
	check(display.feedback.is_empty(), "evolution material spending never looks like a pickup")
	pick_up(run, 2, 2)
	game.world.tick()
	check(display.feedback.has(2) and display.feedback[2].amount == 2, "same-session inventory gain reports actual colour and amount")
	game.world.tick()
	check(display.feedback[2].amount == 2, "repeated render cannot duplicate pickup confirmation")
	var label: Label = display.feedback[2].label
	var position: Vector2 = label.position
	var alpha: float = label.modulate.a
	game.set_paused(true)
	await settle()
	game.world.tick()
	check(display.feedback.has(2) and label.position == position and label.modulate.a == alpha, "paused simulation freezes pickup confirmation")
	game.hud._resume()
	run.data.elapsed += Display.FEEDBACK_LIFE + 0.01
	game.world.tick()
	check(display.feedback.is_empty(), "confirmation expires on the simulation clock")
	pick_up(run, 0, 1)
	game.world.tick()
	check(run.save_game() and run.load_game(), "save and reload actual run for confirmation reset")
	game.world.tick()
	check(display.feedback.is_empty(), "actual v3 load never replays historical inventory")
	pick_up(run, 0, 1)
	game.world.tick()
	run.data.planet += 1
	game.world.tick()
	check(display.feedback.is_empty(), "planet transition clears previous pickup feedback")
	pick_up(run, 0, 1)
	game.world.tick()
	run.data.elapsed = 0.0
	game.world.tick()
	check(display.feedback.is_empty(), "elapsed-time rollback resets previous pickup feedback")


func pick_up(run: RefCounted, color: int, amount: int) -> void:
	var id: int = run.characters.allocate_id()
	run.data.fragments.append({"id": id, "pos": run.data.player, "color": color, "amount": amount})
	run._tick_fragments()


func immediate_pickup(width: int) -> void:
	await arena(17300 + width)
	var run: RefCounted = game.run
	var enemy := spawn_enemy(run.data.player + Vector2(4, 0))
	enemy.pos = run.data.player + Vector2(1, 0)
	enemy.ai_state = "recover"
	enemy.recovery_left = 10.0
	enemy.dot = 0.95
	run.data.slots[0].attack_cooldown = 999.0
	var cell := Vector2(floor(enemy.pos.x / run.CELL), floor(enemy.pos.y / run.CELL))
	for x in range(-1, 2):
		for y in range(-1, 2):
			var index := cell + Vector2(x, y)
			run.data.ground["%d,%d" % [int(index.x), int(index.y)]] = {
				"pos": (index + Vector2.ONE * 0.5) * run.CELL,
				"color": 0, "damage": 1000000.0, "life": 8.0,
				"source": run.data.slots[0].id, "round": 0, "wet_at": 0.0
			}
	var inventory: int = run.data.color_fragments[0]
	var kills: int = run.data.kills
	run.tick(0.1)
	var gained: int = int(run.data.color_fragments[0]) - inventory
	check(run.data.kills == kills + 1 and gained > 0, "real tick kills nearby enemy and credits fragments at %d" % width)
	check(run.data.fragments.is_empty(), "same-tick pickup leaves no delayed world item at %d" % width)
	game.world.tick()
	game.refresh_ui()
	var display: Node3D = game.world.fragment_display
	check(display.markers.is_empty(), "immediate pickup never invents a persistent drop at %d" % width)
	check(display.feedback.has(0) and int(display.feedback[0].amount) == gained, "same-tick death and pickup remains visibly confirmed at %d" % width)
	if display.feedback.has(0):
		check(display.feedback[0].label.text.contains(str(gained)), "confirmation uses actual credited count")
	if DisplayServer.get_name() != "headless":
		save_capture(await snapshot(), "immediate-pickup-%d" % width)


func execute() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/fragment_visibility.json"
	game.simulation_enabled = false
	root.add_child(game)
	await settle()
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		await arena(17111)
		six_drops()
		for low in [false, true]:
			await marker_checks(width, low)
		await building_depth_check()
		pickup_and_planet_checks()
		await immediate_pickup(width)
	await inventory_feedback_checks()
	var report := {"checks": checks, "failures": failures, "captures": captures,
		"display": DisplayServer.get_name(), "human_playtest": false}
	var path := folder.path_join("fragment-visibility-" + ("headless" if DisplayServer.get_name() == "headless" else "gpu") + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
