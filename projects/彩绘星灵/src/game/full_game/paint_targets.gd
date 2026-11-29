extends RefCounted
const State = preload("res://full_game/paint_state.gd")
const CACHE_META := &"_paint_target_coverage"


static func reset(paint: RefCounted) -> void:
	if paint.has_meta(CACHE_META):
		paint.remove_meta(CACHE_META)


static func update_progress(paint: RefCounted, space: RefCounted) -> void:
	var cache: Dictionary = paint.get_meta(CACHE_META) if paint.has_meta(CACHE_META) else {}
	var records: Dictionary = paint.data.paint.surfaces
	if not is_same(cache.get("records"), records) or cache.get("generation") != space.generation:
		cache = {"records": records, "generation": space.generation, "parts": {}}
		paint.set_meta(CACHE_META, cache)
	for node in paint.data.map_nodes:
		if node.cleared or not node.locked.is_empty():
			continue
		paint.coverage_changed.emit(int(node.id), coverage(paint, space, node, cache.parts))
	# Coverage is retained for surface diagnostics; proximity alone opens encounters.


static func coverage(paint: RefCounted, space: RefCounted, node: Dictionary, parts: Variant = null) -> float:
	var area := 0.0
	var colored := 0.0
	var color := int(node.schemes[0].color)
	for part in 4:
		var surface: Dictionary = space.surfaces["node:%d:%d" % [node.id, part]]
		area += surface.geometry.area
		if parts == null:
			colored += State.coverage(paint.data, surface, color)
		else:
			colored += _part(paint.data, surface, color, parts)
	return 100.0 * colored / maxf(area, 0.001)


static func _part(state: Dictionary, surface: Dictionary, color: int, parts: Dictionary) -> float:
	var record: Variant = state.paint.surfaces.get(surface.id)
	if record == null:
		parts.erase(surface.id)
		return 0.0
	if not record.has("revision"):
		parts.erase(surface.id)
		return State.coverage(state, surface, color)
	var known: Dictionary = parts.get(surface.id, {})
	if is_same(known.get("record"), record) and known.revision == record.revision and known.color == color:
		if is_same(known.geometry, surface.geometry):
			return known.value
	var value := State.coverage(state, surface, color)
	parts[surface.id] = {"record": record, "revision": record.revision, "geometry": surface.geometry,
		"color": color, "value": value}
	return value
