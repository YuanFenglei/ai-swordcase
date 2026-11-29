extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Navigation = preload("res://full_game/navigation_hints.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func rules() -> void:
	var run := Run.new()
	run.save_path = "user://growth_feedback_rules.json"
	check(
		run.evolution_offer(1).is_empty() and not run.evolve(1), "no-run growth request is harmless"
	)
	run.new_run(1110)
	run.data.upgrades.power = 2
	run.data.xp = 7
	for species in Run.SPECIES_POOL:
		var slot: Dictionary = run.instance(species)
		run.data.slots.clear()
		run.characters.join(slot)
		slot.used = true
		slot.attack_cooldown = 1.8
		run.data.color_fragments.fill(12)
		var before: Dictionary = run.data.duplicate(true)
		var offer: Dictionary = run.evolution_offer(int(slot.id))
		check(run.data == before, species + " preview does not mutate resources")
		check(
			is_equal_approx(offer.damage, 33.6) and is_equal_approx(offer.next_damage, 53.76),
			species + " preview includes existing power once"
		)
		run.progression.auto_grow()
		check(
			(
				slot.stage == 2
				and slot.used
				and is_equal_approx(slot.attack_cooldown, 1.8)
				and run.data.xp == 7
			),
			species + " progression preserves active, cooldown and XP"
		)
		run.progression.auto_grow()
		check(not run.evolve(slot.id) and slot.stage == 2 and run.data.color_fragments[int(offer.color)] == 0,
			species + " growth spends the threshold once and rejects a manual retry")
		run.data.effects = []
		run.release_brush(slot, Vector2.UP, run.source_position(slot) + Vector2.UP * 2)
		check(
			run.data.effects.size() == 1 and is_equal_approx(run.data.effects[0].instant, offer.next_damage),
			species + " promised damage equals actual released attack"
		)
		check(run.save_game(), species + " evolved state saves")
		var restored := Run.new()
		restored.save_path = run.save_path
		check(
			(
				restored.load_game()
				and restored.data.slots[0].stage == 2
				and restored.data.color_fragments[int(offer.color)] == 0
			),
			species + " evolved state restores"
		)
	var first: Dictionary = run.instance("fox")
	var second: Dictionary = run.instance("fox")
	run.data.slots.clear()
	run.characters.join(first)
	run.characters.join(second)
	run.reorder(second.id, -1)
	run.data.color_fragments = [12, 0, 0, 0, 0, 0]
	run.progression.auto_grow()
	check(first.stage == 2 and second.stage == 1, "oldest same-colour companion grows despite team reorder")
	check(
		not run.evolution_offer(second.id).available and run.data.color_fragments[0] == 0,
		"same-color sibling cannot reuse spent fragments"
	)
	first.stage = 3
	check(
		run.evolution_offer(first.id).maximum and not run.evolve(first.id),
		"maximum stage unavailable"
	)
	check(not run.evolve(-123), "removed instance rejected")
	run.data.planet_won = true
	run.data.fragments = [{"id": 999, "pos": Vector2.ZERO, "color": 0, "amount": 12}]
	var departure: Dictionary = run.departure_offer()
	check(
		departure.available and departure.fragments == 12 and not departure.unused_slot,
		"departure previews dropped fragments without a retired slot entitlement"
	)
	run.data.partner = {"species": "fox"}
	check(
		not run.departure_offer().available and not run.next_planet(),
		"uncollected partner blocks departure"
	)
	run.data.partner = {}
	var old_planet := int(run.data.planet)
	check(not run.next_planet(old_planet), "victory alone cannot bypass the portal")
	check(Fixture.enter_portal(run) and not run.next_planet(old_planet), "portal advances once")
	check(run.data.planet == old_planet + 1, "portal leads to the next planet")
	check(
		(
			run.data.fragments.is_empty()
			and run.find_slot(first.id).stage == 3
			and run.find_slot(second.id).stage == 1
		),
		"travel clears ground drops and retains evolved team"
	)
	check_automatic_skill(run, first, second)


func check_automatic_skill(run: Run, first: Dictionary, second: Dictionary) -> void:
	run.data.enemies.clear()
	first.ai.pos = Vector2.ZERO
	first.facing = Vector2.UP
	first.attack_cooldown = 60.0
	second.attack_cooldown = 60.0
	second.active_cooldown = 60.0
	first.active_cooldown = 0.0
	run.data.node.obstacles = [{"pos": Vector2(0, -1), "radius": 0.4}]
	run.pet_attacks()
	check(run.data.effects.is_empty() and first.active_cooldown == 8.0,
		"blocked maximum-stage skill consumes its eight-second period")
	run.data.node.obstacles = []
	run.combat.tick_timers(8.0)
	run.pet_attacks()
	run.pet_attacks()
	check(not run.active(first.id) and run.data.effects.size() == 1 and run.data.effects[0].active
		and is_equal_approx(run.data.effects[0].instant, run.C.ACTIVE_DAMAGE),
		"next period releases one automatic skill with stage-independent damage")


func find_button(node: Node, prefix: String) -> Button:
	if node is Button and node.text.begins_with(prefix):
		return node
	for child in node.get_children():
		var result := find_button(child, prefix)
		if result != null:
			return result
	return null


func tap(button: Button) -> void:
	check(button != null, "touch target exists")
	if button == null:
		return
	for i in 4:
		await process_frame
	var ancestor := button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	for i in 4:
		await process_frame
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var output := ProjectSettings.globalize_path("res://../../_local/growth-feedback")
	DirAccess.make_dir_recursive_absolute(output)
	check(
		root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK,
		"capture " + label
	)


func scene() -> void:
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://growth_feedback_scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	for width in [360, 540]:
		root.size = Vector2i(width, 800 if width == 360 else 960)
		game.ui_action("new_run", {"seed": 1110})
		game.run.data.slots.clear()
		var slot: Dictionary = game.run.instance("fox")
		game.run.characters.join(slot)
		game.run.data.color_fragments[0] = 11
		game.refresh_ui()
		for i in 4:
			await process_frame
		# A resized native window can invoke the real focus-loss pause handler.
		game.hud._resume()
		check(
			game.hud._top_panel.get_global_rect().end.x <= width + 1, "HUD fits width " + str(width)
		)
		await capture("hud-" + str(width))
		await tap(game.hud._pause_button)
		await tap(find_button(game.hud._content, "星灵阵容"))
		check(game.hud._page == "team" and game.paused, "pause menu opens team by touch")
		await tap(find_button(game.hud._content, "查看自动成长"))
		check(game.hud._page == "evolve" and _page_shows(game.hud, "还需 1 枚%s碎片" % game.hud.COLOR_NAMES[0]),
			"growth page shows the remaining cost for this companion")
		await capture("evolve-" + str(width))
		await tap(find_button(game.hud._content, "返回"))
		check(game.hud._page == "team" and slot.stage == 1 and game.run.data.color_fragments[0] == 11,
			"viewing growth details leaves the team and materials intact")
		await tap(find_button(game.hud._content, "返回"))
		await tap(find_button(game.hud._content, "继续探索"))
		check(not game.paused, "returning through pause resumes exploration")
		game.run.data.fragments = [{"id": game.run.characters.allocate_id(), "pos": game.run.data.player,
			"color": 0, "amount": 1}]
		game.run._tick_fragments()
		game.refresh_ui()
		await tap(game.hud._pause_button)
		await tap(find_button(game.hud._content, "星灵阵容"))
		check(_page_shows(game.hud, "焰尾狐 · 成长体") and _page_shows(game.hud, "已进化")
			and game.run.data.color_fragments[0] == 0, "team shows automatic growth after a pickup")
		await tap(find_button(game.hud._content, "返回"))
		await portal_guidance(game, width)
	game.queue_free()
	await process_frame


func portal_guidance(game: Node3D, width: int) -> void:
	var run: RefCounted = game.run
	run.data.planet_won = true
	run.level.refresh_portal()
	run.data.fragments = [{"id": 999, "pos": Vector2(10, 10), "color": 0, "amount": 12}]
	game.refresh_ui()
	var hud: CanvasLayer = game.hud
	check(hud.snapshot.guidance.get("kind") == "portal", "a won planet defaults to the portal")
	check_active_guidance(game.world.read_model)
	await tap(find_button(hud._content, "当前目标"))
	check(hud._page == "objective" and _page_shows(hud, "继续收集碎片")
		and _page_shows(hud, "3 米内停留 2 秒") and _page_shows(hud, "离开后无法返回")
		and _page_shows(hud, "未拾取的碎片不会带走")
		and find_button(hud._content, "前往下一颗星球") == null, "portal instructions replace menu travel")
	await capture("travel-" + str(width))
	var first: Dictionary = run.data.map_nodes[0]
	await tap(find_button(hud._content, first.title.replace("回彩碑", "彩碑")))
	check(not hud.modal_open and not game.paused and hud.snapshot.guidance.get("id", -1) == first.id,
		"tracking a remaining stele overrides the portal")
	await tap(hud._pause_button)
	await tap(find_button(hud._content, "当前目标"))
	await tap(find_button(hud._content, "追踪传送门"))
	check(hud.snapshot.guidance.get("kind") == "portal" and not hud.modal_open and not game.paused
		and run.data.planet == 1 and run.data.fragments.size() == 1, "tracking the portal resumes without travel")
	check(Fixture.enter_portal(run) and run.data.planet == 2, "using the world portal then advances the planet")


func check_active_guidance(view: RefCounted) -> void:
	var previous: Dictionary = view.data
	view.data = previous.duplicate()
	view.data.nav_node = previous.map_nodes[1].id
	var active: Dictionary = previous.map_nodes[0].duplicate()
	view.data.node = active
	for phase in ["battle", "restoring", "reward"]:
		view.data.phase = phase
		check(Navigation.objective(view).get("id", -1) == active.id,
			"%s keeps the active stele ahead of both tracked targets" % phase)
	active.cleared = true
	check(Navigation.objective(view).is_empty(), "a cleared active stele does not fall through during rewards")
	view.data = previous


func _page_shows(hud: CanvasLayer, value: String) -> bool:
	for label in hud._content.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(value):
			return true
	return false


func execute() -> void:
	rules()
	await scene()
	var report := {
		"checks": checks,
		"failures": failures,
		"passed": failures.is_empty(),
		"scope":
		"automatic growth, save recovery, team and departure feedback, injected touch at 360/540",
		"hashes": {}
	}
	for file_name in ["game_world.gd", "progression_system.gd", "combat_system.gd", "catalog.gd",
			"main.gd", "ui.gd", "growth_feedback_test.gd"]:
		report.hashes[file_name] = FileAccess.get_sha256("res://full_game/" + file_name)
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var file := FileAccess.open(
		"user://growth-feedback-verification" + suffix + ".json", FileAccess.WRITE
	)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("GROWTH FEEDBACK ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
