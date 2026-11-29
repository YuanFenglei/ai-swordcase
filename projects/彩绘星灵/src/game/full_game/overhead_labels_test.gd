extends SceneTree
## Nameplates stay above foreground corpses while scene/planet occlusion is preserved.
const Style = preload("res://full_game/render_style.gd")
const EnemyVisual = preload("res://full_game/enemy_visual.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var game
var folder := "res://../../_local/bugfix-20261111/overhead-labels"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute("user://tests")
	DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, title: String) -> void:
	checks += 1
	if not value:
		failures.append(title)
		push_error(title)


func check_layer(label: Label3D, title: String) -> void:
	check(label.render_priority > Style.ACTOR_PRIORITY, title + " glyphs draw after corpses")
	check(label.outline_render_priority > Style.ACTOR_PRIORITY, title + " outline draws after corpses")
	check(label.render_priority > label.outline_render_priority, title + " glyphs draw after their outline")
	check(not label.no_depth_test, title + " retains scene-depth occlusion")


func runtime_checks() -> void:
	game.run.data.player = game.run.data.node.pos + Vector2(0, 5)
	game._restore_position()
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	game.world.align_actors()
	var target: Label3D = game.world.node_labels[0]
	for label in game.world.node_labels:
		check_layer(label, "node " + str(label.get_meta("navigation_id")))
		if label.visible:
			target = label
	check(target.visible, "current node is visible from nearby playable ground")
	var original_point: Vector2 = target.get_meta("navigation_point")
	var original_transform: Transform3D = target.get_parent().transform
	var far_point := Vector2(PI * game.radius, 0)
	target.set_meta("navigation_point", far_point)
	game.world.place(target.get_parent(), far_point)
	game.world.align_actors()
	check(not target.visible, "node label is hidden behind the planet")
	target.set_meta("navigation_point", original_point)
	target.get_parent().transform = original_transform
	game.world.align_actors()
	check(target.visible, "near-side node label returns after camera-side placement")
	var companion: Node3D = game.world._make_actor("fox", 2)
	game.world.add_child(companion)
	game.world.actors["overhead_companion_fixture"] = companion
	game.world.place(companion, original_point)
	var before: Dictionary = game.run.data.duplicate(true)
	game.world.align_actors()
	for label in companion.get_children():
		if label is Label3D:
			check_layer(label, "companion")
	check(before == game.run.data, "nameplate rendering never changes simulation state")
	game.world.actors.erase("overhead_companion_fixture")
	companion.queue_free()


func snapshot(viewport: Viewport) -> Image:
	for i in 4:
		await process_frame
	RenderingServer.force_draw(false)
	return viewport.get_texture().get_image()


func save_capture(image: Image, title: String) -> void:
	var path := folder.path_join(title + ".png")
	check(image.save_png(path) == OK, "capture " + title)
	captures.append(path)


func difference(a: Image, b: Image) -> int:
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			var delta := a.get_pixel(x, y) - b.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 0.04:
				count += 1
	return count


func corpse_fixture(stage: Node3D) -> Node3D:
	var corpse := EnemyVisual.new()
	stage.add_child(corpse)
	corpse.setup("scraper", game.world.font, 1.6)
	game.world.style.actor_foreground(corpse.sprite, 0.0, true)
	corpse.update_state({
		"id": 9901, "archetype": "scraper", "pos": Vector2.ZERO,
		"max_hp": 100.0, "boss": false
	}, game.world.body_texture([{"color": 5, "end": 1.0}]), 2.0)
	corpse.label.hide()
	corpse.position = Vector3(0, 0.8, 8.0)
	corpse.sprite.offset = Vector2.ZERO
	corpse.sprite.pixel_size = 0.09
	check(not corpse.paint_material.get_shader_parameter("occlusion_outline"), "fixture uses real corpse shader state")
	return corpse


func pixel_checks() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(360, 360)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("d7ded6")
	stage.add_child(environment)
	var camera := Camera3D.new()
	camera.position.z = 12
	camera.current = true
	stage.add_child(camera)
	var corpse := corpse_fixture(stage)
	var label: Label3D = game.world.node_labels[0].duplicate()
	stage.add_child(label)
	label.position = Vector3(0, 0, 5.5)
	label.rotation = Vector3.ZERO
	label.font_size = 64
	label.pixel_size = 0.012
	label.text = "节点1"
	label.modulate = Color("fff4a6")
	label.outline_modulate = Color("281427")
	label.outline_size = 12
	label.visible = false
	var corpse_only := await snapshot(viewport)
	label.visible = true
	label.render_priority = 0
	label.outline_render_priority = -1
	var before := await snapshot(viewport)
	game.world._align_name(label)
	label.pixel_size = 0.012
	check_layer(label, "GPU node")
	var after := await snapshot(viewport)
	check(difference(before, after) > 60, "actual foreground corpse no longer covers node lettering")
	check(difference(corpse_only, before) < difference(corpse_only, after), "lettering regains visible pixels over the corpse")
	save_capture(before, "corpse-before")
	save_capture(after, "corpse-after")
	corpse.hide()
	var clear_label := await snapshot(viewport)
	var fill_pixels := 0
	var preserved_pixels := 0
	for y in clear_label.get_height():
		for x in clear_label.get_width():
			var expected := clear_label.get_pixel(x, y)
			if expected.r > 0.9 and expected.g > 0.8 and expected.b < 0.75:
				fill_pixels += 1
				var actual := after.get_pixel(x, y)
				if absf(actual.r - expected.r) < 0.04 and absf(actual.g - expected.g) < 0.04:
					preserved_pixels += 1
	check(fill_pixels > 30 and preserved_pixels >= fill_pixels * 0.98, "opaque text fill remains intact over real corpse pixels")
	var blocker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5, 5, 0.5)
	blocker.mesh = box
	blocker.position.z = 8.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("688a8b")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blocker.material_override = material
	stage.add_child(blocker)
	var behind_building := await snapshot(viewport)
	label.hide()
	check(difference(behind_building, await snapshot(viewport)) == 0, "labels still stay behind opaque buildings")
	viewport.queue_free()
	await process_frame


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/overhead_labels.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 1111})
	game.run.data.enemies = []
	game.run.data.waves = []
	runtime_checks()
	await pixel_checks()
	var report := {
		"checks": checks, "failures": failures, "captures": captures,
		"display": DisplayServer.get_name(), "human_playtest": false
	}
	var path := folder.path_join("headless.json" if DisplayServer.get_name() == "headless" else "gpu.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	game.queue_free()
	await process_frame
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
