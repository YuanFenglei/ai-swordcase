extends SceneTree
## Actual viewport dispatch, isolated save; desktop pointer parity is not phone acceptance.
var game
var checks := 0
var failures: Array[String] = []
var minimum_text_contrast := INF


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func settle() -> void:
	for i in 4:
		await process_frame


func press(point: Vector2, down: bool, id: int = -1, canceled: bool = false) -> void:
	var event: InputEvent
	if id < 0:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	else:
		event = InputEventScreenTouch.new()
		event.index = id
		event.canceled = canceled
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func drag(point: Vector2, id: int = -1) -> void:
	var event: InputEvent
	if id < 0:
		event = InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	else:
		event = InputEventScreenDrag.new()
		event.index = id
	event.position = point
	root.push_input(event, true)


func check_exploration_hud(extent: Vector2i) -> void:
	var ui = game.hud
	game.simulation_enabled = true
	game._physics_process(0.1)
	game._process(0.016)
	game.simulation_enabled = false
	await settle()
	ui._resume()
	var data: Dictionary = game.run.data
	data.level = 2
	data.xp = 9
	data.xp_required = 18
	data.map_nodes[0].locked = data.map_nodes[0].schemes[0]
	data.map_nodes[1].cleared = true
	data.map_nodes[6].locked = data.map_nodes[6].schemes[0]
	game.run.message = "TEST transient message"
	game.refresh_ui()
	check(ui._stele_count.text == "2/6",
		"Progress includes opened and restored companion steles, excluding the final stele")
	var reduced: Dictionary = ui.snapshot.duplicate(true)
	reduced.map_nodes.remove_at(2)
	ui.refresh(reduced)
	check(ui._stele_count.text == "2/5", "The denominator follows the actual planet's ordinary steles")
	game.refresh_ui()
	check(ui._level_label.text == "Lv.2" and ui._xp.value == 9
		and ui._xp.max_value == 18 and ui._xp.ratio == 0.5,
		"Experience level and fill read the same run")
	var row: HBoxContainer = ui._top_panel.get_node("Paper/Experience")
	check(row.get_children() == [ui._level_label, ui._xp, ui._pause_button],
		"Top row has level, fill and pause with no numeric readout")
	check(ui._level_label.get_global_rect().end.x <= ui._xp.get_global_rect().position.x,
		"Level appears to the left of the experience bar")
	var paper_rect: Rect2 = ui._top_panel.get_node("Paper").get_global_rect()
	check(paper_rect.position == Vector2.ZERO and is_equal_approx(paper_rect.size.x, ui.root.size.x)
		and is_equal_approx(paper_rect.size.y, 48.0), "Paper is flush with the top and both sides")
	var paper_texture: TextureRect = ui._top_panel.get_node("Paper/PaperTexture")
	check(paper_texture.stretch_mode == TextureRect.STRETCH_TILE and paper_texture.size.y == 48.0,
		"Paper repeats at the authored logical height")
	check(paper_rect.grow(-4).encloses(ui._level_label.get_global_rect())
		and paper_rect.encloses(ui._pause_button.get_global_rect()), "Paper contains the label and the pause target")
	var status_row: Control = ui._top_panel.get_node("StatusMargins")
	var score_row: Rect2 = ui._color_score.get_global_rect()
	check(score_row.position.y == paper_rect.end.y and status_row.position.y == score_row.end.y
		and status_row.size.y == 40 and ui._pause_button.size.x >= 48
		and ui._pause_button.size.y >= 48,
		"Score fits between the experience and stele rows with a 48-unit pause target")
	check_status_edges()
	await check_phase_guidance()
	for label in ui._hud.find_children("*", "Label", true, false):
		check(label.text != game.run.message, "The exploration canvas never writes the transient message")
	check_downward_hint()
	if DisplayServer.get_name() != "headless":
		await capture_idle(extent)
		await check_text_contrast()
	game.ui_action("new_run", {"seed": 111131})
	await settle()
	ui._resume()
	check(ui._stele_count.text == "0/6", "New-run state resets companion stele progress")


func check_status_edges() -> void:
	var ui = game.hud
	var stele: Rect2 = ui._top_panel.get_node("StatusMargins/Status/Stele").get_global_rect()
	var count_rect: Rect2 = ui._stele_count.get_global_rect()
	var hint: Label = ui._top_panel.get_node("StatusMargins/Status/CollectionHint")
	check(hint.text == "（点亮彩碑收集星灵伙伴）" and hint.position.x >= ui._stele_count.get_rect().end.x
		and hint.get_global_rect().end.x <= ui.root.size.x, "The full collection hint follows the fraction")
	var pause_rect: Rect2 = ui._pause_button.get_global_rect()
	check(stele.position.x <= 18.0 and count_rect.position.x - stele.end.x <= 5.0,
		"Stele and count stay together at the far left")
	check(absf(ui.root.size.x - pause_rect.end.x) <= 18.0 and pause_rect.position.y == 0
		and pause_rect.end.y <= stele.position.y, "Pause stays at the right end of the top row")


func check_phase_guidance() -> void:
	var ui = game.hud
	var initial: Dictionary = ui.snapshot.duplicate(true)
	var phase: Dictionary = initial.duplicate(true)
	var hint: Label = ui._top_panel.get_node("StatusMargins/Status/CollectionHint")
	phase.phase = "battle"
	ui.refresh(phase)
	await settle()
	check(hint.text == "已点亮 · 清除守卫后选伙伴" and hint.get_line_count() == 1,
		"Active guard battle fits the full partner instruction on one line")
	phase.phase = "restoring"
	phase.planet_clears = 3
	ui.refresh(phase)
	await settle()
	check(hint.text == "守卫已击败 · 彩碑复色中" and hint.get_line_count() == 1,
		"Restoration keeps its stage-specific instruction")
	phase.phase = "explore"
	ui.refresh(phase)
	check(hint.text == "最终回彩碑已开放", "Final stele guidance appears when exploration resumes")
	phase.planet_won = true
	phase.portal = {"pos": Vector2(4, 9), "progress": 0.5, "nearby": true,
		"title": "星旅传送门", "label": "1.0秒后前往下一颗星球"}
	ui.refresh(phase)
	await settle()
	check(ui._charge.visible and ui._charge.value == 50.0 and "星旅传送门" in ui._coverage.text,
		"The nearby portal reuses the exploration charge and presents its own label")
	check(ui._coverage.get_global_rect().end.x <= ui.root.size.x,
		"Nearby portal text fits the viewport")
	phase.portal = {}
	ui.refresh(phase)
	check(not ui._charge.visible, "An absent portal has no progress display")
	ui.refresh(initial)
	await settle()


func check_downward_hint() -> void:
	var ui = game.hud
	var field: Rect2 = ui.playfield_rect()
	ui.snapshot.edge_warnings = [{"x": 0.5, "y": 0.7, "arrow": "▼ ", "text": "回彩碑 2"}]
	ui._refresh_edge_warnings()
	var hint: Label = ui._edge_labels[0]
	check(hint.text == "▼ 彩碑 2", "Legacy labels render with the current stele name")
	check(hint.visible and absf(hint.get_rect().end.y - ui.root.size.y + 8.0) <= 1.0,
		"Downward stele guide hugs the actual viewport bottom")
	check(not hint.get_rect().intersects(ui.joystick.artwork_rect()), "Downward guide clears the idle ring")
	var touch_point := Vector2(ui.root.size.x * 0.5, ui.root.size.y - 18.0)
	press(touch_point, true, 6)
	drag(touch_point + Vector2(24, -10), 6)
	ui._refresh_edge_warnings()
	check(ui.joystick.held and not hint.get_rect().intersects(ui.joystick.artwork_rect()),
		"Downward guide clears a stick dragged into the bottom row")
	check(hint.position.x <= 9.0 or hint.get_rect().end.x >= ui.root.size.x - 9.0,
		"Collision moves the guide to the side with room")
	press(touch_point, false, 6)
	ui._refresh_edge_warnings()
	check(field == ui.playfield_rect(), "Hint placement preserves gameplay visibility bounds")


func capture_idle(extent: Vector2i) -> void:
	await settle()
	if game.paused:
		game.hud._resume()
	await process_frame
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("user://tests/mobile-input")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("idle-%dx%d.png" % [extent.x, extent.y])
	var image := root.get_texture().get_image()
	check(image.save_png(path) == OK, "Capture idle exploration HUD")
	var rect: Rect2 = game.hud._xp.get_global_rect()
	var scale: Vector2 = Vector2(image.get_size()) / game.hud.root.size
	check_top_paper(image, scale)
	var filled := Vector2i((rect.position + rect.size * Vector2(0.25, 0.5)) * scale)
	var empty := Vector2i((rect.position + rect.size * Vector2(0.75, 0.5)) * scale)
	var pigment := image.get_pixelv(filled)
	var paper := image.get_pixelv(empty)
	check(pigment.g > pigment.r and paper.r > paper.g and paper.r - pigment.r > 0.15,
		"GPU draws pigment and empty paper on opposite sides of the half-filled bar")
	var pause_center: Vector2 = game.hud._pause_button.get_global_rect().get_center()
	var left_bar := image.get_pixelv(Vector2i((pause_center - Vector2(4.5, 0)) * scale))
	var right_bar := image.get_pixelv(Vector2i((pause_center + Vector2(5, 0)) * scale))
	var gap := image.get_pixelv(Vector2i(pause_center * scale))
	check(left_bar.r + 0.18 < gap.r and right_bar.r + 0.18 < gap.r,
		"Both painted pause strokes remain distinct on the paper strip")


func check_top_paper(image: Image, scale: Vector2) -> void:
	var width := image.get_width()
	var y := roundi(3.0 * scale.y)
	var period := roundi(256.0 * scale.x)
	var periodic := true
	for x in range(0, width - period, 5):
		var first := image.get_pixel(x, y)
		var repeat := image.get_pixel(x + period, y)
		periodic = periodic and absf(first.r - repeat.r) < 0.05 and absf(first.g - repeat.g) < 0.05
	check(periodic, "Visible grain repeats every 256 logical pixels without stretching")
	for x in [0, width / 2, width - 1]:
		check(image.get_pixel(x, 0).get_luminance() > 0.65, "Paper reaches the viewport's top pixel")


func check_text_contrast() -> void:
	var ui = game.hud
	var backdrop := ColorRect.new()
	backdrop.size = ui.root.size
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui._hud.add_child(backdrop)
	ui._hud.move_child(backdrop, 0)
	for color in [Color.BLACK, Color.WHITE]:
		backdrop.color = color
		await process_frame
		await RenderingServer.frame_post_draw
		var shown := root.get_texture().get_image()
		ui._level_label.self_modulate.a = 0.0
		await process_frame
		await RenderingServer.frame_post_draw
		var background := root.get_texture().get_image()
		check_ink_pixels(shown, background, ui._level_label)
		ui._level_label.self_modulate.a = 1.0
	backdrop.queue_free()


func check_ink_pixels(shown: Image, background: Image, label: Label) -> void:
	var scale: Vector2 = Vector2(shown.get_size()) / game.hud.root.size
	var bounds := label.get_global_rect()
	var region := Rect2i(Vector2i(bounds.position * scale), Vector2i(bounds.size * scale))
	var pixels := 0
	var contrast := INF
	var darkest_background := Color.WHITE
	var measured_ink := Color.BLACK
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var color := shown.get_pixel(x, y)
			var paper := background.get_pixel(x, y)
			if color.r < 0.39 and paper.r - color.r > 0.35:
				var ink_light := color.srgb_to_linear().get_luminance() + 0.05
				var ratio := (paper.srgb_to_linear().get_luminance() + 0.05) / ink_light
				if ratio < contrast:
					contrast = ratio
					darkest_background = paper
					measured_ink = color
				pixels += 1
	check(pixels >= 6 and contrast >= 4.5,
		"%s dark ink on light paper: %d glyph pixels, min ratio %.2f, ink %s, paper %s"
		% [label.text, pixels, contrast, measured_ink.to_html(), darkest_background.to_html()])
	minimum_text_contrast = minf(minimum_text_contrast, contrast)


func gestures(extent: Vector2i) -> void:
	root.size = extent
	game.ui_action("new_run", {"seed": 111131})
	await settle()
	var ui = game.hud
	ui._resume()
	await check_exploration_hud(extent)
	var stick = game.joystick
	var top := Vector2(3, ui._top_panel.get_global_rect().end.y - 2)
	var screen: Vector2 = ui.root.size
	var origin := Vector2(screen.x * 0.45, screen.y * 0.55)
	origin.y = maxf(origin.y, ui._top_panel.get_global_rect().end.y + 24)
	check(ui._movement_point_allowed(origin), "gesture origin is below current HUD")
	var target := origin + Vector2(-20, 15)
	var mouse_direction := Vector2.ZERO
	for id in [-1, 7]:
		press(origin, true, id)
		check(stick.held and stick.direction == Vector2.ZERO, "press is stationary %s/%d" % [extent, id])
		drag(target, id)
		check(stick.direction.x < 0 and stick.direction.y > 0, "relative drag direction")
		if id < 0:
			mouse_direction = stick.direction
		else:
			check(stick.direction.is_equal_approx(mouse_direction), "mouse/touch identical vectors")
		var before: Vector2 = game.run.data.player
		game.simulation_enabled = true
		game._physics_process(0.1)
		game.simulation_enabled = false
		check(game.run.data.player.distance_to(before) > 0.01,
			"actual player moves by gesture %s/%d paused=%s held=%s direction=%s panel=%s" %
			[extent, id, game.paused, stick.held, stick.direction, game.run.data.panel])
		# Measure dispatch and movement in one frame; the render wait can receive a real focus-loss pause.
		if id < 0 and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var folder := ProjectSettings.globalize_path("user://tests/mobile-input")
			DirAccess.make_dir_recursive_absolute(folder)
			var path := folder.path_join("floating-%dx%d.png" % [extent.x, extent.y])
			check(root.get_texture().get_image().save_png(path) == OK, "floating stick render")
		press(target, false, id)
		check(not stick.held and stick.direction == Vector2.ZERO, "release stops")
		if game.paused:
			ui._resume()
		press(top, true, id)
		drag(origin, id)
		check(not stick.held, "top GUI including margin cannot start movement")
		press(origin, false, id)
		press(origin, true, id)
		drag(target, id)
		drag(top, id)
		check(not stick.held and stick.direction == Vector2.ZERO, "enter GUI cancels")
		drag(origin, id)
		check(not stick.held, "return without fresh press stays stopped")
		press(origin, false, id)
	var idle_center: Vector2 = stick.get_global_rect().get_center()
	check(idle_center.distance_to(screen * Vector2(0.5, 0.82)) < 1.5,
		"idle joystick is centred in thumb reach at %s" % extent)
	press(idle_center, true)
	check(stick.held and stick.direction == Vector2.ZERO, "old stick also uses press as origin")
	press(idle_center, false)
	var pause_point: Vector2 = ui._pause_button.get_global_rect().get_center()
	press(pause_point, true, 3)
	check(not stick.held, "native pause target excludes movement")
	press(pause_point, false, 3, true)
	check(not ui.modal_open, "cancelled pause touch remains in exploration")
	press(origin, true, 1)
	drag(target, 1)
	var direction: Vector2 = stick.direction
	press(origin + Vector2(40, 20), true, 2)
	drag(origin + Vector2(80, 20), 2)
	press(origin, false, 2)
	check(stick.touch_id == 1 and stick.direction == direction, "second finger cannot steal or stop")
	press(target, false, 1, true)
	check(not stick.held, "touch cancel clears owner")
	for point in [Vector2(2, screen.y * 0.6), Vector2(screen.x - 2, screen.y * 0.75)]:
		press(point, true)
		check(stick.held, "scene edge is valid origin %s %s root=%s" % [extent, point, ui.root.get_global_rect()])
		press(point, false)
	press(pause_point, true)
	check(not stick.held, "button excluded from movement")
	press(pause_point, false)
	check(ui._page == "pause", "mouse button opens pause")
	ui._resume()
	press(origin, true)
	drag(pause_point)
	press(pause_point, false)
	check(not ui.modal_open, "drag into button does not click")
	press(origin, true)
	ui.open_page("pause")
	check(not stick.held and stick.direction == Vector2.ZERO, "modal clears movement")
	press(origin, false)
	ui._resume()
	await settle()
	press(origin, true)
	stick._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not stick.held, "focus loss clears movement")
	press(origin, false)
	press(origin, true)
	# Changing just the letterbox margin can leave the game viewport the same size.
	root.size = extent + Vector2i(32, 32)
	await settle()
	check(not stick.held, "viewport resize clears movement")
	press(origin, false)
	game.run.settings.left_handed = true
	game.refresh_ui()
	await settle()
	check(stick.get_global_rect().get_center().distance_to(idle_center) < 1.5,
		"idle joystick remains centered for either hand")
	check_status_edges()
	press(origin, true)
	drag(target)
	check(stick.held and stick.direction.x < 0, "left-handed layout retains floating movement")
	press(target, false)
	game.run.settings.left_handed = false


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/floating_joystick.json"
	game.simulation_enabled = false
	root.add_child(game)
	await settle()
	game.set_process(false)
	game.set_physics_process(false)
	for extent in [Vector2i(320, 568), Vector2i(360, 800), Vector2i(540, 960), Vector2i(960, 540)]:
		await gestures(extent)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	check(game._desktop_movement() == Vector2.RIGHT, "desktop hidden D shortcut")
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
	check(game._desktop_movement() == Vector2.ZERO, "desktop shortcut release")
	print("FLOATING JOYSTICK ", checks, " checks; failures: ", failures)
	if DisplayServer.get_name() != "headless":
		print("HUD minimum measured text contrast: %.2f:1" % minimum_text_contrast)
	if "--interactive" in OS.get_cmdline_user_args():
		root.size = Vector2i(540, 960)
		game.ui_action("new_run", {"seed": 111131})
		game.run.data.spawn_clock = 10000.0
		game.run.data.invulnerable = 10000.0
		game.set_process(true)
		game.set_physics_process(true)
		game.simulation_enabled = true
		root.title = "Floating joystick mouse verification"
		var timer := Timer.new()
		timer.wait_time = 0.2
		timer.timeout.connect(func():
			if game.joystick.held:
				print("MOUSE held origin=", game.joystick._origin, " direction=", game.joystick.direction,
					" player=", game.run.data.player)
		)
		game.add_child(timer)
		timer.start()
		return
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
