extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const AI = preload("res://full_game/pet_ai.gd")
const C = preload("res://full_game/catalog.gd")
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func enemy(id: int, point: Vector2) -> Dictionary:
	var result := {
		"id": id,
		"pos": point,
		"hp": 1000.0,
		"max_hp": 1000.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"last_color": 0,
		"kind": 0,
		"boss": false,
		"elite": false,
		"encounter": false,
		"grace": 0.0,
		"clean": 100.0,
		"clean_warn": 0.0,
		"attack": 0.0,
		"cooldown": 100.0,
		"dot": 0.0,
		"age": 0.0
	}
	Run.ActorFactory.normalize_enemy(result)
	return result


func fresh(species: String = "fox") -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/pet_ai.json"
	run.new_run(111052)
	run.data.slots = [run.instance(species)]
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	run.attack_visible = func(_point): return true
	run.pet_ai.tick(0)
	return run


func same_ai(a: Dictionary, b: Dictionary) -> bool:
	return (
		a.state == b.state
		and int(a.target) == int(b.target)
		and Vector2(a.pos).is_equal_approx(b.pos)
		and is_equal_approx(a.think, b.think)
	)


func rules() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.ai.pos = Vector2(-4.5, 0)
	slot.facing = Vector2.RIGHT
	var target := enemy(90, Vector2(10, 0))
	run.data.enemies = [target]
	slot.ai.think = 0.0
	run.pet_ai.tick(0)
	run.pet_attacks()
	check(
		slot.ai.state == "approach" and run.data.effects.size() == 1 and slot.ai.target == -1,
		"out-of-range pursuit still paints forward without locking the distant target"
	)
	var positions: Array = [slot.ai.pos]
	for i in 40:
		run.data.elapsed += 0.05
		run.combat.tick_timers(0.05)
		run.pet_ai.tick(0.05)
		positions.append(slot.ai.pos)
		run.pet_attacks()
		run._tick_paint(0.05)
	check(
		slot.ai.state == "attack" and slot.ai.pos.x > 0,
		"pet approaches from outside ten metres and attacks from reached position"
	)
	check(
		run.data.effects.size() == 1 and run.data.effects[0].pos == slot.ai.pos,
		"one live cast from actual reached position, no cooldown burst"
	)
	check(
		Vector2(slot.ai.pos).distance_to(target.pos) <= run.attack_range(slot),
		"cast origin really within range"
	)
	var smooth := true
	for i in range(1, positions.size()):
		smooth = (
			smooth
			and (
				Vector2(positions[i]).distance_to(positions[i - 1])
				<= float(AI.config(slot).move_speed) * 0.05 + 0.001
			)
		)
	check(smooth, "movement bounded by speed, no slot teleport")
	run._tick_paint(0.65)
	check(target.hp == 976, "cross-side cast contacts enemy for real damage")
	var before: Vector2 = slot.ai.pos
	run.pet_ai.tick(0.1)
	check(slot.ai.pos == before, "in-range pet holds position instead of orbiting")
	target.pos = before + Vector2.RIGHT * (run.attack_range(slot) + 0.2)
	run.pet_ai.tick(0.01)
	check(slot.ai.state == "approach", "target leaving range resumes approach during cooldown")
	target.hp = 0
	run.pet_ai.tick(0.01)
	check(
		slot.ai.target == -1 and slot.ai.state == "return", "dead target releases lock and returns"
	)
	for i in 30:
		run.pet_ai.tick(0.1)
	check(
		(
			slot.ai.state == "follow"
			and Vector2(slot.ai.pos).distance_to(run.characters.home(slot)) <= AI.ARRIVE_DISTANCE
		),
		"no enemy returns to idle slot"
	)
	for species in C.SPECIES:
		run = fresh(species)
		slot = run.data.slots[0]
		var reach: float = run.attack_range(slot)
		check(
			is_equal_approx(reach, C.ATTACK_RANGE),
			"shared effective range " + species
		)
		var origin: Vector2 = slot.ai.pos
		run.data.enemies = [enemy(91, origin + Vector2.LEFT * (reach + 0.01))]
		slot.ai.think = 0.0
		run.pet_attacks()
		check(run.data.effects.size() == 1 and slot.ai.target == -1,
			"outside range paints facing without selecting distant enemy " + species)
		run.data.effects.clear()
		slot.attack_cooldown = 0.0
		run.data.enemies[0].pos = origin + Vector2.LEFT * reach
		slot.ai.state = "follow"
		slot.ai.target = -1
		slot.ai.think = 0.0
		run.pet_attacks()
		check(run.data.effects.size() == 1, "inclusive range boundary " + species)
	var old: float = C.SPECIES.fox.attack.range
	C.SPECIES.fox.attack.range = 1.0
	run = fresh()
	check(run.attack_range(run.data.slots[0]) == C.ATTACK_RANGE, "old pet range configuration cannot reduce shared reach")
	run.data.upgrades.reach = 2
	check(
		is_equal_approx(run.attack_range(run.data.slots[0]), C.ATTACK_RANGE),
		"retired reach upgrade cannot extend shared range"
	)
	C.SPECIES.fox.attack.range = old


func selection() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	var origin: Vector2 = slot.ai.pos
	var a := enemy(101, origin + Vector2.UP * 2)
	var b := enemy(100, origin + Vector2.DOWN * 2)
	run.data.enemies = [a, b]
	slot.ai.think = 0.0
	run.pet_ai.tick(0)
	check(slot.ai.target == 100, "equal distance uses stable lower enemy id")
	a.pos = origin + Vector2.UP
	run.pet_ai.tick(0.1)
	run.pet_ai.tick(0.1)
	check(slot.ai.target == 100, "valid in-range lock avoids switching every scan")
	b.pos = origin + Vector2.DOWN * (run.attack_range(slot) + 0.5)
	run.pet_ai.tick(0.1)
	run.pet_ai.tick(0.1)
	check(slot.ai.target == 101, "usable in-range target outranks chase target")
	a.hp = 0
	run.pet_ai.tick(0)
	check(slot.ai.target == 100, "target death immediately reselects living enemy")
	for gate in ["hidden", "grace", "wall", "far", "removed", "disabled", "stop"]:
		run = fresh()
		slot = run.data.slots[0]
		a = enemy(102, Vector2(4, 0))
		run.data.enemies = [a]
		slot.ai.think = 0.0
		run.pet_ai.tick(0)
		match gate:
			"hidden":
				run.attack_visible = func(_p): return false
			"grace":
				a.grace = 1.0
			"wall":
				run.data.node.obstacles = [{"pos": Vector2(3.2, 0), "radius": 0.3}]
			"far":
				a.pos = Vector2(40, 0)
			"removed":
				run.data.enemies.clear()
			"disabled":
				C.SPECIES.fox.attack.enabled = false
			"stop":
				run.data.firing = false
		run.pet_ai.tick(0.01)
		run.pet_attacks()
		if gate == "stop":
			check(slot.ai.target == 102 and not run.data.effects.is_empty(), "Legacy stop flag cannot disable AI")
		elif gate == "disabled":
			check(
				slot.ai.target == -1 and run.data.effects.is_empty(),
				"disabled attack releases target and prevents casts"
			)
		else:
			check(slot.ai.target == -1 and run.data.effects.size() == 1,
				"invalid enemy releases lock while facing-based auto-paint continues: " + gate)
		C.SPECIES.fox.attack.enabled = true
	run = fresh()
	slot = run.data.slots[0]
	slot.ai.pos = Vector2(5.9, 0)
	run.data.player = Vector2(-1, 0)
	run.data.enemies = [enemy(103, Vector2(5, 0))]
	run.pet_ai.tick(0.1)
	check(
		Vector2(slot.ai.pos).distance_to(run.data.player) <= AI.config(slot).move_radius + 0.001,
		"player movement enforces configured hard radius"
	)
	for i in 2:
		run.pet_ai.tick(0.1)
	check(
		slot.ai.state == "attack" and slot.ai.target == 103,
		"boundary correction can reacquire without reaching home"
	)
	# Occluded nearest target must not prevent a reachable alternative.
	run = fresh()
	slot = run.data.slots[0]
	run.data.node.obstacles = [{"pos": Vector2(2.2, -0.6), "radius": 0.2}]
	run.data.enemies = [enemy(104, Vector2(2.2, -1.2)), enemy(105, Vector2(4, 0))]
	slot.ai.think = 0.0
	run.pet_ai.tick(0)
	check(slot.ai.target == 105, "skip blocked nearest and select reachable alternative")
	# A large step may not tunnel through an obstacle.
	slot.ai.pos = Vector2.ZERO
	run.data.node.obstacles = [{"pos": Vector2(0.3, 0), "radius": 0.15}]
	run.pet_ai.move(slot, Vector2(4, 0), 0.1)
	check(
		run.line_clear(Vector2.ZERO, slot.ai.pos), "steering segment does not tunnel through wall"
	)


func persistence() -> void:
	var run := fresh()
	var slot: Dictionary = run.data.slots[0]
	slot.ai.pos = Vector2(-2, 0)
	run.data.enemies = [enemy(110, Vector2(4, 0))]
	# This persistence fixture injects an explicit ID instead of allocating through Characters.
	run.data.next_id = maxi(int(run.data.next_id), 110)
	slot.ai.think = 0.0
	run.pet_ai.tick(0.1)
	slot.attack_cooldown = 1.25
	var before: Dictionary = slot.duplicate(true)
	run.data.panel = "pause"
	run.tick(0.1)
	check(slot == before, "panel pause freezes AI position, state, target, think and cooldown")
	run.data.panel = ""
	check(run.save_game(), "save mid-approach")
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.load_game(), "load mid-approach")
	check(
		(
			same_ai(restored.data.slots[0].ai, slot.ai)
			and restored.data.slots[0].attack_cooldown == 1.25
		),
		"resume preserves position lock and cooldown"
	)
	run.pet_ai.tick(0.1)
	restored.pet_ai.tick(0.1)
	check(same_ai(restored.data.slots[0].ai, slot.ai), "resume next step deterministic")
	for field in ["pos", "state", "target", "think"]:
		var bad: Dictionary = slot.ai.duplicate(true)
		bad[field] = {"pos": Vector2(NAN, 0), "state": "bad", "target": 1.5, "think": -1}[field]
		var payload := {"profile": run.profile, "run": run.data.duplicate(true)}
		payload.run.slots[0].ai = bad
		check(not run.valid_save(payload), "reject corrupt AI " + field)
	slot.erase("ai")
	check(run.save_game() and restored.load_game(), "legacy save without AI accepted")
	restored.pet_ai.tick(0)
	check(AI.valid(restored.data.slots[0].ai), "legacy position initialized at the load boundary")
	run.prepare_planet()
	check(
		AI.valid(slot.ai) and slot.ai.target == -1 and slot.ai.think == 0.0
		and run.source_position(slot) == run.characters.home(slot),
		"new planet resets position and lock"
	)
	run.data.capacity = 6
	run.data.slots = [run.instance("fox"), run.instance("fox")]
	run.pet_ai.tick(0)
	check(
		run.data.slots[0].ai.pos != run.data.slots[1].ai.pos,
		"duplicate species have independent positions"
	)
	var state: Dictionary = run.data.duplicate(true)
	for member in run.data.slots:
		run.source_position(member)
	check(run.data == state, "presentation position query does not mutate state")


func capture(game: Node, label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.hud._resume()
	for i in 3:
		await process_frame
	RenderingServer.force_draw(false)
	await process_frame
	var path := "res://full_game/evidence/pet-ai-" + label + ".png"
	check(
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"capture " + label
	)
	captures.append(path)


func scene() -> void:
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/pet_ai_scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.simulation_enabled = false
	game.set_physics_process(false)
	game.ui_action("new_run", {"seed": 111052})
	await process_frame
	game.run.data.spawn_clock = 10000.0
	game.run.data.node.obstacles = []
	game.run.data.slots = [game.run.instance("bird"), game.run.instance("fox")]
	game.run.pet_ai.tick(0)
	var slot: Dictionary = game.run.data.slots[1]
	var target := enemy(150, Vector2(3.2, -2))
	game.run.data.enemies = [target]
	slot.ai.think = 0.0
	game.world.tick()
	check(
		game.run.attack_visible.call(target.pos),
		"cross-side target is inside actual camera attack viewport"
	)
	await capture(game, "left")
	for i in 80:
		game.run.data.elapsed += 1.0 / 60.0
		game.run.pet_ai.tick(1.0 / 60.0)
		game.run.pet_attacks()
		game.run._tick_paint(1.0 / 60.0)
		game.world.tick_actors()
	var key := "friend_%s_%s" % [slot.id, slot.stage]
	var actor: Node3D = game.world.actors[key]
	check(slot.ai.pos.x < 0 and slot.ai.state == "attack", "scene pet attacks across player while holding its in-range position")
	check(
		actor.position.distance_to(game.world.position_on(slot.ai.pos, 0.02)) < 0.001,
		"render actor reads authoritative moving position"
	)
	check(target.hp < 1000, "scene attack really damages target")
	await capture(game, "right")
	game.set_paused(true)
	var frozen: Dictionary = slot.duplicate(true)
	game.simulation_enabled = true
	game._physics_process(0.1)
	game.simulation_enabled = false
	check(slot == frozen, "actual main pause freezes pet state")
	game.hud._resume()
	game.run.data.enemies.clear()
	for i in 50:
		game.run.data.elapsed += 0.1
		game.run.pet_ai.tick(0.1)
		game.run._tick_paint(0.1)
	game.world.tick()
	check(
		slot.ai.state == "follow" and slot.ai.pos.x < 0,
		"scene pet returns to left home after enemies disappear"
	)
	root.size = Vector2i(360, 800)
	await process_frame
	game.update_camera(0, true)
	await capture(game, "return-360")
	# Viewport eligibility was checked above; isolate extended-range steering for this physics step.
	game.run.attack_visible = func(_point): return true
	game.run.data.enemies = [enemy(151, Vector2(slot.ai.pos) + Vector2.RIGHT * (C.ATTACK_RANGE + 1.0))]
	slot.ai.think = 0.0
	var old_position: Vector2 = slot.ai.pos
	game.simulation_enabled = true
	game._physics_process(0.05)
	game.simulation_enabled = false
	check(
		Vector2(slot.ai.pos).distance_to(old_position) > 0.1 and slot.ai.state == "approach",
		"real unpaused physics tick advances pet pursuit"
	)
	check(
		actor.position.distance_to(game.world.position_on(slot.ai.pos, 0.02)) < 0.001,
		"real physics tick renders updated AI position"
	)
	game.queue_free()
	await process_frame


func execute() -> void:
	rules()
	selection()
	persistence()
	await scene()
	var report := {
		"checks": checks,
		"failures": failures,
		"captures": captures,
		"passed": failures.is_empty(),
		"scope":
		"local pet steering/state, range, targeting, save, pause and actual scene; not human/mobile acceptance",
		"hashes": {}
	}
	for file in [
		"pet_ai.gd",
		"pet_ai_test.gd",
		"run_state.gd",
		"catalog.gd",
		"pets.json",
		"pet_behavior.gd",
		"pet_targeting.gd",
		"pet_targeting.json"
	]:
		report.hashes[file] = FileAccess.get_sha256("res://full_game/" + file)
	var suffix := "-headless" if DisplayServer.get_name() == "headless" else ""
	var output := FileAccess.open(
		"res://full_game/pet-ai-verification" + suffix + ".json", FileAccess.WRITE
	)
	output.store_string(JSON.stringify(report, "\t").replace("\n", "\r\n") + "\r\n")
	output.close()
	print("PET_AI ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
