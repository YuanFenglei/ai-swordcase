extends SceneTree
## Presentation regression: contact timing, clipped spherical geometry and smooth motion.
const C = preload("res://full_game/catalog.gd")
const Motion = preload("res://full_game/brush_motion.gd")
var game
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var capture_hashes: Dictionary = {}
var cpu_samples: Dictionary = {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fixture(brush: String, modifiers: Dictionary = {}) -> Dictionary:
	game.ui_action("new_run", {"seed": 8402})
	game.hud._resume()
	game.run.data.firing = false
	game.run.data.enemies = []
	game.run.data.waves = []
	game.run.data.effects = []
	game.run.data.node.obstacles = []
	game.run.data.spawn_clock = 10000.0
	game.run.data.facing = Vector2(0.25, -0.968246)
	game.run.paint(
		brush,
		Vector2.ZERO,
		game.run.data.facing,
		4 if brush == "circle" else 3,
		24,
		4,
		8,
		-1,
		false,
		modifiers
	)
	game._restore_position()
	return game.run.data.effects[-1]


func surface_point(vertex: Vector3) -> Vector2:
	var radial := vertex.normalized()
	var tangent := Vector2(radial.x, radial.z)
	if tangent.length_squared() < 0.00000001:
		return Vector2.ZERO
	return tangent.normalized() * acos(clampf(radial.y, -1.0, 1.0)) * game.radius


func within_cells(point: Vector2, cells: Array) -> bool:
	for cell in cells:
		var offset: Vector2 = point - Vector2(cell)
		if absf(offset.x) <= 0.251 and absf(offset.y) <= 0.251:
			return true
	return false


func geometry_checks(effect: Dictionary, family: String, label: String) -> void:
	var styles = game.world.brush_fx.styles
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.brush_fx.update(game.world, game.run.data.effects, game.run.settings)
	check(game.run.data == before, label + " reads without changing combat state")
	check(styles.counts[family] > 0, label + " has visible contact geometry")
	var arrays: Array = styles.nodes[family].mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var frame_data: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var spherical := true
	var clipped := true
	var fractional := false
	for i in vertices.size():
		spherical = (
			spherical
			and (
				absf(vertices[i].length() - game.radius - (0.16 if family == "burst" else 0.14))
				< 0.0002
			)
		)
		spherical = spherical and normals[i].dot(vertices[i].normalized()) > 0.9999
		clipped = clipped and within_cells(surface_point(vertices[i]), effect.cells)
		fractional = fractional or absf(frame_data[i].x - roundf(frame_data[i].x)) > 0.01
	check(spherical, label + " remains on sphere with radial normals")
	check(clipped, label + " never leaves authoritative clipped cells")
	check(fractional, label + " blends subframes of original eight-frame atlas")
	var held_vertices := vertices.duplicate()
	var held_frames := frame_data.duplicate()
	styles.update(game.world, game.run.data.effects, game.run.settings)
	var frozen: Array = styles.nodes[family].mesh.surface_get_arrays(0)
	check(
		held_vertices == frozen[Mesh.ARRAY_VERTEX] and held_frames == frozen[Mesh.ARRAY_TEX_UV2],
		label + " freezes exactly with simulation time"
	)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
		if game.paused:
			game.set_paused(false)
	RenderingServer.force_draw(false)
	var image: Image = root.get_texture().get_image()
	var path := "res://full_game/evidence/paint-motion-" + name + ".png"
	check(image.save_png(ProjectSettings.globalize_path(path)) == OK, "GPU capture " + name)
	capture_hashes[name] = hash(image.get_data())
	captures.append(path)


func run() -> void:
	root.size = Vector2i(540, 960)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/paint_motion_test.json"
	root.add_child(game)
	game.set_physics_process(false)
	game.simulation_enabled = false
	var styles = game.world.brush_fx.styles
	var circle := fixture("circle")
	var contact := Motion.draw_time(circle)
	circle.age = contact - 0.001
	game.world.brush_fx.update(game.world, [circle], game.run.settings)
	check(styles.counts.burst == 0, "circle cannot show impact before its unchanged contact")
	for age in [0.65, 0.69, 0.78, 0.91]:
		circle.age = age
		geometry_checks(circle, "burst", "circle %.2f" % age)
		game.world.tick()
		await capture("circle-%03d" % int(age * 1000))
	var peak: float = styles.contact_spread(0.20)
	check(
		peak > styles.contact_spread(0.0) and peak > styles.contact_spread(0.42),
		"stamp has compress-expand-rebound silhouette"
	)
	check(
		absf(styles.contact_spread(1.0) - 1.0) < 0.0001,
		"stamp settles without growing its footprint"
	)
	game.run.settings.low_fx = true
	game.run.settings.reduce_flash = true
	circle.age = 0.69
	geometry_checks(circle, "burst", "circle low FX")
	check(styles.counts.burst <= 3, "circle low FX retains compact batch budget")
	game.run.settings.low_fx = false
	game.run.settings.reduce_flash = false
	var horizontal := fixture("horizontal", {"target_distance": 4.5})
	for age in [0.16, 0.29, 0.47, 0.61]:
		horizontal.age = age
		geometry_checks(horizontal, "sweep", "horizontal %.2f" % age)
		game.world.tick()
		await capture("sweep-%03d" % int(age * 1000))
	check(
		(
			styles.sweep_pressure(0.45) > styles.sweep_pressure(0.02)
			and styles.sweep_pressure(0.45) > styles.sweep_pressure(0.95)
		),
		"brush presses then lifts with a broad middle stroke"
	)
	# Remove whole cells from the middle: geometry must retain wall-cut holes rather
	# than filling between valid anchors on opposite sides of an obstacle.
	var clipped_cells: Array = horizontal.cells.filter(func(p): return p.x < -0.5 or p.x > 0.5)
	horizontal.cells = clipped_cells
	horizontal.age = 0.39
	geometry_checks(horizontal, "sweep", "horizontal wall-cut hole")
	game.run.settings.low_fx = true
	game.run.settings.reduce_flash = true
	geometry_checks(horizontal, "sweep", "horizontal low FX")
	check(styles.counts.sweep <= 3, "horizontal low FX keeps three texture stamps")
	for family in styles.nodes:
		var material: ShaderMaterial = styles.nodes[family].material_override
		check(
			(
				material.shader == styles.CONTACT_SHADER
				and material.get_shader_parameter("reduce_flash")
			),
			family + " shares depth-tested no-depth-write shader and reduced-flash setting"
		)
	var shortened := fixture("circle", {"stamp_haste": 2})
	shortened.age = Motion.draw_time(shortened) + 0.04
	geometry_checks(shortened, "burst", "haste circle")
	for low in [false, true]:
		game.run.settings.low_fx = low
		var started := Time.get_ticks_usec()
		for i in 20:
			styles.update(game.world, [shortened], game.run.settings)
		cpu_samples["single_circle_low" if low else "single_circle_full"] = (
			float(Time.get_ticks_usec() - started) / 20.0
		)
	styles.update(game.world, [], game.run.settings)
	check(
		styles.nodes.values().all(func(node): return not node.visible),
		"empty effects release every texture batch"
	)
	if DisplayServer.get_name() != "headless":
		check(
			capture_hashes["circle-650"] != capture_hashes["circle-690"],
			"GPU stamp stages produce different pixels"
		)
		check(
			capture_hashes["sweep-160"] != capture_hashes["sweep-470"],
			"GPU brush stages produce different pixels"
		)
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var path := "res://full_game/paint-motion-verification" + suffix + ".json"
	var report := {
		"date": "2026-11-10",
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"renderer": DisplayServer.get_name(),
		"presentation_cpu_microseconds_per_update": cpu_samples,
		"scope":
		"Original eight-frame interpolation, circle rebound and brush pressure, read-only contacts, spherical clipped footprint, pause and low FX; timings are local 20-iteration CPU samples, not phone/performance acceptance"
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("PAINT_MOTION ", checks, " checks; failures: ", failures)
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
