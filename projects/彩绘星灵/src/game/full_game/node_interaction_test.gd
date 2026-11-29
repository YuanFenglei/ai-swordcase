extends SceneTree
## Explicit node interaction, retired hero attacks, v3 resume, and real touch routing.
const Run = preload("res://full_game/run_state.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var game
var folder := "res://../../_local/bugfix-20261111/node-interaction"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute("user://tests")
	DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, title: String) -> void:
	checks += 1
	if not value:
		failures.append(title)
		push_error(title)


func fresh(seed_value: int) -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/node_interaction_%d.json" % seed_value
	run.new_run(seed_value)
	run.data.node.obstacles = []
	run.data.player = run.data.node.pos
	run.data.spawn_clock = 10000.0
	run.data.enemies = []
	run.data.waves = []
	return run


func encounter_waves(run: RefCounted) -> Array:
	return run.data.waves.filter(func(wave): return wave.get("encounter", false))


func activation_rules() -> void:
	for index in Run.SPECIES_POOL.size():
		var species: String = Run.SPECIES_POOL[index]
		var run := fresh(12000 + index)
		run.data.slots = [run.instance(species)]
		run.data.slots[0].used = true
		run.data.node.schemes[0].color = (int(Run.C.SPECIES[species].color) + 1) % 6
		run.data.ink = [0, 0, 0, 0, 0, 0]
		run.data.cooldown = 999.0
		run.data.firing = false
		var before: Dictionary = run.data.duplicate(true)
		var revision: int = run.revision
		var offer: Dictionary = run.node_activation_offer()
		check(offer.available, species + " can interact with another-colour core without paint")
		check(before == run.data and revision == run.revision, species + " offer is read-only")
		check(run.activate_node(offer.id), species + " explicit interaction starts challenge")
		check(run.data.phase == "battle" and run.data.cycle == 1, species + " starts exactly one battle")
		check(encounter_waves(run).size() == 6, species + " queues exactly six node guards")
		check(not run.data.slots[0].used, species + " activation restores active skill")
		check(run.data.ink == [0, 0, 0, 0, 0, 0], species + " activation has no pigment cost")
		var planned: Array = run.data.waves.duplicate(true)
		check(not run.activate_node(offer.id), species + " duplicate activation is rejected")
		check(run.data.cycle == 1 and planned == run.data.waves, species + " duplicate does not add guards")
	var empty := fresh(12010)
	empty.data.slots = []
	check(empty.activate_node(), "node interaction does not require a matching party member")


func rejection_rules() -> void:
	var run := fresh(12020)
	var id: int = run.data.node.id
	run.data.player = run.data.node.pos + Vector2(3.01, 0)
	var far: Dictionary = run.node_activation_offer()
	check(
		not far.available and not run.activate_node(id)
		and "3.1米" in far.label and "3米内可开启" in far.label,
		"beyond range is rejected with a visible distance and activation requirement"
	)
	run.data.player = run.data.node.pos + Vector2(3, 0)
	check(run.node_activation_offer().available, "exactly three metres is within interaction range")
	run.data.node.obstacles = [{"pos": run.data.node.pos + Vector2(1.5, 0), "radius": 0.5}]
	check(not run.node_activation_offer().available and not run.activate_node(id), "blocking wall rejects activation")
	run.data.node.obstacles = []
	run.data.panel = "upgrades"
	check(not run.node_activation_offer().available and not run.activate_node(id), "reward modal rejects activation")
	run.data.panel = ""
	run.data.node.cleared = true
	check(not run.node_activation_offer().available and not run.activate_node(id), "completed node cannot restart")
	run.data.node.cleared = false
	var cycle: int = run.data.cycle
	check(not run.activate_node(id + 1) and run.data.cycle == cycle, "stale node identity is rejected")
	run.data.node = run.data.map_nodes[6]
	run.data.player = run.data.node.pos
	check(not run.node_activation_offer().available and not run.activate_node(), "Boss is locked before three node victories")
	run.data.planet_clears = 3
	check(run.node_activation_offer().available and run.activate_node(), "unlocked Boss has an explicit interaction")
	check(not run.activate_node() and run.data.cycle == 1, "Boss cannot be awakened twice")


func settlement_rules() -> void:
	var run := fresh(12030)
	check(run.activate_node(), "settlement fixture starts through public interaction")
	run.complete_node()
	check(not run.data.node.cleared, "pending encounter waves block early rewards")
	run.data.battle_time = 1000.0
	for wave in run.data.waves:
		wave.warn = 0.0
	run._tick_waves(0.1)
	var guards: Array = run.data.enemies.filter(func(enemy): return enemy.get("encounter", false))
	check(guards.size() == 6 and encounter_waves(run).is_empty(), "all six scheduled guards spawn once")
	run.complete_node()
	check(not run.data.node.cleared, "living guards block early rewards")
	for enemy in guards:
		enemy.entering = false
		enemy.grace = 0.0
		var kills: int = run.data.kills
		run.damage_enemy(enemy, 100000.0, 2, enemy.pos)
		run.damage_enemy(enemy, 100000.0, 2, enemy.pos)
		check(run.data.kills == kills + 1, "guard %d death settles once" % enemy.id)
	check(run.data.kills == 6 and run.data.corpses.size() == 6, "guard deaths create six remains")
	run.encounters.queue("scraper", run.data.node.pos + Vector2(8, 0), false)
	run.data.waves.back().warn = 0.0
	run._tick_waves(0.1)
	run.encounters.queue("hollow", run.data.node.pos + Vector2(-8, 0), false)
	check(not run.data.enemies.is_empty() and not run.data.waves.is_empty(), "ambient enemies and spawn warnings remain present")
	run.complete_node()
	check(run.data.node.cleared and run.data.phase == "reward", "ambient population does not block node settlement")
	check(run.data.planet_clears == 1 and run.data.step == 1, "node victory counters increment once")
	check(run.data.restored.size() == 1 and run.data.ecology.size() == 6, "node victory restores area and converts guard remains")
	var settled: Dictionary = run.data.duplicate(true)
	run.complete_node()
	check(settled == run.data, "repeated settlement cannot duplicate rewards or ecology")


func retired_hero_rules() -> void:
	var run := fresh(12040)
	run.data.slots = []
	run.data.node.charge = 50.0
	check(not run.select_hero_attack("bird"), "retired hero attack selection is unavailable")
	check(not run.ordinary_round(), "legacy ordinary round cannot paint or charge core")
	run.hero_attack()
	run.attack_source(run.data.hero)
	run.release_brush(run.data.hero, Vector2.UP)
	var legacy: Dictionary = run.data.hero.duplicate(true)
	legacy.id = 0
	run.attack_source(legacy)
	run.release_brush(legacy, Vector2.UP)
	run._contact_core({})
	for frame in 12:
		run.tick(0.1)
	check(run.data.effects.is_empty() and run.data.ground.is_empty(), "player and legacy source zero never emit attacks")
	check(run.data.phase == "explore" and run.data.node.charge == 50.0, "waiting near core does not start or charge it")
	var slot: Dictionary = run.instance("fox")
	run.data.slots = [slot]
	run.pet_ai.tick(0.0)
	run.attack_visible = func(_point): return true
	run.data.enemies = [{"id": 999001, "pos": slot.ai.pos + Vector2.UP,
		"hp": 100.0, "max_hp": 100.0, "boss": false, "grace": 0.0,
		"entering": false, "colors": [0, 0, 0, 0, 0, 0], "kind": 0}]
	run.pet_attacks()
	check(run.data.effects.any(func(effect): return effect.source == slot.id), "rostered companion still attacks independently")
	check(not run.data.effects.any(func(effect): return effect.source <= 0), "only positive companion identities emit attacks")


func legacy_save_rules() -> void:
	var run := fresh(12050)
	run.data.node.charge = 50.0
	run.data.ink = [0, 0, 0, 0, 0, 0]
	run.data.firing = false
	for id in [-1, 0]:
		run.paint("bucket", run.data.player, Vector2.UP, 0, 24.0, 4.0, 8.0, id, false)
	run._tick_paint(0.4)
	run.checkpoint = run.data.duplicate(true)
	check(run.save_game(), "save old v3 half-charged node with player paint")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(run.save_path))
	check(stored.version == 3, "compatibility fixture uses real v3 format")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "old half-charged node restores successfully")
	check(restored.data.node.charge == 50.0 and restored.node_activation_offer().available, "legacy charge value cannot strand explicit interaction")
	check(not restored.data.effects.any(func(effect): return effect.source <= 0), "loaded player in-flight paint is retired")
	check(not restored.data.ground.values().any(func(cell): return cell.source <= 0 and cell.damage > 0), "loaded player ground paint cannot deal damage")
	check(not restored.checkpoint.effects.any(func(effect): return effect.source <= 0), "checkpoint player attacks are retired too")
	check(not restored.checkpoint.ground.values().any(func(cell): return cell.source <= 0 and cell.damage > 0), "checkpoint player ground cannot deal damage")
	check(restored.activate_node(), "restored old save can explicitly open node without pigment")


func upgrade_source_rules() -> void:
	var run := fresh(12060)
	run.data.hero.species = "fox"
	run.data.slots = [run.instance("bird")]
	for entry in Run.C.UPGRADES:
		run.data.upgrades[entry.id] = int(entry.max)
	# Exactly two unsaturated candidates avoid relying on random omission.
	run.data.upgrades.fan_angle = 0
	run.data.upgrades.ring_width = 0
	run.make_upgrades()
	check(run.data.upgrade_choices.size() == 1 and run.data.upgrade_choices[0].id == "ring_width", "retired fox hero cannot add bucket upgrades to a bird-only party")
	run.data.hero.species = "bird"
	run.make_upgrades()
	check(run.data.upgrade_choices.size() == 1 and run.data.upgrade_choices[0].id == "ring_width", "hero species cannot change the effective upgrade pool")
	run.data.slots.append(run.instance("fox"))
	run.make_upgrades()
	check(run.data.upgrade_choices.size() == 2 and run.data.upgrade_choices.any(func(entry): return entry.id == "fan_angle"), "a rostered fox makes its bucket upgrade available again")


func settle() -> void:
	for frame in 4:
		await process_frame


func touch(id: int, point: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)
	await process_frame


func capture(title: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await settle()
	RenderingServer.force_draw(false)
	var path := folder.path_join(title + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + title)
	captures.append(path)


func scene_checks() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/node_interaction_scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await settle()
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 12100 + width})
		game.run.data.player = game.run.data.node.pos + Vector2(0, 2.5)
		game.run.data.spawn_clock = 10000.0
		game._restore_position()
		game.update_camera(0, true)
		game.world.tick()
		game.run.data.node.obstacles = []
		game.refresh_ui()
		game.hud._resume()
		await settle()
		var id: int = game.run.data.node.id
		game.ui_action("pause", {"value": true})
		game.ui_action("activate_node", {"id": id})
		check(game.run.data.phase == "explore", "paused host blocks node activation at %d" % width)
		game.hud._resume()
		game.ui_action("pause", {"value": false})
		game.run.data.panel = "upgrades"
		game.refresh_ui()
		game.ui_action("activate_node", {"id": id})
		check(game.run.data.phase == "explore", "modal host blocks node activation at %d" % width)
		game.run.data.panel = ""
		game.refresh_ui()
		game.hud._resume()
		await settle()
		var button: Button = game.hud._node_action
		check(button.is_visible_in_tree() and not button.disabled, "near-node touch action is discoverable at %d" % width)
		check(button.size.x >= 48 and button.size.y >= 48, "node action has a 48-unit touch target at %d" % width)
		check(button.get_global_rect().end.x <= width, "node action fits narrow HUD at %d" % width)
		check(not game.hud._charge.visible, "retired colour-charge bar remains hidden at %d" % width)
		var point := button.get_global_rect().get_center()
		check(not game.hud._movement_point_allowed(point), "node action never starts scene movement at %d" % width)
		game.ui_action("activate_node", {"id": id + 1})
		check(game.run.data.phase == "explore", "host rejects stale displayed node id at %d" % width)
		await touch(20, point, true)
		check(game.run.data.phase == "explore", "touch press waits for release at %d" % width)
		await touch(20, point, false, true)
		check(game.run.data.phase == "explore", "cancelled touch does not activate node at %d" % width)
		await capture("ready-%d" % width)
		await touch(21, point, true)
		await touch(21, point, false)
		check(game.run.data.phase == "battle" and game.run.data.cycle == 1, "native touch starts node exactly once at %d" % width)
		check(encounter_waves(game.run).size() == 6, "touch queues one guardian plan at %d" % width)
		game.ui_action("activate_node", {"id": id})
		check(game.run.data.cycle == 1 and encounter_waves(game.run).size() == 6, "repeat host event cannot duplicate touch activation at %d" % width)
		check(not button.visible, "node action retires during challenge at %d" % width)
		game.run.data.battle_time = 20.0
		for wave in game.run.data.waves:
			wave.warn = 0.0
		game.run._tick_waves(0.1)
		game.run._tick_enemies(0.8)
		game.world.tick()
		game.refresh_ui()
		await capture("activated-%d" % width)
	game.queue_free()
	await process_frame


func execute() -> void:
	activation_rules()
	rejection_rules()
	settlement_rules()
	retired_hero_rules()
	legacy_save_rules()
	upgrade_source_rules()
	await scene_checks()
	var report := {"checks": checks, "failures": failures, "captures": captures,
		"display": DisplayServer.get_name(), "human_playtest": false}
	var path := folder.path_join("headless.json" if DisplayServer.get_name() == "headless" else "gpu.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
