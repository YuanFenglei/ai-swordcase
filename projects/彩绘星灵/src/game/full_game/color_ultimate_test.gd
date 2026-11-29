extends SceneTree
## Shared experience unlocks, per-colour cadence, geometry and persistent yellow field.
const Run = preload("res://full_game/game_world.gd")
const C = preload("res://full_game/catalog.gd")
const Rules = preload("res://full_game/color_ultimate_rules.gd")
const Presentation = preload("res://full_game/upgrade_presentation.gd")
const Save = preload("res://full_game/save_schema.gd")
const PATH := "user://tests/color-ultimate.json"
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


func fresh(species: Array) -> RefCounted:
	var run := Run.new()
	run.save_path = PATH
	run.new_run(111052)
	run.data.slots.clear()
	for name in species:
		add_slot(run, name)
	run.data.enemies.clear()
	run.data.waves.clear()
	run.data.node.obstacles.clear()
	run.data.spawn_clock = 10000.0
	return run


func add_slot(run: RefCounted, name: String) -> Dictionary:
	var slot: Dictionary = run.instance(name)
	run.characters.join(slot)
	slot.ai.pos = Vector2.ZERO
	slot.facing = Vector2.RIGHT
	slot.attack_cooldown = 1000.0
	slot.active_cooldown = 1000.0
	return slot


func add_enemy(run: RefCounted, point: Vector2, boss: bool = false) -> Dictionary:
	var enemy: Dictionary = run.characters.create_enemy({"archetype": "devourer" if boss else "scraper",
		"pos": point, "health": 100.0, "boss": boss, "elite": false, "encounter": false,
		"boss_health_version": 1})
	enemy.grace = 0.0
	enemy.entering = false
	return enemy


func observe(run: RefCounted) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	run.combat.color_ultimate_cast.connect(func(payload: Dictionary): events.append(payload))
	return events


func step(run: RefCounted, dt: float) -> void:
	run.data.elapsed += dt
	run.combat.tick_timers(dt)
	run.pet_attacks()


func choices() -> void:
	var run := fresh(["fox", "honey_squirrel", "ray"])
	for entry in C.UPGRADES:
		if entry.id not in Rules.IDS:
			run.data.upgrades[entry.id] = entry.max
	run.make_upgrades()
	check(run.data.upgrade_choices.is_empty(), "non-experience rewards cannot offer the new skills")
	run.skip_upgrade(run.data.decision_id)
	var previous_level := int(run.data.level)
	run.data.fragments.append({"id": run.characters.allocate_id(), "pos": run.data.player,
		"color": 5, "amount": run.data.xp_required})
	run.advance(0.1)
	check(run.data.level == previous_level + 1 and run.data.panel == "upgrades",
		"collecting fragments advances shared XP and opens the normal upgrade panel")
	var ids: Array = run.data.upgrade_choices.map(func(entry: Dictionary): return entry.id)
	check(ids.size() == 3 and Rules.IDS.all(func(id): return id in ids), "shared XP draws all eligible cards without duplicates")
	if not ids.has(Rules.IDS[0]):
		return
	var offer: Dictionary = C.upgrade_entry(Rules.IDS[0])
	check("红色" in Presentation.scope(offer) and "40秒" in Presentation.scope(offer), "card describes colour and automatic cadence")
	var decision := int(run.data.decision_id)
	check(not run.upgrade(ids.find(Rules.IDS[0]), decision - 1), "stale card does not consume this level")
	check(run.upgrade(ids.find(Rules.IDS[0]), decision), "XP card actually unlocks the shared skill")
	check(run.data.upgrades.get(Rules.IDS[0]) == 1 and not run.upgrade(0, decision), "cannot select the same XP decision twice")
	run.data.slots.remove_at(1)
	run.data.pending_levels = 1
	run.open_pending_upgrade()
	ids = run.data.upgrade_choices.map(func(entry: Dictionary): return entry.id)
	check(ids == [Rules.IDS[2]], "already unlocked and absent colours are not offered")


func cadence() -> void:
	var run := fresh(["fox", "fox", "ray"])
	var events := observe(run)
	var first := int(run.data.slots[0].id)
	run.data.slots.reverse()
	run.data.slots[1].active_cooldown = 10.0
	run.data.upgrades[Rules.IDS[0]] = 1
	step(run, 10.0)
	check(run.data.effects.size() == 1 and events.is_empty(), "existing 10-second skill is independent")
	run.data.slots[1].active_cooldown = 1000.0
	run.data.upgrades[Rules.IDS[2]] = 1
	step(run, 29.9)
	check(events.is_empty(), "red cannot fire before 40 active seconds")
	run.advance(0.1, true)
	run.data.panel = "upgrades"
	run.combat.tick_timers(20.0)
	run.pet_attacks()
	check(events.is_empty() and is_equal_approx(run.data.color_ultimate_cooldowns[Rules.IDS[0]], 0.1),
		"suspension and blocking panels freeze the shared clock")
	run.data.panel = ""
	step(run, 0.1)
	check(events.size() == 1 and events[0].color == 0 and events[0].source == first,
		"one red cast uses the lowest actor ID regardless of roster order")
	run.pet_attacks()
	check(events.size() == 1, "dispatching twice in a simulation step does not cast again")
	step(run, 10.0)
	check(events.size() == 2 and events[1].color == 2 and events[1].hits == 0
		and events[1].points.size() == 1, "blue has an independent clock and a target-free trace")
	run.data.slots.remove_at(2)
	step(run, 30.0)
	check(events.size() == 3 and events[2].color == 0 and events[2].source == run.data.slots[1].id,
		"another same-colour member takes over without resetting the clock")


func red_area() -> void:
	var run := fresh(["fox"])
	var events := observe(run)
	var center := add_enemy(run, Vector2(5, 0))
	var edge := add_enemy(run, Vector2(13, 0))
	var outside := add_enemy(run, Vector2(13.01, 0))
	var covered := add_enemy(run, Vector2(5, 3))
	var arriving := add_enemy(run, Vector2(7, 0))
	arriving.grace = 1.0
	run.data.node.obstacles = [{"pos": Vector2(5, 1.5), "radius": 0.5}]
	run.data.upgrades[Rules.IDS[0]] = 1
	step(run, 40.0)
	check(center.hp == 100.0 - Rules.RED_DAMAGE and edge.hp == center.hp, "red applies one hit throughout its 8 m area")
	check(outside.hp == 100.0 and covered.hp == 100.0 and arriving.hp == 100.0,
		"red respects radius, walls and entry immunity")
	check(events.size() == 1 and events[0].hits == 2 and events[0].radius == Rules.RED_RADIUS
		and events[0].center == center.pos and run.data.effects.is_empty() and run.data.ground.is_empty(),
		"red sends a detached impact payload without old brush effects or ground colour")


func blue_chain() -> void:
	var run := fresh(["ray"])
	var events := observe(run)
	var points := [Vector2(9, 0), Vector2(9, 2), Vector2(9, -2), Vector2(12, 3),
		Vector2(14, 3), Vector2(15, 0), Vector2(17, 3), Vector2(18.1, 0)]
	var enemies: Array[Dictionary] = []
	for point in points:
		enemies.append(add_enemy(run, point))
	run.data.enemies.reverse()
	run.data.upgrades[Rules.IDS[2]] = 1
	step(run, 40.0)
	check(events.size() == 1 and events[0].hits == 6, "blue chain is capped at six")
	if events.is_empty():
		return
	var chain: Array = events[0].points
	var previous := Vector2.ZERO
	var seen: Array[Vector2] = []
	for i in chain.size():
		var point: Vector2 = chain[i]
		check(point not in seen and point.length() <= Rules.BLUE_MAX_RANGE, "blue never repeats or jumps beyond 18 m")
		check(previous.distance_to(point) <= (Rules.BLUE_FIRST_RANGE if i == 0 else Rules.BLUE_JUMP_RANGE),
			"blue uses first-hit range and per-hop range")
		seen.append(point)
		previous = point
	check(chain.size() >= 2 and chain[1] == points[1], "equidistant blue jump breaks ties by enemy ID")
	check(enemies[0].hp == 100.0 - Rules.BLUE_DAMAGE and enemies.back().hp == 100.0, "blue deals actual damage and respects maximum reach")


func yellow_roundtrip() -> void:
	var run := fresh(["honey_squirrel"])
	var events := observe(run)
	var center := add_enemy(run, Vector2(4, 0))
	var pulled := add_enemy(run, Vector2(8, 0))
	var boss := add_enemy(run, Vector2(8, 1), true)
	var guarded := add_enemy(run, Vector2(8, 2))
	guarded.grace = 1.0
	run.data.upgrades[Rules.IDS[1]] = 1
	step(run, 40.0)
	check(events.size() == 1 and events[0].center == center.pos and events[0].duration == Rules.YELLOW_DURATION,
		"yellow starts one field at a fixed point")
	# Keep the old 10-second clocks in legal saved ranges after the fixture had suppressed casts.
	run.data.slots[0].active_cooldown = 10.0
	step(run, 0.5)
	check(pulled.pos == Vector2(6.75, 0) and pulled.hp == 100.0 - Rules.YELLOW_DAMAGE, "first pulse pulls and damages")
	check(boss.pos == Vector2(8, 1) and boss.hp == pulled.hp and guarded.hp == 100.0,
		"yellow does not pull bosses or affect protected entrants")
	var field: Dictionary = run.data.color_ultimate_field.duplicate(true)
	check(run.save_game(), "yellow run serializes")
	var loaded := Run.new()
	loaded.save_path = PATH
	if not loaded.load_game():
		check(false, "yellow run reloads")
		return
	var reloaded: Dictionary = loaded.data.color_ultimate_field
	check(reloaded.center == field.center and int(reloaded.round) == field.round and reloaded.remaining == 3.5
		and int(reloaded.pulses) == 1 and loaded.data.color_ultimate_cooldowns[Rules.IDS[1]] == 39.5,
		"save retains the field and the exact remaining cooldown")
	var after := observe(loaded)
	step(loaded, 0.49)
	var restored: Dictionary = loaded.characters.find_enemy(int(pulled.id))
	check(restored.hp == pulled.hp and after.is_empty(), "reloading neither repeats a pulse nor re-emits a cast")
	step(loaded, 3.01)
	check(not loaded.data.has("color_ultimate_field") and restored.hp == 100.0 - 8 * Rules.YELLOW_DAMAGE,
		"exactly eight pulses finish four seconds of field life")


func yellow_boundaries() -> void:
	var run := fresh(["honey_squirrel"])
	var source := add_enemy(run, Vector2(4, 0))
	var blocked := add_enemy(run, Vector2(8, 4))
	var protected := add_enemy(run, Vector2(8, 0))
	run.data.node.obstacles = [{"pos": Vector2(6, 2), "radius": 0.6}]
	run.data.restored = [{"id": -1, "pos": Vector2(7, 0), "radius": 0.3}]
	run.data.upgrades[Rules.IDS[1]] = 1
	step(run, 40.0)
	check(run.data.color_ultimate_field.center == source.pos, "yellow selects a reachable centre")
	run.advance(10.0, true)
	check(run.data.color_ultimate_field.remaining == Rules.YELLOW_DURATION, "suspension freezes an active field")
	step(run, 0.5)
	check(blocked.pos == Vector2(8, 4) and blocked.hp == 100.0, "wall blocks yellow pulse and pull")
	check(protected.pos == Vector2(8, 0) and protected.hp == 100.0 - Rules.YELLOW_DAMAGE,
		"restored boundary blocks forced movement without changing ordinary damage rules")
	run.data.planet += 1
	step(run, 0.5)
	check(not run.data.has("color_ultimate_field") and protected.hp == 100.0 - Rules.YELLOW_DAMAGE,
		"travel clears the previous planet's field before any further pulse")


func world_cadence() -> void:
	var run := fresh(["fox"])
	var events := observe(run)
	var brush_round := int(run.data.round)
	run.data.upgrades[Rules.IDS[0]] = 1
	for i in 399:
		run.advance(0.1)
	check(events.is_empty() and is_equal_approx(float(run.data.elapsed), 39.9),
		"normal gameplay advances the first cooldown without casting early")
	run.advance(0.1)
	check(events.size() == 1 and events[0].round == 1 and run.data.round == brush_round,
		"normal gameplay casts at 40 seconds without changing the legacy brush sequence")


func old_and_malformed_saves() -> void:
	var run := fresh(["fox"])
	run.data.slots[0].active_cooldown = 10.0
	check(Save.state(run.data, run.world_radius), "legacy v3 shape without new optional fields validates")
	run.data.color_ultimate_cooldowns = {Rules.IDS[0]: 40.1}
	check(not Save.state(run.data, run.world_radius), "save rejects excess cooldown")
	run.data.color_ultimate_cooldowns = {"unknown": 2.0}
	check(not Save.state(run.data, run.world_radius), "save rejects foreign colour keys")
	run.data.erase("color_ultimate_cooldowns")
	run.data.color_ultimate_field = {"center": Vector2.ZERO}
	check(not Save.state(run.data, run.world_radius), "save rejects incomplete field data")


func execute() -> void:
	choices()
	cadence()
	red_area()
	blue_chain()
	yellow_roundtrip()
	yellow_boundaries()
	world_cadence()
	old_and_malformed_saves()
	print("COLOR_ULTIMATE ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
