extends SceneTree
## Isolated roster, legacy v3 reward and stale upgrade transaction regression.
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


func fresh(label: String) -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/roster_unlimited_" + label + ".json"
	run.new_run(1717)
	return run


func reload_run(run: RefCounted) -> RefCounted:
	check(run.save_game(), "unlimited roster save accepted")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "unlimited roster load accepted")
	return loaded


func identity(roster: Array) -> Array:
	var result: Array = []
	for actor in roster:
		result.append([int(actor.id), actor.species, int(actor.stage), int(actor.join_order),
			float(actor.attack_cooldown), float(actor.active_cooldown), actor.facing])
	return result


func choose_one(run: RefCounted, species: String) -> bool:
	run.data.panel = "pet_reward"
	run.data.phase = "reward"
	run.data.node.reward_claimed = false
	run.data.reward_choices = [species]
	run.data.decision_id += 1
	var decision := int(run.data.decision_id)
	var before: int = run.data.slots.size()
	if not run.choose_reward(0, decision):
		return false
	return (run.data.slots.size() == before + 1 and run.data.pending_reward.is_empty()
		and run.data.panel == "" and not run.choose_reward(0, decision))


func admission_and_roundtrip() -> void:
	var run := fresh("admission")
	check(run.data.capacity == 0, "new run has no gameplay capacity")
	# Cross both old thresholds repeatedly, retaining all admitted instances.
	var original: Dictionary = run.data.slots[0].duplicate(true)
	for i in 24:
		check(choose_one(run, "fox"), "reward directly joins companion %d" % (i + 2))
	check(run.data.slots.size() == 25, "roster grows beyond both old limits")
	check(run.find_slot(int(original.id)).species == original.species,
		"direct admission never replaces original companion")
	var orders: Array = []
	for actor in run.data.slots:
		orders.append(int(actor.join_order))
		actor.attack_cooldown = 0.375
		actor.active_cooldown = 3.25
		actor.facing = Vector2.LEFT
	check(orders == range(1, 26), "admissions retain unique monotonic order")
	var selected := int(run.data.slots.back().id)
	check(run.select_starling(selected), "large roster selection accepted")
	check(run.characters.reorder(selected, -1), "large roster reorder accepted")
	var before := identity(run.data.slots)
	run.checkpoint = run.data.duplicate(true)
	run = reload_run(run)
	check(identity(run.data.slots) == before and identity(run.checkpoint.slots) == before,
		"run and checkpoint roundtrip all identities, order, facing and cooldowns")
	check(int(run.data.selected_slot_id) == selected, "large roster selected ID persists")
	check(Fixture.open_node(run), "large roster enters actual encounter")
	var choices: Array = run.data.node.reward_choices.duplicate()
	check(choices.size() == 3, "encounter locks three candidates with large roster")
	run.checkpoint = run.data.duplicate(true)
	run = reload_run(run)
	check(run.checkpoint.slots.size() == 25 and run.data.node.reward_choices == choices,
		"battle and checkpoint preserve roster and reward draw")
	run.data.battle_time += 30
	for wave in run.data.waves:
		wave.warn = 0
	run._tick_waves(0.1)
	run._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	for enemy in run.data.enemies.duplicate():
		if enemy.get("encounter", false):
			run.damage_enemy(enemy, enemy.hp, 0)
	run.complete_node()
	check(run.data.phase == "restoring" and run.data.panel == "",
		"encounter clear with a large roster waits for restoration")
	Fixture.finish_restoration(run)
	check(run.data.panel == "pet_reward", "restoration opens the locked encounter reward")
	var decision := int(run.data.decision_id)
	check(run.choose_reward(0, decision) and run.data.slots.size() == 26,
		"actual encounter reward joins beyond six")
	check(not run.choose_reward(0, decision), "actual encounter reward consumed once")
	check(run.data.panel == "upgrades" and run.skip_upgrade(int(run.data.decision_id)),
		"resolve XP earned by collecting guard and stele drops")
	run.data.planet_won = true
	check(not run.departure_offer().unused_slot, "departure has no unused slot penalty")
	var count: int = run.data.slots.size()
	var planet := int(run.data.planet)
	check(Fixture.enter_portal(run) and run.data.slots.size() == count,
		"next planet retains unlimited roster")
	check(not run.next_planet(planet), "stale departure cannot advance again")
	run = reload_run(run)
	check(run.data.slots.size() == count, "next planet large roster remains saveable")


func legacy_rewards() -> void:
	for capacity in [3, 6]:
		var run := fresh("legacy_%d" % capacity)
		while run.data.slots.size() < capacity:
			run.characters.join(run.instance("fox"))
		run.data.capacity = capacity
		var pending: Dictionary = run.instance("fox")
		pending.stage = 2
		pending.attack_cooldown = 0.75
		pending.active_cooldown = 6.25
		pending.facing = Vector2.RIGHT
		run.data.pending_reward = pending
		run.data.panel = "reward"
		run.data.phase = "reward"
		run.data.node.reward_claimed = true
		run.checkpoint = run.data.duplicate(true)
		var payload: Dictionary = Run.SaveRepository.Codec.payload(
			run.data, run.checkpoint, run.profile, run.settings)
		check(run.valid_save(payload), "legacy full reward fixture valid")
		check(run.saves.write(payload), "legacy full reward fixture written")
		var original_rng: String = str(run.data.rng)
		var loaded := Run.new()
		loaded.save_path = run.save_path
		check(loaded.load_game(), "legacy full reward loads")
		var before := identity(loaded.data.slots)
		var id := int(loaded.data.pending_reward.id)
		check(loaded.data.capacity == 0 and loaded.checkpoint.capacity == 0,
			"run and checkpoint legacy capacity normalized")
		check(str(loaded.data.rng) == original_rng and loaded.data.pending_reward.species == "fox",
			"legacy reward load does not reroll or consume random stream")
		check(int(loaded.checkpoint.pending_reward.id) == id,
			"checkpoint keeps the same already-created pending instance")
		check(not loaded.reward("replace", int(loaded.data.slots[0].id), id),
			"stale replacement rejected without deleting companion")
		check(identity(loaded.data.slots) == before and int(loaded.data.pending_reward.id) == id,
			"replacement rejection keeps roster and pending reward")
		check(not loaded.reward("join", -1, id + 1), "wrong reward ID rejected")
		check(loaded.reward("join", -1, id), "legacy full reward joins without replacement")
		var actor: Dictionary = loaded.find_slot(id)
		check(loaded.data.slots.size() == capacity + 1 and int(actor.stage) == 2
			and is_equal_approx(float(actor.attack_cooldown), 0.75)
			and is_equal_approx(float(actor.active_cooldown), 6.25)
			and actor.facing == Vector2.RIGHT, "joined legacy instance preserves identity and state")
		check(not loaded.reward("join", -1, id), "legacy reward cannot be joined twice")
		var repeated := Run.new()
		repeated.save_path = run.save_path
		check(repeated.load_game() and int(repeated.data.pending_reward.id) == id
			and identity(repeated.data.slots) == before, "same old file loads deterministically")
		loaded = reload_run(loaded)
		check(loaded.data.pending_reward.is_empty() and loaded.data.slots.size() == capacity + 1,
			"joined legacy reward persists on normalized save")


func legacy_slot_cards() -> void:
	for mixed in [false, true]:
		var run := fresh("slot_%s" % str(mixed))
		run.data.panel = "upgrades"
		run.data.decision_id = 9
		run.data.pending_levels = 2
		run.data.upgrade_origin = "xp"
		run.data.upgrade_choices = [{"id": "slot", "name": "旧槽位", "description": "", "tag": ""}]
		if mixed:
			run.data.upgrade_choices.append(Run.C.upgrade_entry("power"))
		run.checkpoint = run.data.duplicate(true)
		run = reload_run(run)
		var pending: int = 2 if mixed else 3
		check(run.data.pending_levels == pending and run.checkpoint.pending_levels == pending,
			"retired slot recovers only an otherwise empty current decision")
		check(run.data.decision_id == 10 and run.checkpoint.decision_id == 10,
			"retired card removal invalidates old choice indices")
		check(not run.upgrade(0, 9), "pre-migration upgrade event cannot consume shifted card")
		if mixed:
			check(run.data.panel == "upgrades" and run.data.upgrade_choices.size() == 1
				and run.data.upgrade_choices[0].id == "power", "mixed old decision keeps valid card")
		else:
			check(run.data.panel == "", "all-retired decision queued for normal reopening")
		run = reload_run(run)
		check(run.data.pending_levels == pending and run.data.decision_id == 10,
			"retired-card migration is idempotent")


func geometry_version_guards() -> void:
	var run := fresh("geometry_guard")
	for version in [1, 1.0, 2, 2.0]:
		run.data.paint.surface_geometry = version
		check(Run.PaintSave.valid(run.data), "exact numeric geometry version accepted: " + str(version))
	for version in [0, 3, 2.5, "2", true, INF, NAN]:
		run.data.paint.surface_geometry = version
		check(not Run.PaintSave.valid(run.data), "invalid geometry version rejected: " + str(version))


func upgrade_consumption() -> void:
	for id in ["slot", "life", "reach", "haste", "heal", "fan_angle"]:
		var run := fresh("invalid_" + id)
		# A ring-only roster makes bucket upgrades inapplicable.
		if id == "fan_angle":
			for species in Run.C.SPECIES:
				if Run.C.SPECIES[species].brush == "ring":
					run.data.slots = []
					run.characters.join(run.instance(species))
					break
		if id == "haste":
			run.data.upgrades[id] = int(Run.C.upgrade_entry(id).max)
		run.data.pending_levels = 2
		run.data.panel = "upgrades"
		run.data.upgrade_choices = [{"id": id, "name": "旧卡", "description": "", "tag": ""}]
		var decision := int(run.data.decision_id)
		var before: Dictionary = run.data.upgrades.duplicate(true)
		check(not run.upgrade(0, decision), "invalid current upgrade rejected: " + id)
		check(run.data.pending_levels == 2 and run.data.upgrades == before
			and int(run.data.decision_id) == decision + 1, "invalid upgrade refresh costs no queued level: " + id)
		check(not run.upgrade(0, decision) and not run.skip_upgrade(decision),
			"stale upgrade and skip cannot consume refreshed decision: " + id)
		check(run.data.upgrade_choices.all(func(card: Dictionary) -> bool:
			return card.id not in Run.C.RETIRED_UPGRADES), "refreshed candidates contain no retired card")
	var run := fresh("valid")
	run.data.panel = "upgrades"
	# Old snapshots cannot override today's numerical cap or applicability.
	run.data.upgrade_choices = [{"id": "power", "max": 0, "tag": "unsupported"}]
	var decision := int(run.data.decision_id)
	check(run.upgrade(0, decision) and int(run.data.upgrades.power) == 1,
		"valid upgrade consumes current Catalog entry, not stale metadata")
	check(not run.upgrade(0, decision), "valid upgrade cannot be issued twice")
	for i in 10:
		run.data.planet_won = true
		run.make_upgrades()
		check(run.data.upgrade_choices.size() == 3 and run.data.upgrade_choices.all(
			func(card: Dictionary) -> bool: return card.id != "slot"),
			"Boss and experience pool never inject slot card")


func execute() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	admission_and_roundtrip()
	legacy_rewards()
	legacy_slot_cards()
	upgrade_consumption()
	geometry_version_guards()
	print("roster_unlimited checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
