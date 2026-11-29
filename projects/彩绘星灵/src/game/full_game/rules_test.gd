extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const C = preload("res://full_game/catalog.gd")
var checks = 0
var failures = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	var s = Run.new()
	s.save_path = "user://full_game_rules_test.json"
	s.new_run(72319)
	s.data.player = s.data.node.pos + Vector2(0, 2.6)
	check(s.data.capacity == 2 and s.data.slots.is_empty(), "new run starts two empty slots")
	check(C.inside("bucket", Vector2(0, -3), Vector2.ZERO, Vector2.UP), "bucket front")
	check(not C.inside("bucket", Vector2(0, 1), Vector2.ZERO, Vector2.UP), "bucket rear empty")
	check(not C.inside("ring", Vector2.ZERO, Vector2.ZERO, Vector2.UP), "ring centre empty")
	check(C.inside("ring", Vector2(3.5, 0), Vector2.ZERO, Vector2.UP), "ring band")
	check(C.inside("circle", Vector2(0, -4.5), Vector2.ZERO, Vector2.UP), "circle centre")
	check(not C.inside("triple", Vector2(0, -4.5), Vector2.ZERO, Vector2.UP), "triple gap")
	check(C.inside("vertical", Vector2(0, -6), Vector2.ZERO, Vector2.UP), "vertical length")
	check(
		not C.inside("horizontal", Vector2(0, -6), Vector2.ZERO, Vector2.UP), "horizontal differs"
	)
	check(C.inside("horizontal", Vector2(4, 2), Vector2.ZERO, Vector2.RIGHT), "shape rotates")
	s.ordinary_round()
	s._tick_paint(0.65)
	check(s.data.ink[0] == 52 and s.data.node.charge == 50, "one team round fee and charge")
	s.set_firing()
	s.set_firing()
	s.select_color(0)
	check(
		s.data.cooldown == 3 and not s.ordinary_round(), "toggles and colour cannot reset cooldown"
	)
	check(s.data.node.charge == 0, "stopping attacks clears incomplete progress")
	s.new_run(72319)
	s.data.player = s.data.node.pos + Vector2(0, 2.6)
	s.ordinary_round()
	for i in 59:
		s.tick(0.05)
	check(s.data.phase == "explore", "second charge cannot arrive before three seconds")
	for i in 15:
		s.tick(0.05)
	check(s.data.phase == "battle" and s.data.cycle == 1, "full charge auto locks and starts")
	check(
		s.data.waves.size() == 6 and s.data.enemies.is_empty(), "finite wave warning precedes spawn"
	)
	check(s.save_game(), "atomic checkpoint save")
	var baseline = s.data.ink.duplicate()
	s.data.ink[0] = 1
	s.data.health = 1
	s.save_game()
	var restored = Run.new()
	restored.save_path = s.save_path
	check(restored.load_game(), "checkpoint load")
	check(
		(
			restored.data.ink == baseline
			and restored.data.health == 5
			and restored.data.phase == "battle"
		),
		"battle restores locked start resources"
	)
	var same_plan = restored.data.waves.size() == s.checkpoint.waves.size()
	for i in restored.data.waves.size():
		same_plan = (
			same_plan
			and restored.data.waves[i].pos.distance_to(s.checkpoint.waves[i].pos) < 0.001
			and restored.data.waves[i].kind == s.checkpoint.waves[i].kind
			and restored.data.waves[i].time == s.checkpoint.waves[i].time
		)
	check(same_plan, "wave plan persists without redraw")
	s.data.phase = "explore"
	s.data.node.charge = 50
	s.select_color(2)
	check(s.data.node.charge == 0, "mismatched colour clears incomplete charge")
	s.data.ink = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	s.data.player = Vector2(20, 20)
	s.data.firing = true
	s.data.color = 2
	s.data.cooldown = 0
	s.data.recovery = 0
	for i in 59:
		s.tick(0.05)
	check(s.data.ink[0] == 0, "emergency waits full three seconds")
	for i in 63:
		s.tick(0.05)
	check(s.data.ink[0] == 8 and s.data.ink[2] == 0, "all empty recovers red to one round")
	s.select_color(0)
	s.ordinary_round()
	check(s.data.ink[0] == 0 and s.data.cooldown == 3, "recovered red resumes paid attacks")
	s.new_run(9)
	s.data.phase = "battle"
	s.data.waves = [{"spawned": false, "time": 999, "warn": 0.8}]
	var enemy = {
		"id": 88,
		"hp": 100.0,
		"max_hp": 100.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"last_color": 0,
		"pos": Vector2(1, 1),
		"boss": false
	}
	s.data.enemies = [enemy]
	s.damage_enemy(enemy, 30, 0)
	s.damage_enemy(enemy, 20, 2)
	s.damage_enemy(enemy, 80, 4)
	check(
		s.data.corpses.size() == 1 and s.data.enemies.is_empty(),
		"dye-filled corpse leaves enemy count"
	)
	check(
		is_equal_approx(s.data.corpses[0].colors[4], 0.5) and s.data.corpses[0].major == 4,
		"overkill cropped and body-major ecology"
	)
	s.damage_enemy(enemy, 100, 0)
	check(s.data.corpses.size() == 1 and s.data.kills == 1, "death idempotence")
	s.clear_paint(Vector2(1, 1), 10)
	check(s.data.corpses[0].colors[4] == 0.5, "clearing ground never changes corpse body")
	s.data.node.locked = {"species": "fox"}
	s.data.waves = []
	s.complete_node()
	check(
		s.data.ecology.size() == 1 and s.data.ecology[0].color == 4 and s.data.corpses.is_empty(),
		"clear transaction converts once"
	)
	s.complete_node()
	check(s.data.ecology.size() == 1, "repeated clear does not duplicate ecology")
	s.claim_partner()
	s.claim_partner()
	check(
		s.data.slots.size() == 1 and s.profile.discoveries == ["fox"],
		"automatic claim and discovery once"
	)
	s.data.panel = ""
	s.data.phase = "reward"
	var a = s.data.slots[0]
	a.used = true
	var b = s.instance("fox")
	s.data.slots.append(b)
	check(
		s.evolve(a.id, b.id) and a.stage == 2 and a.used,
		"evolve consumes initial material and preserves used"
	)
	var high = s.instance("fox")
	high.stage = 2
	s.data.slots.append(high)
	check(not s.evolve(a.id, high.id), "advanced material cannot be consumed")
	var bird = s.instance("bird")
	s.data.slots.append(bird)
	check(s.harmonize(a.id, bird.id), "real recipe consumes two")
	var fusion = s.data.slots.back()
	check(
		fusion.species == "fusion" and fusion.stage == 2 and fusion.used,
		"fusion inherits maximum stage and spent active"
	)
	check(not s.harmonize(fusion.id, high.id), "special cannot chain mix")
	s.data.pending_reward = s.instance("fox")
	s.data.capacity = s.data.slots.size()
	check(
		s.reward("evolve", high.id) and high.stage == 3, "pending reward evolves without ninth slot"
	)
	s.data.capacity = 4
	s.data.panel = ""
	s.data.phase = "reward"
	s.data.ink = [60.0, 60.0, 60.0, 60.0, 60.0, 60.0]
	s.data.color = 2
	var fresh = s.instance("fox")
	s.data.slots.append(fresh)
	var cooldown = s.data.cooldown
	check(
		s.active(fresh.id) and s.data.ink[0] == 30 and s.data.ink[2] == 60,
		"active fixed cost versus output colour"
	)
	check(
		s.data.cooldown == cooldown and fresh.used and not s.active(fresh.id),
		"active neither resets ordinary cooldown nor repeats"
	)
	check(s.data.gardens.is_empty(), "active leaves no supply garden")
	s.data.node.obstacles = [{"pos": Vector2(0, -2), "radius": 0.8}]
	check(not s.line_clear(Vector2.ZERO, Vector2(0, -4)), "solid obstacle blocks paint ray")
	s.data.node.obstacles = []
	s.paint("bucket", Vector2.ZERO, Vector2.UP, 0, 0, 4, 8, 1, false)
	s.paint("bucket", Vector2.ZERO, Vector2.UP, 2, 0, 2, 8, 2, false)
	s._tick_paint(0.65)
	check(
		s.sample(Vector2(0, -2)).color == 2 and s.sample(Vector2(0, -2)).damage == 2,
		"last source replaces colour and damage not stacks"
	)
	s.make_upgrades()
	check(
		s.data.upgrade_choices.size() == 3 and s.data.upgrade_choices[0].tag == "",
		"three choices include applicable general option"
	)
	var choices = s.data.upgrade_choices.duplicate(true)
	s.save_game()
	var again = Run.new()
	again.save_path = s.save_path
	again.load_game()
	check(
		again.data.upgrade_choices.map(func(v): return v.id) == choices.map(func(v): return v.id),
		"reward candidates persist"
	)
	s.finish("护心耗尽")
	s.save_game()
	again.load_game()
	check(
		(
			again.data.phase == "summary"
			and again.data.slots.is_empty()
			and again.checkpoint.is_empty()
		),
		"failure takes precedence over checkpoint and clears team"
	)
	check(
		not again.profile.discoveries.is_empty() and again.profile.albums.size() == 1,
		"discovery and album survive failure"
	)
	again.new_run(11)
	check(
		again.data.capacity == 2 and again.data.slots.is_empty() and again.data.ink[0] == 60,
		"next run resets resources and capacity"
	)
	s.new_run(723)
	s.data.phase = "battle"
	var special = s.instance("fusion")
	special.stage = 2
	s.data.slots = [special]
	var centre = {
		"id": 901,
		"hp": 1000.0,
		"max_hp": 1000.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"pos": Vector2(0, -4),
		"boss": false
	}
	var side = {
		"id": 902,
		"hp": 1000.0,
		"max_hp": 1000.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"pos": Vector2(3.5, -4),
		"boss": false
	}
	s.data.enemies = [centre, side]
	s.ordinary_round()
	s._tick_paint(0.65)
	check(
		is_equal_approx(side.hp, 1000.0 - 57.6),
		"fusion actual stage-two instant hit is 36 times 1.6 at widened edge"
	)
	check(
		is_equal_approx(s.sample(Vector2(3.5, -4)).damage, 9.6),
		"fusion ground snapshots actual 6 times 1.6"
	)
	check(
		(
			not C.inside("horizontal", Vector2(3.5, -4), Vector2.ZERO, Vector2.UP)
			and C.inside(
				"horizontal",
				Vector2(3.5, -4),
				Vector2.ZERO,
				Vector2.UP,
				{"horizontal_length": 1.25}
			)
		),
		"fusion 1.25 length does not widen normal brush"
	)
	s.data.phase = "explore"
	s.data.node.schemes.append({"color": 1, "species": "bird"})
	s.data.node.charge = 50
	s.select_color(1)
	check(s.data.node.charge == 0, "switching even between valid schemes clears partial charge")
	s.new_run(915)
	s.save_game()
	s.save_game()
	var corrupt = FileAccess.open(s.save_path, FileAccess.WRITE)
	corrupt.store_string("{broken")
	corrupt.close()
	var fallback = Run.new()
	fallback.save_path = s.save_path
	check(
		fallback.load_game() and str(fallback.data.seed) == "915",
		"corrupt current save falls back to valid atomic backup"
	)
	var before = s.data.duplicate(true)
	s.save_path = "user://missing_full_game_directory/save.json"
	check(
		not s.save_game() and s.data == before and not s.save_error.is_empty(),
		"save error retains current state and surfaces failure"
	)
	s.new_run(819)
	s.data.step = 2
	s.prepare_node(1)
	s.save_path = "user://full_game_rules_rng_test.json"
	s.save_game()
	var resumed = Run.new()
	resumed.save_path = s.save_path
	resumed.load_game()
	s.begin_battle()
	resumed.begin_battle()
	var same_rng_plan = true
	for i in s.data.waves.size():
		same_rng_plan = (
			same_rng_plan
			and s.data.waves[i].pos.distance_to(resumed.data.waves[i].pos) < 0.001
			and s.data.waves[i].kind == resumed.data.waves[i].kind
		)
	check(
		same_rng_plan,
		"exploration save restores RNG after scheme generation before later battle locking"
	)
	print("FULL_GAME_RULES ", checks, " checks; failures: ", failures)
	var report = {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"run_state_sha256": FileAccess.get_sha256("res://full_game/run_state.gd"),
		"catalog_sha256": FileAccess.get_sha256("res://full_game/catalog.gd")
	}
	var file = FileAccess.open("res://full_game/rules-verification.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	quit(0 if failures.is_empty() else 1)
