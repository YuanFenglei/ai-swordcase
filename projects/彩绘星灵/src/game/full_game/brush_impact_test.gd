extends "res://full_game/splash_frames_test.gd"
## Compare the real collision, deposited surface and first rendered spray at gameplay resolutions.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
var samples: Array = []


func execute() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/brush-impacts.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		var slot := fixture()
		var node: Vector2 = game.run.data.node.pos
		game.run.data.player = node + Vector2(3, 4)
		game._restore_position()
		game.world.tick()
		var focus: Vector3 = game.world.position_on(node, 1.0)
		game.camera.position = game.world.position_on(node + Vector2(1.1, -6.2), 2.8)
		game.camera.look_at(focus, game.world.normal(node))
		for low in [false, true]:
			game.run.settings.low_fx = low
			game.run.settings.reduce_flash = low
			for color in 6:
				await _strike(slot, node, color, width, low)
	_ground_and_clear()
	_overlap()
	_moving_body()
	_seam()
	_legacy_flat()
	var path := "user://tests/brush-impacts-report.json"
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(samples, "\t") + "\n")
	game.queue_free()
	await process_frame
	print("BRUSH_IMPACTS ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func _strike(slot: Dictionary, node: Vector2, color: int, width: int, low: bool) -> void:
	# Aim beyond the near face and alternate a quarter-metre offset across the edge.
	var origin := node + Vector2(0.25 * (color % 2), -4.5)
	game.run.paint("circle", origin, Vector2.DOWN, color, 24, 4, 0, slot.id, false, {"target_distance": 4.5})
	var effect: Dictionary = game.run.data.effects.back()
	var plan: Dictionary = effect.flights["0"]
	advance(0.619)
	var sprites: Array = game.world.brush_fx.frames.flight.sprites
	check(sprites.any(func(s): return s.visible and s.position.distance_to(plan.end) < 0.05),
		"last flight frame reaches clipped trajectory")
	if width == 360 and low and DisplayServer.get_name() != "headless":
		var before := await _frame_image()
		before.save_png("user://tests/impact-replay-%02d-00.png" % color)
	advance(0.04)
	var surface_hits: Array = effect.get("impacts", []).filter(func(hit):
		return str(hit.surface).begins_with("node:") and hit.position.distance_to(plan.end) < 0.015)
	check(not surface_hits.is_empty(), "first contact and clipped flight share the visible face")
	if surface_hits.is_empty():
		return
	var hit: Dictionary = surface_hits[0]
	var surface: Dictionary = game.run.paint_system.space.surfaces[hit.surface]
	var local: Vector3 = surface.inverse * hit.position
	var record: Dictionary = game.run.data.paint.surfaces[hit.surface]
	check(surface.geometry.nearby(local, 0.20).any(func(id): return record.colors.get(str(id)) == color),
		"accepted face actually holds latest pigment")
	var fx = game.world.brush_fx.impacts
	var screen: Vector2 = game.camera.unproject_position(hit.position)
	var gap := INF
	var stride := 3 if low else 5
	for i in range(0, fx.multimesh.visible_instance_count, stride):
		var point: Vector3 = fx.multimesh.get_instance_transform(i).origin
		gap = minf(gap, screen.distance_to(game.camera.unproject_position(point)))
	check(gap < 0.5, "rendered root projects within half a pixel of accepted collision")
	if DisplayServer.get_name() != "headless":
		await _pixels_at_hit(screen, color, width, low, gap)
		if width == 360 and low:
			for i in 6:
				var image := await _frame_image()
				image.save_png("user://tests/impact-replay-%02d-%02d.png" % [color, i + 1])
				advance(0.04)
	advance(0.45)
	check(not fx.visible, "transient drops retire while the painted face persists")


func _pixels_at_hit(screen: Vector2, color: int, width: int, low: bool, gap: float) -> void:
	var fx = game.world.brush_fx.impacts
	var shown := await _frame_image()
	fx.hide()
	var settled := await _frame_image()
	fx.show()
	var scale: Vector2 = Vector2(shown.get_size()) / game.get_viewport().get_visible_rect().size
	var center := Vector2i(screen * scale)
	var region := Rect2i(center - Vector2i(16, 16), Vector2i(33, 33)).intersection(Rect2i(Vector2i.ZERO, shown.get_size()))
	var changed := 0
	var pigment := 0
	var colored_drops := 0
	var values: Array[float] = []
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var a := shown.get_pixel(x, y)
			var b := settled.get_pixel(x, y)
			if _pixel_difference(a, b) > 0.05:
				changed += 1
				if a.s > 0.14 and _nearest_hue(a) == color:
					colored_drops += 1
			if b.s > 0.14 and _nearest_hue(b) == color:
				pigment += 1
				values.append(b.get_luminance())
	check(changed > 1, "separate splash is visible at contact in the GPU frame")
	check(colored_drops > 1, "visible drops also retain the attack hue in shadow")
	check(pigment > 2, "latest hue survives on the struck surface")
	values.sort()
	var relief := 0.0
	if not values.is_empty():
		relief = values[floori((values.size() - 1) * 0.9)] - values[floori((values.size() - 1) * 0.1)]
	check(relief > 0.008, "the painted stone retains light and dark detail within its own hue")
	samples.append({"width": width, "low_fx": low, "color": color,
		"root_error_px": gap, "splash_pixels": changed, "pigment_pixels": pigment,
		"colored_drops": colored_drops, "surface_luma_p90_p10": relief})
	shown.save_png("user://tests/contact-%d-%s-%d.png" % [width, str(low), color])


func _frame_image() -> Image:
	for i in 2:
		await process_frame
		if game.paused:
			game.hud._resume()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _nearest_hue(pixel: Color) -> int:
	var closest := -1
	var distance := INF
	for i in C.COLORS.size():
		var diff := absf(wrapf(pixel.h - C.COLORS[i].h, -0.5, 0.5))
		if diff < distance:
			distance = diff
			closest = i
	return closest


func _ground_and_clear() -> void:
	fixture()
	for brush in Frames.config.pools:
		var effect := release(brush)
		advance(0.73)
		var roots: Array = effect.get("impacts", []).filter(func(hit): return hit.surface == "ground")
		check(not roots.is_empty(), brush + " emits a real ground impact")
		for hit in roots:
			var point := Coordinates.planar(hit.position, game.radius)
			var part := int(hit.part)
			var entry: Dictionary = Frames.config.assets[Frames.asset(effect, part)]
			var uv := Frames.uv(effect, point, Frames.asset(effect, part), part)
			var image: Image = load(entry.atlas).get_image()
			var size := Vector2i(entry.frame_size[0], entry.frame_size[1])
			var age := effect.duplicate()
			age.age = float(hit.at) + 0.00001
			var frame := Frames.frame(age, Frames.asset(effect, part), part)
			var offset := Vector2i(frame % 4, floori(frame / 4.0)) * size
			var texture_pixel := (uv * Vector2(size) - Vector2.ONE * 0.5).clamp(Vector2.ZERO, Vector2(size - Vector2i.ONE))
			var lo := Vector2i(texture_pixel)
			var hi := (lo + Vector2i.ONE).min(size - Vector2i.ONE)
			var f := texture_pixel - Vector2(lo)
			var top := image.get_pixelv(offset + lo).lerp(image.get_pixelv(offset + Vector2i(hi.x, lo.y)), f.x)
			var bottom := image.get_pixelv(offset + Vector2i(lo.x, hi.y)).lerp(image.get_pixelv(offset + hi), f.x)
			check(top.lerp(bottom, f.y).a >= 0.15,
				"%s part %d root is on source ink at %.6f, frame %d, UV %s" % [brush, part, hit.at, frame, uv])
		game.run.clear_paint(Vector2.ZERO, 40)
		game.world.tick()
		check(not game.world.brush_fx.impacts.visible, "clear removes outstanding ground feedback")
		advance(0.4)


func _overlap() -> void:
	var slot := fixture()
	for color in 6:
		var origin := Vector2(-6.0 + color * 2.4, 0.25)
		game.run.paint("circle", origin, Vector2.UP, color, 24, 4, 0, slot.id, false, {"target_distance": 2.6})
		advance(0.015)
	advance(0.66)
	for low in [false, true]:
		game.run.settings.low_fx = low
		game.world.tick()
		var batch: MultiMesh = game.world.brush_fx.impacts.multimesh
		check(batch.visible_instance_count >= 3 * 6, "six simultaneous contacts retain their own droplets")
		var colors := {}
		for i in batch.visible_instance_count:
			colors[_nearest_hue(batch.get_instance_color(i))] = true
		check(colors.size() == 6, "six overlapping attacks retain six independent splash hues")


func _moving_body() -> void:
	var slot := fixture()
	var enemy := Run.ActorFactory.enemy(997, {"archetype": "scraper", "pos": Vector2.ZERO,
		"health": 1000.0, "boss": false, "elite": false}, Vector2.ZERO)
	enemy.entering = false
	enemy.grace = 0.0
	game.run.data.enemies = [enemy]
	game.world.tick()
	var brush_origin := Vector2(0, 2.0)
	game.run.paint("vertical", brush_origin, Vector2.UP, 3, 1, 0, 0, slot.id, false, {"base_reach": 3.5})
	var effect: Dictionary = game.run.data.effects.back()
	advance(0.55)
	var bodies: Array = effect.get("impacts", []).filter(func(hit): return int(hit.actor) == 997)
	check(not bodies.is_empty(), "brush contacts the opaque moving sticker through its actual plane")
	if bodies.is_empty():
		return
	var hit: Dictionary = bodies[0]
	var fx = game.world.brush_fx.impacts
	var before: Vector3 = fx._root(game.world, hit, effect)
	check(before.distance_to(hit.position) < 0.01, "contact UV reconstructs the same world point")
	enemy.pos += Vector2(0.8, 0.0)
	game.world.tick()
	var after: Vector3 = fx._root(game.world, hit, effect)
	check(after.distance_to(before) > 0.65, "the splash root follows the painted sticker")
	check(hit.position.distance_to(before) < 0.01, "detached drops retain their original launch position")
	var old := effect.duplicate(true)
	old.erase("impacts")
	old.erase("flights")
	check(SaveEffects.brush(old), "older in-flight records can resume without impact data")
	var invalid := effect.duplicate(true)
	invalid.impacts[0].normal = Vector3.ZERO
	check(not SaveEffects.brush(invalid), "a corrupt saved impact normal fails before presentation")


func _seam() -> void:
	for distance in [-0.45, 0.45]:
		var p: Vector2 = Vector2.RIGHT.rotated(0.3) * (PI * game.radius + distance)
		var position_on_sphere := Coordinates.position(p, game.radius)
		var result := Coordinates.planar_near(position_on_sphere, game.radius, p)
		check(result.distance_to(p) < 0.001, "actual ground hit stays on its stroke chart across the antipode")


func _legacy_flat() -> void:
	fixture()
	var effect := release("circle")
	game.run.data.paint.stamps.erase(effect.stamp_id)
	effect.erase("stamp_id")
	effect.erase("flights")
	advance(0.65)
	check(game.run.data.ground.values().any(func(tile): return not tile.has("stamp_id")),
		"pre-atlas in-flight records still deposit their flat pigment")
	check(game.world.brush_fx.impacts.visible, "pre-atlas flat cells can display their actual contact")
