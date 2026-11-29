extends SceneTree
const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh(seed_value: int = 1212) -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/auto_growth.json"
	run.new_run(seed_value)
	return run


func reload_run(run: RefCounted) -> RefCounted:
	check(run.save_game(), "save accepted")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load accepted")
	return loaded


func same_starter(before: Dictionary, after: Dictionary) -> bool:
	# JSON restores numbers as floats; compare persistent meaning instead of Variant types.
	for field in ["id", "stage", "join_order"]:
		if int(before[field]) != int(after[field]):
			return false
	for field in ["species", "used", "attack_delivery", "rostered", "behavior_override"]:
		if before[field] != after[field]:
			return false
	for field in ["attack_cooldown", "active_cooldown", "attack_started"]:
		if not is_equal_approx(float(before[field]), float(after[field])):
			return false
	if not Vector2(before.attack_direction).is_equal_approx(after.attack_direction):
		return false
	if not Vector2(before.facing).is_equal_approx(after.facing):
		return false
	return (before.ai.state == after.ai.state and int(before.ai.target) == int(after.ai.target)
		and Vector2(before.ai.pos).is_equal_approx(after.ai.pos)
		and is_equal_approx(float(before.ai.think), float(after.ai.think)))


func same_starters(before: Array, after: Array) -> bool:
	if before.size() != after.size():
		return false
	for index in before.size():
		if not same_starter(before[index], after[index]):
			return false
	return true


func starters() -> void:
	var run := fresh()
	check(run.data.slots.size() == 1 and run.data.panel == "", "new run immediately has one playable starter")
	check(run.data.starter_choices.is_empty(), "automatic starter has no pending choices")
	var starter: Dictionary = run.data.slots[0].duplicate(true)
	check(starter.species in ["fox", "ray"], "automatic starter uses only fox or ray")
	var same_seed := fresh()
	check(same_seed.data.slots[0].species == starter.species, "same seed selects the same automatic starter")
	var loaded := reload_run(run)
	check(same_starters([starter], loaded.data.slots) and loaded.data.panel == "", "load preserves starter identity without reroll or extra grant")
	check(loaded.data.starter_choices.is_empty(), "load keeps retired starter choices empty")
	for index in [-1, 0, 1, 3]:
		check(not loaded.choose_starter(index), "retired starter selection rejects index " + str(index))
	check(same_starters([starter], loaded.data.slots), "retired selection cannot add or replace the automatic starter")
	var time := float(loaded.data.elapsed)
	loaded.tick(0.1)
	check(loaded.data.elapsed > time, "automatic starter immediately allows simulation")
	var after_tick: Dictionary = loaded.data.slots[0].duplicate(true)
	loaded = reload_run(loaded)
	check(same_starters([after_tick], loaded.data.slots) and loaded.data.slots[0].id == starter.id
		and loaded.data.slots[0].species == starter.species, "repeated load preserves one starter instance")
	var seen: Dictionary = {}
	for seed_value in range(32):
		var sample := fresh(seed_value + 100)
		check(sample.data.slots.size() == 1 and sample.data.panel == ""
			and sample.data.starter_choices.is_empty(), "every seed starts with exactly one playable pet")
		var species: String = sample.data.slots[0].species
		check(species in ["fox", "ray"], "seeded starter pool excludes bird and squirrel")
		seen[species] = true
		var repeated := fresh(seed_value + 100)
		check(repeated.data.slots[0].species == species, "seeded starter draw is deterministic")
	check(seen.size() == 2, "both automatic starters are obtainable")


func legacy_starters() -> void:
	for keep_hero in [true, false]:
		var legacy := fresh()
		legacy.data.slots = []
		legacy.data.panel = "starter"
		legacy.data.starter_choices = ["bird", "squirrel", "fox"]
		legacy.data.selected_slot_id = 0
		if not keep_hero:
			legacy.data.erase("hero")
		legacy.checkpoint = legacy.data.duplicate(true)
		var probe := RandomNumberGenerator.new()
		probe.seed = int(legacy.data.get("rng_seed", legacy.data.seed))
		probe.state = int(legacy.data.rng)
		var expected: String = ["fox", "ray"][probe.randi_range(0, 1)]
		var payload: Dictionary = Run.SaveRepository.Codec.payload(
			legacy.data, legacy.checkpoint, legacy.profile, legacy.settings)
		check(legacy.valid_save(payload), "legacy pending starter payload remains valid")
		check(legacy.saves.write(payload), "write original pending starter fixture")
		var loaded := Run.new()
		loaded.save_path = legacy.save_path
		check(loaded.load_game(), "load legacy starter with hero " + str(keep_hero))
		for state in [loaded.data, loaded.checkpoint]:
			check(state.slots.size() == 1 and state.slots[0].species == expected,
				"legacy run and checkpoint draw only once from restored RNG and two-species pool")
			check(state.panel == "" and state.starter_choices.is_empty(), "legacy starter page is retired")
			check(int(state.rng) == probe.state, "legacy migration advances saved RNG exactly once")
		check(loaded.rng.state == probe.state, "published RNG resumes after legacy starter draw")
		var roster: Array = loaded.data.slots.duplicate(true)
		var checkpoint_roster: Array = loaded.checkpoint.slots.duplicate(true)
		check(loaded.load_game() and same_starters(roster, loaded.data.slots)
			and same_starters(checkpoint_roster, loaded.checkpoint.slots), "same legacy file reload neither rerolls nor duplicates starters")
		loaded = reload_run(loaded)
		check(same_starters(roster, loaded.data.slots) and same_starters(checkpoint_roster, loaded.checkpoint.slots),
			"saved migration preserves starter identity in run and checkpoint")
		check(loaded.rng.state == probe.state, "saved migration does not consume another starter draw")
	var existing := fresh()
	var before: Array = existing.data.slots.duplicate(true)
	var before_rng := int(existing.data.rng)
	existing.data.starter_choices = ["bird", "squirrel", "fox"]
	var preserved := reload_run(existing)
	check(same_starters(before, preserved.data.slots) and preserved.data.panel == ""
		and preserved.data.starter_choices.is_empty(), "legacy choice residue preserves an existing team without extra pet")
	check(preserved.rng.state == before_rng, "existing team migration consumes no starter randomness")


func growth() -> void:
	var run := fresh()
	run.choose_starter(0)
	run.data.slots = []
	var first: Dictionary = run.instance("fox")
	var second: Dictionary = run.instance("fox")
	run.characters.join(first)
	run.characters.join(second)
	first.used = true
	first.attack_cooldown = 1.75
	first.active_cooldown = 2.75
	first.facing = Vector2(0.6, 0.8)
	run.reorder(second.id, -1)
	run.data.fragments = [{"id": run.characters.allocate_id(), "pos": run.data.player, "color": 0, "amount": 12}]
	run._tick_fragments()
	check(first.stage == 2 and second.stage == 1, "earlier admission grows despite roster reorder")
	check(run.data.color_fragments[0] == 0 and run.data.level == 2 and run.data.pending_levels == 1, "pickup grants XP and growth spends materials only")
	check(first.used and first.attack_cooldown == 1.75 and first.active_cooldown == 2.75
		and Vector2(first.facing).is_equal_approx(Vector2(0.6, 0.8)),
		"growth preserves legacy metadata, both cooldowns and persistent facing")
	check(run.data.fragment_received[0] == 12, "pickup feedback survives same-frame material spending")
	check(first.growth_from == 1 and first.growth_started == run.data.elapsed, "growth feedback records transition")
	var loaded := reload_run(run)
	loaded.progression.auto_grow()
	check(loaded.find_slot(first.id).stage == 2 and loaded.data.color_fragments[0] == 0, "load cannot charge growth twice")
	run.data.color_fragments[0] = 72
	run.progression.auto_grow()
	check(first.stage == 3 and second.stage == 3 and run.data.color_fragments[0] == 12,
		"earliest reaches three before the next pet and surplus fragments are kept")
	check(first.growth_from == 2 and first.growth_started == run.data.elapsed, "batch feedback identifies full transition")
	run.data.color_fragments[0] = 36
	run.progression.auto_grow()
	check(first.stage == 3 and second.stage == 3 and run.data.color_fragments[0] == 36,
		"the retired fourth stage cannot consume a full old-stage payment")
	run.data.color_fragments[1] = 100
	run.progression.auto_grow()
	check(second.stage == 3 and run.data.color_fragments[1] == 100, "wrong-color stock cannot fund growth")
	check(not run.evolve(second.id), "retired manual action cannot bypass automatic priority")
	var state: Dictionary = run.data.duplicate(true)
	for slot in state.slots:
		slot.erase("join_order")
	state.erase("join_sequence")
	var payload: Dictionary = Run.SaveRepository.Codec.payload(state, {}, run.profile, run.settings)
	check(run.valid_save(payload), "legacy orderless save remains valid")
	Run.SaveMigration.prepare(payload)
	check(payload.run.slots[0].join_order > payload.run.slots[1].join_order, "legacy order fallback uses stable IDs instead of current roster order")
	payload.run.slots[0].join_order = payload.run.slots[1].join_order
	check(not run.valid_save(payload), "duplicate admission order rejected")


func rewards() -> void:
	var run := fresh(1501)
	run.choose_starter(0)
	check(Fixture.open_node(run), "real node activates")
	var choices: Array = run.data.node.reward_choices.duplicate()
	check(choices.size() == 3, "node locks three candidates before battle")
	var loaded := reload_run(run)
	check(loaded.data.node.reward_choices == choices, "battle load preserves candidate draw")
	# Use real encounter death/clear logic with injected lethal damage.
	loaded.data.battle_time += 30
	for wave in loaded.data.waves:
		wave.warn = 0
	loaded._tick_waves(0.1)
	loaded._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	for enemy in loaded.data.enemies.duplicate():
		if enemy.get("encounter", false):
			loaded.damage_enemy(enemy, enemy.hp, 0)
	loaded.complete_node()
	Fixture.finish_restoration(loaded)
	check(loaded.data.panel == "pet_reward" and loaded.data.reward_choices == choices, "cleared node opens locked pet choice")
	loaded = reload_run(loaded)
	var token := int(loaded.data.decision_id)
	check(loaded.choose_reward(-1, token), "pet reward skip succeeds")
	check(not loaded.choose_reward(0, token) and loaded.data.slots.size() == 1, "skipped pet cannot be claimed later")
	check(loaded.data.node.reward_claimed and loaded.data.panel == "upgrades", "skip releases earned guard-drop XP")
	check(loaded.skip_upgrade(int(loaded.data.decision_id)) and loaded.data.panel == "", "resolve earned XP")
	loaded = reload_run(loaded)
	check(loaded.data.reward_choices.is_empty() and loaded.data.node.reward_claimed, "skip persists across load")
	loaded.data.node.reward_claimed = false
	loaded.data.partner = {"species": "fox", "pos": loaded.data.player, "age": 1.0}
	var previous_stage := int(loaded.data.slots[0].stage)
	var color := int(Run.C.SPECIES[loaded.data.slots[0].species].color)
	loaded.data.color_fragments[color] = Run.EVOLUTION_COST[previous_stage - 1]
	loaded.progression.auto_grow()
	check(loaded.data.slots[0].stage == previous_stage, "legacy ground partner defers pet growth")
	loaded.claim_partner()
	check(loaded.data.reward_choices == ["fox"] and loaded.data.panel == "pet_reward", "legacy partner keeps species and allows skip")
	check(loaded.choose_reward(-1, int(loaded.data.decision_id)), "legacy partner skip succeeds")
	check(loaded.data.slots[0].stage == previous_stage + 1, "legacy partner skip releases pet growth")
	while loaded.data.slots.size() < 7:
		loaded.characters.join(loaded.instance("fox"))
	loaded.data.reward_choices = ["fox", "bird", "ray"]
	loaded.data.panel = "pet_reward"
	loaded.data.decision_id += 1
	check(loaded.choose_reward(0, int(loaded.data.decision_id)), "large roster accepts pet selection directly")
	loaded = reload_run(loaded)
	check(loaded.data.slots.size() == 8 and loaded.data.pending_reward.is_empty(), "direct admission persists without replacement")
	for mode in ["discard", "join"]:
		loaded.data.pending_reward = loaded.instance("fox")
		loaded.data.panel = "reward"
		loaded = reload_run(loaded)
		var reward_id := int(loaded.data.pending_reward.id)
		var before: Array = loaded.data.slots.duplicate(true)
		var target := int(before[0].id)
		check(not loaded.reward("replace", target, reward_id), "retired replacement cannot delete a teammate")
		check(not loaded.reward("convert", -1, reward_id), "legacy reward cannot convert")
		check(not loaded.can_harmonize(), "pending legacy reward blocks harmonize")
		check(loaded.reward(mode, target, reward_id), "legacy reward " + mode)
		check(not loaded.reward(mode, target, reward_id), "legacy reward consumed only once")
		check(loaded.find_slot(target) == before[0], "existing teammate is preserved")
		var expected := before.size() + (1 if mode == "join" else 0)
		check(loaded.data.panel == "" and loaded.data.slots.size() == expected, "legacy reward resolution resumes play")


func upgrades() -> void:
	var run := fresh()
	run.choose_starter(0)
	run.data.pending_levels = 2
	run.data.planet_won = true
	run.open_pending_upgrade()
	var first := int(run.data.decision_id)
	var loaded := reload_run(run)
	for i in run.data.upgrade_choices.size():
		var before: Dictionary = run.data.upgrade_choices[i]
		var after: Dictionary = loaded.data.upgrade_choices[i]
		check(after.id == before.id and after.name == before.name and after.description == before.description
			and after.tag == before.tag and int(after.max) == int(before.max), "upgrade candidate persists")
	check(loaded.skip_upgrade(first), "first queued upgrade can skip")
	check(loaded.data.panel == "upgrades" and loaded.data.pending_levels == 0, "skip advances to next queued reward")
	check(not loaded.skip_upgrade(first) and not loaded.upgrade(0, first), "stale click cannot consume next reward")
	check(loaded.skip_upgrade(int(loaded.data.decision_id)), "second queued upgrade can skip")
	check(loaded.data.panel == "" and loaded.data.upgrades.is_empty() and not loaded.data.slot_chosen, "skips grant nothing and preserve expansion eligibility")
	loaded = reload_run(loaded)
	check(loaded.data.upgrade_choices.is_empty() and loaded.data.pending_levels == 0, "skipped upgrades cannot return after load")


func execute() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	starters()
	legacy_starters()
	growth()
	rewards()
	upgrades()
	await scene()
	var report := {"checks": checks, "failures": failures, "passed": failures.is_empty(),
		"scope": "automatic two-species starter, growth, node and upgrade rewards, save recovery, injected touch; not natural playthrough"}
	var suffix := "headless" if DisplayServer.get_name() == "headless" else "gpu"
	var folder := ProjectSettings.globalize_path("res://../../_local/auto-growth")
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder.path_join(suffix + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("AUTO GROWTH ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func scene() -> void:
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/auto_growth_scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		for previous_page in ["pause", "confirm"]:
			game.hud.open_page("pause")
			if previous_page == "confirm":
				game.hud._confirm("开始新局", "替换当前进度", "new_run", {"seed": 1212}, "pause")
			check(game.paused and game.hud.modal_open and game.hud._page == previous_page,
				"fixture opens prior " + previous_page + " page at " + str(width))
			game.ui_action("new_run", {"seed": 1212})
			# Check synchronously, before unrelated desktop focus events can pause the window.
			check(not game.paused and not game.menu_visible and not game.hud.modal_open
				and not game.hud._modal.visible and game.hud._page == "",
				"new run clears prior " + previous_page + " modal and pause state")
			check(game.run.data.slots.size() == 1 and game.run.data.panel == ""
				and game.run.data.slots[0].species in ["fox", "ray"],
				"new run from " + previous_page + " immediately has one playable starter")
		await process_frame
		if game.hud._focus_lost:
			# A GPU fixture may lose real application focus; resume only after reset assertions.
			game.hud._resume()
		check(not game.paused and not game.hud.modal_open and not game.hud._modal.visible,
			"automatic starter capture has no modal or pause overlay")
		check(game.hud._page != "starter" and game.run.data.panel == "", "no starter page at " + str(width))
		check(game.run.data.slots.size() == 1 and game.run.data.slots[0].species in ["fox", "ray"],
			"scene immediately grants one fox or ray")
		check(find_button(game.hud._content, "选择 ") == null, "no obsolete starter choice buttons")
		await capture("automatic-starter-" + str(width))
		game.run.data.reward_choices = ["fox", "bird", "ray"]
		game.run.data.panel = "pet_reward"
		game.run.data.decision_id += 1
		game.refresh_ui()
		await tap(find_button(game.hud._content, "跳过本次奖励"))
		check(game.run.data.panel == "", "touch skips pet reward")
		game.run.data.pending_levels = 2
		game.run.open_pending_upgrade()
		game.refresh_ui()
		await capture("upgrade-" + str(width))
		await tap(find_button(game.hud._content, "跳过本次强化"))
		check(game.run.data.panel == "upgrades", "first touch skip reaches second decision")
		await tap(find_button(game.hud._content, "跳过本次强化"))
		check(game.run.data.panel == "", "touch skip resolves queued upgrades")
		while game.run.data.slots.size() < 3:
			game.run.characters.join(game.run.instance("fox"))
		game.run.data.pending_reward = game.run.instance("fox")
		game.run.data.panel = "reward"
		game.refresh_ui()
		check(find_button(game.hud._content, "先整理阵容") == null, "full reward offers no harmonize detour")
		await capture("full-roster-" + str(width))
		await tap(find_button(game.hud._content, "放弃本次奖励"))
		check(game.hud._page != "confirm", "discard resolves without a second confirmation")
		check(game.run.data.panel == "" and game.run.data.slots.size() == 3, "touch discards without changing roster")
		game.run.data.color_fragments = [72, 72, 72, 72, 72, 72]
		game.run.progression.auto_grow()
		game.hud._resume()
		game.world.tick()
		game.refresh_ui()
		await process_frame
		var slot: Dictionary = game.run.data.slots[0]
		var actor = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]]
		check(actor.has_node("Growth") and actor.get_node("Growth").visible, "growth badge visible")
		await capture("growth-" + str(width))
		game.run.settings.reduce_flash = true
		game.world.tick()
		check(actor.get_node("Growth/Badge").scale == Vector3.ONE, "reduce flash disables pulse")
		var clock := float(game.run.data.elapsed)
		game.set_paused(true)
		game.run.advance(0.1, game.paused)
		check(game.run.data.elapsed == clock, "paused feedback clock stays frozen")
		game.run.data.elapsed += 1.3
		game.world.tick()
		check(not actor.get_node("Growth").visible, "growth feedback expires")
	game.queue_free()
	await process_frame


func find_button(node: Node, prefix: String) -> Button:
	if node == null:
		return null
	if node is Button and str(node.get_meta("choice_title", node.text)).begins_with(prefix):
		return node
	for child in node.get_children():
		var result := find_button(child, prefix)
		if result != null:
			return result
	return null


func tap(button: Button) -> void:
	check(button != null, "touch target exists")
	if button == null:
		return
	for i in 4:
		await process_frame
	var ancestor := button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	for i in 4:
		await process_frame
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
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
	var output := ProjectSettings.globalize_path("res://../../_local/auto-growth")
	DirAccess.make_dir_recursive_absolute(output)
	check(
		root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK,
		"capture " + label
	)
