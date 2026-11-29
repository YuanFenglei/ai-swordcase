extends RefCounted
## Optional local paint diagnostics. No observer is attached during normal play.
var paint: RefCounted
var history: Dictionary = {}
var changed: Dictionary = {}
var sequence := 0
var generation := 0


func attach(source: RefCounted) -> void:
	if paint != null and paint.ground_cell_changed.is_connected(record):
		paint.ground_cell_changed.disconnect(record)
	paint = source
	history.clear()
	changed.clear()
	sequence = 0
	generation += 1
	for key in paint.data.ground:
		for layer in paint.data.ground[key].layers:
			append_layer(key, layer)
	paint.ground_cell_changed.connect(record)


func append_layer(key: String, layer: Dictionary) -> void:
	var stack: Array = history.get(key, [])
	var id: String = layer.get("stamp_id", "")
	if not id.is_empty():
		stack = stack.filter(func(old): return old.get("stamp_id", "") != id)
	elif not stack.is_empty() and stack.back() == layer:
		stack.pop_back()
	stack.append(layer.duplicate())
	if stack.size() > 4:
		stack.pop_front()
	history[key] = stack


func record(key: String, tile: Dictionary) -> void:
	sequence += 1
	changed[key] = true
	if tile.is_empty():
		history.erase(key)
	else:
		append_layer(key, tile.layers.back())


func areas() -> Array:
	var six := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for tile in paint.data.ground.values():
		var theta: float = tile.pos.length() / paint.world_radius
		var weight := absf(sin(theta)) / theta if theta > 0.000001 else 1.0
		six[int(tile.color)] += 0.25 * weight
	for id in paint.data.paint.surfaces:
		var geom: RefCounted = paint.space.surfaces[id].geometry
		var colors: Dictionary = paint.data.paint.surfaces[id].colors
		for key in colors:
			six[int(colors[key])] += geom.weights[int(key)]
	return six


func registered_area() -> float:
	var total: float = 4.0 * PI * paint.world_radius * paint.world_radius
	for surface in paint.space.surfaces.values():
		total += surface.geometry.area
	return total


func capture(full: bool) -> Dictionary:
	var cells := {}
	var stamps := {}
	var four := {}
	var keys: Array = paint.data.ground.keys() if full else changed.keys()
	for key in keys:
		var tile: Dictionary = paint.data.ground.get(key, {})
		cells[key] = tile.duplicate(true)
		four[key] = history.get(key, []).duplicate(true)
		for layer in tile.get("layers", []):
			var id: String = layer.get("stamp_id", "")
			if not id.is_empty() and not stamps.has(id):
				stamps[id] = paint.data.paint.stamps[id].duplicate(true)
	changed.clear()
	return {"full": full, "generation": generation, "sequence": sequence, "cells": cells,
		"stamps": stamps, "four": four, "areas": areas(),
		"registered_area": registered_area(), "clock": paint.data.elapsed,
		"surfaces": paint.data.paint.surfaces.duplicate(true)}
