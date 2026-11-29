extends SceneTree
const Poses = preload("res://full_game/pet_attack_motion.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func _expected_direction_art(game: Node3D, sprite: Sprite3D, slot: Dictionary, legacy: Texture2D) -> bool:
	if not sprite.has_meta("final_pet"):
		return sprite.texture == legacy
	var frames = preload("res://full_game/movement_frames.gd")
	var origin: Vector2 = game.run.source_position(slot)
	var direction: Vector2 = game.run.data.effects[0].direction
	var screen: Vector2 = (
		game.camera.unproject_position(game.world.position_on(origin + direction * 0.1))
		- game.camera.unproject_position(game.world.position_on(origin)))
	var index: int = frames.direction_index(screen, int(sprite.get_meta("move_direction", 0)))
	var entry: Dictionary = sprite.get_meta("final_pet")
	return sprite.texture == frames.Final.texture(frames.Final.clip(entry, "attack", index).file)


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func effect_for(species: String, age: float, mods: Dictionary = {}) -> Dictionary:
	return {
		"kind": "brush",
		"brush": C.SPECIES[species].brush,
		"age": age,
		"mods": mods,
		"active": false,
		"source": 1,
		"pos": Vector2.ZERO,
		"target": Vector2(0, -2),
		"direction": Vector2.UP
	}


func motion_checks() -> void:
	for species in C.SPECIES:
		var signatures: Array = []
		for stage in range(1, 4):
			var signature: Array = []
			var bounded := true
			for frame in 100:
				var effect := effect_for(species, float(frame) * 0.01)
				var before := effect.duplicate(true)
				var pose := Poses.sample(species, stage, effect)
				bounded = bounded and pose.stretch.x > 0.80 and pose.stretch.x < 1.25
				bounded = bounded and pose.stretch.y > 0.80 and pose.stretch.y < 1.25
				bounded = bounded and absf(pose.lean) < 0.26 and pose.offset.length() < 0.2
				bounded = (
					bounded and effect == before and pose == Poses.sample(species, stage, effect)
				)
				signature.append(pose)
			check(bounded, "%s stage %d bounded, deterministic and read-only" % [species, stage])
			check(
				signature[0].stretch == Vector2.ONE and signature[99] == Poses.neutral(),
				species + " starts/ends at rest"
			)
			check(signature[16].action == "attack", species + " distinct attack state")
			check(not signatures.has(signature), species + " stage differs subtly " + str(stage))
			signatures.append(signature)
	var quick := effect_for("turtle", 0.62 * 0.55, {"stamp_haste": 3})
	check(
		Poses.sample("turtle", 4, quick).stretch.y < 0.9,
		"turtle compression matches upgraded stamp contact"
	)
	quick.age = 0.62
	check(
		Poses.sample("turtle", 4, quick).stretch.y > 0.98,
		"upgraded stamp is already recovering at old contact time"
	)
	for i in 3:
		var effect := effect_for("moth", 0.10 + float(i) * 0.26)
		check(
			Poses.sample("moth", 1, effect).stretch.x > 1.14,
			"moth beat at actual contact " + str(i)
		)
		var between := effect_for("moth", 0.30 + float(i) * 0.26)
		check(Poses.sample("moth", 1, between).stretch.x < 1.02, "moth separates beats " + str(i))
	var first := effect_for("fox", 0.2)
	var second := effect_for("fox", 0.0)
	second.active = true
	check(Poses.current([first, second], 1) == second, "latest active interrupts ordinary pose")
	check(Poses.current([first, second], 2).is_empty(), "independent same-species sources")
	for species in ["bird", "squirrel", "fusion"]:
		var ordinary := effect_for(species, 0.38)
		var fast := effect_for(species, 0.38, {"draw_speed": 3})
		check(
			Poses.sample(species, 2, ordinary) != Poses.sample(species, 2, fast),
			"pose follows actual draw speed " + species
		)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	RenderingServer.force_draw(false)
	await process_frame
	var path := "user://tests/pet-attack-" + name + ".png"
	check(
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"capture " + name
	)
	captures.append(path)


func world_checks() -> void:
	var assets_ready := true
	for id in [
		"hero",
		"fox",
		"fox_stage2",
		"fox_stage3",
		"fox_stage4",
		"bird",
		"ray",
		"squirrel",
		"turtle",
		"moth"
	]:
		var ready := ResourceLoader.exists("res://full_game/art/movement/%s.png" % id)
		check(ready, "required runtime artwork " + id)
		assets_ready = assets_ready and ready
	if not assets_ready:
		return
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/pet_attack_motion.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 436})
	game.run.data.capacity = 6
	game.run.data.slots = []
	game.run.data.enemies = []
	game.run.data.waves = []
	game.run.data.hazards = []
	game.run.data.firing = false
	game.run.data.node.obstacles = []
	game.run.data.spawn_clock = 10000.0
	game.run.data.panel = ""
	game.run.data.elapsed = 20.0
	game.run.attack_visible = func(_point): return true
	for species in C.SPECIES:
		for stage in range(1, 4):
			var slot: Dictionary = game.run.instance(species)
			slot.stage = stage
			game.run.data.slots = [slot]
			game.run.data.effects = []
			game.run.release_brush(
				slot, Vector2.RIGHT, game.run.source_position(slot) + Vector2.RIGHT * 2
			)
			game.run.data.effects[0].age = 0.16
			var before: Dictionary = game.run.data.duplicate(true)
			game.world.tick_actors()
			var actor: Node3D = game.world.actors["friend_%s_%s" % [slot.id, stage]]
			var sprite: Sprite3D = actor.get_meta("sprite")
			check(sprite.texture != null, "actual actor artwork loaded " + species + str(stage))
			check(
				sprite.get_meta("action") == "attack",
				"actual actor attacks " + species + str(stage)
			)
			check(before == game.run.data, "render keeps rule state " + species + str(stage))
			var transform := sprite.global_transform
			for i in 5:
				game.world.tick_actors()
				game.world.align_actors()
			check(
				transform.is_equal_approx(sprite.global_transform),
				"repeated frozen refresh has no drift " + species + str(stage)
			)
			check(
				sprite.global_basis.z.normalized().dot(game.camera.global_basis.z) > 0.9999,
				"attack stays in camera plane " + species + str(stage)
			)
			var expected_height := 1.5 * (1 + 0.12 * (stage - 1))
			if sprite.has_meta("art_clip"):
				expected_height = float(sprite.get_meta("art_clip").world_height)
			check(
				is_equal_approx(
					float(actor.get_meta("body_height")), expected_height * 1.2
				),
				"body scale retained " + species + str(stage)
			)
			var texture: Texture2D = sprite.texture
			for view in 8:
				game.run.data.effects[0].direction = Vector2.from_angle(view * TAU / 8)
				game.world.tick_actors()
				check(
					(
						_expected_direction_art(game, sprite, slot, texture)
						and sprite.get_meta("action") == "attack"
						and (
							sprite.global_basis.z.normalized().dot(game.camera.global_basis.z)
							> 0.9999
						)
					),
					(
						"species stage direction artwork and screen plane in attack direction "
						+ species
						+ str(stage)
						+ ":"
						+ str(view)
					)
				)
			game.run.data.panel = "pause"
			var frozen: Dictionary = game.run.data.duplicate(true)
			game.run.tick(0.4)
			game.world.tick_actors()
			check(
				game.run.data == frozen,
				"pause freezes in-flight pose clock " + species + str(stage)
			)
			game.run.data.panel = ""
			game.run.data.effects[0].age = 1.3
			game.run.data.elapsed += 1.0
			game.world.tick_actors()
			check(
				(
					sprite.get_meta("action") in ["idle", "walk"]
					and sprite.global_basis.get_scale().is_equal_approx(Vector3.ONE)
				),
				"restores exact rest scale while orbit continues " + species + str(stage)
			)
	# Real casts with all six shapes, both quality settings and two screen widths.
	for width in [540, 360]:
		root.size = Vector2i(width, 960 if width == 540 else 800)
		await process_frame
		game.update_camera(0, true)
		for stage in [1, 3]:
			game.run.data.slots = []
			game.run.data.effects = []
			for species in game.run.SPECIES_POOL:
				var slot: Dictionary = game.run.instance(species)
				slot.stage = stage
				game.run.data.slots.append(slot)
			for slot in game.run.data.slots:
				var origin: Vector2 = game.run.source_position(slot)
				game.run.release_brush(slot, origin.direction_to(Vector2.ZERO), Vector2.ZERO)
			for age in [0.055, 0.16, 0.36, 0.62, 0.95]:
				for effect in game.run.data.effects:
					effect.age = age
				game.run.data.elapsed += 0.02
				game.world.tick()
				game.refresh_ui()
				await capture("%d-stage%d-%03d" % [width, stage, roundi(age * 1000)])
		game.run.settings.low_fx = true
		game.run.data.effects = []
		for slot in game.run.data.slots:
			slot.attack_cooldown = 1000.0
			slot.active_cooldown = 0.0
		game.run.pet_attacks()
		var active: Array = game.run.data.effects.filter(func(effect): return effect.get("active", false))
		check(active.size() == game.run.data.slots.size(), "due independent automatic skills release in low FX")
		for effect in active:
			effect.age = 0.16
		game.run.data.elapsed += 0.02
		game.world.tick()
		for slot in game.run.data.slots:
			var actor: Node3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]]
			check(actor.get_meta("sprite").get_meta("action") == "attack",
				"automatic skill animates in low FX " + str(slot.species))
			check(not game.run.active(slot.id), "retired manual skill command stays disabled")
		await capture("%d-automatic-low" % width)
		game.run.settings.low_fx = false
	game.queue_free()
	await process_frame


func execute() -> void:
	motion_checks()
	if not "--motion-only" in OS.get_cmdline_user_args():
		await world_checks()
		if failures.is_empty() and DisplayServer.get_name() != "headless":
			await gallery()
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"passed": failures.is_empty(),
		"scope":
		"cutout attack poses, seven species/three stages; fixtures, no human/mobile acceptance",
		"hashes": {}
	}
	for file in [
		"main.gd",
		"world.gd",
		"pet_attack_motion.gd",
		"pet_attack_test.gd",
		"movement_frames.gd",
		"movement_interpolation.gd",
		"brush_motion.gd"
	]:
		report.hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var suffix := (
		"-motion"
		if "--motion-only" in OS.get_cmdline_user_args()
		else ("-headless" if DisplayServer.get_name() == "headless" else "")
	)
	var output := FileAccess.open(
		"user://tests/pet-attack-verification" + suffix + ".json", FileAccess.WRITE
	)
	output.store_string(JSON.stringify(report, "\t").replace("\n", "\r\n") + "\r\n")
	output.close()
	print("PET_ATTACK ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func gallery() -> void:
	root.size = Vector2i(1120, 880)
	await process_frame
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.position = Vector3(0, 0, 30)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 14.5
	camera.make_current()
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("343641")
	scene.add_child(environment)
	var style = preload("res://full_game/render_style.gd").new()
	var items: Array = []
	var names: Array = C.SPECIES.keys()
	for column in names.size():
		for stage in range(1, 4):
			var sprite := Sprite3D.new()
			scene.add_child(sprite)
			var height := 1.5 * (1.0 + 0.12 * (stage - 1))
			if names[column] == "fusion":
				sprite.texture = load("res://art/billboards/fusion_walk.png")
				sprite.hframes = 3
				sprite.vframes = 2
				sprite.frame = 1
				sprite.offset = Vector2(0, 116)
				sprite.pixel_size = height / 224.0
			else:
				preload("res://full_game/movement_frames.gd").setup(
					sprite, names[column], stage, height
				)
				preload("res://full_game/movement_frames.gd").sample(sprite, Vector2.RIGHT, 0, 0)
			style.sticker(sprite)
			var anchor := Vector3((column - 3) * 2.5, 3.45 - (stage - 1) * 3.0, 0)
			items.append(
				{
					"sprite": sprite,
					"species": names[column],
					"stage": stage,
					"anchor": anchor,
					"height": height
				}
			)
			var label := Label3D.new()
			label.text = "%s · %d阶" % [C.SPECIES[names[column]].name, stage]
			label.font = load("res://球面基础/fonts/NotoSansSC.ttf")
			label.font_size = 40
			label.pixel_size = 0.009
			label.position = anchor + Vector3(0, -0.40, 0)
			scene.add_child(label)
	for frame in 18:
		var age := float(frame) / 17.0
		for item in items:
			var pose := Poses.sample(item.species, item.stage, effect_for(item.species, age))
			Poses.apply(
				item.sprite,
				camera,
				pose,
				Vector3.ONE,
				item.anchor,
				item.height,
				Vector2.RIGHT,
				Vector2.DOWN
			)
		await capture("gallery-%02d" % frame)
	scene.queue_free()
	await process_frame
