extends SceneTree
## Headless verification for hero right-edge palette, 14m auto-spray, primer & 4 colour reactions,
## enemy overhead health bar with white damage trail (kept in reduce_flash) & primer dot, and save/load.
const Run = preload("res://full_game/game_world.gd")
const HeroInk = preload("res://full_game/hero_ink.gd")
const Shape = preload("res://full_game/spray_shape.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	call_deferred("execute")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func fresh(starter_species: String = "fox") -> Run:
	var run := Run.new()
	run.save_path = "user://tests/hero-ink-test.json"
	run.new_run(20261127)
	var starter := run.instance(starter_species)
	run.data.slots = [starter]
	run.data.hero.species = starter_species
	run.data.hero.color = int(Run.C.SPECIES[starter_species].color)
	run.data.hero.attack_cooldown = 0.0
	run.data.enemies = []
	run.data.waves = []
	run.data.effects = []
	run.data.ground = {}
	run.data.restored = []
	run.data.node.obstacles = []
	run.data.spawn_clock = 10000.0
	run.data.player = Vector2.ZERO
	run.data.facing = Vector2.RIGHT
	run.attack_visible = func(_point): return true
	run.characters.adopt_roster()
	starter.attack_cooldown = 1000.0
	starter.active_cooldown = Run.C.AUTO_SKILL_INTERVAL
	return run


func add_enemy(run: Run, point: Vector2, hp: float = 200.0, archetype: String = "scraper") -> Dictionary:
	var enemy: Dictionary = run.characters.create_enemy({
		"archetype": archetype, "pos": point, "health": hp,
		"boss": false, "elite": false, "encounter": false
	})
	enemy.grace = 0.0
	enemy.entering = false
	enemy.ai_state = "approach"
	enemy.cooldown = 100.0
	enemy.clean = 100.0
	return enemy


func step_spray(run: Run, seconds: float = 0.60, step: float = 0.05) -> void:
	var elapsed := 0.0
	while elapsed < seconds - 0.0001:
		var dt := minf(step, seconds - elapsed)
		run.combat.tick_timers(dt)
		run._tick_paint(dt)
		elapsed += dt


func palette_unlock_rules() -> void:
	var run := fresh("fox")
	var state := run.hero_palette_state()
	check(state.selected == 0 and state.unlocked == [true, false, false],
		"fox starter unlocks red only and selects red")
	var locked_yellow := run.select_hero_color(1)
	check(not locked_yellow.ok and locked_yellow.hint == "获得黄色星灵后解锁"
		and run.hero_palette_state().selected == 0,
		"selecting locked yellow keeps red and reports yellow unlock hint")
	var locked_blue := run.select_hero_color(2)
	check(not locked_blue.ok and locked_blue.hint == "获得蓝色星灵后解锁"
		and run.hero_palette_state().selected == 0,
		"selecting locked blue keeps red and reports blue unlock hint")
	var ray_run := fresh("ray")
	var locked_red := ray_run.select_hero_color(0)
	check(ray_run.hero_palette_state().selected == 2 and not locked_red.ok
		and locked_red.hint == "获得红色星灵后解锁",
		"blue starter selects blue and reports red unlock hint")
	run.characters.join(run.instance("bird"))
	check(run.hero_palette_state().unlocked == [true, true, false],
		"joining yellow starling unlocks yellow")
	var pick_yellow := run.select_hero_color(1)
	check(pick_yellow.ok and pick_yellow.hint.is_empty() and run.hero_palette_state().selected == 1,
		"switching to unlocked yellow succeeds")
	run.characters.join(run.instance("ray"))
	check(run.hero_palette_state().unlocked == [true, true, true],
		"joining blue starling unlocks all three palette colours")
	var pick_blue := run.select_hero_color(2)
	check(pick_blue.ok and run.hero_palette_state().selected == 2,
		"switching to unlocked blue succeeds")


func hero_auto_spray_and_safety() -> void:
	var run := fresh("fox")
	run.characters.join(run.instance("bird"))
	run.characters.join(run.instance("ray"))
	for slot in run.data.slots:
		slot.attack_cooldown = 1000.0
		slot.active_cooldown = 1000.0
	# Untargeted cast follows player facing.
	run.data.facing = Vector2.DOWN
	check(run.hero_attack(), "hero casts automatically outside safe region without enemies")
	check(run.data.effects.size() == 1, "one hero spray effect created")
	var first: Dictionary = run.data.effects[0]
	check(int(first.source) == -1 and int(first.color) == 0
		and Vector2(first.direction).is_equal_approx(Vector2.DOWN),
		"untargeted hero spray uses hero source, selected colour and current facing")
	check(first.has("spray") and is_equal_approx(float(first.spray.length), 14.0)
		and is_equal_approx(float(first.spray.w0), 1.0)
		and is_equal_approx(float(first.spray.width), 4.0)
		and is_equal_approx(float(first.spray.duration), 0.52)
		and int(first.spray.variant) in [0, 1, 2],
		"hero fan spray uses 1m->4m width, 14m reach, 0.52s sweep and a valid contour")
	check(is_equal_approx(float(first.instant), 8.0) and is_equal_approx(float(run.data.hero.attack_cooldown), 0.8),
		"hero spray uses 8 direct damage and 0.8s shared cooldown")
	# Shared cooldown across colour switches.
	check(run.select_hero_color(1).ok, "switch to yellow during cooldown")
	run.combat.tick_timers(0.79)
	check(not run.hero_attack(), "switching colour cannot bypass shared 0.8s cooldown")
	run.combat.tick_timers(0.02)
	# Target boundary: 14.05m ignored, 14.0m aimed.
	run.data.facing = Vector2.LEFT
	var out_of_range := add_enemy(run, Vector2.RIGHT * 14.05, 100.0)
	check(run.hero_attack(), "hero casts at 0.8s boundary")
	var second: Dictionary = run.data.effects.back()
	check(int(second.color) == 1 and Vector2(second.direction).is_equal_approx(Vector2.LEFT)
		and int(second.spray.variant) == (int(first.spray.variant) + 1) % 3,
		"enemy beyond 14m does not pull aim; variant advances one step")
	out_of_range.pos = Vector2.RIGHT * 14.0
	run.combat.tick_timers(0.85)
	check(run.select_hero_color(2).ok and run.hero_attack(), "third hero spray casts in blue")
	var third: Dictionary = run.data.effects.back()
	check(Vector2(third.direction).is_equal_approx(Vector2.RIGHT)
		and int(third.spray.variant) == (int(second.spray.variant) + 1) % 3,
		"enemy at exact 14m boundary is acquired; variant advances to the third contour")
	# Verify 3 contours differ at edges while staying solid along centre line.
	var diff_01 := 0
	var diff_12 := 0
	var center_ok := true
	for i in 12:
		var u := 0.08 + float(i) * 0.075
		for v in [0.5]:
			for variant in 3:
				if Shape.hero_alpha(variant, Vector2(u, v)) <= 0.5:
					center_ok = false
		for v in [0.06, 0.10, 0.90, 0.94]:
			if absf(Shape.hero_alpha(0, Vector2(u, v)) - Shape.hero_alpha(1, Vector2(u, v))) > 0.05:
				diff_01 += 1
			if absf(Shape.hero_alpha(1, Vector2(u, v)) - Shape.hero_alpha(2, Vector2(u, v))) > 0.05:
				diff_12 += 1
	check(center_ok and diff_01 > 0 and diff_12 > 0, "three hero spray contours stay solid centrally and vary on edges")
	# Sweep deposits permanent ground colour and deals 8 direct hit damage at 14m.
	for i in 12:
		step_spray(run, 0.05)
		if HeroInk.active_primer(out_of_range) >= 0:
			break
	check(is_equal_approx(float(out_of_range.hp), 92.0), "14m boundary target takes exact 8 hero direct damage")
	check(HeroInk.active_primer(out_of_range) == 2 and is_equal_approx(float(out_of_range.primer_time), 3.0),
		"first hero direct hit applies 3s blue primer")
	step_spray(run, 0.60)
	check(not run.data.ground.is_empty() and run.data.ground.values().all(func(t): return float(t.life) == 0.0),
		"hero spray deposits permanent ground colour")
	# Safe region halts hero auto-spray.
	run.data.restored = [{"pos": Vector2.ZERO, "radius": 10.0, "id": 0}]
	run.data.player = Vector2.ZERO
	run.data.hero.attack_cooldown = 0.0
	var count_before: int = run.data.effects.size()
	check(not run.hero_attack(), "hero_attack refuses to fire inside safe region")
	run.advance(0.1)
	check(run.data.effects.size() == count_before, "advance loop halts hero auto-spray inside safe region")
	# Leaving safe region resumes hero auto-spray via advance().
	run.data.player = Vector2(12.0, 0.0)
	run.data.hero.attack_cooldown = 0.0
	run.advance(0.1)
	check(run.data.effects.any(func(e): return int(e.source) == -1),
		"leaving safe region resumes hero auto-spray automatically")


func primer_and_four_reactions() -> void:
	# 1. Pet first hit applies 3s primer; subsequent pet hits keep original primer; primer expires after 3s.
	var run := fresh("fox")
	var bird := run.instance("bird")
	var ray := run.instance("ray")
	run.characters.join(bird)
	run.characters.join(ray)
	for s in run.data.slots:
		s.attack_cooldown = 1000.0
		s.active_cooldown = 1000.0
	var events: Array[Dictionary] = []
	run.combat.color_reaction_triggered.connect(func(p: Dictionary): events.append(p))
	var mob := add_enemy(run, Vector2(3.0, 0.0), 300.0)
	run.combat.on_brush_hit(mob, 24.0, 0, Vector2.ZERO, int(run.data.slots[0].id), Vector2.RIGHT)
	check(HeroInk.active_primer(mob) == 0 and is_equal_approx(float(mob.primer_time), 3.0),
		"pet first direct hit applies 3s red primer")
	run.combat.tick_timers(1.0)
	run.combat.on_brush_hit(mob, 24.0, 2, Vector2.ZERO, int(ray.id), Vector2.RIGHT)
	check(HeroInk.active_primer(mob) == 0 and is_equal_approx(float(mob.primer_time), 2.0) and events.is_empty(),
		"subsequent blue pet direct hit preserves existing red primer without reaction")
	run.combat.tick_timers(1.9)
	check(HeroInk.active_primer(mob) == 0, "primer remains active before 3s elapse")
	run.combat.tick_timers(0.15)
	check(HeroInk.active_primer(mob) == -1, "primer clears cleanly after 3s")

	# 2. Same colour -> Rich (浓彩): +8 bonus damage (total 16), consumes primer, emits popup.
	events.clear()
	mob.hp = 200.0
	HeroInk.apply_primer(mob, 0)
	run.combat.on_brush_hit(mob, 8.0, 0, Vector2.ZERO, -1, Vector2.RIGHT)
	check(is_equal_approx(float(mob.hp), 184.0) and HeroInk.active_primer(mob) == -1,
		"same-colour hero hit triggers Rich for 8+8 damage and consumes primer")
	check(events.size() == 1 and events[0].id == "rich" and events[0].name == "浓彩",
		"Rich emits 浓彩 reaction event")

	# 3. Red + Blue -> Bloom (洇开): 3m around hit point other enemies take 8 damage; no chain reaction.
	for pair in [[0, 2], [2, 0]]:
		var r := fresh("fox")
		r.characters.join(r.instance("ray"))
		var r_events: Array[Dictionary] = []
		r.combat.color_reaction_triggered.connect(func(p: Dictionary): r_events.append(p))
		var primary := add_enemy(r, Vector2(5.0, 0.0), 100.0)
		var near_other := add_enemy(r, Vector2(8.0, 0.0), 100.0) # exactly 3.0m
		var far_other := add_enemy(r, Vector2(8.05, 0.0), 100.0) # 3.05m outside
		HeroInk.apply_primer(primary, int(pair[0]))
		HeroInk.apply_primer(near_other, 1) # pre-primed to prove no chain reaction
		r.combat.on_brush_hit(primary, 8.0, int(pair[1]), Vector2.ZERO, -1, Vector2.RIGHT)
		check(is_equal_approx(float(primary.hp), 92.0)
			and is_equal_approx(float(near_other.hp), 92.0)
			and is_equal_approx(float(far_other.hp), 100.0),
			"Bloom %s hits other enemy within 3m for 8 and spares outside" % str(pair))
		check(HeroInk.active_primer(primary) == -1 and HeroInk.active_primer(near_other) == 1
			and r_events.size() == 1 and r_events[0].name == "洇开",
			"Bloom consumes primary primer, emits 洇开, and never chains on pre-primed bystander %s" % str(pair))

	# 4. Red + Yellow -> Splash (飞溅): 5m behind target, half-width 0.85m; no chain reaction.
	for pair in [[0, 1], [1, 0]]:
		var r := fresh("fox")
		r.characters.join(r.instance("bird"))
		var r_events: Array[Dictionary] = []
		r.combat.color_reaction_triggered.connect(func(p: Dictionary): r_events.append(p))
		var primary := add_enemy(r, Vector2(4.0, 0.0), 100.0)
		var in_rect := add_enemy(r, Vector2(9.0, 0.84), 100.0) # along=5.0, lateral=0.84
		var too_wide := add_enemy(r, Vector2(6.0, 0.90), 100.0) # lateral=0.90 > 0.85
		var too_far := add_enemy(r, Vector2(9.10, 0.0), 100.0) # along=5.10 > 5.0
		var in_front := add_enemy(r, Vector2(2.5, 0.0), 100.0) # along=-1.5 < 0
		HeroInk.apply_primer(primary, int(pair[0]))
		HeroInk.apply_primer(in_rect, 2) # pre-primed to prove no chain reaction
		r.combat.on_brush_hit(primary, 8.0, int(pair[1]), Vector2.ZERO, -1, Vector2.RIGHT)
		check(is_equal_approx(float(primary.hp), 92.0)
			and is_equal_approx(float(in_rect.hp), 92.0)
			and is_equal_approx(float(too_wide.hp), 100.0)
			and is_equal_approx(float(too_far.hp), 100.0)
			and is_equal_approx(float(in_front.hp), 100.0),
			"Splash %s hits 5m x 0.85m behind-target corridor only" % str(pair))
		check(HeroInk.active_primer(primary) == -1 and HeroInk.active_primer(in_rect) == 2
			and r_events.size() == 1 and r_events[0].name == "飞溅",
			"Splash consumes primary primer, emits 飞溅, and never chains %s" % str(pair))

	# 5. Blue + Yellow -> Sticky (黏彩): halves chase speed for 2s then restores.
	for pair in [[1, 2], [2, 1]]:
		var r := fresh("bird")
		r.characters.join(r.instance("ray"))
		var r_events: Array[Dictionary] = []
		r.combat.color_reaction_triggered.connect(func(p: Dictionary): r_events.append(p))
		var slow_mob := add_enemy(r, Vector2(10.0, 0.0), 100.0)
		var normal_start := Vector2(slow_mob.pos)
		r.enemy_ai.move_enemy(slow_mob, 0.5)
		var normal_step := normal_start.distance_to(slow_mob.pos)
		HeroInk.apply_primer(slow_mob, int(pair[0]))
		r.combat.on_brush_hit(slow_mob, 8.0, int(pair[1]), Vector2.ZERO, -1, Vector2.RIGHT)
		check(HeroInk.active_primer(slow_mob) == -1 and is_equal_approx(float(slow_mob.slow_time), 2.0)
			and r_events.size() == 1 and r_events[0].name == "黏彩",
			"Sticky %s consumes primer, sets 2s slow and emits 黏彩" % str(pair))
		var slow_start := Vector2(slow_mob.pos)
		r.enemy_ai.move_enemy(slow_mob, 0.5)
		var slow_step := slow_start.distance_to(slow_mob.pos)
		check(absf(slow_step - normal_step * 0.5) <= 0.01,
			"Sticky %s halves enemy chase speed (%.3f vs %.3f)" % [str(pair), slow_step, normal_step])
		r.combat.tick_timers(2.05)
		check(is_equal_approx(float(slow_mob.slow_time), 0.0), "Sticky slow expires after 2s")
		var resumed_start := Vector2(slow_mob.pos)
		r.enemy_ai.move_enemy(slow_mob, 0.5)
		var resumed_step := resumed_start.distance_to(slow_mob.pos)
		check(absf(resumed_step - normal_step) <= 0.01,
			"chase speed restores after Sticky expires %s" % str(pair))

	# 6. Ground DOT & droplet splash never apply primer or trigger reactions.
	var dot_run := fresh("fox")
	var dot_events: Array[Dictionary] = []
	dot_run.combat.color_reaction_triggered.connect(func(p: Dictionary): dot_events.append(p))
	var dot_mob := add_enemy(dot_run, Vector2(2.0, 0.0), 100.0)
	dot_run.paint_system.State.ground(dot_run.paint_system, dot_mob.pos, {
		"source": int(dot_run.data.slots[0].id), "round": 1, "color": 0, "damage": 4.0
	})
	dot_run._tick_ground_damage(1.0)
	check(is_equal_approx(float(dot_mob.hp), 96.0) and HeroInk.active_primer(dot_mob) == -1
		and dot_events.is_empty(),
		"ground DOT deals damage without applying primer")
	HeroInk.apply_primer(dot_mob, 0)
	dot_run._tick_ground_damage(1.0)
	check(is_equal_approx(float(dot_mob.hp), 92.0) and HeroInk.active_primer(dot_mob) == 0
		and dot_events.is_empty(),
		"ground DOT never consumes primer or triggers reaction")
	# Droplet hit on enemy body applies pigment only, never primer/reaction.
	dot_run.paint_system.State.apply_hit(dot_run.paint_system, dot_run.paint_system.space, {
		"actor": int(dot_mob.id), "position": Vector3(0, dot_run.world_radius, 0),
		"normal": Vector3.UP, "surface": "actor", "uv": Vector2(0.5, 0.5), "height": 1.6
	}, {"color": 2, "source": -1, "round": 1}, 0.46)
	check(HeroInk.active_primer(dot_mob) == 0 and dot_events.is_empty(),
		"droplet body splash never alters primer or triggers reaction")


func save_load_roundtrip() -> void:
	var run := fresh("fox")
	run.characters.join(run.instance("bird"))
	run.characters.join(run.instance("ray"))
	check(run.select_hero_color(2).ok, "select blue before save")
	# Keep this primed enemy outside the spray so its saved status tests persistence.
	var mob := add_enemy(run, Vector2(16.0, 0.0), 100.0)
	HeroInk.apply_primer(mob, 1)
	HeroInk.apply_slow(mob)
	check(run.hero_attack(), "cast hero spray before save")
	step_spray(run, 0.30)
	check(not run.data.ground.is_empty(), "hero spray ground exists before save")
	var saved_ground: int = run.data.ground.size()
	check(run.save_game(), "save state with hero colour, spray, primer and slow")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "load saved hero ink state")
	check(loaded.hero_palette_state().selected == 2, "selected hero palette colour survives save/load")
	check(loaded.data.effects.any(func(e): return int(e.source) == -1 and e.has("spray")),
		"in-flight hero spray survives save/load")
	check(loaded.data.ground.size() == saved_ground, "hero spray ground cells survive save/load")
	var restored_mob: Dictionary = loaded.characters.find_enemy(int(mob.id))
	check(HeroInk.active_primer(restored_mob) == 1 and float(restored_mob.get("slow_time", 0.0)) > 1.5,
		"enemy primer and Sticky slow survive save/load")


func scene_ui_and_overhead_checks() -> void:
	root.size = Vector2i(540, 960)
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/hero-ink-scene.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.set_process(false)
	game.ui_action("new_run", {"seed": 20261127})
	game.hud._resume()
	game.run.data.slots = [game.run.instance("fox")]
	game.run.data.hero.species = "fox"
	game.run.data.hero.color = 0
	game.run.data.hero.attack_cooldown = 0.0
	game.run.data.enemies = []
	game.run.data.waves = []
	game.run.data.restored = []
	game.run.data.spawn_clock = 10000.0
	game.run.data.player = Vector2.ZERO
	game.run.data.facing = Vector2.UP
	game._restore_position()
	game.world.tick()
	game.refresh_ui()
	await process_frame

	var palette = game.hud.hero_palette
	check(palette.visible and absf(palette.global_position.x + palette.size.x - 540.0) < 2.0,
		"hero palette docks flush to the right screen edge")
	check(palette.swatch_touch_rect(0).get_area() > palette.swatch_touch_rect(1).get_area(),
		"selected swatch expands touch hitbox over unselected swatches")
	# Touch locked yellow swatch: shows single-line hint to the left without moving joystick.
	var yellow_center: Vector2 = palette.swatch_touch_rect(1).get_center()
	check(not game.hud._movement_point_allowed(yellow_center),
		"palette touch area excludes floating joystick")
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 7
	touch_down.pressed = true
	touch_down.position = yellow_center
	root.push_input(touch_down, true)
	await process_frame
	check(palette.hint_text() == "获得黄色星灵后解锁"
		and palette._hint_label.autowrap_mode == TextServer.AUTOWRAP_OFF
		and palette._hint_label.global_position.x + palette._hint_label.size.x < palette.swatch_touch_rect(1).position.x + 8.0,
		"tapping locked yellow shows single-line unlock hint to its left")
	check(game.run.hero_palette_state().selected == 0 and not game.hud.joystick.held,
		"locked palette tap keeps selection and never engages joystick")
	# Join yellow starling and tap yellow swatch to switch colour.
	game.run.characters.join(game.run.instance("bird"))
	game.refresh_ui()
	await process_frame
	var touch_switch := InputEventScreenTouch.new()
	touch_switch.index = 8
	touch_switch.pressed = true
	touch_switch.position = palette.swatch_touch_rect(1).get_center()
	root.push_input(touch_switch, true)
	await process_frame
	check(game.run.hero_palette_state().selected == 1 and palette.hint_text().is_empty(),
		"tapping unlocked yellow switches hero colour and clears locked hint")

	# Living enemy overhead health bar, white damage trail (normal & reduce_flash), primer dot & reaction popup.
	var mob := add_enemy(game.run, Vector2(0.0, -3.5), 100.0)
	game.world.tick()
	game.hud.enemy_overhead.sync(game.world, game.camera, game.run.data, game.run.settings, 0.016, true)
	var overhead = game.hud.enemy_overhead
	check(overhead.entries.has(int(mob.id)), "living enemy displays overhead health bar")
	var initial_entry: Dictionary = overhead.entries[int(mob.id)]
	check(is_equal_approx(float(initial_entry.hp_ratio), 1.0)
		and is_equal_approx(float(initial_entry.trail_ratio), 1.0)
		and int(initial_entry.primer_color) == -1,
		"full-health unprimed enemy starts with full bar, matching trail and no primer dot")

	# Direct hero hit in yellow: 8 damage + yellow primer dot above bar centre + white trail.
	game.run.combat.on_brush_hit(mob, 8.0, 1, Vector2.ZERO, -1, Vector2.UP)
	overhead.sync(game.world, game.camera, game.run.data, game.run.settings, 0.05, true)
	var hit_entry: Dictionary = overhead.entries[int(mob.id)]
	check(is_equal_approx(float(hit_entry.hp_ratio), 0.92)
		and float(hit_entry.trail_ratio) > float(hit_entry.hp_ratio) + 0.05,
		"damage leaves delayed white trail above current HP")
	check(int(hit_entry.primer_color) == 1
		and absf(Vector2(hit_entry.dot_center).x - Rect2(hit_entry.bar_rect).get_center().x) < 0.01
		and Vector2(hit_entry.dot_center).y < Rect2(hit_entry.bar_rect).position.y,
		"yellow primer dot renders centred directly above enemy health bar")
	# Advance past hold & decay to verify white trail recedes smoothly.
	for i in 12:
		overhead.sync(game.world, game.camera, game.run.data, game.run.settings, 0.08, true)
	var settled_entry: Dictionary = overhead.entries[int(mob.id)]
	check(absf(float(settled_entry.trail_ratio) - float(settled_entry.hp_ratio)) <= 0.01,
		"white damage trail recedes smoothly to current HP")

	# Reduce-flash mode preserves white damage trail!
	game.run.settings.reduce_flash = true
	game.run.combat.on_brush_hit(mob, 8.0, 0, Vector2.ZERO, -1, Vector2.UP) # red on yellow -> 飞溅
	overhead.sync(game.world, game.camera, game.run.data, game.run.settings, 0.05, true)
	var rf_entry: Dictionary = overhead.entries[int(mob.id)]
	check(float(rf_entry.trail_ratio) > float(rf_entry.hp_ratio) + 0.05,
		"reduce_flash mode retains white damage trail on enemy health bar")
	check(int(rf_entry.primer_color) == -1, "primer dot clears immediately once reaction consumes primer")
	game.hud.reaction_popups.advance(game.world, game.camera, 0.10, true)
	check(game.hud.reaction_popups.active_popups.size() == 1
		and game.hud.reaction_popups.active_popups[0].name == "飞溅"
		and bool(game.hud.reaction_popups.active_popups[0].visible),
		"reaction triggers visible top-layer 飞溅 floating popup at hit position")
	game.hud.reaction_popups.advance(game.world, game.camera, 0.90, true)
	check(game.hud.reaction_popups.active_popups.is_empty(),
		"reaction floating popup fades out and cleans up after duration")

	# Defeated enemy (corpse) hides overhead health bar.
	game.run.combat.damage_enemy(mob, 500.0, 0, null)
	game.world.tick()
	overhead.sync(game.world, game.camera, game.run.data, game.run.settings, 0.05, true)
	check(not overhead.entries.has(int(mob.id)), "defeated enemy removes overhead health bar")

	game.queue_free()
	await process_frame


func execute() -> void:
	palette_unlock_rules()
	hero_auto_spray_and_safety()
	primer_and_four_reactions()
	save_load_roundtrip()
	await scene_ui_and_overhead_checks()
	var report := {
		"checks": checks, "failures": failures, "passed": failures.is_empty(),
		"scope": "hero palette unlock/hints, 14m auto-spray, primer & 4 reactions, enemy health bar trail & primer dot, save/load"
	}
	FileAccess.open("user://tests/hero-ink.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t") + "\n")
	print("HERO_INK checks=%d failures=%s" % [checks, failures])
	quit(0 if failures.is_empty() else 1)
