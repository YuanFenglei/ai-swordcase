extends SceneTree
## Exercise the shipped menu, touch controls, reveal animation, chosen roster and v3 save.
const Run = preload("res://full_game/game_world.gd")
const Trace = preload("res://full_game/startup_trace.gd")
const PLATE_ATLAS := "res://full_game/art/ui/选宠水彩图素/01-星轨烫金.png"
var game
var output := ""
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []


func _initialize() -> void:
	output = ProjectSettings.globalize_path("res://../../_local/starter-encounter").simplify_path()
	DirAccess.make_dir_recursive_absolute(output)
	call_deferred("measure_entry" if "--measure-entry" in OS.get_cmdline_user_args() else "execute")


func measure_entry() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Entry timing needs a rendered first playable frame.")
		quit(1)
		return
	root.size = Vector2i(360, 800)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = output.path_join("measure.json")
	root.add_child(game)
	await frames()
	game.ui_action("begin_encounter", {"seed": 6001})
	await frames()
	Trace.active = true
	Trace.start("starter_confirmation")
	Trace.output_path = output.path_join("entry-%d.json" % OS.get_process_id())
	var start := Time.get_ticks_usec()
	game.ui_action("confirm_starter", {"species": "pangolin"})
	while game.generating_planet:
		await process_frame
	var input_ready := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var drawn := Time.get_ticks_usec()
	print("ENTRY_MS ", (input_ready - start) / 1000.0, " DRAW_MS ", (drawn - start) / 1000.0)
	Trace.finish("starter.first_playable_frame")
	quit(0 if not game.menu_visible and game.joystick.input_enabled and Trace.problems.is_empty() else 1)


func verify(passed: bool, description: String) -> void:
	checks += 1
	if not passed:
		failures.append(description)
		push_error(description)


func frames() -> void:
	for frame in 3:
		await process_frame


func send_touch(point: Vector2, pressed: bool, cancelled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = 8
	event.pressed = pressed
	event.canceled = cancelled
	root.push_input(event, true)


func tap(button: Button, cancelled: bool = false) -> void:
	var point := button.get_global_rect().get_center()
	send_touch(point, true)
	send_touch(point, false, cancelled)


func click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var filename := output.path_join(label + ".png")
	verify(root.get_texture().get_image().save_png(filename) == OK, "save screenshot " + label)
	captures.append(filename)


func verify_draws() -> void:
	var run = Run.new()
	var fixed_starters := ["fox", "pangolin", "ray"]
	for seed_value in range(1, 17):
		var choices: Array = run.begin_starter_encounter(seed_value)
		verify(choices == fixed_starters, "same three named species for seed %d" % seed_value)
		if choices.size() != 3:
			return
		for color in 3:
			var id: String = choices[color]
			verify(Run.C.SPECIES[id].color == color and Run.C.pet_resources_ready(id),
				"exact species/color and usable resources for %s" % id)
		verify(run.begin_starter_encounter(seed_value + 20) == choices, "pending offer remains stable")
		run.cancel_starter_encounter()
		verify(not run.start_with_candidate(choices[1]) and run.data.is_empty(), "stale choice rejected")
	run.new_run(349)
	var node_species := {}
	for round_index in 8:
		for id in run.level.pet_choices():
			node_species[id] = true
	verify(node_species.size() > 3, "later node rewards still draw from the broader species pool")


func verify_save() -> void:
	var run = Run.new()
	run.save_path = output.path_join("roster-" + DisplayServer.get_name() + ".json")
	run.new_run(1024)
	verify(run.save_game(), "create isolated previous v3 run")
	var saved_hash := FileAccess.get_sha256(run.save_path)
	var old_data: Dictionary = run.data.duplicate(true)
	var old_rng: int = run.rng.state
	var choices: Array = run.begin_starter_encounter(6001)
	if choices.size() != 3:
		verify(false, "valid offer available for save roundtrip")
		return
	verify(not run.start_with_candidate("fusion"), "species outside this offer rejected")
	run.cancel_starter_encounter()
	verify(run.data == old_data and run.rng.state == old_rng, "cancel preserves live session and RNG")
	verify(saved_hash == FileAccess.get_sha256(run.save_path), "offer and cancel preserve previous file")
	choices = run.begin_starter_encounter(6001)
	var id: String = choices[1]
	verify(run.start_with_candidate(id), "accept actual yellow species from this offer")
	verify(not run.start_with_candidate(id), "repeat confirmation cannot create a second run")
	verify(run.data.slots.size() == 1 and run.data.slots[0].species == id, "single selected companion")
	verify(run.data.hero.species == id and id in run.profile.discoveries, "selected initial attack and discovery")
	verify(run.save_game(), "write chosen roster")
	var restored = Run.new()
	restored.save_path = run.save_path
	verify(restored.load_game(), "read chosen roster through v3 validation and migration")
	if not restored.data.is_empty():
		verify(restored.data.hero.species == id and restored.data.slots[0].species == id,
			"non-fox, non-otter starter survives save roundtrip")


func verify_layout(page: Control) -> void:
	for dimensions in [Vector2i(320, 568), Vector2i(360, 800), Vector2i(540, 960), Vector2i(960, 540)]:
		root.size = dimensions
		game._resize_display()
		await frames()
		var rects: Array[Rect2] = []
		for control_name in ["Orb0", "Orb1", "Orb2", "BeginButton", "BackButton"]:
			var control := page.find_child(control_name, true, false) as Button
			var rect := control.get_global_rect()
			verify(page.get_global_rect().grow(1).encloses(rect), "%s visible at %s" % [control_name, dimensions])
			verify(minf(rect.size.x, rect.size.y) >= 44.0, "%s touch target at %s" % [control_name, dimensions])
			if control_name.begins_with("Orb") and dimensions.x in [320, 960]:
				verify_plaque(control, dimensions)
			for previous in rects:
				verify(not previous.intersects(rect), "controls separate at %s" % dimensions)
			rects.append(rect)
		await capture("sealed-%dx%d" % [dimensions.x, dimensions.y])
	root.size = Vector2i(360, 800)
	game._resize_display()
	await frames()


func verify_plaque(orb: Button, dimensions: Vector2i) -> void:
	var plate := orb.get_node("NamePlate") as TextureRect
	var plaque := plate.get_global_rect()
	var name_label := orb.get_node("NameLabel") as Label
	var progress := orb.get_node("Progress") as Label
	var name_rect := name_label.get_global_rect()
	var progress_rect := progress.get_global_rect()
	var label := "%s at %s" % [orb.name, dimensions]
	verify(orb.get_global_rect().grow(0.01).encloses(plaque), "plaque stays inside card " + label)
	verify(plaque.grow(0.01).encloses(name_rect), "name fits inside its watercolor plate " + label)
	verify(progress_rect.position.y > plaque.end.y and orb.get_global_rect().grow(0.01).encloses(progress_rect),
		"status sits below the plate on the starfield " + label)
	verify(progress.get_theme_color("font_color").get_luminance() > 0.65, "status has light ink " + label)


func verify_generated_plates(page: Control) -> void:
	for entry in [["BackButton", 0], ["BeginButton", 1]]:
		var button := page.get_node(str(entry[0])) as Button
		var frame := button.get_theme_stylebox("normal") as StyleBoxTexture
		verify(frame != null and frame.texture != null and frame.texture.resource_path == PLATE_ATLAS
			and frame.region_rect == Rect2(0, int(entry[1]) * 192, 768, 192),
			"button uses its generated plate: %s" % button.name)
	var plate := page.get_node("Orb0/NamePlate") as TextureRect
	var cut := plate.texture as AtlasTexture
	verify(cut != null and cut.atlas != null and cut.atlas.resource_path == PLATE_ATLAS
		and cut.region == Rect2(0, 384, 768, 192), "sphere name uses third generated plate")


func verify_no_shell_backing(page: Control) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var orb := page.get_node("Orb0") as Button
	var shell := orb.get_node("Shell") as TextureRect
	var art_area := Rect2i(shell.get_global_rect())
	shell.hide()
	await RenderingServer.frame_post_draw
	var empty_orb := root.get_texture().get_image().get_region(art_area)
	orb.hide()
	await RenderingServer.frame_post_draw
	var bare_sky := root.get_texture().get_image().get_region(art_area)
	verify(empty_orb.get_data() == bare_sky.get_data(), "no permanent disk or ring behind the red sphere")
	shell.show()
	orb.show()
	await frames()


func verify_reveal(page: Control, candidates: Array) -> void:
	var begin := page.find_child("BeginButton", true, false) as Button
	verify(begin.disabled, "start disabled before selection")
	verify((page.get_node("Hint") as Label).text.contains("3 次"), "instructions say to tap three times")
	for index in 3:
		var orb := page.find_child("Orb%d" % index, true, false) as Button
		var portrait := orb.find_child("Portrait", true, false) as TextureRect
		var progress := orb.find_child("Progress", true, false) as Label
		var shell := orb.find_child("Shell", true, false) as TextureRect
		var bloom := orb.get_node("Bloom") as TextureRect
		verify(shell.texture != null and shell.is_visible_in_tree(), "generated orb art visible before reveal")
		verify(bloom.texture != null and not bloom.is_visible_in_tree(), "painted burst hidden before tapping")
		verify(not portrait.is_visible_in_tree(), "sealed orb conceals pet %d" % index)
		verify(progress.text.contains("0/3"), "sealed orb announces three taps")
		tap(orb, true)
		for hit in 2:
			tap(orb)
			await process_frame
			verify(progress.text.contains("%d/3" % (hit + 1)), "updates tap count once per valid touch")
		verify(not portrait.is_visible_in_tree() and not bloom.is_visible_in_tree()
			and progress.text.contains("2/3") and begin.disabled,
			"two valid taps keep pet %d hidden" % index)
		var prior_progress: String = progress.text
		game.refresh_ui(false)
		verify(progress.text == prior_progress, "periodic HUD refresh preserves taps")
		tap(orb)
		verify(not portrait.is_visible_in_tree(), "third tap starts reveal before pet appears")
		tap(orb)
		await create_timer(0.32).timeout
		verify(bloom.is_visible_in_tree() and bloom.modulate.a > 0.5 and not portrait.is_visible_in_tree(),
			"painted burst appears before the pet")
		if index == 0:
			await capture("red-orb-opening")
		await create_timer(1.05).timeout
		verify(not bloom.is_visible_in_tree(), "painted burst clears after reveal")
		verify(portrait.is_visible_in_tree() and portrait.texture != null, "reveal shows pet %d" % index)
		if portrait.texture != null:
			var source := portrait.texture
			if source is AtlasTexture:
				source = (source as AtlasTexture).atlas
			verify(source.resource_path == Run.C.portrait_path(candidates[index], 1),
				"reveal uses actual stage-one species artwork")
		verify(begin.disabled, "animation and rapid extra tap do not select")
		if index < 2:
			var next := page.find_child("Orb%d" % (index + 1), true, false)
			verify(not next.find_child("Portrait", true, false).is_visible_in_tree(), "other orb stays sealed")
	await capture("all-revealed")
	var red := page.find_child("Orb0", true, false) as Button
	var yellow := page.find_child("Orb1", true, false) as Button
	click(red)
	await frames()
	verify(red.find_child("Progress", true, false).text == "已选中" and not begin.disabled,
		"desktop click selects a revealed pet")
	tap(yellow)
	await frames()
	verify(yellow.find_child("Progress", true, false).text == "已选中"
		and red.find_child("Progress", true, false).text != "已选中", "touch replaces the previous selection")
	await capture("selected")
	tap(begin)
	await verify_loading(candidates[0])
	verify(not game.menu_visible and not game.paused and game.run.data.slots.size() == 1,
		"start enters exploration with exactly one partner")
	if game.run.data.get("slots", []).size() == 1:
		verify(game.run.data.slots[0].species == candidates[1], "selected pet joins the actual roster")


func verify_loading(other_species: String) -> void:
	var page := game.hud._modal.get_node_or_null("PlanetLoading") as Control
	verify(is_instance_valid(page) and game.run.data.is_empty(), "loading appears before creating the planet")
	if not is_instance_valid(page):
		return
	game.simulation_enabled = true
	game.ui_action("confirm_starter", {"species": other_species})
	game.ui_action("cancel_encounter")
	var bar := page.get_node("Progress") as ProgressBar
	var label := page.get_node("Stage") as Label
	var stages: Array[String] = []
	var last := -1.0
	for frame in 180:
		if not game.generating_planet:
			break
		verify(page.is_visible_in_tree() and game.menu_visible and not game.joystick.input_enabled,
			"loading owns the screen and touch")
		verify((page as ColorRect).color.a == 1.0 and page.get_node("Starfield").is_visible_in_tree()
			and page.get_global_rect().encloses(game.hud.root.get_global_rect()), "opaque loading covers the whole scene")
		verify(bar.get_global_rect().get_center().distance_to(page.get_global_rect().get_center()) < 1.0,
			"progress bar centered in the viewport")
		verify(game.run.data.get("elapsed", 0.0) == 0.0, "exploration clock stays frozen during generation")
		verify(bar.value >= last, "generation progress never goes backwards")
		verify(label.get_line_count() == 1 and (label.text.begins_with("正在加载") or label.text == "加载完成"),
			"one current loading message")
		if last >= 0 and bar.value != last:
			verify(label.text != stages.back(), "progress advances on task completion")
		last = bar.value
		if label.text not in stages:
			stages.append(label.text)
			if stages.size() == 4:
				verify(game.planet.mesh is ArrayMesh, "spawn terrain built before vegetation")
				await capture("centered-loading")
			if label.text == "加载完成":
				verify(game.world.static_root.has_node("PlanetLandforms") and not game.world.actors.is_empty(),
					"complete terrain, meadow and actors installed before admission")
		await process_frame
	game.simulation_enabled = false
	verify(stages.size() == 6 and last == bar.max_value, "all entry systems finish before admission")
	verify(not game.generating_planet and not page.is_visible_in_tree(), "completed planet releases loading overlay")


func verify_movement_guide() -> void:
	verify(game.hud._starter_guide.is_visible_in_tree(), "first movement hint visible on entry")
	await capture("first-movement-hint")
	var origin: Vector2 = game.hud.playfield_rect().get_center()
	send_touch(origin, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 8
	drag.position = origin + Vector2(50, 0)
	root.push_input(drag, true)
	var before: Vector2 = game.run.data.player
	game.simulation_enabled = true
	for step in 12:
		game._physics_process(1.0 / 60.0)
	game.simulation_enabled = false
	send_touch(drag.position, false)
	verify(before.distance_to(game.run.data.player) > 0.1, "native scene drag moves the player")
	verify(not game.hud._starter_guide.is_visible_in_tree(), "movement dismisses the first hint")


func verify_return() -> void:
	var old_data: Dictionary = game.run.data.duplicate(true)
	game.ui_action("menu")
	await frames()
	tap(game.hud._modal.find_child("StartButton", true, false))
	await frames()
	verify(game.hud._page == "confirm", "active session requests confirmation before a new encounter")
	var confirm: Button
	for button: Button in game.hud._modal.find_children("*", "Button", true, false):
		if button.text == "确认":
			confirm = button
	verify(is_instance_valid(confirm), "new expedition confirmation accessible")
	if not is_instance_valid(confirm):
		return
	tap(confirm)
	await frames()
	var page := game.hud._modal.find_child("StarterEncounter", true, false) as Control
	verify(is_instance_valid(page), "replacement encounter opens after confirmation")
	if not is_instance_valid(page):
		return
	var red := page.find_child("Orb0", true, false) as Button
	for hit in 3:
		tap(red)
	await create_timer(0.85).timeout
	tap(red)
	var blue := page.find_child("Orb2", true, false) as Button
	verify(not page.find_child("BeginButton", true, false).disabled
		and not blue.find_child("Portrait", true, false).is_visible_in_tree(),
		"player can choose the first revealed pet while other orbs remain sealed")
	for hit in 3:
		tap(blue)
	tap(page.find_child("BackButton", true, false))
	await create_timer(0.9).timeout
	verify(game.hud._page == "menu" and game.run.starter_candidates.is_empty(), "back cancels during reveal")
	verify(game.run.data == old_data, "back during replacement keeps the entire active session")


func verify_scene() -> void:
	root.size = Vector2i(360, 800)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = output.path_join("scene-isolated.json")
	game.simulation_enabled = false
	root.add_child(game)
	await frames()
	var start := game.hud._modal.get_node("MainMenu/StartButton") as Button
	var start_prompt := start.get_node("StartPrompt") as Label
	verify(start_prompt.text == "点击开始游戏", "actual cover opens the starter encounter")
	tap(start)
	await frames()
	var page := game.hud._modal.find_child("StarterEncounter", true, false) as Control
	verify(is_instance_valid(page) and game.run.data.is_empty(), "menu opens encounter before creating a run (page %s)" % game.hud._page)
	if is_instance_valid(page):
		tap(page.find_child("BackButton", true, false))
		await frames()
		verify(game.hud._page == "menu" and game.run.data.is_empty(), "back exits a fresh encounter without creating a run")
		tap(game.hud._modal.find_child("StartButton", true, false))
		await frames()
		page = game.hud._modal.find_child("StarterEncounter", true, false)
		verify(is_instance_valid(page), "reopen encounter after backing out of first offer")
	if is_instance_valid(page):
		var backgrounds := page.find_children("*", "TextureRect", false, false)
		verify(not backgrounds.is_empty() and backgrounds[0].texture != null
			and backgrounds[0].texture.resource_path == "res://full_game/art/ui/starter_starfield.webp",
			"starter selection shows the chosen ink-night starfield")
		var choices: Array = game.run.starter_candidates.duplicate()
		verify_generated_plates(page)
		await verify_layout(page)
		await verify_no_shell_backing(page)
		await verify_reveal(page, choices)
		if not game.run.data.is_empty():
			await verify_movement_guide()
			await verify_return()
	game.queue_free()
	await process_frame


func verify_interrupted_entry() -> void:
	for retire_world in [true, false]:
		game = load("res://full_game/main.tscn").instantiate()
		game.injected_save_path = output.path_join("interrupted-entry.json")
		game.simulation_enabled = false
		root.add_child(game)
		var choices: Array = game.run.begin_starter_encounter(6001)
		game.ui_action("confirm_starter", {"species": choices[0]})
		if retire_world:
			game.world.queue_free()
		else:
			while game.run.data.is_empty() and game.generating_planet:
				await process_frame
			game.hud.queue_free()
		await process_frame
		await process_frame
		verify(not game.generating_planet and game.menu_visible, "teardown cancels entry before admission")
		game.queue_free()
		await process_frame


func execute() -> void:
	verify_draws()
	verify_save()
	await verify_scene()
	await verify_interrupted_entry()
	var result := {"checks": checks, "failures": failures, "captures": captures, "display": DisplayServer.get_name()}
	var file := FileAccess.open(output.path_join("report-" + DisplayServer.get_name() + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
