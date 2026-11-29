extends RefCounted
## Existing gameplay geometry and optional engine visibility/pixel providers behind one interface.
const Protection = preload("res://full_game/paint_protection.gd")
const Geometry = preload("res://full_game/spatial_geometry.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
# Local spherical cap around the player (65 m along the formal planet's surface).
const SPAWN_ARC := 1.3
var surfaces: RefCounted
var visibility: Callable
var enemy_viewport: Callable
var radius: float
var _state: Dictionary = {}
# Engine view answers depend only on the point while one simulation step runs: the camera,
# playfield and terrain stay fixed until the scene updates them after GameWorld.advance().
var _view_step := false
var _visible_memo: Dictionary = {}
var _screen_memo: Dictionary = {}


func _init(surface_space: RefCounted, world_radius: float) -> void:
	surfaces = surface_space
	radius = world_radius


func bind(state: Dictionary) -> void:
	_state = state


func line_clear(start: Vector2, end: Vector2) -> bool:
	return (Geometry.line_clear(_state.get("node", {}).get("obstacles", []), start, end)
		and surfaces.terrain.rocks_clear(start, end))


func exit_site_clear(point: Vector2, margin: float) -> bool:
	return (surfaces.walk_clear(point, point, margin)
		and Geometry.buildings_clear(surfaces.terrain.rock_frames, radius, point, point, margin)
		and Geometry.line_clear(_state.get("node", {}).get("obstacles", []), point, point, margin))


func constrain_motion(previous: Vector2, requested: Vector2) -> Vector2:
	if not surfaces.walk_clear(previous, requested):
		return previous
	return _obstacle_motion(previous, requested)


func _obstacle_motion(previous: Vector2, requested: Vector2) -> Vector2:
	for obstacle in _state.get("node", {}).get("obstacles", []):
		if requested.distance_to(obstacle.pos) < float(obstacle.radius) + Geometry.WALK_MARGIN:
			return previous
	return requested


func enemy_attack_clear(start: Vector2, end: Vector2) -> bool:
	return line_clear(start, end) and Geometry.buildings_clear(surfaces.building_frames, radius, start, end)


func player_sheltered() -> bool:
	return _state.get("phase") != "battle" and Protection.restored(_state, _state.get("player", Vector2.ZERO), radius)


func can_target_player(origin: Vector2) -> bool:
	if Protection.restored(_state, _state.player, radius):
		return _state.phase == "battle"
	return Protection.enemy_path(_state, origin, _state.player, radius)


func player_motion(previous: Vector2, requested: Vector2) -> Vector2:
	var bounded := Protection.battle_position(_state, requested, radius)
	var slide := Geometry.slide_buildings(surfaces.building_frames, radius, previous, bounded)
	if slide == bounded:
		return _obstacle_motion(previous, bounded)
	# A neighbouring stele or the battle rim can also constrain the adjusted step.
	return constrain_motion(previous, Protection.battle_position(_state, slide, radius))


func constrain_enemy_motion(previous: Vector2, requested: Vector2) -> Vector2:
	if not Protection.enemy_path(_state, previous, requested, radius):
		return previous
	return constrain_motion(previous, requested)


func visible(point: Vector2) -> bool:
	# A fixture without a viewport preserves the existing unrestricted visibility contract.
	if not visibility.is_valid():
		return true
	if not _view_step:
		return bool(visibility.call(point))
	if not _visible_memo.has(point):
		_visible_memo[point] = bool(visibility.call(point))
	return _visible_memo[point]


func enemy_on_screen(point: Vector2) -> bool:
	if not enemy_viewport.is_valid():
		return visible(point)
	if not _view_step:
		return bool(enemy_viewport.call(point))
	if not _screen_memo.has(point):
		_screen_memo[point] = bool(enemy_viewport.call(point))
	return _screen_memo[point]


## Runs one simulation step with view answers memoized; queries outside it always call through.
func view_step(step: Callable) -> void:
	_visible_memo.clear()
	_screen_memo.clear()
	_view_step = true
	step.call()
	_view_step = false
	_visible_memo.clear()
	_screen_memo.clear()


func capabilities() -> Dictionary:
	return {"surfaces": not str(surfaces.identity).is_empty(),
		"actor_pixels": surfaces.actor_query.is_valid(), "viewport": visibility.is_valid()}


func detach_view() -> void:
	_view_step = false
	visibility = Callable()
	enemy_viewport = Callable()
	surfaces.actor_query = Callable()


func attach_actor_query(provider: Callable) -> void:
	surfaces.actor_query = provider


func detach_actor_query(provider: Callable) -> void:
	if surfaces.actor_query == provider:
		surfaces.actor_query = Callable()


func arena_escape_clear(start: Vector2, end: Vector2) -> bool:
	if not Protection.battle_position(_state, end, radius).is_equal_approx(end):
		return false
	return escape_walk_clear(start, end)


func escape_walk_clear(start: Vector2, end: Vector2) -> bool:
	if not surfaces.walk_clear(start, end):
		return false
	for obstacle in _state.node.get("obstacles", []):
		if (
			Geometry2D.get_closest_point_to_segment(obstacle.pos, start, end).distance_to(
				obstacle.pos
			)
			< float(obstacle.radius) + 0.38
		):
			return false
	for enemy in _state.enemies:
		# An already touching enemy may be escaped by walking away.
		if (
			end.distance_to(enemy.pos) < 0.8
			and end.distance_to(enemy.pos) < start.distance_to(enemy.pos)
		):
			return false
	return true

func in_spawn_region(point: Vector2) -> bool:
	var player_normal := Coordinates.normal(_state.player, radius)
	return player_normal.dot(Coordinates.normal(point, radius)) >= cos(SPAWN_ARC) - 0.000001


func enemy_spawn(point: Vector2) -> Variant:
	if not in_spawn_region(point):
		return null
	if Protection.enemy_path(_state, point, point, radius) and surfaces.walk_clear(point, point):
		return point
	var rings := 4
	var zone := Protection.region_at(_state, point, radius)
	if zone >= 0:
		rings = maxi(rings, ceili(float(_state.restored[zone].radius) / 3.0) + 1)
	var frame := Coordinates.frame(point, radius).basis
	for ring in range(1, rings + 1):
		for i in 24:
			var offset := Vector2.from_angle(float(i) * TAU / 24.0) * float(ring) * 3.0
			var candidate := Coordinates.planar_near(frame * Coordinates.normal(offset, radius), radius, point)
			if (in_spawn_region(candidate) and Protection.enemy_path(_state, candidate, candidate, radius)
				and surfaces.walk_clear(candidate, candidate)
				and candidate.distance_to(_state.player) >= 3.0):
				return candidate
	return null
