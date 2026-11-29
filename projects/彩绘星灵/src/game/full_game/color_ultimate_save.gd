extends RefCounted
## Additive v3 fields are optional in both the run and its checkpoint.
const Rules = preload("res://full_game/color_ultimate_rules.gd")
const R = preload("res://full_game/save_records.gd")
const N = preload("res://full_game/combat_save.gd")


static func valid(state: Dictionary) -> bool:
	for id in Rules.IDS:
		if not R.integer(state.upgrades.get(id, 0), 0, 1):
			return false
	var cooldowns: Variant = state.get("color_ultimate_cooldowns", {})
	if not cooldowns is Dictionary or cooldowns.size() > Rules.IDS.size():
		return false
	for id in cooldowns:
		if id not in Rules.IDS or not N.number(cooldowns[id], 0, Rules.INTERVAL):
			return false
	var round_number: Variant = state.get("color_ultimate_round", 0)
	return R.integer(round_number) and _valid_field(state.get("color_ultimate_field", {}), state, int(round_number))


static func _valid_field(field: Variant, state: Dictionary, round_number: int) -> bool:
	if not field is Dictionary:
		return false
	return field.is_empty() or (R.point(field.get("center")) and R.integer(field.get("source"), 1)
		and R.integer(field.get("planet"), 0, state.planet) and R.integer(field.get("round"), 1, round_number)
		and N.number(field.get("started"), 0, state.elapsed)
		and N.number(field.get("remaining"), 0, Rules.YELLOW_DURATION)
		and R.integer(field.get("pulses"), 0, Rules.YELLOW_PULSES))
