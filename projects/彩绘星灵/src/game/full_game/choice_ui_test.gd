extends SceneTree
const C = preload("res://full_game/catalog.gd")
const Copy = preload("res://full_game/upgrade_presentation.gd")
var checks := 0
var failures: Array[String] = []
var game


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func settle() -> void:
	for i in 5:
		await process_frame


func cards() -> Array[Button]:
	var result: Array[Button] = []
	for child in game.hud._content.get_children():
		if child is Button and child.has_meta("choice_title"):
			result.append(child)
	return result


func touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 5
	event.position = point
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func offer(ids: Array) -> void:
	game.run.data.panel = "upgrades"
	game.run.data.pending_levels = 2
	game.run.data.decision_id += 1
	game.run.data.upgrade_choices = ids.map(func(id): return C.upgrade_entry(id))
	game.refresh_ui()
	await settle()


func preview_contract() -> void:
	var state := {"upgrades": {"ink_cap": 1, "power": 1, "haste": 1}, "health": 4, "max_health": 5}
	check("2.5 → 3.0 米" in Copy.description(C.upgrade_entry("ink_cap"), state), "Pickup preview uses effective limits")
	check("4/5 → 5/5" in Copy.description(C.upgrade_entry("heal"), state), "Heal preview clamps missing health")
	check("4/5 → 5/6" in Copy.description(C.upgrade_entry("heart"), state), "Heart preview shows both health and maximum")
	for id in ["fan_angle", "sweep_length", "ring_width", "stamp_haste", "spacing", "draw_speed",
		"ring", "width", "triple", "circle", "speed"]:
		check("→" in Copy.description(C.upgrade_entry(id), state), "Numeric preview for " + id)
	check(Copy.scope(C.upgrade_entry("fan_angle")) == "油漆桶", "Bucket scope is not mislabeled as whole team")
	check(Copy.scope(C.upgrade_entry("draw_speed")) == "横笔刷、环笔刷", "Sweep scope is explicit")
	state.slots = [{"species": "squirrel", "stage": 1}]
	check("蜜晶甲横刷半长 4.50 → 5.40 米" in Copy.description(C.upgrade_entry("sweep_length"), state),
		"Dimension preview merges species attack modifiers")
	for id in ["power", "haste", "near"]:
		check("→" in Copy.description(C.upgrade_entry(id), state), "Attack preview for " + id)


func layout_and_input(width: int) -> void:
	root.size = Vector2i(width, {320: 568, 360: 800, 540: 960}[width])
	game.ui_action("new_run", {"seed": 171100 + width})
	await offer(["power", "heart", "ink_cap"])
	await hud_and_pause("upgrades")
	var options := cards()
	check(options.size() == 3, "Three vertical cards at width %d" % width)
	for i in options.size():
		var rect := options[i].get_global_rect()
		check(root.get_visible_rect().encloses(rect), "Entire choice fits viewport %d/%d" % [width, i])
		check(options[i].icon_view.texture is AtlasTexture, "Series sticker on each choice")
		check(rect.size.y >= 100 and rect.size.x <= width - 39, "Card fits touch width %d/%d" % [width, i])
		check(rect.position.x >= 19 and rect.end.x <= width - 19, "Card stays inside page width %d/%d" % [width, i])
		if i > 0:
			check(rect.position.y >= options[i - 1].get_global_rect().end.y, "Cards do not overlap vertically")
	var first := options[0]
	var position := first.get_global_rect().get_center()
	await touch(position, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 5
	drag.position = position - Vector2(0, 80)
	drag.relative = Vector2(0, -80)
	root.push_input(drag, true)
	await process_frame
	await touch(drag.position, false)
	await settle()
	check(game.run.data.upgrades.is_empty(), "Scrolling a choice does not select it")
	var scroll: ScrollContainer = game.hud._content.get_parent()
	scroll.ensure_control_visible(first)
	await settle()
	var decision := int(game.run.data.decision_id)
	await touch(first.get_global_rect().get_center(), true)
	await touch(first.get_global_rect().get_center(), false)
	await settle()
	check(game.run.data.upgrades.get("power", 0) == 1, "One native touch selects one upgrade")
	check(game.hud._page == "upgrades", "Next pending choice opens without confirmation")
	check(game.run.data.decision_id > decision, "Next choice has a new decision identifier")
	game.ui_action("upgrade", {"index": 0, "decision_id": decision})
	check(game.run.data.upgrades.power == 1, "Stale click cannot consume next pending choice")
	await offer(["speed", "near", "ink_cap"])
	var visible_choices := cards()
	for i in visible_choices.size():
		var option := visible_choices[i]
		var cap := [2, 1, 4][i] as int
		var levels := option.find_children("*", "Label", true, false)
		check(levels.any(func(label): return label.text == "等级 0→1/%d" % cap),
			"Visible level and cap for sample %d" % i)
		check(option.icon_view.texture.region.position == Vector2(i * 418, 0), "Correct series icon %d" % i)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := "user://choice-vertical-%d.png" % width
		check(root.get_texture().get_image().save_png(path) == OK, "Capture vertical layout")
		print("CAPTURE " + ProjectSettings.globalize_path(path))
		game.run.data.level = 8
		await offer(["power", "haste", "color_ultimate_blue"])
		await RenderingServer.frame_post_draw
		path = "user://choice-combat-%d.png" % width
		check(root.get_texture().get_image().save_png(path) == OK, "Capture combat upgrades")


func hud_and_pause(page: String) -> void:
	var ui = game.hud
	var hint: Label = ui._top_panel.get_node("StatusMargins/Status/CollectionHint")
	for control in [ui._level_label, ui._xp, ui._pause_button, ui._stele_count, hint]:
		check(control.is_visible_in_tree() and control.get_global_rect().end.y <= ui._modal.get_global_rect().position.y,
			"Top HUD visible above " + page)
	var decision: int = game.run.data.decision_id
	var offers: Dictionary = game.run.data.upgrades.duplicate()
	var pause_point: Vector2 = ui._pause_button.get_global_rect().get_center()
	await touch(pause_point, true)
	await touch(pause_point, false)
	await settle()
	check(game.paused and ui._page == "pause", "Pause works during " + page)
	for control in ui._content.get_children():
		if control is Button and control.text == "继续探索":
			var resume_point: Vector2 = control.get_global_rect().get_center()
			await touch(resume_point, true)
			await touch(resume_point, false)
			break
	await settle()
	check(ui._page == page and game.run.data.decision_id == decision and not game.paused and
		game.run.data.upgrades == offers, "Resume restores same decision on " + page)


func pet_choice(width: int) -> void:
	root.size = Vector2i(width, {320: 568, 360: 800, 540: 960}[width])
	game.ui_action("new_run", {"seed": 171777})
	game.run.data.phase = "reward"
	game.run.data.planet_clears = 3
	game.run.data.panel = "pet_reward"
	game.run.data.reward_choices = ["squirrel", "bat", "horse"]
	game.run.data.xp = 4
	game.run.data.decision_id += 1
	game.refresh_ui()
	await settle()
	await hud_and_pause("pet_reward")
	check(cards().size() == 3, "Three pet cards preserve their portraits")
	check(game.hud._content.get_child(0).text == "选择星灵伙伴", "Partner selector title")
	check(game.hud._content.get_child(1).text == "已击败守卫 · 已恢复 3 座彩碑", "Partner selector confirms the stele result")
	var scroll: ScrollContainer = game.hud._content.get_parent()
	for control in game.hud._content.get_children():
		check(scroll.get_global_rect().encloses(control.get_global_rect()), "Entire partner selector fits " + str(width))
	for i in cards().size():
		var species: String = game.run.data.reward_choices[i]
		var expected_tag: String = ["黄", "蓝", "黄"][i]
		var tags := cards()[i].find_children("*", "Label", true, false).filter(
			func(label): return label.theme_type_variation == &"UpgradeTag")
		check(tags.size() == 1 and tags[0].text == expected_tag, "Single primary-color character on " + species)
		check(cards()[i].icon_view.texture.resource_path == C.portrait_path(species, 1),
			"Partner card uses its own portrait at " + str(width))
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := "user://pet-choice-%d.png" % width
		check(root.get_texture().get_image().save_png(path) == OK, "Capture pet cards")
		print("CAPTURE " + ProjectSettings.globalize_path(path))
	var count: int = game.run.data.slots.size()
	var option := cards()[0]
	await touch(option.get_global_rect().get_center(), true)
	await touch(option.get_global_rect().get_center(), false)
	await settle()
	check(game.run.data.slots.size() == count + 1, "Pet card joins on one touch")
	check(game.hud._page != "confirm", "Pet choice has no second confirmation")
	check(game.hud._top_panel.find_children("*", "Button", true, false) == [game.hud._pause_button],
		"Joining a partner preserves the pause-only exploration controls")


func choice_counts() -> void:
	game.run.data.level = 7
	for count in range(4):
		await offer(["power", "heart", "ink_cap"].slice(0, count))
		check(cards().size() == count, "Actual choice count %d" % count)
		check(game.hud._content.get_child_count() == count + 2, "Level header and skip surround the options")
		check(game.hud._content.get_child(0).text == "等级 7", "Header reads current run level")
		var decision := int(game.run.data.decision_id)
		var before: Dictionary = game.run.data.upgrades.duplicate()
		var skip: Button = game.hud._content.get_child(-1)
		check(skip.text == "跳过本次强化", "Skip is offered with %d choices" % count)
		await touch(skip.get_global_rect().get_center(), true)
		await touch(skip.get_global_rect().get_center(), false)
		check(game.run.data.decision_id != decision and game.run.data.upgrades == before, "Skip grants no upgrade")


func narrow_pool() -> void:
	root.size = Vector2i(320, 568)
	game.ui_action("new_run", {"seed": 1212})
	var heights := []
	for entry in C.UPGRADES:
		if entry.id in C.RETIRED_UPGRADES:
			continue
		await offer([entry.id])
		heights.append([cards()[0].size.y, entry.id])
	heights.sort_custom(func(a, b): return a[0] > b[0])
	await offer([heights[0][1], heights[1][1], heights[2][1]])
	var scroll: ScrollContainer = game.hud._content.get_parent()
	for control in game.hud._content.get_children():
		check(scroll.get_global_rect().encloses(control.get_global_rect()), "Header, long cards and skip fit: %s %s" %
			[control.get_class(), control.get_global_rect()])
	for option in cards():
		check(scroll.get_global_rect().encloses(option.get_global_rect()),
			"Longest three cards fit 320x568: %s %s" % [heights.slice(0, 3), option.get_global_rect()])
	for i in 3:
		await offer(["speed", "heart", "ink_cap"])
		var option := cards()[i]
		var id: String = option.get_meta("upgrade_id")
		var before := int(game.run.data.upgrades.get(id, 0))
		var point := option.get_global_rect().get_center()
		await touch(point, true)
		var drag := InputEventScreenDrag.new()
		drag.index = 5
		drag.position = point + Vector2(25, 0)
		root.push_input(drag, true)
		await touch(drag.position, false)
		check(int(game.run.data.upgrades.get(id, 0)) == before, "Sideways drag inside a card cancels")
		await touch(point, true)
		await touch(point, false)
		check(int(game.run.data.upgrades.get(id, 0)) == before + 1, "Tap commits row %d" % i)


func execute() -> void:
	preview_contract()
	for species in C.pet_candidates():
		check(C.partner_label(species) in ["红", "黄", "蓝"], "Plain primary-color label for " + str(species))
	check(C.partner_label("fox") == "红", "Fox uses the red label")
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/choice_ui.json"
	root.add_child(game)
	await settle()
	game.simulation_enabled = false
	for width in [320, 360, 540]:
		await layout_and_input(width)
		await pet_choice(width)
	await narrow_pool()
	await choice_counts()
	game.queue_free()
	await process_frame
	print(JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
