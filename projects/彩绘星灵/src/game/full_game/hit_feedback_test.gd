extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Feedback = preload("res://full_game/hit_feedback.gd")
const Frames = preload("res://full_game/movement_frames.gd")
var checks: int = 0
var failures: Array[String] = []
var captures: Array[String] = []
var maximum_pixel_offset: float = 0.0
var game: Node3D
var damage_events: int = 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func count_damage() -> void:
	damage_events += 1


func damage_rules() -> void:
	var run := Run.new()
	run.player_damaged.connect(count_damage)
	run.damage_player()
	check(damage_events == 0, "Empty run ignores damage")
	run.save_path = "user://tests/hit_feedback_rules.json"
	run.new_run(11112026)
	var rng_state: int = run.rng.state
	run.damage_player()
	check(damage_events == 1 and run.data.health == 4.0, "Accepted damage emits exactly once")
	run.damage_player()
	check(damage_events == 1 and run.data.health == 4.0, "Invulnerability rejects repeat feedback")
	check(run.data.invulnerable == 0.9 and run.rng.state == rng_state, "Damage protection and RNG unchanged")
	run.data.invulnerable = 0.0
	run.data.health = 1.0
	run.damage_player()
	check(damage_events == 2 and run.data.phase == "summary", "Fatal damage emits then ends run")
	run.damage_player()
	check(damage_events == 2, "Summary rejects feedback")


func pose_rules() -> void:
	var sprite := Sprite3D.new()
	Frames.setup(sprite, "hero", 1, 1.8)
	var feedback := Feedback.new()
	feedback.remember_pose(sprite)
	var locomotion := sprite.texture
	var item: Dictionary = sprite.get_meta("character_art")
	for direction in range(2):
		var animation := Frames.Final.clip(item, "hurt", direction)
		var standing := Frames.Final.clip(item, "idle", direction)
		var reference_height := authored_height(standing, int(item.idle_frame))
		check(int(animation.frame_count) == 4, "Each side has four authored hurt poses")
		check(absf(authored_height(animation, 3) / reference_height - 1.0) <= 0.10,
			"Recovered hurt pose and walking reference use the same physical body scale")
		sprite.set_meta("move_direction", direction)
		feedback.trigger(sprite)
		for pose in range(4):
			feedback.age = pose * 0.06 + 0.001
			feedback.apply_pose(sprite)
			var visible_height := authored_height(animation, pose)
			check(visible_height >= reference_height * 0.5 and visible_height <= reference_height * 1.15,
				"Hurt deformation does not introduce an independent source-image DPI jump")
			check(sprite.texture == Frames.Final.texture(animation.file) and sprite.frame == pose
				and sprite.hframes == int(animation.columns) and sprite.vframes == int(animation.rows),
				"Facing %d pose %d selects hurt art" % [direction, pose])
	feedback.advance(1.0)
	feedback.apply_pose(sprite)
	check(sprite.texture == locomotion and sprite.get_meta("action") == "idle"
		and sprite.hframes == int(feedback.walk_pose.columns)
		and sprite.vframes == int(feedback.walk_pose.rows)
		and sprite.offset == feedback.walk_pose.offset
		and is_equal_approx(sprite.pixel_size, feedback.walk_pose.pixel_size),
		"Recover restores locomotion texture, dimensions, anchor and pixel scale")
	for fps in [30, 60, 144]:
		feedback.trigger(sprite)
		var elapsed := 0.0
		var bounded := true
		var observed := false
		while elapsed < 0.4:
			feedback.advance(1.0 / fps)
			elapsed += 1.0 / fps
			var offset := feedback.camera_offset()
			bounded = bounded and offset.length() <= 0.03501
			observed = observed or offset.length() > 0.001
		check(bounded and observed, "%d FPS small bounded shake" % fps)
		check(feedback.state == Feedback.State.IDLE and feedback.camera_offset() == Vector2.ZERO,
			"%d FPS settles without residual offset" % fps)
	sprite.free()


func authored_height(animation: Dictionary, frame: int) -> float:
	var size := Vector2i(animation.frame_width, animation.frame_height)
	var origin := Vector2i(frame % int(animation.columns), frame / int(animation.columns)) * size
	var image: Image = Frames.Final.texture(animation.file).get_image().get_region(Rect2i(origin, size))
	return float(image.get_used_rect().size.y) * float(animation.world_height) / float(animation.reference_height_px)


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	game.hud._resume()
	game._update_hit_feedback(0)
	game.refresh_ui()
	await RenderingServer.frame_post_draw
	check(not game.paused and not game.hud.modal_open
		and game.hero.sprite.get_meta("action") == "hurt", "Gameplay visible " + label)
	var folder := ProjectSettings.globalize_path("user://tests/hit-feedback")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "Capture " + label)
	captures.append(path.get_file())


func scene_rules() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/hit_feedback_scene.json"
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.ui_action("new_run", {"seed": 11112026})
	check(game.run.save_error.is_empty(), "Scene fixture successfully saves its new run")
	game.run.data.panel = ""
	game.run.data.enemies.clear()
	game.run.data.waves.clear()
	game.run.data.spawn_clock = 10000.0
	game.run.data.node.obstacles = []
	game.run.data.slots.clear()
	game.world.tick()
	await process_frame
	var base_position: Vector3 = game.player.position
	var base_camera: Transform3D = game.camera.transform
	game.run.settings.vibration = false
	game.run.settings.reduce_flash = true
	game.run.settings.low_fx = true
	game.run.damage_player()
	game._process(0.01)
	check(game.hero.sprite.get_meta("action") == "hurt", "Real damage signal reaches hero animation")
	check(game.camera.h_offset != 0.0, "Shake works independently of device vibration and flash")
	check(game.player.position == base_position and game.camera.transform == base_camera,
		"Feedback leaves gameplay position and base camera transform unchanged")
	var age: float = game.hit_feedback.age
	game.run.damage_player()
	check(game.hit_feedback.age == age, "Blocked contact never restarts animation")
	game.set_paused(true)
	game._process(0.3)
	check(game.hit_feedback.age == age and game.camera.h_offset == 0 and game.camera.v_offset == 0,
		"Pause freezes pose clock and clears camera offsets")
	game.hud._resume()
	game.run.data.panel = "upgrade"
	game._process(0.3)
	check(game.hit_feedback.age == age and game.camera.h_offset == 0, "Modal freezes feedback")
	game.run.data.panel = ""
	game._process(0.3)
	check(game.hero.sprite.get_meta("action") == "idle" and game.camera.h_offset == 0,
		"Resume completes recovery and clears camera")
	await projection_and_captures()
	movement_and_lifecycle()
	game.queue_free()
	await process_frame


func projection_and_captures() -> void:
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		await process_frame
		# Window resizing/focus can invoke the game's real pause handler in GPU fixtures.
		game.hud._resume()
		game.update_camera(0, true)
		var base: Vector2 = game.camera.unproject_position(game.player.position)
		game.hero.sprite.set_meta("move_direction", 0 if width == 360 else 1)
		game.hit_feedback.trigger(game.hero.sprite)
		var bounded := true
		var maximum := 0.0
		for sample in range(30):
			game.hit_feedback.age = float(sample) / 144.0
			game._update_hit_feedback(0)
			var shifted: Vector2 = game.camera.unproject_position(game.player.position)
			var pixels := shifted.distance_to(base)
			maximum_pixel_offset = maxf(maximum_pixel_offset, pixels)
			maximum = maxf(maximum, pixels)
			bounded = bounded and pixels <= 2.0
		check(bounded, "%d width shake stays within two logical pixels" % width)
		check(maximum > 0.25, "%d width actually projects a visible shake" % width)
		for pose in range(4):
			game.hit_feedback.age = float(pose) * 0.06 + 0.001
			game._update_hit_feedback(0)
			await capture("hurt-%d-%d" % [width, pose])
		game.hit_feedback.reset()
		game._update_hit_feedback(0)
		check(game.camera.unproject_position(game.player.position).distance_to(base) < 0.0001,
			"%d width restores exact projection" % width)


func movement_and_lifecycle() -> void:
	game.hud._resume()
	game.run.data.invulnerable = 0.0
	game.run.damage_player()
	var point: Vector2 = game.run.data.player
	game.joystick.direction = Vector2.RIGHT
	game._physics_process(1.0 / 60.0)
	game._process(1.0 / 60.0)
	check(game.run.data.player.distance_to(point) > 0.001, "Hurt pose does not lock joystick movement")
	check(game.hero.sprite.get_meta("action") == "hurt", "Movement cannot overwrite active hurt pose")
	game.joystick.direction = Vector2.ZERO
	game._process(0.3)
	check(game.hero.sprite.texture == game.hit_feedback.walk_texture, "Moving recovery restores last movement frame")
	game.hit_feedback.trigger(game.hero.sprite)
	check(game.run.save_game(), "Lifecycle fixture saves current state")
	check(game.run.load_game(), "Lifecycle fixture loads current state")
	check(game.hit_feedback.state == Feedback.State.IDLE and game.camera.h_offset == 0,
		"Load and teleport reset transient presentation")
	game.hit_feedback.trigger(game.hero.sprite)
	game.ui_action("menu")
	game._process(0.0)
	check(game.hit_feedback.state == Feedback.State.IDLE and game.camera.v_offset == 0, "Menu clears feedback")
	game.ui_action("new_run", {"seed": 11112027})
	check(game.hit_feedback.state == Feedback.State.IDLE, "New run starts without stale hurt state")
	game.run.data.health = 1.0
	game.run.data.invulnerable = 0.0
	game.run.damage_player()
	game._process(0.01)
	check(game.hit_feedback.state == Feedback.State.IDLE and game.camera.h_offset == 0, "Summary clears feedback")


func execute() -> void:
	damage_rules()
	pose_rules()
	await scene_rules()
	var report := {"checks": checks, "failures": failures, "captures": captures,
		"maximum_pixel_offset": maximum_pixel_offset, "display": DisplayServer.get_name()}
	var suffix := "headless" if DisplayServer.get_name() == "headless" else "gpu"
	var file := FileAccess.open("user://tests/hit-feedback-" + suffix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	for name in ["hit_feedback_rules", "hit_feedback_scene"]:
		for ending in [".json", ".json.bak"]:
			DirAccess.remove_absolute("user://tests/" + name + ending)
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
