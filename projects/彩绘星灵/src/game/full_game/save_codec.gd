extends RefCounted
## v3 JSON encoding has explicit vector tags and decimal strings for 64-bit RNG state.
const Numbers = preload("res://full_game/paint_save.gd")


static func encode(value: Variant) -> Variant:
	if value is Vector3:
		return {"_v3": [value.x, value.y, value.z]}
	if value is Vector2:
		return {"_v2": [value.x, value.y]}
	if value is Array:
		var output: Array = []
		for item in value:
			output.append(encode(item))
		return output
	if value is Dictionary:
		var output: Dictionary = {}
		for key in value:
			output[key] = encode(value[key])
		return output
	return value


static func decode(value: Variant) -> Variant:
	if value is Dictionary:
		if value.has("_v3") or value.has("_v2"):
			return _vector(value)
		var output: Dictionary = {}
		for key in value:
			output[key] = decode(value[key])
		return output
	if value is Array:
		var output: Array = []
		for item in value:
			output.append(decode(item))
		return output
	return value


static func _vector(value: Dictionary) -> Variant:
	var dimensions := 3 if value.has("_v3") else 2
	var parts: Variant = value.get("_v3", value.get("_v2"))
	if value.size() != 1 or not parts is Array or parts.size() != dimensions:
		return null
	for part in parts:
		if not Numbers.number(part, -100000, 100000):
			return null
	if dimensions == 3:
		return Vector3(parts[0], parts[1], parts[2])
	return Vector2(parts[0], parts[1])


static func payload(run: Dictionary, checkpoint: Dictionary, profile: Dictionary, settings: Dictionary) -> Dictionary:
	var result := {"version": 3, "run": run.duplicate(true), "checkpoint": checkpoint.duplicate(true),
		"profile": profile.duplicate(true), "settings": settings.duplicate(true)}
	for state in [result.run, result.checkpoint]:
		for key in ["rng", "seed"]:
			if state.has(key):
				state[key] = str(state[key])
	return result
