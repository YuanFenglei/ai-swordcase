extends RefCounted
## Bounded session-only presentation state, sampled only from accepted spherical motion.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const FlowerMesh = preload("res://full_game/flower_trail_mesh.gd")
const CAPACITY := 144
const SPACING := 1.05
const MAX_STEP := 0.85
const GROW_SECONDS := 0.42
const GRID_SIZE := 2.0
const BLOOM_MARGIN := 0.23
const PETAL_TINTS := [Color.WHITE, Color(1, 0.90, 0.62), Color(1, 0.76, 0.82), Color(1, 0.81, 0.65)]

var _world: Node3D
var _terrain: Image
var _radius := 50.0
var _batch: MultiMesh
var _rng := RandomNumberGenerator.new()
var _carry := 0.0
var _next := 0
var _age := 0.0
var _growing: Dictionary = {}
var _blockers: Dictionary = {}
var _revision := -1


func setup(world: Node3D, radius: float, terrain: Image) -> void:
	_world = world
	_radius = radius
	_terrain = terrain
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.mesh = FlowerMesh.build()
	_batch.instance_count = CAPACITY
	_batch.visible_instance_count = 0
	# One persistent draw batch; indexed inserts and growth do not rebuild its mesh.
	var node := MultiMeshInstance3D.new()
	node.name = "FlowerTrail"
	node.multimesh = _batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material: ShaderMaterial = world.style.surface(Color.WHITE, false).duplicate()
	material.set_shader_parameter("use_vertex_color", true)
	# These blooms carry the player's colour even on unrecovered ground.
	node.material_override = material
	world.add_child(node)
	reset()


func reset() -> void:
	_carry = 0.0
	_next = 0
	_age = 0.0
	_growing.clear()
	_blockers.clear()
	_revision = -1
	_rng.seed = 6794215
	if _batch != null:
		_batch.visible_instance_count = 0


func grow(delta: float) -> void:
	if _batch == null:
		return
	# Keep the clock small even in long sessions. Only an actively growing bloom
	# touches an instance transform; settled flowers make no per-frame CPU work.
	if _growing.is_empty():
		_age = 0.0
		return
	_age += delta
	for slot in _growing.keys():
		var record: Array = _growing[slot]
		var t := minf((_age - float(record[1])) / GROW_SECONDS, 1.0)
		_show(slot, record[0], t)
		if t >= 1.0:
			_growing.erase(slot)


func walk(start: Vector3, finish: Vector3) -> void:
	if _batch == null or start.distance_squared_to(finish) < 0.00000001:
		return
	var initial := start.normalized()
	var final := finish.normalized()
	var arc := initial.angle_to(final) * _radius
	if arc > MAX_STEP:
		# A discontinuous reposition never paints a connecting trail.
		_carry = 0.0
		return
	if _carry + arc < SPACING:
		_carry += arc
		return
	var normal := initial.slerp(final, (SPACING - _carry) / arc).normalized()
	_carry = _carry + arc - SPACING
	var side := initial.cross(final).normalized()
	_plant(normal, side)


func _plant(normal: Vector3, side: Vector3) -> void:
	_sync_blockers()
	var sign_side := -1.0 if _rng.randf() < 0.5 else 1.0
	for i in 4:
		var offset := _rng.randf_range(0.26, 0.60) + (0.42 if i >= 2 else 0.0)
		var up := (normal + side * sign_side * offset / _radius).normalized()
		var point := Coordinates.planar(up, _radius)
		if not _is_blocked(point) and not _is_painted_water(up):
			_sprout(up, side)
			return
		sign_side = -sign_side


func _sprout(up: Vector3, side: Vector3) -> void:
	var back := (side - up * side.dot(up)).normalized()
	var size := _rng.randf_range(0.84, 1.16)
	var basis := Basis(up.cross(back), up, back).rotated(up, _rng.randf_range(0.0, TAU))
	var height: float = _world.read_model.surfaces.terrain.height(up)
	var pose := Transform3D(basis.scaled(Vector3.ONE * size), up * (_radius + height + 0.018))
	_growing[_next] = [pose, _age]
	_batch.set_instance_color(_next, PETAL_TINTS[_rng.randi_range(0, PETAL_TINTS.size() - 1)])
	_show(_next, pose, 0.0)
	if _batch.visible_instance_count < CAPACITY:
		_batch.visible_instance_count += 1
	_next = (_next + 1) % CAPACITY


func _show(slot: int, pose: Transform3D, t: float) -> void:
	var grow_y := lerpf(0.10, 1.0, smoothstep(0.0, 0.78, t))
	var open := lerpf(0.20, 1.0, smoothstep(0.30, 1.0, t))
	var scaled := pose.basis * Basis.from_scale(Vector3(open, grow_y, open))
	_batch.set_instance_transform(slot, Transform3D(scaled, pose.origin))


func _sync_blockers() -> void:
	if _revision == _world.static_revision:
		return
	_revision = _world.static_revision
	_blockers.clear()
	for child in _world.static_root.get_children():
		if child.is_queued_for_deletion():
			continue
		var decor: Node = child.get_node_or_null("SpringDecorMesh")
		if decor != null:
			var footprints: PackedVector3Array = decor.get_meta("flower_clearance", PackedVector3Array())
			for footprint in footprints:
				_block(Vector2(footprint.x, footprint.y), footprint.z)
	for item in _world.read_model.surfaces.surfaces.values():
		var bounds: AABB = item.geometry.bounds
		var transform: Transform3D = item.transform
		var mid := Coordinates.planar(transform * bounds.get_center(), _radius)
		_block(mid, Vector2(bounds.size.x, bounds.size.z).length() * 0.5)
	for region in _world.district.templates(_world):
		var origin: Vector2 = region.pos
		# Match the preset creek strip drawn by World._build_static().
		for segment in 17:
			var p := Vector2(float(segment) - 8.0, sin(float(segment) * 0.55) * 1.2 + 3.0)
			_block(origin + p, 0.68)
	var current: Dictionary = _world.read_model.data.get("node", {})
	if not current.is_empty():
		_block(current.get("rest_pos", current.pos), 2.5)


func _block(center: Vector2, radius: float) -> void:
	var margin := radius + BLOOM_MARGIN
	var low := _cell(center - Vector2.ONE * margin)
	var high := _cell(center + Vector2.ONE * margin)
	var footprint := Vector3(center.x, center.y, margin * margin)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			if not _blockers.has(cell):
				_blockers[cell] = []
			_blockers[cell].append(footprint)


func _is_blocked(point: Vector2) -> bool:
	for extent in _blockers.get(_cell(point), []):
		if point.distance_squared_to(Vector2(extent.x, extent.y)) <= extent.z:
			return true
	return false


func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / GRID_SIZE), floori(point.y / GRID_SIZE))


func _is_painted_water(up: Vector3) -> bool:
	if _terrain == null or _terrain.is_empty() or absf(up.z) >= 0.96:
		return false
	# The landscape is an image, not physics water. Exclude nearby turquoise
	# pixels using the same UV axes as ground.gdshader; mixed banks are best effort.
	var u := atan2(-up.y, up.x) / TAU + 0.5
	var v := acos(clampf(up.z, -1.0, 1.0)) / PI
	var width := _terrain.get_width()
	var height := _terrain.get_height()
	var px := floori(u * width)
	var py := floori(v * height)
	var reach := mini(4, ceili(BLOOM_MARGIN * width / (TAU * _radius * sin(v * PI))))
	for y in range(-1, 2):
		for x in range(-reach, reach + 1):
			var pixel := _terrain.get_pixel(posmod(px + x, width), clampi(py + y, 0, height - 1))
			# The illustrated stream is mint-green, not a saturated blue.
			if pixel.b > pixel.r - 0.095 and pixel.g > pixel.r + 0.07:
				return true
	return false
