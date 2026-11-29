extends SceneTree
## Legacy geometry is validated before migration, on both detached run and checkpoint.
const Run = preload("res://full_game/game_world.gd")
const Space = preload("res://full_game/paint_space.gd")
const State = preload("res://full_game/paint_state.gd")
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FAIL: ", label)


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	for fraction in [0.0, 0.5, 1.0]:
		legacy_roundtrip(fraction)
	invalid_samples()
	retired_v2()
	print("Stele geometry saves: ", checks, " checks; ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)


func fixture(fraction: float) -> RefCounted:
	var run := Run.new()
	run.saves.path = "user://tests/stele-save-" + str(fraction) + ".json"
	run.new_run(160011)
	run.data.spawn_clock = 10000.0
	run.data.paint.erase("surface_geometry")
	var old := Space.new()
	old.legacy_geometry = true
	old.retired_side_geometry = true
	old.ensure(run)
	for id in old.surfaces:
		var surface: Dictionary = old.surfaces[id]
		if int(surface.node) != int(run.data.node.id) and not str(id).begins_with("scene:0:house:-1:"):
			continue
		var colors := {}
		var geometry: RefCounted = surface.geometry
		for sample in geometry.positions.size():
			if fraction >= 1.0 or fraction > 0.0 and geometry.positions[sample].x < 0.0:
				colors[str(sample)] = 2
		if not colors.is_empty():
			run.data.paint.surfaces[id] = {"colors": colors, "revision": 7}
	State.ground(run.paint_system, Vector2(30.25, 30.25),
		{"color": 3, "damage": 0.0, "source": 1, "round": 0})
	run.checkpoint = run.data.duplicate(true)
	return run


func legacy_roundtrip(fraction: float) -> void:
	var original := fixture(fraction)
	var payload: Dictionary = Run.SaveRepository.Codec.payload(
		original.data, original.checkpoint, original.profile, original.settings)
	check(original.valid_save(payload), "valid old geometry accepted: " + str(fraction))
	check(original.saves.write(payload), "legacy test file saved: " + str(fraction))
	var restored := Run.new()
	restored.saves.path = original.saves.path
	check(restored.load_game(), "actual load migrates old geometry: " + str(fraction))
	if restored.data.is_empty():
		return
	for state in [restored.data, restored.checkpoint]:
		check(state.paint.surface_geometry == 2, "run/checkpoint geometry version advances")
		for key in ["node", "map_nodes", "enemies", "pending_reward", "ground", "mana", "crystal",
			"brush_stamps", "seed", "rng", "rng_seed", "reward_choices"]:
			if original.data.has(key):
				var before: Variant = original.data[key]
				var after: Variant = state[key]
				if key in ["seed", "rng"]:
					before = str(before)
					after = str(after)
				check(same_value(before, after), "migration preserves gameplay " + key)
		var space := Space.new()
		space.ensure_state(state, restored.world_radius)
		check(Run.PaintSave.valid_geometry(state, space), "all migrated indices are valid")
		check(not Run.PaintSave.has_retired_side_records(state), "old v1 side paint was retired")
		for part in 4:
			var id := "node:%d:%d" % [state.node.id, part]
			var count: int = state.paint.surfaces.get(id, {}).get("colors", {}).size()
			var total: int = space.surfaces[id].geometry.positions.size()
			if fraction == 0.0:
				check(count == 0, "unpainted old node remains unpainted")
			elif fraction == 1.0:
				check(count == total, "fully painted old part remains fully painted: " + str(part))
			else:
				check(count > 0 and count < total, "partially painted old part stays local: " + str(part))
	var first: Dictionary = restored.data.paint.surfaces.duplicate(true)
	var checkpoint: Dictionary = restored.checkpoint.paint.surfaces.duplicate(true)
	check(restored.save_game() and restored.load_game(), "migrated file supports actual save and reload")
	check(first == restored.data.paint.surfaces, "reloading migrated run is idempotent")
	check(checkpoint == restored.checkpoint.paint.surfaces, "reloading migrated checkpoint is idempotent")


func same_value(before: Variant, after: Variant) -> bool:
	if before is int and (after is int or after is float):
		return float(before) == float(after)
	if before is float and (after is int or after is float):
		return is_equal_approx(float(before), float(after))
	if typeof(before) != typeof(after):
		return false
	if before is Vector2 or before is Vector3:
		return before.is_equal_approx(after)
	if before is Dictionary:
		if before.size() != after.size():
			return false
		for key in before:
			if not after.has(key) or not same_value(before[key], after[key]):
				return false
		return true
	if before is Array:
		if before.size() != after.size():
			return false
		for index in before.size():
			if not same_value(before[index], after[index]):
				return false
		return true
	return before == after


func invalid_samples() -> void:
	var run := fixture(0.0)
	var old := Space.new()
	old.legacy_geometry = true
	old.ensure(run)
	var id := "node:%d:0" % run.data.node.id
	var bad := {str(old.surfaces[id].geometry.positions.size()): 2}
	run.data.paint.surfaces[id] = {"colors": bad, "revision": 1}
	var payload: Dictionary = Run.SaveRepository.Codec.payload(run.data, {}, run.profile, run.settings)
	check(not run.valid_save(payload), "out-of-range legacy sample rejected before migration")
	var before: Dictionary = payload.duplicate(true)
	check(not run._prepare_saved_payload(payload), "load preparation refuses invalid legacy indices")
	check(before == payload, "invalid old save remains untouched")
	run.data.paint.surface_geometry = 99
	check(not Run.PaintSave.valid(run.data), "unknown geometry version rejected")


func retired_v2() -> void:
	var run := Run.new()
	run.saves.path = "user://tests/retired-v2.json"
	run.new_run(160011)
	var space := Space.new()
	space.retired_side_geometry = true
	space.ensure(run)
	var node_id: int = int(run.data.node.id)
	var main_id := "node:%d:0" % node_id
	var tower_id := "scene:landing:0"
	var left_id := "scene:%d:house:-1:0" % node_id
	var right_id := "scene:%d:house:1:3" % node_id
	var keep := {"colors": {"0": 2}, "revision": 4}
	run.data.paint.surface_geometry = 2
	for id in [main_id, tower_id, left_id, right_id]:
		check(space.surfaces.has(id), "exact detached id: " + id)
		run.data.paint.surfaces[id] = keep.duplicate(true)
	run.checkpoint = run.data.duplicate(true)
	var payload: Dictionary = Run.SaveRepository.Codec.payload(run.data, run.checkpoint, run.profile, run.settings)
	check(run.valid_save(payload) and run.saves.write(payload), "old v2 with both sides accepted and saved")
	var loaded := Run.new()
	loaded.saves.path = run.saves.path
	check(loaded.load_game(), "actual v2 load accepts retired sides")
	if not loaded.data.is_empty():
		for state in [loaded.data, loaded.checkpoint]:
			check(state.paint.surfaces == {main_id: keep, tower_id: keep}, "only retired samples removed")
		check(loaded.save_game() and loaded.load_game(), "v2 load is idempotent after removal")
	for id in [left_id, "scene:%d:house:2:0" % node_id, "scene:%d:house:1:4" % node_id]:
		var bad := payload.duplicate(true)
		var sample: int = space.surfaces[left_id].geometry.positions.size() if id == left_id else 0
		bad.checkpoint.paint.surfaces[id] = {"colors": {str(sample): 2}, "revision": 1}
		var before := bad.duplicate(true)
		check(not run._prepare_saved_payload(bad) and before == bad, "invalid retired checkpoint record rejected unchanged: " + id)
