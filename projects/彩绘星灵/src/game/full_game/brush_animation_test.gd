extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const C = preload("res://full_game/catalog.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var game


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func advance(s, seconds: float) -> void:
	for i in int(round(seconds / 0.02)):
		s.tick(0.02)


func fresh():
	var s = Run.new()
	s.new_run(8402)
	s.data.node.pos = Vector2(0, -30)
	s.data.firing = false
	return s


func rules() -> void:
	var old_count := 0
	var new_count := 0
	for x in range(-10, 11):
		for y in range(-10, 1):
			var p := Vector2(x + 0.5, y + 0.5) * 0.5
			if p.length() <= 4.5 and absf(atan2(p.x, -p.y)) <= deg_to_rad(50):
				old_count += 1
			if C.inside("bucket", p, Vector2.ZERO, Vector2.UP):
				new_count += 1
	check(
		new_count < old_count * 0.4 and new_count > 12,
		"bucket covers under 40 percent of old grid without becoming a dot"
	)
	check(
		not C.inside("bucket", Vector2(0, -3.1), Vector2.ZERO, Vector2.UP),
		"bucket no longer reaches old far field"
	)
	for species in ["fox", "squirrel", "ray", "bird", "turtle", "moth"]:
		var s = fresh()
		s.data.slots = [s.instance(species)]
		s.ordinary_round()
		check(
			s.data.ground.is_empty() and s.data.ink[0] == 52,
			species + " pays once before visible contact"
		)
		var expected: Array = s.data.effects[0].cells.duplicate()
		advance(s, 0.30)
		var partial: int = s.data.ground.size()
		check(
			partial > 0 and partial < expected.size(),
			species + " progressively paints a partial footprint"
		)
		var frozen = s.data.duplicate(true)
		s.data.panel = "pause"
		advance(s, 0.20)
		s.data.panel = ""
		check(s.data == frozen, species + " pause freezes drawing, particles and clocks")
		s.data.player = Vector2(20, 20)
		s.data.facing = Vector2.RIGHT
		s.select_color(2)
		advance(s, 0.40)
		check(
			(
				s.data.ground.size() == expected.size()
				and s.data.ground.values().all(func(t): return t.color == 0 and expected.has(t.pos))
			),
			species + " release locks colour and world footprint despite movement"
		)
		check(s.data.ink[0] == 52, species + " animation adds no extra payment")
		var copy = fresh()
		copy.settings.low_fx = true
		copy.settings.reduce_flash = true
		copy.data.slots = [copy.instance(species)]
		copy.ordinary_round()
		advance(copy, 0.70)
		check(
			copy.data.ground == s.data.ground,
			species + " low effects preserves exact contact and ground"
		)
	var switching = fresh()
	switching.data.slots = [switching.instance("fox"), switching.instance("bird")]
	switching.ordinary_round()
	switching.select_starling(switching.data.slots[1].id)
	advance(switching, 0.70)
	check(
		switching.data.ground.values().all(func(t): return t.source == switching.data.slots[0].id),
		"switching starling cannot replace an in-flight stroke"
	)
	var s = fresh()
	s.data.node.pos = Vector2(0, -2.6)
	s.data.firing = true
	s.ordinary_round()
	check(s.data.node.charge == 0, "core does not charge before splash reaches it")
	advance(s, 0.70)
	check(s.data.node.charge == 50, "core charges exactly once on contact")
	advance(s, 3.0)
	check(s.data.phase == "battle", "two normal timed rounds still activate core")
	s = fresh()
	s.data.node.pos = Vector2(0, -2.6)
	s.data.firing = true
	s.ordinary_round()
	s.set_firing()
	advance(s, 0.70)
	check(
		s.data.node.charge == 0 and not s.data.ground.is_empty(),
		"stopping prevents delayed recharge but released paint lands"
	)
	s = fresh()
	s.data.node.obstacles = [{"pos": Vector2(0, -1.5), "radius": 0.7}]
	s.ordinary_round()
	advance(s, 0.70)
	check(s.sample(Vector2(0, -2.5)).is_empty(), "animation cannot paint through a wall")
	s = fresh()
	s.ordinary_round()
	advance(s, 0.30)
	s.save_path = "user://brush_animation_resume.json"
	check(s.save_game(), "partially drawn exploration saves")
	var resumed = Run.new()
	resumed.save_path = s.save_path
	check(resumed.load_game(), "partially drawn exploration loads")
	advance(s, 0.40)
	advance(resumed, 0.40)
	var same: bool = s.data.ground.size() == resumed.data.ground.size()
	for key in s.data.ground:
		var tile: Dictionary = resumed.data.ground.get(key, {})
		same = same and not tile.is_empty()
		if not tile.is_empty():
			same = (
				same
				and tile.color == s.data.ground[key].color
				and tile.source == s.data.ground[key].source
				and is_equal_approx(tile.life, s.data.ground[key].life)
				and is_equal_approx(tile.wet_at, s.data.ground[key].wet_at)
			)
	check(same, "resume continues remaining contact without duplicate cells")
	var enemy = {
		"id": 19,
		"hp": 100.0,
		"max_hp": 100.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"pos": Vector2(0, -2.5),
		"boss": false
	}
	s = fresh()
	s.data.enemies = [enemy]
	s.paint("bucket", Vector2.ZERO, Vector2.UP, 0, 24, 0, 8, 0, false)
	advance(s, 0.20)
	check(enemy.hp == 100, "enemy is untouched ahead of flying paint")
	advance(s, 0.50)
	check(enemy.hp == 76, "enemy receives exactly one contact hit across many animation frames")
	s.clear_paint(Vector2.ZERO, 10)
	advance(s, 0.40)
	check(s.data.ground.is_empty(), "settled splash tail cannot resurrect enemy-cleared paint")
	s = fresh()
	s.ordinary_round()
	s.data.step = 1
	s.prepare_node(0)
	advance(s, 0.70)
	check(
		s.data.effects.is_empty() and s.data.ground.is_empty(),
		"node transition cancels old drawing"
	)


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://full_game/evidence/brush-" + label + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "GPU capture " + label)
	captures.append(path)


func run() -> void:
	rules()
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://brush_animation_scene.json"
	root.add_child(game)
	game.simulation_enabled = false
	game.set_physics_process(false)
	for species in ["fox", "squirrel", "ray", "bird", "turtle", "moth"]:
		game.ui_action("new_run", {"seed": 8402})
		var s = game.run
		s.data.firing = false
		s.data.slots = [s.instance(species)]
		s.data.facing = Vector2.UP
		s.ordinary_round()
		for segment in 3:
			advance(s, [0.18, 0.18, 0.34][segment])
			game.world.tick()
			game.refresh_ui()
			await capture(species + "-%d" % segment)
		check(
			game.world.ground_mesh.mesh.get_surface_count() == 1,
			species + " real scene renders completed paint"
		)
		check(
			game.world.brush_fx.splash_node.mesh.get_surface_count() == 1,
			species + " real scene renders textured splash frames"
		)
	game.run.settings.low_fx = true
	game.run.settings.reduce_flash = true
	game.run.data.cooldown = 0
	game.run.ordinary_round()
	advance(game.run, 0.30)
	game.world.tick()
	await capture("low-fx")
	check(game.world.brush_fx.quad_count <= 4, "low effects bounds decorative quads")
	var frozen = game.run.data.duplicate(true)
	game.set_paused(true)
	game.simulation_enabled = true
	game._physics_process(0.1)
	check(game.run.data == frozen, "actual scene pause freezes mid-animation")
	game.simulation_enabled = false
	game.ui_action("new_run", {"seed": 8402})
	game.hud.close_page()
	game.set_paused(false)
	game.run.settings.low_fx = false
	game.run.settings.reduce_flash = false
	game.run.data.firing = false
	game.run.data.facing = Vector2(-0.8, -0.6)
	game._restore_position()
	game.run.ordinary_round()
	for segment in 3:
		advance(game.run, [0.18, 0.18, 0.34][segment])
		game.world.tick()
		game.refresh_ui()
		await capture("base-%d" % segment)
	root.size = Vector2i(360, 800)
	game.world.tick()
	await capture("base-narrow")
	var hashes := {}
	for file in [
		"run_state.gd",
		"catalog.gd",
		"brush_motion.gd",
		"brush_fx.gd",
		"paint_surface.gd",
		"paint.gdshader"
	]:
		hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"hashes": hashes,
		"renderer": DisplayServer.get_name(),
		"date": "2026-11-09",
		"scope":
		"Simulation timing, isolated saves and real scene frames; no phone or human balance acceptance"
	}
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var output := FileAccess.open(
		"res://full_game/brush-animation-verification" + suffix + ".json", FileAccess.WRITE
	)
	output.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("BRUSH_ANIMATION ", checks, " checks; failures: ", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
