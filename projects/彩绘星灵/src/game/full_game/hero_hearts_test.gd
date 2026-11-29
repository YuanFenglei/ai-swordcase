extends SceneTree
## Verify actual presented pixels as well as live health events and save compatibility.
const Frames = preload("res://full_game/final_pet_frames.gd")
var game
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func capture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func verify_fixed_anchor() -> void:
	var sprite: Sprite3D = game.hero.sprite
	var art: Dictionary = sprite.get_meta("character_art")
	var previous_clip: Dictionary = sprite.get_meta("art_clip")
	var previous_frame := sprite.frame
	var row = game.hud.hero_hearts
	var top: float = game.hud.playfield_rect().position.y
	var remaining := ceili(game.run.data.health)
	row.follow(sprite, game.camera, remaining, top)
	var origin: Vector2 = row.get_global_transform_with_canvas().origin
	for action in ["idle", "walk", "hurt"]:
		for direction in 2:
			var clip := Frames.clip(art, action, direction)
			for frame in int(clip.frame_count):
				Frames.apply_frame(sprite, clip, frame)
				row.follow(sprite, game.camera, remaining, top)
				var center: Vector2 = row.get_global_transform_with_canvas().origin
				var height := float(clip.anchor[1]) - float(clip.bounds[frame][1])
				var top_of_frame := sprite.to_global(Vector3.UP * height * sprite.pixel_size)
				var top_on_screen: Vector2 = game.camera.unproject_position(top_of_frame)
				check(center.is_equal_approx(origin) and center.y < top_on_screen.y,
					"%s pose %d/%d keeps the same anchor above the artwork" % [action, direction, frame])
	Frames.apply_frame(sprite, previous_clip, previous_frame)


func verify_row(amount: int, label: String) -> void:
	if DisplayServer.get_name() != "headless":
		await process_frame
		game.hud._resume()
	game._process(0.01)
	var row = game.hud.hero_hearts
	check(row.is_visible_in_tree() and row.health == amount, label + " count")
	var sprite: Sprite3D = game.hero.sprite
	var art: Dictionary = sprite.get_meta("character_art")
	var head := sprite.to_global(Vector3.UP * float(art.hud_head_height_m) * float(sprite.get_meta("display_scale")))
	var anchor: Vector2 = game.camera.unproject_position(head)
	var center: Vector2 = row.get_global_transform_with_canvas().origin
	check(absf(center.x - anchor.x) < 1.0 and absf(anchor.y - center.y - row.GAP) < 1.0, label + " anchored")
	if DisplayServer.get_name() == "headless":
		return
	var image := await capture()
	check(not game.paused and not game.hud.modal_open, label + " gameplay visible")
	image.save_png("user://tests/hearts-" + label + ".png")
	row.hide()
	var background := await capture()
	row.show()
	var runs := 0
	var first := -1
	var last := -1
	var previous := false
	for x in range(roundi(center.x) - 80, roundi(center.x) + 81):
		var lit := false
		for y in range(floori(center.y) - 18, ceili(center.y)):
			var pixel := image.get_pixel(x, y)
			if pixel.r > pixel.g + 0.20 and pixel.r > pixel.b + 0.15 and pixel != background.get_pixel(x, y):
				lit = true
				break
		if lit:
			if first == -1:
				first = x
			last = x
			if not previous:
				runs += 1
		previous = lit
	check(runs == amount and absf((first + last + 1) * 0.5 - center.x) < 1.5,
		"%s visible hearts %d, bounds [%d,%d], expected centre %.1f" % [label, runs, first, last, center.x])


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.ui_action("new_run", {"seed": 191119})
	game.run.data.panel = ""
	game.menu_visible = false
	game.paused = false
	game.refresh_ui()
	var hero_clip: Dictionary = game.hero.sprite.get_meta("art_clip")
	check(is_equal_approx(game.hero.sprite.pixel_size * float(hero_clip.reference_height_px),
		float(hero_clip.world_height) * 1.4), "hero display scale")
	var slot: Dictionary = game.run.data.slots[0]
	var pet: Sprite3D = game.world.actors["friend_%s_%s" % [slot.id, slot.stage]].get_meta("sprite")
	var pet_clip: Dictionary = pet.get_meta("art_clip")
	check(is_equal_approx(pet.pixel_size * float(pet_clip.reference_height_px),
		float(pet_clip.world_height) * 1.2), "rostered pet display scale")
	check(get_nodes_in_group("full_supply").is_empty(), "no supply sprite")
	check(game.run.paint_system.space.surfaces.values().all(func(s): return s.kind != "stand"),
		"no fixed stand surface")
	var payload: Dictionary = game.run.SaveRepository.Codec.payload(game.run.data, {}, game.run.profile, game.run.settings)
	var stand := "scene:%d:stand:0:0" % int(game.run.data.node.id)
	for node in payload.run.map_nodes:
		if node.id == payload.run.node.id:
			node.supplies = [{"pos": node.pos + Vector2.RIGHT, "color": 0}]
	payload.run.paint.surfaces[stand] = {"colors": {"0": 1}, "revision": 1}
	check(game.run._prepare_saved_payload(payload) and not payload.run.paint.surfaces.has(stand),
		"historical painted stand loads and retires")
	verify_fixed_anchor()
	await verify_row(5, "full")
	game.run.damage_player()
	await verify_row(4, "hurt")
	game.run.data.panel = "upgrades"
	game.run.data.upgrade_choices = [game.run.C.upgrade_entry("heart")]
	check(game.run.progression.upgrade(0) and game.run.data.max_health == 6, "heart upgrade")
	game.refresh_ui()
	await verify_row(5, "upgrade")
	game.run.data.panel = "upgrades"
	game.run.data.upgrade_choices = [game.run.C.upgrade_entry("heal")]
	check(game.run.progression.upgrade(0), "heal after capacity increase")
	game.refresh_ui()
	root.size = Vector2i(360, 800)
	await process_frame
	verify_fixed_anchor()
	await verify_row(6, "healed")
	game.run.data.max_health = 17
	game.run.data.health = 17
	game._process(0.0)
	check(game.hud.hero_hearts.health == 17 and not game.hud.hero_hearts.compact, "larger health pools wrap")
	game.run.data.max_health = 10000
	game.run.data.health = 10000
	game._process(0.0)
	check(game.hud.hero_hearts.health == 10000 and game.hud.hero_hearts.compact, "overflow keeps exact count")
	game.queue_free()
	await process_frame
	print("Hero hearts: ", checks, " checks, failures: ", failures)
	quit(0 if failures.is_empty() else 1)
