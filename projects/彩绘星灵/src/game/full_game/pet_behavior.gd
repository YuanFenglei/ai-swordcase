extends RefCounted
## Configuration and effective per-instance values; no simulation or display writes.
const Targeting = preload("res://full_game/pet_targeting.gd")
const ATTACK_RANGE := 10.0
const OVERRIDE_FIELDS := [
	"move_radius_bonus", "attack_range_multiplier", "targeting_template", "tie_break"
]


static func number(value: Variant, minimum: float, maximum: float) -> bool:
	return (
		(value is float or value is int)
		and is_finite(float(value))
		and float(value) >= minimum
		and float(value) <= maximum
	)


static func stage_values(value: Variant, count: int, minimum: float, maximum: float) -> bool:
	if not value is Array or value.size() != count:
		return false
	for entry in value:
		if not number(entry, minimum, maximum):
			return false
	return true


static func validate(info: Dictionary, stage_count: int) -> String:
	if not info.get("behavior") is Dictionary:
		return "missing behavior"
	var config: Dictionary = info.behavior
	if not stage_values(config.get("move_radius_by_stage"), stage_count, 0.5, 12.0):
		return "move_radius_by_stage needs %d values in [0.5,12]" % stage_count
	if not stage_values(info.attack.get("range_stage_multipliers"), stage_count, 0.1, 4.0):
		return "range_stage_multipliers needs %d values in [0.1,4]" % stage_count
	for key in ["home_radius", "move_speed", "think_interval", "distance_epsilon"]:
		var bounds: Dictionary = {
			"home_radius": [0.1, 12.0],
			"move_speed": [0.1, 30.0],
			"think_interval": [0.01, 2.0],
			"distance_epsilon": [0.0, 0.1]
		}
		if not number(config.get(key), bounds[key][0], bounds[key][1]):
			return "invalid " + key
	if (
		not config.get("targeting_template") is String
		or not Targeting.templates.has(config.targeting_template)
	):
		return "unknown targeting template"
	if config.get("tie_break") not in Targeting.TIE_BREAKS:
		return "unknown tie break"
	for radius in config.move_radius_by_stage:
		if float(config.home_radius) > float(radius):
			return "home_radius exceeds movement radius"
	for multiplier in info.attack.range_stage_multipliers:
		if float(info.attack.range) * float(multiplier) > 13.0:
			return "stage attack range exceeds 13"
	return ""


static func valid_override(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if key not in OVERRIDE_FIELDS:
			return false
	if value.has("move_radius_bonus") and not number(value.move_radius_bonus, 0, 8):
		return false
	if value.has("attack_range_multiplier") and not number(value.attack_range_multiplier, 0.1, 4):
		return false
	if (
		value.has("targeting_template")
		and (
			not value.targeting_template is String
			or not Targeting.templates.has(value.targeting_template)
		)
	):
		return false
	if value.has("tie_break") and value.tie_break not in Targeting.TIE_BREAKS:
		return false
	return true


static func effective(info: Dictionary, slot: Dictionary) -> Dictionary:
	var config: Dictionary = info.behavior.duplicate(true)
	var stage := clampi(int(slot.stage), 1, config.move_radius_by_stage.size()) - 1
	var overrides: Dictionary = slot.get("behavior_override", {})
	config.move_radius = minf(
		12.0,
		float(config.move_radius_by_stage[stage]) + float(overrides.get("move_radius_bonus", 0.0))
	)
	# Old range overrides still load, but all species and stages now share one fixed reach.
	config.attack_range = ATTACK_RANGE
	config.targeting_template = overrides.get("targeting_template", config.targeting_template)
	config.tie_break = overrides.get("tie_break", config.tie_break)
	return config
