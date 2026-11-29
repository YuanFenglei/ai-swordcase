extends SceneTree
const State = preload("res://full_game/run_state.gd")
const World = preload("res://full_game/world.gd")


class Host:
	extends Node3D
	var radius = 1200.0
	var camera = Camera3D.new()

	func _ready():
		add_child(camera)


var checks: Array = []
var failures: Array = []


func _initialize():
	call_deferred("run")


func check(ok: bool, label: String):
	checks.append({"case": label, "passed": ok})
	if not ok:
		failures.append(label)


func enemy(id: int = 1, boss: bool = false) -> Dictionary:
	return {
		"id": id,
		"pos": Vector2.ZERO,
		"hp": 100.0,
		"max_hp": 100.0,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"last_color": 0,
		"kind": 3,
		"boss": boss,
		"elite": false,
		"grace": 0.0,
		"clean": 10.0,
		"clean_warn": 0.0,
		"rethink": 0.0,
		"target": Vector2.ZERO,
		"mode": "追击",
		"attack": 0.0,
		"cooldown": 0.0,
		"attack_pos": Vector2.ZERO,
		"attack_from": Vector2.ZERO,
		"dot": 0.0,
		"age": 0.0
	}


func run():
	var s = State.new()
	s.new_run(123)
	s.data.node.pos = Vector2.ZERO
	s.data.node.obstacles = []
	s.data.phase = "battle"
	s.data.waves = []
	var host = Host.new()
	root.add_child(host)
	var world = World.new()
	root.add_child(world)
	world.setup(host, s)
	var e = enemy()
	s.data.enemies = [e]
	s.damage_enemy(e, 30, 0)
	var first = world.body_texture(e.bands).get_image()
	s.damage_enemy(e, 20, 2)
	var second = world.body_texture(e.bands).get_image()
	var stable = true
	for x in 76:
		if first.get_pixel(x, 0) != second.get_pixel(x, 0):
			stable = false
	check(stable, "existing red interval unchanged after blue hit")
	check(
		(
			e.bands.size() == 2
			and is_equal_approx(e.bands[0].end, 0.3)
			and is_equal_approx(e.bands[1].end, 0.5)
		),
		"damage appends fixed cumulative area bands"
	)
	e = enemy(2)
	s.data.enemies = [e]
	s.damage_enemy(e, 40, 0)
	s.damage_enemy(e, 40, 2)
	s.damage_enemy(e, 20, 4)
	check(s.data.corpses.back().major == 2, "40 red 40 blue 20 green tie resolves to blue")
	check(s.data.corpses.back().bands.size() == 3, "death freezes full band history")
	e = enemy(3)
	s.data.enemies = [e]
	s.data.player = Vector2(0, 4)
	s.data.ground = {"0,2": {"pos": Vector2(0.25, 1.25), "color": 0, "damage": 4.0, "life": 8.0}}
	s._tick_enemies(0.1)
	check(
		e.mode == "清路" and e.attack == 0 and e.pos.y > 0,
		"colored line targets paint and suppresses player attack"
	)
	s.data.ground = {}
	e.rethink = 0.0
	s._tick_enemies(0.1)
	check(e.mode == "追击" and e.attack > 0, "clear line restores player attack")
	e = enemy(4, true)
	s.data.enemies = [e]
	s._tick_enemies(0.1)
	check(e.attack_kind == 2 and e.attack >= 1.5, "boss first action is >=1.5sec area telegraph")
	s.data.gardens = []
	s.data.effects = []
	world._build_warnings()
	check(
		world.warning_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 108,
		"boss area telegraph has circular mesh"
	)
	e.attack = 0.0
	e.cooldown = 0.0
	e.rethink = 0.0
	s._tick_enemies(0.1)
	check(e.attack_kind == 4 and e.attack >= 1.5, "boss alternates to telegraphed path action")
	world._build_warnings()
	var cap_seen = false
	var cap = world.position_on(
		e.attack_pos + (e.attack_pos - e.attack_from).normalized() * 0.8, 0.14
	)
	for vertex in world.warning_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if vertex.distance_to(cap) < 0.01:
			cap_seen = true
	check(cap_seen, "boss path telegraph includes its rounded endpoint")
	s.data.ground = {"4,8": {"pos": Vector2(2.25, 4.25), "color": 0, "damage": 4.0, "life": 8.0}}
	s.resolve_attack(e)
	check(s.data.ground.has("4,8"), "dash does not secretly clear four-metre circle")
	e.attack_kind = 2
	s.resolve_attack(e)
	check(s.data.ground.is_empty(), "area absorption really clears same four-metre region")
	s.data.node.obstacles = [{"pos": Vector2(4, 0), "radius": 1.2}]
	for p in [Vector2.ZERO, Vector2(1.5, 1.5), Vector2(4, 0), Vector2(0, 7), Vector2(50, 50)]:
		check(s.ecology_legal(s.ecology_position(p)), "ecology legal relocation " + str(p))
	s.data.ground = {"2,2": {"pos": Vector2(1.25, 1.25), "color": 0, "damage": 4.0, "life": 8.0}}
	world._build_ground()
	var fresh = world.paint_surface.coverage_image.get_pixel(2, 2)
	s.data.ground["2,2"].life = 0.5
	world._build_ground()
	var faded = world.paint_surface.coverage_image.get_pixel(2, 2)
	check(fresh != faded, "ground mesh shows lifetime decay")
	s.settings.low_fx = true
	world._build_ground()
	check(
		faded == world.paint_surface.coverage_image.get_pixel(2, 2),
		"low effect mode preserves lifetime/color cues"
	)
	s.settings.low_fx = false
	s.data.enemies = []
	s.data.effects = []
	s.paint("horizontal", Vector2(4, 4), Vector2.UP, 0, 0, 0, 8, 0, false)
	s._tick_paint(0.25)
	world.brush_fx.update(world, s.data.effects, s.settings)
	check(
		not world.brush_fx.tip_node.visible,
		"brush head is hidden at the obstacle-clipped contact position"
	)
	s.data.effects = []
	s.paint("horizontal", Vector2(-4, 4), Vector2.UP, 0, 0, 0, 8, 0, false)
	s._tick_paint(0.25)
	world.brush_fx.update(world, s.data.effects, s.settings)
	check(
		world.brush_fx.tip_node.visible and world.brush_fx.tip_node.mesh.get_surface_count() == 1,
		"brush event produces moving scene brush head"
	)
	e = enemy(5, true)
	e.pos = Vector2(0, 11)
	e.attack_kind = 4
	e.attack_from = e.pos
	e.attack_pos = Vector2(0, 16)
	s.resolve_attack(e)
	check(
		e.pos.distance_to(s.data.node.pos) <= 12.0,
		"boss dash remains within birth node combat area"
	)
	var hashes = {}
	for path in ["run_state.gd", "world.gd", "body.gdshader", "catalog.gd"]:
		hashes[path] = FileAccess.get_sha256("res://full_game/" + path)
	var report = {
		"date": "2026-11-08",
		"checks": checks.size(),
		"failures": failures,
		"cases": checks,
		"source_sha256": hashes,
		"scope":
		"Targeted independent runtime regression for audit findings; no player save touched"
	}
	var output = ProjectSettings.globalize_path("res://full_game/art-audit-verification.json")
	var file = FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	world.free()
	host.free()
	quit(0 if failures.is_empty() else 1)
