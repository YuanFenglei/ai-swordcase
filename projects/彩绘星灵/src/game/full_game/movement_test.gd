extends SceneTree
const Frames = preload("res://full_game/movement_frames.gd")
const Interpolation = preload("res://full_game/movement_interpolation.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const Geometry = preload("res://full_game/spatial_geometry.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func step(direction: Vector2) -> void:
	game.joystick.direction = direction
	game.simulation_enabled = true
	game._physics_process(1.0 / 60.0)
	game.simulation_enabled = false


func step_toward(world_direction: Vector3) -> void:
	var view: Basis = game.surface_frame * Basis(Vector3.UP, game.yaw)
	step(Vector2(world_direction.dot(view.x), world_direction.dot(view.z)).normalized())


func check_stele_contact(stele: Transform3D) -> void:
	var half := Geometry.Stele.HALF_WIDTH + Geometry.WALK_MARGIN
	var radius: float = game.radius
	for side in [-1, 1]:
		var start := stele * Vector3(0, 0, -3)
		game.run.data.player = Coordinates.planar(start, radius)
		game._restore_position()
		for tick in 30:
			step_toward(stele.basis.z)
		var contact := stele.affine_inverse() * Coordinates.position(game.run.data.player, radius, 0.5)
		check(absf(contact.z + half) < 0.12, "Head-on movement stops at the stele base")
		var sideways := stele.basis.x * float(side)
		var clear_of_base := true
		for tick in 16:
			step_toward(stele.basis.z + sideways)
			var local := stele.affine_inverse() * Coordinates.position(game.run.data.player, radius, 0.5)
			clear_of_base = clear_of_base and local.z <= -half + 0.0001
		var slid := stele.affine_inverse() * Coordinates.position(game.run.data.player, radius, 0.5)
		check(clear_of_base, "Diagonal movement stays outside the base")
		check((slid.x - contact.x) * side > 0.8, "Joystick slides along the stele on side %d" % side)
		check(game.player.position.distance_to(game.world.position_on(game.run.data.player)) < 0.001,
			"Hero follows the accepted slide on the sphere")
		step_toward(-stele.basis.z)
		var away := stele.affine_inverse() * Coordinates.position(game.run.data.player, radius, 0.5)
		check(slid.z - away.z > 0.07, "Reversing the joystick leaves the wall on the first tick")
		for tick in 28:
			step_toward(stele.basis.z + sideways)
		var past := stele.affine_inverse() * Coordinates.position(game.run.data.player, radius, 0.5)
		check(past.x * side > half and past.z > contact.z + 0.4, "Holding the diagonal rounds the corner")


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	game.hud._resume()
	await RenderingServer.frame_post_draw
	check(not game.paused and not game.hud.modal_open, "Gameplay visible " + label)
	var path := "user://tests/movement-" + label + ".png"
	check(
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"capture " + label
	)
	captures.append(path)


func check_hero_standing(sprite: Sprite3D) -> void:
	var item: Dictionary = sprite.get_meta("character_art")
	var first := int(item.idle_frame)
	for direction in 2:
		var facing := Vector2.RIGHT if direction == 0 else Vector2.LEFT
		Frames.sample(sprite, facing, 0.5, 0.1)
		Frames.sample(sprite, Vector2.ZERO, 0, 0.1)
		var clip := Frames.Final.clip(item, "idle", direction)
		check(int(clip.frame_count) == 2 and first == 0 and sprite.frame == first,
			"Stopping enters first standing pose on side %d" % direction)
		check(sprite.texture.resource_path == Frames.Final.ROOT + str(clip.file), "Standing keeps facing")
		Frames.sample(sprite, Vector2.ZERO, 0, float(item.idle_frame_seconds[0]))
		check(sprite.frame == first + 1, "Stillness reaches second standing pose")
		Frames.sample(sprite, Vector2.ZERO, 0, float(item.idle_frame_seconds[1]))
		check(sprite.frame == first, "Standing loops back to the open-eyed pose")
		var size := Vector2i(clip.frame_width, clip.frame_height)
		var image := sprite.texture.get_image()
		var regions: Array[Image] = []
		for frame in [first, first + 1]:
			var origin := Vector2i(frame % int(clip.columns), frame / int(clip.columns)) * size
			var body := Vector2i(0, size.y / 3)
			regions.append(image.get_region(Rect2i(origin + body, size - body)))
		check(regions[0].get_data() == regions[1].get_data(), "Standing keeps the feet and cape hem fixed")
		Frames.sample(sprite, facing, 1.0, 0.2)
		var walk := Frames.Final.clip(item, "walk", direction)
		check(sprite.texture.resource_path == Frames.Final.ROOT + str(walk.file) and sprite.frame in range(8),
			"Moving again selects the walking sheet")


func execute() -> void:
	# Synthetic render schedules exercise the real interpolator at low/high refresh rates.
	var probe := Node3D.new()
	root.add_child(probe)
	for rate in [30, 60, 144]:
		var interpolation := Interpolation.new()
		var previous := Vector3.ZERO
		var max_error := 0.0
		var min_step := INF
		var last_tick := -1
		for frame in range(rate + 1):
			var time: float = float(frame) / float(rate)
			var tick := int(floor(time * 60))
			if tick != last_tick:
				interpolation.reset()
				probe.position = Vector3(sin(tick / 600.0), cos(tick / 600.0), 0) * 50
				interpolation.capture([probe])
				probe.position = Vector3(sin((tick + 1) / 600.0), cos((tick + 1) / 600.0), 0) * 50
				interpolation.capture([probe])
				last_tick = tick
			interpolation.render(fposmod(time * 60, 1))
			var expected := Vector3(sin(time * 0.1), cos(time * 0.1), 0) * 50
			max_error = maxf(max_error, probe.position.distance_to(expected))
			if frame > 0:
				min_step = minf(min_step, probe.position.distance_to(previous))
			previous = probe.position
		check(
			max_error < 0.0001 and min_step > 0.01,
			"%d Hz uniform motion without repeated position frames" % rate
		)
	probe.queue_free()
	var sprite := Sprite3D.new()
	root.add_child(sprite)
	var species_list: Array = ["hero"] + Frames.Final.NAMES.keys()
	for species in species_list:
		for stage in 1 if species == "hero" else 3:
			Frames.setup(sprite, species, stage + 1, 1.8)
			var final_art: bool = species in Frames.Final.NAMES
			var item: Dictionary = sprite.get_meta("character_art")
			var animation := Frames.Final.clip(item, "idle", 0)
			check(
				sprite.texture != null
				and sprite.texture.get_size() == Vector2(animation.frame_width * animation.columns,
					animation.frame_height * animation.rows),
				species + " atlas " + str(stage)
			)
			check(sprite.has_meta("final_pet") == final_art, "species setup clears previous atlas metadata")
			for direction in 8:
				var vector := Vector2(sin(direction * TAU / 8), cos(direction * TAU / 8))
				var side := Frames.direction_index(vector, int(sprite.get_meta("move_direction", 0)))
				var found: Dictionary = {}
				for i in 24:
					Frames.sample(sprite, vector, 0.5, 0.1)
					found[sprite.frame] = true
				var expected: Dictionary = Frames.Final.clip(item, "walk", side)
				var direction_matches: bool = (
					sprite.texture.resource_path == Frames.Final.ROOT + str(expected.file)
					and sprite.frame >= 0 and sprite.frame < 8)
				check(
					direction_matches and not sprite.flip_h,
					species + " direction " + str(direction)
				)
				check(found.size() == 8, species + " complete movement poses " + str(direction))
			Frames.sample(sprite, Vector2.ZERO, 0, 0.1)
			check(
				sprite.get_meta("action") == "idle" and sprite.get_meta("move_direction") == 1
				and sprite.frame == int(item.get("idle_frame", 1)), "stop retains facing"
			)
			if species == "hero":
				check_hero_standing(sprite)
	check(
		Frames.direction_index(Vector2.UP, 1) == 1
		and Frames.direction_index(Vector2.DOWN, 0) == 0,
		"pure vertical motion keeps the previous side"
	)
	check(
		Frames.direction_index(Vector2(-0.005, 1), 0) == 0
		and Frames.direction_index(Vector2(-0.1, 1), 0) == 1
		and Frames.direction_index(Vector2.RIGHT, 1) == 0,
		"lateral deadzone rejects noise and permits deliberate turns"
	)
	sprite.queue_free()
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/movement.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	check(game.hero.sprite.material_override.get_shader_parameter("original_art") == true,
		"Hero shows the source colours in the gameplay material")
	game.set_process(false)
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 111031})
	game.run.data.spawn_clock = 10000.0
	game.run.data.capacity = 6
	game.run.data.slots = []
	for kind in game.run.SPECIES_POOL:
		game.run.data.slots.append(game.run.instance(kind))
	game.world.tick()
	var registered: Dictionary = game.run.spatial.surfaces.surfaces
	var landing: Transform3D = registered["scene:landing:0"].transform
	check_stele_contact(landing.rotated_local(Vector3.UP, PI * 0.5))
	check_stele_contact(registered["node:0:0"].transform)
	for direction in 8:
		game.paused = false
		game.run.data.player = Vector2.ZERO
		game._restore_position()
		var vector := Vector2(sin(direction * TAU / 8), cos(direction * TAU / 8))
		for i in 12:
			step(vector)
		check(int(game.hero.sprite.get_meta("move_direction")) in [0, 1]
			and game.hero.sprite.frame in range(8), "actual player uses a side and eight poses " + str(direction))
		var old: Vector3 = game.player.position
		var old_pet: Vector3 = game.world.actors.values()[-1].position
		step(vector)
		var current: Vector3 = game.player.position
		var current_pet: Vector3 = game.world.actors.values()[-1].position
		check(old_pet.distance_to(current_pet) > 0.001, "companion updates before 80ms UI interval")
		var state: Dictionary = game.run.data.duplicate(true)
		for fraction in [0.0, 0.25, 0.5, 0.75, 1.0]:
			game.movement_interpolation.render(fraction)
			check(
				absf(game.player.position.length() - game.radius
					- game.run.paint_system.space.terrain.height(game.player.position.normalized())) < 0.001,
				"interpolated feet stay on sphere"
			)
			check(
				game.player.position.distance_to(current) <= old.distance_to(current) + 0.0001,
				"interpolation stays inside movement interval"
			)
		check(state == game.run.data, "interpolation does not mutate authoritative state")
		game.movement_interpolation.restore()
		check(
			game.player.position.is_equal_approx(current),
			"physics restores authoritative transform"
		)
		await capture("direction-%d" % direction)
	step(Vector2.ZERO)
	check(game.hero.sprite.get_meta("action") == "idle" and game.hero.sprite.frame == 0,
		"Player shows standing pose on release")
	await capture("standing")
	var frame: int = game.hero.sprite.frame
	game.set_paused(true)
	var frozen: Vector3 = game.player.position
	for i in 6:
		step(Vector2.ONE)
	check(
		game.hero.sprite.frame == frame and game.player.position == frozen,
		"pause freezes animation and movement"
	)
	game.run.data.player = Vector2(25, 25)
	game._restore_position()
	var teleported: Vector3 = game.player.position
	game.movement_interpolation.render(0.5)
	check(
		game.player.position == teleported and game.movement_interpolation.samples.is_empty(),
		"teleport clears old interpolation"
	)
	# Real touch path, not a keyboard-only movement fixture.
	game.hud._resume()
	game.refresh_ui()
	await process_frame
	var center: Vector2 = game.joystick.get_global_rect().get_center()
	var touch := InputEventScreenTouch.new()
	touch.index = 9
	touch.position = center
	touch.pressed = true
	root.push_input(touch, true)
	await process_frame
	check(game.joystick.direction == Vector2.ZERO, "native touch press only establishes origin")
	var drag := InputEventScreenDrag.new()
	drag.index = 9
	drag.position = center + Vector2(30, 0)
	root.push_input(drag, true)
	await process_frame
	check(game.joystick.direction.x > 0, "native touch drag produces movement")
	var point: Vector2 = game.run.data.player
	step(game.joystick.direction)
	check(game.run.data.player.distance_to(point) > 0.01, "native joystick moves simulation")
	touch.pressed = false
	root.push_input(touch, true)
	await process_frame
	check(game.joystick.direction == Vector2.ZERO, "native touch release stops input")
	root.size = Vector2i(360, 800)
	await process_frame
	game.hud._resume()
	step(Vector2.ZERO)
	game.update_camera(0, true)
	game.world.tick()
	await capture("360")
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"passed": failures.is_empty(),
		"scope":
		"two-side artwork with unrestricted movement, interpolation, pause, teleport, native touch; not phone/human acceptance"
	}
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var output := FileAccess.open(
		"user://tests/movement-verification" + suffix + ".json", FileAccess.WRITE
	)
	output.store_string(JSON.stringify(report, "\t") + "\n")
	game.queue_free()
	await process_frame
	print("MOVEMENT ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
