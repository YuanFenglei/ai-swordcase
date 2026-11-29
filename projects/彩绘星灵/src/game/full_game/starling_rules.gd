extends RefCounted
## Pure progression plans used by automatic growth; free harmonization is still pending.
## Returns plans; the character authority applies instance changes after revalidation.
const C = preload("res://full_game/catalog.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const EVOLUTION_COST := [12, 24]
const RECIPES := [{"a": "fox", "b": "bird", "result": "fusion"}]


## Admission only: automatic growth checks every roster member each step without building
## the full offer (two attack profiles and a slot copy). evolution() reports the same flag.
static func can_evolve(slot: Dictionary, fragments: Array, allowed: bool) -> bool:
	if slot.is_empty() or not allowed or int(slot.stage) >= C.STAGE_POWER.size():
		return false
	var color := int(C.SPECIES[slot.species].color)
	return int(fragments[color]) >= int(EVOLUTION_COST[int(slot.stage) - 1])


static func evolution(slot: Dictionary, fragments: Array, upgrades: Dictionary, allowed: bool) -> Dictionary:
	if slot.is_empty():
		return {}
	var stage := int(slot.stage)
	var color := int(C.SPECIES[slot.species].color)
	var maximum := stage >= C.STAGE_POWER.size()
	var cost := 0 if maximum else int(EVOLUTION_COST[stage - 1])
	var next_stage := mini(stage + 1, C.STAGE_POWER.size())
	var current := Attributes.ordinary(slot, upgrades)
	var next := slot.duplicate(true)
	next.stage = next_stage
	var future := Attributes.ordinary(next, upgrades)
	return {
		"id": int(slot.id), "stage": stage, "next_stage": next_stage,
		"color": color, "cost": cost, "owned": int(fragments[color]),
		"missing": maxi(0, cost - int(fragments[color])), "maximum": maximum,
		"available": can_evolve(slot, fragments, allowed),
		"damage": current.damage, "next_damage": future.damage,
		"dot": current.dot, "next_dot": future.dot,
		"skill_interval": Attributes.skill_interval(stage),
		"next_skill_interval": Attributes.skill_interval(next_stage),
		"skill_area_scale": Attributes.skill_area_scale(stage),
		"next_skill_area_scale": Attributes.skill_area_scale(next_stage)
	}


static func harmonization(first: Dictionary, second: Dictionary, upgrades: Dictionary) -> Dictionary:
	if first.is_empty() or second.is_empty() or int(first.id) == int(second.id):
		return {}
	for recipe in RECIPES:
		var direct: bool = first.species == recipe.a and second.species == recipe.b
		var reverse: bool = first.species == recipe.b and second.species == recipe.a
		if not direct and not reverse:
			continue
		var stage := mini(maxi(int(first.stage), int(second.stage)), C.STAGE_POWER.size())
		var output := Attributes.ordinary({"species": recipe.result, "stage": stage}, upgrades)
		return {
			"first_id": int(first.id), "second_id": int(second.id),
			"first_species": first.species, "second_species": second.species,
			"species": recipe.result, "stage": stage, "used": first.used or second.used,
			"first": Attributes.ordinary(first, upgrades),
			"second": Attributes.ordinary(second, upgrades), "output": output,
			"ring_inapplicable": int(upgrades.get("ring", 0)) > 0,
			"has_near_bonus": float(output.near_bonus) > 0
		}
	return {}


static func harmonizations(slots: Array, upgrades: Dictionary) -> Array:
	var result: Array = []
	for first in slots:
		for second in slots:
			# Keep the established fox + bird display order; no duplicate reverse choices.
			if first.species != "fox" or second.species != "bird":
				continue
			var offer := harmonization(first, second, upgrades)
			if not offer.is_empty():
				offer.slots_before = slots.size()
				offer.slots_after = slots.size() - 1
				result.append(offer)
	return result
