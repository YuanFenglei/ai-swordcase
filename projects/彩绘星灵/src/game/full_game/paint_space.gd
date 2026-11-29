extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Scene-independent collision registry. The visible scene is built from these exact surfaces.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const Geometry = preload("res://full_game/paint_geometry.gd")
const SpatialGeometry = preload("res://full_game/spatial_geometry.gd")
const Stele = preload("res://full_game/stele.gd")
const Terrain = preload("res://full_game/planet_terrain.gd")
const Rock = preload("res://full_game/planet_rock.gd")
var terrain := Terrain.new()
# Retained only to validate and migrate old save indices, never displayed by the live registry.
const LEGACY_PARTS := [
	{"name": "底座", "size": Vector3(3, 0.25, 3), "center": Vector3(0, 0.125, 0)},
	{"name": "首层", "size": Vector3(2.8, 1.65, 2.8), "center": Vector3(0, 1.075, 0)},
	{"name": "二层", "size": Vector3(2.6, 1.65, 2.6), "center": Vector3(0, 2.725, 0)},
	{"name": "屋顶", "size": Vector3(3, 0.45, 3), "center": Vector3(0, 3.775, 0)}
]
var surfaces: Dictionary = {}
var geometry_cache: Dictionary = {}
var identity := ""
var generation := 0
var radius := 50.0
var actor_query: Callable
var legacy_geometry := false
# Set only before the first build of a detached legacy save-validation space.
var retired_side_geometry := false
var validate_retired_stands := false
var spatial: Dictionary = {}
var building_frames: Array[Transform3D] = []
const GRID := 8.0


func ensure(run: RefCounted) -> void:
	ensure_state(run.data, run.world_radius)


func ensure_state(state: Dictionary, world_radius: float) -> void:
	var _startup_span := StartupTrace.scope("paint_space.gd:ensure_state")
	var key := str(state.seed) + ":" + str(state.planet)
	if identity == key:
		return
	identity = key
	generation += 1
	radius = world_radius
	terrain = Terrain.new()
	terrain.setup(state, radius)
	surfaces.clear()
	spatial.clear()
	building_frames.clear()
	for node in state.map_nodes:
		_build_node(node)
		_build_district(node)
	_build_rocks()
	for surface in surfaces.values():
		surface.inverse = surface.transform.affine_inverse()
		surface.world_bounds = surface.transform * surface.geometry.bounds
		_index_surface(surface)


func _build_rocks() -> void:
	var rock := Rock.mesh()
	for index in terrain.rock_points.size():
		var point := terrain.rock_points[index]
		building_frames.append(terrain.rock_frames[index])
		_register_mesh("scene:rock:%d" % index, "rock", rock, Transform3D.IDENTITY, terrain.frame(point))


func _index_surface(surface: Dictionary) -> void:
	var box: AABB = surface.world_bounds
	var low := Vector3i((box.position / GRID).floor())
	var high := Vector3i((box.end / GRID).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				if not spatial.has(key):
					spatial[key] = []
				spatial[key].append(surface.id)


func _near_surfaces(start: Vector3, end: Vector3) -> Dictionary:
	var low := Vector3i((start.min(end) / GRID).floor())
	var high := Vector3i((start.max(end) / GRID).floor())
	var found: Dictionary = {}
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				for id in spatial.get(Vector3i(x, y, z), []):
					found[id] = surfaces[id]
	return found


func _build_node(node: Dictionary) -> void:
	building_frames.append(Coordinates.frame(node.pos, radius).affine_inverse())
	for part in 4:
		var id := "node:%d:%d" % [node.id, part]
		surfaces[id] = {"id": id, "node": int(node.id), "part": part,
			"transform": terrain.frame(node.pos), "geometry": _node_geometry(part),
			"color": Color.WHITE, "kind": "house" if legacy_geometry else "stele",
			"label": Stele.LABELS[part], "point": node.pos}


func _node_geometry(part: int) -> RefCounted:
	var key := ("building:" if legacy_geometry else "stele:") + str(part)
	if not geometry_cache.has(key):
		var geometry := Geometry.new()
		if legacy_geometry:
			var box := BoxMesh.new()
			box.size = LEGACY_PARTS[part].size
			var exclusions: Array = [AABB(Vector3(-100, -100, -100), Vector3(200, 100, 200))]
			for other in 4:
				if other != part:
					exclusions.append(AABB(LEGACY_PARTS[other].center - LEGACY_PARTS[other].size * 0.5,
						LEGACY_PARTS[other].size))
			geometry.bake(box.get_mesh_arrays(), Transform3D(Basis.IDENTITY, LEGACY_PARTS[part].center), exclusions)
		else:
			geometry.bake(Stele.arrays(part), Transform3D.IDENTITY)
		geometry_cache[key] = geometry
	return geometry_cache[key]


func _stele(id: String, point: Vector2) -> void:
	building_frames.append(Coordinates.frame(point, radius).affine_inverse())
	for part in 4:
		var surface_id := id + ":" + str(part)
		surfaces[surface_id] = {"id": surface_id, "node": -1, "part": -1,
			"transform": terrain.frame(point), "geometry": _node_geometry(part),
			"color": Color.WHITE, "kind": "stele", "point": point}


func _build_district(node: Dictionary) -> void:
	for side in [-1, 1]:
		if retired_side_geometry:
			var id := "scene:%d:house:%d" % [node.id, side]
			var point: Vector2 = node.pos + Vector2(side * 3.1 - 0.8, 3.0)
			_model(id, "house", point)
		_model("scene:%d:tree:%d" % [node.id, side], "tree", node.pos + Vector2(side * 2.9 - 0.8, 6.0))
	if int(node.id) == 0:
		_model("scene:landing", "tower", Vector2(-3.5, -22.0))
	for i in node.get("obstacles", []).size():
		_model("scene:%d:obstacle:%d" % [node.id, i], "house", node.obstacles[i].pos)
	if not validate_retired_stands:
		return
	# Reconstruct retired surfaces only when validating old saved paint indices.
	for i in node.get("supplies", []).size():
		var box := BoxMesh.new()
		box.size = Vector3(1.05, 0.18, 0.75)
		_register_mesh("scene:%d:stand:%d" % [node.id, i], "stand", box,
			Transform3D(Basis.IDENTITY, Vector3(0, 0.09, 0)),
			terrain.frame(node.supplies[i].pos))


func _model(id: String, kind: String, point: Vector2) -> void:
	if not legacy_geometry and kind in ["house", "tower"]:
		_stele(id, point)
		return
	var scene: PackedScene = load("res://art/small-planets/scale_b_%s.glb" % kind)
	var root := scene.instantiate() as Node3D
	_collect(root, Transform3D.IDENTITY, terrain.frame(point), id, kind)
	root.free()


func _collect(node: Node3D, parent: Transform3D, placement: Transform3D, id: String, key: String) -> void:
	var local := parent * node.transform
	if node is MeshInstance3D:
		_register_mesh(id, key, node.mesh, local, placement, node)
	for child in node.get_children():
		if child is Node3D:
			_collect(child, local, placement, id + ":" + child.name, key + ":" + child.name)


func _register_mesh(id: String, key: String, source: Mesh, local: Transform3D,
	placement: Transform3D, instance: MeshInstance3D = null) -> void:
	for index in source.get_surface_count():
		var cache_key := key + ":" + str(index)
		if not geometry_cache.has(cache_key):
			var geometry := Geometry.new()
			geometry.bake(source.surface_get_arrays(index), local)
			geometry_cache[cache_key] = geometry
		var base := Color("f6d89b") if key == "stand" else Color.WHITE
		if instance != null:
			var mat := instance.get_active_material(index)
			if mat is BaseMaterial3D:
				base = mat.albedo_color
		var surface_id := id + ":" + str(index)
		surfaces[surface_id] = {"id": surface_id, "node": -1, "part": -1, "transform": placement,
			"geometry": geometry_cache[cache_key], "color": base, "kind": key.get_slice(":", 0),
			"point": Coordinates.planar(placement.origin, radius)}


func trace(start: Vector3, end: Vector3, ignored_actor: int = 0, include_actors: bool = true) -> Dictionary:
	var best := terrain.ground_hit(start, end) if not identity.is_empty() else _ground_hit(start, end)
	var distance := start.distance_squared_to(best.position) if not best.is_empty() else INF
	for surface in _near_surfaces(start, end).values():
		if surface.world_bounds.intersects_segment(start, end) == null:
			continue
		var inverse: Transform3D = surface.inverse
		var a: Vector3 = inverse * start
		var b: Vector3 = inverse * end
		var geometry: RefCounted = surface.geometry
		if geometry.bounds.intersects_segment(a, b) == null:
			continue
		var hit: Dictionary = geometry.collision.intersect_segment(a, b)
		if hit.is_empty():
			continue
		var point: Vector3 = surface.transform * hit.position
		var d := start.distance_squared_to(point)
		if d < distance:
			distance = d
			best = {"surface": surface.id, "position": point,
				"normal": (surface.transform.basis * hit.normal).normalized(), "actor": 0}
	if include_actors and actor_query.is_valid():
		var actor_hit: Dictionary = actor_query.call(start, end, ignored_actor)
		if not actor_hit.is_empty() and start.distance_squared_to(actor_hit.position) < distance:
			best = actor_hit
	return best


func _ground_hit(start: Vector3, end: Vector3) -> Dictionary:
	var direction := end - start
	var a := direction.length_squared()
	if a < 0.0000001:
		return {}
	var b := start.dot(direction)
	var c := start.length_squared() - radius * radius
	var discriminant := b * b - a * c
	if discriminant < 0:
		return {}
	var fraction := (-b - sqrt(discriminant)) / a
	if fraction < 0 or fraction > 1:
		return {}
	var point := start + direction * fraction
	return {"surface": "ground", "position": point, "normal": point.normalized(), "actor": 0}


func walk_clear(start: Vector2, end: Vector2, margin: float = SpatialGeometry.WALK_MARGIN) -> bool:
	return SpatialGeometry.buildings_clear(
		building_frames, radius, start, end, margin, true)
