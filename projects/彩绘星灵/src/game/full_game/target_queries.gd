extends RefCounted
## Read-only target selection with explicit actor and spatial capabilities.
const C = preload("res://full_game/catalog.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const Targeting = preload("res://full_game/pet_targeting.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
var _state: Dictionary = {}
var _characters: Characters
var _spatial: Spatial


func bind(state: Dictionary, characters: Characters, spatial: Spatial) -> void:
	_state = state
	_characters = characters
	_spatial = spatial


static func config(slot: Dictionary) -> Dictionary:
	return C.PetBehavior.effective(C.SPECIES[slot.species], slot)


func attack_range(slot: Dictionary) -> float:
	return Attributes.ordinary(slot, _state.get("upgrades", {})).range


## Optional settings/reach let one AI step reuse its per-slot values; omitted values are recomputed.
func eligible(slot: Dictionary, enemy: Dictionary, settings: Dictionary = {}, reach: float = -1.0) -> bool:
	if enemy.hp <= 0 or Entry.locked(enemy):
		return false
	if settings.is_empty():
		settings = config(slot)
	if reach < 0.0:
		reach = attack_range(slot)
	var point: Vector2 = enemy.pos
	var player: Vector2 = _characters.player_position()
	if player.distance_to(point) > float(settings.move_radius) + reach:
		return false
	if not _spatial.visible(point):
		return false
	return _spatial.line_clear(slot.ai.pos, point)


func locked(slot: Dictionary, settings: Dictionary = {}, reach: float = -1.0) -> Dictionary:
	var id := int(slot.ai.target)
	if id < 0:
		return {}
	var enemy := _characters.find_enemy(id)
	return enemy if not enemy.is_empty() and eligible(slot, enemy, settings, reach) else {}


func targets(_slot: Dictionary) -> Array:
	return _characters.enemies().duplicate()


func distance_to(slot: Dictionary, target: Dictionary) -> float:
	return Vector2(slot.ai.pos).distance_to(target.pos)


func choose(slot: Dictionary, phase: String = "chase", settings: Dictionary = {},
	reach: float = -1.0) -> Dictionary:
	var origin: Vector2 = slot.ai.pos
	if reach < 0.0:
		reach = attack_range(slot)
	if settings.is_empty():
		settings = config(slot)
	var candidates: Array = []
	var available := targets(slot)
	for enemy in available:
		if not eligible(slot, enemy, settings, reach):
			continue
		var distance := distance_to(slot, enemy)
		if phase == "attack" and distance > reach:
			continue
		# Full enemy snapshots let future rules use entirely different selection algorithms.
		# Targeting.select() deep-copies the whole context before a rule sees it, so the
		# shallow record here only carries the query fields and the ID used for validation.
		var candidate: Dictionary = enemy.duplicate()
		candidate.distance = distance
		candidate.in_range = distance <= reach
		candidates.append(candidate)
	var context := {
		"phase": phase,
		"origin": origin,
		"player": _characters.player_position(),
		"pet": slot.duplicate(),
		"elapsed": _state.get("elapsed", 0.0),
		"current_target": slot.ai.target,
		"candidates": candidates,
		"tie_break": settings.tie_break,
		"distance_epsilon": settings.distance_epsilon
	}
	var selected := Targeting.select(settings.targeting_template, context)
	if selected < 0:
		return {}
	var chosen := _characters.find_enemy(selected)
	if chosen.is_empty() or not eligible(slot, chosen, settings, reach):
		return {}
	return chosen if phase != "attack" or distance_to(slot, chosen) <= reach else {}
