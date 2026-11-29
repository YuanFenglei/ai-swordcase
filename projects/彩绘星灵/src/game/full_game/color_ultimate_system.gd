extends RefCounted
## Per-colour cooldowns use the run's simulation, never a scene timer.
const Rules = preload("res://full_game/color_ultimate_rules.gd")
const Attacks = preload("res://full_game/color_ultimate_attacks.gd")
const C = preload("res://full_game/catalog.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const PetAI = preload("res://full_game/pet_ai.gd")


static func tick(state: Dictionary, dt: float, spatial: Spatial, damage: Callable) -> void:
	Attacks.tick_field(state, dt, spatial, damage)
	if not _has_unlock(state.upgrades):
		return
	var sources := _sources(state)
	var cooldowns: Dictionary = state.get("color_ultimate_cooldowns", {})
	for color in sources:
		var id: String = Rules.IDS[color]
		var remaining := float(cooldowns.get(id, Rules.INTERVAL)) - dt
		cooldowns[id] = 0.0 if remaining <= Rules.EPSILON else remaining
	if not cooldowns.is_empty():
		state.color_ultimate_cooldowns = cooldowns


static func release_ready(state: Dictionary, characters: Characters, spatial: Spatial,
	damage: Callable, cast: Signal) -> void:
	var cooldowns: Dictionary = state.get("color_ultimate_cooldowns", {})
	if not cooldowns.values().has(0.0):
		return
	var sources := _sources(state)
	for color in Rules.IDS.size():
		var id: String = Rules.IDS[color]
		if not sources.has(color) or float(cooldowns.get(id, Rules.INTERVAL)) > 0.0:
			continue
		cooldowns[id] = Rules.INTERVAL
		var source: Dictionary = sources[color]
		state.color_ultimate_round = int(state.get("color_ultimate_round", 0)) + 1
		var payload := Attacks.release(state, spatial, damage, color, int(source.id),
			characters.source_position(source), PetAI.facing(source))
		cast.emit(payload)


static func _has_unlock(upgrades: Dictionary) -> bool:
	for id in Rules.IDS:
		if int(upgrades.get(id, 0)) > 0:
			return true
	return false


static func _sources(state: Dictionary) -> Dictionary:
	var result := {}
	for slot in state.slots:
		var color := int(C.SPECIES[slot.species].color)
		if color < 0 or color >= Rules.IDS.size() or int(slot.id) <= 0:
			continue
		if int(state.upgrades.get(Rules.IDS[color], 0)) <= 0:
			continue
		if not result.has(color) or int(slot.id) < int(result[color].id):
			result[color] = slot
	return result
