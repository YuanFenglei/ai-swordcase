extends SceneTree
## Headless coverage of the formal scene's cosmetic trail. Uses only a dedicated test save.
const MainScene = preload("res://full_game/main.tscn")
const Trail = preload("res://full_game/flower_trail.gd")
var _failed := 0


func _initialize() -> void:
	call_deferred("_execute")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error(message)


func _step(game: Node, direction: Vector2, ticks: int) -> void:
	game.joystick.direction = direction
	for i in ticks:
		game._physics_process(1.0 / 60.0)


func _check_scene(game: Node, trail: Trail) -> void:
	var batch: MultiMesh = game.world.get_node("FlowerTrail").multimesh
	_check(batch.mesh.get_surface_count() == 1, "flowers use a single mesh surface")
	_check(batch.instance_count == Trail.CAPACITY, "trail has fixed mesh allocation")
	_check(trail._terrain.get_size() == Vector2i(1774, 887), "native ground artwork remains unchanged")
	_check(trail._terrain.has_mipmaps(), "ground image has a full mip chain")
	_step(game, Vector2.ZERO, 60)
	_check(batch.visible_instance_count == 0, "idle never generates flowers")
	_step(game, Vector2.LEFT, 81)
	_check(batch.visible_instance_count > 0, "accepted player locomotion produces flowers")
	_check(not trail._growing.is_empty(), "new bloom has a growth phase")
	for bloom in trail._growing.values():
		var pose: Transform3D = bloom[0]
		_check(pose.basis.y.normalized().dot(pose.origin.normalized()) > 0.9999,
			"flower follows the spherical normal")
		var elevation: float = game.run.paint_system.space.terrain.height(pose.origin.normalized())
		_check(absf(pose.origin.length() - game.radius - elevation - 0.018) < 0.001,
			"flower root is anchored just above ground")
		_check(not trail._is_painted_water(pose.origin.normalized()), "bloom avoids painted water")
	var before := batch.visible_instance_count
	_step(game, Vector2.ZERO, 36)
	_check(batch.visible_instance_count == before, "standing still does not add to the trail")
	_check(trail._growing.is_empty(), "flowers stop processing after growth finishes")
	game.ui_action("new_run", {"seed": 13370})
	_check(batch.visible_instance_count == 0, "new run clears the cosmetic batch")


func _texture_normal(u: float, v: float) -> Vector3:
	var longitude := (u - 0.5) * TAU
	var latitude := v * PI
	return Vector3(sin(latitude) * cos(longitude), -sin(latitude) * sin(longitude), cos(latitude))


func _check_water(trail: Trail) -> void:
	# The three ponds are mint green in the original illustration, not blue.
	for uv in [Vector2(0.10125, 0.23125), Vector2(0.539375, 0.32625), Vector2(0.76875, 0.715)]:
		_check(trail._is_painted_water(_texture_normal(uv.x, uv.y)), "painted pond is excluded")
	_check(not trail._is_painted_water(_texture_normal(0.25, 0.50)), "dry grass is not filtered as water")


func _check_buffers(game: Node, trail: Trail) -> void:
	trail._sync_blockers()
	_check(not trail._blockers.is_empty(), "real scene registers scattered and fixed obstacles")
	var spot: Vector2 = game.world.read_model.data.node.get("rest_pos", game.world.read_model.data.node.pos)
	_check(trail._is_blocked(spot), "safe spring is excluded from flower placement")
	var decor: Node = game.world.static_root.get_node("SpringDecor/SpringDecorMesh")
	var footprints: PackedVector3Array = decor.get_meta("flower_clearance")
	var first := footprints[0]
	_check(trail._is_blocked(Vector2(first.x, first.y)), "grass clump is excluded from flower placement")
	var p: Vector3 = Vector3.UP * game.radius
	trail.walk(p, p.rotated(Vector3.RIGHT, 0.01))
	_check(trail._carry > 0.0, "sub-spacing motion accumulates over multiple ticks")
	trail.walk(p, p.rotated(Vector3.RIGHT, 0.4))
	_check(trail._carry == 0.0 and trail._next == 0, "discontinuity clears unfinished motion")
	for n in Trail.CAPACITY + 5:
		trail._sprout(Vector3.UP, Vector3.BACK)
	_check(trail._batch.visible_instance_count == Trail.CAPACITY and trail._next == 5,
		"ring recycles the oldest flower without growing the batch")


func _execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var game := MainScene.instantiate()
	game.injected_save_path = "user://tests/flower-trail-%d.json" % Time.get_ticks_usec()
	game.simulation_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 13370})
	game.run.data.spawn_clock = 10000.0
	game.simulation_enabled = true
	var trail: Trail = game.flower_trail
	_check_scene(game, trail)
	_check_water(trail)
	_check_buffers(game, trail)
	game.queue_free()
	await process_frame
	print("FLOWER_TRAIL failures=", _failed)
	quit(0 if _failed == 0 else 1)
