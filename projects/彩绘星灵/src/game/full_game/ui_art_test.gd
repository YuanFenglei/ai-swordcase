extends SceneTree
## Actual scene with isolated fixture state. Screenshots are not natural-play or phone acceptance.
const Art = preload("res://full_game/ui_art.gd")
var checks := 0
var failures: Array[String] = []
var screenshots: Array[String] = []
var game
var folder: String


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func settle() -> void:
	for i in 5:
		await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := folder.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "render " + label)
	screenshots.append(label + ".png")


func buttons(node: Node) -> Array[Button]:
	var result: Array[Button] = []
	if node is Button:
		result.append(node)
	for child in node.get_children():
		result.append_array(buttons(child))
	return result


func input_touch(id: int, point: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)
	await process_frame


func drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	root.push_input(event, true)
	await process_frame


func pages(width: int, height: int) -> void:
	root.size = Vector2i(width, height)
	game.ui_action("new_run", {"seed": 1110})
	game.run.data.slots = [
		game.run.instance("fox"), game.run.instance("bird"), game.run.instance("ray")
	]
	game.run.data.slots[0].stage = 2
	game.run.data.color_fragments = [100, 100, 100, 100, 100, 100]
	game.run.data.planet_won = true
	game.run.profile.discoveries = ["fox", "bird", "ray", "squirrel", "turtle", "moth"]
	game.run.make_upgrades()
	game.run.data.panel = ""
	game.refresh_ui()
	await settle()
	var ui = game.hud
	check(ui._top_panel.get_global_rect().end.x <= width, "HUD width " + str(width))
	check(ui._top_panel.size.y <= 170, "HUD preserves playable vertical space " + str(width))
	check(ui._brush.icon != null, "current attack has its own symbol " + str(width))
	await capture("hud-" + str(width))
	ui.snapshot.pending_reward = game.run.instance("turtle")
	ui.snapshot.route_options = [
		{"title": "溪边小路", "description": "普通节点"}, {"title": "林间高地", "description": "精英节点"}
	]
	ui.snapshot.albums = [
		{"title": "测试景观记录", "cleared": 3, "ecology": [{"color": 0}, {"color": 4}], "elapsed": 185}
	]
	var saved_data: Dictionary = game.run.data.duplicate(true)
	for page in Art.PAGE_ICONS:
		var data: Dictionary = {}
		if page == "active_confirm":
			data = ui.snapshot.slots[0]
		if page == "confirm":
			data = {
				"title": "确认进化 · 赤绒狐",
				"description":
				ui._evolution_details(ui.snapshot.slots[0], ui.snapshot.slots[0].evolution),
				"action": "evolve",
				"payload": {"keep_id": ui.snapshot.slots[0].id},
				"back": "evolve"
			}
		ui._show_page(page, data)
		await settle()
		check(ui._content.size.x <= width - 39, page + " fits " + str(width))
		var page_buttons := buttons(ui._content)
		var textured := true
		var readable := true
		for button in page_buttons:
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				textured = textured and button.get_theme_stylebox(state) is StyleBoxTexture
			readable = (
				readable and button.size.y >= 48 and button.get_global_rect().end.x <= width - 10
			)
		check(textured, page + " artwork in every interaction state " + str(width))
		check(readable, page + " touch size and horizontal bounds " + str(width))
		await capture(page + "-" + str(width))
		if page in ["team", "brush", "codex"]:
			var scroll = ui._content.get_parent()
			scroll.scroll_vertical = int(ui._content.size.y)
			await settle()
			check(scroll.scroll_vertical > 0, page + " content scrolls " + str(width))
			await capture(page + "-bottom-" + str(width))
	check(game.run.data == saved_data, "viewing pages never mutates gameplay " + str(width))
	ui.close_page()


func gestures() -> void:
	root.size = Vector2i(360, 800)
	game.ui_action("new_run", {"seed": 1110})
	game.refresh_ui()
	await settle()
	var ui = game.hud
	var center: Vector2 = ui.joystick.get_global_rect().get_center()
	await input_touch(1, center + Vector2(25, 0), true)
	check(ui.joystick.held and ui.joystick.direction.x > 0, "skinned joystick owns native touch")
	await input_touch(2, ui.wheel.get_global_rect().get_center(), true)
	check(
		ui.wheel.is_open and not ui.joystick.held and game.paused,
		"wheel cancels movement and pauses"
	)
	await drag(2, ui.wheel.sector_point_global("blue", 85))
	await settle()
	await capture("wheel-360")
	await input_touch(2, ui.wheel.sector_point_global("blue", 85), false)
	check(game.run.data.color == 2 and not game.paused, "color gesture commits and resumes")
	await input_touch(1, center, false)
	var point: Vector2 = ui._slot_label.get_global_rect().get_center()
	await input_touch(3, point, true)
	await settle()
	await capture("touch-held-360")
	await input_touch(3, point, false, true)
	check(not ui.modal_open, "canceled sticker button does not activate")
	await input_touch(3, point, true)
	await input_touch(3, point, false)
	check(ui._page == "team" and game.paused, "sticker button opens actual paused team")
	ui.close_page()
	await settle()
	ui.open_page("menu")
	await settle()
	var scroll = ui._content.get_parent()
	var all := buttons(ui._content)
	var start: Vector2 = all[0].get_global_rect().get_center()
	await input_touch(4, start, true)
	await drag(4, start - Vector2(0, 140))
	await input_touch(4, start - Vector2(0, 140), false)
	check(
		scroll.scroll_vertical > 0 and ui._page == "menu",
		"drag on sticker scrolls without starting a new run"
	)
	ui.snapshot.can_continue = false
	ui._show_page("menu")
	await settle()
	var disabled_button: Button = buttons(ui._content)[1]
	ui._content.get_parent().ensure_control_visible(disabled_button)
	await settle()
	var before: Dictionary = game.run.data.duplicate(true)
	await input_touch(5, disabled_button.get_global_rect().get_center(), true)
	await input_touch(5, disabled_button.get_global_rect().get_center(), false)
	check(
		disabled_button.disabled and ui._page == "menu" and game.run.data == before,
		"disabled sticker cannot resume or mutate run"
	)
	ui.close_page()
	ui.wheel.open_keyboard()
	ui._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(
		not ui.wheel.is_open and game.paused and ui._page == "pause",
		"focus loss releases controls and keeps pause"
	)
	ui._resume()
	game.run.settings.left_handed = true
	game.refresh_ui()
	await settle()
	check(
		ui.joystick.position.x > ui._right_controls.position.x,
		"left-handed artwork follows inherited layout"
	)
	await capture("left-handed-360")


func execute() -> void:
	folder = ProjectSettings.globalize_path("res://../../_local/ui-art/screens")
	DirAccess.make_dir_recursive_absolute(folder)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/ui_art_scene_" + DisplayServer.get_name() + ".json"
	game.simulation_enabled = false
	root.add_child(game)
	await settle()
	for width in [360, 540]:
		await pages(width, 800 if width == 360 else 960)
	await gestures()
	root.size = Vector2i(960, 540)
	game.hud.open_page("settings")
	await settle()
	check(game.hud._content.size.x <= 920, "landscape settings fits")
	await capture("settings-landscape")
	var report := {
		"date": "2026-11-10",
		"engine": Engine.get_version_info().string,
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"screenshots": screenshots,
		"scope":
		"50 source assets; 18 pages at 360/540; native touch/cancel/scroll/wheel/focus/mirroring; injected state, not phone or human acceptance",
		"hashes": {}
	}
	for file_name in [
		"ui.gd",
		"ui_art.gd",
		"sticker_button.gd",
		"sticker_joystick.gd",
		"color_wheel.gd",
		"brush_preview.gd",
		"ui_art_test.gd"
	]:
		report.hashes[file_name] = FileAccess.get_sha256("res://full_game/" + file_name)
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var file := FileAccess.open(
		"res://full_game/ui-art-verification" + suffix + ".json", FileAccess.WRITE
	)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	file.close()
	game.queue_free()
	await process_frame
	print("UI ART ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
