extends SceneTree
## Round-trip the independent pigment, damage and automatic-skill clocks through real v3 IO.
const Run = preload("res://full_game/game_world.gd")
const State = preload("res://full_game/paint_state.gd")
var checks := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh() -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/battle-migration.json"
	run.new_run(161116)
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	return run


func payload(run: RefCounted) -> Dictionary:
	return Run.SaveRepository.Codec.payload(run.data, run.data, run.profile, run.settings)


func saved_clocks() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.facing = Vector2(0.6, -0.8)
	slot.active_cooldown = 3.25
	slot.attack_cooldown = 0.4
	var point := Vector2(11.25, 17.25)
	State.ground(run.paint_system, point, {"color": 2, "damage": 4.0,
		"source": int(slot.id), "round": 1})
	run.data.elapsed += 2.25
	State.tick_ground(run.paint_system, 2.25)
	check(is_equal_approx(run.sample(point).damage_life, 5.75), "damage clock advances independently")
	run.checkpoint = run.data.duplicate(true)
	check(run.save_game(), "new clocks save through v3 repository")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "new clocks load through guarded migration")
	for state in [loaded.data, loaded.checkpoint]:
		check(state.slots.size() == 1 and int(state.slots[0].id) == int(slot.id), "load retains roster identity")
		check(Vector2(state.slots[0].facing).is_equal_approx(slot.facing), "load retains starling facing")
		check(is_equal_approx(float(state.slots[0].active_cooldown), 3.25), "load retains skill time remaining")
		check(is_equal_approx(float(state.slots[0].attack_cooldown), 0.4), "load retains ordinary time remaining")
		var tile: Dictionary = state.ground["22,34"]
		check(tile.life == 0 and is_equal_approx(float(tile.damage_life), 5.75), "load keeps colour and damage clocks distinct")
	State.tick_ground(loaded.paint_system, 6.0)
	check(loaded.sample(point).damage == 0 and loaded.sample(point).color == 2,
		"damage expires after remaining time while saved colour stays")
	check(loaded.save_game() and loaded.load_game(), "expired damage can be saved and loaded")
	check(loaded.sample(point).damage == 0 and loaded.sample(point).damage_life == 0,
		"readback cannot restart expired ground damage")


func legacy_fields() -> void:
	var run := fresh()
	var point := Vector2(11.25, 17.25)
	State.ground(run.paint_system, point, {"color": 0, "damage": 4.0,
		"source": int(run.data.slots[0].id), "round": 1})
	var old := payload(run)
	for state in [old.run, old.checkpoint]:
		var slot: Dictionary = state.slots[0]
		slot.erase("active_cooldown")
		slot.erase("facing")
		slot.attack_direction = Vector2.RIGHT
		slot.used = true
		slot.behavior_override = {"attack_range_multiplier": 0.5}
		state.ground["22,34"].erase("damage_life")
		state.ground["22,34"].life = 2.5
		state.paint.bodies["-1"] = {"colors": {"0": 0}, "revision": 1}
		state.paint.bodies[str(int(slot.id))] = {"colors": {"0": 1}, "revision": 1}
		state.panel = "upgrades"
		state.upgrade_choices = [Run.C.upgrade_entry("life")]
		state.pending_levels = 0
	check(run.valid_save(old), "legacy optional fields remain accepted before migration")
	check(run._prepare_saved_payload(old), "legacy records migrate without publishing live state")
	for state in [old.run, old.checkpoint]:
		var slot: Dictionary = state.slots[0]
		check(slot.active_cooldown == 10 and slot.facing == Vector2.RIGHT,
			"legacy skills start one full cycle and retain known attack facing")
		check(slot.behavior_override.is_empty(), "retired range multiplier is removed")
		check(state.paint.bodies.is_empty(), "legacy friendly body masks are removed")
		check(state.ground["22,34"].life == 0 and state.ground["22,34"].damage_life == 2.5,
			"legacy damage preserves old remaining time without restarting")
		check(state.panel == "" and state.pending_levels == 1 and state.upgrade_choices.is_empty(),
			"retired-only pending offer retains its earned upgrade opportunity")


func legacy_stage_clocks() -> void:
	var run := fresh()
	var old := payload(run)
	old.run.slots[0].stage = 4
	old.run.slots[0].active_cooldown = 9.5
	old.checkpoint.slots[0].stage = 3
	old.checkpoint.slots[0].erase("active_cooldown")
	check(run.valid_save(old) and run._prepare_saved_payload(old), "previous full-cycle clocks stay valid")
	check(old.run.slots[0].stage == 3 and old.run.slots[0].active_cooldown == 8.0
		and old.checkpoint.slots[0].active_cooldown == 8.0,
		"old remaining time is capped and a missing clock starts at its current stage")
	check(run.data.effects.is_empty() and old.run.effects.is_empty(), "migration never starts or queues a skill")


func reject_bad_clocks() -> void:
	var run := fresh()
	var good := payload(run)
	for value in [-0.1, 10.1, INF]:
		var bad: Dictionary = good.duplicate(true)
		bad.run.slots[0].active_cooldown = value
		check(not run._prepare_saved_payload(bad), "invalid skill clock rejected before migration " + str(value))
	for value in [Vector2.ZERO, Vector2(2, 0), Vector2(INF, 0)]:
		var bad: Dictionary = good.duplicate(true)
		bad.run.slots[0].facing = value
		check(not run._prepare_saved_payload(bad), "invalid persisted facing rejected")
	State.ground(run.paint_system, Vector2(11.25, 17.25), {"color": 0, "damage": 4.0,
		"source": int(run.data.slots[0].id), "round": 1})
	good = payload(run)
	for value in [-0.1, 8.1, INF]:
		var bad: Dictionary = good.duplicate(true)
		bad.run.ground["22,34"].damage_life = value
		check(not run._prepare_saved_payload(bad), "invalid damage clock rejected before migration")
	check(run.data.slots[0].active_cooldown == 10 and run.data.slots.size() == 1,
		"rejected candidates cannot alter the live roster or timer")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	saved_clocks()
	legacy_fields()
	legacy_stage_clocks()
	reject_bad_clocks()
	print("BATTLE_MIGRATION ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
