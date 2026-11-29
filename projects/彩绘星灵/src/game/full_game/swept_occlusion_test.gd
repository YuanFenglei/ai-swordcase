extends "res://full_game/hero_ink_test.gd"
## Fixed-step combat replay and CPU benchmark for continuous sprays.
const Spray = preload("res://full_game/spray_attack.gd")
const DT := 1.0 / 60.0
const FRAMES := 32
const SAMPLES := 7
# Recorded twice through the unmodified _tick_paint entry point, Godot 4.7.2.
const ORIGINAL_FRAMES := [303987595, 3010724597, 1496909668, 2743969926, 2880327865]

class CountedSpatial extends "res://full_game/spatial_adapter.gd":
	var calls := 0

	func line_clear(start: Vector2, end: Vector2) -> bool:
		calls += 1
		return super.line_clear(start, end)


func workload() -> Run:
	var run := fresh()
	run.data.node.obstacles = [{"pos": Vector2(8, 0), "radius": 0.35}]
	run.data.facing = Vector2.RIGHT
	run.hero_attack()
	for species in ["fox", "bird", "squirrel"]:
		var slot := run.instance(species)
		run.characters.join(slot)
		slot.ai.pos = Vector2(-6, 3 * run.data.slots.size())
		run.release_brush(slot, Vector2.RIGHT, slot.ai.pos + Vector2.RIGHT * 4)
	var near := add_enemy(run, Vector2(2, 0))
	HeroInk.apply_primer(near, 0)
	add_enemy(run, Vector2(6, 0))
	add_enemy(run, Vector2(10, 0))
	add_enemy(run, Vector2(4, 4))
	for effect in run.data.effects.slice(1):
		add_enemy(run, effect.cells[effect.cells.size() / 2])
	for i in 89:
		add_enemy(run, Vector2(i % 12 - 5.75, floori(i / 12.0) * 2.0 + 3.25))
	return run


func replay(step: Callable, count_queries: bool = false) -> Dictionary:
	var run := workload()
	var counter: CountedSpatial
	if count_queries:
		counter = CountedSpatial.new(run.paint_system.space, run.world_radius)
		counter.bind(run.data)
		run.brushes.spatial = counter
	var reactions: Array = []
	run.combat.color_reaction_triggered.connect(func(payload): reactions.append(payload))
	var checkpoints: Array = []
	var elapsed_us := 0
	for frame in range(1, FRAMES + 1):
		var start := Time.get_ticks_usec()
		for e in run.data.effects:
			e.age = frame * DT
			step.call(run.brushes, e, DT)
		elapsed_us += Time.get_ticks_usec() - start
		if frame in [3, 8, 16, 24, FRAMES]:
			var hits: Array = []
			for e in run.data.effects:
				hits.append(e.hits.duplicate())
			checkpoints.append([hits, run.data.enemies.duplicate(true),
				run.data.paint.bodies.duplicate(true), reactions.duplicate(true)])
	return {"calls": counter.calls if count_queries else 0, "us": elapsed_us, "states": checkpoints}


func integration() -> void:
	var run := workload()
	var frames: Array = []
	for frame in range(1, FRAMES + 1):
		run.data.elapsed += DT
		run._tick_paint(DT)
		if frame not in [3, 8, 16, 24, FRAMES]:
			continue
		var actors: Array = run.data.enemies
		var hp: Array = actors.slice(0, 4).map(func(a): return a.hp)
		var expected := [200.0, 200.0, 200.0, 200.0]
		if frame >= 8:
			expected[0] = 184.0
		if frame >= 16:
			expected[1] = 192.0
		check(hp == expected, "visible, future, blocked and outside HP at frame %d: %s" % [frame, hp])
		check(HeroInk.active_primer(actors[0]) == (0 if frame == 3 else -1)
			and HeroInk.active_primer(actors[1]) == (0 if frame >= 16 else -1)
			and HeroInk.active_primer(actors[2]) == -1 and HeroInk.active_primer(actors[3]) == -1,
			"primer application and consumption at frame %d" % frame)
		var hits: Array = []
		for e in run.data.effects:
			hits.append(e.hits)
		frames.append(hash([hits, actors, run.data.paint.bodies, run.data.ground, run.data.paint.surfaces]))
	print("INTEGRATION frames=", frames, " ground=", run.data.ground.size(), " bodies=", run.data.paint.bodies.size())
	check(frames == ORIGINAL_FRAMES, "ordered hits, actors, body, surface and ground dye match original frames")


func query_boundaries() -> void:
	var run := workload()
	var e: Dictionary = run.data.effects.front()
	var enemy: Dictionary = run.data.enemies.front()
	run.data.enemies = [enemy]
	var counter := CountedSpatial.new(run.paint_system.space, run.world_radius)
	counter.bind(run.data)
	run.brushes.spatial = counter
	var arrival := Shape.arrival(e, enemy.pos, run.world_radius)
	e.age = arrival - DT
	Spray.swept_damage(run.brushes, e, DT)
	e.age = arrival + 2 * DT
	Spray.swept_damage(run.brushes, e, DT)
	check(counter.calls == 0 and e.hits.is_empty(), "future and past fronts skip visibility")
	e.age = arrival
	run.data.node.obstacles = [{"pos": enemy.pos, "radius": 0.1}]
	Spray.swept_damage(run.brushes, e, DT)
	check(counter.calls == 1 and e.hits.is_empty() and enemy.hp == 200.0,
		"upper time boundary checks the obstacle and blocks damage")
	run.data.node.obstacles.clear()
	e.age = 2 * arrival
	Spray.swept_damage(run.brushes, e, arrival)
	Spray.swept_damage(run.brushes, e, arrival)
	check(counter.calls == 2 and e.hits == [enemy.id] and enemy.hp == 184.0,
		"lower time boundary hits once, including original primer reaction")
	e = run.data.effects[1] # Fox atlas, transparent texel inside its footprint.
	enemy.pos = Shape.Coords.planar(Shape.point(e.spray, 0.4, 0.05), run.world_radius)
	var uv := Shape.uv_at(e.spray, Shape.Coords.position(enemy.pos, run.world_radius))
	check(Rect2(0, 0, 1, 1).has_point(uv) and Shape.alpha_for(e.spray, uv) <= 0.025,
		"fixture samples transparent ink inside UV bounds")
	e.age = Shape.arrival(e, enemy.pos, run.world_radius)
	Spray.swept_damage(run.brushes, e, DT)
	check(counter.calls == 2 and e.hits.is_empty() and enemy.hp == 184.0,
		"transparent ink at the current front skips visibility and damage")


func execute() -> void:
	integration()
	query_boundaries()
	var old_times: Array[int] = []
	var new_times: Array[int] = []
	# Count during warm-up. Timed pairs use the uninstrumented production adapter.
	var original := replay(legacy_swept, true)
	var optimized := replay(Spray.swept_damage, true)
	check(original.states == optimized.states, "instrumented replay matches original")
	check(original.calls > 0 and optimized.calls > 0 and optimized.calls <= original.calls * 0.2,
		"at least 80 percent fewer enemy visibility queries")
	for sample in SAMPLES:
		var old: Dictionary
		var current: Dictionary
		if sample % 2 == 0:
			old = replay(legacy_swept)
			current = replay(Spray.swept_damage)
		else:
			current = replay(Spray.swept_damage)
			old = replay(legacy_swept)
		check(old.states == current.states, "five exact combat checkpoints, pair %d" % sample)
		old_times.append(old.us)
		new_times.append(current.us)
	print("SWEPT_BENCH enemies=96 sprays=4 frames=32 legacy_calls=", original.calls,
		" current_calls=", optimized.calls, " legacy_us=", old_times, " current_us=", new_times)
	print("SWEPT_OCCLUSION checks=%d failures=%s" % [checks, failures])
	quit(0 if failures.is_empty() else 1)


# Frozen pre-optimization swept path for paired measurements on the same engine and machine.
static func legacy_swept(brushes: RefCounted, e: Dictionary, dt: float) -> void:
	var s: Dictionary = e.spray
	var paint: RefCounted = brushes.pigment
	brushes.contacts.refresh_hits(e)
	for enemy in brushes.contacts.enemies(brushes.characters.enemies()):
		if brushes.contacts.has_hit(int(enemy.id)) or not brushes.spatial.line_clear(e.pos, enemy.pos):
			continue
		var at := Shape.Coords.position(enemy.pos, paint.world_radius)
		var uv := Shape.uv_at(s, at)
		if uv.x * s.duration < e.age - dt or uv.x * s.duration > e.age:
			continue
		if Shape.alpha_for(s, uv) <= 0.025:
			continue
		var query_can_change_hits: bool = paint.space.actor_query.is_valid()
		var hit := Spray.Contacts.trace(paint, e, enemy.pos)
		if query_can_change_hits:
			brushes.contacts.refresh_hits(e)
		if hit.surface != "ground" and hit.get("actor", 0) != enemy.id:
			continue
		if paint.space.actor_query.is_valid():
			var from: Vector3 = paint.space.terrain.position(e.pos, 0.40)
			if int(s.kind) == Shape.SWEEP:
				var sweep_up := Shape.point(s, 0.0, uv.y).normalized()
				from = paint.space.terrain.lift_point(sweep_up * (paint.world_radius + 0.40))
			var center: Vector3 = paint.space.terrain.position(enemy.pos, 0.40)
			var body: Dictionary = paint.space.trace(from, center + from.direction_to(center) * 0.55, int(e.source))
			if body.get("actor", 0) == enemy.id:
				Spray.contact(brushes, e, body, enemy.pos)
				brushes.contacts.refresh_hits(e)
				continue
			brushes.contacts.refresh_hits(e)
		Spray.damage(brushes, e, enemy, true)
