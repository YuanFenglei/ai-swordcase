extends RefCounted
## Run total and this planet's first-painted ground cells are independent of live pigment.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const CELLS_PER_POINT := 40 # 10 m² / (0.5 m × 0.5 m) on the gameplay grid.
const ENEMY_POINTS := 2
const FINAL_BOSS_POINTS := 200
const STELE_POINTS := 50


static func record_ground(state: Dictionary, key: String, point: Vector2, radius: float) -> void:
	if state.phase not in ["explore", "battle"]:
		return
	key = _cell_key(key, point, radius)
	var seen: Dictionary = state.color_score_cells
	if seen.has(key):
		return
	seen[key] = true
	if seen.size() % CELLS_PER_POINT == 0:
		state.color_score += 1


static func _cell_key(key: String, point: Vector2, radius: float) -> String:
	# A stroke crossing the antipode may use the extended chart for continuity.
	# Its score still belongs to the same cell on the principal chart.
	if point.length_squared() > (PI * radius) * (PI * radius):
		var folded := Coordinates.planar(Coordinates.position(point, radius), radius)
		return "%d,%d" % [floori(folded.x * 2.0), floori(folded.y * 2.0)]
	return key


static func record_kill(state: Dictionary, enemy: Dictionary) -> void:
	if state.phase in ["explore", "battle"]:
		state.color_score += FINAL_BOSS_POINTS if enemy.boss else ENEMY_POINTS


static func migrate(state: Dictionary, radius: float) -> void:
	if state.has("color_score"):
		state.color_score = int(state.color_score)
		return
	# Reconstruct only surviving evidence. Historical kills include restoration removals.
	state.color_score_cells = {}
	for key in state.ground:
		var point: Vector2 = state.ground[key].pos
		state.color_score_cells[_cell_key(key, point, radius)] = true
	@warning_ignore("integer_division")
	state.color_score = int(state.step) * STELE_POINTS + state.color_score_cells.size() / CELLS_PER_POINT
