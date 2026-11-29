extends SceneTree

const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_test")


func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)
		push_error(detail)


func _test() -> void:
	var run := Run.new()
	run.new_run(171117)
	check(not run.next_planet(), "cannot depart before the final stele")
	run.data.planet_clears = 3
	run.data.node = run.data.map_nodes[6]
	check(Fixture.open_node(run), "final stele opens a real fight")
	run.data.enemies.clear()
	run.data.waves.clear()
	run.complete_node()
	check(not run.departure_offer().available and not run.next_planet(), "cannot skip the boss reveal")
	Fixture.finish_restoration(run)
	check(not run.next_planet(), "winning does not authorize a direct departure without using the portal")
	_portal_flow(run)
	print("planet portal failures: ", failures.size())
	quit(0 if failures.is_empty() else 1)


func _portal_flow(run: RefCounted) -> void:
	var portal: Dictionary = run.portal_snapshot()
	check(not portal.is_empty() and not portal.get("nearby", true), "portal appears out of range after reveal")
	if portal.is_empty():
		return
	var point: Vector2 = portal.pos
	var planet: int = run.data.planet
	var roster: Array = run.data.slots.map(func(slot): return slot.id)
	run.data.spawn_clock = 10000.0
	run.data.player = point
	for frame in 10:
		run.advance(0.1)
	check(is_equal_approx(run.portal_snapshot().progress, 0.5), "same two-second timer as a stele")
	run.advance(0.1, true)
	run.data.panel = "upgrades"
	run.advance(0.1)
	check(is_equal_approx(run.portal_snapshot().progress, 0.5), "pause and choice freeze the timer")
	run.data.panel = ""
	run.data.player = point + Vector2.UP * 4.0
	run.advance(0.1)
	check(is_zero_approx(run.portal_snapshot().progress), "leaving the ring resets the timer")
	run.data.player = point + Vector2.UP * 1.5
	run.data.node.obstacles.append({"pos": point + Vector2.UP * 0.75, "radius": 0.5})
	run.advance(0.1)
	check(is_zero_approx(run.portal_snapshot().progress), "an obstacle blocks proximity activation")
	run.data.node.obstacles.clear()
	run.data.player = point
	for frame in 19:
		run.advance(0.1)
	check(run.data.planet == planet and not run.next_planet(planet), "still on planet before two seconds")
	run.advance(0.1)
	check(run.data.planet == planet + 1 and run.portal_snapshot().is_empty(), "travel fires once and hides old portal")
	check(run.data.slots.map(func(slot): return slot.id) == roster, "travel keeps the roster")
	check(run.data.fragments.is_empty() and run.data.player == Vector2.ZERO, "new map starts at its landing point")
	check(not run.next_planet(planet), "stale departure cannot advance again")
