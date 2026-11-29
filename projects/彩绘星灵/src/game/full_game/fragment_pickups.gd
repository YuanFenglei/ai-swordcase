extends RefCounted
## Ordered ground drop pickup and per-drop XP settlement.
const C = preload("res://full_game/catalog.gd")
const Characters = preload("res://full_game/character_system.gd")
var _state: Dictionary = {}
var _characters: Characters


func bind(state: Dictionary, characters: Characters) -> void:
	_state = state
	_characters = characters


func pickup_radius() -> float:
	var stacks := clampi(
		int(_state.get("upgrades", {}).get("ink_cap", 0)), 0, C.FRAGMENT_PICKUP_MAX_STACKS
	)
	return C.FRAGMENT_PICKUP_BASE + C.FRAGMENT_PICKUP_STEP * stacks


func collect() -> bool:
	var drops: Array = _state.fragments
	if drops.is_empty():
		return false
	var player := _characters.player_position()
	var radius := pickup_radius()
	var write := 0
	for drop in drops:
		if player.distance_to(drop.pos) <= radius:
			_credit_fragment(drop)
		else:
			drops[write] = drop
			write += 1
	if write == drops.size():
		return false
	drops.resize(write)
	return true


func collect_restored() -> void:
	for drop in _state.fragments:
		_credit_fragment(drop)
	_state.fragments.clear()


func _credit_fragment(drop: Dictionary) -> void:
	_state.color_fragments[int(drop.color)] += int(drop.amount)
	_state.fragment_received = _state.get("fragment_received", [0, 0, 0, 0, 0, 0])
	_state.fragment_received[int(drop.color)] += int(drop.amount)
	_state.xp += int(drop.amount)
	while _state.xp >= _state.xp_required:
		_state.xp -= _state.xp_required
		_state.level += 1
		_state.xp_required = 12 + (int(_state.level) - 1) * 6
		_state.pending_levels += 1
