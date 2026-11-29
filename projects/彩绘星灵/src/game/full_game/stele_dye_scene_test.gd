extends SceneTree
## Real formal scene regression: the collision registry also owns the visible node shape.
const Frames = preload("res://full_game/splash_frames.gd")
const Main = preload("res://full_game/main.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const State = preload("res://full_game/paint_state.gd")
const SteleSurface = preload("res://full_game/stele_surface.gdshader")
var game: Node3D
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FAIL: ", label)


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	root.size = Vector2i(540, 960)
	game = Main.new()
	game.injected_save_path = "user://tests/stele-dye.json"
	game.simulation_enabled = false
	root.add_child(game)
	for i in 4:
		await process_frame
	game.run.new_run(1500)
	game.run.data.spawn_clock = 100000.0
	game.run.data.enemies = []
	game.run.data.player = game.run.data.node.pos + Vector2(0, -5)
	game._restore_position()
	game.world.tick()
	var space: RefCounted = game.run.paint_system.space
	check_single_stele(space)
	check_rocks(space)
	check_wet_stele(space)
	var decor: MeshInstance3D = game.world.static_root.get_node("SpringDecor/SpringDecorMesh")
	var material: ShaderMaterial = decor.material_override
	check(get_nodes_in_group("full_supply").is_empty(), "retired supply stickers are absent")
	check(space.surfaces.values().all(func(s): return s.kind != "stand"),
		"retired supply stands have neither a displayed mesh nor a paint collider")
	check(material.shader == preload("res://full_game/spring_decor.gdshader"), "actual spring decor opts into attack paint")
	var point: Vector2 = game.run.data.player + Vector2(3, 0)
	var shrubs: Array = decor.get_meta("shrub_points", [])
	check(shrubs.size() == 70, "real scene retains all clustered shrubs")
	var distance := INF
	for shrub in shrubs:
		var candidate := Vector2(shrub).distance_to(game.run.data.node.pos)
		if candidate < distance:
			distance = candidate
			point = shrub
	var direction := (Vector2(game.run.data.node.pos) - point).normalized()
	game.run.paint("horizontal", point - direction * 4.5, direction,
		2, 24, 0, 8, game.run.data.slots[0].id, false)
	for i in 30:
		game.run.data.elapsed += 0.02
		game.run._tick_paint(0.02)
	check(not game.run.data.ground.is_empty(), "real brush attack reaches canonical ground paint")
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.tick()
	var dye: Texture2DArray = material.get_shader_parameter("ground_pages")
	check(dye != null, "actual attack paint reaches decor material")
	if dye != null:
		check(dye == game.world.paint_pages.texture, "decor binds the canonical planet pages")
		check(material.get_shader_parameter("stroke_records") == game.world.paint_pages.strokes.texture,
			"decor uses the planet's stroke projection and timing")
		check(material.get_shader_parameter("stroke_masks") == game.planet_material.get_shader_parameter("stroke_masks"),
			"decor samples identical ink holes")
		check(shrub_pixels(decor, space.terrain, point) > 0, "attacked shrub geometry samples visible stroke ink")
	check(before == game.run.data, "decor and node renderers never mutate simulation")
	await capture(point)
	game.queue_free()
	await process_frame
	print("Stele dye formal scene: ", checks, " checks; ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)


func check_single_stele(space: RefCounted) -> void:
	var instances: Dictionary = game.world.paint_view.instances
	var node: Dictionary = game.run.data.node
	var highest := 0.0
	for part in 4:
		var id := "node:%d:%d" % [node.id, part]
		var surface: Dictionary = space.surfaces[id]
		highest = maxf(highest, surface.geometry.bounds.end.y)
		check(instances.has(id), "main displays authoritative node part " + str(part))
		check(surface.kind == "stele", "main node geometry is a sacred stele " + str(part))
		var material: ShaderMaterial = instances[id].material_override
		check(material.shader == SteleSurface and material.get_shader_parameter("node_fill_progress") == 0.0,
			"rainbow strata are enabled before activation on central part " + str(part))
	check(highest > 6.3, "real node has the tall stele silhouette rather than a two-storey box")
	for surface in space.surfaces.values():
		check(surface.kind not in ["house", "tower"], "no modern building collision remains " + str(surface.id))
	for side in [-1, 1]:
		var prefix := "scene:%d:house:%d:" % [node.id, side]
		check(not space.surfaces.keys().any(func(id): return str(id).begins_with(prefix)),
			"retired side stele has no paint geometry")
		var frame: Transform3D = space.terrain.frame(node.pos + Vector2(side * 3.1 - 0.8, 3.0))
		var hit: Dictionary = space.trace(frame * Vector3(0, 8, 0), frame * Vector3(0, -1, 0), 0, false)
		check(hit.get("surface", "") == "ground" and frame.origin.distance_to(hit.position) < 0.01,
			"ray through the former side stele reaches the actual terrain")
	var tower: MeshInstance3D = instances.get("scene:landing:0")
	check(tower != null, "independent landing tower remains registered")
	if tower != null:
		check(tower.material_override.shader == SteleSurface and
			tower.material_override.get_shader_parameter("node_fill_progress") == -1.0,
			"tower keeps occlusion shader but never receives node rainbow")


func check_rocks(space: RefCounted) -> void:
	var instances: Dictionary = game.world.paint_view.instances
	check(not space.terrain.rock_points.is_empty(), "fixture contains a real terrain rock")
	for index in space.terrain.rock_points.size():
		var id := "scene:rock:%d:0" % index
		var instance: MeshInstance3D = instances.get(id)
		check(space.surfaces.has(id) and instance != null, "terrain rock is registered and rendered")
		if not space.surfaces.has(id) or instance == null:
			continue
		var frame: Transform3D = space.terrain.frame(space.terrain.rock_points[index])
		check(instance.transform.is_equal_approx(frame) and instance.transform.is_equal_approx(space.surfaces[id].transform),
			"rock collider and render transform share the lifted terrain frame")
		var hit: Dictionary = space.trace(frame * Vector3(0, 4, 0), frame * Vector3(0, -1, 0), 0, false)
		check(hit.get("surface", "") == id, "rock surface intercepts ray before the terrain")
		var material: ShaderMaterial = instance.material_override
		check(material.shader == SteleSurface and material.get_shader_parameter("node_fill_progress") == -1.0,
			"rock keeps foreground masking without a rainbow tint")


func check_wet_stele(space: RefCounted) -> void:
	var id := "node:%d:1" % game.run.data.node.id
	var frame: Transform3D = space.surfaces[id].transform
	# Two metres above the stone's foot clears intervening hills while staying on its lower face.
	var hit: Dictionary = space.trace(frame * Vector3(0, 2, 5), frame * Vector3(0, 2, -5), 0, false)
	check(hit.get("surface", "") == id, "central rainbow stele is a real paint collider")
	if hit.get("surface", "") != id:
		return
	var ink := {"color": 2, "source": int(game.run.data.slots[0].id), "spray": true}
	check(State.apply_hit(game.run.paint_system, space, hit, ink, 0.6), "central stone accepts wet paint")
	game.world.tick()
	var material: ShaderMaterial = game.world.paint_view.instances[id].material_override
	check(material.get_shader_parameter("node_fill_progress") == 0.0 and
		material.get_shader_parameter("surface_paint") != null and
		material.get_shader_parameter("surface_wet") != null,
		"rainbow stone and the real wet pigment binding coexist")
	check(not game.run.data.paint.surfaces.get(id, {}).get("wet", {}).is_empty(),
		"wet surface state uses the authoritative central geometry key")


func shrub_pixels(decor: MeshInstance3D, terrain: RefCounted, point: Vector2) -> int:
	var arrays: Array = decor.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var radius: float = terrain.radius
	var images := {}
	for vertex in vertices:
		if vertex.length() - radius - terrain.height(vertex.normalized()) < 0.12:
			continue
		var planar := Coordinates.planar(vertex, radius)
		if planar.distance_to(point) > 0.9:
			continue
		var tile: Dictionary = game.run.paint_system.sample(planar)
		if tile.is_empty():
			continue
		var stamp: Dictionary = game.run.data.paint.stamps[tile.stamp_id]
		var asset := Frames.asset(stamp)
		var entry: Dictionary = Frames.config.assets[asset]
		var uv := Frames.uv(stamp, planar, asset)
		if not Rect2(0, 0, 1, 1).has_point(uv):
			continue
		if not images.has(asset):
			images[asset] = load(entry.atlas).get_image()
		var size := Vector2i(entry.frame_size[0], entry.frame_size[1])
		var frame := int(entry.end_frame)
		var offset := Vector2i(frame % 4, floori(frame / 4.0)) * size
		if images[asset].get_pixelv(offset + Vector2i(uv * Vector2(size))).a > 0.18:
			return 1
	return 0


func capture(point: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.menu_visible = false
	game.paused = false
	game.refresh_ui()
	var centre: Vector2 = (Vector2(game.run.data.node.pos) + point) * 0.5
	var frame: Basis = game.world.frame(centre)
	var focus: Vector3 = game.world.position_on(centre, 2.2)
	game.camera.position = focus + frame * Vector3(11, 13, 18)
	game.camera.look_at(focus, game.world.normal(centre))
	game.camera.keep_aspect = Camera3D.KEEP_HEIGHT
	game.camera.set_perspective(60.0, 0.05, 2000.0)
	game.world.align_actors()
	for i in 4:
		await process_frame
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("user://tests/stele-dye.png") == OK,
		"GPU captures real node and attacked shrub at 540x960")
	print("STELE_SHRUB ", point, " node=", game.run.data.node.pos)
