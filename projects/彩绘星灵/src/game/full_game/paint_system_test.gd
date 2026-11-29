extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const Protection = preload("res://full_game/paint_protection.gd")
const State = preload("res://full_game/paint_state.gd")
const Save = preload("res://full_game/paint_save.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FAIL: ", label)


func execute() -> void:
	var started := Time.get_ticks_msec()
	var run := Run.new()
	run.save_path = "user://tests/paint-system%s.json" % str(OS.get_cmdline_user_args()).sha256_text().substr(0, 8)
	DirAccess.make_dir_recursive_absolute("user://tests")
	run.new_run(1500)
	run.choose_starter(0)
	print("geometry prepared ms=", Time.get_ticks_msec() - started, " surfaces=", run.paint_system.space.surfaces.size())
	geometry_checks(run)
	protection_checks(run)
	save_checks(run)
	await playable_checks()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(run.save_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(run.save_path + suffix))
	print("Paint system: ", checks, " checks, ", failures.size(), " failures; ms=", Time.get_ticks_msec() - started)
	quit(0 if failures.is_empty() else 1)


func geometry_checks(run: RefCounted) -> void:
	var space: RefCounted = run.paint_system.space
	var node: Dictionary = run.data.node
	var surface: Dictionary = space.surfaces["node:%d:1" % node.id]
	var transform: Transform3D = surface.transform
	var start: Vector3 = transform * Vector3(0, 1, 5)
	var hit: Dictionary = space.trace(start, transform * Vector3(0, 1, -5))
	check(not hit.is_empty() and hit.surface == surface.id, "first wall hit across whole building")
	if hit.is_empty():
		return
	# Lower stele body narrows by 0.08 over 1.225 height; uniform scale cancels.
	var local_front := Vector3(0, 0.08, 1.225).normalized()
	check(hit.normal.dot(transform.basis * local_front) > 0.999, "outward collision normal")
	var color := int(node.schemes[0].color)
	var ink := {"color": color, "source": 1, "round": 0}
	State.apply_hit(run.paint_system, space, hit, ink, 0.6)
	var area := State.coverage(run.data, surface, color)
	check(area > 0 and area < surface.geometry.area, "local painted area")
	State.apply_hit(run.paint_system, space, hit, ink, 0.6)
	check(is_equal_approx(area, State.coverage(run.data, surface, color)), "same colour duplicate does not add area")
	ink.color = (color + 1) % 6
	State.apply_hit(run.paint_system, space, hit, ink, 0.6)
	check(State.coverage(run.data, surface, color) == 0, "overpaint subtracts old colour")
	check(is_equal_approx(area, State.coverage(run.data, surface, int(ink.color))), "overpaint preserves area")
	var record: Dictionary = run.data.paint.surfaces[surface.id]
	for id in record.colors:
		var index := int(id)
		check(surface.geometry.positions[index].z > 0.0
			and surface.geometry.normals[index].dot(local_front) > 0.999, "no back-face paint")
	var total := 0.0
	for part in 4:
		var part_surface: Dictionary = space.surfaces["node:%d:%d" % [node.id, part]]
		total += part_surface.geometry.area
		check(part_surface.geometry.area > 0, "part has exterior area")
	check(total > 50 and total < 65, "exterior area excludes interiors and bottom")
	check(not space.walk_clear(node.pos + Vector2(-5, 0), node.pos + Vector2(5, 0)), "building blocks movement")
	check(not run.ordinary_round(), "retired charge pulse cannot grant progress")
	print("exterior area=", total, " stamp=", area)


func protection_checks(run: RefCounted) -> void:
	var node: Dictionary = run.data.node
	run.data.restored.append({"id": node.id, "pos": node.pos, "radius": 10.0})
	check(Protection.restored(run.data, node.pos, run.world_radius), "restored center protected")
	check(not Protection.enemy_path(run.data, node.pos + Vector2(-15, 0), node.pos + Vector2(15, 0), run.world_radius), "crossing region blocked")
	check(not State.ground(run.paint_system, node.pos, {"color": 0}), "all ground entry blocked in recovery")
	run.level.restore_regions()
	for record in run.data.paint.surfaces.values():
		check(record.colors.is_empty(), "restore clears old building paint")
	check(Protection.immune({"dormant": true}), "dormant immunity")
	check(Protection.immune({"grace": 0.5}), "spawn immunity")
	check(Protection.immune({"invulnerable": 0.2}), "temporary immunity")
	check(not Protection.immune({"grace": 0.0}), "expired immunity")


func save_checks(run: RefCounted) -> void:
	check(Save.valid(run.data), "new paint schema valid")
	var p := Vector3(1.0, 2.0, 3.0)
	check(run.decode(run.encode(p)) == p, "3D vector round trip")
	check(run.decode({"_v3": [1, 2]}) == null, "malformed vector rejected")
	check(run.save_game(), "save new schema")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load new schema")
	check(loaded.data.paint.version == 1, "paint version restored")
	var invalid: Dictionary = run.data.duplicate(true)
	invalid.paint.projectiles = [{"pos": "bad"}]
	check(not Save.valid(invalid), "invalid projectile rejected")
	var legacy: Dictionary = run.data.duplicate(true)
	legacy.erase("paint")
	legacy.node.charge = 50.0
	State.migrate(legacy)
	check(legacy.node.charge == 0 and legacy.paint.surfaces.is_empty(), "legacy charge not forged into paint")


func playable_checks() -> void:
	var run := Run.new()
	run.new_run(1500)
	run.choose_starter(0)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--species="):
			run.data.slots = [run.instance(argument.trim_prefix("--species="))]
			run.paint_system.attach(run.data, run.world_radius, run.characters)
	run.data.spawn_clock = 100000.0
	run.data.health = 1000.0
	run.data.hero.attack_cooldown = 100000.0
	var center: Vector2 = run.data.node.pos
	run.data.enemies = []
	for i in 300:
		run.data.player = center + Vector2.from_angle(float(i) / 60.0 * 0.22) * 5.0
		run.tick(1.0 / 60.0)
	check(run.data.phase == "explore", "distant node does not open")
	check(run.data.paint.next_id == 1, "pets do not fire building projectiles")
	check(run.data.node.charge == 0.0, "pets do not coat buildings without enemies")
	run.data.player = center + Vector2(0, -2.8)
	for frame in 120:
		run.tick(1.0 / 60.0)
	check(run.data.phase == "battle", "approaching for two seconds opens without coating")
	for i in 12000:
		if run.data.node.cleared:
			break
		var angle := float(run.data.elapsed) * 0.22
		run.data.player = center + Vector2.from_angle(angle) * 5.0
		run.tick(1.0 / 60.0)
		if i % 1800 == 0:
			await process_frame
	check(run.data.node.cleared, "one pet completes first node with real brush attacks after proximity activation")
	check(not run.data.restored.is_empty(), "actual guard clearing restores region")
	print("first node completion seconds=", run.data.elapsed, " kills=", run.data.kills,
		" restored=", run.data.restored.size())
