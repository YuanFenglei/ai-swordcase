extends SceneTree
## Legacy combat and save fixture.
const Run = preload("res://full_game/run_state.gd")
const C = preload("res://full_game/catalog.gd")
const Motion = preload("res://full_game/brush_motion.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func enemy(id: int, point: Vector2) -> Dictionary:
	return {
		"id": id,
		"pos": point,
		"hp": 1000.0,
		"max_hp": 1000.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"last_color": 0,
		"kind": 0,
		"boss": false,
		"elite": false,
		"encounter": true,
		"grace": 0.0,
		"clean": 100.0,
		"clean_warn": 0.0,
		"attack": 0.0,
		"cooldown": 100.0,
		"dot": 0.0,
		"age": 0.0
	}


func fixture(species: Array) -> RefCounted:
	var run := Run.new()
	run.save_path = "user://pets_alignment_test.json"
	run.new_run(9081)
	run.data.phase = "battle"
	run.data.capacity = 6
	run.data.slots = []
	run.data.spawn_clock = 1000.0
	run.data.node.obstacles = []
	for kind in species:
		run.data.slots.append(run.instance(kind))
	run.attack_visible = func(_point): return true
	return run


func rules() -> void:
	check(C.validate_species(C.SPECIES).is_empty(), "shipped configuration valid")
	for field in ["interval", "range", "ink_cost", "damage", "dot", "life"]:
		var invalid := C.SPECIES.duplicate(true)
		invalid.fox.attack[field] = -1
		check(not C.validate_species(invalid).is_empty(), "reject invalid " + field)
	for species in Run.SPECIES_POOL:
		for stage in range(1, 4):
			var run := fixture([species])
			var slot: Dictionary = run.data.slots[0]
			slot.stage = stage
			var target := enemy(900, run.source_position(slot) + Vector2.UP * 2.0)
			run.data.enemies = [target]
			run.data.ink = [0, 0, 0, 0, 0, 0]
			run.pet_attacks()
			check(
				run.data.effects.size() == 1 and run.data.effects[0].source == slot.id,
				"source " + species + str(stage)
			)
			check(
				slot.attack_cooldown == 3 and run.data.ink == [0, 0, 0, 0, 0, 0],
				"free independent cooldown " + species + str(stage)
			)
			run._tick_paint(0.65)
			check(
				is_equal_approx(1000 - target.hp, 24 * C.STAGE_POWER[stage - 1]),
				"contact " + species + str(stage)
			)
			run._tick_paint(0.1)
			check(
				is_equal_approx(1000 - target.hp, 24 * C.STAGE_POWER[stage - 1]),
				"once per source " + species + str(stage)
			)
	var run := fixture(["fox", "fox"])
	var left := enemy(901, run.source_position(run.data.slots[0]) + Vector2.UP)
	var right := enemy(902, run.source_position(run.data.slots[1]) + Vector2.UP)
	run.data.enemies = [left, right]
	check(
		(
			run.pet_target(run.data.slots[0]).id == left.id
			and run.pet_target(run.data.slots[1]).id == right.id
		),
		"pets acquire from their own orbit positions"
	)
	run.pet_attacks()
	check(
		run.data.effects.size() == 2 and run.data.effects[0].pos != run.data.effects[1].pos,
		"independent origins"
	)
	run.data.hero.species = "bird"
	run.hero_attack()
	check(
		run.data.effects.size() == 3 and run.data.effects.back().source == -1,
		"one hero plus two pet sources"
	)
	var old_effects: Array = run.data.effects.duplicate(true)
	run.select_hero_attack("turtle")
	run.select_starling(run.data.slots[1].id)
	run.set_firing()
	run.set_firing()
	run.select_color(2)
	run.pet_attacks()
	run.hero_attack()
	check(
		run.data.effects == old_effects and run.data.hero.attack_cooldown == 3,
		"switch cannot reset cooldown, rewrite in-flight brush or grant bonus shot"
	)
	run.data.panel = "pause"
	var clock: float = run.data.elapsed
	run.tick(0.1)
	check(
		run.data.elapsed == clock and run.data.hero.attack_cooldown == 3,
		"panel freezes every clock"
	)
	run.data.panel = ""
	run.data.firing = false
	run.tick(0.1)
	check(
		run.data.effects.size() == 3 and run.data.hero.attack_cooldown < 3,
		"stop retains in-flight attacks and advances cooldown"
	)
	run = fixture(["fox", "fox"])
	run.data.slots[0].attack_cooldown = 2.0
	run.data.enemies = [enemy(920, run.source_position(run.data.slots[1]) + Vector2.UP)]
	run.pet_attacks()
	check(
		run.data.effects.size() == 1 and run.data.effects[0].source == run.data.slots[1].id,
		"duplicate instances keep separate clocks"
	)
	for mode in ["empty", "range", "blocked", "hidden", "grace", "disabled", "zero_ink"]:
		run = fixture(["fox"])
		var origin: Vector2 = run.source_position(run.data.slots[0])
		run.data.enemies = [enemy(930, origin + Vector2.UP * 2.0)]
		match mode:
			"empty":
				run.data.enemies = []
			"range":
				run.data.enemies[0].pos = origin + Vector2.UP * 5.0
			"blocked":
				run.data.node.obstacles = [{"pos": origin + Vector2.UP, "radius": 0.4}]
			"hidden":
				run.attack_visible = func(_p): return false
			"grace":
				run.data.enemies[0].grace = 0.8
			"disabled":
				C.SPECIES.fox.attack.enabled = false
			"zero_ink":
				run.data.ink = [0, 0, 0, 0, 0, 0]
		run.pet_attacks()
		check(run.data.effects.size() == (1 if mode == "zero_ink" else 0), "target gate " + mode)
		C.SPECIES.fox.attack.enabled = true
	var original: Dictionary = C.SPECIES.fox.attack.duplicate(true)
	C.SPECIES.fox.attack.interval = 1.25
	C.SPECIES.fox.attack.damage = 11.0
	run = fixture(["fox"])
	run.data.enemies = [enemy(940, run.source_position(run.data.slots[0]) + Vector2.UP)]
	run.pet_attacks()
	run._tick_paint(0.65)
	check(
		run.data.slots[0].attack_cooldown == 1.25 and run.data.enemies[0].hp == 989,
		"config drives pet interval and damage"
	)
	run.data.hero.species = "fox"
	run.hero_attack()
	run._tick_paint(0.65)
	check(
		run.data.hero.attack_cooldown == 3 and run.data.enemies[0].hp == 965,
		"hero does not copy changed pet base damage or rate"
	)
	C.SPECIES.fox.attack = original
	run = fixture(["bird"])
	run.data.enemies = [enemy(950, run.source_position(run.data.slots[0]) + Vector2.UP)]
	run.pet_attacks()
	run._tick_paint(0.11)
	check(run.data.enemies[0].hp == 976, "expanding ring initially hits locked center")
	var late := enemy(951, run.data.effects[0].target)
	run._tick_paint(0.3)
	run.data.enemies.append(late)
	run._tick_paint(0.1)
	check(
		late.hp == 1000, "entering passed ring interior does not receive retroactive instant damage"
	)
	check(run.sample(run.data.effects[0].target).is_empty(), "ring final paint never fills center")
	for species in ["squirrel", "ray", "bird", "turtle", "moth"]:
		for distance in [1.0, 4.5, 7.0]:
			run = fixture([species])
			var target := enemy(960, run.source_position(run.data.slots[0]) + Vector2.UP * distance)
			run.data.enemies = [target]
			run.pet_attacks()
			run._tick_paint(0.65)
			check(target.hp == 976, "stationary distance " + species + str(distance))
	run = fixture(["turtle"])
	var turtle_target := enemy(970, run.source_position(run.data.slots[0]) + Vector2.UP * 1.5)
	run.data.enemies = [turtle_target]
	run.pet_attacks()
	var locked: Vector2 = run.data.effects[0].target
	run._tick_paint(0.3)
	check(turtle_target.hp == 1000, "circle waits through windup")
	turtle_target.pos += Vector2.RIGHT * 4.0
	run._tick_paint(0.35)
	check(
		turtle_target.hp == 1000 and run.data.effects[0].target == locked,
		"moving target can leave fixed circle"
	)
	turtle_target.pos = locked
	run._tick_paint(0.1)
	check(turtle_target.hp == 1000, "circle does not hit entrants after impact")
	run = fixture(["ray"])
	var origin: Vector2 = run.source_position(run.data.slots[0])
	run.data.enemies = [enemy(971, origin + Vector2.UP * 2), enemy(972, origin + Vector2.UP * 5)]
	run.data.node.obstacles = [{"pos": origin + Vector2.UP * 3.5, "radius": 0.7}]
	run.pet_attacks()
	run._tick_paint(0.65)
	check(
		run.data.enemies[0].hp == 976 and run.data.enemies[1].hp == 1000,
		"line pierces enemies but never walls"
	)


func persistence_and_growth() -> void:
	var run := fixture(["fox", "bird"])
	run.data.enemies = [enemy(980, run.source_position(run.data.slots[0]) + Vector2.UP)]
	run.data.hero.species = "bird"
	run.pet_attacks()
	run.hero_attack()
	run._tick_paint(0.2)
	check(run.save_game(), "save all sources and in-flight contact lists")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "load attack snapshot")
	check(
		(
			restored.data.hero.species == run.data.hero.species
			and is_equal_approx(restored.data.hero.attack_cooldown, run.data.hero.attack_cooldown)
		),
		"hero choice and cooldown preserved"
	)
	check(
		(
			restored.data.effects.size() == run.data.effects.size()
			and restored.data.effects[0].hits == run.data.effects[0].hits
		),
		"in-flight de-duplication preserved"
	)
	run._tick_paint(0.1)
	restored._tick_paint(0.1)
	check(restored.data.enemies[0].hp == run.data.enemies[0].hp, "load never repeats past contacts")
	for slot in run.data.slots:
		slot.erase("attack_cooldown")
	run.data.erase("hero")
	run.save_game()
	check(
		restored.load_game() and restored.data.hero.species == "fox",
		"additive legacy save migration keeps species IDs"
	)
	check(
		restored.save_game() and restored.load_game() and restored.data.slots.size() == 2,
		"migration is idempotent"
	)
	run = fixture(["fox", "bird"])
	run.data.phase = "reward"
	run.harmonize(run.data.slots[0].id, run.data.slots[1].id)
	check(
		run.data.slots.size() == 1 and run.data.slots[0].species == "fusion",
		"provisional fusion transaction preserved"
	)
	run = fixture(["fox"])
	run.data.slots[0].stage = 3
	run.data.upgrades = {"power": 2, "haste": 2, "fan_angle": 1, "reach": 1}
	run.data.hero.species = "fox"
	run.data.enemies = [enemy(990, Vector2.UP * 2)]
	run.hero_attack()
	check(
		(
			is_equal_approx(run.data.effects[0].instant, 33.6)
			and is_equal_approx(run.data.hero.attack_cooldown, 2.5)
		),
		"hero upgrades apply once without stage multiplier"
	)
	var g := C.geometry("bucket", run.data.upgrades)
	check(g.reach > 3 and g.angle > deg_to_rad(35), "fan length and angle affect geometry")
	check(C.geometry("horizontal", {"sweep_length": 1}).length > 3, "horizontal length upgrade")
	check(
		C.geometry("ring", {"ring_width": 1}).ring_width > 0.5, "independent ring thickness upgrade"
	)
	check(C.geometry("triple", {"spacing": 1}).spacing > 1.5, "triple spacing upgrade")
	var effect := {"brush": "circle", "mods": {"stamp_haste": 1}}
	check(Motion.draw_time(effect) < 0.62, "stamp delay upgrade changes timing")


func execute() -> void:
	rules()
	persistence_and_growth()
	var report := {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"scope":
		"legacy attack and additive save assertions; no human playtest",
		"hashes": {}
	}
	for name in ["run_state.gd", "catalog.gd", "brush_motion.gd", "pets.json", "pets_test.gd"]:
		report.hashes[name] = FileAccess.get_sha256("res://full_game/" + name)
	var file := FileAccess.open(
		"res://full_game/pets-alignment-verification.json", FileAccess.WRITE
	)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("PETS ALIGNMENT ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
