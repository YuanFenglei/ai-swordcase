extends SceneTree
## Real-world, isolated presentation fixtures; contacts use the existing paint authority.
const C = preload("res://full_game/catalog.gd")
const Motion = preload("res://full_game/brush_motion.gd")
var game
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var samples: Array[Dictionary] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func snapshot() -> Image:
	for i in 4:
		await process_frame
		# Only this explicitly frozen fixture dismisses desktop focus pause overlays.
		if game.paused:
			game.set_paused(false)
	RenderingServer.force_draw(false)
	return root.get_texture().get_image()


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := await snapshot()
	var path := "res://full_game/evidence/paint-feedback-" + name + ".png"
	check(image.get_size() == root.size, "capture matches actual viewport " + name)
	check(image.save_png(ProjectSettings.globalize_path(path)) == OK, "GPU capture " + name)
	check(
		not game.paused and not game.simulation_enabled,
		"capture is frozen gameplay without pause page " + name
	)
	captures.append(path)


func fixture(species: String, low: bool) -> Dictionary:
	game.ui_action("new_run", {"seed": 9241})
	game.hud._resume()
	game.run.settings.low_fx = low
	game.run.settings.reduce_flash = low
	game.run.data.firing = false
	game.run.data.elapsed = 10.0
	game.run.data.spawn_clock = 10000.0
	game.run.data.waves = []
	game.run.data.hazards = []
	game.run.data.effects = []
	game.run.data.ground = {}
	game.run.data.corpses = []
	game.run.data.slots = [game.run.instance(species)]
	game.run.data.hero.species = species
	game.run.data.color = int(C.SPECIES[species].color)
	game.run.data.node.obstacles = []
	game.run.data.player = Vector2.ZERO
	game.run.data.facing = Vector2.UP
	game.run.ground_revision += 1
	var enemy := {
		"id": 99101,
		"archetype": "scraper",
		"pos": Vector2(0, -3.0),
		"facing": Vector2.DOWN,
		"hp": 75.0,
		"max_hp": 100.0,
		"boss": false,
		"elite": false,
		"grace": 0.0,
		"entering": false,
		"ai_state": "approach",
		"colors": [0.25, 0.0, 0.0, 0.0, 0.0, 0.0],
		"last_color": 0,
		"bands": [{"color": 0, "end": 0.25}]
	}
	var outside: Dictionary = enemy.duplicate(true)
	outside.id = 99102
	outside.pos = Vector2(6.0, -3.0)
	game.run.data.enemies = [enemy, outside]
	game.run.message = ("横刷染色" if species == "squirrel" else "圆印染色") + " · 实机场景夹具"
	game._restore_position()
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	return enemy


func body_parameter(name: String) -> float:
	return float(game.world.actors.enemy_99101.paint_material.get_shader_parameter(name))


func readonly_render(label: String) -> void:
	var state: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	check(state == game.run.data, label + " renderer leaves authoritative state untouched")


func contact_advance(seconds: float) -> void:
	# Explicit contact-clock fixture: same authority called by Run.tick, no AI movement.
	var steps := maxi(1, int(round(seconds / 0.01)))
	for i in steps:
		game.run.data.elapsed += seconds / steps
		game.run._tick_paint(seconds / steps)
	game.world.tick()
	game.refresh_ui()


func display_advance(seconds: float) -> void:
	# Sample visual settling independently after the authoritative contact is complete.
	game.run.data.elapsed += seconds
	game.world.tick()
	game.refresh_ui()


func body_integration() -> void:
	var enemy := fixture("ray", false)
	check(
		game.run.save_path == "user://tests/paint_feedback_test.json",
		"test uses an isolated save path"
	)
	check(
		is_equal_approx(body_parameter("display_coverage"), 0.25),
		"restored body colour appears without replaying impact"
	)
	game.run.damage_enemy(enemy, 25.0, 2, Vector2.ZERO)
	readonly_render("real damage")
	check(is_equal_approx(enemy.hp, 50.0), "real damage authority updates HP immediately")
	check(
		enemy.bands.size() == 2 and is_equal_approx(enemy.bands[1].end, 0.5),
		"real damage preserves old colour and appends new coverage"
	)
	check(
		is_equal_approx(body_parameter("coverage"), 0.5),
		"authority coverage remains immediate in the real world"
	)
	check(
		is_equal_approx(body_parameter("display_coverage"), 0.25),
		"new real-world dye begins at the previous visible boundary"
	)
	display_advance(0.09)
	check(
		absf(body_parameter("display_coverage") - 0.375) < 0.001,
		"real-world dye advances between old and new coverage"
	)
	var actor: Node3D = game.world.actors.enemy_99101
	check(actor.dye_scale != Vector3.ONE, "world receives a short local impact scale")
	var position_before: Vector3 = actor.position
	var scale_before: Vector3 = actor.dye_scale
	var coverage_before := body_parameter("display_coverage")
	var wet_before := body_parameter("wet_amount")
	var frame_before: int = actor.sprite.frame
	for i in 4:
		readonly_render("frozen body")
	check(
		actor.position == position_before and actor.dye_scale == scale_before,
		"pause sampling never moves the enemy or advances impact"
	)
	check(
		(
			body_parameter("display_coverage") == coverage_before
			and body_parameter("wet_amount") == wet_before
		),
		"pause freezes body dye and wet front"
	)
	check(actor.sprite.frame == frame_before, "pause freezes existing directional animation")
	game.run.settings.low_fx = true
	game.run.settings.reduce_flash = true
	readonly_render("low effects")
	check(
		is_zero_approx(body_parameter("wet_amount")),
		"reduced flash reaches the real enemy material"
	)
	check(
		actor.paint_material.get_shader_parameter("body_low_fx"),
		"low effects reaches the real enemy material"
	)
	check(is_equal_approx(enemy.hp, 50.0), "visual settings do not change damage")
	display_advance(0.5)
	check(
		is_equal_approx(body_parameter("display_coverage"), 0.5),
		"dye settles at the authority coverage"
	)
	check(actor.dye_scale == Vector3.ONE, "real-world impact returns to its original artwork scale")
	game.run.damage_enemy(enemy, 1000.0, 4, Vector2.ZERO)
	readonly_render("death")
	check(
		game.run.data.enemies.size() == 1 and game.run.data.corpses.size() == 1,
		"death still removes the live enemy and retains one corpse"
	)
	check(game.run.data.fragments.size() == 1, "death still drops its resource exactly once")
	check(
		is_equal_approx(
			float(
				game.world.actors.corpse_99101.paint_material.get_shader_parameter(
					"display_coverage"
				)
			),
			1.0
		),
		"corpse immediately shows complete dye"
	)


func brush_integration(brush: String, low: bool, size: Vector2i) -> void:
	root.size = size
	await process_frame
	var species := "squirrel" if brush == "horizontal" else "turtle"
	var enemy := fixture(species, low)
	var color := int(C.SPECIES[species].color)
	game.run.paint(
		brush, Vector2.ZERO, Vector2.UP, color, 12.0, 0.0, 8.0, -1, false, {"target_distance": 3.0}
	)
	var effect: Dictionary = game.run.data.effects[0]
	var arrival := Motion.arrival(effect, enemy.pos)
	contact_advance(arrival - 0.02)
	check(is_equal_approx(enemy.hp, 75.0), brush + " contact keeps original damage delay")
	contact_advance(0.04)
	check(
		is_equal_approx(enemy.hp, 63.0),
		brush + " damages its target once through existing contact authority"
	)
	check(
		is_equal_approx(game.run.data.enemies[1].hp, 75.0),
		brush + " does not damage a target outside the footprint"
	)
	check(
		game.run.data.effects[0].hits == [enemy.id],
		brush + " retains source-local contact deduplication"
	)
	check(not game.run.data.ground.is_empty(), brush + " leaves authoritative coloured ground")
	var ground: Dictionary = game.run.data.ground.duplicate(true)
	check(
		ground.values().all(func(cell): return int(cell.color) == color),
		brush + " ground keeps its source colour"
	)
	display_advance(0.19)
	readonly_render(brush + " contact")
	var styles = game.world.brush_fx.styles
	var family := "sweep" if brush == "horizontal" else "burst"
	check(styles.counts[family] > 0, brush + " renders its contact family in full and low effects")
	var mesh: Mesh = styles.nodes[family].mesh
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var shader_clock := float(game.world.paint_surface.material.get_shader_parameter("paint_clock"))
	for i in 3:
		readonly_render(brush + " frozen")
	check(
		(
			vertices == styles.nodes[family].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			and uv == styles.nodes[family].mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		),
		brush + " pause freezes contact geometry and atlas interpolation"
	)
	check(
		(
			shader_clock
			== float(game.world.paint_surface.material.get_shader_parameter("paint_clock"))
		),
		brush + " pause freezes wet-ground clock"
	)
	check(
		game.run.data.ground == ground, brush + " visual settling never modifies ground authority"
	)
	check(
		game.world.paint_surface.material.get_shader_parameter("low_fx") == low,
		brush + " ground receives the selected effects setting"
	)
	var body_screen: Vector2 = game.camera.unproject_position(
		game.world.actors.enemy_99101.global_position
	)
	check(
		game.hud.playfield_rect().has_point(body_screen),
		brush + " real target is inside the visible gameplay region"
	)
	await capture("%s-%d-%s" % [brush, size.x, "low" if low else "full"])
	contact_advance(0.3)
	check(is_equal_approx(enemy.hp, 63.0), brush + " later animation frames never add another hit")
	var before_ground: Dictionary = game.run.data.ground.duplicate(true)
	display_advance(0.9)
	check(
		game.run.data.ground == before_ground,
		brush + " wet-to-dry presentation retains footprint and source data"
	)
	check(
		is_equal_approx(body_parameter("display_coverage"), 0.37),
		brush + " body finishes at actual damage coverage"
	)
	samples.append(
		{
			"brush": brush,
			"low_fx": low,
			"width": size.x,
			"contact_seconds": arrival,
			"hp_after": enemy.hp,
			"ground_cells": ground.size(),
			"body_coverage": body_parameter("display_coverage")
		}
	)


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/paint_feedback_test.json"
	game.simulation_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	body_integration()
	await brush_integration("horizontal", false, Vector2i(540, 960))
	await brush_integration("circle", true, Vector2i(540, 960))
	await brush_integration("circle", false, Vector2i(360, 800))
	await brush_integration("horizontal", true, Vector2i(360, 800))
	var hashes := {}
	for path in [
		"paint_feedback_test.gd",
		"enemy_visual.gd",
		"body.gdshaderinc",
		"body_dye_rank.gd",
		"world.gd",
		"paint.gdshader",
		"paint_style_fx.gd",
		"paint_contact.gdshader",
		"brush_fx.gd",
		"run_state.gd",
		"brush_motion.gd"
	]:
		hashes[path] = FileAccess.get_sha256("res://full_game/" + path)
	var report := {
		"date": "2026-11-10",
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"renderer": DisplayServer.get_name(),
		"captures": captures,
		"samples": samples,
		"source_sha256": hashes,
		"scope":
		"real main.tscn with isolated save; explicit real damage and contact-clock fixtures, full/low effects, 360/540 viewports; no natural playthrough, phone, performance or human art acceptance"
	}
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var output := FileAccess.open(
		"res://full_game/paint-feedback-verification" + suffix + ".json", FileAccess.WRITE
	)
	output.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	output.close()
	game.queue_free()
	await process_frame
	print("PAINT_FEEDBACK ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
