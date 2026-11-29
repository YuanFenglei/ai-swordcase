extends SceneTree
## Exercise retired skill controls, body immunity and stable stage markers in the actual scene.
const C = preload("res://full_game/catalog.gd")
const Frames = preload("res://full_game/final_pet_frames.gd")
const DISPLAY_SPECIES = Frames.NAMES
var game
var checks := 0
var failures: Array[String] = []
var screenshots: Array[String] = []
var marker_measurements: Array[Dictionary] = []
static var alpha_bounds_cache: Dictionary = {}


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func projected_bounds(instance: GeometryInstance3D) -> Rect2:
	var bounds := instance.get_aabb()
	var rect := Rect2(game.camera.unproject_position(instance.global_transform * bounds.position), Vector2.ZERO)
	for corner in 8:
		var local := bounds.position + bounds.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1)
		rect = rect.expand(game.camera.unproject_position(instance.global_transform * local))
	return rect


func make_pet(species: String, stage: int) -> Dictionary:
	game.run.data.slots.clear()
	var slot: Dictionary = game.run.instance(species)
	slot.stage = stage
	slot.ai.pos = Vector2(0, -1)
	slot.rostered = true
	game.run.data.slots.append(slot)
	game.run.data.effects.clear()
	game.world.tick()
	return slot


static func opaque_frames(sprite: Sprite3D) -> Dictionary:
	var entry: Dictionary = sprite.get_meta("final_pet")
	var result := {}
	for action in entry.actions.values():
		for animation in action.values():
			var file: String = animation.file
			if not alpha_bounds_cache.has(file):
				var image: Image = Frames.texture(file).get_image()
				var size := Vector2i(animation.frame_width, animation.frame_height)
				var frames: Array[Rect2i] = []
				for frame in int(animation.frame_count):
					var origin := Vector2i(frame % int(animation.columns), frame / int(animation.columns)) * size
					frames.append(visible_alpha_bounds(image.get_region(Rect2i(origin, size))))
				alpha_bounds_cache[file] = frames
			result[file] = alpha_bounds_cache[file]
	return result


static func visible_alpha_bounds(image: Image) -> Rect2i:
	# Imported source pixels, using the character shader's alpha cutoff instead of transparent haze.
	image.convert(Image.FORMAT_RGBA8)
	var data := image.get_data()
	var first := image.get_size()
	var last := Vector2i(-1, -1)
	for index in range(3, data.size(), 4):
		if data[index] <= 72:
			continue
		var pixel := index / 4
		var point := Vector2i(pixel % image.get_width(), pixel / image.get_width())
		first = first.min(point)
		last = last.max(point)
	return Rect2i(first, last - first + Vector2i.ONE) if last.x >= 0 else Rect2i()


static func sample_alpha(shader: ShaderMaterial, frames: Dictionary, texture: Texture2D,
		first: int, next_key: StringName, weight_key: StringName) -> Rect2:
	var boxes: Array = frames[texture.resource_path.get_file()]
	var area := Rect2(boxes[first])
	if float(shader.get_shader_parameter(weight_key)) > 0.0:
		area = area.merge(Rect2(boxes[int(shader.get_shader_parameter(next_key))]))
	return area


static func projected_silhouette(sprite: Sprite3D, camera: Camera3D, frames: Dictionary) -> Rect2:
	var size := sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
	var pixels := Rect2(frames[sprite.texture.resource_path.get_file()][sprite.frame])
	var shader: ShaderMaterial = sprite.material_override
	if shader.get_shader_parameter("frame_blending"):
		pixels = sample_alpha(shader, frames, sprite.texture, sprite.frame, "next_frame", "frame_weight")
		if float(shader.get_shader_parameter("action_weight")) < 0.9999:
			var previous: Texture2D = shader.get_shader_parameter("previous_art")
			var old := sample_alpha(shader, frames, previous, shader.get_shader_parameter("previous_frame"),
				"previous_next", "previous_weight")
			var ratio := size / (previous.get_size() / Vector2(shader.get_shader_parameter("previous_atlas")))
			pixels = pixels.merge(Rect2(old.position * ratio, old.size * ratio))
	var rect := Rect2()
	for corner in 4:
		var pixel := pixels.position + pixels.size * Vector2(corner & 1, (corner >> 1) & 1)
		var point := Vector3(pixel.x - size.x * 0.5 + sprite.offset.x,
			size.y * 0.5 - pixel.y + sprite.offset.y, 0) * sprite.pixel_size
		var screen := camera.unproject_position(sprite.global_transform * point)
		rect = Rect2(screen, Vector2.ZERO) if corner == 0 else rect.expand(screen)
	return rect


func check_head_marker(actor: Node3D, sprite: Sprite3D, images: Dictionary) -> Rect2:
	var stars: Node3D = actor.get_node("StageStars")
	var silhouette := projected_silhouette(sprite, game.camera, images)
	var first := projected_bounds(stars.get_child(0))
	var last := projected_bounds(stars.get_child(-1))
	var row := first.merge(last)
	check(stars.visible and absf(row.get_center().x - silhouette.get_center().x) < 0.8,
		"star row centered above actual opaque art")
	var gap := silhouette.position.y - row.end.y
	check(gap >= 3.0 and gap <= 8.0, "star row clears head with a small gap")
	check(first.size.y >= 10.0 and first.size.y <= 18.0, "individual star remains readable")
	return row


func marker_checks(species: String, stage: int) -> void:
	var slot := make_pet(species, stage)
	await process_frame
	var actor: Node3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]]
	var sprite: Sprite3D = actor.get_meta("sprite")
	var stars: Node3D = actor.get_node("StageStars")
	check(stars.get_child_count() == stage, "stage icon count matches " + species + str(stage))
	for icon: Sprite3D in stars.get_children():
		check(not icon.no_depth_test and icon.texture.resource_path.ends_with("/星级.png"),
			"watercolor star retains ordinary scene depth")
	var images := opaque_frames(sprite)
	for frames in images.values():
		for bounds: Rect2i in frames:
			check(bounds.has_area(), "each authored frame has visible alpha")
	var row := Rect2()
	for direction in 2:
		for age in [0.0, 0.055, 0.16, 0.4, 0.62, 0.75, 0.9, 1.1]:
			var effect := {"age": age, "brush": C.SPECIES[species].brush,
				"active": false, "mods": {}, "direction": Vector2.UP}
			Frames.sample(sprite, age, {"direction": direction, "distance": 0.08, "delta": 1.0 / 60.0}, effect)
			game.world.align_actors()
			row = check_head_marker(actor, sprite, images)
	marker_measurements.append({"species": species, "stage": stage, "width": root.size.x,
		"star_region": [row.position.x, row.position.y, row.size.x, row.size.y]})
	var before: Dictionary = game.run.data.duplicate(true)
	for point in [Vector2(-1.0, -0.6), Vector2(0.4, -1.4), Vector2(1.0, -0.3)]:
		game.world.place(actor, point, 0.02, true)
		game.world.align_actors()
		check_head_marker(actor, sprite, images)
	check(before == game.run.data, "marker positioning cannot mutate authoritative state")
	actor.global_position = Vector3.DOWN * (game.radius + 0.02)
	game.world.align_actors()
	check(not stars.visible, "stars disappear with their owner on the planet backside")
	game.world.place(actor, slot.ai.pos, 0.02, true)
	game.world.align_actors()


func friendly_and_ground_checks() -> void:
	var slot := make_pet("fox", 2)
	var sprite: Sprite3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]].get_meta("sprite")
	game.run.data.paint.bodies["-1"] = {"colors": {"4": 2}, "revision": 1}
	game.run.data.paint.bodies[str(slot.id)] = {"colors": {"4": 2}, "revision": 1}
	game.hero.sprite.material_override.set_shader_parameter("use_local_dye", true)
	sprite.material_override.set_shader_parameter("use_local_dye", true)
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	check(not bool(game.hero.sprite.material_override.get_shader_parameter("use_local_dye")), "hero ignores residual saved body colour")
	check(not bool(sprite.material_override.get_shader_parameter("use_local_dye")), "friendly ignores residual saved body colour")
	check(before == game.run.data, "body display guard does not edit old save data")
	var tile := {"pos": Vector2(0.25, -0.25), "color": 0, "life": 0.0, "damage": 4.0,
		"source": slot.id, "round": 1, "wet_at": 0.0}
	game.world.paint_surface.rebuild(game.world, {"0,-1": tile}, C.COLORS, game.run.settings)
	var lasting: Image = game.world.paint_surface.coverage_image.duplicate()
	tile.life = 8.0
	game.world.paint_surface.rebuild(game.world, {"0,-1": tile}, C.COLORS, game.run.settings)
	check(lasting.get_data() == game.world.paint_surface.coverage_image.get_data(), "life zero keeps full legacy paint colour instead of fading to grey")


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "user://tests/display-" + label + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + label)
	screenshots.append(path)


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/display-rules-save.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 1611})
		game.hud._resume()
		game.run.data.spawn_clock = 10000.0
		game.run.data.node.obstacles = []
		game.run.data.enemies.clear()
		game.run.data.player = Vector2.ZERO
		game._restore_position()
		# Every current species is checked at each of its three growth stages and both visible sides.
		for species in DISPLAY_SPECIES:
			for stage in range(1, 4):
				await marker_checks(species, stage)
			game.refresh_ui()
			if game.hud._focus_lost:
				game.hud._resume()
			await capture("%s-%d" % [species, width])
		friendly_and_ground_checks()
	game.queue_free()
	for frame in 3:
		await process_frame
	var report := {"checks": checks, "failures": failures, "screenshots": screenshots,
		"markers": marker_measurements,
		"display_species": DISPLAY_SPECIES.keys(),
		"scope": "All 24 pets/three growth stages/two sides, actual alpha from all walk/attack clips with independent dimensions, shifted-camera stable markers, depth/backside, friendly dye immunity and permanent paint. Scripted scene checks do not replace phone/human acceptance."}
	FileAccess.open("user://tests/display-rules.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t") + "\n")
	print("DISPLAY_RULES ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
