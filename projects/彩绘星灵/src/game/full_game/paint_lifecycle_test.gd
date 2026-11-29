extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const State = preload("res://full_game/paint_state.gd")
const Projectiles = preload("res://full_game/paint_projectiles.gd")
const Protection = preload("res://full_game/paint_protection.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FAIL: ", label)


func fresh(seed_value: int = 1500) -> RefCounted:
	var run := Run.new()
	run.new_run(seed_value)
	run.save_path = "user://tests/paint-lifecycle.json"
	run.data.spawn_clock = 100000.0
	return run


func execute() -> void:
	boundaries()
	collision_checks()
	thin_wall()
	save_flight()
	recovery_rewards()
	legacy_protection()
	brush_order()
	flight_observers()
	flight_compaction()
	flight_trace_edits()
	body_texels()
	coverage_replacement()
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = "user://tests/paint-lifecycle.json" + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Paint lifecycle: ", checks, " checks; ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)


func boundaries() -> void:
	var run := fresh()
	run.begin_battle()
	check(run.data.phase == "explore", "cannot bypass proximity timer through begin_battle")
	Fixture.coat(run, 0.74)
	run.begin_battle()
	check(run.data.phase == "explore", "paint coverage does not bypass proximity timer")
	var original_id: int = run.data.node.id
	var original_coverage: float = run.data.node.charge
	run.data.player = run.data.map_nodes[1].pos
	run.focus_node()
	check(run.data.map_nodes[0].charge == original_coverage, "leaving node preserves coverage")
	run.data.player = run.data.map_nodes[0].pos
	run.focus_node()
	check(run.data.node.id == original_id, "return restores same node")
	Fixture.coat(run, 0.76)
	Fixture.open_node(run)
	check(run.data.phase == "battle" and run.data.waves.size() == 6, "two-second proximity activates six guards")
	var count: int = run.data.waves.size()
	run.begin_battle()
	check(run.data.waves.size() == count, "activation exactly once")
	var locked_color: int = run.data.node.schemes[0].color
	run.data.slots = [run.instance("fox")]
	run.level.match_colors()
	run.paint_system.attach(run.data, run.world_radius, run.characters)
	check(run.data.node.schemes[0].color == locked_color, "started node colour stays locked")
	var new_node: Dictionary = run.data.map_nodes[1]
	check(new_node.schemes[0].color == 0, "untouched nodes match changed party")
	var reset := fresh()
	Fixture.coat(reset, 0.9)
	var original: Dictionary = reset.data.node
	reset.data.node = reset.data.map_nodes[6]
	Fixture.coat(reset, 0.9)
	reset.begin_battle()
	check(reset.data.phase == "explore", "paint cannot bypass Boss unlock")
	reset.data.node = original
	reset.data.planet_won = true
	check(Fixture.enter_portal(reset), "travel succeeds through the portal")
	check(reset.data.paint.surfaces.is_empty() and reset.data.paint.projectiles.is_empty(), "travel clears old planet paint")


func save_flight() -> void:
	var run := fresh()
	var transform := Coordinates.frame(run.data.node.pos, run.world_radius)
	var start: Vector3 = transform * Vector3(0, 1.1, -5)
	var target: Vector3 = transform * Vector3(0, 1.1, -1.4)
	Projectiles.launch(run.paint_system, start, target, run.data.slots[0])
	Projectiles.tick(run.paint_system, run.paint_system.space, 0.05)
	check(run.data.paint.projectiles.size() == 1, "projectile in flight")
	check(run.save_game(), "save flight")
	var resumed := Run.new()
	resumed.save_path = run.save_path
	check(resumed.load_game(), "load flight")
	check(run.data.paint.projectiles == resumed.data.paint.projectiles, "flight positions and velocity restored")
	for i in 30:
		Projectiles.tick(run.paint_system, run.paint_system.space, 1.0 / 60.0)
	for i in 5:
		Projectiles.tick(resumed.paint_system, resumed.paint_system.space, 0.1)
	check(run.data.paint.surfaces == resumed.data.paint.surfaces, "fixed-step paint agrees across delta chunk sizes")
	check(run.data.paint.get("explosions", 0) == 1, "impact explodes only once")
	check(not run.data.paint.droplets.is_empty(), "finite droplets remain after explosion")
	check(run.save_game(), "save droplets")
	check(resumed.load_game(), "load droplets")
	check(run.data.paint.droplets == resumed.data.paint.droplets, "droplet state exact round trip")
	check(run.data.paint.bursts == resumed.data.paint.bursts, "volumetric burst events exact round trip")
	var snapshot: Dictionary = resumed.data.paint.duplicate(true)
	resumed.data.panel = "pause_fixture"
	resumed.tick(1.0)
	check(resumed.data.paint == snapshot, "modal pause freezes paint and bullets")
	resumed.data.panel = ""
	for i in 90:
		Projectiles.tick(resumed.paint_system, resumed.paint_system.space, 1.0 / 60.0)
	check(resumed.data.paint.droplets.is_empty() and resumed.data.paint.projectiles.is_empty(), "all droplets expire or contact")
	# Deliberately corrupt the primary save; backup must retain the previous valid flight.
	var file := FileAccess.open(run.save_path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	check(resumed.load_game(), "corrupt primary falls back to valid backup")
	check("备份恢复" in resumed.message, "backup recovery is explicitly reported")
	var backup_bytes := FileAccess.get_file_as_bytes(run.save_path + ".bak")
	check(resumed.save_game(), "save after recovering backup")
	check(backup_bytes == FileAccess.get_file_as_bytes(run.save_path + ".bak"), "rejected primary cannot overwrite valid backup")
	# A syntactically valid but malformed new paint block must also fall back.
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(run.save_path))
	payload.run.paint.projectiles = [{"pos": "broken-vector"}]
	file = FileAccess.open(run.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	check(resumed.load_game(), "invalid new paint data falls back to valid backup")


func collision_checks() -> void:
	var run := fresh()
	var space: RefCounted = run.paint_system.space
	for node in run.data.map_nodes:
		var transform := Coordinates.frame(node.pos, run.world_radius)
		# Offset from the apex and hip edges onto the +Z crown face.
		var hit: Dictionary = space.trace(transform * Vector3(0.2, 8, 0.3), transform * Vector3(0.2, 2, 0.3))
		check(not hit.is_empty() and hit.surface == "node:%d:3" % node.id, "crown first contact across spherical locations")
		if not hit.is_empty():
			# Crown design rises 0.62 over 0.44 half-width; uniform scale cancels.
			var local_normal := Vector3(0, 0.44, 0.62).normalized()
			check(hit.normal.dot(transform.basis * local_normal) > 0.999, "crown normal follows local sphere")
	var frame := Coordinates.frame(run.data.node.pos, run.world_radius)
	var start := frame * Vector3(0, 0.125, -5)
	Projectiles.launch(run.paint_system, start, frame * Vector3(0, 0.125, 5), run.data.slots[0])
	run.data.paint.projectiles[0].velocity = frame.basis.z * 1200.0
	Projectiles.tick(run.paint_system, space, Projectiles.STEP)
	check(run.data.paint.projectiles.is_empty(), "high-speed sweep stops at base before crossing")
	check(run.data.paint.get("explosions", 0) == 1, "high-speed collision emits exactly one blast")
	check(run.data.paint.droplets.size() == 96, "blast emits all deterministic physical droplets")
	var burst: Dictionary = run.data.paint.bursts[0]
	check((frame.affine_inverse() * burst.position).z < -1.49, "first impact is front face, not back face")
	var twin := fresh()
	twin.data = run.data.duplicate(true)
	twin.settings.low_fx = true
	for i in 40:
		Projectiles.tick(run.paint_system, space, Projectiles.STEP)
		Projectiles.tick(twin.paint_system, twin.paint_system.space, Projectiles.STEP)
	check(run.data.paint == twin.data.paint, "low FX keeps all physical droplets and identical colour ownership")


func thin_wall() -> void:
	var run := fresh()
	var space: RefCounted = run.PaintSystem.Space.new()
	space.radius = run.world_radius
	var frame := Coordinates.frame(run.data.node.pos, run.world_radius)
	var box := BoxMesh.new()
	box.size = Vector3(3, 3, 0.03)
	var geometry: RefCounted = run.PaintSystem.Space.Geometry.new()
	geometry.bake(box.get_mesh_arrays(), Transform3D(Basis.IDENTITY, Vector3(0, 2, 0)))
	var surface := {"id": "test:thin", "node": -1, "part": -1, "geometry": geometry,
		"transform": frame, "inverse": frame.affine_inverse(), "world_bounds": frame * geometry.bounds}
	space.surfaces[surface.id] = surface
	space._index_surface(surface)
	Projectiles.launch(run.paint_system, frame * Vector3(0, 2, -5), frame * Vector3(0, 2, 5), run.data.slots[0])
	run.data.paint.projectiles[0].velocity = frame.basis.z * 1200.0
	Projectiles.tick(run.paint_system, space, Projectiles.STEP)
	check(run.data.paint.projectiles.is_empty(), "1200m/s projectile cannot tunnel through 3cm wall")
	check(run.data.paint.get("explosions", 0) == 1, "thin wall emits one impact event")
	for i in 15:
		Projectiles.tick(run.paint_system, space, Projectiles.STEP)
	var colors: Dictionary = run.data.paint.surfaces["test:thin"].colors
	check(not colors.is_empty(), "thin wall receives local splashes")
	check(colors.keys().all(func(key): return geometry.positions[int(key)].z < 0), "splashes cannot paint through thin wall")


func recovery_rewards() -> void:
	var run := fresh()
	var center: Vector2 = run.data.node.pos
	run.encounters.queue("scraper", center + Vector2(4, 0))
	for wave in run.data.waves:
		wave.warn = 0.0
	run._tick_waves(0.1)
	var victims: Array = run.data.enemies.filter(func(e): return not e.boss)
	check(victims.size() == 1 and victims[0].grace > 0, "protected spawning enemy fixture")
	var before_kills: int = run.data.kills
	var before_drops: int = run.data.fragments.size()
	run.data.restored.append({"pos": center, "radius": 10.0, "id": run.data.node.id})
	run.level.restore_regions()
	check(run.data.kills == before_kills + 1, "restoration defeats spawn-protected ambient enemy")
	check(run.data.fragments.size() == before_drops + 1 and run.data.fragments.back().amount == 2, "restoration grants normal reward")
	check(run.data.enemies.size() == 1 and run.data.enemies[0].boss, "outside sleeping Boss preserved")
	run.level.restore_regions()
	check(run.data.kills == before_kills + 1 and run.data.fragments.size() == before_drops + 1, "restoration reward cannot duplicate")
	run.encounters.queue("scraper", center)
	check(run.data.waves.all(func(w): return not Protection.restored(run.data, w.pos, run.world_radius)), "spawn queue relocates outside recovery")
	var a := center + Vector2(-15, 0)
	var b := center + Vector2(15, 0)
	check(run.constrain_enemy_motion(a, b) == a, "large movement cannot cross recovery")
	check(run.enemy_combat.clipped_endpoint(a, b).distance_to(a) < 10, "dash endpoint clipped before recovery")
	check(run.save_game(), "save restored region")
	var resumed := Run.new()
	resumed.save_path = run.save_path
	check(resumed.load_game(), "load restored region")
	check(resumed.data.kills == run.data.kills and resumed.data.fragments.size() == run.data.fragments.size(), "loading cannot replay clearing rewards")


func legacy_protection() -> void:
	var run := fresh()
	var center: Vector2 = run.data.node.pos + Vector2(0, -5)
	run.data.player = center
	run.data.restored = [{"pos": center, "radius": 10.0, "id": -20}]
	for brush in ["bucket", "horizontal", "vertical", "ring", "circle", "triple"]:
		run.paint(brush, center, Vector2.UP, 0, 0, 0, 8, 1, false)
		run._tick_paint(1.0)
		check(run.data.ground.values().all(func(t): return not Protection.restored(run.data, t.pos, run.world_radius)), brush + " respects protected region")
	var before_manual: Dictionary = run.data.duplicate(true)
	check(not run.active(int(run.data.slots[0].id)), "retired manual active is rejected")
	check(run.data == before_manual, "rejected manual active leaves state unchanged")
	check(run.data.ground.values().all(func(t): return not Protection.restored(run.data, t.pos, run.world_radius)), "protected ground remains clean")


func brush_order() -> void:
	var run := fresh()
	var p := Vector2(0.0, -1.0)
	run.data.enemies = [{"id": 91, "pos": p, "hp": 10}, {"id": 92, "pos": p, "hp": 10},
		{"id": 93, "pos": p, "hp": 10}]
	for i in 2:
		run.paint("bucket", Vector2.ZERO, Vector2.UP, 0, 0, 0, 8, -1, false)
		run.data.effects.back().cells = []
	var first: Dictionary = run.data.effects[0]
	var order: Array = []
	var mutate := func(enemy, _power, _color, _origin):
		order.append(enemy.id)
		if order.size() == 1:
			run.data.enemies.pop_front()
			run.data.enemies.append({"id": 94, "pos": p, "hp": 10})
			first.hits.append(93)
	run.brushes.enemy_hit.connect(mutate)
	run._tick_paint(0.6)
	run.brushes.enemy_hit.disconnect(mutate)
	check(order == [91, 92, 92, 93, 94], "each brush freezes its own membership before synchronous hits")
	check(first.hits == [91, 93, 92], "callback edits to ordered hits affect the next candidate")


func flight_observers() -> void:
	var run := fresh()
	var paint: RefCounted = run.paint_system
	var space: RefCounted = run.PaintSystem.Space.new()
	var air := Vector3.UP * (float(space.radius) + 3.0)
	var impact := Vector3.UP * (float(space.radius) + 0.05)
	for key in ["projectiles", "droplets"]:
		var expired := {"id": 1, "source": 3, "round": 0, "color": 0, "pos": air, "origin": air,
			"velocity": Vector3.RIGHT, "life": 0.001}
		var hit := expired.duplicate()
		hit.merge({"id": 2, "pos": impact, "origin": impact, "velocity": Vector3.DOWN * 18.0, "life": 2.0}, true)
		var kept := expired.duplicate()
		kept.merge({"id": 3, "life": 2.0}, true)
		var added := kept.duplicate()
		added.id = 4
		paint.data.paint.projectiles = []
		paint.data.paint.droplets = []
		var second_hit := hit.duplicate()
		second_hit.id = 5
		paint.data.paint[key] = [expired, hit, kept, second_hit]
		var contacts: Array = []
		var record := func(cell, _tile): contacts.append(cell)
		paint.ground_cell_changed.connect(record)
		var observed: Array = []
		var updates: Array = []
		var published := func(): updates.append(paint.data.paint[key].duplicate())
		paint.changed.connect(published)
		paint.ground_cell_changed.connect(func(_cell, _tile):
			observed.assign(paint.data.paint[key].map(func(item): return item.id))
			paint.data.paint[key] = [hit, added], CONNECT_ONE_SHOT)
		Projectiles.tick(paint, space, Projectiles.STEP)
		var drops: bool = key == "droplets"
		paint.changed.disconnect(published)
		paint.ground_cell_changed.disconnect(record)
		check(contacts.size() == 2, key + " keeps both contact events even on the same cell")
		check(observed == [3], key + " callback sees all hits and expirations settled")
		check(paint.data.paint[key] == [hit, added], key + " retains callback replacement")
		check(updates.size() == 1, key + " publishes one settled change")
		check(kept.life < 2 and added.life == 2, key + " visits original tail but defers appended record")
		if not drops:
			check(paint.data.paint.droplets.size() == 192 and paint.data.paint.droplets[0].life == 0.8,
				"a new explosion waits until the next droplet substep")


func flight_trace_edits() -> void:
	var run := fresh()
	var space: RefCounted = run.PaintSystem.Space.new()
	var air := Vector3.UP * (float(space.radius) + 3.0)
	var first := {"id": 1, "source": 3, "round": 0, "color": 0, "pos": air,
		"velocity": Vector3.RIGHT, "life": 0.001}
	var tail := first.duplicate()
	tail.life = 2.0
	var added := tail.duplicate()
	added.id = 3
	run.data.paint.projectiles = [first, tail]
	var calls := [0]
	space.actor_query = func(_start, _end, _ignored):
		calls[0] += 1
		if calls[0] == 1:
			run.data.paint.projectiles = [first, added]
		return {}
	Projectiles.tick(run.paint_system, space, Projectiles.STEP)
	check(calls[0] == 2 and tail.life < 2.0, "trace replacement still advances each original once")
	check(run.data.paint.projectiles == [added] and added.life == 2.0, "trace additions wait for next substep")
	space.actor_query = Callable()


func body_texels() -> void:
	var run := fresh()
	var paint: RefCounted = run.paint_system
	var id := 7001
	for sample in [[Vector2(0.5, 0.5), 0.18], [Vector2(0.015625, 0.015625), 0.0],
			[Vector2(1.02, -0.02), 0.083], [Vector2(0.5, 0.5), 3.0]]:
		var expected := {}
		for y in State.BODY_SIZE:
			for x in State.BODY_SIZE:
				var center := (Vector2(x, y) + Vector2.ONE * 0.5) / float(State.BODY_SIZE)
				if center.distance_to(sample[0]) <= sample[1]:
					expected[str(y * State.BODY_SIZE + x)] = 2
		State.body(paint, id, sample[0], 2, sample[1])
		State.body(paint, id, sample[0], 2, sample[1])
		var record: Dictionary = paint.data.paint.bodies[str(id)]
		check(record.colors == expected and record.colors.keys() == expected.keys(), "body texels keep y/x order")
		check(record.revision == 2, "identical body contact still advances revision")
		id += 1


func coverage_replacement() -> void:
	var run := fresh()
	var paint: RefCounted = run.paint_system
	var node: Dictionary = run.data.map_nodes[0]
	var id := "node:%d:0" % node.id
	var color := int(node.schemes[0].color)
	var record := {"colors": {"0": color}, "revision": 1}
	paint.data.paint.surfaces[id] = record
	run.PaintSystem.Targets.update_progress(paint, paint.space)
	check(node.charge > 0, "painted sample contributes to charge")
	paint.data.paint.surfaces[id] = {"colors": {}, "revision": 1}
	run.PaintSystem.Targets.update_progress(paint, paint.space)
	check(node.charge == 0.0, "replacement record with same revision invalidates coverage")
	paint.data.paint.surfaces[id] = record
	node.schemes[0].color = (color + 1) % 6
	run.PaintSystem.Targets.update_progress(paint, paint.space)
	check(node.charge == 0.0, "scheme color participates in coverage reuse")
	record.colors["0"] = node.schemes[0].color
	check(run.PaintSystem.Targets.coverage(paint, paint.space, node) > 0,
		"direct diagnostic reads see an in-place edit without a revision bump")


func flight_compaction() -> void:
	var run := fresh()
	var space: RefCounted = run.PaintSystem.Space.new()
	var air := Vector3.UP * (float(space.radius) + 3.0)
	var impact := Vector3.UP * (float(space.radius) + 0.05)
	for i in 12:
		var pos := impact if i % 3 == 1 else air
		run.data.paint.projectiles.append({"id": i + 1, "source": 1, "round": 0, "color": i % 6,
			"pos": pos, "velocity": Vector3.DOWN * 18.0, "life": 0.001 if i % 3 == 0 else 2.0})
	var silent: RefCounted = run.PaintSystem.new()
	silent.attach(run.data.duplicate(true), run.world_radius, run.characters)
	Projectiles.tick(run.paint_system, space, Projectiles.STEP)
	Projectiles.tick(silent, space, Projectiles.STEP)
	check(silent.data.paint == run.data.paint and silent.data.ground == run.data.ground,
		"unobserved compaction and synchronous signals produce the same paint state")
	check(silent.data.paint.projectiles.map(func(bullet): return bullet.id) == [3, 6, 9, 12],
		"stable compaction preserves survivor order")
