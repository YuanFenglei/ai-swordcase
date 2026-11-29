extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const AI = preload("res://full_game/pet_ai.gd")
const C = preload("res://full_game/catalog.gd")
const Targeting = preload("res://full_game/pet_targeting.gd")
var checks := 0
var failures: Array[String] = []


class CustomRule:
	extends RefCounted

	func validate_options(options: Dictionary) -> bool:
		return options.get("preferred_id") is int

	func select(context: Dictionary) -> int:
		# An arbitrary algorithm, unrelated to the built-in nearest/boss/HP rankings.
		var selected := int(context.options.preferred_id)
		context.pet.attack_cooldown = 999.0
		context.candidates.clear()
		context.options.preferred_id = -500
		return selected


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func enemy(id: int, point: Vector2, boss: bool = false, hp: float = 100.0) -> Dictionary:
	return {
		"id": id,
		"pos": point,
		"hp": hp,
		"max_hp": 100.0,
		"boss": boss,
		"grace": 0.0,
		"entering": false,
		"colors": [0, 0, 0, 0, 0, 0],
		"kind": 0
	}


func fresh(species: String = "fox") -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/pet_targeting.json"
	run.new_run(111053)
	run.choose_starter(0)
	run.data.slots = [run.instance(species)]
	run.data.node.obstacles = []
	run.data.enemies = []
	run.data.spawn_clock = 10000.0
	run.attack_visible = func(_p): return true
	run.pet_ai.tick(0)
	return run


func hybrid_and_return() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	var origin: Vector2 = slot.ai.pos
	var a := enemy(101, origin + Vector2.UP * 2.8)
	var b := enemy(102, origin + Vector2.DOWN)
	run.data.enemies = [a]
	run.pet_ai.tick(0)
	run.data.enemies.append(b)
	run.pet_ai.tick(0.3)
	check(slot.ai.target == 101, "hybrid movement retains a valid pursuit")
	run.pet_attacks()
	check(slot.ai.target == 102 and run.data.effects.size() == 1, "new cast chooses nearer enemy")
	check(
		run.data.effects[0].direction.is_equal_approx(Vector2.DOWN),
		"real attack uses newly chosen direction"
	)
	var released: Dictionary = run.data.effects[0].duplicate(true)
	check(
		run.configure_pet_behavior(slot.id, {"targeting_template": "boss_hunter"}),
		"switch template during cooldown"
	)
	run.pet_ai.tick(0.3)
	run.pet_attacks()
	check(
		run.data.effects.size() == 1 and run.data.effects[0] == released,
		"switch preserves cooldown and released attack"
	)
	run = fresh()
	slot = run.data.slots[0]
	slot.ai.pos = Vector2(-2, 0)
	slot.ai.state = "return"
	slot.ai.think = 0.19
	run.data.enemies = [enemy(103, Vector2(-3, 0))]
	run.pet_ai.tick(0.01)
	check(
		slot.ai.state == "attack" and slot.ai.target == 103,
		"return reacquires immediately before arriving home"
	)
	check(
		Vector2(slot.ai.pos).distance_to(run.characters.home(slot)) > 1,
		"reacquisition does not depend on home arrival"
	)


func boundaries_and_growth() -> void:
	for species in C.SPECIES:
		var run := fresh(species)
		var slot: Dictionary = run.data.slots[0]
		var first_radius: float = AI.config(slot).move_radius
		for stage in range(1, C.STAGE_POWER.size() + 1):
			slot.stage = stage
			var radius: float = AI.config(slot).move_radius
			check(radius >= first_radius, "stage movement radius " + species + str(stage))
			slot.ai.pos = Vector2.ZERO
			for direction in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				run.pet_ai.move(slot, direction * 100, 10)
				check(
					Vector2(slot.ai.pos).length() <= radius + 0.0001,
					"large movement clipped to circle " + species
				)
			check(run.attack_range(slot) > 0, "stage attack range valid " + species)
		check(
			run.configure_pet_behavior(slot.id, {"move_radius_bonus": 1.0}),
			"growth override accepted " + species
		)
		check(
			is_equal_approx(
				AI.config(slot).move_radius, C.SPECIES[species].behavior.move_radius_by_stage[slot.stage - 1] + 1
			),
			"growth bonus is per instance " + species
		)
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.ai.pos = Vector2(4, 0)
	run.data.player = Vector2(-10, 0)
	run.pet_ai.tick(0)
	check(
		Vector2(slot.ai.pos).distance_to(run.data.player) <= AI.config(slot).move_radius + 0.0001,
		"hero teleport restores hard movement boundary"
	)
	run.data.node.obstacles = [{"pos": Vector2(-8, 0), "radius": 1.0}]
	slot.ai.pos = Vector2(20, 0)
	run.pet_ai.tick(0)
	check(slot.ai.pos == run.data.player, "blocked correction recalls to safe hero anchor")
	run = fresh()
	slot = run.data.slots[0]
	run.data.color_fragments[0] = run.EVOLUTION_COST[0]
	var before: float = AI.config(slot).move_radius
	run.progression.auto_grow()
	check(slot.stage == 2, "automatic evolution succeeds")
	check(AI.config(slot).move_radius > before, "real evolution reads larger movement radius")
	var configured_range: float = run.attack_range(slot)
	check(
		run.configure_pet_behavior(slot.id, {"attack_range_multiplier": 1.5}),
		"runtime range modifier accepted"
	)
	check(
		is_equal_approx(run.attack_range(slot), configured_range) and is_equal_approx(configured_range, C.ATTACK_RANGE),
		"retired range multiplier cannot change the shared ten-metre range"
	)
	slot.ai.pos = Vector2.ZERO
	var target := enemy(110, Vector2.UP * (run.attack_range(slot) - 0.1))
	run.data.enemies = [target]
	run.pet_attacks()
	check(run.data.effects.size() == 1, "grown range releases an attack")
	var effect: Dictionary = run.data.effects[0]
	check(
		C.inside(effect.brush, target.pos, effect.pos, effect.direction, effect.mods),
		"grown targeting range matches actual damage geometry"
	)
	run._tick_paint(0.65)
	check(target.hp < 100, "grown range deals real contact damage at extended distance")
	run.data.enemies = [
		enemy(111, Vector2.RIGHT * (AI.config(slot).move_radius + run.attack_range(slot) + 0.01))
	]
	check(run.targets.choose(slot).is_empty(), "unreachable target beyond movement plus range rejected")


func templates_and_validation() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	var origin: Vector2 = slot.ai.pos
	var a := enemy(201, origin + Vector2.UP, false, 80)
	var boss := enemy(202, origin + Vector2.DOWN * 2, true, 90)
	var weak := enemy(203, origin + Vector2.LEFT * 2.5, false, 5)
	run.data.enemies = [a, boss, weak]
	for pair in [
		["nearest", 201], ["boss_hunter", 202], ["finish_weak", 203], ["hybrid_nearest", 201]
	]:
		check(
			run.configure_pet_behavior(slot.id, {"targeting_template": pair[0]}),
			"select template " + pair[0]
		)
		check(
			run.pet_ai.firing_target(slot).id == pair[1], "template chooses expected enemy " + pair[0]
		)
		var snapshot: Dictionary = run.data.duplicate(true)
		check(
			run.pet_target(slot).id == pair[1], "active aim uses same per-pet template " + pair[0]
		)
		check(run.data == snapshot, "active target query is read only " + pair[0])
	boss.entering = true
	run.configure_pet_behavior(slot.id, {"targeting_template": "boss_hunter"})
	check(
		run.pet_ai.firing_target(slot).id == 202,
		"historical entering flag does not prolong expired spawn protection"
	)
	# Each safety gate is applied before every independent algorithm.
	run.configure_pet_behavior(slot.id, {"targeting_template": "boss_hunter"})
	for gate in ["range", "grace", "entering", "wall", "hidden", "dead"]:
		boss.pos = origin + Vector2.DOWN * 2
		boss.grace = 0
		boss.entering = false
		boss.hp = 90
		run.data.node.obstacles = []
		run.attack_visible = func(_p): return true
		match gate:
			"range":
				boss.pos = origin + Vector2.DOWN * (run.attack_range(slot) + 1.0)
			"grace":
				boss.grace = 0.1
			"entering":
				boss.entering = true
				boss.grace = 0.1
			"dead":
				boss.hp = 0
			"wall":
				run.data.node.obstacles = [{"pos": origin + Vector2.DOWN, "radius": 0.2}]
			"hidden":
				run.attack_visible = func(p): return p != boss.pos
		check(run.pet_ai.firing_target(slot).id == 201, "boss priority cannot bypass " + gate)
	run = fresh()
	slot = run.data.slots[0]
	origin = slot.ai.pos
	run.data.enemies = [
		enemy(301, origin + Vector2.UP, false, 70), enemy(302, origin + Vector2.DOWN, false, 20)
	]
	for pair in [["lowest_id", 301], ["highest_id", 302], ["lowest_hp", 302]]:
		run.configure_pet_behavior(slot.id, {"tie_break": pair[0]})
		check(run.pet_ai.firing_target(slot).id == pair[1], "configured tie break " + pair[0])
		run.data.enemies.reverse()
		check(run.pet_ai.firing_target(slot).id == pair[1], "tie break ignores array order " + pair[0])
	var saved: Dictionary = C.SPECIES.fox.behavior.duplicate(true)
	C.SPECIES.fox.behavior.targeting_template = "finish_weak"
	slot.erase("behavior_override")
	check(run.pet_ai.firing_target(slot).id == 302, "species chooses its own default template")
	C.SPECIES.fox.behavior = saved
	check(
		Targeting.register_rule("test_custom", CustomRule.new()),
		"register unrelated rule implementation"
	)
	check(
		Targeting.register_template(
			"test_custom_profile", {"rule": "test_custom", "options": {"preferred_id": 302}}
		),
		"custom template validates its own parameters"
	)
	run.configure_pet_behavior(slot.id, {"targeting_template": "test_custom_profile"})
	var before: Dictionary = run.data.duplicate(true)
	check(run.targets.choose(slot, "attack").id == 302, "custom algorithm selected through real AI")
	check(run.data == before, "custom rule cannot mutate simulation through snapshot")
	check(
		Targeting.templates.test_custom_profile.options.preferred_id == 302,
		"custom rule cannot mutate shared template"
	)
	Targeting.templates.test_custom_profile.options.preferred_id = 99999
	check(run.targets.choose(slot, "attack").is_empty(), "custom rule cannot fabricate an eligible ID")
	for bad in [
		{"targeting_template": "missing"},
		{"tie_break": "random"},
		{"move_radius_bonus": -1},
		{"attack_range_multiplier": NAN},
		{"unknown": 1}
	]:
		var original: Dictionary = slot.duplicate(true)
		check(
			not run.configure_pet_behavior(slot.id, bad) and slot == original,
			"invalid runtime override is atomic"
		)
	for field in [
		"targeting_template", "tie_break", "move_radius_by_stage", "home_radius", "think_interval"
	]:
		var broken: Dictionary = C.SPECIES.duplicate(true)
		broken.fox.behavior[field] = {
			"targeting_template": "missing",
			"tie_break": "bad",
			"move_radius_by_stage": [-1, 2],
			"home_radius": 99,
			"think_interval": NAN
		}[field]
		check(not C.validate_species(broken).is_empty(), "reject malformed behavior " + field)
	check(
		not Targeting.valid_template({"rule": "missing", "options": {}}), "reject unknown algorithm"
	)
	check(
		not Targeting.valid_template({"rule": "nearest", "options": {"typo": true}}),
		"reject unknown built-in parameters"
	)


func persistence() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	run.data.slots.append(run.instance("fox"))
	run.pet_ai.tick(0)
	var other: Dictionary = run.data.slots[1].duplicate(true)
	slot.attack_cooldown = 1.25
	var override := {
		"targeting_template": "boss_hunter",
		"tie_break": "highest_id",
		"move_radius_bonus": 1.0,
		"attack_range_multiplier": 1.2
	}
	check(run.configure_pet_behavior(slot.id, override), "configure one instance")
	check(
		run.data.slots[1] == other and slot.attack_cooldown == 1.25,
		"override preserves same-species sibling and cooldown"
	)
	check(run.save_game(), "save dynamic policy and growth")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load dynamic policy and growth")
	var retained: Dictionary = override.duplicate()
	retained.erase("attack_range_multiplier")
	check(loaded.data.slots[0].behavior_override == retained, "dynamic policy roundtrips while retired range override is removed")
	check(
		AI.config(loaded.data.slots[0]) == AI.config(slot),
		"effective settings identical after load"
	)
	loaded.prepare_planet()
	check(
		loaded.data.slots[0].behavior_override == retained
		and AI.valid(loaded.data.slots[0].ai) and loaded.data.slots[0].ai.target == -1
		and loaded.data.slots[0].ai.pos == loaded.characters.home(loaded.data.slots[0]),
		"planet transition retains policy but resets target and position"
	)
	for bad in [
		{"targeting_template": "missing"},
		{"tie_break": "random"},
		{"attack_range_multiplier": 0},
		{"move_radius_bonus": INF}
	]:
		var payload := {"profile": run.profile, "run": run.data.duplicate(true)}
		payload.run.slots[0].behavior_override = bad
		check(not run.valid_save(payload), "reject corrupt saved override")
	check(run.configure_pet_behavior(slot.id, {}), "empty override restores species defaults")
	check(AI.config(slot).targeting_template == "hybrid_nearest", "default template restored")


func buildings_are_environment() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	run.data.player = run.data.node.pos + Vector2(0, -2.8)
	run.data.node.schemes[0].color = int(C.SPECIES[slot.species].color)
	slot.ai.pos = run.data.player
	for phase in ["explore", "battle"]:
		run.data.phase = phase
		for template in ["hybrid_nearest", "boss_hunter", "finish_weak"]:
			run.configure_pet_behavior(slot.id, {"targeting_template": template})
			run.data.enemies = []
			slot.ai.target = 1000000000 + int(run.data.node.id) * 4
			slot.ai.state = "attack"
			slot.attack_cooldown = 0.0
			run.pet_ai.tick(0.1)
			run.pet_attacks()
			check(slot.ai.target == -1, phase + template + " drops obsolete building lock")
			check(run.data.effects.size() == 1 and run.data.paint.projectiles.is_empty(),
				phase + template + " keeps untargeted auto-paint without a building projectile")
			var idle_cast: Dictionary = run.data.effects[0]
			check(Vector2(idle_cast.target).is_equal_approx(
				Vector2(idle_cast.pos) + Vector2(idle_cast.direction) * C.ATTACK_RANGE),
				phase + template + " building cannot replace facing-based fallback aim")
			run.data.effects.clear()
			slot.attack_cooldown = 0.0
			var foe := enemy(901, Vector2(slot.ai.pos) + Vector2(0, -1))
			run.data.enemies = [foe]
			check(run.pet_ai.firing_target(slot).get("id", -1) == 901,
				phase + template + " selects real enemy near building")
			run.pet_attacks()
			check(run.data.effects.size() == 1 and slot.attack_cooldown > 0,
				phase + template + " fires normal attack at enemy")
			run.data.effects.clear()
	run.data.enemies = []
	slot.ai.target = 1000000000 + int(run.data.node.id) * 4
	check(run.save_game(), "save old building lock")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load old building lock")
	loaded.pet_ai.tick(0.1)
	check(loaded.data.slots[0].ai.target == -1, "loaded building lock discarded on next AI tick")


func execute() -> void:
	buildings_are_environment()
	hybrid_and_return()
	boundaries_and_growth()
	templates_and_validation()
	persistence()
	var report := {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"scope":
		"headless targeting, hard bounds, growth, strategy extension and save validation; no human/mobile test",
		"hashes": {}
	}
	for name in [
		"pet_ai.gd",
		"pet_behavior.gd",
		"pet_targeting.gd",
		"pet_targeting.json",
		"pets.json",
		"run_state.gd",
		"catalog.gd",
		"pet_targeting_test.gd"
	]:
		report.hashes[name] = FileAccess.get_sha256("res://full_game/" + name)
	var output := FileAccess.open(
		"res://full_game/pet-targeting-verification-headless.json", FileAccess.WRITE
	)
	output.store_string(JSON.stringify(report, "\t") + "\n")
	output.close()
	print("PET_TARGETING ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
