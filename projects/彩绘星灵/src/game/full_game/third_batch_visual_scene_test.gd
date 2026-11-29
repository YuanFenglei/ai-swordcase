extends RefCounted
## Companion fixture owned by third_batch_visual_test, not a standalone test entry.
const Run = preload("res://full_game/game_world.gd")
const DisplayRules = preload("res://full_game/display_rules_test.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Frames = preload("res://full_game/final_pet_frames.gd")
var tree: SceneTree
var owner_test
var game


func check(value: bool, label: String) -> void:
	owner_test.check(value, label)


func capture(label: String) -> void:
	for frame in 3:
		await tree.process_frame
	RenderingServer.force_draw(false)
	owner_test.save_image(tree.root.get_texture().get_image(), label)


func find_button(node: Node, prefix: String) -> Button:
	if node is Button and str(node.get_meta("choice_title", node.text)).begins_with(prefix):
		return node
	for child in node.get_children():
		var found := find_button(child, prefix)
		if found != null:
			return found
	return null


func tap(button: Button) -> void:
	check(button != null, "native touch target exists")
	if button == null:
		return
	var ancestor := button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	for frame in 4:
		await tree.process_frame
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		tree.root.push_input(event, true)
		await tree.process_frame


func node_seeds() -> Dictionary:
	var draws: Dictionary = {}
	for seed_value in range(512):
		var run := Run.new()
		run.save_path = "user://tests/third-batch-visual/draw-save.json"
		run.new_run(161100 + seed_value)
		check(Fixture.open_node(run), "visual seed fixture opens a real node")
		for species in run.data.node.reward_choices:
			if species in owner_test.NEW_SPECIES and not draws.has(species):
				draws[species] = 161100 + seed_value
		if draws.size() == owner_test.NEW_SPECIES.size():
			break
	check(draws.size() == owner_test.NEW_SPECIES.size(), "all new pets have a real seeded node reward")
	return draws


func finish_node() -> void:
	game.run.data.battle_time += 30
	for wave in game.run.data.waves:
		wave.warn = 0.0
	game.run._tick_waves(0.1)
	game.run._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	for enemy in game.run.data.enemies.duplicate():
		if enemy.get("encounter", false):
			game.run.damage_enemy(enemy, enemy.hp, 0)
	game.run.complete_node()
	Fixture.finish_restoration(game.run)
	check(game.run.data.panel == "pet_reward", "real guard clear opens partner page")


func prepare_reward(seed_value: int, long_roster: bool) -> void:
	game.ui_action("new_run", {"seed": seed_value})
	game.hud._resume()
	game.run.data.spawn_clock = 10000.0
	game.run.data.node.obstacles = []
	if long_roster:
		while game.run.data.slots.size() < 7:
			game.run.characters.join(game.run.instance("fox"))
	check(Fixture.open_node(game.run), "touch fixture opens a real node")
	finish_node()
	game.refresh_ui()
	for frame in 3:
		await tree.process_frame


func touch_reward(species: String, seed_value: int, width: int, long_roster: bool) -> void:
	await prepare_reward(seed_value, long_roster)
	var name: String = Run.C.SPECIES[species].name
	var before: Array = game.run.data.slots.duplicate(true)
	var label := "%s-%d-%s" % [species, width, "long-join" if long_roster else "join"]
	check(species in game.run.data.reward_choices, "touch page contains " + label)
	await capture("reward-" + label)
	await tap(find_button(game.hud._content, "选择 " + name))
	check(game.run.data.slots.size() == before.size() + 1
		and game.run.data.slots.back().species == species, "one native tap directly admits " + label)
	check(game.hud._page != "confirm", "partner admission needs no confirmation " + label)
	for old in before:
		check(game.run.find_slot(int(old.id)).get("species", "") == old.species,
			"native touch keeps prior companion " + label + ":" + str(old.id))
	check(game.run.data.panel == "" and game.run.data.pending_reward.is_empty(), "touch decision completes " + label)
	check(species in game.run.profile.discoveries, "touch discovery retained " + label)


func projected_icon(icon: Sprite3D) -> Rect2:
	var bounds := icon.get_aabb()
	var result := Rect2()
	for corner in 8:
		var point := bounds.position + bounds.size * Vector3(
			corner & 1, (corner >> 1) & 1, (corner >> 2) & 1)
		var screen: Vector2 = game.camera.unproject_position(icon.global_transform * point)
		result = Rect2(screen, Vector2.ZERO) if corner == 0 else result.expand(screen)
	return result


func marker_samples(species: String, slot: Dictionary) -> void:
	var actor: Node3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]]
	var sprite: Sprite3D = actor.get_meta("sprite")
	var stars: Node3D = actor.get_node("StageStars")
	var entry: Dictionary = sprite.get_meta("final_pet")
	check(entry.name == Run.C.SPECIES[species].name and int(entry.stage) == mini(int(slot.stage), 3),
		"real scene uses new pet artwork " + species + str(slot.stage))
	check(stars.get_child_count() == int(slot.stage) and not stars.get_child(0).no_depth_test,
		"real scene stage/depth " + species + str(slot.stage))
	var offset := Vector2.ZERO
	var frames := DisplayRules.opaque_frames(sprite)
	for direction in 2:
		for age in [0.0, 0.16, 0.62, 0.78]:
			var effect := {"age": age, "brush": Run.C.SPECIES[species].brush,
				"active": false, "mods": {}}
			Frames.sample(sprite, age, {"direction": direction, "distance": 0.0, "delta": 0.0}, effect)
			game.world.align_actors()
			var art := DisplayRules.projected_silhouette(sprite, game.camera, frames)
			var row := projected_icon(stars.get_child(0)).merge(projected_icon(stars.get_child(-1)))
			offset = row.get_center() - Vector2(art.get_center().x, art.position.y)
			check(stars.visible and absf(offset.x) < 2.0,
				"stars center on the animated head " + species + str(slot.stage))
			check(row.end.y < art.position.y, "stars clear the artwork " + species + str(slot.stage))
	owner_test.markers.append({"species": species, "stage": int(slot.stage),
		"width": tree.root.size.x, "screen_offset": [offset.x, offset.y]})


func scene_gallery(species: String, width: int) -> void:
	game.run.data.slots.clear()
	game.run.data.enemies.clear()
	game.run.data.effects.clear()
	game.run.data.hazards.clear()
	game.run.data.player = Vector2.ZERO
	for stage in range(1, 4):
		var slot: Dictionary = game.run.instance(species)
		slot.stage = stage
		game.run.characters.join(slot)
		slot.ai.pos = Vector2(-3.0 + float(stage - 1) * 2.0, -1.0)
	game._restore_position()
	game.run.data.elapsed += 0.01
	game.world.tick()
	for frame in 3:
		await tree.process_frame
	var before: Dictionary = game.run.data.duplicate(true)
	for slot in game.run.data.slots:
		marker_samples(species, slot)
	check(before == game.run.data, "sprite/marker sampling does not mutate world " + species)
	game.refresh_ui()
	await capture("scene-" + species + "-" + str(width))


func execute(test: SceneTree) -> void:
	tree = test
	owner_test = test
	var seeds := node_seeds()
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/third-batch-visual/scene-save.json"
	game.simulation_enabled = false
	tree.root.add_child(game)
	await tree.process_frame
	for width in [360, 540]:
		tree.root.size = Vector2i(width, 800 if width == 360 else 960)
		await tree.process_frame
		for species in owner_test.NEW_SPECIES:
			if not seeds.has(species):
				continue
			await touch_reward(species, int(seeds[species]), width, false)
			await touch_reward(species, int(seeds[species]), width, true)
			await scene_gallery(species, width)
	game.queue_free()
	for frame in 3:
		await tree.process_frame
