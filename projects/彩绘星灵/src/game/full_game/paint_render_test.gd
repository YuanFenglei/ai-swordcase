extends SceneTree
const Main = preload("res://full_game/main.gd")
var game: Node3D
var folder := "user://tests/paint-render"
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FAIL: ", label)


func settle() -> void:
	for i in 4:
		await process_frame


func capture(label: String) -> void:
	await settle()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, label)


func execute() -> void:
	game = Main.new()
	game.injected_save_path = "user://tests/paint-render.json"
	game.simulation_enabled = false
	root.add_child(game)
	await settle()
	game.run.new_run(1500)
	game.run.data.spawn_clock = 100000.0
	game.run.data.player = game.run.data.node.pos + Vector2(0, -5)
	game.yaw = PI
	game.menu_visible = false
	game.paused = false
	game._restore_position()
	game.refresh_ui()
	game.world.tick()
	await capture("building-before-540")
	check(game.world.paint_view.instances.size() == game.run.paint_system.space.surfaces.size(), "all collision surfaces displayed")
	var surfaces: Array = game.world.paint_view.instances.values()
	check(surfaces[0].material_override != surfaces[1].material_override, "surface material instances isolated")
	var before_display: Dictionary = game.run.data.paint.duplicate(true)
	game.world.paint_view.update()
	check(before_display == game.run.data.paint, "surface renderer does not write paint state")
	var elapsed := 0.0
	var captured_burst := false
	for i in 420:
		var start := Time.get_ticks_usec()
		game.run.tick(1.0 / 60.0)
		elapsed += float(Time.get_ticks_usec() - start) / 1000.0
		game.world.tick_actors()
		if not captured_burst and not game.run.data.paint.get("bursts", []).is_empty():
			var age: float = game.run.data.elapsed - game.run.data.paint.bursts.back().started
			if age >= 0.12 and age < 0.25:
				game.world.tick()
				game.refresh_ui()
				await capture("building-burst-540")
				root.size = Vector2i(360, 800)
				game._resize_display()
				await capture("building-burst-360")
				root.size = Vector2i(540, 960)
				game._resize_display()
				game.yaw += 0.65
				game._restore_position()
				game.world.tick()
				await capture("building-burst-side-540")
				game.yaw = PI
				game._restore_position()
				captured_burst = true
		if i % 10 == 0:
			game.world.tick()
			await process_frame
	game.world.tick()
	game.refresh_ui()
	await capture("building-local-540")
	check(game.run.data.paint.get("explosions", 0) > 0, "scene pet projectile explodes")
	check(captured_burst, "real pet explosion captured with volumetric meshes")
	check(game.run.data.node.charge > 0 and game.run.data.node.charge < 75, "scene partial local coverage")
	body_checks()
	root.size = Vector2i(360, 800)
	game._resize_display()
	game._restore_position()
	game.world.tick()
	await capture("building-local-360")
	game.run.data.restored.append({"pos": game.run.data.node.pos, "radius": 10.0, "id": game.run.data.node.id})
	game.run.level.restore_regions()
	game.world.tick()
	await capture("building-restored-360")
	if "--stress" in OS.get_cmdline_user_args():
		await stress()
	print("Paint scene: ", checks, " checks; ", failures.size(), " failures; mean simulation ms=", elapsed / 420.0)
	game.queue_free()
	await settle()
	quit(0 if failures.is_empty() else 1)


func body_checks() -> void:
	var sprite: Sprite3D = game.hero.sprite
	var bridge: RefCounted = game.world.paint_view.actor_bridge
	var found := false
	var alpha_rejected := false
	for y in range(2, 30):
		for x in range(2, 30):
			var size: Vector2 = sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
			var uv := Vector2(x, y) / 32.0
			var local: Vector2 = sprite.offset - size * 0.5 + Vector2(uv.x, 1.0 - uv.y) * size
			var point: Vector3 = sprite.global_transform * Vector3(local.x * sprite.pixel_size, local.y * sprite.pixel_size, 0)
			var normal: Vector3 = sprite.global_basis.z.normalized()
			var hit: Dictionary = bridge._sprite_hit(sprite, point + normal, point - normal)
			if hit.is_empty():
				alpha_rejected = true
			elif not found:
				found = true
				hit.actor = -1
				hit.immune = true
				var ink := {"source": 1, "color": 0, "round": 0}
				var state = game.run.PaintSystem.State
				state.apply_hit(game.run, game.run.paint_system.space, hit, ink, 0.3)
				check(not game.run.data.paint.bodies.has("-1"), "immune hero rejects local dye")
				hit.immune = false
				state.apply_hit(game.run, game.run.paint_system.space, hit, ink, 0.3)
				check(game.run.data.paint.bodies.has("-1"), "body receives actual local hit")
	check(found, "opaque billboard hit found")
	check(alpha_rejected, "transparent sprite area does not collide")


func stress() -> void:
	game.run.new_run(1501)
	game.run.data.slots.clear()
	game.run.data.capacity = 6
	for i in 6:
		game.run.data.slots.append(game.run.instance("turtle"))
	game.run.paint_system.attach(game.run.data, game.run.world_radius, game.run.characters)
	game.run.data.spawn_clock = 100000.0
	game.run.data.player = game.run.data.node.pos + Vector2(0, -5)
	game._restore_position()
	game.world.tick()
	await settle()
	var times: Array[float] = []
	var frames: Array[float] = []
	var peak_drops := 0
	var sources: Dictionary = {}
	var memory_start := Performance.get_monitor(Performance.MEMORY_STATIC)
	for i in 900:
		var frame_start := Time.get_ticks_usec()
		var start := Time.get_ticks_usec()
		game.run.tick(1.0 / 60.0)
		times.append(float(Time.get_ticks_usec() - start) / 1000.0)
		game.world.tick_actors()
		if i % 8 == 0:
			game.world.tick()
		for bullet in game.run.data.paint.projectiles:
			sources[str(bullet.source)] = true
		peak_drops = maxi(peak_drops, game.run.data.paint.droplets.size())
		await process_frame
		frames.append(float(Time.get_ticks_usec() - frame_start) / 1000.0)
		if i == 30:
			await capture("six-pet-projectiles")
	times.sort()
	frames.sort()
	check(sources.size() >= 2, "multi-pet concurrent physical sources")
	check(peak_drops >= 96, "multi-source splash workload")
	print("PAINT_GPU_STRESS sources=", sources.size(), " drops_peak=", peak_drops,
		" physics_p50_ms=", times[450], " physics_p95_ms=", times[855], " physics_max_ms=", times.back(),
		" frame_p50_ms=", frames[450], " frame_p95_ms=", frames[855],
		" memory_start=", memory_start, " memory_end=", Performance.get_monitor(Performance.MEMORY_STATIC))
