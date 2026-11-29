extends SceneTree
const Run = preload("res://full_game/run_state.gd")
const Factory = preload("res://full_game/actor_factory.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FAIL: ", label)


func advance(run: RefCounted, count: int) -> void:
	for i in count:
		run.data.elapsed += 0.02
		run._tick_paint(0.02)


func stroke(brush: String, color: int) -> RefCounted:
	var run := Run.new()
	run.new_run(1500)
	run.data.player = Vector2(60, 60)
	run.data.node.obstacles = []
	run.data.enemies = []
	run.paint(brush, run.data.player, Vector2.UP, color, 24, 0, 8, run.data.slots[0].id, false)
	return run


func same_ground(first: Dictionary, second: Dictionary) -> bool:
	if first.size() != second.size():
		return false
	for key in first:
		if not second.has(key):
			return false
		for field in ["pos", "color", "source", "round"]:
			if first[key][field] != second[key][field]:
				return false
		for field in ["life", "wet_at", "damage"]:
			if absf(float(first[key][field]) - float(second[key][field])) > 0.000000001:
				return false
	return true


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var brushes := ["bucket", "horizontal", "vertical", "ring", "circle", "triple"]
	for color in brushes.size():
		check_brush(brushes[color], color)
	print("Legacy paint adapter: ", checks, " checks; ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)


func check_brush(brush: String, color: int) -> void:
	var run := stroke(brush, color)
	var effect: Dictionary = run.data.effects.back()
	var footprint: Array = effect.cells.duplicate()
	check(not footprint.is_empty(), brush + " retained footprint exists")
	var enemy := Factory.enemy(run.characters.allocate_id(), {"archetype": "scraper",
		"pos": footprint[footprint.size() / 2], "health": 100.0, "boss": false, "elite": false}, run.data.player)
	enemy.grace = 0.0
	enemy.entering = false
	enemy.ai_state = "approach"
	run.data.enemies = [enemy]
	advance(run, 4)
	check(run.data.ground.is_empty() and enemy.hp == 100.0, brush + " no contact before 0.1 seconds")
	advance(run, 11)
	if brush in ["circle", "ring"]:
		check(run.data.ground.is_empty(), brush + " retains delayed final ground footprint")
	else:
		check(run.data.ground.size() > 0 and run.data.ground.size() < footprint.size(), brush + " retains progressive contact")
	var before: Dictionary = run.data.duplicate(true)
	run.data.panel = "pause"
	run.tick(0.2)
	run.data.panel = ""
	check(run.data == before, brush + " pause freezes existing strokes")
	run.save_path = "user://tests/paint-legacy-" + brush + ".json"
	check(run.save_game(), brush + " save partial stroke")
	var resumed := Run.new()
	resumed.save_path = run.save_path
	var loaded: bool = resumed.load_game()
	check(loaded, brush + " load partial stroke")
	if not loaded:
		return
	run.data.player = Vector2(100, 100)
	run.data.facing = Vector2.RIGHT
	advance(run, 20)
	advance(resumed, 20)
	check(same_ground(run.data.ground, resumed.data.ground), brush + " resume preserves contacts and release location")
	check(run.data.ground.size() == footprint.size(), brush + " all retained cells reach unified ground")
	check(run.data.ground.values().all(func(tile): return tile.color == color and footprint.has(tile.pos)),
		brush + " colour and footprint stay locked")
	check(enemy.hp == 76.0, brush + " exactly one original damage transaction")
	var low := stroke(brush, color)
	low.settings.low_fx = true
	advance(low, 35)
	check(low.data.ground == run.data.ground, brush + " low effects cannot change paint")
	run.clear_paint(Vector2(60, 60), 20)
	advance(run, 20)
	check(run.data.ground.is_empty(), brush + " settled tail cannot resurrect cleared paint")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(run.save_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(run.save_path + suffix))
