extends SceneTree
const Main = preload("res://full_game/main.gd")
const Lens = preload("res://通用组件/wide_lens.gd")
var game: Node3D
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAIL: ", label)


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = Main.new()
	game.injected_save_path = "user://tests/level-regions.json"
	game.simulation_enabled = false
	root.add_child(game)
	game.run.new_run(1517)
	game.menu_visible = false
	game.paused = false
	game.refresh_ui()
	await process_frame
	spawn_bounds()
	for size: Vector2i in [Vector2i(540, 960), Vector2i(960, 540)]:
		root.size = size
		await process_frame
		game._resize_display()
		game._restore_position()
		game.world.tick()
		projection_bounds()
	scene_models()
	combat_and_models()
	print("Level regions: ", checks, " checks, failures ", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func spawn_bounds() -> void:
	var run: RefCounted = game.run
	var d: Dictionary = run.data
	d.player = Vector2.ZERO
	d.enemies.clear()
	d.waves.clear()
	check(run.spatial.in_spawn_region(Vector2(run.spatial.SPAWN_ARC * game.radius, 0)), "inclusive spherical spawn boundary")
	check(not run.encounters.queue("hollow", Vector2(run.spatial.SPAWN_ARC * game.radius + 0.1, 0)), "outside spawn cap")
	var largest := 0.0
	var all_local := true
	for i in 100:
		var p: Vector2 = run.encounters.ambient_position()
		all_local = all_local and run.spatial.in_spawn_region(p)
		largest = maxf(largest, p.length())
	check(all_local and largest > 40, "natural samples reach outer region and stay local")
	d.player = Vector2(0, PI * game.radius - 0.1)
	var origin: Vector3 = game.world.normal(d.player)
	var polar_samples := true
	for i in 32:
		var p: Vector2 = run.encounters.ambient_position()
		var arc := origin.angle_to(game.world.normal(p)) * float(game.radius)
		polar_samples = polar_samples and arc >= 7.99 and run.spatial.in_spawn_region(p)
	check(polar_samples, "ambient ring remains metric near the antipode")
	d.player = Vector2.ZERO
	check(run.encounters.queue("hollow", Vector2(8, 0)), "local ambient wave queued")
	check(run.encounters.queue("shell", Vector2(-7, 0), true), "local guardian queued")
	d.player = Vector2(0, 85)
	for wave in d.waves:
		wave.warn = 0
	run._tick_waves(0.1)
	check(d.enemies.is_empty() and d.waves.size() == 2, "no distant birth or lost guardian")
	check(run.spatial.in_spawn_region(d.waves[0].pos) and d.waves[0].warn > 0, "ambient gets local warning")
	check(d.waves[1].pos == Vector2(-7, 0) and d.waves[1].warn > 0, "guardian keeps its entrance")
	d.player = Vector2.ZERO
	d.waves.clear()


func projection_bounds() -> void:
	var size: Vector2 = game.get_viewport().get_visible_rect().size
	var region: RefCounted = game.world.model_range
	for sample in [[Vector2(-0.10, 0.5), true], [Vector2(1.10, 0.5), true],
		[Vector2(1.14, 0.5), false], [Vector2(0.5, -0.03), true], [Vector2(0.5, 1.06), false]]:
		var ray := Lens.ray(game.camera, Vector2(sample[0]) * size, size)
		var center: Vector3 = game.camera.global_position + ray * 5.0
		check(region.contains(center, 0) == sample[1], "padded frustum %s at %s" % [sample[0], size])
	check(not region.contains(-game.player.position, 2.0), "planet hides far-side model")


func scene_models() -> void:
	var run: RefCounted = game.run
	var node: Dictionary = run.data.map_nodes[0]
	var id := "node:%d:0" % node.id
	var view: Node3D = game.world.paint_view
	check(not view.instances[id].visible and not view.textures.has(id), "distant stele skips dye texture work")
	var colors := {"0": 2}
	run.data.paint.surfaces[id] = {"colors": colors, "revision": 1}
	run.data.player = node.pos
	game._restore_position()
	game.world.tick()
	check(view.instances[id].visible and view.textures.get(id, {}).get("signature") == hash(colors),
		"model re-enters with current paint")
	run.data.player = Vector2.ZERO
	game._restore_position()
	game.world.tick()


func combat_and_models() -> void:
	var run: RefCounted = game.run
	var d: Dictionary = run.data
	var outside := Vector2.ZERO
	for i in 72:
		var point := Vector2.from_angle(i * TAU / 72) * 7.8
		if not run.spatial.enemy_on_screen(point):
			outside = point
			break
	check(not outside.is_zero_approx(), "offscreen fixture inside ranged reach")
	if outside.is_zero_approx():
		return
	run.encounters.queue("hollow", outside)
	d.waves.back().warn = 0
	run._tick_waves(0.1)
	var enemy: Dictionary = d.enemies.back()
	enemy.grace = 0.0
	enemy.clean = 99.0
	enemy.cooldown = 0.0
	game.world.tick()
	var actor: Node3D = game.world.actors["enemy_" + str(enemy.id)]
	check(actor.visible, "model prepared outside viewport before attack unlocks")
	check(not run.enemy_combat.start_attack(enemy), "direct scheduling requires viewport")
	run._tick_enemies(0.1)
	check(enemy.pos.distance_to(d.player) < outside.length() and d.hazards.is_empty(), "offscreen pursuit")
	enemy.pos = Vector2(0, -1)
	check(run.spatial.enemy_on_screen(enemy.pos), "enemy entered actual playfield")
	run._tick_enemies(0.01)
	check(d.hazards.size() == 1, "ranged attack started on entry")
	if d.hazards.is_empty():
		return
	var attack: Dictionary = d.hazards[0]
	var target: Vector2 = attack.target
	d.player = Vector2(0, 85)
	game._restore_position()
	game.world.tick()
	check(not actor.visible and not run.spatial.enemy_on_screen(enemy.pos), "model and caster leave view")
	var sampled: float = actor.sampled_time
	d.elapsed += 0.1
	game.world.tick_actors()
	check(actor.sampled_time == sampled, "culled body skips animation update")
	var center: Vector3 = game.world.position_on(enemy.pos) + game.camera.global_basis.y * 1.0
	var normal: Vector3 = game.camera.global_basis.z
	var contacted := false
	for y in range(-4, 5):
		for x in range(-4, 5):
			var p: Vector3 = center + game.camera.global_basis * Vector3(x, y, 0) * 0.2
			var hit: Dictionary = game.world.paint_view.actor_bridge.trace(p + normal, p - normal, 0)
			contacted = contacted or hit.get("actor", -1) == enemy.id
	check(contacted and not actor.visible, "offscreen body still accepts paint")
	run._tick_enemies(attack.delay + 0.02)
	check(attack.resolved and attack.target == target and not attack.get("cancelled", false),
		"leaving during windup preserves release and locked target")
	d.hazards.clear()
	d.player = Vector2.ZERO
	game._restore_position()
	game.world.tick()
	check(actor.visible and actor.sampled_time == d.elapsed, "returning model samples current state")
	enemy.archetype = "scraper"
	enemy.ai_state = "approach"
	enemy.cooldown = 0.0
	enemy.pos = Vector2(0, -3)
	check(run.spatial.enemy_on_screen(enemy.pos), "melee enemy already in playfield")
	run._tick_enemies(0.1)
	check(d.hazards.is_empty() and enemy.pos.length() < 3.0, "visible melee must approach")
	enemy.pos = Vector2(0, -1.5)
	run._tick_enemies(0.01)
	check(d.hazards.size() == 1, "melee starts within reach")
