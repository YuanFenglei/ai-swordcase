extends "res://full_game/splash_frames_test.gd"
## Same gameplay camera and real release command for the four accepted starter sprays.
const Shape = preload("res://full_game/spray_shape.gd")
const Coords = Shape.Coords
var output := "user://tests/formal-spray/"
var graphics := false


func execute() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	graphics = DisplayServer.get_name() != "headless"
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/formal-spray.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	for species in ["fox", "bird", "ray", "squirrel"]:
		await cast_replay(species)
	boundaries()
	roof_and_wall()
	moving_target()
	await persistent_pixels()
	game.queue_free()
	await process_frame
	print("FORMAL_SPRAY ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func aim(slot: Dictionary, distance: float) -> Dictionary:
	var origin: Vector2 = game.run.characters.source_position(slot)
	game.run.release_brush(slot, Vector2.UP, origin + Vector2.UP * distance)
	return game.run.data.effects.back()


func cast_replay(species: String) -> void:
	var slot := fixture(species)
	var origin: Vector2 = game.run.characters.source_position(slot)
	game.run.data.player = Vector2(-4, 1.3)
	game._restore_position()
	game.world.tick()
	game.hud.hide()
	game.camera.position = game.world.position_on(origin + Vector2(0, 3.0), 6.3)
	game.camera.look_at(game.world.position_on(origin + Vector2.UP * 1.8, 0.22), game.world.normal(origin))
	var e := aim(slot, 3.0)
	var s: Dictionary = e.spray
	check(is_equal_approx(e.instant, 24) and is_equal_approx(e.dot, 4), species + " real ordinary damage")
	var previous := 0.0
	var frames := [0.02, 0.12, 0.26, 0.44, 0.54, 1.12]
	if species == "ray":
		frames = [0.04, 0.32, 0.72, 0.84, 0.96, 1.28]
	for i in frames.size():
		advance(float(frames[i]) - previous)
		previous = frames[i]
		if species in ["fox", "squirrel"] and i == 0:
			var foot := Coords.planar(Shape.point(s, 0.001, Shape.ROOTS[int(s.kind)]), game.run.world_radius)
			check(game.run.paint_system.pigment_at(foot) == e.color, "immediate CPU query at solid foot")
		if species == "ray" and i <= 2:
			check(game.run.data.ground.is_empty() and not e.has("landed"), "airborne sphere before ground")
			check(game.world.brush_fx.spray_balls.nodes.values()[0] is MeshInstance3D, "airborne mesh")
		if species == "ray" and i == 3:
			check(e.has("landed") and e.landing_surface == "ground", "first physical ground hit")
			check(not game.run.data.ground.is_empty(), "first impact has blue ground pigment")
			check(game.world.brush_fx.spray_balls.nodes.values()[0] is Sprite3D, "atlas after landing")
		if species == "bird" and i == 2:
			var latest := -INF
			for tile in game.run.data.ground.values():
				latest = maxf(latest, Shape.uv_at(s, Coords.position(tile.pos, game.run.world_radius)).x)
			check(latest > 0.15 and latest < 0.66, "left half arrives before the right half")
		if graphics:
			await process_frame
			await process_frame
			RenderingServer.force_draw(false)
			var image := root.get_texture().get_image()
			check(image.save_png(output.path_join("%s-%02d.png" % [species, i])) == OK, "captured real scene")
	check(not game.run.data.ground.is_empty(), species + " deposited")
	if species == "bird":
		check(game.run.paint_system.pigment_at(origin) == -1, "per-pixel query agrees with empty foot")
		check(game.run.paint_system.sample(origin).is_empty(), "sweep leaves feet clear")
		check(game.run.paint_system.sample(origin + Vector2.UP * 0.50).is_empty(), "sweep retains near gap")
		check(is_equal_approx(Shape.point(s, 0.5, 1).distance_to(Coords.position(origin, game.run.world_radius)), 0.8),
			"near strip boundary 0.8 metres")
	elif species != "ray":
		check(Shape.alpha(int(s.kind), Vector2(0.001, Shape.ROOTS[int(s.kind)])) > 0.55,
			"front spray starts on a solid rear run")
		check(s.origin.distance_to(Coords.position(origin, game.run.world_radius)) < 0.001, "root at feet")
	check(game.run.save_game(), species + " saved")
	var resumed := Run.new()
	resumed.save_path = game.run.save_path
	check(resumed.load_game(), species + " loaded")
	if resumed.data.is_empty():
		return
	check(resumed.data.ground.size() == game.run.data.ground.size(), species + " restored ground")
	var saved: Dictionary = resumed.data.paint.stamps[e.stamp_id]
	check(saved.spray.origin.is_equal_approx(e.spray.origin) and saved.spray.axis.is_equal_approx(e.spray.axis)
		and int(saved.spray.kind) == int(e.spray.kind) and saved.mods == e.mods, species + " retained spray projection")
	game.hud.show()


func boundaries() -> void:
	var slot := fixture("ray")
	var e := aim(slot, 3)
	advance(0.3)
	check(game.run.save_game(), "save airborne ball")
	var resumed := Run.new()
	resumed.save_path = game.run.save_path
	check(resumed.load_game(), "load airborne ball")
	if resumed.data.is_empty():
		return
	resumed._tick_paint(0.56)
	advance(0.56)
	check(resumed.data.effects[0].ball.distance_to(e.ball) < 0.002, "resumed sphere lands at same point")
	check(resumed.data.ground.size() == game.run.data.ground.size(), "resume preserves stamp cells")
	slot = fixture("fox")
	slot.ai.pos = Vector2(0, -PI * game.run.world_radius + 1.8)
	e = aim(slot, 4)
	advance(0.6)
	check(game.run.data.ground.values().any(func(t): return t.pos.y > 0), "paint crosses antipodal chart seam")
	check(game.run.data.ground.values().any(func(t): return t.pos.y < 0), "paint on near side of seam")
	slot = fixture("fox")
	slot.ai.pos = game.run.data.node.pos + Vector2(0, 2.5)
	e = aim(slot, 4)
	advance(0.6)
	check(not game.run.data.paint.surfaces.is_empty(), "actual stele intercepts forward spray")
	check(game.run.paint_system.sample(slot.ai.pos + Vector2.UP * 3.0).is_empty(), "no floor behind stele")
	slot = fixture("bird")
	e = aim(slot, 3)
	advance(0.6)
	game.run.data.restored.append({"pos": slot.ai.pos, "radius": 10.0})
	game.run.paint_system.restore()
	check(game.run.data.ground.is_empty(), "recovery clears actual spray")
	aim(slot, 3)
	advance(0.6)
	check(game.run.data.ground.is_empty(), "recovery prevents redeposit")


func roof_and_wall() -> void:
	var slot := fixture("ray")
	var r: float = game.run.world_radius
	var frame := Coords.frame(game.run.data.node.pos, r)
	var start := Coords.planar(frame * Vector3(4.0, 0.0, 0), r)
	var ledge := Coords.planar(frame * Vector3(1.37, 0.0, 0), r)
	slot.ai.pos = start
	game.run.release_brush(slot, start.direction_to(ledge), ledge)
	var e: Dictionary = game.run.data.effects.back()
	advance(0.9)
	check(e.has("landed") and e.get("landing_surface","") != "ground", "otter reaches real stele ledge")
	check(not game.run.data.paint.surfaces.is_empty() and game.run.data.ground.is_empty(), "ledge holds blast without through-floor stamp")
	slot = fixture("ray")
	slot.ai.pos = start
	game.run.release_brush(slot, start.direction_to(game.run.data.node.pos), game.run.data.node.pos)
	e = game.run.data.effects.back()
	var falling := false
	for i in 110:
		advance(1.0 / 120)
		if e.has("landed"):
			break
		if e.velocity.slide(e.ball.normalized()).length() < 0.15:
			falling = true
			check(game.run.data.ground.is_empty() and game.run.data.paint.surfaces.is_empty(), "no colour at wall")
			break
	check(falling, "wall contact redirects sphere down")
	advance(0.65)
	check(e.has("landed"), "wall-stopped sphere eventually lands")


func moving_target() -> void:
	var slot := fixture("squirrel")
	slot.ai.pos = Vector2(0.0, 2.25)
	var e := aim(slot, 3)
	var cell: Vector2 = e.cells[e.cells.size() / 2]
	var enemy: Dictionary = game.run.characters.create_enemy({"archetype":"scraper", "pos":cell,
		"health":1000.0, "elite":false, "boss":false, "encounter":false})
	enemy.grace = 0.0
	enemy.entering = false
	enemy.ai_state = "approach"
	game.world.tick()
	advance(0.6)
	var hits: Array = e.get("impacts", []).filter(func(h): return h.get("actor",0) == enemy.id)
	check(not hits.is_empty() and e.hits == [enemy.id], "real spray dyes and damages moving billboard once")
	if hits.is_empty():
		return
	var hit: Dictionary = hits[0]
	var fx = game.world.brush_fx.impacts
	var before: Vector3 = fx._root(game.world, hit, e)
	enemy.pos += Vector2(0.8, 0)
	game.world.tick()
	var after: Vector3 = fx._root(game.world, hit, e)
	check(before.distance_to(hit.position) < 0.015 and after.distance_to(before) > 0.65, "local impact follows moving target")


func persistent_pixels() -> void:
	if not graphics:
		return
	var slot := fixture()
	var e := aim(slot, 3)
	advance(0.65)
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var cache = game.world.paint_pages.strokes.cache
	var actual: Image = cache.viewport.get_texture().get_image()
	var token: int = game.world.paint_pages.strokes.slots[e.stamp_id] - 7
	var offset := Vector2i(token % 16, floori(token / 16.0)) * 128
	var ink := 0
	var wrong := 0
	for y in 128:
		for x in 128:
			var rect_uv := (Vector2(x,y) + Vector2.ONE * 0.5) / 128
			var v := Shape.ROOTS[0] + (rect_uv.y - Shape.ROOTS[0]) / lerpf(e.spray.w0/e.spray.width,1,rect_uv.x)
			var expected := Shape.alpha(0,Vector2(rect_uv.x,v))
			var observed := actual.get_pixelv(offset + Vector2i(x,y)).r
			ink += int(expected > 0.05)
			wrong += int(absf(expected - observed) > 0.035)
	check(ink > 100 and wrong < 32, "GPU stamp matches CPU rotated and tapered mask: %d / 16384" % wrong)
	advance(2.0)
	await process_frame
	check(cache.viewport.get_texture().get_image().get_data() == actual.get_data(), "GPU stamp survives without redraw")
