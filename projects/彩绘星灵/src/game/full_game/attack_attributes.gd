extends RefCounted
## Pure calculations shared by execution, targeting and previews. Never writes instances/config.
const C = preload("res://full_game/catalog.gd")


static func modifiers(source: Dictionary, upgrades: Dictionary) -> Dictionary:
	var result := upgrades.duplicate(true)
	var info: Dictionary = C.SPECIES[source.species]
	result.merge(info.attack.mods, true)
	result.erase("reach")
	result.base_reach = C.PetBehavior.effective(info, source).attack_range
	return result


static func ordinary(source: Dictionary, upgrades: Dictionary) -> Dictionary:
	var info: Dictionary = C.SPECIES[source.species]
	var attack: Dictionary = info.attack
	var stage := clampi(int(source.get("stage", 1)), 1, C.STAGE_POWER.size())
	var power := float(C.STAGE_POWER[stage - 1])
	var factor := power * (1.0 + 0.2 * float(upgrades.get("power", 0)))
	var mods := modifiers(source, upgrades)
	var geometry := C.geometry(info.brush, mods)
	var near := 0.0
	if info.brush != "ring" and int(upgrades.get("near", 0)) > 0:
		near = float(attack.damage) * power * 0.2
	return {
		"damage": float(attack.damage) * factor,
		"dot": float(attack.dot) * factor,
		"interval": float(attack.interval) / (1.0 + 0.1 * float(upgrades.get("haste", 0))),
		"life": 0.0,
		"range": C.target_reach(info.brush, mods, float(mods.base_reach)),
		"near_bonus": near,
		"mods": mods,
		"width": float(geometry.width) * 2.0,
		"length": float(geometry.length) * 2.0
	}


static func skill_interval(stage: int) -> float:
	return C.AUTO_SKILL_INTERVAL - _skill_steps(stage)


static func skill_area_scale(stage: int) -> float:
	return 1.0 + C.ACTIVE_AREA_STEP * _skill_steps(stage)


static func pending_skill_time(source: Dictionary) -> float:
	var interval := skill_interval(int(source.get("stage", 1)))
	return clampf(float(source.get("active_cooldown", interval)), 0.0, interval)


static func _skill_steps(stage: int) -> int:
	return clampi(stage, 1, C.STAGE_POWER.size()) - 1


static func stages(species: String, upgrades: Dictionary) -> Array:
	var result: Array = []
	for stage in range(1, C.STAGE_POWER.size() + 1):
		result.append(ordinary({"species": species, "stage": stage}, upgrades))
	return result
