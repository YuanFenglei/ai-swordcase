extends RefCounted
## Three texture families. Read-only contact events; no damage or world-state writes.
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")
const CONTACT_SHADER = preload("res://full_game/paint_contact.gdshader")
const TEXTURES = {
	"burst": preload("res://full_game/art/paint-burst.png"),
	"jet": preload("res://full_game/art/paint-jet.png"),
	"sweep": preload("res://full_game/art/paint-sweep.png")
}
var nodes: Dictionary = {}
var counts: Dictionary = {}
var anchors: Array[Vector2] = []
var cell_divisions := 2


func setup(world: Node3D) -> void:
	for family in TEXTURES:
		var node := MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = CONTACT_SHADER
		mat.set_shader_parameter("atlas", TEXTURES[family])
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)
		nodes[family] = node


func update(world: Node3D, effects: Array, settings: Dictionary) -> void:
	var meshes := {}
	cell_divisions = 1 if settings.low_fx else 2
	anchors.clear()
	for family in nodes:
		nodes[family].material_override.set_shader_parameter("reduce_flash", settings.reduce_flash)
		nodes[family].material_override.set_shader_parameter("low_fx", settings.low_fx)
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		meshes[family] = mesh
		counts[family] = 0
	for effect in effects:
		if not effect.has("age") or effect.get("kind") != "brush" or effect.cells.is_empty():
			continue
		match effect.brush:
			"circle", "triple":
				bursts(world, meshes.burst, effect, settings)
			"vertical":
				jet(world, meshes.jet, effect, settings)
			"horizontal":
				sweep(world, meshes.sweep, effect, settings)
	for family in nodes:
		var mesh: ImmediateMesh = meshes[family]
		if counts[family] == 0:
			# Keep an empty batch valid without a visible dummy triangle.
			for i in 3:
				mesh.surface_set_color(Color.TRANSPARENT)
				mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_end()
		nodes[family].mesh = mesh
		nodes[family].visible = counts[family] > 0


func allowed(effect: Dictionary, point: Vector2) -> bool:
	# Use the clipped authoritative footprint, including obstacles and upgrades.
	for cell in effect.cells:
		if Vector2(cell).distance_squared_to(point) <= 0.13:
			return true
	return false


func bursts(world: Node3D, mesh: ImmediateMesh, effect: Dictionary, settings: Dictionary) -> void:
	var local_centers := C.centers(effect.brush, effect.mods, effect.active)
	var scale := C.brush_scale(effect.mods, bool(effect.active))
	var d: Vector2 = effect.direction
	for center in local_centers:
		var point: Vector2 = effect.pos + (Vector2(-d.y, d.x) * center.x + d * center.y) * scale
		if not allowed(effect, point):
			continue
		var age: float = effect.age - Motion.arrival(effect, point)
		if age < 0 or age >= 0.48:
			continue
		var phase := clampf(age / 0.48, 0.0, 1.0)
		var frame := clampf(phase * 7.0, 0.0, 7.0)
		var colour: Color = C.COLORS[int(effect.color)]
		colour.a = (0.48 if settings.low_fx else 0.58) * (1.0 - smoothstep(0.55, 1.0, phase))
		var g := C.geometry(effect.brush, effect.mods, effect.active)
		var diameter := (
			float(g.radius if effect.brush == "circle" else g.point_radius) * 2.0 * scale
		)
		# A fast press, restrained rebound and settling tail share the existing contact.
		var spread := contact_spread(phase)
		var squash := 1.0 - sin(clampf(phase / 0.30, 0.0, 1.0) * PI) * 0.13
		stamp(
			world,
			mesh,
			effect,
			point,
			d,
			Vector2(diameter * spread, diameter * spread * squash),
			0.16,
			colour,
			frame,
			"burst"
		)


func contact_spread(phase: float) -> float:
	if phase < 0.20:
		return lerpf(0.46, 1.05, smoothstep(0.0, 0.20, phase))
	if phase < 0.42:
		return lerpf(1.05, 0.94, smoothstep(0.20, 0.42, phase))
	return lerpf(0.94, 1.0, smoothstep(0.42, 1.0, phase))


func jet(world: Node3D, mesh: ImmediateMesh, effect: Dictionary, settings: Dictionary) -> void:
	var age: float = effect.age
	if age < 0.10 or age > 0.86:
		return
	var progress := clampf((age - 0.10) / (Motion.draw_time(effect) - 0.10), 0.0, 1.0)
	var scale := C.brush_scale(effect.mods, bool(effect.active))
	var color: Color = C.COLORS[int(effect.color)]
	color.a = 1.0 - smoothstep(0.62, 0.86, age)
	var start := Motion.tip(effect, 0.0)
	var end := start
	# Stop the stream at the first clipped sample rather than drawing through walls.
	for i in range(17):
		var point := Motion.tip(effect, progress * float(i) / 16.0)
		if not allowed(effect, point):
			break
		end = point
	var length := start.distance_to(end)
	if length < 0.06:
		return
	var frame := clampf((age - 0.10) / 0.025, 0.0, 3.0)
	if age > 0.50:
		frame = 4
	if age > Motion.DRAW_TIME:
		frame = clampf(5.0 + (age - Motion.DRAW_TIME) / 0.24 * 3.0, 5.0, 7.0)
	# One continuous ribbon, with a narrow turbulent strand only in the full mode.
	color.a *= 0.70
	stamp(
		world,
		mesh,
		effect,
		(start + end) * 0.5,
		effect.direction,
		Vector2(length, 2.4 * scale),
		0.12,
		color,
		frame,
		"jet"
	)
	if not settings.low_fx and length > 1.0:
		var side := Vector2(-effect.direction.y, effect.direction.x)
		color.a *= 0.38
		stamp(
			world,
			mesh,
			effect,
			(start + end) * 0.5 + side * 0.10 * scale,
			effect.direction,
			Vector2(length, 1.1 * scale),
			0.14,
			color,
			2.0,
			"jet"
		)


func sweep(world: Node3D, mesh: ImmediateMesh, effect: Dictionary, settings: Dictionary) -> void:
	var age: float = effect.age
	var progress := clampf((age - 0.10) / (Motion.draw_time(effect) - 0.10), 0.0, 1.0)
	var count := 3 if settings.low_fx else 8
	var scale := C.brush_scale(effect.mods, bool(effect.active))
	for i in count:
		var trail_age := float(i) * 0.025
		var sampled := progress - trail_age / (Motion.draw_time(effect) - 0.10)
		if sampled < 0 or age < 0.10 or age > 0.84 + trail_age:
			continue
		var point := Motion.tip(effect, sampled)
		if not allowed(effect, point):
			continue
		var direction := (
			(
				Motion.tip(effect, minf(sampled + 0.01, 1.0))
				- Motion.tip(effect, maxf(sampled - 0.01, 0.0))
			)
			. normalized()
		)
		var color: Color = C.COLORS[int(effect.color)]
		color.a = (
			0.54
			* (1.0 - float(i) / float(count + 1))
			* (1.0 - smoothstep(Motion.draw_time(effect), 0.92, age))
		)
		var frame := clampf((age - 0.10) / 0.08 + trail_age * 10.0, 0.0, 7.0)
		var pressure := sweep_pressure(sampled)
		stamp(
			world,
			mesh,
			effect,
			point,
			direction,
			Vector2((0.70 + 0.55 * pressure) * scale, (1.2 + 1.4 * pressure) * scale),
			0.14,
			color,
			frame,
			"sweep"
		)


func sweep_pressure(progress: float) -> float:
	return smoothstep(0.0, 0.16, progress) * (1.0 - smoothstep(0.76, 1.0, progress))


func stamp(
	world: Node3D,
	mesh: ImmediateMesh,
	effect: Dictionary,
	point: Vector2,
	direction: Vector2,
	size: Vector2,
	height: float,
	color: Color,
	frame: float,
	family: String
) -> void:
	var forward := (
		direction.normalized() if direction.length_squared() > 0.000001 else Vector2.RIGHT
	)
	var side := Vector2(forward.y, -forward.x)
	var corners: Array[Vector2] = []
	for uv in [Vector2.ZERO, Vector2(0, 1), Vector2.ONE, Vector2(1, 0)]:
		corners.append(point + forward * (uv.x - 0.5) * size.x + side * (0.5 - uv.y) * size.y)
	var vertices := 0
	# Clip every patch to real half-metre cells, including wall-cut holes. Quarter cells
	# keep triangle interiors above the curved surface and preserve fine brush marks.
	var bound := size.length() * 0.5 + 0.36
	for cell in effect.cells:
		if Vector2(cell).distance_squared_to(point) > bound * bound:
			continue
		var edge := 0.5 / float(cell_divisions)
		for y in cell_divisions:
			for x in cell_divisions:
				var minimum := Vector2(cell) - Vector2(0.25, 0.25) + Vector2(x, y) * edge
				var polygon := corners.duplicate()
				polygon = clip_axis(polygon, 0, minimum.x, true)
				polygon = clip_axis(polygon, 0, minimum.x + edge, false)
				polygon = clip_axis(polygon, 1, minimum.y, true)
				polygon = clip_axis(polygon, 1, minimum.y + edge, false)
				for i in range(1, polygon.size() - 1):
					for vertex in [polygon[0], polygon[i], polygon[i + 1]]:
						var local: Vector2 = vertex - point
						mesh.surface_set_uv(
							Vector2(
								local.dot(forward) / size.x + 0.5, 0.5 - local.dot(side) / size.y
							)
						)
						mesh.surface_set_uv2(
							Vector2(frame, 1.0 if effect.brush == "circle" else 0.0)
						)
						mesh.surface_set_color(color)
						mesh.surface_set_normal(world.normal(vertex))
						mesh.surface_add_vertex(world.position_on(vertex, height))
						vertices += 1
	if vertices > 0:
		counts[family] += 1
		anchors.append(point)


func clip_axis(
	polygon: Array[Vector2], axis: int, limit: float, keep_greater: bool
) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if polygon.is_empty():
		return result
	var previous := polygon[-1]
	var previous_inside := previous[axis] >= limit if keep_greater else previous[axis] <= limit
	for current in polygon:
		var current_inside := current[axis] >= limit if keep_greater else current[axis] <= limit
		if current_inside != previous_inside:
			var amount := (limit - previous[axis]) / (current[axis] - previous[axis])
			result.append(previous.lerp(current, amount))
		if current_inside:
			result.append(current)
		previous = current
		previous_inside = current_inside
	return result
