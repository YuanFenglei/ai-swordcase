extends SceneTree
## Boundary regression, using real save/load and settlement transactions.
## Movement is positioned by the fixture; lethal damage is injected after entry protection.
const Run = preload("res://full_game/run_state.gd")
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
const SAVE_PATH := "user://tests/resume_flow_regression.json"
var run: RefCounted
var checks := 0
var reloads := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func restore(label: String) -> void:
	var before: Dictionary = run.data.duplicate(true)
	check(run.save_game(), label + ": save")
	var loaded := Run.new()
	loaded.save_path = SAVE_PATH
	check(loaded.load_game(), label + ": load")
	for key in ["phase", "panel", "step", "planet", "planet_clears", "planet_won", "capacity", "level", "xp", "next_id"]:
		check(loaded.data[key] == before[key], label + ": preserve " + key)
	check(typeof(loaded.data.next_id) == TYPE_INT, label + ": integer allocator")
	for key in ["enemies", "waves", "fragments", "slots", "upgrade_choices"]:
		check(loaded.data[key].size() == before[key].size(), label + ": preserve " + key)
	run = loaded
	reloads += 1


func settle_upgrades() -> void:
	run.open_pending_upgrade()
	var attempts := 0
	while run.data.panel == "upgrades" and attempts < 30:
		attempts += 1
		restore("pending upgrade")
		var elapsed: float = run.data.elapsed
		run.tick(0.1)
		check(run.data.elapsed == elapsed, "upgrade freezes simulation after load")
		check(not run.data.upgrade_choices.is_empty(), "upgrade has selectable choices")
		check(run.upgrade(0), "select loaded upgrade")
	check(run.data.panel != "upgrades", "all queued upgrades resolve")


func collect_drops() -> void:
	var amount := 0
	for drop in run.data.fragments:
		amount += int(drop.amount)
	var before: Array = run.data.color_fragments.duplicate()
	var stages: Dictionary = {}
	for slot in run.data.slots:
		stages[int(slot.id)] = int(slot.stage)
	var earned := [0, 0, 0, 0, 0, 0]
	for drop in run.data.fragments:
		earned[int(drop.color)] += int(drop.amount)
	for drop in run.data.fragments.duplicate():
		run.data.player = drop.pos
		run._tick_fragments()
	var spent := [0, 0, 0, 0, 0, 0]
	for slot in run.data.slots:
		for stage in range(stages[int(slot.id)], int(slot.stage)):
			spent[int(Run.C.SPECIES[slot.species].color)] += int(Run.EVOLUTION_COST[stage - 1])
	check(run.data.fragments.is_empty(), "drops removed exactly once")
	for color in 6:
		check(int(run.data.color_fragments[color]) + spent[color] == int(before[color]) + earned[color],
			"color inventory plus automatic growth cost equals pickup total")
	run._tick_fragments()
	check(run.data.fragments.is_empty(), "repeat pickup does not regenerate drops")
	settle_upgrades()


func encounter(index: int) -> void:
	var starting_ids: Array = run.data.slots.map(func(pet): return int(pet.id))
	run.data.player = run.data.map_nodes[index].pos
	run.focus_node()
	check(run.data.node.id == run.data.map_nodes[index].id, "focus requested available node")
	restore("nearby node before activation")
	run.data.player = run.data.node.pos + Vector2(0, -2.8)
	for frame in 10:
		run.tick_node_activation(0.1)
	restore("halfway automatic opening")
	check(run.data.phase == "explore", "saved partial countdown remains exploring")
	for frame in 10:
		run.tick_node_activation(0.1)
	check(run.data.phase == "battle", "saved countdown automatically starts encounter")
	restore("activated encounter")
	check(run.data.phase == "battle", "activated node remains in battle after load")
	var boss: bool = index == 6
	if boss:
		check(run.data.enemies.filter(func(e): return e.boss).size() == 1, "one resident Boss after activation and reload")
		check(run.data.enemies.any(func(e): return e.boss and e.encounter and not e.dormant), "Boss remains awake after reload")
	for i in 150:
		run.data.battle_time += 0.1
		run._tick_waves(0.1)
	run._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	restore("spawned encounter")
	var guards: Array = run.data.enemies.filter(func(e): return e.get("encounter", false))
	check(guards.size() == (1 if boss else 6), "all encounter enemies exist")
	run.complete_node()
	check(not run.data.node.cleared, "living guards prevent completion")
	for enemy in guards:
		run.damage_enemy(enemy, float(enemy.hp), int(run.data.node.locked.color))
	var drops: int = run.data.fragments.size()
	for enemy in guards:
		run.damage_enemy(enemy, 9999, 0)
	check(run.data.fragments.size() == drops, "duplicate death does not duplicate drops")
	restore("dead enemies before settlement")
	run.complete_node()
	check(run.data.node.cleared, "settlement clears node after load")
	drops = run.data.fragments.size()
	var step: int = int(run.data.step)
	run.complete_node()
	check(run.data.fragments.size() == drops and run.data.step == step, "settlement is idempotent")
	restore("node settled during restoration")
	check(run.data.phase == "restoring", "settled node resumes restoration before reward")
	for frame in 20:
		if run.data.phase == "restoring":
			run.advance(0.1)
	restore("restoration finished")
	if not boss:
		check(run.data.reward_choices.size() == 3, "partner choices survive load")
		var token: int = int(run.data.decision_id)
		check(run.choose_reward(0, token), "loaded reward joins directly")
		var slots: int = run.data.slots.size()
		check(slots == starting_ids.size() + 1, "loaded reward adds exactly one partner")
		check(not run.choose_reward(0, token), "stale reward choice rejected")
		check(run.data.slots.size() == slots, "partner cannot be claimed twice")
		check(run.data.pending_reward.is_empty(), "loaded reward requires no second decision")
		check(run.data.phase == "explore", "partner reward returns to exploration")
	else:
		check(run.data.planet_won and run.data.phase == "explore", "Boss victory opens continued exploration")
	collect_drops()
	restore("drops and rewards consumed")
	run.progression.auto_grow()
	for slot in run.data.slots:
		check(not run.evolution_offer(int(slot.id)).available, "automatic growth settles all affordable stages")
		check(not run.evolve(int(slot.id)), "manual evolution request retired")
	restore("automatic evolution")
	var ids: Array = run.data.slots.map(func(pet): return int(pet.id))
	check(run.data.capacity == 0 and ids.slice(0, starting_ids.size()) == starting_ids,
		"unlimited roster retains existing instance identities and order after reload")


func journey(seed_value: int) -> void:
	run = Run.new()
	run.save_path = SAVE_PATH
	run.new_run(seed_value)
	run.choose_starter(0)
	var boss_type: String = run.data.boss_type
	for index in 3:
		encounter(index)
		check(run.available_node(run.data.map_nodes[6]) == (index == 2), "Boss gate opens after exactly three clears")
	encounter(6)
	check(run.departure_offer().available, "settled Boss victory allows departure")
	var old_planet: int = int(run.data.planet)
	var old_team: Array = run.data.slots.map(func(pet): return int(pet.id))
	check(PaintFixture.enter_portal(run), "depart to next planet through the portal")
	check(not run.next_planet(old_planet), "duplicate departure rejected")
	check(run.data.capacity == 0 and run.data.slots.map(func(pet): return int(pet.id)) == old_team, "travel retains the entire ordered team")
	check(run.data.planet_clears == 0 and not run.data.planet_won, "new planet resets progression")
	check(run.data.enemies.size() == 1 and run.data.enemies[0].dormant, "new planet has one dormant Boss")
	restore("next planet")
	encounter(0)
	run.finish("主动结束")
	restore("summary")
	var elapsed: float = run.data.elapsed
	run.tick(0.1)
	check(run.data.elapsed == elapsed and run.data.phase == "summary", "finished run stays stopped after load")
	print("RESUME_JOURNEY boss=", boss_type, " seed=", seed_value, " planet=", run.data.planet)


func combat_continuity() -> void:
	run = Run.new()
	run.save_path = SAVE_PATH
	run.new_run(851)
	run.choose_starter(0)
	# Isolate continued combat from survival balance; do not inject damage or kills.
	run.data.slots = []
	run.data.health = 1000.0
	run.data.max_health = 1000.0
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
			check(run.upgrade(0), "combat resolves earned upgrade")
		maximum = maxi(maximum, Run.Encounters.occupied(run.data))
		if i % 600 == 599:
			restore("continuing combat " + str(i))
	check(run.data.elapsed > 179.0, "loaded combat continues for 180 simulated seconds")
	check(run.data.kills > 0, "real automatic attacks produce kills across reloads")
	check(maximum <= Run.Enemies.BUDGET, "continued spawns respect population budget")
	print("RESUME_COMBAT elapsed=", run.data.elapsed, " kills=", run.data.kills, " max_budget=", maximum)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	var seeds: Dictionary = {}
	for seed_value in range(1500, 1530):
		var candidate := Run.new()
		candidate.new_run(seed_value)
		if not seeds.has(candidate.data.boss_type):
			seeds[candidate.data.boss_type] = seed_value
	check(seeds.size() == 3, "cover all three resident Boss archetypes")
	for seed_value in seeds.values():
		journey(int(seed_value))
	combat_continuity()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(SAVE_PATH + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + suffix))
	print("RESUME_FLOW checks=", checks, " reloads=", reloads, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
