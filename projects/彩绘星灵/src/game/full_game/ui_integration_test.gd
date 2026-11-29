extends SceneTree
## UI → real main/run state. Only later growth scenarios inject a legal roster.
var game
var checks := 0
var failures: Array[String] = []
var capture_folder: String


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(540, 960)
	root.size = Vector2i(540, 960)
	capture_folder = ProjectSettings.globalize_path("res://../../_local/full-game/ui-integration")
	DirAccess.make_dir_recursive_absolute(capture_folder)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/full_ui_%d.json" % Time.get_ticks_usec()
	root.add_child(game)
	await frames(5)
	check(game.hud._page == "menu", "Real main scene enters the discoverable menu")
	check(find_button("继续未完成").disabled, "Empty isolated save cannot falsely continue")
	await capture("01-main-menu")
	await tap(find_button("开始新的探索"))
	check(
		not game.menu_visible and game.run.data.phase == "explore",
		"Native menu tap starts a real run"
	)
	check(not game.hud.modal_open and not game.paused, "New run closes menu and starts simulation")
	await capture("02-real-explore")
	var before: Vector2 = game.run.data.player
	var stick_point: Vector2 = game.joystick.get_global_rect().get_center() + Vector2(40, 0)
	touch(2, stick_point, true)
	await frames(12)
	check(
		game.run.data.player.distance_to(before) > 0.01,
		"Native joystick changes actual spherical player position"
	)
	touch(3, game.hud.wheel.get_global_rect().get_center(), true)
	await frames(2)
	var elapsed: float = game.run.data.elapsed
	var cooldown: float = game.run.data.cooldown
	await frames(8)
	check(
		(
			game.paused
			and is_equal_approx(game.run.data.elapsed, elapsed)
			and is_equal_approx(game.run.data.cooldown, cooldown)
		),
		"Open wheel freezes real elapsed time and attack cooldown"
	)
	await capture("03-real-wheel")
	var event := InputEventScreenDrag.new()
	event.index = 3
	event.position = game.hud.wheel.sector_point_global("blue", 85)
	root.push_input(event, true)
	touch(3, event.position, false)
	touch(2, stick_point, false)
	await frames(2)
	check(
		game.run.data.color == 2 and not game.paused and not game.hud.modal_open,
		"Native wheel release commits real blue inventory selection and resumes"
	)
	game.hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(3)
	check(game.paused and game.hud._page == "pause", "Real main remains paused after focus loss")
	await tap(find_button("继续探索"))
	check(
		not game.paused and not game.hud.modal_open, "Native continue resumes focus-paused real run"
	)
	game.set_paused(true)
	if game.run.data.firing:
		game.run.set_firing()
	game.run.data.slots = [
		game.run.instance("fox"), game.run.instance("bird"), game.run.instance("fox")
	]
	game.run.data.slots[0].stage = 2
	game.run.data.capacity = 4
	game.run.data.ink = [60, 60, 60, 60, 60, 60]
	game.run.data.phase = "explore"
	game.run.data.enemies = []
	game.run.data.panel = ""
	game.run.discover("fox")
	game.run.discover("bird")
	game.hud._resume()
	game.refresh_ui()
	await frames(3)
	await tap(game.hud._active)
	await tap(find_button("焰尾狐"))
	check(
		game.hud._page == "active_confirm", "Actual active grid selects a concrete roster instance"
	)
	await capture("04-real-active-preview")
	await tap(find_button("施放主动"))
	check(game.run.data.slots[0].used, "UI active confirmation consumes real instance charge")
	check(
		game.run.data.ink[0] < 35 and game.run.data.ink[2] >= 59.9,
		"Red-natural active pays red while selected blue remains separate"
	)
	check(game.run.data.gardens.is_empty(), "UI cannot create a retired garden")
	game.hud.open_page("team")
	await frames(3)
	check(find_button("消耗式调和").disabled, "Ordinary unexplored core does not permit harmony in UI")
	check(
		not game.run.harmonize(int(game.run.data.slots[0].id), int(game.run.data.slots[1].id)),
		"Rule layer independently rejects harmony outside designated safe points"
	)
	var moved_id: int = game.run.data.slots[0].id
	await tap(find_button("后移"))
	check(
		(
			game.run.data.slots[1].id == moved_id
			and game.run.data.slots[1].used
			and game.run.data.slots[1].stage == 2
		),
		"Native roster reorder preserves instance identity, stage and active-used state"
	)
	game.run.data.phase = "reward"
	game.refresh_ui()
	game.hud._show_page("team")
	await frames(3)
	check(not find_button("消耗式调和").disabled, "Cleared reward location permits harmony")
	await tap(find_button("消耗式调和"))
	await tap(find_button("焰尾狐 + 丹羽啾"))
	check(game.run.data.slots.size() == 3, "Harmony preview has not consumed real materials")
	check(
		str(game.hud._page_data.get("description", "")).contains("57.6 即时 / 9.6"),
		"Fusion preview uses 36/6 base and inherited 1.6 stage multiplier"
	)
	await capture("05-real-harmony-confirm")
	await tap(find_button("确认"))
	check(game.run.data.slots.size() == 2, "Confirmed UI harmony consumes two and creates one")
	var product: Dictionary = game.run.data.slots[1]
	check(
		product.species == "fusion" and product.stage == 2 and product.used,
		"Real harmony retains higher stage and already-used active state"
	)
	var boosted = preload("res://full_game/run_state.gd").new()
	boosted.data = game.run.data.duplicate(true)
	boosted.data.slots[1].used = false
	boosted.data.ink = [60, 60, 60, 60, 60, 60]
	boosted.data.ground = {}
	boosted.data.upgrades = {"reach": 2, "width": 1, "power": 3, "life": 1, "near": 1}
	var unmodified = preload("res://full_game/run_state.gd").new()
	unmodified.data = boosted.data.duplicate(true)
	unmodified.data.upgrades = {}
	boosted.active(int(product.id))
	unmodified.active(int(product.id))
	boosted._tick_paint(0.65)
	unmodified._tick_paint(0.65)
	check(
		boosted.data.ground == unmodified.data.ground,
		"Active footprint and damage do not inherit ordinary-only upgrades"
	)
	game.hud.close_page()
	game.run.data.phase = "reward"
	game.run.data.capacity = 2
	game.run.data.pending_reward = game.run.instance("moth")
	game.run.data.panel = "reward"
	game.refresh_ui()
	await frames(3)
	check(
		game.hud._page == "reward",
		"Real pending reward forces configuration instead of a ninth slot"
	)
	await tap(find_button("替换"))
	check(
		game.run.data.pending_reward.species == "moth",
		"Replacement preview preserves pending instance until confirmation"
	)
	await capture("06-real-replace-preview")
	await tap(find_button("确认"))
	check(
		game.run.data.pending_reward.is_empty() and game.run.data.slots.size() == 2,
		"Confirmed replacement resolves pending reward without increasing capacity"
	)
	check(
		game.hud._page in ["upgrades", "route"],
		"Real reward transaction advances to valid next decision"
	)
	var saved_color: int = game.run.data.color
	var saved_seed: int = game.run.data.seed
	game.run.save_game()
	game.ui_action("menu", {})
	await frames(3)
	check(not find_button("继续未完成").disabled, "Saved unfinished run enables continue")
	await tap(find_button("开始新的探索"))
	check(
		game.hud._page == "confirm" and game.run.data.seed == saved_seed,
		"Starting over requires confirmation before replacing unfinished run"
	)
	await tap(find_button("返回"))
	await tap(find_button("继续未完成"))
	check(
		(
			not game.menu_visible
			and game.run.data.color == saved_color
			and game.run.data.slots.size() == 2
		),
		"Continue retains current run resources and roster"
	)
	root.content_scale_size = Vector2i(960, 540)
	root.size = Vector2i(960, 540)
	await frames(5)
	check(
		(
			root.get_visible_rect().encloses(game.hud._content.get_global_rect())
			or game.hud._content.size.x <= 920
		),
		"Desktop landscape keeps modal width within viewport"
	)
	await capture("07-real-landscape")
	var report := {
		"date": "2026-11-08",
		"checks": checks,
		"failures": failures,
		"renderer": DisplayServer.get_name(),
		"scope":
		"Real main scene + native touch UI integration, isolated save. Roster/reward scenarios inject legal state; not a naturally played full run or phone acceptance."
	}
	var file := FileAccess.open(
		"res://full_game/ui-integration-verification.json", FileAccess.WRITE
	)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("FULL_GAME_UI_INTEGRATION: %d checks, %d failures" % [checks, failures.size()])
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func touch(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func tap(button: Button) -> void:
	if button == null:
		failures.append("Expected UI button was missing")
		return
	var scroll = button.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		scroll.ensure_control_visible(button)
		await frames(3)
	var point := button.get_global_rect().get_center()
	touch(9, point, true)
	touch(9, point, false)
	await frames(4)


func find_button(prefix: String, node: Node = null) -> Button:
	if node == null:
		node = game.hud._content
	if node is Button and node.text.begins_with(prefix):
		return node
	for child in node.get_children():
		var found := find_button(prefix, child)
		if found != null:
			return found
	return null


func capture(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if filename.contains("harmony"):
		await frames(40)
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(capture_folder.path_join(filename + ".png"))
