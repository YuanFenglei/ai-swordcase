extends RefCounted
## Stable player instance over v3 fields, without a second copy or synchronization loop.
const ID := -1
var _state: Dictionary = {}


func bind(state: Dictionary) -> void:
	_state = state


func position() -> Vector2:
	return _state.get("player", Vector2.ZERO)


func reset_position() -> void:
	_state.player = Vector2.ZERO
	_state.facing = Vector2.UP
	_state.invulnerable = 0.0
	_state.player_state = "idle"


func move_to(point: Vector2) -> void:
	var old := position()
	_state.player = point
	if point.distance_to(old) > 0.00001:
		_state.facing = old.direction_to(point)
	if float(_state.get("invulnerable", 0.0)) <= 0:
		_state.player_state = "moving" if point != old else "idle"


func receive_hit() -> bool:
	if _state.is_empty() or _state.invulnerable > 0 or _state.phase == "summary":
		return false
	_state.health = maxf(0, _state.health - 1)
	_state.invulnerable = 0.9
	_state.player_state = "dead" if _state.health <= 0 else "hurt"
	return true


func tick(delta: float) -> void:
	_state.invulnerable = maxf(0, _state.invulnerable - delta)
	if _state.get("player_state", "idle") == "hurt" and _state.invulnerable <= 0:
		_state.player_state = "idle"


func snapshot() -> Dictionary:
	return {"id": ID, "pos": position(), "facing": _state.get("facing", Vector2.UP),
		"health": _state.get("health", 5.0), "max_health": _state.get("max_health", 5.0),
		"invulnerable": _state.get("invulnerable", 0.0), "state": _state.get("player_state", "idle")}
