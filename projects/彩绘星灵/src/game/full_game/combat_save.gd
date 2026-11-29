extends RefCounted
## Validate only the additive combat schema before accepting a v3 checkpoint.
const Config = preload("res://full_game/enemy_config.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const KINDS := ["fan", "heavy_fan", "dash", "shot", "stamp", "gap_ring"]


static func number(value: Variant, minimum: float, maximum: float) -> bool:
	return (
		(value is int or value is float)
		and is_finite(float(value))
		and value >= minimum
		and value <= maximum
	)


static func point(value: Variant) -> bool:
	return value is Vector2 and is_finite(value.x) and is_finite(value.y)


static func valid(data: Dictionary) -> bool:
	if not number(data.get("next_id"), 0, 9007199254740991):
		return false
	if data.has("boss_type") and data.boss_type not in Config.BOSSES:
		return false
	if not data.get("enemies", []) is Array:
		return false
	for enemy in data.get("enemies", []):
		if not enemy is Dictionary:
			return false
		if not number(enemy.get("grace", 0.0), 0.0, Entry.EXIT_TIME):
			return false
		if enemy.has("dormant") and not enemy.dormant is bool:
			return false
		if enemy.has("entering") and not enemy.entering is bool:
			return false
	if not data.get("hazards", []) is Array or data.get("hazards", []).size() > 3:
		return false
	var ids: Array = []
	for attack in data.get("hazards", []):
		if not attack is Dictionary or attack.get("kind", "") not in KINDS:
			return false
		for key in ["origin", "target", "direction"]:
			if not point(attack.get(key)):
				return false
		if attack.direction.length_squared() < 0.9 or attack.direction.length_squared() > 1.1:
			return false
		for key in ["hit", "resolved"]:
			if not attack.get(key) is bool:
				return false
		for key in ["id", "owner"]:
			if (
				not number(attack.get(key), 1, data.next_id)
				or floor(float(attack[key])) != float(attack[key])
			):
				return false
		if attack.id in ids:
			return false
		ids.append(attack.id)
		for key in [
			"delay", "duration", "recover", "radius", "width", "range", "angle", "gap", "speed"
		]:
			if not number(attack.get(key), 0.01, 32):
				return false
		if not number(attack.get("age"), 0, float(attack.delay) + float(attack.duration) + 1):
			return false
		if not attack.get("escape") is Array or attack.escape.size() > 80:
			return false
		for position in attack.escape:
			if not point(position):
				return false
	return true
