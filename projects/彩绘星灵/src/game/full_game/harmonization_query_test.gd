extends SceneTree
## Run with -- --snapshot-benchmark to measure the same fixture on either implementation.
const World = preload("res://full_game/game_world.gd")
const Rules = preload("res://full_game/starling_rules.gd")
var game
var page_queries := 0
var page_builds := 0
var commands: Array = []
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if "--snapshot-benchmark" in OS.get_cmdline_user_args():
		_benchmark()
		quit()
		return
	if "--trace-rules" in OS.get_cmdline_user_args():
		_install_rule_counters()
	root.content_scale_size = Vector2i(540, 960)
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://harmonization-test.json"
	root.add_child(game)
	game.simulation_enabled = false
	game.ui_action("new_run", {"seed": 20261118})
	_roster(game.run)
	var query: Callable = game.hud.read_harmonizations
	game.hud.read_harmonizations = func(previous: Dictionary) -> Dictionary:
		page_queries += 1
		var view: Dictionary = query.call(previous)
		if not view.is_empty():
			page_builds += 1
		return view
	game.hud.action_requested.connect(func(action: String, payload: Dictionary):
		if action == "harmonize":
			commands.append(payload.duplicate(true)))
	_read_contract()
	_page_flow()
	await _touch_flow()
	print("HARMONIZATION checks=", checks, " failures=", failures)
	game.free()
	quit(0 if failures.is_empty() else 1)


## Optional instrumentation of the two real rule functions in this test process only.
## Keep counters and tracing overhead out of the game and the snapshot benchmark.
func _install_rule_counters() -> void:
	var script: GDScript = Rules
	var source := script.source_code
	for method in ["harmonizations", "harmonization"]:
		var header := source.find("static func " + method + "(")
		assert(header >= 0)
		var body := source.find("\n", header) + 1
		var counter := "\tEngine.set_meta('%s', int(Engine.get_meta('%s', 0)) + 1)\n" % [method, method]
		source = source.insert(body, counter)
	script.source_code = source
	assert(script.reload(true) == OK)


func _roster(run) -> void:
	run.data.phase = "camp"
	run.data.panel = ""
	run.data.slots.clear()
	for i in 13:
		run.data.slots.append(run.instance("fox"))
		run.data.slots.append(run.instance("bird"))


func _benchmark() -> void:
	var run := World.new()
	run.new_run(20261118)
	_roster(run)
	var snapshot := run.snapshot()
	for i in 4:
		run.snapshot()
	var samples: Array[int] = []
	for i in 31:
		var start := Time.get_ticks_usec()
		run.snapshot()
		samples.append(Time.get_ticks_usec() - start)
	samples.sort()
	print("snapshot seed=20261118 slots=26 warmups=5 samples=31 median_us=", samples[15],
		" min_us=", samples.front(), " max_us=", samples.back(),
		" snapshot_candidates=", snapshot.get("harmonizations", []).size())


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func _read_contract() -> void:
	var run = game.run
	var slots: Array = run.data.slots
	slots[0].stage = 2
	slots[1].used = true
	run.data.upgrades.power = 1
	var before: Dictionary = run.data.duplicate(true)
	var profile: Dictionary = run.profile.duplicate(true)
	var revision: int = run.revision
	var rng_state: int = run.rng.state
	var view: Dictionary = run.harmonization_view()
	check(view.offers.size() == 169, "13 foxes by 13 birds")
	var ids: Array = []
	var expected: Array = []
	for offer in view.offers:
		ids.append([offer.first_id, offer.second_id])
	for i in 13:
		for j in 13:
			expected.append([slots[i * 2].id, slots[j * 2 + 1].id])
	check(ids == expected, "All instance pairs in fox-major roster order")
	var first: Dictionary = view.offers[0]
	check(first.stage == 2 and first.used and first.slots_before == 26 and first.slots_after == 25,
		"Candidate inherits the higher stage, used flag and slot counts")
	check(first.output == World.Attributes.ordinary({"species": "fusion", "stage": 2}, run.data.upgrades),
		"Product preview uses the current upgrades")
	check(run.harmonization_view(view.inputs).is_empty(), "Unchanged page inputs")
	view.inputs.upgrades.power = 99
	view.inputs.materials[0].behavior_override.test = true
	first.output.mods.power = 99
	check(run.data == before and run.profile == profile and run.revision == revision and run.rng.state == rng_state,
		"Queries and writes to returned records leave simulation, profile, revision and RNG intact")
	run.data.panel = "pet_reward"
	check(not run.can_harmonize() and run.harmonization_view().offers.is_empty(), "Pending reward blocks details")
	run.data.panel = ""


func _button(prefix: String) -> Button:
	for node in game.hud._content.find_children("*", "Button", true, false):
		if node.text.begins_with(prefix):
			return node
	failures.append("Missing button: " + prefix)
	push_error(failures.back())
	return null


func _pairs() -> Array:
	return game.hud._content.get_children().filter(func(node):
		return node is Button and " + " in node.text)


func _refresh_batch(label: String) -> void:
	var builds := page_builds
	var queries := page_queries
	var enumerations := int(Engine.get_meta("harmonizations", 0))
	var plans := int(Engine.get_meta("harmonization", 0))
	for i in 12:
		game.refresh_ui(false)
	print(label, " requests=", page_queries - queries, " new_lists=", page_builds - builds)
	check(page_builds == builds, label + " builds no new lists")
	if "--trace-rules" in OS.get_cmdline_user_args():
		var lists := int(Engine.get_meta("harmonizations", 0)) - enumerations
		var pairs := int(Engine.get_meta("harmonization", 0)) - plans
		print(label, " rule_enumerations=", lists, " pair_plans=", pairs)
		check(lists == 0 and pairs == 0, label + " executes neither rule function")


func _page_flow() -> void:
	var run = game.run
	var hud = game.hud
	_refresh_batch("closed HUD")
	check(page_queries == 0 and hud.snapshot.can_harmonize and not hud.snapshot.has("harmonizations"),
		"Ordinary eligible HUD has no candidate requests or list")
	hud.open_page("team")
	var previous_plans := int(Engine.get_meta("harmonization", 0))
	_button("消耗式调和").pressed.emit()
	var pairs := _pairs()
	check(hud._page == "harmonize" and pairs.size() == 169 and page_builds == 1, "Team opens 169 choices once")
	if "--trace-rules" in OS.get_cmdline_user_args():
		check(int(Engine.get_meta("harmonization")) - previous_plans == 169, "Page entry executes 169 pair plans")
	run.data.slots[0].attack_cooldown += 0.1
	_refresh_batch("unchanged list")
	check(_pairs() == pairs, "Unrelated clock and HUD refreshes preserve the controls")
	pairs[0].pressed.emit()
	check(hud._page == "confirm" and "26 → 25" in hud._page_data.description, "Actual preview shows consumption")
	var confirm := _button("确认")
	_refresh_batch("unchanged confirmation")
	check(confirm == _button("确认"), "Stable confirmation retains its control")
	_button("返回").pressed.emit()
	check(_pairs().size() == 169 and page_builds == 2 and commands.is_empty(), "Cancel re-queries without consumption")
	_button("返回").pressed.emit()
	var queries := page_queries
	_refresh_batch("returned to team")
	check(hud._page == "team" and page_queries == queries, "Return stops candidate reads")
	run.data.slots.resize(3)
	_button("消耗式调和").pressed.emit()
	check(_pairs().size() == 2, "Re-entry uses current roster")
	var old := _pairs()
	run.data.slots.reverse()
	game.refresh_ui(false)
	check(_pairs() != old, "Reorder invalidates list")
	old[0].pressed.emit()
	check(hud._page == "harmonize", "Detached old choice cannot open a confirmation")
	_pairs()[0].pressed.emit()
	var stale := _button("确认")
	var ids: Dictionary = hud._page_data.payload
	run.data.slots[0].stage = 3
	run.data.upgrades.power = 2
	stale.pressed.emit()
	check(hud._page == "harmonize" and commands.is_empty(), "Change before confirmation requires a fresh choice")
	_pairs()[0].pressed.emit()
	var previews: Array = hud._content.get_children().filter(func(node): return node.get_script() == hud.BrushPreview)
	check(hud._page_data.payload == ids and "成熟体" in hud._page_data.description
		and previews.size() == 1 and previews[0].upgrades.power == 2,
		"Fresh preview retains ordered IDs and reflects stage and upgrades before the next HUD tick")
	run.data.phase = "explore"
	run.data.node.type = "normal"
	game.refresh_ui(false)
	check(hud._page == "harmonize" and _pairs().is_empty(), "Loss of eligibility invalidates confirmation")
	check(not run.harmonize(ids.first_id, ids.second_id), "World revalidates eligibility")
	run.data.phase = "camp"
	game.refresh_ui(false)
	_pairs()[0].pressed.emit()
	confirm = _button("确认")
	run.data.selected_slot_id = ids.second_id
	confirm.pressed.emit()
	confirm.pressed.emit()
	check(commands == [ids] and ids.keys().size() == 2 and hud._page == "team", "Double click sends only two IDs once")
	var product: Dictionary = run.data.slots.back()
	check(run.data.slots.size() == 2 and product.species == "fusion" and product.stage == 3 and product.used
		and run.data.selected_slot_id == product.id, "Character transaction replaces both materials and selection")
	var committed: Dictionary = run.data.duplicate(true)
	check(not run.harmonize(ids.first_id, ids.second_id) and not run.harmonize(product.id, product.id)
		and not run.harmonize(product.id, run.data.slots.front().id) and run.data == committed,
		"Consumed IDs, identical IDs and unlisted recipe cannot mutate roster")


func _tap(button: Button) -> void:
	for i in 3:
		await process_frame
	var scroll: ScrollContainer = game.hud._content.get_parent()
	scroll.ensure_control_visible(button)
	for i in 3:
		await process_frame
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 7
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _touch_flow() -> void:
	var run = game.run
	run.data.slots = [run.instance("bird"), run.instance("fox")]
	await _tap(_button("消耗式调和"))
	await _tap(_pairs().front())
	await _tap(_button("返回"))
	check(game.hud._page == "harmonize" and run.data.slots.size() == 2, "Touch cancel preserves roster")
	await _tap(_pairs().front())
	var stale := _button("确认")
	var ids: Dictionary = game.hud._page_data.payload
	run.data.slots.pop_back()
	stale.pressed.emit()
	check(_pairs().is_empty() and commands.size() == 1 and not run.harmonize(ids.first_id, ids.second_id),
		"One missing material rejects stale UI and world requests")
	run.data.slots.append(run.instance("fox"))
	game.refresh_ui(false)
	var old := _pairs()
	run.data.upgrades.power += 1
	game.refresh_ui(false)
	check(_pairs().size() == 1 and _pairs() != old, "Upgrade alone refreshes preview")
	await _tap(_pairs().front())
	await _tap(_button("确认"))
	check(game.hud._page == "team" and run.data.slots.size() == 1 and run.data.slots[0].species == "fusion",
		"Touch confirmation commits the newly selected pair")
	game.hud.close_page()
	var queries := page_queries
	_refresh_batch("closed after confirmation")
	check(not game.hud.modal_open and queries == page_queries, "Closing the modal stops candidate reads")
	run.data.slots = [run.instance("bird"), run.instance("fox")]
	var reversed_ids := [run.data.slots[0].id, run.data.slots[1].id]
	run.data.slots[0].stage = 3
	check(run.harmonize(reversed_ids[0], reversed_ids[1]) and run.data.slots[0].stage == 3,
		"Direct callers may pass bird first and confirm using the current stage")
