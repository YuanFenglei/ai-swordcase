extends SceneTree
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
const Run = preload("res://full_game/run_state.gd")
const Director = preload("res://full_game/enemy_director.gd")
const Balance = preload("res://full_game/enemy_balance.gd")
var checks := 0
var failures: Array[String] = []
var folder := "res://../../_local/fragments-balance-20261111"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh(planet: int = 1, suffix: String = "rules") -> Run:
	var run := Run.new()
	run.save_path = "user://tests/enemy_balance_" + suffix + ".json"
	run.new_run(111123)
	if planet != 1:
		run.data.planet = planet
		run.prepare_planet()
	# Worlds choose a random Boss. Exercise each archetype through the real resident path.
	run.data.enemies.clear()
	run.data.boss_type = Director.BOSSES[(planet - 1) % 3]
	Run.ResidentBoss.ensure(run)
	run.data.player = Vector2.ZERO
	run.data.node.obstacles = []
	run.data.spawn_clock = 10000.0
	return run


func spawn(run: Run, archetype: String) -> Dictionary:
	check(run.encounters.queue(archetype, Vector2(6, 0), true), "Queue " + archetype)
	run.data.waves.back().warn = 0.0
	run._tick_waves(0.01)
	return run.data.enemies.back()


func spawn_values() -> void:
	for planet in [1, 2, 3]:
		var run := fresh(planet)
		var boss: Dictionary = run.data.enemies[0]
		var expected: float = [1200.0, 1560.0, 1920.0][planet - 1]
		check(boss.archetype == Director.BOSSES[planet - 1], "Resident type on planet %d" % planet)
		check(boss.hp == expected and boss.max_hp == expected, "Resident Boss has fivefold HP on planet %d" % planet)
		check(boss.boss_health_version == 1, "Resident Boss is already marked on planet %d" % planet)
		check(boss.clean == 3.5 and boss.clean_warn == 0.0, "Resident first cleanup delay on planet %d" % planet)
		var before := boss.duplicate(true)
		run.damage_enemy(boss, 100000, 0)
		run._tick_enemies(10.0)
		check(boss == before and run.data.hazards.is_empty(), "Dormant Boss protection survives HP change on planet %d" % planet)
		run.data.node = run.data.map_nodes[6]
		run.data.player = boss.pos + Vector2(1, 0)
		run.data.planet_clears = 3
		check(PaintFixture.open_node(run), "Node activation awakens resident Boss on planet %d" % planet)
		check(not boss.dormant and boss.hp == expected, "Awakening preserves boosted health on planet %d" % planet)
		check(run.data.waves.is_empty(), "Awakening does not spawn another Boss on planet %d" % planet)
		run.data.enemies.clear()
		run.data.phase = "explore"
		run.data.player = Vector2.ZERO
		var fallback := spawn(run, Director.BOSSES[planet - 1])
		check(fallback.hp == expected and fallback.max_hp == expected, "Fallback Boss matches resident HP on planet %d" % planet)
		check(fallback.boss_health_version == 1, "Fallback Boss version on planet %d" % planet)
	for planet in [1, 3]:
		for archetype in Director.NORMAL + Director.ELITES:
			var run := fresh(planet)
			run.data.enemies.clear()
			var enemy := spawn(run, archetype)
			var base: float = 40.0 if planet == 1 else 64.0
			var expected: float = base * (2.0 if archetype in Director.ELITES else 1.0)
			check(enemy.hp == expected and enemy.max_hp == expected, "Non-Boss health unchanged %s planet %d" % [archetype, planet])
			check(not enemy.has("boss_health_version"), "Non-Boss has no Boss conversion marker " + archetype)


func seed_ground(run: Run, point: Vector2) -> void:
	run.data.ground = {
		"inside": {"pos": point + Vector2(1.79, 0), "color": 0, "damage": 1.0, "life": 10.0},
		"outside": {"pos": point + Vector2(1.81, 0), "color": 1, "damage": 1.0, "life": 10.0}
	}


func cleanup_timing() -> void:
	for archetype in Director.NORMAL + Director.ELITES + Director.BOSSES:
		var run := fresh()
		run.data.enemies.clear()
		var enemy := spawn(run, archetype)
		var stagger := float(int(enemy.id) % 4) * 0.2
		check(is_equal_approx(enemy.clean, 3.5 + stagger), "Initial delay retains ID staggering " + archetype)
		var initial: float = enemy.clean
		run._tick_enemies(Director.Entry.EXIT_TIME)
		check(enemy.clean == initial and not Director.Entry.locked(enemy), "Portal still freezes the initial cleanup clock " + archetype)
		seed_ground(run, enemy.pos)
		var hp: float = enemy.hp
		var cooldown: float = enemy.cooldown
		run.enemy_ai.tick_clean(enemy, initial - 0.125)
		check(enemy.clean_warn == 0 and run.data.ground.has("inside"), "No early first cleanup " + archetype)
		run.enemy_ai.tick_clean(enemy, 0.125)
		check(enemy.clean_warn == 0.5 and run.data.ground.has("inside"), "First warning remains half a second " + archetype)
		run.enemy_ai.tick_clean(enemy, 0.375)
		check(enemy.clean_warn == 0.125 and run.data.ground.has("inside"), "Paint remains until warning completes " + archetype)
		run.enemy_ai.tick_clean(enemy, 0.125)
		check(not run.data.ground.has("inside") and run.data.ground.has("outside"), "Cleanup keeps its 1.8m radius " + archetype)
		check(enemy.clean == 4.0 and enemy.clean_warn == 0.0, "Cleanup resets to four seconds " + archetype)
		seed_ground(run, enemy.pos)
		for i in 31:
			run.enemy_ai.tick_clean(enemy, 0.125)
		check(enemy.clean_warn == 0 and run.data.ground.has("inside"), "No repeated cleanup before four seconds " + archetype)
		run.enemy_ai.tick_clean(enemy, 0.125)
		check(enemy.clean_warn == 0.5 and run.data.ground.has("inside"), "Repeated warning starts at four seconds " + archetype)
		run.enemy_ai.tick_clean(enemy, 0.375)
		check(run.data.ground.has("inside"), "Repeated paint survives to 4.375 seconds " + archetype)
		run.enemy_ai.tick_clean(enemy, 0.125)
		check(not run.data.ground.has("inside"), "Repeated paint is removed at 4.5 seconds " + archetype)
		check(enemy.hp == hp and enemy.cooldown == cooldown, "Cleanup does not change HP or attack cooldown " + archetype)


func without_health(enemy: Dictionary) -> Dictionary:
	var result := enemy.duplicate(true)
	for key in ["hp", "max_hp", "boss_health_version"]:
		result.erase(key)
	return result


func make_legacy(enemy: Dictionary, ratio: float) -> void:
	enemy.max_hp = float(enemy.max_hp) / 5.0
	enemy.hp = float(enemy.max_hp) * ratio
	enemy.erase("boss_health_version")
	enemy.clean = 0.375
	enemy.clean_warn = 0.25
	enemy.colors = [1.0 - ratio, 0.0, 0.0, 0.0, 0.0, 0.0]
	enemy.bands = [{"color": 0, "end": 1.0 - ratio}]


func legacy_loads() -> void:
	for planet in [1, 2, 3]:
		for sleeping in [true, false]:
			var label := "%d_%s" % [planet, str(sleeping)]
			var run := fresh(planet, label)
			var boss: Dictionary = run.data.enemies[0]
			boss.dormant = sleeping
			make_legacy(boss, 0.375)
			var old_max: float = boss.max_hp
			var old_other: Dictionary = run.decode(JSON.parse_string(JSON.stringify(run.encode(without_health(boss)))))
			var normal := spawn(run, "scraper")
			var elite := spawn(run, "shell")
			var normal_hp: float = normal.hp
			var elite_hp: float = elite.hp
			run.checkpoint = run.data.duplicate(true)
			run.checkpoint.enemies[0].hp = old_max * 0.25
			run.checkpoint.enemies[0].dormant = not sleeping
			var checkpoint_other: Dictionary = run.decode(JSON.parse_string(JSON.stringify(run.encode(without_health(run.checkpoint.enemies[0])))))
			check(run.save_game(), "Write legacy v3 " + label)
			var loaded := Run.new()
			loaded.save_path = run.save_path
			check(loaded.load_game(), "Load legacy v3 " + label)
			var copy: Dictionary = loaded.data.enemies[0]
			check(copy.max_hp == old_max * 5.0 and copy.hp == old_max * 5.0 * 0.375, "Current Boss preserves injured ratio " + label)
			check(copy.boss_health_version == 1 and loaded.dirty, "Conversion is marked and scheduled to persist " + label)
			check(without_health(copy) == old_other, "Current Boss retains sleep, dye and in-flight cleanup " + label)
			var checkpoint: Dictionary = loaded.checkpoint.enemies[0]
			check(checkpoint.max_hp == old_max * 5.0 and checkpoint.hp == old_max * 5.0 * 0.25, "Checkpoint Boss preserves its own ratio " + label)
			check(checkpoint.boss_health_version == 1 and without_health(checkpoint) == checkpoint_other, "Checkpoint retains its own combat state " + label)
			check(loaded.data.enemies[1].hp == normal_hp and loaded.data.enemies[2].hp == elite_hp, "Legacy non-Bosses are not multiplied " + label)
			check(loaded.load_game() and loaded.data.enemies[0].max_hp == old_max * 5.0, "Reloading the old source does not compound HP " + label)
			check(loaded.save_game(), "Persist health version " + label)
			check(loaded.load_game() and loaded.data.enemies[0].max_hp == old_max * 5.0, "Versioned resave loads once " + label)
			check(loaded.load_game() and loaded.checkpoint.enemies[0].max_hp == old_max * 5.0, "Repeated checkpoint load is idempotent " + label)
			if sleeping:
				var sleeping_boss: Dictionary = loaded.data.enemies[0]
				loaded.damage_enemy(sleeping_boss, 1000000, 1)
				check(sleeping_boss.hp == old_max * 5.0 * 0.375, "Migrated dormant Boss remains protected " + label)


func dead_and_pending() -> void:
	var run := fresh(1, "dead")
	var boss: Dictionary = run.data.enemies[0]
	make_legacy(boss, 0.0)
	boss.dormant = false
	check(run.save_game(), "Write dead legacy Boss fixture")
	check(run.load_game() and run.data.enemies[0].hp == 0.0, "Zero-health legacy Boss is never revived")
	check(run.data.enemies[0].max_hp == 1200.0, "Dead legacy Boss still receives a persistent version")
	run = fresh(1, "pending")
	run.data.enemies.clear()
	check(run.encounters.queue("devourer", Vector2(6, 0), true), "Queue a legacy pending Boss")
	check(run.save_game(), "Save pending Boss before any health exists")
	check(run.load_game() and run.data.enemies.is_empty(), "Pending Boss load does not create a resident duplicate")
	run.data.waves[0].warn = 0
	run._tick_waves(0.01)
	boss = run.data.enemies[0]
	check(boss.hp == 1200.0 and boss.boss_health_version == 1, "Legacy pending wave receives current Boss HP once")
	check(run.save_game() and run.load_game(), "Save and load fallback Boss")
	check(run.data.enemies[0].hp == 1200.0, "Fallback spawn marker prevents a second multiplication")
	run = fresh(1, "real_death")
	boss = run.data.enemies[0]
	run.data.node = run.data.map_nodes[6]
	run.data.player = boss.pos
	run.data.planet_clears = 3
	PaintFixture.open_node(run)
	run.damage_enemy(boss, 1000000, 0)
	run.complete_node()
	check(run.data.planet_won and run.data.enemies.is_empty(), "Boosted Boss still dies through normal damage flow")
	check(run.save_game() and run.load_game(), "Reload won planet")
	check(run.data.enemies.is_empty() and run.data.planet_won, "Won planet does not recreate a Boss")


func attack_contract() -> void:
	for boss in [false, true]:
		for kind in ["fan", "heavy_fan", "dash", "shot", "stamp", "gap_ring"]:
			var attack := Director.Attacks.create(kind, Vector2.ZERO, Vector2(0, 5), boss)
			var delay := 1.8 if kind == "gap_ring" else (1.4 if kind == "stamp" else 1.2)
			check(attack.delay == delay, "Attack warning time unchanged " + kind)
	var run := fresh()
	run.damage_player()
	check(run.data.health == 4.0 and run.data.invulnerable == 0.9, "Enemy hit damage and player invulnerability unchanged")


func execute() -> void:
	spawn_values()
	cleanup_timing()
	legacy_loads()
	dead_and_pending()
	attack_contract()
	var report := {
		"checks": checks, "failures": failures,
		"user_data": OS.get_user_data_dir(), "display": DisplayServer.get_name(),
		"scenarios": ["all nine cleanup boundaries", "resident and queued Boss health",
			"ordinary and elite controls", "current and checkpoint v3 conversion",
			"sleep and injury preservation", "repeated save/load", "dead and pending Bosses"]
	}
	var file := FileAccess.open(folder.path_join("enemy-balance-headless.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
