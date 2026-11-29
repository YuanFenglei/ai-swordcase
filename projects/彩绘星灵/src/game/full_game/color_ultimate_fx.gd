extends Node3D
## Transient wet pigment sampled on the caller's simulation clock; never writes ground paint.

const Catalog = preload("res://full_game/catalog.gd")
const PIGMENT = preload("res://full_game/color_ultimate_fx.gdshader")
const STROKE_MASKS = preload("res://full_game/art/颜料攻击/ground_masks.png")
const MAX_STAMPS := 72
const MAX_POINTS := 6
const STRAND := 0
const DROP := 1
const SPLAT := 2
const WASH := 3
const SWIRL := 4


class Cast:
	var view: MultiMeshInstance3D
	var origin: Vector2
	var center: Vector2
	var points: Array[Vector2] = []
	var radius: float
	var started: float
	var duration: float
	var hits: int
	var pigment: Color


var _world: Node3D
var _quad: QuadMesh
var _material: ShaderMaterial
var _terrain_for_wash: RefCounted
var _casts: Dictionary[int, Cast] = {}
var _cursor := 0
var _clock := -INF
var _dirty := true
var _low_effects := false
var _reduced_flash := false


func setup(world: Node3D) -> void:
	_world = world
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_quad.subdivide_width = 5
	_quad.subdivide_depth = 4
	_material = ShaderMaterial.new()
	_material.shader = PIGMENT
	_material.set_shader_parameter("stroke_masks", STROKE_MASKS)
	_material.set_shader_parameter("planet_center", world.global_position)
	_material.set_shader_parameter("reduce_flash", _reduced_flash)


func set_quality(low_effects: bool, reduced_flash: bool) -> void:
	if _low_effects != low_effects or _reduced_flash != reduced_flash:
		_low_effects = low_effects
		_reduced_flash = reduced_flash
		if _material != null:
			_material.set_shader_parameter("reduce_flash", reduced_flash)
		_dirty = true


func play(payload: Dictionary, elapsed: float) -> void:
	var color := int(payload.get("color", -1))
	if not is_instance_valid(_world) or color < 0 or color > 2:
		return
	var terrain: RefCounted = _world.read_model.surfaces.terrain
	if terrain != _terrain_for_wash:
		_terrain_for_wash = terrain
		_material.set_shader_parameter("terrain_heights", ImageTexture.create_from_image(terrain.height_image()))
	_drop(color)
	var cast := Cast.new()
	cast.origin = payload.get("origin", Vector2.ZERO)
	cast.center = payload.get("center", cast.origin)
	cast.radius = maxf(float(payload.get("radius", 0.0)), 0.0)
	cast.started = elapsed
	cast.duration = [0.96, float(payload.get("duration", 4.0)), 0.88][color]
	cast.hits = int(payload.get("hits", 0))
	cast.pigment = Catalog.COLORS[color]
	# Always keep the red cast center even when a crowded cast exceeds the stamp budget.
	if color == 0:
		cast.points.append(cast.center)
	for point in payload.get("points", []):
		if point is Vector2 and (color != 0 or not cast.center.is_equal_approx(point)):
			cast.points.append(point)
		if cast.points.size() == MAX_POINTS:
			break
	if cast.points.is_empty():
		cast.points.append(cast.center)
	cast.view = _new_batch()
	_casts[color] = cast
	_dirty = true


func tick(elapsed: float) -> void:
	if not is_instance_valid(_world) or (not _dirty and elapsed == _clock):
		return
	_clock = elapsed
	_dirty = false
	for color in _casts.keys():
		var cast := _casts[color]
		var age := maxf(0.0, elapsed - cast.started)
		if age >= cast.duration:
			_drop(color)
			continue
		_cursor = 0
		match color:
			0:
				_red(cast, age)
			1:
				_gold(cast, age)
			2:
				_blue(cast, age)
		cast.view.multimesh.visible_instance_count = _cursor


func reset() -> void:
	for color in _casts.keys():
		_drop(color)
	_clock = -INF
	_dirty = true


func clear_yellow() -> void:
	_drop(1)


func _drop(color: int) -> void:
	var cast: Cast = _casts.get(color)
	if cast != null:
		remove_child(cast.view)
		cast.view.queue_free()
		_casts.erase(color)


func _new_batch() -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.use_custom_data = true
	mesh.mesh = _quad
	mesh.instance_count = MAX_STAMPS
	mesh.visible_instance_count = 0
	batch.multimesh = mesh
	batch.material_override = _material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return batch


func _red(cast: Cast, age: float) -> void:
	var mesh := cast.view.multimesh
	if cast.radius > 0.0:
		# Compensate for the empty margins of the actual broken-ring frame.
		var scale := cast.radius * (0.87 + 0.13 * smoothstep(0.16, 0.45, age))
		var wash := _ink_frame(cast.center, Vector3(scale * 3.14, scale * 2.12, 0.19), 0.61, 0.0)
		var alpha := _fade(age - 0.12, 0.24, 0.39, cast.duration - 0.12)
		_stamp(mesh, wash, _ink(cast.pigment, alpha * 0.59), WASH, 0.36)
	for i in cast.points.size():
		_red_drop(cast, i, age - float(i) * 0.037)


func _red_drop(cast: Cast, index: int, age: float) -> void:
	var point := cast.points[index]
	var angle := index * 2.4 + 0.42
	var fall := clampf(age / 0.26, 0.0, 1.0)
	var drift := Vector2.from_angle(angle) * (1.0 - fall) * 1.4
	var lift := lerpf(7.0, 0.58, fall * fall)
	var drop := _ink_frame(point + drift, Vector3(3.35, 1.25, lift), angle, 0.86)
	var mesh := cast.view.multimesh
	var alpha := _fade(age, 0.075, 0.21, 0.31)
	_stamp(mesh, drop, _ink(cast.pigment, alpha * 0.96), DROP)
	if not _low_effects:
		var tail := _ink_frame(point + drift * 1.45, Vector3(1.8, 0.68, lift + 1.4), angle + 0.19, 0.88)
		_stamp(mesh, tail, _ink(cast.pigment, alpha * (1.0 - fall) * 0.61), DROP)
	var splat_age := age - 0.24
	var spread := lerpf(0.56, 1.0, smoothstep(0.0, 0.24, splat_age))
	var splat := _ink_frame(point, Vector3(4.5 * spread, 2.81 * spread, 0.24), angle, 0.0)
	var puddle := _fade(splat_age, 0.12, 0.22, 0.58)
	_stamp(mesh, splat, _ink(cast.pigment, puddle * 0.86), SPLAT, 1.0 - smoothstep(0.11, 0.51, splat_age))


func _gold(cast: Cast, age: float) -> void:
	var alpha := _fade(age, 0.17, cast.duration - 0.34, cast.duration)
	var arms := 2 if _low_effects else 3
	var spin := age * (0.84 if _reduced_flash else 1.23)
	for arm in arms:
		_gold_arm(cast, float(arm) * TAU / arms - spin, alpha)
	var core := _ink_frame(cast.center, Vector3(3.1, 2.25, 0.25), -spin, 0.0)
	_stamp(cast.view.multimesh, core, _ink(cast.pigment, alpha * 0.54), SPLAT, 0.44)


func _gold_arm(cast: Cast, angle: float, alpha: float) -> void:
	var steps := 5 if _low_effects else 8
	var previous := _gold_point(cast, angle, 0.0)
	for step in range(1, steps + 1):
		var ratio := float(step) / steps
		var current := _gold_point(cast, angle, ratio)
		var width := 0.88 + sin(ratio * PI) * 1.0 + ratio * 0.88
		var ink := _ink(cast.pigment, alpha * (0.44 + 0.39 * sin(ratio * PI * 0.78)))
		_strand(cast.view.multimesh, previous, current, width, ink, SWIRL)
		previous = current


func _gold_point(cast: Cast, angle: float, ratio: float) -> Vector3:
	var curve := angle + 2.92 * ratio + 0.12 * sin(angle * 3.0 + ratio * 6.0)
	var offset := Vector2.from_angle(curve) * cast.radius * lerpf(0.13, 0.91, ratio)
	return _surface(cast.center + offset, 0.25 + (1.0 - ratio) * 0.40)


func _blue(cast: Cast, age: float) -> void:
	var previous := cast.origin
	for i in cast.points.size():
		var point := cast.points[i]
		var delayed := age - float(i) * 0.032
		var alpha := _fade(delayed, 0.09, 0.32, cast.duration - float(i) * 0.032)
		_blue_link(cast, previous, point, alpha)
		if i < cast.hits:
			var spray := _ink_frame(point, Vector3(2.55, 1.74, 0.71), float(i) * 1.46, 0.52)
			_stamp(cast.view.multimesh, spray, _ink(cast.pigment, alpha * 0.92), SPLAT, 0.73)
		previous = point


func _blue_link(cast: Cast, start: Vector2, end: Vector2, alpha: float) -> void:
	var offset := end - start
	if alpha <= 0.0 or offset.length_squared() < 0.0001:
		return
	var side := offset.normalized().orthogonal() * minf(offset.length() * 0.16, 0.76)
	var previous := _surface(start, 0.54)
	var steps := 3 if _low_effects else 5
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var zigzag := side * sin(t * 23.0 + start.x) * sin(t * PI)
		var current := _surface(start.lerp(end, t) + zigzag, 0.54 + sin(t * PI) * 0.32)
		var width := 1.06 + sin(t * 8.0 + end.y) * 0.28
		_strand(cast.view.multimesh, previous, current, width, _ink(cast.pigment, alpha * 0.96), STRAND)
		previous = current


func _surface(point: Vector2, lift: float) -> Vector3:
	return _world.position_on(point, lift)


func _ink_frame(point: Vector2, size: Vector3, angle: float, tilt: float) -> Transform3D:
	var up: Vector3 = _world.read_model.surfaces.terrain.surface_normal(_world.normal(point))
	var across := Vector3.BACK.cross(up).normalized()
	if across.is_zero_approx():
		across = Vector3.RIGHT
	var tangent := across.rotated(up, angle)
	var x := tangent.lerp(-up, tilt).normalized()
	var y := up.cross(tangent).normalized()
	return Transform3D(Basis(x * size.x, y * size.y, x.cross(y)), _surface(point, size.z))


func _strand(mesh: MultiMesh, start: Vector3, end: Vector3, width: float, ink: Color, shape: int) -> void:
	var segment := end - start
	var middle := (start + end) * 0.5
	var x := segment.normalized()
	var y := middle.normalized().cross(x).normalized()
	if x.is_zero_approx() or y.is_zero_approx():
		return
	var frame := Basis(segment * 1.39, y * width, x.cross(y))
	_stamp(mesh, Transform3D(frame, middle), ink, shape, 0.55)


func _stamp(mesh: MultiMesh, pose: Transform3D, ink: Color, shape: int, wetness: float = 1.0) -> void:
	if ink.a <= 0.001 or _cursor >= MAX_STAMPS:
		return
	mesh.set_instance_transform(_cursor, pose)
	mesh.set_instance_color(_cursor, ink)
	mesh.set_instance_custom_data(_cursor, Color(float(shape) / 8.0, wetness, 0.0, 1.0))
	_cursor += 1


func _fade(age: float, rise: float, hold: float, end: float) -> float:
	return smoothstep(0.0, rise, age) * (1.0 - smoothstep(hold, end, age))


func _ink(color: Color, alpha: float) -> Color:
	return Color(color, alpha * (0.68 if _reduced_flash else 1.0))
