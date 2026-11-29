extends SceneTree
const Interface = preload("res://full_game/ui.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var actions: Array[Dictionary] = []
var ui
var folder := "res://../../_local/kite-cover-20261119"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)


func settle() -> void:
	for frame in 4:
		await process_frame


func touch(control: Control, cancel: bool = false, fraction: Vector2 = Vector2(0.5, 0.5)) -> void:
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(control)
			await settle()
			break
		parent = parent.get_parent()
	var point := control.get_global_rect().position + control.size * fraction
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event = InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = false
	event.canceled = cancel
	root.push_input(event, true)
	await settle()


func mouse(control: Control, fraction: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().position + control.size * fraction
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = motion.position
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await settle()


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := folder.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "save screenshot " + label)
	captures.append(path)


func page_button(label: String) -> Button:
	for control in ui._modal.find_children("*", "Button", true, false):
		if control.text == label:
			return control
	return null


func check_cover(dimensions: Vector2i) -> void:
	var menu: Control = ui._modal.get_node("MainMenu")
	var cover: TextureRect = menu.get_node("Cover")
	var start: Button = menu.get_node("StartButton")
	var prompt: Label = start.get_node("StartPrompt")
	check(menu.find_children("*", "Button", true, false).size() == 1, "only one input target")
	check(menu.find_children("*", "LineEdit", true, false).is_empty(), "no seed input")
	check(cover.texture.resource_path.ends_with("/云丘放风筝.png"), "selected kite cover loaded")
	check(cover.texture.get_size() == Vector2(941, 1672), "original cover dimensions")
	check(menu.get_node_or_null("Title") == null, "logo is included in artwork")
	check(not ui._hud.visible, "game HUD hidden on menu")
	check(start.has_focus(), "visible cover receives initial keyboard focus")
	check(start.get_global_rect().is_equal_approx(menu.get_global_rect()), "whole cover starts")
	check(start.self_modulate.a == 0.0, "input target is visually transparent")
	check(prompt.text == "点击开始游戏", "exact start prompt")
	check(prompt.visible and start.get_global_rect().encloses(prompt.get_global_rect()), "visible prompt fits")
	var expected := TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if dimensions.x > dimensions.y * 0.65:
		expected = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	elif dimensions == Vector2i(360, 800):
		expected = TextureRect.STRETCH_SCALE
	check(cover.stretch_mode == expected, "cover framing matches the viewport " + str(dimensions))


func check_motion() -> void:
	var cover: TextureRect = ui._modal.get_node("MainMenu/Cover")
	var material := cover.material as ShaderMaterial
	check(material.get_shader_parameter("animate_wind") == true, "wind on by default")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var before := root.get_texture().get_image()
		await create_timer(0.5).timeout
		await capture("menu-540x960-breeze")
		var after := root.get_texture().get_image()
		var kite := Rect2i(22, 211, 184, 125)
		var leaf := Rect2i(447, 211, 43, 49)
		check(before.get_region(kite).get_data() == after.get_region(kite).get_data(), "kite and tails stay still")
		check(before.get_region(leaf).get_data() != after.get_region(leaf).get_data(), "painted leaf still moves")
	ui.snapshot["settings"] = {"low_fx": true}
	ui._show_page("menu")
	await settle()
	cover = ui._modal.get_node("MainMenu/Cover")
	material = cover.material as ShaderMaterial
	check(material.get_shader_parameter("animate_wind") == false, "low effects disables wind")
	var prompt: Label = ui._modal.get_node("MainMenu/StartButton/StartPrompt")
	check(is_equal_approx(prompt.modulate.a, 1.0), "low effects keeps the prompt steady")


func execute() -> void:
	ui = Interface.new()
	root.add_child(ui)
	ui.action_requested.connect(func(action: String, payload: Dictionary): actions.append({"action": action, "payload": payload}))
	ui.refresh({"phase": "menu", "can_continue": false})
	await settle()
	for dimensions in [Vector2i(360, 800), Vector2i(540, 960), Vector2i(960, 540), Vector2i(320, 568)]:
		root.size = dimensions
		await settle()
		check_cover(dimensions)
		await capture("menu-%dx%d" % [dimensions.x, dimensions.y])
	root.size = Vector2i(540, 960)
	await settle()
	await check_motion()
	var start: Button = ui._modal.get_node("MainMenu/StartButton")
	await touch(start, true, Vector2(0.2, 0.25))
	# Windows can request a pause when a test window loses focus during resizing.
	check(ui._page == "menu" and actions.all(func(entry): return entry == {"action": "pause", "payload": {"value": true}}),
		"cancelled native touch stays on the cover without requesting a start")
	await touch(start, false, Vector2(0.2, 0.25))
	var encounters := actions.filter(func(entry: Dictionary): return entry.action == "begin_encounter")
	check(encounters.size() == 1, "native touch away from prompt requests one starter encounter")
	check(not encounters.is_empty() and encounters[0].payload.get("seed", -1) == 0, "start uses random seed")
	check(actions.all(func(entry: Dictionary): return entry.action != "new_run"), "menu does not create a run before selection")
	actions.clear()
	ui.snapshot.can_continue = true
	ui._show_page("menu")
	await settle()
	start = ui._modal.get_node("MainMenu/StartButton")
	await mouse(start, Vector2(0.8, 0.35))
	check(ui._page == "confirm", "mouse click away from prompt retains new-run confirmation")
	check(actions.is_empty(), "existing progress waits for confirmation before drawing candidates")
	await touch(page_button("确认"))
	check(actions.size() == 1 and actions[0].action == "begin_encounter", "confirmation opens starter selection")
	ui._show_page("pause")
	await settle()
	check(page_button("星灵图鉴与配方") != null, "codex remains reachable from pause")
	check(page_button("操作与辅助设置") != null, "settings remain reachable from pause")
	for outcome in ["victory", "defeat", "abandoned"]:
		actions.clear()
		ui.reset_session()
		ui.refresh({"phase": "summary", "result": outcome, "can_continue": false})
		await settle()
		await touch(page_button("以新种子再出发"))
		check(actions.size() == 1 and actions[0].action == "begin_encounter", outcome + " replay opens starter selection")
	var report := {"checks": checks, "failures": failures, "captures": captures, "display": DisplayServer.get_name()}
	var path := folder.path_join("result-" + DisplayServer.get_name() + ".json")
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
