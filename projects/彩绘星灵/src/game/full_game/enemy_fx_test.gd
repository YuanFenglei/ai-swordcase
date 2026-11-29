extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Director = preload("res://full_game/enemy_director.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const Attacks = preload("res://full_game/enemy_attacks.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var anchor_measurements: Array[Dictionary] = []
var game
var frames_dir := "res://../../_local/enemy-fx-frames"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh() -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/enemy_fx_rules.json"
	run.new_run(851)
	# This fixture isolates portal births; resident Boss behavior has its own test.
	run.data.enemies.clear()
	run.data.player = Vector2(0, 4)
	run.data.firing = false
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	run.attack_visible = func(_point): return true
	return run


func birth(run: RefCounted, kind: String) -> Dictionary:
	run.encounters.queue(kind, Vector2.ZERO)
	run.data.waves.back().warn = 0.0
	run._tick_waves(0.01)
	return run.data.enemies.back()


func rules() -> void:
	for kind in Director.NORMAL + Director.ELITES + Director.BOSSES:
		var run := fresh()
		run.encounters.queue(kind, Vector2.ZERO)
		run._tick_waves(0.4)
		check(
			run.data.enemies.is_empty() and run.data.waves[0].warn > 0,
			kind + " portal opens before enemy exists"
		)
		run._tick_waves(0.4)
		run._tick_waves(0.01)
		var enemy: Dictionary = run.data.enemies[0]
		var hp: float = enemy.hp
		var clean: float = enemy.clean
		var cooldown: float = enemy.cooldown
		check(
			Entry.emerging(enemy) and enemy.ai_state == "spawning", kind + " birth starts inactive"
		)
		check(not run.enemy_combat.start_attack(enemy), kind + " direct attack scheduling rejected")
		run.encounters.summon(enemy)
		check(run.data.waves.is_empty(), kind + " cannot summon during entry")
		run.damage_enemy(enemy, 9999, 0)
		check(
			enemy.hp == hp and enemy.colors == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
			kind + " direct damage cannot paint or kill"
		)
		run.paint(
			"circle", Vector2.ZERO, Vector2.UP, 1, 9999, 9999, 8, -1, true, {"target_distance": 0.0}
		)
		run._tick_paint(0.7)
		run.data.ground["0,0"] = {"pos": Vector2.ZERO, "color": 0, "damage": 9999.0, "life": 10.0}
		run._tick_ground_damage(2.0)
		check(
			enemy.hp == hp and enemy.dot == 0.0 and run.data.kills == 0,
			kind + " active brush and ground DOT blocked"
		)
		for i in 9:
			run._tick_enemies(0.1)
		check(
			(
				enemy.pos == Vector2.ZERO
				and enemy.age == 0.0
				and enemy.clean == clean
				and enemy.cooldown == cooldown
			),
			kind + " all AI clocks and movement frozen"
		)
		check(
			Entry.emerging(enemy) and run.data.hazards.is_empty(),
			kind + " closing phase remains protected"
		)
		run.damage_enemy(enemy, 9999, 0)
		check(enemy.hp == hp, kind + " closing gate remains invulnerable")
		run._tick_enemies(0.11)
		check(
			not Entry.locked(enemy) and enemy.ai_state == "approach", kind + " close activates AI"
		)
		run.damage_enemy(enemy, 1, 0)
		check(enemy.hp == hp - 1, kind + " damage resumes after close")
		run._tick_enemies(0.1)
		check(enemy.age > 0 and enemy.clean < clean, kind + " AI resumes on next tick")
	var run := fresh()
	var enemy := birth(run, "charger")
	run._tick_enemies(0.45)
	var remaining: float = enemy.grace
	check(run.save_game(), "save during emergence")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "restore emergence checkpoint")
	var copy: Dictionary = restored.data.enemies[0]
	check(
		(
			is_equal_approx(copy.grace, remaining)
			and copy.ai_state == "spawning"
			and Entry.emerging(copy)
		),
		"save resumes exact portal and protected state"
	)
	restored.damage_enemy(copy, 9999, 0)
	check(copy.hp == enemy.hp, "restored birth remains invulnerable")
	var payload := {"profile": run.profile, "run": run.data.duplicate(true)}
	payload.run.enemies[0].grace = -1.0
	check(not run.valid_save(payload), "malformed negative birth clock rejected")
	payload.run.enemies[0].grace = 50.0
	check(not run.valid_save(payload), "malformed endless birth clock rejected")
	copy.erase("entering")
	copy.grace = 0.0
	Director.initialize(copy)
	check(copy.ai_state == "approach", "legacy enemies without entry flag remain supported")
	# Moving onto an opening gate relocates the queue and restarts its opening.
	run = fresh()
	run.encounters.queue("scraper", run.data.player)
	run.data.waves[0].warn = 0.0
	run._tick_waves(0.1)
	check(
		(
			run.data.enemies.is_empty()
			and run.data.waves[0].warn == 0.8
			and run.data.waves[0].pos.distance_to(run.data.player) > 3.0
		),
		"unsafe birth relocates with a full fresh opening"
	)


func draw_frame(path: String = "") -> Image:
	game.hud._resume()
	game.world.tick()
	game.refresh_ui()
	for i in 3:
		await process_frame
		game.hud._resume()
	# Read the current frozen fixture even if the desktop occludes its window.
	RenderingServer.force_draw(false)
	var result := root.get_texture().get_image()
	if not path.is_empty():
		check(
			result.save_png(ProjectSettings.globalize_path(path)) == OK,
			"capture " + path.get_file()
		)
		captures.append(path)
	return result


func scene_checks() -> void:
	var run = game.run
	run.data.player = Vector2(0, 4)
	var enemy := birth(run, "charger")
	enemy.pos = Vector2(0, -1.0)
	game.world.tick()
	var actor = game.world.actors["enemy_" + str(enemy.id)]
	check(not actor.visible, "enemy initially hidden inside gate")
	run._tick_enemies(0.3)
	game.world.tick()
	check(
		actor.visible and actor.position.length() > game.radius + 0.8, "enemy jumps above surface"
	)
	check(
		actor.sprite.global_basis.get_scale().is_equal_approx(actor.scale),
		"jump stretch applied exactly once to billboard"
	)
	check(not actor.label.visible, "protected entry does not show active health label")
	var fx = game.world.enemy_fx
	var key := "birth_" + str(enemy.id)
	check(fx.nodes.has(key), "birth portal replaces spawn disc")
	check_ink_splash(fx.nodes[key], enemy)
	var vertices: PackedVector3Array = fx.nodes[key].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var surface_valid := true
	for vertex in vertices:
		if vertex.length() > 0.1:
			var ground: float = game.radius + run.paint_system.space.terrain.height(vertex.normalized())
			surface_valid = surface_valid and absf(vertex.length() - ground - 0.02) < 0.001
	check(surface_valid, "portal conforms to spherical ground")
	var before: Dictionary = run.data.duplicate(true)
	var transform: Transform3D = actor.transform
	for i in 10:
		game.world.tick()
	check(
		run.data == before and actor.transform == transform,
		"rendering does not advance state or animation"
	)
	game.simulation_enabled = true
	game.set_paused(true)
	for i in 10:
		game._physics_process(0.1)
	check(is_equal_approx(enemy.grace, 0.7), "actual scene pause freezes emergence")
	game.simulation_enabled = false
	game.set_paused(false)
	run._tick_enemies(0.71)
	game.world.tick()
	check(
		not fx.nodes.has(key) and actor.visible and not actor.label.visible,
		"closed gate removed and actor active"
	)
	check(
		actor.sprite.global_basis.get_scale().is_equal_approx(Vector3.ONE),
		"landing restores undistorted artwork scale"
	)
	for kind in ["stamp", "fan", "heavy_fan", "dash", "shot", "gap_ring"]:
		var attack := Attacks.create(kind, Vector2(0, -3), Vector2(0, 4))
		attack.id = 900
		attack.owner = enemy.id
		attack.age = attack.delay * 0.5
		run.data.hazards = [attack]
		game.world.tick()
		var node: MeshInstance3D = fx.nodes.attack_900
		var mesh_id := node.mesh.get_instance_id()
		check(
			node.material_override.get_shader_parameter("progress") == 0.5,
			kind + " fill shares damage clock"
		)
		attack.age = attack.delay
		game.world.tick()
		check(
			node.material_override.get_shader_parameter("progress") == 1.0,
			kind + " fully filled at damage boundary"
		)
		check(
			node.mesh.get_instance_id() == mesh_id,
			kind + " animated without rebuilding static geometry"
		)
	run.data.hazards = []
	run.data.enemies = []
	game.world.tick()
	check(fx.nodes.is_empty(), "cancelled/dead events release display nodes")


func check_ink_splash(gate: MeshInstance3D, enemy: Dictionary) -> void:
	var splash := gate.get_node_or_null("InkSplash") as MeshInstance3D
	check(is_instance_valid(splash) and splash.visible, "ink lifts around the emerging enemy")
	if not is_instance_valid(splash):
		return
	var mat: ShaderMaterial = splash.material_override
	var phase := float(mat.get_shader_parameter("release"))
	check(is_equal_approx(phase, Entry.age(enemy) / Entry.LAND_TIME), "ink samples the jump clock")
	var settings: Dictionary = game.run.settings
	var saved_low: bool = settings.low_fx
	var saved_flash: bool = settings.reduce_flash
	settings.low_fx = true
	settings.reduce_flash = true
	game.world.tick()
	check(mat.get_shader_parameter("low_fx") and mat.get_shader_parameter("reduce_flash"),
		"entry splash reads both accessibility settings")
	check(is_equal_approx(float(mat.get_shader_parameter("release")), phase),
		"changing quality preserves the current ink silhouette phase")
	settings.low_fx = saved_low
	settings.reduce_flash = saved_flash
	game.world.tick()


func mesh_origin(node: MeshInstance3D) -> Vector3:
	# Recover the rendered UV origin from real mesh triangles, not the FX helper.
	var arrays := node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(0, vertices.size(), 3):
		var a := uvs[i]
		var b := uvs[i + 1]
		var c := uvs[i + 2]
		var area := (b - a).cross(c - a)
		if absf(area) < 0.000001:
			continue
		var weights := Vector3(b.cross(c), c.cross(a), a.cross(b)) / area
		if weights.x >= -0.00001 and weights.y >= -0.00001 and weights.z >= -0.00001:
			return (
				node.global_transform
				* (
					vertices[i] * weights.x
					+ vertices[i + 1] * weights.y
					+ vertices[i + 2] * weights.z
				)
			)
	return Vector3.INF


func anchor_checks() -> void:
	var saved: Dictionary = game.run.data.duplicate(true)
	var manifest: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://full_game/art/enemies/manifest.json")
	)
	var anchor := Vector2(manifest.anchor[0], manifest.anchor[1])
	var cell := Vector2(manifest.cell[0], manifest.cell[1])
	for resolution in [Vector2i(540, 960), Vector2i(360, 800)]:
		root.size = resolution
		await process_frame
		game.update_camera(0, true)
		for kind in Director.NORMAL + Director.ELITES + Director.BOSSES:
			var aligned := true
			var worst := 0.0
			var enemy := {
				"id": 940,
				"archetype": kind,
				"pos": Vector2(0, -3),
				"hp": 100.0,
				"max_hp": 100.0,
				"boss": kind in Director.BOSSES,
				"elite": kind in Director.ELITES,
				"ai_state": "attack",
				"attack": 0.6
			}
			game.run.data.enemies = [enemy]
			game.run.data.waves = []
			game.run.data.effects = []
			# Different shapes originate from the same foot point in all four views.
			for facing in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
				for attack_kind in ["fan", "dash", "shot", "gap_ring"]:
					enemy.facing = facing
					var attack := Attacks.create(
						attack_kind, enemy.pos, enemy.pos + facing * 5.0, enemy.boss
					)
					attack.id = 941
					attack.owner = enemy.id
					attack.age = 0.6
					game.run.data.hazards = [attack]
					game.world.tick()
					var sprite: Sprite3D = game.world.actors.enemy_940.sprite
					var bounds := sprite.get_aabb()
					var foot_local := Vector3(
						bounds.position.x + bounds.size.x * anchor.x / cell.x,
						bounds.end.y - bounds.size.y * anchor.y / cell.y,
						0
					)
					var foot := sprite.global_transform * foot_local
					var origin := mesh_origin(game.world.enemy_fx.nodes.attack_941)
					var gap: float = game.camera.unproject_position(foot).distance_to(
						game.camera.unproject_position(origin)
					)
					worst = maxf(worst, gap)
					aligned = (
						aligned
						and foot.distance_to(game.world.position_on(enemy.pos)) < 0.001
						and gap < 1.0
					)
					if (
						kind == "charger"
						and facing == Vector2.RIGHT
						and attack_kind == "fan"
						and DisplayServer.get_name() != "headless"
					):
						await draw_frame(
							"res://full_game/evidence/enemy-fx-foot-anchor-%d.png" % resolution.x
						)
			check(
				aligned,
				(
					kind
					+ " warning starts within one screen pixel of atlas foot at "
					+ str(resolution.x)
					+ " (worst %.3fpx)" % worst
				)
			)
			anchor_measurements.append(
				{"archetype": kind, "width": resolution.x, "max_error_pixels": worst}
			)
	game.run.data = saved
	root.size = Vector2i(540, 960)
	await process_frame
	game.update_camera(0, true)
	game.world.tick()


func visuals() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var run = game.run
	run.data.player = Vector2.ZERO
	game._restore_position()
	run.data.enemies = []
	run.data.waves = []
	run.data.hazards = []
	run.data.effects = []
	run.data.ground = {}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(frames_dir))
	run.data.player = Vector2(0, 4)
	var enemy := birth(run, "charger")
	enemy.pos = Vector2(0, -2.4)
	run.data.player = Vector2.ZERO
	game._restore_position()
	run.message = "时空门展开 → 跃出 → 收拢 → 激活"
	for i in 29:
		var t := float(i) * 0.075
		if t < Entry.OPEN_TIME:
			run.data.enemies = []
			run.data.waves = [
				{
					"pos": enemy.pos,
					"warn": Entry.OPEN_TIME - t,
					"time": 0.0,
					"spawned": false,
					"boss": false,
					"elite": false
				}
			]
		else:
			run.data.waves = []
			run.data.enemies = [enemy]
			enemy.grace = maxf(0.0, Entry.EXIT_TIME - (t - Entry.OPEN_TIME))
			Director.initialize(enemy)
		var frame := await draw_frame()
		frame.save_png(ProjectSettings.globalize_path(frames_dir.path_join("portal-%02d.png" % i)))
		if i in [5, 13, 19, 23, 28]:
			var path := "res://full_game/evidence/enemy-fx-portal-%02d.png" % i
			check(
				frame.save_png(ProjectSettings.globalize_path(path)) == OK, "portal phase " + str(i)
			)
			captures.append(path)
	for kind in ["stamp", "fan", "heavy_fan", "dash", "shot", "gap_ring"]:
		var attack := Attacks.create(kind, Vector2(0, -4), Vector2(0, 0))
		attack.id = 999
		attack.owner = enemy.id
		run.data.hazards = [attack]
		run.message = "危险范围：描边 → 填充蓄力 → 释放"
		var first: Image
		for i in 26:
			attack.age = (
				attack.delay * float(i) / 15.0
				if i <= 15
				else attack.delay + attack.duration * float(i - 15) / 10.0
			)
			var frame := await draw_frame()
			if i == 0:
				first = frame
			frame.save_png(
				ProjectSettings.globalize_path(frames_dir.path_join(kind + "-%02d.png" % i))
			)
			if i == 12:
				var path: String = "res://full_game/evidence/enemy-fx-" + kind + ".png"
				check(frame.save_png(ProjectSettings.globalize_path(path)) == OK, "warning " + kind)
				captures.append(path)
			if i == 15:
				check(
					first.get_data() != frame.get_data(),
					kind + " GPU pixels animate with fill clock"
				)
		run.data.hazards = []
		game.world.tick()
	run.settings.low_fx = true
	run.settings.reduce_flash = true
	root.size = Vector2i(360, 800)
	await process_frame
	game.update_camera(0, true)
	enemy.clean_warn = 0.25
	await draw_frame("res://full_game/evidence/enemy-fx-clean-low-360.png")


func gpu_footprints() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 30
	camera.position.z = 20
	camera.current = true
	viewport.add_child(camera)
	var node := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv in [
		Vector2(-15, -15),
		Vector2(15, -15),
		Vector2(15, 15),
		Vector2(-15, -15),
		Vector2(15, 15),
		Vector2(-15, 15)
	]:
		mesh.surface_set_uv(uv)
		mesh.surface_add_vertex(Vector3(uv.x, uv.y, 0))
	mesh.surface_end()
	node.mesh = mesh
	viewport.add_child(node)
	for kind in ["stamp", "fan", "heavy_fan", "dash", "shot", "gap_ring"]:
		var attack := Attacks.create(kind, Vector2.ZERO, Vector2(0, 4), true)
		attack.id = 950
		attack.owner = 1
		attack.age = attack.delay * 0.8
		game.run.data.hazards = [attack]
		game.world.tick()
		node.material_override = game.world.enemy_fx.nodes.attack_950.material_override.duplicate()
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var pixels := viewport.get_texture().get_image()
		var origin: Vector2 = attack.target if kind == "stamp" else attack.origin
		var side := Vector2(-attack.direction.y, attack.direction.x)
		var matches := true
		var inside_count := 0
		var outside_count := 0
		for y in range(6, 250, 6):
			for x in range(6, 250, 6):
				var p := (
					Vector2((float(x) + 0.5) / 256.0 - 0.5, 0.5 - (float(y) + 0.5) / 256.0) * 30.0
				)
				var point: Vector2 = origin + side * p.x + Vector2(attack.direction) * p.y
				var expected := Attacks.footprint(attack, point)
				var stable := true
				for offset in [
					Vector2(0.16, 0), Vector2(-0.16, 0), Vector2(0, 0.16), Vector2(0, -0.16)
				]:
					stable = stable and Attacks.footprint(attack, point + offset) == expected
				if stable:
					matches = matches and (pixels.get_pixel(x, y).a > 0.05) == expected
					if expected:
						inside_count += 1
					else:
						outside_count += 1
		check(
			matches and inside_count > 0 and outside_count > 0,
			kind + " GPU alpha agrees with authoritative damage footprint away from antialias edge"
		)
	await projectile_contrast(viewport, camera, node)
	viewport.queue_free()
	game.run.data.hazards = []
	game.world.tick()
	await process_frame


func projectile_contrast(viewport: SubViewport, camera: Camera3D, node: MeshInstance3D) -> void:
	var shot := Attacks.create("shot", Vector2.ZERO, Vector2.DOWN)
	shot.id = 951
	shot.owner = 1
	shot.age = shot.delay + 1.0
	game.run.data.hazards = [shot]
	var center := Attacks.projectile_position(shot, shot.age)
	camera.position.y = center.y
	camera.size = 8.0
	game.world.tick()
	node.material_override = game.world.enemy_fx.nodes.attack_951.material_override
	await RenderingServer.frame_post_draw
	var pixels := viewport.get_texture().get_image()
	var mid := pixels.get_size() / 2
	var core := pixels.get_pixelv(mid)
	check(core.a > 0.95 and core.v < 0.3, "released shot has an opaque charcoal core")
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var bright_edge := false
		for offset in range(1, 15):
			var colour := pixels.get_pixelv(mid + direction * offset)
			bright_edge = bright_edge or (colour.a > 0.9 and colour.v > 0.85 and colour.s < 0.08)
		check(bright_edge, "paper rim follows the moving shot at " + str(direction))
		check(pixels.get_pixelv(mid + direction * 17).a < 0.05, "no colour beyond shot radius")


func execute() -> void:
	rules()
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/enemy_fx_scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 851})
	game.run.data.firing = false
	game.run.data.spawn_clock = 10000.0
	game.run.data.waves = []
	game.run.data.enemies = []
	game.run.data.node.obstacles = []
	scene_checks()
	await anchor_checks()
	await gpu_footprints()
	await visuals()
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"passed": failures.is_empty(),
		"scope":
		"birth immunity/AI/save/pause; warning foot anchors, six live shapes and surface GPU animation; no phone/human acceptance",
		"hashes": {},
		"anchor_measurements": anchor_measurements
	}
	for file in [
		"enemy_entry.gd",
		"enemy_fx.gd",
		"enemy_director.gd",
		"enemy_visual.gd",
		"combat_save.gd",
		"run_state.gd",
		"world.gd",
		"enemy_fx_test.gd",
		"actor_foreground.gdshader",
		"body.gdshaderinc",
		"sticker.gdshaderinc",
		"art/telegraphs/warning.gdshader",
		"art/telegraphs/portal.gdshader",
		"art/telegraphs/ink_splash.tres",
		"art/telegraphs/ink_splash.gdshader",
		"art/telegraphs/enemy_ink.gdshaderinc"
	]:
		report.hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var output := FileAccess.open(
		"res://full_game/enemy-fx-verification" + suffix + ".json", FileAccess.WRITE
	)
	output.store_string(JSON.stringify(report, "\t") + "\n")
	output.close()
	print("ENEMY_FX ", checks, " checks; failures: ", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
