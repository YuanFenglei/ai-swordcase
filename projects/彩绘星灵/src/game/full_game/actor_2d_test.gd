extends SceneTree
const Visual = preload("res://full_game/enemy_visual.gd")
const Director = preload("res://full_game/enemy_director.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://full_game/evidence/actor-2d-" + name + ".png"
	check(
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"capture " + name
	)
	captures.append(path)


func execute() -> void:
	var preview_root := ProjectSettings.globalize_path("res://../../_local/actor-2d-assets")
	DirAccess.make_dir_recursive_absolute(preview_root)
	for kind in Director.NORMAL + Director.ELITES + Director.BOSSES:
		var source := "res://full_game/art/enemies/%s.svg" % kind
		var atlas := Image.new()
		check(
			atlas.load_svg_from_string(FileAccess.get_file_as_string(source)) == OK,
			kind + " SVG rasterizes"
		)
		for row in 6:
			for column in 16:
				var cell := atlas.get_region(Rect2i(column * 128, row * 128, 128, 128))
				var bounds := cell.get_used_rect()
				check(
					(
						bounds.has_area()
						and bounds.position.x >= 2
						and bounds.position.y >= 2
						and bounds.end.x <= 126
						and bounds.end.y <= 126
					),
					kind + " frame has transparent gutter " + str(row * 16 + column)
				)
		atlas.save_png(preview_root.path_join(kind + ".png"))
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/actor_2d.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 851})
	game.run.data.spawn_clock = 10000.0
	game.run.data.firing = false
	game.run.data.enemies = []
	game.run.data.hazards = []
	game.run.data.waves = []
	game.run.message = "二维角色 · 方向与动作逐帧显示"
	check(game.hero.sprite.visible, "hero artwork remains visible")
	check(
		game.player.find_children("*", "AnimationPlayer", true, false).is_empty(),
		"no optional animated 3D hero"
	)
	var index := 0
	for kind in Director.NORMAL + Director.ELITES + Director.BOSSES:
		var enemy := {
			"id": 9000 + index,
			"archetype": kind,
			"pos": Vector2((index % 3 - 1) * 3.0, -2.5 - int(index / 3) * 3.1),
			"hp": 100.0,
			"max_hp": 100.0,
			"boss": kind in Director.BOSSES,
			"elite": kind in Director.ELITES,
			"bands": [],
			"facing": Vector2.DOWN,
			"ai_state": "approach",
			"clean_warn": 0.0
		}
		game.run.data.enemies.append(enemy)
		index += 1
	game.world.tick()
	for enemy in game.run.data.enemies:
		var actor = game.world.actors["enemy_" + str(enemy.id)]
		check(
			actor.find_children("*", "MeshInstance3D", true, false).is_empty(),
			enemy.archetype + " contains no model mesh"
		)
		check(
			actor.sprite.texture.get_size() == Vector2(2048, 768),
			enemy.archetype + " atlas imported at exact size"
		)
		check(
			actor.sprite.hframes * actor.sprite.vframes == 96,
			enemy.archetype + " four directions and six action rows"
		)
		check(
			actor.sprite.global_basis.z.normalized().dot(game.camera.global_basis.z) > 0.9999,
			enemy.archetype + " plane faces camera at 64 degrees"
		)
		check(
			actor.sprite.get_meta("direction") == 0,
			enemy.archetype + " projects forward to front frame"
		)
		var sample = enemy.duplicate(true)
		var bands = game.world.body_texture([])
		var t := 1.0
		for view in [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT]:
			actor.update_state(sample, bands, t, view)
			check(
				int(actor.sprite.frame / 4) % 4 == Visual.view_direction(view),
				enemy.archetype + " direction " + str(view)
			)
			t += 0.1
		sample.pos += Vector2.RIGHT
		actor.update_state(sample, bands, 2.0)
		check(actor.action == "walk", enemy.archetype + " movement uses walking row")
		actor.update_state(sample, bands, 2.2)
		check(actor.action == "idle", enemy.archetype + " stopping uses idle row")
		sample.ai_state = "attack"
		sample.attack = 0.5
		var hazard := {"owner": enemy.id, "age": 0.5, "delay": 1.0, "duration": 0.4}
		actor.update_state(sample, bands, 3.0, Vector2.DOWN, [hazard])
		check(
			actor.action == "windup" and actor.sprite.frame % 4 == 2,
			enemy.archetype + " warning frame matches hazard age"
		)
		sample.attack = 0.0
		hazard.age = 1.2
		actor.update_state(sample, bands, 3.7, Vector2.DOWN, [hazard])
		check(
			actor.action == "attack" and actor.sprite.frame % 4 == 2,
			enemy.archetype + " strike frame matches hazard age"
		)
		sample.ai_state = "recover"
		actor.update_state(sample, bands, 4.0)
		check(actor.action == "recover", enemy.archetype + " recovery uses separate row")
		var frozen: int = actor.sprite.frame
		for i in 4:
			actor.update_state(sample, bands, 4.0)
		check(actor.sprite.frame == frozen, enemy.archetype + " repeated render freezes animation")
		sample.hp = 25.0
		actor.update_state(sample, bands, 4.1)
		check(
			is_equal_approx(actor.paint_material.get_shader_parameter("coverage"), 0.75),
			enemy.archetype + " body paint retains damage coverage"
		)
		sample.erase("hp")
		actor.update_state(sample, bands, 5.0)
		actor.update_state(sample, bands, 6.0)
		check(
			actor.action == "death" and actor.sprite.frame % 4 == 3,
			enemy.archetype + " corpse settles on final death frame"
		)
	# Return to real runtime values and capture both portrait sizes.
	game.run.data.elapsed = 10.0
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	game.refresh_ui()
	check(before == game.run.data, "rendering never mutates simulation or RNG")
	await capture("roster-540")
	root.size = Vector2i(360, 800)
	await process_frame
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	await capture("roster-360")
	# Real moving globe/camera, all existing companions, and corpse cleanup lifecycle.
	game.run.data.capacity = 6
	game.run.data.slots = []
	for kind in game.run.SPECIES_POOL:
		game.run.data.slots.append(game.run.instance(kind))
	for point in [Vector2(12, 8), Vector2(-15, -25)]:
		game.run.data.player = point
		game._restore_position()
		game.world.tick()
		for actor in game.world.actors.values():
			if actor.has_meta("sprite"):
				check(
					(
						actor.get_meta("sprite").global_basis.z.normalized().dot(
							game.camera.global_basis.z
						)
						> 0.9999
					),
					"actor stays screen-facing across sphere"
				)
	game.run.data.player = Vector2.ZERO
	game._restore_position()
	var corpse: Dictionary = game.run.data.enemies[0].duplicate(true)
	corpse.erase("hp")
	game.run.data.enemies = []
	game.run.data.corpses = [corpse]
	game.world.tick()
	game.run.data.elapsed += 1
	game.world.tick()
	check(
		not game.world.actors.has("enemy_9000") and game.world.actors.has("corpse_9000"),
		"dead enemy changes actor identity without residual live mesh"
	)
	check(
		game.world.actors.corpse_9000.sprite.frame % 4 == 3,
		"world corpse uses final animation frame"
	)
	game.refresh_ui()
	await capture("companions-corpse")
	game.run.data.corpses = []
	game.world.tick()
	check(not game.world.actors.has("corpse_9000"), "converted corpse is removed")
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"passed": failures.is_empty(),
		"scope": "render and animation fixtures; not human/mobile acceptance",
		"hashes": {}
	}
	for file in ["main.gd", "world.gd", "enemy_visual.gd", "actor_2d_test.gd"]:
		report.hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var path := (
		"res://full_game/actor-2d-verification"
		+ ("-headless" if DisplayServer.get_name() == "headless" else "")
		+ ".json"
	)
	var output := FileAccess.open(path, FileAccess.WRITE)
	output.store_string(JSON.stringify(report, "\t"))
	output.close()
	game.queue_free()
	await process_frame
	print("ACTOR_2D ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
