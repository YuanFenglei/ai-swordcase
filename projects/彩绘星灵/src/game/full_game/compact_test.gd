extends SceneTree
const Lens = preload("res://通用组件/wide_lens.gd")
var game
var checks = 0
var failures = []
var captures = []
var measurements = []
var output = ProjectSettings.globalize_path("res://../../_local/full-wide")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func frames() -> void:
	for i in 6:
		await process_frame


func tap(control: Control) -> void:
	for down in [true, false]:
		var event = InputEventScreenTouch.new()
		event.index = 9
		event.position = control.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames()
	await RenderingServer.frame_post_draw
	check(
		root.get_texture().get_image().save_png(output + "/" + label + ".png") == OK,
		"capture " + label
	)
	captures.append(label + ".png")


func text_of(node: Node) -> String:
	var result = node.text + "\n" if node is Label else ""
	for child in node.get_children():
		result += text_of(child)
	return result


func point_at(screen: Vector2) -> Vector2:
	var ray = Lens.ray(game.camera, screen, root.get_visible_rect().size)
	var origin = game.camera.global_position
	var b = origin.dot(ray)
	var radius = game.radius + 1.0
	var discriminant = b * b - origin.length_squared() + radius * radius
	if discriminant < 0:
		return Vector2.INF
	var t = -b - sqrt(discriminant)
	var normal = (origin + ray * t).normalized()
	return Vector2(normal.x, normal.z).normalized() * acos(clampf(normal.y, -1, 1)) * game.radius


func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/full_wide_compact.json"
	root.add_child(game)
	game.set_physics_process(false)
	for entry in [[540, 960], [360, 800], [600, 1066]]:
		root.size = Vector2i(entry[0], entry[1])
		await frames()
		game.ui_action("new_run", {"seed": 8402})
		game.run.data.firing = false
		game.run.data.player = game.run.data.node.pos + Vector2(0, 5)
		game._restore_position()
		game.world.tick()
		game.refresh_ui()
		await frames()
		var tag = "compact-" + str(entry[0])
		var viewport = root.get_visible_rect()
		var hud = game.hud
		var state = game.run.data.duplicate(true)
		game.update_camera(0, true)
		game.world.tick()
		check(state == game.run.data, "camera and rendering preserve rules " + tag)
		check(
			game.radius == 50 and game.world.read_model.surfaces.terrain.radius == 50 and game.planet.mesh is ArrayMesh,
			"full-game sphere uses approved 100 metre diameter " + tag
		)
		check(
			absf(rad_to_deg(2 * atan(1 / game.camera.get_camera_projection().x.x)) - 44) < 0.01,
			"44 degree horizontal lens " + tag
		)
		check(
			(
				absf(
					(
						(
							game.camera.unproject_position(game.player.global_position).y
							/ viewport.size.y
						)
						- 0.65
					)
				)
				< 0.001
			),
			"feet at 65 percent " + tag
		)
		check(game.hero.sprite.rotation.x < -0.8, "hero sprite tilts toward camera " + tag)
		check(
			hud._top_panel.size.y <= 125 and hud._bottom.size.y <= 132, "compact HUD bounds " + tag
		)
		check(
			hud.playfield_rect().size.y / viewport.size.y > 0.62,
			"at least 62 percent unobstructed vertical span " + tag
		)
		for control in [hud._brush, hud._details, hud._fire, hud._active, hud.wheel, hud.joystick]:
			check(
				(
					viewport.encloses(control.get_global_rect())
					and control.size.x >= 48
					and control.size.y >= 48
				),
				"touch target fits " + str(control) + tag
			)
		var safe = hud.playfield_rect()
		check(
			game.run.attack_visible.call(point_at(safe.get_center())),
			"clear middle allows attack " + tag
		)
		var top_point = point_at(Vector2(viewport.size.x / 2, 40))
		check(
			not top_point.is_finite() or not game.run.attack_visible.call(top_point),
			"top HUD is sky or blocks unseen attack " + tag
		)
		check(
			not game.run.attack_visible.call(
				point_at(Vector2(viewport.size.x / 2, viewport.size.y - 40))
			),
			"bottom controls block unseen attack " + tag
		)
		measurements.append(
			{
				"window": str(root.size),
				"viewport": str(viewport.size),
				"top_height": hud._top_panel.size.y,
				"bottom_height": hud._bottom.size.y,
				"playfield": str(safe),
				"width_at_focus_m": 2 * game.distance / game.camera.get_camera_projection().x.x
			}
		)
		await capture(tag + "-explore")
		await tap(hud._details)
		check(hud._page == "objective" and game.paused, "native details tap pauses " + tag)
		check(
			(
				text_of(hud._content).contains(str(game.run.data.node.risk))
				and text_of(hud._content).contains("满充自动开战")
			),
			"details retain risk and full objective " + tag
		)
		var elapsed = game.run.data.elapsed
		game._physics_process(0.3)
		check(game.run.data.elapsed == elapsed, "details freeze simulation " + tag)
		await capture(tag + "-details")
		hud.close_page()
		check(not game.paused, "details return restores play " + tag)
		await tap(hud._fire)
		check(game.run.data.firing, "native compact fire toggles real state " + tag)
		await tap(hud._fire)
		game.ui_action("settings", {"key": "left_handed", "value": true})
		await frames()
		check(
			hud.joystick.get_global_rect().position.x > hud._active.get_global_rect().position.x,
			"mirrored compact controls " + tag
		)
		check(
			not hud.joystick.get_global_rect().intersects(hud._right_controls.get_global_rect()),
			"controls never overlap " + tag
		)
		await capture(tag + "-left")
		game.ui_action("settings", {"key": "left_handed", "value": false})
		# Resume explicitly after capture waits; external desktop focus can pause the window.
		game.hud._resume()
		game.run.data.player = game.run.data.node.pos + Vector2(0, 2.6)
		game._restore_position()
		game.run.data.firing = true
		for i in 50:
			game._physics_process(0.1)
		check(
			game.run.data.phase == "battle" and game.run.data.enemies.size() > 0,
			"paid charge starts real battle " + tag
		)
		check(
			game.world.actors.values().all(
				func(actor): return actor.get_meta("sprite").rotation.x < -0.5
			),
			"battle sprites face high camera " + tag
		)
		await capture(tag + "-battle")
		# Exercise a side enemy through the actual camera gate and rule windup.
		if game.run.data.enemies.is_empty():
			continue
		var enemy = game.run.data.enemies[0]
		enemy.pos = game.run.data.player + Vector2(5, -2)
		enemy.kind = 1
		enemy.grace = 0
		enemy.clean = 10
		enemy.cooldown = 0
		enemy.rethink = 0
		enemy.attack = 0
		game.run.data.ground = {}
		game.run._tick_enemies(0.01)
		check(
			game.run.attack_visible.call(enemy.pos) and enemy.attack > 0,
			"visible side enemy can start actual telegraph " + tag
		)
		game.set_paused(true)
		var frozen = game.run.data.duplicate(true)
		game._physics_process(0.5)
		check(frozen == game.run.data, "pause preserves complete battle state " + tag)
		game.hud._resume()
	# Load a real saved exploration without migrating positions or camera into gameplay data.
	game.ui_action("new_run", {"seed": 8021})
	game.run.data.player = Vector2(-18, -20)
	game.run.save_game()
	var saved = game.run.data.player
	check(game.run.load_game(), "existing exploration save loads")
	game._restore_position()
	check(
		game.run.data.player == saved and is_equal_approx(game.player.position.length(), 50.0),
		"saved coordinates remain on B-profile sphere"
	)
	var safe_camera = true
	for i in 181:
		game.surface_frame = Basis(Vector3.RIGHT, float(i) * TAU / 180)
		game._sync_player()
		game.update_camera(0, true)
		safe_camera = (
			safe_camera
			and game.camera.position.length() > game.radius
			and game.camera.transform.is_finite()
		)
	check(safe_camera, "camera remains finite and outside sphere across both poles")
	var sources = {}
	for source in ["main.gd", "ui.gd", "world.gd", "compact_test.gd", "../通用组件/wide_lens.gd"]:
		sources[source] = FileAccess.get_sha256("res://full_game/" + source)
	var report = {
		"date": "2026-11-09",
		"engine": Engine.get_version_info().string,
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"measurements": measurements,
		"sources": sources,
		"scope":
		"Actual full game, B-profile sphere/save coordinates, camera and compact HUD, native touch, details pause, real paid charge/waves and visible enemy windup. No phone/human/performance acceptance."
	}
	var file = FileAccess.open(
		(
			"res://full_game/compact-verification"
			+ ("-headless" if DisplayServer.get_name() == "headless" else "")
			+ ".json"
		),
		FileAccess.WRITE
	)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("FULL_COMPACT ", checks, " checks; failures: ", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
