extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Detached surface descriptors; baked geometry resources are shared for mesh generation only.
var identity := ""
var generation := -1
var radius := 50.0
var surfaces: Dictionary = {}
var building_frames: Array[Transform3D] = []
var terrain := preload("res://full_game/planet_terrain.gd").new()


func capture(space: RefCounted) -> void:
	var _startup_span := StartupTrace.scope("surface_read_model.gd:capture")
	identity = space.identity
	generation = space.generation
	radius = space.radius
	terrain = space.terrain
	surfaces = space.surfaces.duplicate(true)
	building_frames = space.building_frames.duplicate()
