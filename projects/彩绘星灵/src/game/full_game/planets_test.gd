extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
var checks = 0
var failures = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh(seed_value: int = 1501):
	var run = Run.new()
	run.save_path = "user://planets_revision_test.json"
	run.new_run(seed_value)
	run.choose_starter(0)
	return run


func finish_encounter(run) -> void:
	# Spawn the real encounter plan, then apply damage through the death transaction.
	run.data.player = run.data.node.pos
	run.data.battle_time += 30
	for wave in run.data.waves:
		wave.warn = 0.0
	run._tick_waves(0.1)
	# The encounter fixture must finish the real protected emergence before damage.
	run._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	for enemy in run.data.enemies.duplicate():
		if enemy.get("encounter", false):
			run.damage_enemy(enemy, enemy.hp, 0)
	run.complete_node()
	PaintFixture.finish_restoration(run)


func settle(run) -> void:
	if run.data.panel == "pet_reward":
		run.choose_reward(0, int(run.data.decision_id))
	if not run.data.partner.is_empty():
		run.claim_partner()
	if not run.data.pending_reward.is_empty():
		run.reward("discard")
	while run.data.panel == "upgrades":
		run.upgrade(0)


func _initialize() -> void:
	call_deferred("execute")


func random_final_pets() -> void:
	var allowed = Run.C.RANDOM_PET_SPECIES
	var starters = {}
	var rewards = {}
	for seed_value in range(512):
		var sample = fresh(seed_value + 12000)
		var starter: String = sample.data.slots[0].species
		check(starter in Run.C.STARTER_PET_SPECIES, "random starter uses fox or otter")
		starters[starter] = true
		check(PaintFixture.open_node(sample), "random reward fixture activates node")
		var reward: String = sample.data.node.reward_species
		check(reward in allowed, "random node reward uses final artwork")
		rewards[reward] = true
	check(starters.size() == 2 and rewards.size() == allowed.size(),
		"two starters and every configured node pet remain obtainable")


func execute() -> void:
	random_final_pets()
	var run = fresh()
	check(
		run.data.slots.size() == 1 and run.data.capacity == 0 and run.data.panel == "",
		"start: selected one pet in an unlimited team"
	)
	check(
		run.data.starter_choices.is_empty() and run.data.hero.species == run.data.slots[0].species,
		"hero matches selected starter shape"
	)
	check(
		(
			run.data.map_nodes.size() == 7
			and run.data.map_nodes.filter(func(n): return n.type == "normal").size() == 6
		),
		"six small nodes plus one final"
	)
	check(not run.available_node(run.data.map_nodes[6]), "final locked at start")
	var same = fresh()
	check(
		run.data.map_nodes == same.data.map_nodes and run.data.slots == same.data.slots,
		"explicit seed reproduces whole map and starter"
	)
	var other = fresh(1502)
	check(other.data.map_nodes != run.data.map_nodes, "different seeds randomize layout and colors")
	check(
		not run.choose_starter(1) and run.data.slots.size() == 1 and not run.choose_starter(0),
		"starter exactly once"
	)
	check(not run.next_planet(), "cannot depart before Boss")
	run.data.node = run.data.map_nodes[6]
	PaintFixture.coat(run)
	PaintFixture.open_node(run)
	check(run.data.phase == "explore", "cannot activate locked final node")
	run.data.node = run.data.map_nodes[0]
	run.data.color = run.data.node.schemes[0].color
	run.data.player = run.data.node.pos + Vector2(0, 2.6)
	run.data.ink = [0, 0, 0, 0, 0, 0]
	var bystander = {
		"id": 799,
		"pos": run.data.player + Vector2(0, -1.5),
		"hp": 100.0,
		"max_hp": 100.0,
		"colors": [0, 0, 0, 0, 0, 0],
		"boss": false
	}
	run.data.enemies = [bystander]
	run.data.upgrades.near = 1
	check(not run.ordinary_round(), "retired pulse cannot grant charge")
	run._tick_paint(0.65)
	check(bystander.hp == 100, "core-only charging never gains enemy damage from near bonus")
	run.data.enemies = []
	run.data.upgrades = {}
	check(
		run.data.node.charge == 0 and run.data.ink == [0, 0, 0, 0, 0, 0],
		"retired pulse leaves real coverage and pigment unchanged"
	)
	run.data.cooldown = 0
	PaintFixture.coat(run)
	PaintFixture.open_node(run)
	check(
		run.data.phase == "battle" and run.data.waves.size() == 6,
		"two-second proximity fixture starts finite defenders"
	)
	run.characters.reset_positions()
	var first_slot: Dictionary = run.data.slots[0]
	first_slot.attack_cooldown = 1000.0
	first_slot.active_cooldown = Run.C.AUTO_SKILL_INTERVAL
	check(not run.active(first_slot.id) and run.data.effects.is_empty(), "manual skill cannot bypass automatic clock")
	run.combat.tick_timers(9.9)
	run.pet_attacks()
	check(run.data.effects.is_empty(), "automatic skill waits for its ten-second interval")
	run.combat.tick_timers(0.1)
	run.pet_attacks()
	check(run.data.effects.size() == 1 and run.data.effects[0].active
		and run.data.ink == [0, 0, 0, 0, 0, 0], "automatic skill works with zero pigment")
	run.pet_attacks()
	check(run.data.effects.size() == 1, "automatic skill cannot duplicate within the same period")
	first_slot.attack_cooldown = 0.0
	run._tick_ambient(0.1)
	check(
		run.data.waves.filter(func(w): return not w.encounter).size() == 1,
		"ambient enemies spawn during node battle"
	)
	finish_encounter(run)
	check(
		run.data.node.cleared and run.data.planet_clears == 1 and run.data.reward_choices.size() == 3,
		"ambient survivors do not block node completion or random partner"
	)
	check(run.data.enemies.all(func(e): return not Run.PaintSystem.Protection.restored(run.data, e.pos, run.world_radius)), "recovery removes only enemies inside restored region")
	var received: Array = run.data.fragment_received.duplicate()
	run.complete_node()
	PaintFixture.finish_restoration(run)
	check(run.data.fragments.is_empty() and received == run.data.fragment_received, "no repeat grant after absorption")
	check(received.reduce(func(total, n): return total + n, 0) >= 18, "six defenders and stele credit their fragments")
	settle(run)
	check(
		run.data.slots.size() == 2 and run.data.capacity == 0,
		"node rewards selected pet without any capacity change"
	)
	for i in [1, 2]:
		run.data.node = run.data.map_nodes[i]
		run.data.player = run.data.node.pos
		run.data.color = run.data.node.schemes[0].color
		PaintFixture.coat(run)
		PaintFixture.open_node(run)
		finish_encounter(run)
		settle(run)
	check(
		run.data.planet_clears == 3 and run.available_node(run.data.map_nodes[6]),
		"three cleared small nodes unlock final, remaining nodes optional"
	)
	check(run.data.slots.size() == 4, "three node rewards join past the former starter capacity")
	run.data.node = run.data.map_nodes[6]
	run.data.color = run.data.node.schemes[0].color
	PaintFixture.coat(run)
	PaintFixture.open_node(run)
	check(
		run.data.waves.filter(func(w): return w.boss and w.encounter).size() == 1,
		"activating final queues one Boss immediately"
	)
	finish_encounter(run)
	check(
		run.data.planet_won and run.data.phase == "explore" and run.data.planet == 1,
		"Boss unlocks travel without automatic departure or ending run"
	)
	run.open_pending_upgrade()
	check(
		run.data.panel == "" and run.data.upgrade_choices.is_empty(),
		"Boss with no earned level adds no bonus upgrade"
	)
	var remaining_xp: int = run.data.xp_required - run.data.xp
	run.data.fragments = [{"id": 9999, "pos": run.data.player, "color": 0, "amount": remaining_xp}]
	run._tick_fragments()
	run.open_pending_upgrade()
	check(run.data.upgrade_choices.size() == 3 and not run.data.upgrade_choices.any(
		func(choice): return choice.id == "slot"), "earned post-Boss upgrade has no capacity card")
	check(run.upgrade(0) and run.data.capacity == 0, "regular reward does not change unlimited capacity")
	var old_map = run.data.map_nodes.duplicate(true)
	var old_slots = run.data.slots.duplicate(true)
	check(PaintFixture.enter_portal(run) and run.data.planet == 2, "portal travel advances planet")
	check(
		(
			run.data.map_nodes != old_map
			and run.data.planet_clears == 0
			and not run.data.planet_won
			and not run.data.slot_chosen
		),
		"new planet randomizes and resets the Boss gate"
	)
	check(
		run.data.slots.map(func(pet): return pet.id) == old_slots.map(func(pet): return pet.id)
		and run.data.capacity == 0,
		"travel retains the entire ordered team"
	)
	for previous in old_slots:
		check(is_equal_approx(run.find_slot(int(previous.id)).active_cooldown, previous.active_cooldown),
			"travel preserves each independent automatic-skill clock")
	for expected_planet in [3, 4]:
		run.data.planet_won = true
		run.make_upgrades()
		check(not run.data.upgrade_choices.is_empty() and run.data.upgrade_choices.all(
			func(choice): return choice.id != "slot"), "no slot upgrade on later planets")
		check(run.upgrade(0) and PaintFixture.enter_portal(run) and run.data.planet == expected_planet,
			"regular rewards preserve later planet travel")
	run.data.fragments = [
		{"id": 9001, "pos": run.data.player, "color": 0, "amount": 18},
		{"id": 9002, "pos": run.data.player, "color": 2, "amount": 12}
	]
	run.data.xp = 0
	run.data.level = 1
	run.data.xp_required = 12
	run.data.pending_levels = 0
	run._tick_fragments()
	check(
		run.data.level == 3 and run.data.xp == 0 and run.data.pending_levels == 2,
		"mixed colors share total XP with multi-level overflow"
	)
	check(
		(
			run.data.fragment_received[0] >= 18
			and run.data.fragment_received[2] >= 12
			and run.data.fragments.is_empty()
		),
		"picked fragments counted even when automatic growth spends inventory"
	)
	run.open_pending_upgrade()
	var clock = run.data.elapsed
	run.tick(0.1)
	check(run.data.elapsed == clock, "upgrade selection freezes simulation")
	run.upgrade(0)
	check(
		run.data.panel == "upgrades" and run.data.pending_levels == 0,
		"queued second level opens immediately"
	)
	run.upgrade(0)
	check(run.data.panel == "", "all queued levels resolve back to play")
	var fox = run.instance("fox")
	run.data.slots = [fox]
	run.data.color_fragments = [12, 0, 0, 0, 0, 0]
	fox.used = true
	fox.active_cooldown = 3.5
	fox.facing = Vector2.LEFT
	run.progression.auto_grow()
	check(
		fox.stage == 2 and fox.used and fox.active_cooldown == 3.5
		and fox.facing == Vector2.LEFT and run.data.color_fragments[0] == 0,
		"matching fragment evolution preserves slot, skill clock and facing"
	)
	check(
		not run.evolve(fox.id) and run.data.slots.size() == 1,
		"insufficient fragments cannot evolve or consume pet"
	)
	run.data.color_fragments = [0, 100, 0, 0, 0, 0]
	check(not run.evolve(fox.id), "wrong color fragments cannot evolve fox")
	run.data.color_fragments[0] = 60
	run.progression.auto_grow()
	check(fox.stage == 3 and run.data.color_fragments[0] == 36 and not run.evolve(fox.id),
		"three stages cap evolution and leave the surplus in inventory")
	run.data.color_fragments = [0, 0, 0, 0, 0, 0]
	run.data.player = Vector2.ZERO
	# Fixture teleport must explicitly reset the now fully constructed live instances.
	run.characters.reset_positions()
	run.data.ink = [0, 0, 0, 0, 0, 0]
	run.data.waves = []
	run.data.enemies = []
	run.data.elapsed = 120
	run.data.spawn_clock = 0
	run._tick_ambient(0.1)
	check(run.data.waves.size() == 3, "spawn batch grows from one to three at 120 seconds")
	for wave in run.data.waves:
		wave.warn = 0
	run._tick_waves(0.1)
	run._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	var enemy = run.data.enemies[0]
	# The centre line crosses an opaque part of the fox spray close to its root.
	enemy.pos = run.source_position(fox) + Vector2(0, -0.4)
	enemy.grace = 0
	fox.attack_cooldown = 0
	run.pet_attacks()
	check(
		fox.attack_cooldown > 0 and run.data.ink == [0, 0, 0, 0, 0, 0],
		"exploration pet autoattacks without pigment"
	)
	run._tick_paint(0.65)
	check(enemy.hp < enemy.max_hp, "free automatic attack contacts and damages nearest enemy")
	var drop_count = run.data.fragments.size()
	var was_alive: bool = enemy.hp > 0
	run.damage_enemy(enemy, 100000, 2)
	run.damage_enemy(enemy, 100000, 2)
	check(
		run.data.fragments.size() == drop_count + (1 if was_alive else 0),
		"death cannot duplicate fragment drop"
	)
	run.make_upgrades()
	check(run.save_game(), "save live state and pending choices")
	var resumed = fresh(555)
	check(resumed.load_game(), "load new save schema")
	var drops_match: bool = resumed.data.fragments.size() == run.data.fragments.size()
	for i in run.data.fragments.size():
		var a: Dictionary = run.data.fragments[i]
		var b: Dictionary = resumed.data.fragments[i]
		drops_match = (
			drops_match
			and a.id == b.id
			and a.color == b.color
			and a.amount == b.amount
			and a.pos.is_equal_approx(b.pos)
		)
	check(
		(
			(
				resumed.data.upgrade_choices.map(func(c): return c.id)
				== run.data.upgrade_choices.map(func(c): return c.id)
			)
			and drops_match
		),
		"load preserves choices and unpicked drops"
	)
	check(
		(
			resumed.data.level == run.data.level
			and (
				resumed.data.color_fragments.map(func(v): return int(v))
				== run.data.color_fragments.map(func(v): return int(v))
			)
		),
		"load preserves XP and evolution inventory"
	)
	check(
		(
			resumed.data.node
			== resumed.data.map_nodes.filter(func(n): return n.id == resumed.data.node.id)[0]
		),
		"load restores active map node identity"
	)
	resumed.data.node.charge = 37
	check(
		resumed.data.map_nodes.any(func(n): return n.id == resumed.data.node.id and n.charge == 37),
		"active node shares authoritative map state after load"
	)
	check(resumed.rng.randi() == run.rng.randi(), "RNG sequence continues across save")
	var malformed = {"profile": run.profile, "run": run.data.duplicate(true)}
	malformed.run.xp_required = 0
	check(not run.valid_save(malformed), "invalid XP threshold rejected before loading")
	run.save_game()
	var corrupt = FileAccess.open(run.save_path, FileAccess.WRITE)
	corrupt.store_string("{broken")
	corrupt.close()
	check(
		resumed.load_game() and resumed.data.level == run.data.level,
		"corrupt current file recovers atomic backup"
	)
	var before = run.data.duplicate(true)
	run.save_path = "user://__missing_planets_fixture__/save.json"
	check(
		not run.save_game() and run.data == before and not run.save_error.is_empty(),
		"failed save preserves live state and reports error"
	)
	var combat = fresh(9812)
	combat.choose_starter(0)
	combat.data.node = combat.data.map_nodes[0]
	combat.data.color = combat.data.node.schemes[0].color
	combat.data.player = combat.data.node.pos
	PaintFixture.coat(combat)
	PaintFixture.open_node(combat)
	combat.data.health = 3
	combat.data.battle_time = 4.5
	combat.save_game()
	check(
		(
			resumed.load_game()
			and resumed.data.health == 3
			and resumed.data.battle_time == 4.5
			and resumed.data.phase == "battle"
		),
		"interrupted fight resumes live state instead of old battle start"
	)
	combat.data.panel = ""
	combat.data.partner = {"species": "fox", "pos": Vector2(80, 80), "age": 0}
	combat.data.pending_levels = 1
	combat.open_pending_upgrade()
	check(
		combat.data.panel == "upgrades",
		"XP selection is not delayed by an uncollected world partner"
	)
	var targeting = fresh(710)
	targeting.choose_starter(0)
	var shooter = targeting.instance("fox")
	targeting.data.slots = [shooter]
	targeting.characters.adopt_roster()
	targeting._tick_ambient(0.1)
	for wave in targeting.data.waves:
		wave.warn = 0
	targeting._tick_waves(0.1)
	var far: Dictionary = targeting.data.enemies.filter(func(e): return not e.boss)[0]
	far.pos = Vector2(0, -2.8)
	far.grace = 0
	var near = far.duplicate(true)
	near.id = 100000
	near.pos = Vector2(1.5, 0)
	targeting.data.enemies.append(near)
	targeting.data.target_id = far.id
	check(
		targeting.pet_target(shooter).id == near.id and targeting.aim_direction() == Vector2.RIGHT,
		"ordinary and active aim at nearer target instead of retaining older target"
	)
	targeting.data.upgrades.haste = 2
	targeting.pet_attacks()
	check(
		is_equal_approx(shooter.attack_cooldown, float(Run.C.SPECIES[shooter.species].attack.interval) / 1.2),
		"attack frequency upgrade changes actual cooldown"
	)
	for i in 20:
		var sample_run = fresh(200 + i)
		sample_run.choose_starter(0)
		sample_run.make_upgrades()
		var brush: String = Run.C.SPECIES[sample_run.data.slots[0].species].brush
		for choice in sample_run.data.upgrade_choices:
			check(
				(
					choice.id not in ["slot", "life", "reach"]
					and (
						choice.tag in ["", "directed"]
						or choice.tag == brush
						or (choice.tag == "line" and brush in ["horizontal", "vertical"])
						or (choice.tag == "directed_line" and brush in ["bucket", "vertical"])
						or (choice.tag == "sweep" and brush in ["horizontal", "ring"])
					)
				),
				"upgrade filtered to existing attacks before Boss"
			)
	await integration()
	var report = {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"scope":
		"planet rules and live scene/UI integration; injected combat fixtures, not human playthrough",
		"hashes": {}
	}
	for file_name in [
		"run_state.gd", "main.gd", "ui.gd", "world.gd", "catalog.gd", "paper_district.gd"
	]:
		report.hashes[file_name] = FileAccess.get_sha256("res://full_game/" + file_name)
	var file = FileAccess.open(
		(
			"user://planets-alignment-verification-headless.json"
			if DisplayServer.get_name() == "headless"
			else "user://planets-alignment-verification.json"
		),
		FileAccess.WRITE
	)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("PLANETS ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func integration() -> void:
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://planets_scene_test.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 827})
	game.ui_action("starter", {"index": 0})
	await process_frame
	check(
		game.run.data.panel == "" and game.run.data.slots.size() == 1,
		"live scene starts with a companion"
	)
	await capture("automatic-starter")
	game.set_paused(false)
	game.hud.close_page()
	await process_frame
	check(
		not game.hud.modal_open and game.run.data.slots.size() == 1, "starter action closes overlay"
	)
	check(game.world.paint_view.instances.keys().filter(func(id): return str(id).begins_with("node:")).size() == 28, "world renders all seven node districts")
	game.hud.open_page("objective")
	await process_frame
	check(game.hud._page == "objective" and game.paused, "map is reachable and pauses scene")
	await capture("map")
	game.hud.close_page()
	game.run.data.fragments = [{"id": 10000, "pos": game.run.data.player, "color": 0, "amount": 12}]
	game.run._tick_fragments()
	game.run.open_pending_upgrade()
	game.refresh_ui()
	await process_frame
	check(
		game.hud._page == "upgrades" and game.hud._xp.max_value == 18,
		"shared XP HUD and automatic three choice page integrate"
	)
	await capture("upgrade")
	var upgrade_id: String = game.run.data.upgrade_choices[0].id
	var level_before := int(game.run.data.upgrades.get(upgrade_id, 0))
	var upgrade_card: Button
	for button in game.hud._content.find_children("*", "Button", true, false):
		if button.get_meta("upgrade_id", "") == upgrade_id:
			upgrade_card = button
			break
	await tap(upgrade_card)
	check(game.hud._page != "confirm" and game.run.data.panel == "",
		"native touch completes the upgrade without a confirmation page")
	check(int(game.run.data.upgrades.get(upgrade_id, 0)) == level_before + 1,
		"native touch commits exactly one upgrade layer")
	await clear_live_planet(game)
	game.hud.open_page("objective")
	await process_frame
	check(find_button(game.hud._content, "前往下一颗星球") == null, "objective page cannot skip the portal")
	await tap(find_button(game.hud._content, "追踪传送门"))
	check(game.run.data.planet == 1 and game.hud.snapshot.guidance.get("kind") == "portal",
		"touch tracks the physical portal without changing maps")
	game.run.data.player = game.run.portal_snapshot().pos + Vector2.DOWN * 2.6
	game._restore_position()
	game.run.data.spawn_clock = 10000.0
	game.simulation_enabled = true
	for frame in 10:
		game._physics_process(0.1)
	game.simulation_enabled = false
	check(game.world.planet_portal != null and game.world.planet_portal.visible, "portal mesh is visible")
	check(game.world.planet_portal.ring.lit_count == 12, "portal reuses the 24-point ring for its countdown")
	await capture("portal-halfway")
	game.simulation_enabled = true
	for frame in 10:
		game._physics_process(0.1)
	game.simulation_enabled = false
	check(not game.world.planet_portal.visible and game.run.data.player == Vector2.ZERO,
		"transition hides the old portal and places the player at landing")
	check(
		game.run.data.planet == 2 and game.world.paint_view.instances.keys().filter(func(id): return str(id).begins_with("node:")).size() == 28,
		"live travel rebuilds seven districts"
	)
	game.run.data.slots = []
	for species in Run.SPECIES_POOL:
		game.run.data.slots.append(game.run.instance(species))
	game.run.commit()
	game.world.tick()
	game.refresh_ui()
	await process_frame
	var friends = game.world.actors.keys().filter(func(k): return str(k).begins_with("friend_"))
	check(friends.size() == 6, "six orbiting pet actors exist")
	for key in friends:
		check(
			absf(game.world.actors[key].position.distance_to(game.player.position) - 2.2) < 0.1,
			"pet is on orbit, not trailing queue"
		)
	game.run.data.color_fragments = [12, 12, 12, 12, 12, 12]
	game.refresh_ui()
	game.hud.open_page("evolve")
	await process_frame
	check(find_button(game.hud._content, "进化 ·") == null, "manual growth button removed")
	game.hud.close_page()
	game.run.progression.auto_grow()
	check(
		game.run.data.slots[0].stage == 2 and game.run.data.color_fragments[0] == 0,
		"automatic growth consumes matching fragments"
	)
	game.hud.close_page()
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		await process_frame
		game.refresh_ui()
		await process_frame
		check(
			game.hud._top_panel.get_global_rect().end.x <= game.hud.root.size.x + 1,
			"HUD fits width " + str(width)
		)
		check(
			game.hud.playfield_rect().size.y > 250,
			"playfield remains readable at width " + str(width)
		)
		await capture("planet-%d" % width)
	game.queue_free()
	await process_frame


func clear_live_planet(game) -> void:
	var run = game.run
	for index in [0, 1, 2, 6]:
		run.data.node = run.data.map_nodes[index]
		check(PaintFixture.open_node(run), "live route opens stele %d" % index)
		if index == 0:
			game._restore_position()
			game.world.tick()
			game.refresh_ui()
			check(game.hud._stele_count.text == "1/6" and run.data.planet_clears == 0,
				"first battle counts as lit without crediting restored stele")
			await capture("stele-guards")
		finish_encounter(run)
		settle(run)
	check(run.data.planet_clears == 3 and run.data.planet_won and not run.portal_snapshot().is_empty(),
		"three restored normal steles and a defeated Boss open the portal")
	game.world.tick()
	game.refresh_ui()


func find_button(node: Node, prefix: String) -> Button:
	if node is Button and node.text.begins_with(prefix):
		return node
	for child in node.get_children():
		var result = find_button(child, prefix)
		if result != null:
			return result
	return null


func tap(button: Button) -> void:
	check(button != null, "touch target exists")
	if button == null:
		return
	for i in 4:
		await process_frame
	var ancestor = button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	for i in 4:
		await process_frame
	for down in [true, false]:
		var event = InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var output = (
		ProjectSettings.globalize_path("res://../../_local/planet-revision").simplify_path()
	)
	check(DirAccess.make_dir_recursive_absolute(output) == OK, "create screenshot directory")
	check(
		root.get_texture().get_image().save_png(output + "/" + label + ".png") == OK,
		"capture " + label
	)
