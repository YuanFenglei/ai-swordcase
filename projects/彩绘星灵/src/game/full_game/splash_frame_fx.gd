extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Transient flight and ring fronts. Permanent dye is sampled on the planet.
const Frames = preload("res://full_game/splash_frames.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")
const FrameShader = preload("res://full_game/splash_frames.gdshader")
var nodes: Dictionary = {}
var counts: Dictionary = {}
var materials: Dictionary = {}
var world: Node3D
var subdivisions := 2
var flight := preload("res://full_game/splash_flight_fx.gd").new()


func setup(owner_world: Node3D) -> void:
	var _startup_span := StartupTrace.scope("splash_frame_fx.gd:setup")
	world = owner_world
	for id in Frames.config.pools.ring:
		var entry: Dictionary = Frames.config.assets[id]
		var material := ShaderMaterial.new()
		material.shader = FrameShader
		material.set_shader_parameter("atlas", load(entry.atlas))
		material.set_shader_parameter("grid", Vector2(entry.columns, entry.rows))
		material.set_shader_parameter("frame_size", Vector2(entry.frame_size[0], entry.frame_size[1]))
		world.style.register_environment(material)
		materials[id] = material


func update(effects: Array, settings: Dictionary) -> void:
	var _startup_span := StartupTrace.scope("splash_frame_fx.gd:update")
	flight.update(world, effects)
	var wanted := {}
	subdivisions = 1 if settings.low_fx else 2
	for effect in effects:
		if effect.has("spray"):
			continue
		if effect.get("brush") != "ring" or effect.age <= 0.10 or effect.age >= Motion.draw_time(effect):
			continue
		var key := str(effect.stamp_id)
		wanted[key] = true
		var id := Frames.asset(effect)
		var node := _node(key, id)
		var frame := Frames.frame(effect, id)
		var signature := hash([effect.age, subdivisions, world.read_model.surfaces.generation])
		node.material_override.set_shader_parameter("reduce_flash", settings.reduce_flash)
		if node.get_meta("geometry_signature", -1) == signature:
			continue
		node.set_meta("geometry_signature", signature)
		node.material_override.render_priority = 81
		node.material_override.set_shader_parameter("frame_index", frame)
		var wave := _ring_front(effect)
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		counts[key] = 0
		_draw(mesh, wave, id, 0, key)
		if counts[key] > 0:
			mesh.surface_end()
			node.mesh = mesh
		node.visible = counts[key] > 0
	for key in nodes.keys():
		if not wanted.has(key):
			world.style.environment_materials.erase(nodes[key].material_override)
			nodes[key].queue_free()
			nodes.erase(key)
			counts.erase(key)


func _draw(mesh: ImmediateMesh, effect: Dictionary, id: String, part: int, batch: String) -> void:
	var color: Color = C.COLORS[int(effect.color)]
	# UV projection is affine; evaluate its basis once instead of per mesh vertex.
	var projection := Frames.projection(effect, id, part)
	var edge := 0.5 / float(subdivisions)
	for cell in effect.cells:
		# A cell appears only after the same contact clock has reached it.
		if Motion.arrival(effect, cell) > float(effect.age):
			continue
		for y in subdivisions:
			for x in subdivisions:
				var corner: Vector2 = cell - Vector2.ONE * 0.25 + Vector2(x, y) * edge
				_patch(mesh, corner, edge, color, projection)
		counts[batch] += 1


func _node(key: String, id: String) -> MeshInstance3D:
	if not nodes.has(key):
		var node := MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override = materials[id].duplicate()
		world.style.register_environment(node.material_override)
		world.add_child(node)
		nodes[key] = node
	return nodes[key]


## Full reconstruction oracle for the legacy footprint/save regression tests.
func _deposits(data: Dictionary) -> Array:
	var _startup_span := StartupTrace.scope("splash_frame_fx.gd:_deposits")
	var result: Array = []
	var stamps: Dictionary = data.paint.get("stamps", {})
	var retained := {}
	# One pass over the authoritative local stacks replaces a scan of every historical footprint.
	for tile in data.ground.values():
		var layers: Array = tile.layers if tile.has("layers") else [{"stamp_id": tile.get("stamp_id", "")}]
		for layer in layers.size():
			# A legacy flat top is opaque; its underlying snapshot is retained but not drawn.
			if layer < layers.size() - 1 and not layers.back().has("stamp_id"):
				continue
			var id: String = str(layers[layer].get("stamp_id", ""))
			if not stamps.has(id):
				continue
			var key := id + ":" + str(layer)
			if not retained.has(key):
				retained[key] = []
			retained[key].append(tile.pos)
	var releases: Array = stamps.values()
	releases.sort_custom(func(a: Dictionary, b: Dictionary):
		if not is_equal_approx(float(a.started), float(b.started)):
			return float(a.started) < float(b.started)
		return str(a.stamp_id) < str(b.stamp_id))
	for stamp in releases:
		for layer in 2:
			var key := str(stamp.stamp_id) + ":" + str(layer)
			if not retained.has(key):
				continue
			var effect: Dictionary = stamp.duplicate()
			effect.age = maxf(0.0, float(data.elapsed) - float(effect.started))
			effect.deposit_life = 1.0
			effect.deposited = true
			effect.layer = layer
			effect.cells = retained[key]
			effect.geometry_key = hash([effect.cells, effect.pos, effect.direction, effect.mods,
				effect.active, effect.brush, effect.color])
			result.append(effect)
	return result


func _ring_front(release: Dictionary) -> Dictionary:
	var effect := release.duplicate(true)
	var g := C.geometry(effect.brush, effect.mods, effect.active)
	var progress := clampf((effect.age - 0.10) / (Motion.draw_time(effect) - 0.10), 0, 1)
	var radius := float(g.ring_radius) * progress
	effect.visual_radius = maxf(0.10, radius + float(g.ring_width))
	effect.deposit_life = 1.0
	effect.cells = []
	var center := Motion.world_point(effect, Frames.local_center(effect))
	var extent := ceili((radius + float(g.ring_width)) * float(g.scale) * 2.0)
	for x in range(-extent, extent + 1):
		for y in range(-extent, extent + 1):
			var point := center + Vector2(x, y) * 0.5
			var distance := Motion.local_point(effect, point).distance_to(Frames.local_center(effect))
			if absf(distance - radius) <= float(g.ring_width) and world.read_model.line_clear(effect.pos, point):
				effect.cells.append(point)
	return effect


func _patch(mesh: ImmediateMesh, corner: Vector2, edge: float, color: Color,
	projection: Transform2D) -> void:
	for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		var point: Vector2 = corner + offset * edge
		mesh.surface_set_uv(projection * point)
		mesh.surface_set_color(color)
		var up: Vector3 = world.normal(point)
		mesh.surface_set_normal(up)
		mesh.surface_add_vertex(world.position_on(point, 0.09))
