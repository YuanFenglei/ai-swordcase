extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Director = preload("res://full_game/enemy_director.gd")
const Attacks = preload("res://full_game/enemy_attacks.gd")
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh() -> RefCounted:
	var run := Run.new()
	run.save_path = "user://design_alignment_test.json"
	run.new_run(851)
	run.data.player = Vector2(0, -3)
	run.data.firing = false
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	run.attack_visible = func(_point): return true
	return run


func spawn(run: RefCounted, archetype: String, point: Vector2 = Vector2.ZERO) -> Dictionary:
	run.encounters.queue(archetype, point)
	run.data.waves.back().warn = 0.0
	run._tick_waves(0.1)
	if run.data.enemies.is_empty():
		check(false, "spawn " + archetype)
		return {}
	var enemy: Dictionary = run.data.enemies.back()
	enemy.grace = 0.0
	Director.initialize(enemy)
	return enemy


func enemy_rules() -> void:
	for archetype in Director.NORMAL + Director.ELITES + Director.BOSSES:
		var run := fresh()
		var enemy := spawn(run, archetype)
		check(enemy.archetype == archetype, "distinct archetype " + archetype)
		check(run.enemy_combat.start_attack(enemy), "safe first attack " + archetype)
		var attack: Dictionary = run.data.hazards[0]
		var locked: Vector2 = attack.target
		var path: Array = attack.escape.duplicate()
		check(not path.is_empty(), "base walking escape witness " + archetype)
		var hp: float = run.data.health
		for i in range(1, path.size()):
			run.data.player = path[i]
			run._tick_enemies(0.1)
		check(run.data.health == hp, "walking witness avoids actual damage " + archetype)
		check(attack.target == locked, "warning target never tracks " + archetype)
		check(
			enemy.ai_state == "recover" or enemy.cooldown > 0, "recovery after attack " + archetype
		)
	var run := fresh()
	var hollow := spawn(run, "hollow")
	run.enemy_combat.start_attack(hollow)
	for i in 13:
		run._tick_enemies(0.1)
	check(run.data.health == 5, "slow projectile is not foot-target instant damage")
	for i in 10:
		run._tick_enemies(0.1)
	check(run.data.health == 4, "slow straight projectile actually reaches stationary player")
	for i in 10:
		run._tick_enemies(0.1)
	check(run.data.health == 4, "projectile one hit per cast")
	run = fresh()
	var shell := spawn(run, "shell")
	shell.hp = 1000.0
	shell.max_hp = 1000.0
	shell.facing = Vector2.UP
	run.damage_enemy(shell, 100, 0, Vector2.UP)
	check(shell.hp == 950, "shell front mitigates without immunity")
	run.damage_enemy(shell, 100, 1, Vector2.DOWN)
	check(shell.hp == 850, "shell rear takes full damage")
	shell.ai_state = "recover"
	run.damage_enemy(shell, 100, 2, Vector2.UP)
	check(shell.hp == 750, "recovery opens shell front")
	for archetype in ["crusher", "devourer", "crown", "erosion"]:
		run = fresh()
		var enemy := spawn(run, archetype)
		enemy.hp = enemy.max_hp * 0.4
		run.enemy_combat.start_attack(enemy)
		var first: Dictionary = run.data.hazards[0]
		check(
			enemy.combo == ("gap_ring" if archetype == "erosion" else "stamp"),
			"half-health or elite combo queued " + archetype
		)
		first.age = first.delay + first.duration - 0.01
		run.data.player = Vector2(0, -5)
		run._tick_enemies(0.02)
		check(
			enemy.ai_state == "recover" and run.data.hazards.is_empty(),
			"separate recovery between combo segments " + archetype
		)
		enemy.recovery_left = 0.01
		run._tick_enemies(0.02)
		check(
			(
				run.data.hazards.size() == 1
				and run.data.hazards[0].age == 0
				and run.data.hazards[0].delay >= 1.2
			),
			"second segment receives full fresh warning " + archetype
		)
	run = fresh()
	var nest := spawn(run, "nest")
	for i in 100:
		run.encounters.summon(nest)
	check(
		run.encounters.occupied(run.data) <= Director.BUDGET - Director.ENCOUNTER_RESERVE,
		"summons share ambient budget"
	)
	check(
		run.data.waves.all(
			func(w): return w.archetype in Director.NORMAL and not w.elite and not w.boss
		),
		"summons cannot recurse or create elites"
	)
	run.data.planet_clears = 3
	run.data.node = run.data.map_nodes[6]
	run.data.color = run.data.node.schemes[0].color
	check(PaintFixture.open_node(run), "Boss uses the real two-second proximity activation")
	check(
		(
			run.encounters.occupied(run.data) <= Director.BUDGET
			and run.data.enemies.filter(func(e): return e.boss and not e.dormant).size() == 1
			and run.data.waves.filter(func(w): return w.boss).is_empty()
		),
		"one boss reserves same shared budget"
	)
	run.begin_battle()
	check(run.data.enemies.filter(func(e): return e.boss).size() == 1
		and run.data.waves.filter(func(w): return w.boss).is_empty(), "boss activation idempotent")
	for i in 20:
		run.data.spawn_clock = 0
		run._tick_ambient(0.1)
	check(
		run.encounters.occupied(run.data) <= Director.BUDGET,
		"ambient cannot bypass boss or summon budget"
	)


func safety_and_saves() -> void:
	var run := fresh()
	var attack := Attacks.create("gap_ring", Vector2.ZERO, run.data.player, true)
	for position in [Vector2(0, -3), Vector2(30, 30), Vector2(-65, 10), Vector2(0, 100)]:
		run.data.player = position
		attack = Attacks.create("gap_ring", position + Vector2(0, 3), position, true)
		check(
			not Attacks.escape_path(run.data.player, run.data.hazards, run.spatial.escape_walk_clear, attack).is_empty(),
			"gap wave has initial-speed escape at " + str(position)
		)
	run.data.player = Vector2.ZERO
	run.data.node.obstacles = [{"pos": Vector2.ZERO, "radius": 3.0}]
	attack = Attacks.create("stamp", Vector2(0, -6), Vector2.ZERO, true)
	check(Attacks.escape_path(run.data.player, run.data.hazards, run.spatial.escape_walk_clear, attack).is_empty(), "trapped major attack rejected")
	var enemy := spawn(run, "crown", Vector2(0, -6))
	check(
		not run.enemy_combat.start_attack(enemy) and run.data.hazards.is_empty(),
		"unsafe attack defers instead of sealing exit"
	)
	run = fresh()
	run.data.node.obstacles = [{"pos": Vector2(0, -2), "radius": 0.7}]
	var endpoint: Vector2 = run.enemy_combat.clipped_endpoint(Vector2.ZERO, Vector2(0, -7))
	check(endpoint.y > -1.3, "dash endpoint clipped before wall")
	run = fresh()
	enemy = spawn(run, "erosion")
	enemy.turn = 1
	run.enemy_combat.start_attack(enemy)
	run._tick_enemies(0.4)
	var original_age: float = run.data.hazards[0].age
	check(run.save_game(), "save warning, combo, recovery and archetype")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "restore enemy state")
	check(
		(
			restored.data.enemies[0].archetype == "erosion"
			and is_equal_approx(restored.data.hazards[0].age, original_age)
		),
		"load preserves exact attack clock"
	)
	var malformed := {"profile": run.profile, "run": run.data.duplicate(true)}
	malformed.run.hazards[0].duration = 0
	check(not run.valid_save(malformed), "zero-duration persisted hazard rejected")
	malformed.run = run.data.duplicate(true)
	malformed.run.hazards[0].escape = ["invalid"]
	check(not run.valid_save(malformed), "malformed escape path rejected before restore")
	malformed.run = run.data.duplicate(true)
	malformed.run.hero.attack_cooldown = -1
	check(not run.valid_save(malformed), "negative hero cooldown rejected")
	run._tick_enemies(0.1)
	restored._tick_enemies(0.1)
	check(
		(
			is_equal_approx(run.data.hazards[0].age, restored.data.hazards[0].age)
			and run.data.health == restored.data.health
		),
		"resumed enemy deterministic step"
	)
	var protected_path: Array = run.data.hazards[0].escape
	var blocking := Attacks.create("stamp", Vector2.ZERO, protected_path[14], true)
	blocking.radius = 20.0
	check(
		not run.enemy_combat.preserves_escapes(blocking),
		"later threat cannot close an existing certified exit"
	)
	# Legacy in-flight brushes retain their frozen geometry until they finish.
	var legacy := {
		"brush": "ring",
		"pos": Vector2.ZERO,
		"direction": Vector2.UP,
		"mods": {},
		"active": false,
		"age": 0.65,
		"cells": [Vector2(0, -3.5)]
	}
	check(
		Run.Motion.contact(legacy, Vector2(0, -3.5), 0.5),
		"old v3 ring in-flight footprint retained"
	)
	check(
		not Run.Motion.contact(legacy, Vector2.ZERO, 0.5),
		"legacy hollow ring not silently reinterpreted on load"
	)
	# Retire the old choice with one reproducible roll on the saved, detached stream.
	run = fresh()
	run.data.erase("hero")
	run.data.slots = []
	run.data.panel = "starter"
	run.data.starter_choices = ["moth", "fox", "bird"]
	var random_state: int = run.rng.state
	var expected_random := RandomNumberGenerator.new()
	expected_random.seed = int(run.data.get("rng_seed", run.data.seed))
	expected_random.state = random_state
	var expected_species: String = Run.C.STARTER_PET_SPECIES[
		expected_random.randi_range(0, Run.C.STARTER_PET_SPECIES.size() - 1)]
	run.save_game()
	restored.load_game()
	check(
		(
			restored.data.slots.size() == 1
			and restored.data.slots[0].species == expected_species
			and restored.data.panel == ""
		),
		"legacy unchosen starter receives one allowed random companion"
	)
	check(
		(
			restored.rng.state == expected_random.state
			and restored.save_game()
			and restored.load_game()
			and restored.data.slots.size() == 1
		),
		"starter migration consumes one saved-stream roll and cannot duplicate"
	)


func soak() -> void:
	var run := fresh()
	run.data.slots = []
	run.data.capacity = 6
	run.data.max_health = 1000.0
	run.data.health = 1000.0
	run.data.firing = true
	run.data.spawn_clock = 0.0
	for species in Run.SPECIES_POOL:
		run.data.slots.append(run.instance(species))
	var maximum := 0
	var angle := 0.0
	for i in 1800:
		if i % 120 < 60:
			angle += 0.0262
		run.data.player = Vector2.from_angle(angle) * 20.0
		run.tick(0.1)
		if run.data.panel == "upgrades":
			run.upgrade(0)
		maximum = maxi(maximum, run.encounters.occupied(run.data))
		if i % 600 == 599:
			check(run.save_game(), "mixed simulation checkpoint " + str(i))
			var resumed := Run.new()
			resumed.save_path = run.save_path
			check(
				(
					resumed.load_game()
					and resumed.data.kills == run.data.kills
					and resumed.data.hero.species == run.data.hero.species
				),
				"mixed simulation restore " + str(i)
			)
	print(
		"SOAK elapsed=",
		run.data.elapsed,
		" rounds=",
		run.data.round,
		" kills=",
		run.data.kills,
		" max_budget=",
		maximum
	)
	check(maximum <= Director.BUDGET, "180-second mixed simulation respects shared budget")
	check(
		run.data.elapsed > 179 and run.data.round > 100 and run.data.kills > 0,
		"mixed simulation exercises movement, shots, kills and XP without injected damage"
	)


func find_button(node: Node, contains: String) -> Button:
	if node is Button and contains in node.text and not node.disabled:
		return node
	for child in node.get_children():
		var found := find_button(child, contains)
		if found != null:
			return found
	return null


func tap(button: Button) -> void:
	check(button != null, "native touch target exists")
	if button == null:
		return
	var parent := button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
		parent = parent.get_parent()
	for i in 5:
		await process_frame
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 11
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://full_game/evidence/alignment-" + label + ".png"
	check(
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"GPU capture " + label
	)
	captures.append(path)


func scene() -> void:
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://design_alignment_scene_test.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 851})
	game.hud.close_page()
	game.set_paused(false)
	var run: RefCounted = game.run
	check(
		run.data.slots.size() == 1 and run.data.panel == "", "real scene needs no starter selection"
	)
	run.data.hero.attack_cooldown = 1.75
	var pet_species: String = run.data.slots[0].species
	game.hud.open_page("brush")
	await process_frame
	await capture("hero-choice")
	var wanted := "turtle" if run.data.hero.species != "turtle" else "moth"
	var original_hero: String = run.data.hero.species
	check(find_button(game.hud._content, Run.C.SPECIES[wanted].name) == null,
		"retired hero attack choice is absent")
	game.ui_action("select_hero_attack", {"species": wanted})
	check(
		run.data.hero.species == original_hero and run.data.hero.attack_cooldown == 1.75,
		"legacy hero attack request cannot mutate compatibility fields"
	)
	await tap(find_button(game.hud._content, "返回探索"))
	check(
		run.data.slots[0].species == pet_species and not game.hud.modal_open,
		"touch return leaves pet unchanged and closes page"
	)
	run.data.capacity = 6
	run.data.slots = []
	run.data.player = Vector2.ZERO
	run.data.hero.species = "bird"
	run.data.hero.attack_cooldown = 0.0
	run.data.phase = "explore"
	run.data.spawn_clock = 1000.0
	for species in Run.SPECIES_POOL:
		run.data.slots.append(run.instance(species))
	var enemy := spawn(run, "scraper", Vector2(0, -5))
	enemy.pos = Vector2(0, -0.5)
	enemy.hp = 10000.0
	enemy.max_hp = 10000.0
	enemy.cooldown = 100.0
	run.message = "主角移动，六位伙伴各自自动攻击"
	game._restore_position()
	game.world.tick()
	game.refresh_ui()
	game.set_paused(false)
	game.simulation_enabled = true
	game._physics_process(0.1)
	game.simulation_enabled = false
	check(run.data.effects.size() == 6 and run.data.effects.all(func(e): return e.source > 0),
		"real host emits six companion attacks and no player attack")
	for slot in run.data.slots:
		var actor: Node3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]]
		var expected: Vector3 = game.world.position_on(run.source_position(slot), 0.02)
		check(
			actor.position.distance_to(expected) < 0.001,
			"render and rules share companion position"
		)
	run._tick_paint(0.3)
	game.world.tick()
	await capture("six-sources")
	# Nine distinct silhouettes share the exact runtime scene and sphere mapping.
	run.data.effects = []
	run.data.hazards = []
	run.data.enemies = []
	var index := 0
	for archetype in Director.NORMAL + Director.ELITES + Director.BOSSES:
		var point := Vector2((index % 3 - 1) * 3.2, -3.5 - int(index / 3) * 3.1)
		var isolated := fresh()
		var actor_enemy := spawn(isolated, archetype, Vector2(0, -8))
		actor_enemy.id = 10000 + index
		actor_enemy.pos = point
		actor_enemy.cooldown = 100.0
		run.data.enemies.append(actor_enemy)
		index += 1
	game.world.tick()
	check(run.data.enemies.size() == 9, "nine greybox archetypes instantiated")
	await capture("enemy-roster")
	run.data.enemies = []
	run.data.player = Vector2(0, -2)
	var boss := spawn(run, "erosion", Vector2(0, -6))
	boss.turn = 1
	run.enemy_combat.start_attack(boss)
	game._restore_position()
	game.world.tick()
	await capture("gap-warning")
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		await process_frame
		game.refresh_ui()
		game.hud.open_page("brush")
		await process_frame
		check(
			game.hud._top_panel.get_global_rect().end.x <= game.hud.root.size.x + 1,
			"hero HUD fits " + str(width)
		)
		check(game.hud.playfield_rect().size.y > 250, "usable playfield " + str(width))
		var choice := "fox" if run.data.hero.species != "fox" else "bird"
		var cooldown: float = run.data.hero.attack_cooldown
		var retained: String = run.data.hero.species
		check(find_button(game.hud._content, Run.C.SPECIES[choice].name) == null,
			"retired choice stays absent at width " + str(width))
		await tap(find_button(game.hud._content, "返回探索"))
		check(
			(
				run.data.hero.species == retained
				and is_equal_approx(run.data.hero.attack_cooldown, cooldown)
			),
			"native return preserves compatibility fields at width " + str(width)
		)
		game.hud.close_page()
	game.queue_free()
	await process_frame


func execute() -> void:
	enemy_rules()
	safety_and_saves()
	soak()
	await scene()
	var report := {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"captures": captures,
		"scope":
		"enemy state machines, base-speed escape witnesses, save recovery and native touch injection; not human/mobile acceptance",
		"hashes": {}
	}
	for name in [
		"run_state.gd",
		"enemy_director.gd",
		"enemy_attacks.gd",
		"enemy_visual.gd",
		"combat_save.gd",
		"legacy_brush.gd",
		"main.gd",
		"world.gd",
		"ui.gd",
		"catalog.gd",
		"brush_motion.gd",
		"brush_fx.gd",
		"paint_style_fx.gd",
		"brush_preview.gd",
		"pets.json",
		"pets_test.gd",
		"planets_test.gd",
		"design_alignment_test.gd"
	]:
		report.hashes[name] = FileAccess.get_sha256("res://full_game/" + name)
	var path := (
		"res://full_game/design-alignment-verification"
		+ ("-headless" if DisplayServer.get_name() == "headless" else "")
		+ ".json"
	)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("DESIGN ALIGNMENT ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
