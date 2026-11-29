extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Catalog = preload("res://full_game/catalog.gd")
var checks := 0
var failures: Array[String] = []
var game
var folder := "res://../../_local/bugfix-20261111"


func _initialize() -> void:
	folder = ProjectSettings.globalize_path(folder).simplify_path()
	DirAccess.make_dir_recursive_absolute("user://tests")
	DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fixture(seed_value: int) -> Run:
	var run := Run.new()
	run.save_path = "user://tests/fragment_pickup_%d.json" % seed_value
	run.new_run(seed_value)
	run.data.player = Vector2.ZERO
	return run


func old_card() -> Dictionary:
	return {
		"id": "ink_cap",
		"name": "扩容颜料",
		"description": "六色颜料上限 +20；攻击不耗颜料",
		"max": 2147483647,
		"tag": ""
	}


func pickup_boundaries() -> void:
	for stacks in [0, 1, 2, 3, 4, 9]:
		var run := fixture(111100 + stacks)
		run.data.upgrades.ink_cap = stacks
		var expected := 2.0 + 0.5 * mini(stacks, 4)
		check(is_equal_approx(run.fragment_pickup_radius(), expected), "Radius at stack %d" % stacks)
		run.data.fragments = [
			{"id": 1, "pos": Vector2(expected, 0), "color": 0, "amount": 1},
			{"id": 2, "pos": Vector2(expected + 0.01, 0), "color": 1, "amount": 1}
		]
		run._tick_fragments()
		check(run.data.color_fragments[0] == 1, "Boundary fragment collected at stack %d" % stacks)
		check(run.data.color_fragments[1] == 0, "Outside fragment remains at stack %d" % stacks)
		check(run.data.xp == 1 and run.data.fragments.size() == 1, "Pickup grants XP once at stack %d" % stacks)
		run._tick_fragments()
		check(run.data.xp == 1, "Repeated tick cannot duplicate XP at stack %d" % stacks)


func pickup_publication() -> void:
	var run := fixture(111119)
	var near := {"id": 1, "pos": Vector2.ZERO, "color": 1, "amount": 7}
	var far := {"id": 2, "pos": Vector2(8, 0), "color": 0, "amount": 3}
	run.data.fragments = [near, far, near.duplicate()]
	var seen: Array = []
	var observe := func():
		seen.append([run.data.fragments.duplicate(), run.data.level, run.data.xp, run.data.color_fragments[1]])
		run.data.fragments.append(far.duplicate())
	run.progression.changed.connect(observe)
	run._tick_fragments()
	run.progression.changed.disconnect(observe)
	check(seen == [[[far], 2, 2, 14]], "one notification sees both credits, level-up and settled survivors")
	check(run.data.fragments == [far, far], "observer-added drop is retained for the next pickup")


func selection_and_pool() -> void:
	var run := fixture(111120)
	var ink_limit: float = run.data.ink_cap
	for stacks in range(1, 5):
		run.data.panel = "upgrades"
		run.data.upgrade_choices = [old_card()]
		check(run.upgrade(0), "Pending legacy card grants replacement stack %d" % stacks)
		check(run.data.upgrades.ink_cap == stacks, "Stable v3 stack retained %d" % stacks)
		check(run.fragment_pickup_radius() == 2.0 + 0.5 * stacks, "Selected card changes actual radius %d" % stacks)
		check(run.data.ink_cap == ink_limit, "Replacement does not modify legacy ink limit %d" % stacks)
	run.data.panel = "upgrades"
	run.data.upgrade_choices = [old_card()]
	check(not run.upgrade(0), "Saturated pending legacy card cannot add a fifth stack")
	check(run.data.upgrades.ink_cap == 4, "Rejected selection preserves owned stacks")
	for entry in Catalog.UPGRADES:
		run.data.upgrades[entry.id] = entry.max
	run.data.upgrades.ink_cap = 3
	run.make_upgrades()
	check(run.data.upgrade_choices.any(func(choice): return choice.id == "ink_cap"), "Fourth stack remains in pool")
	run.data.upgrades.ink_cap = 4
	run.make_upgrades()
	check(not run.data.upgrade_choices.any(func(choice): return choice.id == "ink_cap"), "Maximum stack excluded from pool")


func legacy_persistence() -> void:
	for stacks in [2, 7]:
		var run := fixture(111130 + stacks)
		run.data.upgrades.ink_cap = stacks
		run.data.ink_cap = 100.0 + 20.0 * stacks
		run.data.panel = "upgrades"
		run.data.upgrade_choices = [
			old_card(),
			{"id": "power", "name": "明亮颜料", "description": "主角及精灵普通伤害 +20%"},
			{"id": "haste", "name": "轻快笔触", "description": "攻击频率 +10%（不加快节点充能）"}
		]
		check(run.save_game(), "Save legacy v3 fixture %d" % stacks)
		var restored := Run.new()
		restored.save_path = run.save_path
		check(restored.load_game(), "Read legacy v3 fixture %d" % stacks)
		check(restored.data.upgrades.ink_cap == stacks, "Load keeps legacy stack count %d" % stacks)
		check(restored.data.ink_cap == run.data.ink_cap, "Load keeps legacy ink metadata %d" % stacks)
		check(restored.fragment_pickup_radius() == 2.0 + 0.5 * mini(stacks, 4), "Legacy ownership gains bounded effective benefit %d" % stacks)
		var snapshot: Dictionary = restored.snapshot()
		var card: Dictionary = snapshot.upgrade_choices[0]
		check(card.name == "拾彩牵引" and card.max == 4, "Pending card uses current definition %d" % stacks)
		check(
			card.description == "碎片拾取范围 +0.5 米"
			and snapshot.upgrade_choices[1].description == Catalog.upgrade_entry("power").description
			and snapshot.upgrade_choices[2].description == Catalog.upgrade_entry("haste").description,
			"Pending cards show current effects without retired player/core text %d" % stacks
		)
		check(restored.data.upgrade_choices[0].name == "扩容颜料", "Read-only snapshot preserves saved choice data %d" % stacks)
		check(restored.save_game(), "Resave legacy v3 fixture %d" % stacks)
		check(restored.load_game() and restored.data.upgrades.ink_cap == stacks, "Repeated load cannot duplicate stacks %d" % stacks)


func settle() -> void:
	for i in 4:
		await process_frame


func visible_text(node: Node) -> String:
	var text := ""
	if node is Label:
		text += node.text + "\n"
	elif node is RichTextLabel:
		text += node.get_parsed_text() + "\n"
	elif node is Button:
		text += node.text + "\n"
	for child in node.get_children():
		text += visible_text(child)
	return text


func find_button(node: Node, text: String) -> Button:
	if node is Button and str(node.get_meta("choice_title", node.text)).begins_with(text):
		return node
	for child in node.get_children():
		var found := find_button(child, text)
		if found != null:
			return found
	return null


func tap(button: Button) -> void:
	check(button != null, "Touch target exists")
	if button == null:
		return
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 3
		touch.position = point
		touch.pressed = down
		root.push_input(touch, true)
		await process_frame
	await settle()


func capture_card(width: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := folder.path_join("fragment-pickup-upgrade-%d.png" % width)
	check(root.get_texture().get_image().save_png(path) == OK, "Capture replacement card at width %d" % width)


func card_ui() -> void:
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/fragment_pickup_scene.json"
	root.add_child(game)
	await settle()
	game.simulation_enabled = false
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 111160 + width})
		game.run.data.upgrades.ink_cap = 1
		game.run.data.panel = "upgrades"
		game.run.data.upgrade_choices = [old_card()]
		game.refresh_ui()
		await settle()
		var text := visible_text(game.hud._content)
		check("拾彩牵引" in text and "2.5 → 3.0 米" in text, "Legacy card shows actual pickup gain at width %d" % width)
		check(not "扩容颜料" in text and not "不耗颜料" in text, "Obsolete card text is absent at width %d" % width)
		await capture_card(width)
		await tap(find_button(game.hud._content, "拾彩牵引"))
		check(game.hud._page != "confirm", "Native touch commits without second confirmation at width %d" % width)
		check(game.run.data.upgrades.ink_cap == 2, "Native touch commits replacement stack at width %d" % width)
		check(game.run.fragment_pickup_radius() == 3.0, "Confirmed choice changes pickup at width %d" % width)
		for page in ["team", "active", "brush"]:
			game.hud._show_page(page)
			await settle()
			text = visible_text(game.hud._content)
			check(not "不耗颜料" in text and not "不消耗颜料" in text, "No redundant resource statement on %s at width %d" % [page, width])
		game.hud._show_page("active_confirm", game.hud.snapshot.slots[0])
		await settle()
		text = visible_text(game.hud._content)
		check(not "颜料消耗" in text, "Active confirmation has no obsolete cost row at width %d" % width)
		game.run.data.upgrades.ink_cap = 7
		game.run.data.panel = "upgrades"
		game.run.data.upgrade_choices = [old_card()]
		game.refresh_ui()
		game.hud._show_page("upgrades")
		await settle()
		var button := find_button(game.hud._content, "拾彩牵引")
		check(button != null and button.disabled, "Saturated legacy card cannot be touched at width %d" % width)
	game.queue_free()
	await process_frame


func execute() -> void:
	pickup_boundaries()
	pickup_publication()
	selection_and_pool()
	legacy_persistence()
	await card_ui()
	var report := {"checks": checks, "failures": failures, "display": DisplayServer.get_name()}
	var suffix := "headless" if DisplayServer.get_name() == "headless" else "gpu"
	var file := FileAccess.open(folder.path_join("fragment-pickup-upgrade-" + suffix + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
