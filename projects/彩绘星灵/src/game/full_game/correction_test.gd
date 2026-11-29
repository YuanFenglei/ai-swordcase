extends SceneTree
## User correction regression: real ordinary actions, native touch, isolated saves.
const Run = preload("res://full_game/run_state.gd")
const C = preload("res://full_game/catalog.gd")
var checks = 0
var failures: Array[String] = []
var game
var captures: Array[String] = []
var output = ProjectSettings.globalize_path("res://../../_local/comic-correction")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)


func rules() -> void:
	var s = Run.new()
	s.new_run(8402)
	s.data.node.pos = Vector2(0, -30)
	s.data.capacity = 8
	for species in ["fox", "squirrel", "ray", "bird", "turtle", "moth"]:
		s.data.slots.append(s.instance(species))
	var footprints: Array = []
	for slot in s.data.slots:
		s.data.ground = {}
		s.data.effects = []
		s.data.cooldown = 0
		s.data.ink[0] = 60
		check(s.select_starling(slot.id), "select valid " + slot.species)
		check(s.ordinary_round(), "selected starling performs paid round " + slot.species)
		s._tick_paint(0.65)
		var brush = C.SPECIES[slot.species].brush
		var expected = {}
		for x in range(-18, 19):
			for y in range(-18, 19):
				var p = Vector2(x + 0.5, y + 0.5) * 0.5
				if C.inside(brush, p, Vector2.ZERO, Vector2.UP):
					expected["%d,%d" % [x, y]] = true
		var actual = {}
		var same_source = true
		for key in s.data.ground:
			actual[key] = true
			same_source = same_source and int(s.data.ground[key].source) == int(slot.id)
		check(
			actual == expected and same_source, "exact geometry and only selected source: " + brush
		)
		check(
			s.data.effects.size() == 1 and s.data.effects[0].cells.size() == actual.size(),
			"effect follows actual painted cells: " + brush
		)
		check(
			s.data.ink[0] == 52 and s.data.cooldown == 3,
			"one payment and shared cooldown: " + brush
		)
		check(not actual in footprints, "distinct footprint: " + brush)
		footprints.append(actual)
	var previous = s.data.ground.duplicate(true)
	check(
		(
			s.select_starling(s.data.slots[1].id)
			and not s.ordinary_round()
			and s.data.ground == previous
			and s.data.cooldown == 3
		),
		"switch cannot refill cooldown, repaint, or append bucket"
	)
	s.select_color(2)
	check(s.data.ground == previous, "colour selection never recolours old paint")
	check(not s.select_starling(-1), "invalid starling selection rejected")
	s.data.cooldown = 0
	s.data.facing = Vector2.RIGHT
	s.data.ground = {}
	s.ordinary_round()
	s._tick_paint(0.65)
	check(
		not s.sample(Vector2(4.25, 2.25)).is_empty() and s.sample(Vector2(2.25, -4.25)).is_empty(),
		"horizontal brush rotates with facing"
	)
	s.save_path = "user://tests/selection_correction.json"
	check(s.save_game(), "selection save writes")
	var copy = Run.new()
	copy.save_path = s.save_path
	check(
		copy.load_game() and copy.data.selected_slot_id == s.data.selected_slot_id,
		"selection persists through load"
	)
	s.data.erase("selected_slot_id")
	var unchanged = s.data.duplicate(true)
	s.snapshot()
	check(s.data == unchanged, "snapshot is read-only even for missing selection")
	s.save_game()
	check(
		copy.load_game() and copy.data.selected_slot_id == s.data.slots[0].id,
		"legacy save without selection migrates to first owned starling"
	)
	s.select_starling(s.data.slots[0].id)
	var selected = s.data.selected_slot_id
	s.reorder(selected, 1)
	check(s.data.selected_slot_id == selected, "reordering preserves selected instance")
	s.data.phase = "reward"
	s.data.pending_reward = s.instance("moth")
	var replacement = s.data.pending_reward.id
	s.reward("replace", selected)
	check(s.data.selected_slot_id == replacement, "replacement transfers selection to new instance")
	s.data.panel = ""
	var material = s.instance("moth")
	s.data.slots.append(material)
	s.select_starling(material.id)
	s.evolve(replacement, material.id)
	check(
		s.data.selected_slot_id == replacement,
		"evolution transfers selection from consumed material"
	)
	s.new_run(3)
	s.data.phase = "reward"
	s.data.slots = [s.instance("fox"), s.instance("bird")]
	s.select_starling(s.data.slots[1].id)
	s.harmonize(s.data.slots[0].id, s.data.slots[1].id)
	check(s.current_source().species == "fusion", "harmony transfers selected parent to product")
	s.finish("test")
	check(s.data.selected_slot_id == 0, "ending clears selection")
	s.new_run(3)
	s.data.player = s.data.node.pos + Vector2(0, 2.6)
	check(s.current_source().species == "base", "no starling uses base brush")
	s.ordinary_round()
	s._tick_paint(0.65)
	s.data.cooldown = 0
	s.ordinary_round()
	s._tick_paint(0.65)
	check(
		s.data.phase == "battle" and s.data.restored.is_empty(),
		"full charge starts waves without restoration"
	)
	s.complete_node()
	check(s.data.restored.is_empty(), "pending waves prevent premature completion")
	s.data.slots = [s.instance("bird")]
	s.checkpoint.slots = s.data.slots.duplicate(true)
	s.select_starling(s.data.slots[0].id)
	s.save_game()
	check(
		copy.load_game() and copy.current_source().species == "bird",
		"battle checkpoint retains current selection"
	)


func frames(count: int = 4) -> void:
	for i in count:
		await process_frame


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames(8)
	await RenderingServer.frame_post_draw
	var error = root.get_texture().get_image().save_png(output + "/" + name + ".png")
	check(error == OK, "GPU screenshot " + name)
	captures.append(name + ".png")


func tap(button: Button) -> void:
	var scroll = button.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		scroll.ensure_control_visible(button)
		await frames()
	var point = button.get_global_rect().get_center()
	for down in [true, false]:
		var event = InputEventScreenTouch.new()
		event.index = 9
		event.position = point
		event.pressed = down
		root.push_input(event, true)
	await frames()


func find_button(prefix: String, node: Node = null) -> Button:
	if node == null:
		node = game.hud._content
	if node is Button and node.text.begins_with(prefix):
		return node
	for child in node.get_children():
		var found = find_button(prefix, child)
		if found != null:
			return found
	return null


func play_first_battle() -> void:
	var s = game.run
	for step in 3000:
		if s.data.phase != "battle":
			break
		var d = s.data
		var best = 0
		for i in 6:
			if d.ink[i] > d.ink[best]:
				best = i
		if d.ink[int(d.color)] < 8:
			s.select_color(best)
		var nearest: Dictionary = {}
		var distance = 999.0
		for enemy in d.enemies:
			if d.player.distance_to(enemy.pos) < distance:
				nearest = enemy
				distance = d.player.distance_to(enemy.pos)
		var target: Vector2 = d.node.pos + Vector2(0, 2.6)
		if not nearest.is_empty():
			var away: Vector2 = (d.player - nearest.pos).normalized()
			if away.length() < 0.1:
				away = Vector2.RIGHT
			target = nearest.pos + away * 2.5
			for enemy in d.enemies:
				if enemy.attack > 0 and d.player.distance_to(enemy.attack_pos) < 2.6:
					var escape: Vector2 = (d.player - enemy.attack_pos).normalized()
					if escape.length() < 0.1:
						escape = Vector2(-away.y, away.x)
					target = enemy.attack_pos + escape * 2.6
		d.player = d.player.move_toward(target, 0.5)
		s.tick(0.1)
	check(
		s.data.phase == "reward" and s.data.restored.size() == 1 and s.data.kills == 6,
		"normal movement and paid attacks clear all three waves then restore"
	)


func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	rules()
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/correction_scene.json"
	root.add_child(game)
	game.simulation_enabled = false
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 8402})
	var s = game.run
	check(
		s.data.ground.is_empty() and s.data.restored.is_empty(),
		"initial environment has no temporary paint or completed regions"
	)
	check(
		(
			game.planet_material.get_shader_parameter("environment_surface")
			and game.planet_material.get_shader_parameter("restored_count") == 0
		),
		"initial ground uses pollution shader"
	)
	check(
		is_equal_approx(rad_to_deg(game.pitch), 64.0) and is_equal_approx(game.distance, 16.0),
		"approved 64 degree and 16 metre camera integrated"
	)
	check(
		game.world.environment_root.find_children("AF_11_mast", "", true, false).size() >= 1,
		"original mast retained on planet"
	)
	var district = game.world.district.districts[0]
	await capture("correction-01-grey")
	s.data.player = s.data.node.pos + Vector2(0, 2.6)
	game._restore_position()
	s.ordinary_round()
	s._tick_paint(0.65)
	game.world.tick()
	game.refresh_ui()
	await capture("correction-02-local-paint")
	check(
		game.planet_material.get_shader_parameter("restored_count") == 0,
		"ordinary paint never reveals environmental original colour"
	)
	for i in 38:
		s.tick(0.1)
	game.world.tick()
	game.refresh_ui()
	check(
		(
			s.data.phase == "battle"
			and game.planet_material.get_shader_parameter("restored_count") == 0
		),
		"full charge still leaves environment polluted"
	)
	await capture("correction-03-charged-grey")
	play_first_battle()
	# Restore only the observation pose for identical before/after camera evidence.
	s.data.player = s.data.node.pos + Vector2(0, 2.6)
	game._restore_position()
	game.world.tick()
	game.refresh_ui()
	check(
		game.planet_material.get_shader_parameter("restored_count") == 1,
		"completion reaches ground shader"
	)
	check(
		game.world.district.districts[0] == district,
		"completion preserves original scene instances"
	)
	await capture("correction-04-restored")
	s.clear_paint(Vector2.ZERO, 100)
	game.world.tick()
	check(
		game.world.is_restored(s.data.node.pos) and not game.world.is_restored(Vector2(30, 30)),
		"paint clearing retains completed region and other regions stay grey"
	)
	await capture("correction-05-restored-after-clean")
	s.save_game()
	var copy = Run.new()
	copy.save_path = s.save_path
	var loaded = copy.load_game()
	check(
		(
			loaded
			and copy.data.restored.size() == 1
			and int(copy.data.restored[0].id) == int(s.data.restored[0].id)
			and Vector2(copy.data.restored[0].pos).is_equal_approx(s.data.restored[0].pos)
			and is_equal_approx(copy.data.restored[0].radius, s.data.restored[0].radius)
		),
		"completed region survives save/load"
	)
	s.claim_partner()
	s.route(0)
	game.world.tick()
	check(
		game.world.district.districts[0] == district and game.world.district.districts.size() == 2,
		"next node retains the old spherical district"
	)
	check(
		(
			game.world.is_restored(s.data.restored[0].pos)
			and not game.world.is_restored(s.data.node.pos)
		),
		"next node remains grey while completed region stays restored"
	)
	# Legal owned roster fixture; selection and every footprint go through native UI/action.
	game.ui_action("new_run", {"seed": 9402})
	s.data.capacity = 8
	for species in ["fox", "squirrel", "ray", "bird", "turtle", "moth"]:
		s.data.slots.append(s.instance(species))
	s.commit()
	s.data.node.schemes = []
	s.data.firing = false
	game.refresh_ui()
	for index in s.data.slots.size():
		var slot = s.data.slots[index]
		await tap(game.hud._brush)
		check(game.paused and game.hud._page == "brush", "native touch opens paused brush selector")
		if index == 5:
			await capture("correction-12-brush-selector")
		if int(s.data.selected_slot_id) == int(slot.id):
			await tap(find_button("返回探索"))
		else:
			await tap(find_button("选用：" + C.SPECIES[slot.species].name))
		check(
			not game.hud.modal_open and not game.paused and s.current_source().id == slot.id,
			"native selection reaches real simulation: " + slot.species
		)
		s.data.cooldown = 0
		s.data.ground = {}
		s.data.effects = []
		s.ordinary_round()
		s._tick_paint(0.65)
		game.world.tick()
		game.refresh_ui()
		await capture("correction-brush-" + slot.species)
		check(
			s.data.ground.values().all(func(tile): return tile.source == slot.id),
			"native-selected brush owns entire actual footprint"
		)
	root.size = Vector2i(360, 800)
	await frames()
	check(
		root.get_visible_rect().encloses(game.hud._brush.get_global_rect()),
		"brush selector fits 360 pixel viewport"
	)
	check(
		not game.hud._top_panel.get_global_rect().intersects(game.hud._bottom.get_global_rect()),
		"top and bottom touch controls do not overlap"
	)
	await capture("correction-13-narrow")
	var report = {
		"date": "2026-11-09",
		"checks": checks,
		"failures": failures,
		"renderer": DisplayServer.get_name(),
		"captures": captures,
		"scope":
		"Exact six-brush rules, native touch selector, isolated save/migration, genuine first-node wave clearance, persistent sphere/camera. Roster fixtures and observation pose injected; no phone or human acceptance."
	}
	var path = (
		"res://full_game/correction-verification"
		+ ("-headless" if DisplayServer.get_name() == "headless" else "")
		+ ".json"
	)
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string((JSON.stringify(report, "\t") + "\n").replace("\n", "\r\n"))
	print("CORRECTION ", checks, " checks; failures: ", failures)
	game.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)
