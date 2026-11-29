extends SceneTree
const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Protection = preload("res://full_game/paint_protection.gd")
const Coords = Protection.Coordinates
var checks := 0
var failures: Array[String] = []


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func arc(a: Vector2, b: Vector2, radius: float) -> float:
	return Coords.normal(a, radius).angle_to(Coords.normal(b, radius)) * radius


func _initialize() -> void:
	call_deferred("execute")


func execute() -> void:
	var run := Run.new()
	for seed_value in [12, 888, 5201]:
		run.new_run(seed_value)
		var nodes: Array = run.data.map_nodes
		for i in nodes.size():
			for j in range(i + 1, nodes.size()):
				var distance := arc(nodes[i].pos, nodes[j].pos, run.world_radius)
				if j == i + 1 or (i == 0 and j == 6):
					check(absf(distance - 44.0) < 0.001, "adjacent centres tangent on the surface")
				else:
					check(distance > 44.0, "non-neighbours disjoint")
	for boss in [false, true]:
		battle(run, boss)
	fire_boundary(run)
	navigation(run)
	two_tangent_zones(run)
	legacy_planet(run)
	print("SAFE_REGION checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)


func battle(run: Run, boss: bool) -> void:
	run.new_run(49)
	var other: Dictionary = run.data.map_nodes[1 if not boss else 5]
	run.data.restored.append({"pos": other.pos, "radius": 22.0, "id": other.id})
	run.data.planet_clears = 3
	run.data.node = run.data.map_nodes[6 if boss else 0]
	check(Fixture.open_node(run), "activate actual guard or resident Boss")
	var center: Vector2 = run.data.node.pos
	run.advance(0.1, false, func(_dt, _speed): return other.pos)
	var at: Vector2 = run.data.player
	check(absf(arc(center, at, run.world_radius) - 22.0) < 0.001, "movement clamps at the battle rim")
	check(absf(arc(other.pos, at, run.world_radius) - 22.0) < 0.001, "clamp reaches shared tangency")
	check(not run.spatial.player_sheltered(), "shared point belongs to ongoing battle")
	var hp: float = run.data.health
	run.damage_player()
	check(run.data.health == hp - 1, "active fighter takes damage at tangency")
	run.data.waves.clear()
	run.data.enemies.clear()
	run.complete_node()
	Fixture.finish_restoration(run)
	if not boss:
		run.choose_reward(-1, run.data.decision_id)
	check(run.data.phase == "explore" and run.spatial.player_sheltered(), "victory releases arena and protects rim")


func fire_boundary(run: Run) -> void:
	run.new_run(18)
	run.data.restored = [{"pos": Vector2.ZERO, "radius": 22.0, "id": 0}]
	run.data.player = Vector2(22.2, 0)
	var request := Run.EnemyConfig.spawn({"pos": Vector2(27, 0), "archetype": "hollow",
		"elite": false, "boss": false}, 1, "crown")
	var shooter := run.characters.create_enemy(request)
	shooter.grace = 0.0
	run.resolve_attack(shooter)
	check(run.data.hazards.size() == 1, "ranged enemy fires at exposed player")
	run.data.player = Vector2(21.9, 0)
	var hp: float = run.data.health
	for frame in 60:
		run.enemy_combat.tick_hazards(0.1)
	check(run.data.health == hp and run.data.hazards.is_empty(), "in-flight shot passes sheltered player unharmed")
	run.resolve_attack(shooter)
	check(run.data.hazards.is_empty(), "ranged enemy cannot acquire sheltered player")
	var slot: Dictionary = run.data.slots[0]
	slot.ai.pos = Vector2(24, 0)
	slot.active_cooldown = 0.0
	slot.attack_cooldown = 0.0
	var color: int = Run.C.SPECIES[slot.species].color
	var ultimate: String = run.combat.ColorUltimates.Rules.IDS[color]
	run.data.upgrades[ultimate] = 1
	run.data.color_ultimate_cooldowns = {ultimate: 0.0}
	run.pet_attacks()
	check(run.data.round == 0 and run.data.get("color_ultimate_round", 0) == 0,
		"player shelters outside pet, ordinary attacks, automatic skills and colour ultimate")
	run.data.player = Vector2(22.2, 0)
	run.pet_attacks()
	check(run.data.round == 2 and run.data.color_ultimate_round == 1, "all attacks resume outside")


func navigation(run: Run) -> void:
	run.new_run(700)
	run.data.restored = [{"pos": Vector2.ZERO, "radius": 22.0, "id": 0}]
	var mobs: Array[Dictionary] = []
	for i in 3:
		var request := Run.EnemyConfig.spawn({"pos": Vector2(-29, i), "archetype": "scraper",
			"elite": false, "boss": false}, 1, "crown")
		mobs.append(run.characters.create_enemy(request))
	run.data.player = Vector2(28.0, 0.0)
	var legal := true
	for frame in 650:
		var old: Vector2 = mobs[0].pos
		run.enemy_ai.move_enemy(mobs[0], 0.1)
		legal = legal and Protection.enemy_path(run.data, old, mobs[0].pos, run.world_radius)
	check(legal and mobs[0].pos.distance_to(run.data.player) < 1.0, "pursuer skirts the whole zone to reach player")
	run.data.player = Vector2.ZERO
	check(run.encounters.queue("charger", Vector2.ZERO), "spawn request deep inside a safe zone relocates")
	check(not Protection.restored(run.data, run.data.waves.back().pos, run.world_radius), "spawn warning lies outside")
	for frame in 650:
		for mob in mobs:
			run.enemy_ai.move_enemy(mob, 0.1)
	for mob in mobs:
		check(absf(Vector2(mob.pos).length() - 23.3) < 0.1, "enemy %s holds outside rim at %s" % [mob.id, mob.pos])
	check(mobs[0].pos.distance_to(mobs[1].pos) > 3 and mobs[1].pos.distance_to(mobs[2].pos) > 3,
		"enemies take distinct perimeter positions")


func two_tangent_zones(run: Run) -> void:
	run.new_run(700)
	for i in 2:
		var node: Dictionary = run.data.map_nodes[i]
		run.data.restored.append({"pos": node.pos, "id": node.id, "radius": 22.0})
	var a := Coords.normal(run.data.map_nodes[0].pos, run.world_radius)
	var b := Coords.normal(run.data.map_nodes[1].pos, run.world_radius)
	var start := Coords.planar(a.slerp(b, -0.65), run.world_radius)
	run.data.player = Coords.planar(a.slerp(b, 1.65), run.world_radius)
	var mob := run.characters.create_enemy(Run.EnemyConfig.spawn({"pos": start, "boss": false,
		"elite": false, "archetype": "charger"}, 1, "crown"))
	var legal := true
	for frame in 1400:
		var old: Vector2 = mob.pos
		run.enemy_ai.move_enemy(mob, 0.1)
		legal = legal and Protection.enemy_path(run.data, old, mob.pos, run.world_radius)
	check(legal and mob.pos.distance_to(run.data.player) < 1, "chase around two tangent restored zones")


func legacy_planet(run: Run) -> void:
	run.new_run(99)
	for node in run.data.map_nodes:
		node.erase("region_radius")
	check(Fixture.open_node(run), "legacy planet opens its existing guard battle")
	var center: Vector2 = run.data.node.pos
	run.data.player = center + center.normalized() * 28.0
	run.save_path = "user://safe-region-legacy.json"
	check(run.save_game() and run.load_game(), "old battle resumes with unchanged stele positions")
	check(run.data.node.pos == center and absf(arc(center, run.data.player, run.world_radius) - 10.0) < 0.001,
		"old battle outside the saved layout's rim is moved back inside")
	run.data.enemies.clear()
	run.data.waves.clear()
	run.complete_node()
	check(run.data.restored.back().radius == 10.0, "legacy planet settles its original radius")
