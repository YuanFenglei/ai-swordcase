extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Navigation = preload("res://full_game/navigation_hints.gd")
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
const SCENE_SPECIES := ["fox", "bird", "squirrel", "ray", "turtle", "moth"]
var checks := 0
var failures: Array[String] = []
var game
var folder := "res://../../_local/active-hud"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute("user://tests")
	DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func settle() -> void:
	for i in 4:
		await process_frame


func touch(id: int, point: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)
	await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, "capture " + label)


func open_pause_destination(prefix: String, page: String) -> void:
	var ui = game.hud
	var point: Vector2 = ui._pause_button.get_global_rect().get_center()
	await touch(7, point, true)
	await touch(7, point, false)
	await settle()
	check(ui._page == "pause" and game.paused, "Touching pause opens its menu")
	for button in ui._content.get_children():
		if button is Button and button.text.begins_with(prefix):
			point = button.get_global_rect().get_center()
			await touch(7, point, true)
			await touch(7, point, false)
			break
	check(ui._page == page and game.paused, "Pause touch opens " + page)
	ui._resume()


func rules() -> void:
	var run := Run.new()
	run.save_path = "user://tests/active_hud_rules.json"
	run.new_run(1111)
	run.data.node.obstacles = []
	run.data.player = run.data.node.pos
	var initial: int = run.data.color
	run.select_color((initial + 1) % 6)
	check(run.data.color == initial, "Legacy colour calls cannot change paint")
	for species in Run.SPECIES_POOL:
		var slot: Dictionary = run.instance(species)
		run.data.slots = [slot]
		run.data.effects.clear()
		run.release_brush(slot, Vector2.UP)
		check(run.data.effects.back().color == Run.C.SPECIES[species].color, species + " ordinary uses own colour")
		var count: int = run.data.effects.size()
		check(not run.active(slot.id) and run.data.effects.size() == count, species + " retired manual cast is rejected")
		check(not run.active_offer(slot.id).available, species + " has no manual readiness offer")
	run.data.phase = "explore"
	run.data.planet_clears = 0
	check(Navigation.target_node(run).id == run.data.map_nodes[0].id, "Starts with node one")
	for i in 3:
		run.data.map_nodes[i].cleared = true
		run.data.planet_clears = i + 1
		var target := Navigation.target_node(run)
		check(target.id == run.data.map_nodes[i + 1 if i < 2 else 6].id, "Stage target after clear %d" % (i + 1))
		check(Navigation.boss_guided(run) == (i == 2), "Boss unlock boundary %d" % (i + 1))
	run.data.planet_won = true
	run.data.map_nodes[6].cleared = true
	check(not Navigation.boss_guided(run), "No defeated Boss guide")
	run.data.node = run.data.map_nodes[3]
	run.data.player = run.data.node.pos
	run.focus_node()
	# Changing core focus automatically selects the core scheme, without a colour UI.
	run.data.node = run.data.map_nodes[4]
	run.data.player = run.data.map_nodes[3].pos
	run.focus_node()
	check(run.data.color == run.data.node.schemes[0].color, "Core follows its scheme automatically")
	run.data.cooldown = 99
	run.data.firing = false
	check(PaintFixture.open_node(run), "Node interaction works without selecting paint")
	check(run.data.phase == "battle", "Node interaction starts its encounter")
	automatic_attacks()


func automatic_attacks() -> void:
	var run := Run.new()
	run.save_path = "user://tests/automatic_attacks.json"
	run.new_run(1112)
	run.data.firing = false
	check(run.save_game() and run.load_game(), "Load legacy stopped run")
	check(run.data.firing, "Legacy stopped state migrates to automatic attacks")
	run.data.node.obstacles = []
	run.data.enemies = []
	run.data.slots = [run.instance("fox")]
	run.attack_visible = func(_point): return true
	run.pet_ai.tick(0)
	var slot: Dictionary = run.data.slots[0]
	run.pet_attacks()
	check(run.data.effects.any(func(effect): return effect.source == slot.id), "No-target pet still paints forward")
	run.data.effects.clear()
	slot.attack_cooldown = 0.0
	run.data.enemies = [{"id": 10001, "pos": slot.ai.pos + Vector2.UP,
		"hp": 100.0, "max_hp": 100.0, "boss": false, "grace": 0.0,
		"entering": false, "colors": [0, 0, 0, 0, 0, 0], "kind": 0}]
	run.data.firing = false
	run.pet_attacks()
	check(run.data.effects.any(func(effect): return effect.source == slot.id), "Legacy firing flag cannot stop pet attacks")
	var count: int = run.data.effects.size()
	run.pet_attacks()
	check(run.data.effects.size() == count, "Automatic attack still respects cooldown")
	run.data.panel = "upgrades"
	slot.attack_cooldown = 0
	run.pet_attacks()
	check(run.data.effects.size() == count, "Reward panel still blocks attacks")
	run.data.panel = ""
	run.data.player = run.data.node.pos
	run.data.cooldown = 0
	check(PaintFixture.open_node(run), "Legacy stopped flag cannot block node interaction")


func hud_snapshot_contract() -> void:
	var run: RefCounted = game.run
	var previous: Array = run.data.fragments
	run.data.fragments = []
	for i in 1000:
		run.data.fragments.append({"id": i + 1, "pos": Vector2(i, 1), "color": i % 6, "amount": 2})
	var state: Dictionary = run.data.duplicate(true)
	var revision: int = run.revision
	var rng_state: int = run.rng.state
	var public_view: Dictionary = run.snapshot()
	var slim: Dictionary = run.snapshot(false)
	check(public_view.fragments == state.fragments and not slim.has("fragments"), "Only public snapshots include drops")
	public_view.erase("fragments")
	check(slim == public_view and slim.departure.fragments == 2000, "HUD keeps stock, pickup radius and departure total")
	check(slim.species_info.fox.attack.is_read_only(), "Shared nested species config is read-only")
	game.refresh_ui(false)
	check(not game.hud.snapshot.has("fragments"), "Actual HUD does not materialize world drops")
	game.hud.snapshot.color_fragments[0] += 100
	public_view.slots.clear()
	check(run.data == state and run.rng.state == rng_state and run.revision == revision,
		"HUD reads and detached snapshot edits preserve simulation state")
	run.data.fragments = previous


func scene_checks() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/active_hud_scene.json"
	root.add_child(game)
	await settle()
	game.simulation_enabled = false
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 1111})
		game.run.data.slots.clear()
		game.run.data.capacity = SCENE_SPECIES.size()
		# Pure rule checks above may use the whole pool; scene checks need complete existing artwork.
		for species in SCENE_SPECIES:
			game.run.data.slots.append(game.run.instance(species))
		game.run.data.node.obstacles = []
		hud_snapshot_contract()
		game.refresh_ui()
		await settle()
		var ui = game.hud
		ui._resume()
		await settle()
		check(ui._top_panel.find_children("*", "Button", true, false) == [ui._pause_button],
			"Pause is the only button on the exploration HUD")
		check(ui._hud.get_node_or_null("StarlingActives") == null, "No active HUD container exists")
		var former_portrait := Vector2(width - 30, root.size.y * 0.5)
		check(ui._movement_point_allowed(former_portrait), "Former active area accepts movement")
		check(ui._bottom.get_children() == [ui.joystick], "Joystick owns the thumb area")
		var before_page: String = ui._page
		ui.open_page("active")
		ui._show_page("active_confirm", game.run.data.slots[0])
		check(ui._page == before_page and not ui.modal_open, "Retired active pages cannot be opened")
		var count: int = game.run.data.effects.size()
		game.ui_action("active", {"id": game.run.data.slots[0].id})
		check(game.run.data.effects.size() == count, "Legacy host active request cannot cast")
		await open_pause_destination("当前目标", "objective")
		await open_pause_destination("星灵阵容", "team")
		check(not ui.snapshot.edge_warnings.any(func(h): return h.kind in ["boss", "enemy", "spawn"]), "No early Boss or mob cues")
		await capture("automatic-skills-%d" % width)
		var node: Dictionary = game.run.data.map_nodes[0]
		game.run.encounters.queue("scraper", node.pos, false)
		game.run.data.waves.back().warn = 0
		game.run._tick_waves(0.1)
		game.run._tick_enemies(1.0)
		game.run.data.player = node.pos + Vector2(0, 5)
		game._restore_position()
		game.world.tick()
		game.refresh_ui()
		var enemy: Dictionary = game.run.data.enemies.back()
		check(not game.world.actors["enemy_" + str(enemy.id)].label.visible, "Visible mob has no name")
		enemy.pos = Vector2(35, 35)
		game.refresh_ui()
		check(not ui.snapshot.edge_warnings.any(func(h): return h.kind == "enemy"), "Offscreen mob has no arrow")
		game.run.data.planet_clears = 3
		game.run.data.player = Vector2.ZERO
		game._restore_position()
		game.refresh_ui()
		check(ui.snapshot.edge_warnings.size() == 1 and ui.snapshot.edge_warnings[0].kind == "boss", "Unlocked Boss is sole guide")
		await capture("boss-unlocked-%d" % width)
	game.queue_free()
	await process_frame


func execute() -> void:
	rules()
	await scene_checks()
	var report := {"checks": checks, "failures": failures, "display": DisplayServer.get_name(),
		"scene_species": SCENE_SPECIES,
		"scope": "Manual-cast rule rejection covers the current rule pool. Scene HUD checks cover four complete core pets and two existing legacy pets; new reward-pool artwork is outside this fixture."}
	var path := folder.path_join("headless.json" if DisplayServer.get_name() == "headless" else "gpu.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
