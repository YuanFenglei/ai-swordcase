extends "res://full_game/performance_test.gd"
## Keep the original footprint, projection and sphere while batching mesh uploads.


func execute() -> void:
	root.size = Vector2i(540, 960)
	DirAccess.make_dir_recursive_absolute("user://tests")
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/splash-mesh-budget.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	for low in [false, true]:
		for brush in Frames.config.pools:
			fixture()
			game.run.settings.low_fx = low
			game.run.paint(brush, Vector2(-0.6, -0.5), Vector2(-0.6, -0.8), 2, 24, 4, 0,
				game.run.data.slots[0].id, false, {"target_distance": 2.6})
			advance(1.10)
			var renderer = game.world.brush_fx.frames
			var deposits: Array = renderer._deposits(game.run.data)
			check(not deposits.is_empty(), "real attack creates retained deposits " + brush)
			var expected := 0
			var compared := 0
			for effect in deposits:
				for part in (3 if effect.brush == "triple" else 1):
					expected += 1
					var key := str(effect.stamp_id) + ":" + str(part) + ":layer" + str(effect.layer)
					check(renderer.nodes.has(key), "every expected brush part is rendered " + key)
					if not renderer.nodes.has(key):
						continue
					var mesh: Mesh = renderer.nodes[key].mesh
					check(renderer.nodes[key].visible, "deposited brush part is visible " + key)
					check(mesh is ArrayMesh, "one packed upload replaces per-vertex engine calls " + key)
					_compare(mesh, effect, part, 1 if low else 2)
					compared += 1
			check(compared > 0 and compared == expected, "every expected geometry reaches the oracle " + brush)
			var original: Dictionary = game.run.data.duplicate(true)
			game.world.tick()
			check(original == game.run.data, "mesh batching cannot write authoritative paint")
			game.run.PaintSystem.State.clear_ground(game.run.paint_system, Vector2.ZERO, 50.0)
			game.world.tick()
			if "patch_cache" in renderer:
				check(renderer.patch_cache.is_empty(), "erased paint releases sphere patch cache")
			await process_frame
	var renderer = game.world.brush_fx.frames
	if "patch_cache" in renderer:
		for i in renderer.PATCH_LIMIT + 1:
			renderer._sphere_patch(Vector2(i * 0.5, 0))
		check(renderer.patch_cache.size() == renderer.PATCH_LIMIT, "sphere patch storage stays bounded")
		check(not renderer.patch_cache.has(Vector2.ZERO), "oldest sphere patch can be evicted")
		renderer._sphere_patch(Vector2.ZERO)
		check(renderer.patch_cache.size() == renderer.PATCH_LIMIT, "revisited patch cannot grow the budget")
		check("patch_keys" in renderer, "bounded eviction queue avoids copying every cached key")
		if "patch_keys" in renderer:
			check(renderer.patch_keys.size() == renderer.PATCH_LIMIT, "eviction queue stays bounded with cache")
			check(not renderer.patch_cache.has(Vector2(0.5, 0)), "revisit evicts the next oldest patch")
		var rebuilt: Dictionary = renderer._sphere_patch(Vector2.ZERO)
		check(rebuilt.vertices[0].distance_to(game.world.normal(Vector2(-0.25, -0.25)) *
			(game.radius + 0.09)) < 0.0001, "evicted patch rebuilds the original sphere position")
	_warm_reset_contracts()
	# Release the test-owned renderer before the tree and graphics server shut down.
	renderer = null
	game.queue_free()
	game = null
	for i in 3:
		await process_frame
	print("SPLASH_MESH_BUDGET ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)


func _warm_reset_contracts() -> void:
	fixture()
	game.run.paint("horizontal", Vector2(-0.6, -0.5), Vector2(-0.6, -0.8), 2, 24, 4, 0,
		game.run.data.slots[0].id, false, {"target_distance": 2.6})
	advance(1.10)
	var renderer = game.world.brush_fx.frames
	var radius: float = game.radius
	var sentinel := Vector2(300, 300)
	for mode in ["quality", "radius", "seed", "planet"]:
		renderer._sphere_patch(sentinel)
		check(not renderer.patch_cache.is_empty(), "reset starts with warm geometry " + mode)
		match mode:
			"quality": game.run.settings.low_fx = true
			"radius": game.radius = radius * 0.75
			"seed": game.run.data.seed += 1
			"planet": game.run.data.planet += 1
		game.world.tick()
		check(not renderer.patch_cache.has(sentinel), "session option invalidates warm geometry " + mode)
		check(renderer.patch_cursor == 0, "reset also restarts the eviction cursor " + mode)
		check(renderer.patch_keys.size() == renderer.patch_cache.size(), "reset keeps queue and cache aligned " + mode)
		var compared := 0
		for effect in renderer._deposits(game.run.data):
			for part in (3 if effect.brush == "triple" else 1):
				var key := str(effect.stamp_id) + ":" + str(part) + ":layer" + str(effect.layer)
				check(renderer.nodes.has(key), "warm reset retains a rendered deposit " + mode)
				if renderer.nodes.has(key):
					_compare(renderer.nodes[key].mesh, effect, part, 1 if game.run.settings.low_fx else 2)
					compared += 1
		check(compared > 0, "warm reset reaches independent vertex oracle " + mode)
	game.radius = radius


func _compare(mesh: Mesh, effect: Dictionary, part: int, divisions: int) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var index := 0
	var same := true
	var id := Frames.asset(effect, part)
	var edge := 0.5 / float(divisions)
	for cell in effect.cells:
		if effect.brush == "triple":
			var geometry := C.geometry(effect.brush, effect.mods, effect.active)
			if Motion.local_point(effect, cell).distance_to(Frames.local_center(effect, part)) > float(geometry.point_radius) + 0.36:
				continue
		for y in divisions:
			for x in divisions:
				var corner: Vector2 = cell - Vector2.ONE * 0.25 + Vector2(x, y) * edge
				for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
					var point: Vector2 = corner + offset * edge
					var up: Vector3 = game.world.normal(point)
					if index >= vertices.size():
						same = false
						continue
					same = same and vertices[index].distance_to(up * (game.radius + 0.09)) < 0.0001
					same = same and normals[index].distance_to(up) < 0.0001
					same = same and uvs[index].distance_to(Frames.uv(effect, point, id, part)) < 0.0001
					same = same and colors[index].is_equal_approx(C.COLORS[int(effect.color)])
					index += 1
	check(same and index == vertices.size(), "packed geometry equals original per-vertex oracle " + effect.brush)
