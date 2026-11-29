extends RefCounted
const State = preload("res://full_game/paint_state.gd")
const Stamps = preload("res://full_game/paint_stamps.gd")
const C = preload("res://full_game/catalog.gd")
const GeometryMigration = preload("res://full_game/paint_geometry_migration.gd")


static func vector(value: Variant) -> bool:
	return value is Vector3 and value.is_finite() and value.length() < 100000.0


static func number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum


static func colors(record: Variant, maximum: int) -> bool:
	if not record is Dictionary or not record.get("colors") is Dictionary:
		return false
	if not number(record.get("revision"), 0, 9007199254740991):
		return false
	if not record.get("wet", {}) is Dictionary:
		return false
	for key in record.get("wet", {}):
		if not record.colors.has(key) or not number(record.wet[key], 0, 9007199254740991):
			return false
	for key in record.colors:
		if not str(key).is_valid_int() or int(key) < 0 or int(key) >= maximum:
			return false
		var color: Variant = record.colors[key]
		if not number(color, 0, 5) or floor(float(color)) != float(color):
			return false
	return true


static func valid(state: Dictionary) -> bool:
	if not state.has("paint"):
		return true
	var p: Variant = state.paint
	if not p is Dictionary or p.get("version") != State.VERSION:
		return false
	if p.has("surface_geometry"):
		# JSON restores numbers as floats; compare exact numeric versions, never truncate.
		if not number(p.surface_geometry, 1, GeometryMigration.VERSION):
			return false
		if p.surface_geometry != 1 and p.surface_geometry != GeometryMigration.VERSION:
			return false
	if not p.get("surfaces") is Dictionary or not p.get("bodies") is Dictionary:
		return false
	if not Stamps.valid(p, state.ground):
		return false
	if not number(p.get("next_id"), 1, 9007199254740991) or not number(p.get("accumulator"), 0, 0.1):
		return false
	if floor(float(p.next_id)) != float(p.next_id):
		return false
	if p.has("explosions") and not number(p.explosions, 0, 9007199254740991):
		return false
	for id in p.surfaces:
		if not id is String or not colors(p.surfaces[id], 2000000):
			return false
	for id in p.bodies:
		if not str(id).is_valid_int() or not colors(p.bodies[id], State.BODY_SIZE * State.BODY_SIZE):
			return false
	if not valid_bursts(p.get("bursts", [])):
		return false
	return valid_flight(p)


static func valid_flight(p: Dictionary) -> bool:
	for key in ["projectiles", "droplets"]:
		if not p.get(key) is Array or p[key].size() > 10000:
			return false
		var ids: Array = []
		for item in p[key]:
			if not item is Dictionary or not vector(item.get("pos")) or not vector(item.get("velocity")):
				return false
			if not number(item.get("color"), 0, 5) or not number(item.get("life"), 0, 10):
				return false
			if floor(float(item.color)) != float(item.color):
				return false
			if (not number(item.get("source"), -1, 9007199254740991)
				or not number(item.get("round"), 0, 9007199254740991)):
				return false
			if key == "projectiles" and (not vector(item.get("target")) or not number(item.get("id"), 1, p.next_id)):
				return false
			if key == "droplets" and not vector(item.get("origin")):
				return false
			if key == "projectiles":
				if item.id in ids or int(item.id) >= int(p.next_id):
					return false
				ids.append(item.id)
	return true


static func valid_bursts(events: Variant) -> bool:
	if not events is Array or events.size() > 10000:
		return false
	for event in events:
		if not event is Dictionary or not vector(event.get("position")) or not vector(event.get("normal")):
			return false
		if not number(event.get("id"), 1, 9007199254740991) or not number(event.get("started"), 0, 9007199254740991):
			return false
		if not number(event.get("color"), 0, 5) or not event.get("directions") is Array:
			return false
		if floor(float(event.color)) != float(event.color) or floor(float(event.id)) != float(event.id):
			return false
		if event.directions.size() > 96:
			return false
		for direction in event.directions:
			if not vector(direction):
				return false
	return true


static func valid_geometry(state: Dictionary, space: RefCounted) -> bool:
	if state.is_empty() or not state.has("paint"):
		return true
	for id in state.paint.surfaces:
		if not space.surfaces.has(id):
			return false
		var count: int = space.surfaces[id].geometry.positions.size()
		for key in state.paint.surfaces[id].colors:
			if int(key) >= count:
				return false
	return true


static func has_retired_side_records(state: Dictionary) -> bool:
	for id in state.get("paint", {}).get("surfaces", {}):
		if _is_retired_side(id):
			return true
	return false


static func _is_retired_side(id: String) -> bool:
	var parts := id.split(":", true, 4)
	return parts.size() >= 4 and parts[0] == "scene" and parts[2] == "house" and parts[3] in ["-1", "1"]


static func _retire_supply_masks(state: Dictionary, paint: Dictionary) -> void:
	for node in state.map_nodes:
		var supplies: Array = node.get("supplies", [])
		for i in supplies.size():
			paint.surfaces.erase("scene:%d:stand:%d:0" % [node.id, i])
			paint.bodies.erase(str(-2000000000 - int(node.id) * 8 - int(supplies[i].color)))


static func normalize(state: Dictionary) -> void:
	if state.is_empty() or not state.has("paint"):
		return
	var paint: Dictionary = state.paint
	# The detached schema has already checked the exact historic ID and sample index.
	for id in paint.surfaces.keys():
		if _is_retired_side(id):
			paint.surfaces.erase(id)
	GeometryMigration.prepare(state)
	_retire_supply_masks(state, paint)
	paint.bursts = paint.get("bursts", [])
	for tile in state.get("ground", {}).values():
		if not tile.has("damage_life"):
			var remaining := minf(C.GROUND_DAMAGE_LIFE, float(tile.life))
			if float(tile.life) <= 0.0:
				var age := maxf(0.0, float(state.elapsed) - float(tile.get("wet_at", state.elapsed)))
				remaining = maxf(0.0, C.GROUND_DAMAGE_LIFE - age)
			tile.damage_life = remaining if float(tile.damage) > 0.0 else 0.0
		if float(tile.damage_life) <= 0.0:
			tile.damage = 0.0
		tile.life = 0.0
		for key in ["color", "source", "round"]:
			if tile.has(key):
				tile[key] = int(tile[key])
	for key in ["version", "next_id", "explosions"]:
		if paint.has(key):
			paint[key] = int(paint[key])
	for records in [paint.surfaces, paint.bodies]:
		for record in records.values():
			record.revision = int(record.revision)
			for key in record.colors:
				record.colors[key] = int(record.colors[key])
	State.clear_friendly_bodies(state)
	for effect in state.get("effects", []):
		if effect.get("kind", "brush") == "brush":
			effect.paint_life = 0.0
	for stamp in paint.get("stamps", {}).values():
		stamp.paint_life = 0.0
	Stamps.normalize_layers(state)
	for items in [paint.projectiles, paint.droplets]:
		for item in items:
			for key in ["id", "source", "color", "round"]:
				if item.has(key):
					item[key] = int(item[key])
	for event in paint.get("bursts", []):
		event.id = int(event.id)
		event.color = int(event.color)
