extends RefCounted
## Two visual layers per authoritative ground cell; snapshots never add damage sources.
const Effects = preload("res://full_game/save_effects.gd")
const Numbers = preload("res://full_game/combat_save.gd")


static func register(data: Dictionary, effect: Dictionary) -> void:
	effect.paint_life = 0.0
	if not data.paint.has("stamps"):
		data.paint.stamps = {}
	var base := "%s:%s:%s:%.6f" % [effect.source, effect.round, effect.visual_variant, data.elapsed]
	effect.stamp_id = base
	var collision := 0
	while data.paint.stamps.has(effect.stamp_id):
		collision += 1
		effect.stamp_id = base + ":" + str(collision)
	var retained := effect.duplicate()
	retained.cells = []
	retained.hits = []
	var stamp := retained.duplicate(true)
	stamp.cursor = 0
	stamp.started = float(data.elapsed)
	data.paint.stamps[effect.stamp_id] = stamp
	_changed(data)


static func layers(tile: Dictionary) -> Array:
	if tile.has("layers"):
		return tile.layers
	var layer := {"color": int(tile.color)}
	if tile.has("stamp_id"):
		layer.stamp_id = tile.stamp_id
	return [layer]


static func overlay(data: Dictionary, previous: Dictionary, tile: Dictionary) -> void:
	var next: Array = layers(previous).duplicate(true) if not previous.is_empty() else []
	var layer := {"color": int(tile.color)}
	var id: String = tile.get("stamp_id", "")
	if not id.is_empty():
		layer.stamp_id = id
		next = next.filter(func(item): return item.get("stamp_id", "") != id)
	elif not next.is_empty() and next.back().get("stamp_id", "") == "" and next.back().color == layer.color:
		next.pop_back()
	next.append(layer)
	while next.size() > 2:
		next.pop_front()
	tile.layers = next
	if not previous.is_empty():
		for old in layers(previous):
			var old_id: String = old.get("stamp_id", "")
			if not next.any(func(item): return item.get("stamp_id", "") == old_id):
				_remove_point(data, old_id, previous.pos)
	for current in next:
		_add_point(data, current.get("stamp_id", ""), tile.pos)


static func remove_cell(data: Dictionary, tile: Dictionary) -> void:
	for layer in layers(tile):
		_remove_point(data, layer.get("stamp_id", ""), tile.pos)


static func _add_point(data: Dictionary, id: String, point: Vector2) -> void:
	var stamps: Dictionary = data.paint.get("stamps", {})
	if stamps.has(id) and not stamps[id].cells.has(point):
		stamps[id].cells.append(point)
		_changed(data)


static func _remove_point(data: Dictionary, id: String, point: Vector2) -> void:
	var stamps: Dictionary = data.paint.get("stamps", {})
	if stamps.has(id) and stamps[id].cells.has(point):
		stamps[id].cells.erase(point)
		_changed(data)
		release_unused(data, id)


static func release_unused(data: Dictionary, id: String) -> void:
	var stamps: Dictionary = data.paint.get("stamps", {})
	if not stamps.has(id) or not stamps[id].cells.is_empty():
		return
	for effect in data.effects:
		if effect.get("stamp_id", "") == id:
			return
	stamps.erase(id)
	_changed(data)


static func _changed(data: Dictionary) -> void:
	data.paint.stamp_revision = int(data.paint.get("stamp_revision", 0)) + 1


static func prune(data: Dictionary) -> void:
	var used := {}
	for effect in data.effects:
		used[effect.get("stamp_id", "")] = true
	for key in data.paint.get("stamps", {}).keys():
		var stamp: Dictionary = data.paint.stamps[key]
		if stamp.cells.is_empty() and not used.has(key):
			data.paint.stamps.erase(key)
			_changed(data)


static func normalize_layers(data: Dictionary) -> void:
	if data.paint.get("layers_version", 0) == 1:
		return
	var revision := int(data.paint.get("stamp_revision", 0))
	var stamps: Dictionary = data.paint.get("stamps", {})
	var legacy := {}
	for key in data.ground:
		if not data.ground[key].has("layers"):
			legacy[key] = true
	var previous := {}
	if not legacy.is_empty():
		var releases: Array = stamps.values()
		releases.sort_custom(func(a, b):
			return str(a.stamp_id) < str(b.stamp_id) if a.started == b.started else a.started < b.started)
		for stamp in releases:
			for point in stamp.cells:
				var key := "%d,%d" % [floori(point.x * 2.0), floori(point.y * 2.0)]
				if legacy.has(key) and data.ground[key].get("stamp_id", "") != stamp.stamp_id:
					previous[key] = {"color": int(stamp.color), "stamp_id": stamp.stamp_id}
	for stamp in stamps.values():
		stamp.cells = []
	var indexed := {}
	for key in data.ground:
		var tile: Dictionary = data.ground[key]
		if legacy.has(key):
			var top: Array = layers(tile)
			tile.layers = [previous[key], top[0]] if previous.has(key) else top
		for layer in tile.layers:
			layer.color = int(layer.color)
			var id: String = layer.get("stamp_id", "")
			if stamps.has(id):
				if not indexed.has(id):
					indexed[id] = {}
				var cell := "%d,%d" % [floori(tile.pos.x * 2.0), floori(tile.pos.y * 2.0)]
				if not indexed[id].has(cell):
					indexed[id][cell] = true
					stamps[id].cells.append(tile.pos)
	prune(data)
	data.paint.layers_version = 1
	data.paint.stamp_revision = revision + 1


static func valid(paint: Dictionary, ground: Dictionary) -> bool:
	var stamps: Variant = paint.get("stamps", {})
	if not stamps is Dictionary or stamps.size() > 10000:
		return false
	if paint.has("layers_version") and not Numbers.number(paint.layers_version, 1, 1):
		return false
	if paint.has("stamp_revision") and (not Numbers.number(paint.stamp_revision, 0, 9007199254740991)
		or floor(float(paint.stamp_revision)) != float(paint.stamp_revision)):
		return false
	for key in stamps:
		var stamp: Variant = stamps[key]
		if not key is String or not stamp is Dictionary or not Effects.brush(stamp, true):
			return false
		if stamp.get("stamp_id") != key or not Numbers.number(stamp.get("started"), 0, 9007199254740991):
			return false
	for tile in ground.values():
		if not tile is Dictionary:
			return false
		if tile.has("stamp_id") and (not tile.stamp_id is String or not stamps.has(tile.stamp_id)):
			return false
		if tile.has("layers") and not _valid_layers(tile, stamps):
			return false
	return _valid_cells(stamps, ground) if paint.get("layers_version", 0) == 1 else true


static func _valid_cells(stamps: Dictionary, ground: Dictionary) -> bool:
	var expected := {}
	for tile in ground.values():
		if not tile.has("layers") or not Numbers.point(tile.get("pos")):
			return false
		for layer in tile.layers:
			var id: String = layer.get("stamp_id", "")
			if stamps.has(id):
				if not expected.has(id):
					expected[id] = {}
				expected[id]["%d,%d" % [floori(tile.pos.x * 2.0), floori(tile.pos.y * 2.0)]] = true
	for id in stamps:
		var wanted: Dictionary = expected.get(id, {})
		var found := {}
		for point in stamps[id].cells:
			var key := "%d,%d" % [floori(point.x * 2.0), floori(point.y * 2.0)]
			if not wanted.has(key) or found.has(key):
				return false
			found[key] = true
		if found.size() != wanted.size():
			return false
	return true


static func _valid_layers(tile: Dictionary, stamps: Dictionary) -> bool:
	if not tile.layers is Array or tile.layers.is_empty() or tile.layers.size() > 2:
		return false
	var used := {}
	for layer in tile.layers:
		if not layer is Dictionary or not Numbers.number(layer.get("color"), 0, 5):
			return false
		if floor(float(layer.color)) != float(layer.color):
			return false
		for key in layer:
			if key not in ["color", "stamp_id"]:
				return false
		if layer.has("stamp_id"):
			var id: Variant = layer.stamp_id
			if not id is String or not stamps.has(id) or used.has(id):
				return false
			if int(stamps[id].color) != int(layer.color):
				return false
			used[id] = true
	var top: Dictionary = tile.layers.back()
	return top.color == tile.get("color", -1) and top.get("stamp_id", "") == tile.get("stamp_id", "")
