extends RefCounted
## In-flight brush records must be safe to resume before the candidate is attached.
const Records = preload("res://full_game/save_records.gd")
const Numbers = preload("res://full_game/combat_save.gd")
const BRUSHES := ["circle", "horizontal", "vertical", "triple", "bucket", "ring"]


static func valid(state: Dictionary) -> bool:
	for effect in state.effects:
		if not effect is Dictionary or not Records.point(effect.get("pos")):
			return false
		if not Numbers.number(effect.get("life"), 0, Records.LIMIT):
			return false
		if effect.get("kind", "brush") not in ["brush", "enemy_trace"]:
			return false
		if effect.get("kind", "brush") == "enemy_trace":
			var trace: Variant = effect.get("trace")
			if not trace is Dictionary:
				return false
			if not Numbers.valid({"next_id": state.next_id, "hazards": [trace]}):
				return false
		elif not brush(effect):
			return false
	return true


static func brush(effect: Dictionary, retained: bool = false) -> bool:
	if effect.has("visual_variant") and not Records.integer(effect.visual_variant):
		return false
	if effect.get("brush") not in BRUSHES or not effect.get("active") is bool:
		return false
	for key in ["direction", "target"]:
		if not Records.point(effect.get(key)):
			return false
	for key in ["age", "instant", "dot", "paint_life", "near_bonus"]:
		if not Numbers.number(effect.get(key), 0, Records.LIMIT):
			return false
	if not Records.integer(effect.get("color"), 0, 5) or not Records.integer(effect.get("source"), -1):
		return false
	if not Records.integer(effect.get("round")) or not effect.get("mods") is Dictionary:
		return false
	for value in effect.mods.values():
		if not (value is bool or Numbers.number(value, -Records.LIMIT, Records.LIMIT)):
			return false
	if not effect.get("cells") is Array or not effect.get("hits") is Array:
		return false
	if not Records.integer(effect.get("cursor"), 0, effect.cells.size()):
		return false
	for point in effect.cells:
		if not Records.point(point):
			return false
	for id in effect.hits:
		if not Records.integer(id, 1):
			return false
	if effect.has("spray") and not _spray_valid(effect, retained):
		return false
	return _feedback_valid(effect)


static func _spray_valid(effect: Dictionary, retained: bool) -> bool:
	const Shape = preload("res://full_game/spray_shape.gd")
	if not Shape.valid(effect.spray):
		return false
	if int(effect.spray.kind) != Shape.LOB:
		return true
	for key in ["ball", "gravity", "velocity"]:
		if not _vector(effect.get(key)):
			return false
	if effect.has("landed"):
		if not Numbers.number(effect.landed, 0, 3.0):
			return false
		if not retained:
			return _vector(effect.get("normal")) and effect.get("landing_surface") is String
	return true


static func _feedback_valid(effect: Dictionary) -> bool:
	var impacts: Variant = effect.get("impacts", [])
	var flights: Variant = effect.get("flights", {})
	if not impacts is Array or impacts.size() > 12 or not flights is Dictionary or flights.size() > 3:
		return false
	for hit in impacts:
		if not hit is Dictionary or not hit.get("surface") is String or not Records.point(hit.get("cell")):
			return false
		if not _vector(hit.get("position")) or not _vector(hit.get("normal")):
			return false
		if not is_equal_approx(hit.normal.length_squared(), 1.0) or not Records.point(hit.get("uv")):
			return false
		if not Numbers.number(hit.get("at"), 0, Records.LIMIT) or not Records.integer(hit.get("part"), 0, 2):
			return false
		if not Records.integer(hit.get("actor"), -Records.LIMIT):
			return false
	for key in flights:
		var plan: Variant = flights[key]
		if key not in ["0", "1", "2"] or not plan is Dictionary or not Records.point(plan.get("point")):
			return false
		if not _vector(plan.get("end")) or not Numbers.number(plan.get("travel"), 0, 1):
			return false
	return true


static func _vector(value: Variant) -> bool:
	return value is Vector3 and value.is_finite() and value.length() < 100000.0
