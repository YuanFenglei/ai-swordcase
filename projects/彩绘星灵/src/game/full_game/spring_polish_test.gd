extends SceneTree
## Production scene smoke test for terrain, walking blooms, and the new combat presentation.
const Main = preload("res://full_game/main.tscn")
const Rules = preload("res://full_game/color_ultimate_rules.gd")
const Style = preload("res://full_game/render_style.gd")
const FILES := ["red-falling-stars", "yellow-tide", "blue-chain"]
var game
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for frame in 3:
		await process_frame
	if game.paused:
		game.hud._resume()
		await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png("user://tests/" + name + ".png") == OK,
		"capture " + name)


func fresh() -> void:
	game.ui_action("new_run", {"seed": 1500})
	game.run.choose_starter(0)
	game.hud._resume()
	game.run.data.slots.clear()
	game.run.data.enemies.clear()
	game.run.data.waves.clear()
	game.run.data.spawn_clock = 10000.0
	game.run.data.node.obstacles.clear()
	game.world.tick()


func steps(count: int, delta: float = 0.05) -> void:
	for frame in count:
		game._physics_process(delta)


func walking_and_restoration() -> void:
	fresh()
	var batch: MultiMesh = game.world.get_node("FlowerTrail").multimesh
	steps(12)
	check(batch.visible_instance_count == 0, "standing cannot plant a flower")
	game.joystick.direction = Vector2(0.85, -0.5)
	steps(64)
	game.joystick.direction = Vector2.ZERO
	steps(12)
	var blooms := batch.visible_instance_count
	check(blooms >= 4, "normal joystick input grows a visible trail")
	# The dummy renderer does not retain MultiMesh buffers for readback.
	if DisplayServer.get_name() != "headless":
		for slot in blooms:
			var pose := batch.get_instance_transform(slot)
			var elevation: float = game.run.paint_system.space.terrain.height(pose.origin.normalized())
			check(absf(pose.origin.length() - game.radius - elevation - 0.018) < 0.01,
				"walking bloom is rooted on the sphere")
	steps(10)
	check(batch.visible_instance_count == blooms, "stopping does not add blossoms")
	await capture("walking-blooms")

	var d: Dictionary = game.run.data
	d.player = d.node.pos + Vector2(0, -2.8)
	game._restore_position()
	steps(40)
	check(d.phase == "battle", "approach uses the real two-second stele activation")
	await walk_battle_rim()
	# Settle the encounter without a full combat run; use the production clear transaction.
	d.waves.clear()
	game.run.complete_node()
	game.world.tick()
	var shader: ShaderMaterial = game.planet_material
	var reveal: PackedVector4Array = shader.get_shader_parameter("restored_regions")
	check(shader.get_shader_parameter("battle_rim") == Vector4.ZERO, "victory removes the arena outline")
	check(d.phase == "restoring" and is_zero_approx(reveal[0].w),
		"restoration begins at the stele, without popping in a large wash")
	var battle_elapsed := float(d.elapsed)
	steps(15)
	game.world.tick()
	reveal = shader.get_shader_parameter("restored_regions")
	check(reveal[0].w > 0.0 and reveal[0].w < 22.0 and float(d.elapsed) == battle_elapsed,
		"the soft wash expands on the presentation clock, not the battle clock")
	steps(24)
	game.world.tick()
	check(d.phase == "reward" and d.panel == "pet_reward" and not d.has("restoration"),
		"the restoration animation completes before the reward")
	d.player = d.node.pos + Vector2(11.0, -9.0)
	game._restore_position()
	check(d.restored.size() == 1 and is_equal_approx(float(d.restored[0].radius), 22.0),
		"clearing the stele records its full protected radius")
	check(game.world.is_restored(Vector2(d.node.pos) + Vector2(d.node.pos).normalized() * 21.9)
		and not game.world.is_restored(Vector2(d.node.pos) + Vector2(d.node.pos).normalized() * 22.1),
		"the visible wash ends at the protected outer edge")
	reveal = shader.get_shader_parameter("restored_regions")
	check(int(shader.get_shader_parameter("restored_count")) == 1 and is_equal_approx(reveal[0].w, 22.0),
		"completed stele reaches the actual ground material")
	check(game.run.choose_reward(-1, d.decision_id), "skip the real post-clear reward for the scenery check")
	game.hud._resume()
	game.refresh_ui()
	await capture("restored-meadow")
	fresh()
	check(batch.visible_instance_count == 0, "new run clears the trail")


func walk_battle_rim() -> void:
	var d: Dictionary = game.run.data
	var center: Vector2 = d.node.pos
	d.player = center + center.normalized() * 21.8
	game._restore_position()
	var coords = game.world.Protection.Coordinates
	var up: Vector3 = coords.normal(d.player, game.radius)
	var radial: Vector3 = -coords.normal(center, game.radius).slide(up).normalized()
	var basis: Basis = game.surface_frame * Basis(Vector3.UP, game.yaw)
	var local: Vector3 = basis.inverse() * radial
	game.joystick.direction = Vector2(local.x, local.z)
	steps(5)
	game.joystick.direction = Vector2.ZERO
	game.world.tick()
	var distance: float = coords.normal(center, game.radius).angle_to(game.surface_frame.y) * game.radius
	check(absf(distance - 22.0) < 0.002, "joystick and displayed hero stop at the arena rim")
	check(game._engine_planar().distance_to(d.player) < 0.001, "camera and simulation agree after clipped input")
	var rim: Vector4 = game.planet_material.get_shader_parameter("battle_rim")
	check(is_equal_approx(rim.w, 2.0 * game.radius * sin(11.0 / game.radius)), "ground draws the gameplay rim")
	await capture("battle-rim")


func add_combatants(species: String) -> void:
	var run: RefCounted = game.run
	var origin: Vector2 = run.data.player
	var slot: Dictionary = run.instance(species)
	run.characters.join(slot)
	slot.ai.pos = origin
	slot.active_cooldown = 10.0
	slot.attack_cooldown = 1.0
	for offset in [Vector2(1, -2), Vector2(3, -3), Vector2(-2, -4), Vector2(-3, -6)]:
		var enemy: Dictionary = run.characters.create_enemy({
			"archetype": "scraper", "pos": origin + offset, "health": 100.0,
			"boss": false, "elite": false, "encounter": false
		})
		enemy.grace = 0.0
		enemy.entering = false


func cast_in_scene() -> void:
	for color in 3:
		fresh()
		add_combatants(["fox", "honey_squirrel", "ray"][color])
		var run: RefCounted = game.run
		var id: String = Rules.IDS[color]
		run.data.upgrades[id] = 1
		run.data.color_ultimate_cooldowns = {id: 0.01}
		steps(6 if color != 1 else 17)
		var fx: Node3D = game.world.color_ultimate_fx
		check(fx.get_child_count() == 1, "combat creates one visual batch: " + id)
		if fx.get_child_count() == 1:
			var instance: MultiMeshInstance3D = fx.get_child(0)
			check(instance.multimesh.visible_instance_count > 0, "active artwork for " + id)
		await capture(FILES[color])
		# Native window focus can pause while waiting for a frame to render.
		game.hud._resume()
		if color == 1:
			var remaining := float(run.data.color_ultimate_field.remaining)
			game.set_paused(true)
			steps(10)
			check(float(run.data.color_ultimate_field.remaining) == remaining,
				"pausing holds the gold field in place")
			game.world.reset_color_ultimates()
			game.world.tick()
			check(fx.get_child_count() == 1, "a mid-field snapshot reconstructs the gold artwork")
			game.hud._resume()
		steps(45, 0.1)
		check(fx.get_child_count() == 0, "simulation expires the visual: " + id)


func terrain_resolution() -> void:
	fresh()
	var shader: ShaderMaterial = game.planet_material
	var supported := Style.supports_ground_8k()
	var hd: Texture2D = shader.get_shader_parameter("ground_texture")
	var expected := Vector2(8192, 4096) if supported else Vector2(4096, 2048)
	check(hd != null and hd.get_size() == expected, "formal ground binds the expected resolution: %s" % expected)
	check(game.render_style.ground_image().get_size() == Vector2i(1774, 887),
		"decoration tests water and paths against the unchanged layout")
	if not supported or hd == null:
		return
	var image := hd.get_image()
	check(image.has_mipmaps() and image.get_format() == Image.FORMAT_BPTC_RGBA,
		"8K on the real desktop backend is BC7 with mipmaps")
	print("GROUND_TEXTURE size=", image.get_size(), " bytes_with_mips=", image.get_data_size())
	game.ui_action("settings", {"key": "low_fx", "value": true})
	var fallback: Texture2D = shader.get_shader_parameter("ground_texture")
	check(fallback.get_size() == Vector2(4096, 2048) and fallback.get_image().has_mipmaps(),
		"the existing low-effects toggle selects the mipmapped 4K fallback")
	# Compare only the ground texture. Setting is tested above; keep other render state constant.
	game.ui_action("settings", {"key": "low_fx", "value": false})
	check(shader.get_shader_parameter("ground_texture") == hd, "normal quality restores the 8K texture")
	shader.set_shader_parameter("restoration_override", 1.0)
	shader.set_shader_parameter("ground_texture", fallback)
	await capture("ground-4096")
	var old := root.get_texture().get_image()
	shader.set_shader_parameter("ground_texture", hd)
	await capture("ground-8192")
	check(ground_changes(old, root.get_texture().get_image()) > 65, "the 8K ground is visibly different at the play camera")
	shader.set_shader_parameter("restoration_override", -1.0)


func ground_changes(before: Image, after: Image) -> int:
	var visible := 0
	for y in range(690, 906, 3):
		for x in range(120, 470, 3):
			if absf(before.get_pixel(x, y).get_luminance() - after.get_pixel(x, y).get_luminance()) > 0.010:
				visible += 1
	print("GROUND_DIFFERENT_SAMPLES ", visible)
	return visible


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = Main.instantiate()
	game.injected_save_path = "user://tests/spring-polish.json"
	root.add_child(game)
	game.set_physics_process(false)
	await terrain_resolution()
	await walking_and_restoration()
	await cast_in_scene()
	game.queue_free()
	await process_frame
	print("SPRING_POLISH checks=", checks, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
