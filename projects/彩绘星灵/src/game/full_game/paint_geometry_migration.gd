extends RefCounted
## v1 building samples -> v2 stele samples. Runs on detached, already validated candidates.
const Space = preload("res://full_game/paint_space.gd")
const VERSION := 2


static func prepare(state: Dictionary) -> void:
	if int(state.paint.get("surface_geometry", 1)) == VERSION:
		return
	if state.paint.surfaces.is_empty():
		state.paint.surface_geometry = VERSION
		return
	# Only local sample positions/normals and stable IDs are read below. The radius
	# sets unused world transforms, so no planet radius or save state is changed.
	var old := Space.new()
	old.legacy_geometry = true
	old.ensure_state(state, 1200.0)
	var current := Space.new()
	current.ensure_state(state, 1200.0)
	var result := {}
	var mappings := {}
	for id in current.surfaces:
		var target: Dictionary = current.surfaces[id]
		if target.kind != "stele":
			if state.paint.surfaces.has(id):
				result[id] = state.paint.surfaces[id].duplicate(true)
			continue
		var sources: Array = []
		var prefix: String = str(id).rsplit(":", true, 1)[0]
		for previous in old.surfaces.values():
			if (int(target.node) >= 0 and previous.id == id
				or int(target.node) < 0 and str(previous.id).begins_with(prefix + ":")):
				sources.append(previous)
		var record := _remap(target, sources, state.paint.surfaces, mappings)
		if not record.colors.is_empty():
			result[id] = record
	state.paint.surfaces = result
	state.paint.surface_geometry = VERSION


static func _remap(target: Dictionary, sources: Array, records: Dictionary, mappings: Dictionary) -> Dictionary:
	var result := {"colors": {}, "revision": 0}
	var active := false
	for source in sources:
		active = active or records.has(source.id)
		if records.has(source.id):
			result.revision = maxi(result.revision, int(records[source.id].revision))
	if not active:
		return result
	var key := str(target.geometry.get_instance_id())
	for source in sources:
		key += ":" + str(source.geometry.get_instance_id())
	if not mappings.has(key):
		mappings[key] = _mapping(target.geometry, sources)
	var mapping: Array = mappings[key]
	for index in mapping.size():
		var nearest: Vector2i = mapping[index]
		if nearest.x < 0:
			continue
		var colors: Dictionary = records.get(sources[nearest.x].id, {}).get("colors", {})
		if colors.has(str(nearest.y)):
			result.colors[str(index)] = colors[str(nearest.y)]
	return result


static func _mapping(target: RefCounted, sources: Array) -> Array:
	var result: Array = []
	if sources.is_empty():
		return result
	var bounds: AABB = sources[0].geometry.bounds
	for source in sources:
		bounds = bounds.merge(source.geometry.bounds)
	for index in target.positions.size():
		var ratio: Vector3 = (target.positions[index] - target.bounds.position) / target.bounds.size
		var point := bounds.position + ratio * bounds.size
		var best := INF
		var nearest := Vector2i(-1, -1)
		for source_index in sources.size():
			var geometry: RefCounted = sources[source_index].geometry
			var candidates: Array = geometry.nearby(point, 0.8)
			# Legacy bases omit the roof hidden by the old upper storey. Map those
			# newly exposed ledges to this same source part, never to painted-only samples.
			if candidates.is_empty():
				candidates.assign(range(geometry.positions.size()))
			for sample in candidates:
				var distance: float = geometry.positions[sample].distance_squared_to(point)
				distance += (1.0 - geometry.normals[sample].dot(target.normals[index])) * 0.3
				if distance < best:
					best = distance
					nearest = Vector2i(source_index, sample)
		result.append(nearest)
	return result
