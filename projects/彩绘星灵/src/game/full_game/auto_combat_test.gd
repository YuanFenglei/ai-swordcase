extends SceneTree
## Fixed reach, target-free painting and independently saved automatic-skill clocks.
const Run = preload("res://full_game/game_world.gd")
const C = preload("res://full_game/catalog.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh(species: String = "fox") -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/automatic-combat.json"
	run.new_run(111052)
	run.data.slots = [run.instance(species)]
	run.data.enemies = []
	run.data.waves = []
	run.data.node.obstacles = []
	run.data.spawn_clock = 10000.0
	run.attack_visible = func(_point): return true
	run.pet_ai.tick(0)
	run.data.slots[0].ai.pos = Vector2.ZERO
	run.data.slots[0].facing = Vector2.RIGHT
	return run


func add_enemy(run: RefCounted, point: Vector2) -> Dictionary:
	var enemy: Dictionary = run.characters.create_enemy({"archetype": "scraper", "pos": point,
		"health": 1000.0, "boss": false, "elite": false, "encounter": false})
	enemy.grace = 0.0
	enemy.entering = false
	enemy.ai_state = "approach"
	return enemy


func skills(run: RefCounted) -> Array:
	return run.data.effects.filter(func(effect): return effect.get("kind", "") == "brush" and effect.active)


func fixed_range() -> void:
	for species in C.SPECIES:
		var run := fresh(species)
		var slot: Dictionary = run.data.slots[0]
		for stage in range(1, C.STAGE_POWER.size() + 1):
			slot.stage = stage
			for multiplier in [0.5, 1.5]:
				slot.behavior_override = {"attack_range_multiplier": multiplier}
				run.data.upgrades.reach = 2
				check(is_equal_approx(run.attack_range(slot), C.ATTACK_RANGE),
					"all stages ignore retired range overrides and upgrades: " + species + str(stage))
		var enemy := add_enemy(run, Vector2.RIGHT * C.ATTACK_RANGE)
		check(run.targets.choose(slot, "attack").get("id", -1) == enemy.id, "ten-metre boundary inclusive: " + species)
		enemy.pos.x += 0.01
		check(run.targets.choose(slot, "attack").is_empty(), "outside ten metres excluded: " + species)
		if C.SPECIES[species].brush in ["bucket", "vertical"]:
			var mods := Attributes.modifiers(slot, run.data.upgrades)
			check(C.inside(C.SPECIES[species].brush, Vector2.RIGHT * 10, Vector2.ZERO, Vector2.RIGHT, mods),
				"directed ordinary footprint reaches ten metres: " + species)
			check(not C.inside(C.SPECIES[species].brush, Vector2.RIGHT * 10.01, Vector2.ZERO, Vector2.RIGHT, mods),
				"directed ordinary footprint ends at ten metres: " + species)


func untargeted_and_aiming() -> void:
	for species in C.SPECIES:
		var run := fresh(species)
		var slot: Dictionary = run.data.slots[0]
		run.pet_attacks()
		check(run.data.effects.size() == 1, "no enemy still releases an ordinary brush: " + species)
		var effect: Dictionary = run.data.effects[0]
		check(Vector2(effect.direction).is_equal_approx(Vector2.RIGHT)
			and Vector2(effect.target).is_equal_approx(Vector2.RIGHT * C.ATTACK_RANGE),
			"untargeted cast uses starling facing and ten-metre endpoint: " + species)
		if species == "ray":
			run._tick_paint(0.64)
			check(run.data.ground.is_empty(), "airborne otter ball leaves no paint")
			run._tick_paint(0.21)
		else:
			run._tick_paint(0.65)
		check(not run.data.ground.is_empty(), "target-free ordinary brush deposits real colour: " + species)
		var count: int = int(run.data.round)
		run.pet_attacks()
		check(run.data.round == count, "repeated dispatch cannot bypass ordinary cooldown: " + species)
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.facing = Vector2.LEFT
	var distant := add_enemy(run, Vector2.RIGHT * 10.01)
	run.pet_attacks()
	check(slot.ai.target == -1 and run.data.effects[0].direction == Vector2.LEFT,
		"out-of-range enemy cannot rotate fallback fire toward itself")
	run.data.effects.clear()
	slot.attack_cooldown = 0.0
	distant.pos = Vector2.RIGHT * 3
	var nearest := add_enemy(run, Vector2.DOWN * 2)
	run.pet_attacks()
	check(slot.ai.target == nearest.id and slot.facing == Vector2.DOWN,
		"ordinary cast selects nearest legal enemy and records its facing")
	var released: Dictionary = run.data.effects[0].duplicate(true)
	nearest.pos = Vector2.UP * 2
	check(run.data.effects[0] == released, "released brush retains original aim after target moves")
	run.data.enemies = []
	run.pet_ai.move(slot, Vector2(1, 0), 0.1)
	check(slot.facing == Vector2.RIGHT, "actual starling movement updates persistent facing")


func cadence_and_independence() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.attack_cooldown = 1000.0
	slot.used = true
	check(slot.active_cooldown == C.AUTO_SKILL_INTERVAL, "newly admitted starling waits a full skill interval")
	run.combat.tick_timers(9.9)
	run.pet_attacks()
	check(skills(run).is_empty(), "automatic skill does not fire before ten seconds")
	run.combat.tick_timers(0.1)
	run.pet_attacks()
	check(skills(run).size() == 1 and slot.active_cooldown == C.AUTO_SKILL_INTERVAL,
		"skill fires after ten seconds without target despite retired used flag")
	check(skills(run)[0].direction == Vector2.RIGHT
		and Vector2(skills(run)[0].target).is_equal_approx(Vector2.RIGHT * 10),
		"untargeted skill shares persistent facing and fixed-range endpoint")
	run.pet_attacks()
	check(skills(run).size() == 1, "same simulation instant cannot repeat the skill")
	run.combat.tick_timers(100.0)
	run.pet_attacks()
	check(skills(run).size() == 2 and slot.active_cooldown == C.AUTO_SKILL_INTERVAL,
		"oversized timer step emits one skill without accumulating missed casts")
	var before: Dictionary = slot.duplicate(true)
	var count: int = run.data.effects.size()
	check(not run.active(int(slot.id)) and run.data.effects.size() == count and slot == before,
		"retired manual endpoint cannot release or change skill clocks")
	check(not run.active_offer(int(slot.id)).available, "compatibility offer cannot expose a manual action")
	run = fresh()
	slot = run.data.slots[0]
	slot.attack_cooldown = 1000.0
	run.combat.tick_timers(5.0)
	var second: Dictionary = run.instance("ray")
	run.characters.join(second)
	second.attack_cooldown = 1000.0
	run.combat.tick_timers(5.0)
	run.pet_attacks()
	check(skills(run).size() == 1 and int(skills(run)[0].source) == int(slot.id)
		and is_equal_approx(second.active_cooldown, 5.0), "later admission has an independent first skill clock")
	run.combat.tick_timers(5.0)
	run.pet_attacks()
	check(skills(run).size() == 2 and int(skills(run)[1].source) == int(second.id),
		"second starling casts on its own ten-second anniversary")


func stage_cadence() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.attack_cooldown = 1000.0
	slot.active_cooldown = 10.0
	run.data.color_fragments[0] = 72
	var offer: Dictionary = run.evolution_offer(int(slot.id))
	check(offer.skill_interval == 10.0 and offer.next_skill_interval == 9.0
		and is_equal_approx(offer.next_skill_area_scale, 1.10), "growth preview shows the next interval and coverage")
	for stage in range(1, C.STAGE_POWER.size() + 1):
		var interval := float(11 - stage)
		if stage > 1:
			check(run.characters.apply_growth(int(slot.id), stage - 1, stage), "apply authorized growth: " + str(stage))
		check(slot.active_cooldown == interval, "long pending clock capped to current full period: " + str(stage))
		run.combat.tick_timers(interval - 0.02)
		run.pet_attacks()
		check(skills(run).size() == stage - 1, "no early or catch-up release: " + str(stage))
		run.combat.tick_timers(0.02)
		run.pet_attacks()
		check(skills(run).size() == stage and slot.active_cooldown == interval, "resets to the stage period: " + str(stage))
		check(is_equal_approx(skills(run).back().mods.active_area_scale, 1.0 + 0.1 * (stage - 1)),
			"real release snapshots stage coverage: " + str(stage))
	check(skills(run)[0].mods.active_area_scale == 1.0, "existing skill keeps its original footprint after growth")
	check(not run.characters.apply_growth(int(slot.id), 3, 4) and slot.stage == 3,
		"the roster cannot apply a stale fourth-stage growth plan")


func pause_growth_and_save() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.active_cooldown = 3.25
	slot.facing = Vector2(0.6, 0.8)
	slot.attack_cooldown = 1.1
	var before: Dictionary = slot.duplicate(true)
	run.advance(0.1, true)
	check(slot == before, "suspended world freezes facing and both clocks")
	run.data.panel = "team"
	run.advance(0.1)
	run.combat.tick_timers(5)
	run.pet_attacks()
	check(slot == before and run.data.effects.is_empty(), "panel freezes clocks and prevents ordinary and skill dispatch")
	run.data.panel = ""
	run.data.color_fragments[0] = run.EVOLUTION_COST[0]
	run.progression.auto_grow()
	check(slot.stage == 2 and slot.active_cooldown == 3.25 and slot.facing == before.facing,
		"automatic growth preserves remaining skill time and facing")
	run.data.gardens = [{"pos": Vector2.RIGHT, "life": 4.0}]
	run.checkpoint = run.data.duplicate(true)
	check(run.save_game(), "save automatic skill state")
	run.data.phase = "explore"
	run.data.node.supplies = []
	run.data.player = Vector2.RIGHT
	run.data.ink.fill(0.0)
	run.tick(0.01)
	check(run.data.ink.all(func(amount): return amount == 0), "standing on a legacy garden restores no ink")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load automatic skill state")
	check(loaded.data.gardens.is_empty() and loaded.checkpoint.get("gardens") == [],
		"loading a legacy save discards gardens in the run and checkpoint")
	var restored: Dictionary = loaded.data.slots[0]
	check(restored.active_cooldown == 3.25 and Vector2(restored.facing).is_equal_approx(before.facing)
		and is_equal_approx(restored.attack_cooldown, 1.1), "save roundtrip retains both clocks and facing")
	check(Fixture.open_node(loaded), "automatic node activation remains available")
	check(restored.active_cooldown == 3.25, "entering another encounter cannot refresh the skill clock")
	loaded.prepare_planet()
	check(restored.active_cooldown == 3.25, "planet transition preserves remaining skill time")


func skills_geometry_and_walls() -> void:
	for species in C.SPECIES:
		var run := fresh(species)
		var slot: Dictionary = run.data.slots[0]
		slot.attack_cooldown = 1000.0
		slot.active_cooldown = 0.0
		run.pet_attacks()
		check(skills(run).size() == 1, "every supported species automatically releases its existing skill: " + species)
		check(run.data.gardens.is_empty(), "automatic skill creates no garden: " + species)
		check(run.data.ground.is_empty(), "no immediate garden ring bypasses brush delivery: " + species)
		var effect: Dictionary = skills(run)[0]
		if species == "ray":
			run._tick_paint(0.64)
			check(run.data.ground.is_empty(), "airborne otter ball leaves no paint")
			run._tick_paint(0.21)
		else:
			run._tick_paint(0.65)
		check(not run.data.ground.is_empty(), "skill brush still deposits real paint: " + species)
		if effect.brush in ["bucket", "vertical"]:
			check(C.inside(effect.brush, Vector2.RIGHT * 10, Vector2.ZERO, Vector2.RIGHT, effect.mods, true)
				and not C.inside(effect.brush, Vector2.RIGHT * 10.01, Vector2.ZERO, Vector2.RIGHT, effect.mods, true),
				"active scaling preserves directed ten-metre world reach: " + species)
		check(effect.instant == C.ACTIVE_DAMAGE and effect.dot == C.ACTIVE_DOT,
			"automatic conversion preserves existing skill damage: " + species)
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.facing = Vector2.UP
	slot.active_cooldown = 0.0
	run.data.node.obstacles = [{"pos": Vector2(0, -1), "radius": 0.4}]
	var enemy := add_enemy(run, Vector2(0, -3))
	run.pet_attacks()
	check(skills(run).is_empty() and slot.active_cooldown == C.AUTO_SKILL_INTERVAL,
		"two-metre wall obstruction consumes this skill period without retry queue")
	run._tick_paint(0.65)
	check(enemy.hp == 1000 and run.paint_system.sample(Vector2(0, -3)).is_empty(),
		"forward ordinary painting and damage cannot tunnel through the wall")


func grown_footprints() -> void:
	for species in C.SPECIES:
		var base := skill_footprint(species, 1)
		var grown := skill_footprint(species, 3)
		check(grown.cells.size() > base.cells.size(), "grown skill queues more physical paint contacts: " + species)
		check(grown.target == base.target and grown.instant == base.instant and grown.dot == base.dot,
			"aim and per-hit damage remain unchanged: " + species)
		if grown.has("spray"):
			var before: Dictionary = base.spray
			var after: Dictionary = grown.spray
			check(is_equal_approx(after.length / before.length, 1.20)
				and is_equal_approx(after.width / before.width, 1.20), "rendered spray uses larger metres: " + species)
			if grown.has("ball"):
				check(Vector3(grown.ball).is_equal_approx(base.ball), "larger burst keeps the same landing point: " + species)
		else:
			var first := C.geometry(base.brush, base.mods, true)
			var last := C.geometry(grown.brush, grown.mods, true)
			check(is_equal_approx(last.scale / first.scale, 1.20)
				and is_equal_approx(last.distance * last.scale, first.distance * first.scale),
				"non-spray dimensions grow without moving the aim point: " + species)


func skill_footprint(species: String, stage: int) -> Dictionary:
	var run := fresh(species)
	var slot: Dictionary = run.data.slots[0]
	slot.stage = stage
	slot.attack_cooldown = 1000.0
	slot.active_cooldown = 0.0
	run.pet_attacks()
	var effect: Dictionary = skills(run)[0]
	if effect.get("spray", {}).get("kind", -1) == 3:
		run._tick_paint(0.85)
	return effect


func retired_supply() -> void:
	var run := fresh()
	run.data.ink = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
	run.data.player = run.data.node.rest_pos
	run.data.slots[0].attack_cooldown = 1.0
	run.data.slots[0].active_cooldown = 9.0
	run.data.panel = ""
	run.data.gardens = [{"pos": run.data.player, "life": 6.0}]
	var before: Array = run.data.ink.duplicate()
	run.advance(7.0)
	check(run.data.ink == before, "legacy garden and safe point never replenish pigment")
	run.checkpoint = run.data.duplicate(true)
	check(run.valid_save(run.SaveRepository.Codec.payload(run.data, run.checkpoint, run.profile, run.settings)),
		"legacy garden fixture is valid before writing")
	check(run.save_game(), "legacy garden fixture saves through repository")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "legacy garden save remains readable")
	check(loaded.data.gardens.is_empty() and not loaded.checkpoint.is_empty()
		and loaded.checkpoint.get("gardens", [1]).is_empty(),
		"both current run and checkpoint discard retired gardens")
	check(loaded.data.ink == before, "migration never awards pigment")


func execute() -> void:
	fixed_range()
	untargeted_and_aiming()
	cadence_and_independence()
	stage_cadence()
	pause_growth_and_save()
	skills_geometry_and_walls()
	grown_footprints()
	retired_supply()
	var report := {"checks": checks, "failures": failures, "passed": failures.is_empty(),
		"scope": "10m targeting, automatic 10/9/8/7s skills, stage footprints, pause, save, and wall checks"}
	FileAccess.open("user://tests/auto-combat.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t") + "\n")
	print("AUTO_COMBAT ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
