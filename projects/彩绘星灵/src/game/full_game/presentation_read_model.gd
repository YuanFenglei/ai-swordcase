extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Rendering receives detached records and read-only capabilities, never the simulation object.
const NodeActivation = preload("res://full_game/node_activation.gd")
const Geometry = preload("res://full_game/spatial_geometry.gd")
var data: Dictionary = {}
var portal: Dictionary = {}
var settings: Dictionary = {}
var ground_revision := 0
var changed_cells: Dictionary = {}
var rebuild_ground := true
var world_radius := 50.0
var surfaces: RefCounted
var snapshot_provider: Callable
var collision_provider: Callable
var collision_stamp: Callable


func _init(snapshot: Callable, collision: Callable, stamp: Callable) -> void:
	snapshot_provider = snapshot
	collision_provider = collision
	collision_stamp = stamp
	capture()


func capture() -> void:
	var _startup_span := StartupTrace.scope("presentation_read_model.gd:capture")
	var value: Dictionary = snapshot_provider.call()
	if value.get("full", true):
		rebuild_ground = true
		changed_cells.clear()
	for key in value.get("changed_cells", []):
		changed_cells[key] = true
	data = value.data
	portal = value.get("portal", {})
	settings = value.settings
	ground_revision = value.ground_revision
	world_radius = value.radius
	surfaces = value.surfaces


func sample(point: Vector2) -> Dictionary:
	return data.get("ground", {}).get("%d,%d" % [floori(point.x / 0.5), floori(point.y / 0.5)], {})


func line_clear(start: Vector2, end: Vector2) -> bool:
	return (Geometry.line_clear(data.get("node", {}).get("obstacles", []), start, end)
		and surfaces.terrain.rocks_clear(start, end))


func source_position(slot: Dictionary) -> Vector2:
	return slot.get("ai", {}).get("pos", data.get("player", Vector2.ZERO))


func available_node(node: Dictionary) -> bool:
	return NodeActivation.available(node, int(data.get("planet_clears", 0)))
