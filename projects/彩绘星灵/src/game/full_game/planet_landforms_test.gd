extends SceneTree
const Main = preload("res://full_game/main.tscn")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
var game: Node3D
var failures := 0
var output := ProjectSettings.globalize_path("res://../../_local/landforms").simplify_path()


func _initialize() -> void:
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func fresh(seed_value: int) -> void:
	game.ui_action("new_run", {"seed": seed_value})
	game.run.choose_starter(0)
	game.hud._resume()
	game.run.data.enemies.clear()
	game.run.data.waves.clear()
	game.world.tick()


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(output)
	for frame in 3:
		await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK, label)


func slope_site() -> Vector2:
	var terrain: RefCounted = game.run.paint_system.space.terrain
	var best := Vector2.ZERO
	var gain := 0.0
	for x in range(-28, 29, 2):
		for z in range(-28, 29, 2):
			var p := Vector2(x, z)
			var end := p + Vector2.RIGHT * 5.0
			if not game.run.paint_system.space.walk_clear(p, end):
				continue
			var rise: float = terrain.position(end).length() - terrain.position(p).length()
			if rise > gain and game.run.spatial.constrain_motion(p, end).is_equal_approx(end):
				best = p
				gain = rise
	check(gain > 0.45, "fixture includes an uphill route")
	print("UPHILL rise=", gain, " over 5 chart metres at ", best)
	return best


func check_traversal(origin: Vector2, slot: Dictionary, enemy: Dictionary) -> void:
	var run: RefCounted = game.run
	var terrain: RefCounted = run.paint_system.space.terrain
	var previous := origin
	var triangles: TriangleMesh = game.planet.mesh.generate_triangle_mesh()
	for i in 11:
		var point := origin + Vector2.RIGHT * float(i) * 0.5
		run.data.player = run.spatial.player_motion(previous, point)
		slot.ai.pos = run.spatial.constrain_motion(previous, point)
		enemy.pos = run.spatial.constrain_enemy_motion(previous, point)
		game._restore_position()
		game.world.tick()
		var ground: Vector3 = terrain.position(point)
		var up := ground.normalized()
		var hit := triangles.intersect_segment(ground + up, ground - up)
		check(not hit.is_empty() and ground.distance_to(hit.position) < 0.02, "feet match rendered triangle surface")
		var pet: Node3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]]
		var foe: Node3D = game.world.actors["enemy_" + str(enemy.id)]
		check(game.player.position.distance_to(ground) < 0.002, "player on slope")
		check(pet.position.distance_to(terrain.position(point, 0.02)) < 0.002, "pet on slope")
		check(foe.position.distance_to(ground) < 0.002, "enemy on slope")
		previous = point


func check_joystick_climb(origin: Vector2) -> void:
	game.run.data.player = origin
	game.run.data.spawn_clock = 10000.0
	game._restore_position()
	var start: Vector3 = game.player.position
	var target: Vector3 = game.world.position_on(origin + Vector2.RIGHT * 5.0)
	for tick in 90:
		if game.player.position.distance_to(target) <= 0.10:
			break
		var direction: Vector3 = game.player.position.direction_to(target)
		var view: Basis = game.surface_frame * Basis(Vector3.UP, game.yaw)
		game.joystick.direction = Vector2(direction.dot(view.x), direction.dot(view.z)).normalized()
		game._physics_process(1.0 / 60.0)
	game.joystick.direction = Vector2.ZERO
	check(game.player.position.distance_to(target) <= 0.10, "joystick reaches uphill destination")
	check(game.player.position.length() - start.length() > 0.45, "joystick climbs actual slope")
	check(game.player.position.distance_to(game.world.position_on(game.run.data.player)) < 0.002,
		"accepted joystick motion follows height field")


func check_attacks(origin: Vector2, slot: Dictionary, enemy: Dictionary) -> void:
	var run: RefCounted = game.run
	var terrain: RefCounted = run.paint_system.space.terrain
	slot.ai.pos = origin
	enemy.pos = origin + Vector2.RIGHT * 5.0
	run.data.player = origin + Vector2(1.5, 1.5)
	game._restore_position()
	game.world.tick()
	run.release_brush(slot, Vector2.RIGHT, enemy.pos)
	var release: Dictionary = run.data.effects.back()
	for i in 22:
		run.data.elapsed += 0.025
		run._tick_paint(0.025)
	var hits := 0
	for hit in release.get("impacts", []):
		if hit.surface == "ground":
			var up: Vector3 = hit.position.normalized()
			check(absf(hit.position.length() - game.radius - terrain.height(up)) < 0.003, "pet paint contacts slope")
			hits += 1
	check(hits > 0 and not run.data.ground.is_empty(), "pet actually deposits paint")
	var attack := preload("res://full_game/enemy_attacks.gd").create("shot", enemy.pos, origin)
	attack.id = 919
	attack.owner = enemy.id
	attack.age = attack.delay + 0.35
	run.data.hazards.append(attack)
	game.world.tick()
	var node: MeshInstance3D = game.world.enemy_fx.nodes["attack_919"]
	var vertices: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var min_y := INF
	var max_y := -INF
	for v in vertices:
		if v.length() < 1.0:
			continue
		var height: float = terrain.height(v.normalized())
		check(absf(v.length() - game.radius - height - 0.02) < 0.002, "shot and warning follow ground")
		min_y = minf(min_y, height)
		max_y = maxf(max_y, height)
	check(max_y - min_y > 0.35, "shot spans different elevations")
	game.hud.hide()
	await capture("uphill-attack")
	if DisplayServer.get_name() != "headless":
		await capture_profile(origin)


func capture_profile(origin: Vector2) -> void:
	# Inspect the foot points in profile as well as through the normal gameplay camera.
	var mid := origin + Vector2.RIGHT * 2.5
	var ground: Vector3 = game.world.position_on(mid)
	var up := ground.normalized()
	var along: Vector3 = ground.direction_to(game.world.position_on(mid + Vector2.RIGHT))
	game.camera.position = ground + along.cross(up).normalized() * 10.0 + up * 2.6
	game.camera.look_at(ground + up * 0.85, up)
	game.camera.h_offset = 0
	game.camera.v_offset = 0
	game.WideLens.face_camera(game.hero.sprite, game.camera)
	game.world.align_actors()
	for material in game.world.style.environment_materials:
		material.set_shader_parameter("restoration_override", 1.0)
	await capture("slope-profile")


func check_rock() -> void:
	var run: RefCounted = game.run
	var space: RefCounted = run.paint_system.space
	var site: Vector2 = space.terrain.rock_points[0]
	var base := Coordinates.frame(site, game.radius)
	var before := Coordinates.planar(base * Vector3(0, 0, 3.5), game.radius)
	var after := Coordinates.planar(base * Vector3(0, 0, -3.5), game.radius)
	check(run.spatial.player_motion(before, after) != after, "rock stops player")
	check(run.spatial.constrain_motion(before, after) != after, "rock stops pet")
	check(run.spatial.constrain_enemy_motion(before, after) != after, "rock stops enemy")
	check(not run.spatial.enemy_attack_clear(before, after), "rock stops enemy fire")
	check(not run.spatial.line_clear(before, after), "rock breaks pet sight")
	var hit: Dictionary = space.trace(space.terrain.position(before, 0.75), space.terrain.position(after, 0.75), 0, false)
	check(str(hit.get("surface", "")).begins_with("scene:rock:"), "projectile hits visible rock geometry")
	run.data.player = site + Vector2(0, 5)
	game._restore_position()
	game.world.tick()
	for material in game.world.style.environment_materials:
		material.set_shader_parameter("restoration_override", 1.0)
	await capture("rock-and-slope")
	run.data.player = site - Vector2(0, 1.85)
	game._restore_position()
	game.world.tick()
	await capture("rock-foreground")


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = Main.instantiate()
	game.injected_save_path = "user://tests/planet-landforms.json"
	root.add_child(game)
	game.set_physics_process(false)
	fresh(1500)
	var mesh: Mesh = game.planet.mesh
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var signature := hash(vertices)
	var terrain: RefCounted = game.run.paint_system.space.terrain
	var low := INF
	var high := 0.0
	for v in vertices:
		low = minf(low, v.length() - game.radius)
		high = maxf(high, v.length() - game.radius)
	check(low >= -0.0001 and high <= terrain.MAX_HEIGHT + 0.001, "only positive relief")
	check(terrain.rock_points.size() == 3, "three rare solid rocks")
	var origin := slope_site()
	check_joystick_climb(origin)
	game.run.data.player = origin
	game.run.encounters.queue("charger", origin + Vector2.RIGHT * 5.0)
	game.run.data.waves.back().warn = 0.0
	game.run._tick_waves(0.01)
	var enemy: Dictionary = game.run.data.enemies.back()
	enemy.entering = false
	enemy.grace = 0.0
	var slot: Dictionary = game.run.instance("fox")
	game.run.data.slots = [slot]
	check_traversal(origin, slot, enemy)
	await check_attacks(origin, slot, enemy)
	await check_rock()
	check(game.planet.mesh == mesh, "approaching rock never rebuilds or lowers terrain")
	fresh(8024)
	check(hash(game.planet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]) != signature, "seed changes hills")
	fresh(1500)
	check(hash(game.planet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]) == signature, "replayable hills")
	game.queue_free()
	await process_frame
	print("TERRAIN height=", low, "..", high, " failures=", failures)
	quit(int(failures > 0))
