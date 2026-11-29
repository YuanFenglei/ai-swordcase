extends SceneTree
## Actual input events exercise presentation without changing persistent run data.
const Interface = preload("res://full_game/ui.gd")
var ui
var state: Dictionary
var events: Array = []
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(540, 960)
	root.content_scale_size = Vector2i(540, 960)
	state = fixture()
	ui = Interface.new()
	root.add_child(ui)
	ui.action_requested.connect(_action)
	ui.refresh(state)
	await process_frame
	await process_frame
	check(not ui.modal_open, "Explore starts without a modal")
	check(ui._slot_dots.size() == 8, "HUD represents all eight slots including locked slots")
	check(ui.wheel.ink[2] == 52, "Wheel shows independent pigment inventories")
	check(
		ui.wheel.get_global_rect().size.x >= 48 and ui._active.size.y >= 48,
		"Primary touch targets meet 48 logical units"
	)
	await touch(7, ui.joystick.get_global_rect().get_center() + Vector2(30, 0), true)
	check(ui.joystick.held and ui.joystick.direction.x > 0, "Native touch moves joystick")
	await touch(8, ui.wheel.get_global_rect().get_center(), true)
	check(ui.wheel.is_open and state.paused, "Second touch opens wheel and pauses simulation")
	check(not ui.joystick.held, "Opening a modal releases movement ownership")
	await drag(8, ui.wheel.sector_point_global("blue", 85))
	await touch(8, ui.wheel.sector_point_global("blue", 85), false)
	check(state.color == 2, "Native wheel drag commits blue in canonical order")
	check(
		not state.paused and not ui.modal_open,
		"Committed selection restores play without accidentally opening pause"
	)
	await touch(7, Vector2.ZERO, false)
	await touch(8, ui.wheel.get_global_rect().get_center(), true)
	await touch(8, ui.wheel.get_global_rect().get_center(), false)
	check(state.color == 2 and not state.paused, "Tap without a slide cancels and resumes")
	await touch(8, ui.wheel.get_global_rect().get_center(), true)
	await drag(8, ui.wheel.sector_point_global("red", 85))
	var canceled := InputEventScreenTouch.new()
	canceled.index = 8
	canceled.position = ui.wheel.sector_point_global("red", 85)
	canceled.pressed = false
	canceled.canceled = true
	root.push_input(canceled, true)
	await process_frame
	check(state.color == 2 and not state.paused, "System-canceled color gesture preserves color")
	await touch(8, ui.wheel.get_global_rect().get_center(), true)
	ui._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(
		state.paused and not ui.wheel.is_open,
		"Focus loss cancels wheel and leaves simulation paused"
	)
	check(ui.modal_open and ui._page == "pause", "Focus return requires explicit continue")
	ui._resume()
	check(not state.paused and not ui.modal_open, "Explicit continue clears focus pause")
	await key(KEY_C, true)
	check(ui.wheel.is_open and state.paused, "Desktop held C opens paused color wheel")
	await key(KEY_RIGHT, true)
	await key(KEY_C, false)
	check(
		state.color == 5 and not state.paused,
		"Desktop arrow preview plus C release commits canonical purple"
	)
	await key(KEY_ESCAPE, true)
	check(ui._page == "pause" and state.paused, "Desktop Escape opens pause")
	await key(KEY_ESCAPE, true)
	check(not ui.modal_open and not state.paused, "Desktop Escape resumes explicit pause")
	state.color = 2
	ui.refresh(state)
	await touch(1, ui._active.get_global_rect().get_center(), true)
	await touch(1, ui._active.get_global_rect().get_center(), false)
	check(ui._page == "active" and state.paused, "Native active button opens paused selector")
	ui._show_page("active_confirm", state.slots[0])
	check(find_button("施放主动").disabled == false, "Unused affordable active can be confirmed")
	check(texts(ui._content).contains("固定消耗：红"), "Active confirmation states fixed red payment")
	check(
		texts(ui._content).contains("画出颜色：蓝"),
		"Active confirmation separately states current blue output"
	)
	state.slots[0].used = true
	ui.refresh(state)
	ui._show_page("active_confirm", state.slots[0])
	check(find_button("施放主动").disabled, "Used active remains inspectable but cannot cast")
	state.slots[0].used = false
	state.ink[0] = 29
	ui.refresh(state)
	ui._show_page("active_confirm", state.slots[0])
	check(find_button("施放主动").disabled, "Insufficient fixed-color inventory prevents confirmation")
	state.ink[0] = 60
	ui.refresh(state)
	ui._show_page("active_confirm", state.slots[0])
	find_button("施放主动").pressed.emit()
	check(
		events.back().action == "active" and events.back().payload.id == "a",
		"Active action identifies the exact instance"
	)
	check(not state.paused, "Active confirmation restores prior play state")
	state.phase = "battle"
	ui.refresh(state)
	ui.open_page("team")
	check(
		find_button("同种进化").disabled and find_button("消耗式调和").disabled,
		"Battle locks destructive team operations"
	)
	ui.close_page()
	state.phase = "explore"
	ui.refresh(state)
	ui.open_page("harmonize")
	check(find_button("焰尾狐 + 丹羽啾") != null, "Owned compatible materials expose recipe")
	find_button("焰尾狐 + 丹羽啾").pressed.emit()
	check(
		ui._page == "confirm" and texts(ui._content).contains("永久消耗"),
		"Harmony requires explicit destructive consequence preview"
	)
	check(texts(ui._content).contains("占用 3 → 2"), "Harmony preview displays actual slot change")
	find_button("确认").pressed.emit()
	check(
		(
			events.back().action == "harmonize"
			and events.back().payload.first_id == "a"
			and events.back().payload.second_id == "b"
		),
		"Harmony dispatches exact material identities once"
	)
	ui.close_page()
	state.panel = "reward"
	state.pending_reward = {"id": "reward_a", "species": "fox", "stage": 1, "used": false}
	ui.refresh(state)
	check(ui._page == "reward" and ui.modal_open, "Full roster opens mandatory configuration")
	check(
		find_button("放弃本次奖励") != null and find_button("替换") != null,
		"Full roster includes replacement and discard touch paths"
	)
	find_button("放弃本次奖励").pressed.emit()
	check(ui._page == "confirm", "Discard is not committed without confirmation")
	state.panel = ""
	state.pending_reward = {}
	state.paused = false
	ui.refresh(state)
	check(not ui.modal_open, "Completing mandatory transaction closes its overlay")
	root.size = Vector2i(360, 800)
	root.content_scale_size = Vector2i(360, 800)
	await process_frame
	await process_frame
	ui._layout()
	await process_frame
	var screen := Rect2(Vector2.ZERO, Vector2(360, 800))
	check(screen.encloses(ui.joystick.get_global_rect()), "360-wide viewport retains full joystick")
	check(
		(
			screen.encloses(ui.wheel.get_global_rect())
			and screen.encloses(ui._active.get_global_rect())
		),
		"360-wide viewport retains wheel and active buttons"
	)
	state.settings.left_handed = true
	ui.refresh(state)
	await process_frame
	check(
		ui.joystick.get_global_rect().get_center().x > ui._active.get_global_rect().get_center().x,
		"Left-handed setting mirrors movement and action sides"
	)
	ui.open_page("active")
	await process_frame
	await process_frame
	check(
		ui._content.size.x <= 320,
		"Two-row active grid fits narrow portrait without horizontal scrolling"
	)
	ui.close_page()
	state.phase = "battle"
	state.edge_warnings = [
		{"x": 0.0, "y": 0.0, "text": "混沌来袭", "kind": "spawn"},
		{"x": 1.0, "y": 1.0, "text": "混沌接近", "kind": "enemy"}
	]
	ui.refresh(state)
	await process_frame
	ui._refresh_edge_warnings()
	check(
		ui._edge_labels[0].visible and ui._edge_labels[1].visible,
		"Offscreen enemies expose directional warning labels"
	)
	check(
		ui._edge_labels[0].position.y > ui._top_panel.get_global_rect().end.y,
		"Warning labels avoid top status obstruction"
	)
	check(
		ui._edge_labels[1].get_global_rect().end.y < ui._bottom.get_global_rect().position.y,
		"Warning labels stay above touch controls"
	)
	state.settings.color_assist = false
	ui.refresh(state)
	check(not ui.wheel.symbols, "Color-assist setting changes wheel symbol presentation")
	state.phase = "explore"
	state.edge_warnings = []
	ui.refresh(state)
	for page in [
		"menu",
		"pause",
		"settings",
		"team",
		"evolve",
		"harmonize",
		"route",
		"camp",
		"upgrades",
		"codex",
		"albums",
		"summary"
	]:
		ui._show_page(page)
		await process_frame
		check(ui._content.size.x <= 320.1, "Narrow page fits: " + page)
	var report := {
		"date": "2026-11-08",
		"engine": Engine.get_version_info().string,
		"checks": checks,
		"failures": failures,
		"scope":
		"Native touch injection, UI commands, color-wheel ownership, focus pause, destructive confirmations, 540/360 portrait layout. Not phone or human acceptance."
	}
	var file := FileAccess.open("res://full_game/ui-verification.json", FileAccess.WRITE)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("FULL_GAME_UI: %d checks, %d failures" % [checks, failures.size()])
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func fixture() -> Dictionary:
	return {
		"phase": "explore",
		"panel": "",
		"paused": false,
		"health": 4,
		"max_health": 5,
		"capacity": 4,
		"color": 0,
		"ink": [60, 44, 52, 31, 20, 72],
		"firing": true,
		"cooldown": 1.5,
		"seed": 20261108,
		"node":
		{
			"title": "春野星 · 花间溪流",
			"charge": 50,
			"schemes": [{"color": 0, "species": "fox"}, {"color": 1, "species": "bird"}]
		},
		"slots":
		[
			{"id": "a", "species": "fox", "stage": 2, "used": false},
			{"id": "b", "species": "bird", "stage": 1, "used": false},
			{"id": "c", "species": "fox", "stage": 1, "used": false}
		],
		"settings": {"left_handed": false},
		"discoveries": ["fox", "bird"],
		"albums": [],
		"upgrade_choices": [{"title": "流畅笔锋", "description": "全队普通绘制伤害提高 10%", "stacks": 0}],
		"route_options":
		[
			{"title": "溪边小路", "description": "普通节点 · 两种生态方案"},
			{"title": "林荫高地", "description": "精英节点 · 强化与伙伴"}
		],
		"pending_reward": {},
		"recipes": [{"a": "fox", "b": "bird", "result": "fusion"}]
	}


func _action(action: String, payload: Dictionary) -> void:
	events.append({"action": action, "payload": payload})
	match action:
		"pause":
			state.paused = payload.value
		"color":
			state.color = payload.index
		"settings":
			state.settings[payload.key] = payload.value
	ui.refresh(state)


func touch(id: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	root.push_input(event, true)
	await process_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)


func find_button(prefix: String, node: Node = null) -> Button:
	if node == null:
		node = ui._content
	if node is Button and node.text.begins_with(prefix):
		return node
	for child in node.get_children():
		var found := find_button(prefix, child)
		if found != null:
			return found
	return null


func texts(node: Node) -> String:
	var result := str(node.text) + "\n" if node is Label else ""
	for child in node.get_children():
		result += texts(child)
	return result
