extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const PaintFixture = preload("res://full_game/paint_fixture_test.gd")
const Frames = preload("res://full_game/movement_frames.gd")
const Style = preload("res://full_game/render_style.gd")
const Visual = preload("res://full_game/enemy_visual.gd")
const Navigation = preload("res://full_game/navigation_hints.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var game


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	call_deferred("execute")


func boss_rules() -> void:
	var run := Run.new()
	run.save_path = "user://tests/formal_assets.json"
	run.new_run(11011)
	var boss: Dictionary = run.data.enemies[0]
	var id: int = boss.id
	var point: Vector2 = boss.pos
	check(boss.boss and boss.dormant, "Boss resident at creation")
	check(point == run.data.map_nodes[6].pos, "Boss at final node")
	run.data.player = point + Vector2(0, 1)
	run.data.firing = false
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	run.attack_visible = func(_point): return true
	run.paint("circle", point, Vector2.UP, 1, 100.0, 10.0, 10.0, -1, false)
	var ground_fixture := {"damage": 100.0, "color": 1, "life": 0.0,
		"source": run.data.slots[0].id, "round": run.data.round}
	check(Run.PaintSystem.State.ground(run.paint_system, point, ground_fixture),
		"Sleeping Boss ground fixture writes through paint authority")
	var floor_sample: Dictionary = run.sample(point)
	check(float(floor_sample.damage) == 100.0 and not floor_sample.get("layers", []).is_empty(),
		"Sleeping Boss ground fixture retains damage and legal paint layers")
	var before := boss.duplicate(true)
	run.damage_enemy(boss, 10000, 0)
	run._tick_ground_damage(2.0)
	run._tick_enemies(20.0)
	check(boss == before, "Sleeping Boss has no damage, dye, movement or AI clocks")
	check(run.data.hazards.is_empty(), "Sleeping Boss emits no attack")
	check(run.pet_target(run.data.hero).is_empty(), "Hero ignores sleeping Boss")
	check(not run.targets.eligible(run.data.slots[0], boss), "Pet ignores sleeping Boss")
	run.data.node = run.data.map_nodes[6]
	run.data.color = run.data.node.schemes[0].color
	PaintFixture.coat(run)
	PaintFixture.open_node(run)
	check(run.data.phase == "explore" and boss.dormant, "Cannot wake before three cleared nodes")
	DirAccess.make_dir_recursive_absolute("user://tests")
	check(run.save_game(), "Save resident Boss")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "Restore resident Boss")
	check(restored.data.enemies.size() == 1 and restored.data.enemies[0].id == id, "Load keeps same Boss")
	run.data.planet_clears = 3
	PaintFixture.coat(run)
	PaintFixture.open_node(run)
	check(run.data.phase == "battle" and not boss.dormant, "Final activation wakes Boss")
	check(boss.id == id and boss.pos == point and run.data.waves.is_empty(), "Wake in place without duplicate portal")
	run.damage_enemy(boss, 12, 2)
	check(boss.hp < boss.max_hp and boss.bands.size() == 1, "Awake Boss takes damage and paint")
	check(run.save_game() and restored.load_game(), "Save and restore active Boss")
	check(not restored.data.enemies[0].dormant, "Active Boss stays active after load")
	run.damage_enemy(boss, boss.hp, 1)
	run.complete_node()
	Run.ResidentBoss.ensure(run)
	check(run.data.planet_won and run.data.enemies.is_empty(), "Dead Boss never respawns")
	var legacy := Run.new()
	legacy.save_path = "user://tests/formal_assets_old.json"
	legacy.new_run(111)
	legacy.data.enemies.clear()
	check(legacy.save_game(), "Write pre-resident checkpoint fixture")
	check(legacy.load_game() and legacy.data.enemies.size() == 1, "Old checkpoint gains one resident Boss")
	Run.ResidentBoss.ensure(legacy)
	check(legacy.data.enemies.size() == 1, "Resident ensure is idempotent")
	legacy.data.enemies.clear()
	legacy.encounters.queue(legacy.data.boss_type, legacy.data.map_nodes[6].pos, true)
	Run.ResidentBoss.ensure(legacy)
	check(legacy.data.enemies.is_empty(), "Legacy pending Boss wave is preserved without duplicate")


func frame_rules() -> void:
	for species in Frames.Final.NAMES:
		for stage in range(1, 4):
			var sprite := Sprite3D.new()
			Frames.setup(sprite, species, stage, 1.5)
			Style.new().sticker(sprite)
			for direction in 2:
				for speed in [2.0, 7.0]:
					var motion := {"direction": direction, "distance": speed * 0.05, "delta": 0.05}
					Frames.Final.sample(sprite, 1.0 + direction, motion, {})
					var expected := "walk"
					check(sprite.get_meta("action") == expected, "%s/%d/%d/%s" % [species, stage, direction, expected])
					var animation := Frames.Final.clip(sprite.get_meta("final_pet"), "walk", direction)
					check(sprite.texture.resource_path.ends_with(str(animation.file)), "Correct direction texture")
					check(not sprite.material_override.get_shader_parameter("frame_blending"), "Movement uses a single frame")
				var animation: Dictionary = sprite.get_meta("art_clip")
				check(sprite.hframes == int(animation.columns) and sprite.vframes == int(animation.rows),
					"Final atlas uses its own cell dimensions")
				var motion := {"direction": direction, "distance": 0.0, "delta": 0.05}
				var effect := {"brush": Run.C.SPECIES[species].brush, "mods": {}, "age": 0.31}
				Frames.Final.sample(sprite, 10.0 + direction, motion, effect)
				check(sprite.get_meta("action") == "attack" and sprite.frame in range(8), "Final pet attack clip")
				check(sprite.material_override.get_shader_parameter("frame_weight") > 0.0, "Attack frames interpolate")
				var sampled: Dictionary = sprite.get_meta("blend_sample").duplicate()
				Frames.Final.sample(sprite, 10.0 + direction, motion, effect)
				check(sampled == sprite.get_meta("blend_sample"), "Paused attack sampling is deterministic")
				Frames.Final.sample(sprite, 10.2 + direction, motion, {})
				check(sprite.get_meta("action") == "idle", "Attack returns to idle")

			sprite.free()
	var sprite := Sprite3D.new()
	Frames.setup(sprite, "hero", 1, 1.8)
	Style.new().sticker(sprite)
	Frames.sample(sprite, Vector2.DOWN, 0.1, 0.02)
	check(not sprite.material_override.get_shader_parameter("frame_blending"), "Legacy hero uses a single frame")
	Frames.sample(sprite, Vector2.RIGHT, 0.1, 0.02)
	check(is_equal_approx(sprite.material_override.get_shader_parameter("action_weight"), 1.0), "Direction change has no crossfade")
	Frames.sample(sprite, Vector2.RIGHT, 0.7, 0.14)
	check(is_equal_approx(sprite.material_override.get_shader_parameter("action_weight"), 1.0), "Movement stays free of crossfade")
	sprite.free()


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	RenderingServer.force_draw(false)
	await process_frame
	var path := "res://../../_local/formal-assets-before/" + label + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "Capture " + label)
	captures.append(path)


func scene_rules() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/formal_assets_scene.json"
	root.add_child(game)
	await process_frame
	game.simulation_enabled = false
	game.ui_action("new_run", {"seed": 11011})
	var boss: Dictionary = game.run.data.enemies[0]
	for size in [Vector2i(540, 960), Vector2i(360, 800)]:
		root.size = size
		await process_frame
		game.run.data.player = Vector2.ZERO
		game._restore_position()
		game.refresh_ui()
		check(not game.hud.snapshot.edge_warnings.any(func(h): return h.kind == "boss"), "Locked sleeping Boss has no hint")
		game.run.data.player = boss.pos + Vector2(0, 5)
		game._restore_position()
		game.world.tick()
		game.refresh_ui()
		check(Navigation.visible(game, boss.pos), "Nearby Boss in view")
		check(not game.hud.snapshot.edge_warnings.any(func(h): return h.kind == "boss"), "Visible Boss has no edge hint")
		var visual: Node3D = game.world.actors["enemy_" + str(boss.id)]
		check(visual.label.text.ends_with("沉睡中"), "Sleeping overhead label")
		check(not visual.label.visible, "Locked Boss name is hidden")
		await capture("sleeping-%d" % size.x)
		var node: Dictionary = game.run.data.map_nodes[0]
		game.run.data.player = node.pos + Vector2(0, 5)
		game._restore_position()
		game.refresh_ui()
		check(not game.hud.snapshot.edge_warnings.any(func(h): return h.kind == "node"), "Visible node has no arrow")
		game.run.encounters.queue("scraper", node.pos, false)
		game.run.data.waves[0].warn = 0.0
		game.run._tick_waves(0.1)
		game.run._tick_enemies(1.0)
		game.world.tick()
		game.refresh_ui()
		check(not game.hud.snapshot.edge_warnings.any(func(h): return h.kind == "enemy"), "Visible mob has no hint")
		var enemy: Dictionary = game.run.data.enemies.back()
		var actor: Node3D = game.world.actors["enemy_" + str(enemy.id)]
		check(not actor.label.visible, "Mob overhead name hidden")
		enemy.pos = game.run.data.player + Vector2(35, 0)
		game.refresh_ui()
		check(not game.hud.snapshot.edge_warnings.any(func(h): return h.kind == "enemy"), "Offscreen mob remains unguided")
		game.run.data.enemies.erase(enemy)
		game.world.tick_actors()
		await capture("node-%d" % size.x)
	await boss_visuals(boss)
	await pet_gallery(boss.pos)
	game.queue_free()
	await process_frame


func boss_visuals(boss: Dictionary) -> void:
	game.run.data.enemies = [boss]
	game.run.data.player = boss.pos + Vector2(0, 5)
	game._restore_position()
	for archetype in Run.Enemies.BOSSES:
		boss.archetype = archetype
		boss.dormant = false
		boss.ai_state = "attack"
		boss.attack = 1.0
		var skill := "gap_ring" if archetype == "erosion" else "stamp"
		var hazard := Run.Enemies.Attacks.create(skill, boss.pos, boss.pos + Vector2(0, 3), true)
		hazard.owner = boss.id
		hazard.age = hazard.delay * 0.5
		game.run.data.hazards = [hazard]
		game.run.data.elapsed += 1
		game.world.tick_actors()
		var visual: Visual = game.world.actors["enemy_" + str(boss.id)]
		check(visual.sprite.vframes == 3, archetype + " secondary rows")
		check(visual.skill == skill and visual.sprite.frame < 48, archetype + " correct secondary selection")
		game.run.data.elapsed += 0.2
		game.world.tick_actors()
		game.refresh_ui()
		await capture(archetype + "-secondary")


func pet_gallery(point: Vector2) -> void:
	game.run.data.enemies.clear()
	game.run.data.hazards.clear()
	game.run.data.slots.clear()
	game.run.data.capacity = 6
	game.run.data.player = point + Vector2(0, 7)
	game._restore_position()
	root.size = Vector2i(540, 960)
	await process_frame
	for stage in [1, 3]:
		game.run.data.slots.clear()
		game.run.data.effects.clear()
		var index := 0
		for species in Frames.Final.NAMES:
			var slot: Dictionary = game.run.instance(species)
			slot.stage = stage
			slot.ai = {"pos": point + Vector2(-3.0 + index * 2.0, 2.0)}
			game.run.data.slots.append(slot)
			index += 1
		game.run.data.elapsed += 0.2
		game.world.tick_actors()
		for slot in game.run.data.slots:
			slot.ai.pos += Vector2(0.1, 0)
		game.run.data.elapsed += 0.05
		game.world.tick_actors()
		game.refresh_ui()
		await capture("pets-stage%d-walk" % stage)
		for slot in game.run.data.slots:
			game.run.paint(Run.C.SPECIES[slot.species].brush, slot.ai.pos, Vector2.RIGHT, 0, 24, 4, 8, slot.id, false)
			game.run.data.effects.back().age = 0.31
		game.run.data.elapsed += 0.2
		game.world.tick_actors()
		for slot in game.run.data.slots:
			var sprite: Sprite3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]].get_meta("sprite")
			check(sprite.get_meta("action") == "attack", "Real scene selects final attack atlas")
		game.run.data.elapsed += 0.2
		game.world.tick_actors()
		await capture("pets-stage%d-attack" % stage)


func execute() -> void:
	boss_rules()
	frame_rules()
	await scene_rules()
	var report := {"checks": checks, "failures": failures, "captures": captures, "display": DisplayServer.get_name()}
	var suffix := "headless" if DisplayServer.get_name() == "headless" else "gpu"
	var file := FileAccess.open("user://tests/formal-assets-" + suffix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t").replace("\n", "\r\n") + "\r\n")
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
