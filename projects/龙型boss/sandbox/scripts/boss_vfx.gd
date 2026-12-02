extends Node3D

# The attachment inherits the imported rig's scale. Draw the effects in world
# units and use attachments for positions, so hot-swapping a clip needs no offsets.
var mouth: BoneAttachment3D
var neck: BoneAttachment3D
var tail: BoneAttachment3D
var pelvis: BoneAttachment3D
var _skeleton: Skeleton3D
var _origins := {}
var ground := Marker3D.new()
var _camera: Camera3D
var _environment: Environment
var _base_ambient: Color
var _base_fog: Color
var _options: Dictionary
var _seen := {}
var _charge: MeshInstance3D
var _strike: MeshInstance3D
var _ring: MeshInstance3D
var _inner_ring: MeshInstance3D
var _bolts: Array[MeshInstance3D] = []
var _sparks: Array[MeshInstance3D] = []
var _cold := false

func setup(skeleton: Skeleton3D, camera: Camera3D, environment: Environment, options: Dictionary) -> void:
	_camera = camera
	_skeleton = skeleton
	_environment = environment
	_base_ambient = environment.ambient_light_color
	_base_fog = environment.fog_light_color
	_options = options
	mouth = _attach(skeleton, "Bip001 Head", "MouthSocket")
	neck = _attach(skeleton, "Bip001 Neck2", "NeckSocket")
	tail = _attach(skeleton, "Bone28", "TailSocket")
	pelvis = _attach(skeleton, "Bip001 Pelvis", "RootSocket")
	ground.name = "ImpactPoint"
	add_child(ground)
	_charge = _torus(Color("#ffda7c"), 0.66, 0.77)
	_strike = _torus(Color("#ff7050"), 0.70, 1.0)
	_ring = _torus(Color("#a98aff"), 0.94, 1.0)
	_inner_ring = _torus(Color("#83eaff"), 0.89, 0.94)
	for i in 6:
		var segment := CylinderMesh.new()
		segment.top_radius = 0.065 if i < 4 else 0.037
		segment.bottom_radius = segment.top_radius * 0.72
		segment.height = 1
		segment.radial_segments = 6
		_bolts.append(_mesh(segment, Color("#c6c2ff") if i < 4 else Color("#68deff")))
	if _options.get("fine_sparks", false):
		for i in 6:
			var filament := CylinderMesh.new()
			filament.top_radius = 0.022
			filament.bottom_radius = 0.017
			filament.height = 1.0
			filament.radial_segments = 5
			_sparks.append(_mesh(filament, Color("#a4e9ff")))


func _attach(skeleton: Skeleton3D, bone: String, label: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = label
	skeleton.add_child(attachment)
	attachment.bone_name = bone
	return attachment


func _torus(color: Color, inner: float, outer: float) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = inner
	shape.outer_radius = outer
	shape.rings = 48
	shape.ring_segments = 8
	return _mesh(shape, color)


func _mesh(shape: Mesh, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.25
	instance.material_override = mat
	instance.mesh = shape
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.hide()
	return instance


func reset_clip() -> void:
	_seen.clear()
	_origins.clear()


func on_event(kind: String) -> void:
	_seen[kind] = true
	_origins.erase(kind)


func sample_events(settings: Dictionary, frame: int) -> void:
	reset_clip()
	for event: Dictionary in settings.get("events", []):
		if int(event.frame) <= frame:
			on_event(event.type)


func _age(settings: Dictionary, kind: String, frame: int) -> int:
	if not _seen.has(kind):
		return -1
	var age := -1
	for event: Dictionary in settings.get("events", []):
		if event.type == kind and int(event.frame) <= frame:
			age = frame - int(event.frame)
	return age


func display_pose(layer: String, settings: Dictionary, frame: int, hit: bool) -> void:
	var enabled := bool(_options.enabled)
	var cold := enabled and layer == "P2_Enrage"
	if _cold != cold:
		_cold = cold
		_environment.ambient_light_color = Color("#889af7") if cold else _base_ambient
		_environment.fog_light_color = Color("#283452") if cold else _base_fog
	var effects := enabled and bool(_options.get("attachments", true))
	var head_position := _socket_position(mouth)
	var aim := (head_position - _socket_position(neck)).normalized()
	var point := head_position + aim
	if settings.get("socket") == "tail":
		point = _socket_position(tail)
	var shock := _age(settings, "shockwave", frame)
	var impact := _age(settings, "impact", frame)
	var lightning := _age(settings, "lightning", frame)
	var charge := _age(settings, "charge", frame)
	# A strike stays at the world-space landing point while the caster moves.
	for kind: String in ["shockwave", "impact", "lightning"]:
		if _seen.has(kind) and not _origins.has(kind):
			var origin := _socket_position(pelvis) if kind == "shockwave" else point
			_origins[kind] = Vector3(origin.x, 0.04, origin.z)
	ground.global_position = _origins.get("shockwave", _origins.get("impact", Vector3(point.x, 0.04, point.z)))
	var windup := settings.has("socket") and frame <= int(settings.windup_end_frame)
	_charge.visible = effects and (windup or (charge >= 0 and charge < 17))
	_strike.visible = effects and hit
	for circle in [_charge, _strike]:
		if circle.visible:
			circle.global_position = point
			circle.global_basis = _camera.global_basis * Basis(Vector3.RIGHT, PI / 2)
			circle.scale *= Vector3.ONE * (1.35 + 0.24 * sin(frame * 0.6))
	var wave_age := shock if shock >= 0 else impact
	_ring.visible = effects and wave_age >= 0 and wave_age < 24
	_inner_ring.visible = _ring.visible and wave_age < 18
	if _ring.visible:
		var radius := (1.2 + 0.56 * wave_age) if shock >= 0 else (0.8 + 0.21 * wave_age)
		_ring.global_position = ground.global_position
		_ring.scale = Vector3(radius, 0.8, radius)
		_inner_ring.global_position = ground.global_position + Vector3.UP * 0.18
		_inner_ring.scale = _ring.scale * 0.77
	for beam in _bolts:
		beam.visible = effects and lightning >= 0 and lightning < 10
	if _bolts[0].visible:
		_draw_lightning(_origins.lightning, lightning)
	if not _sparks.is_empty():
		var spark := _age(settings, "spark", frame)
		var pulse := effects and ((cold and frame % 26 < 5) or (spark >= 0 and spark < 8))
		for filament in _sparks:
			filament.visible = pulse
		if pulse:
			var anchors := [head_position + Vector3.UP * 0.55, _socket_position(neck), _socket_position(pelvis)]
			for i in 3:
				var a: Vector3 = anchors[i] + Vector3.UP * 0.5
				var b := a + Vector3(0.18, 0.18 + 0.07 * sin(frame * 1.6 + i), 0.22)
				_segment(_sparks[i * 2], a, b)
				_segment(_sparks[i * 2 + 1], b, a + Vector3(0.36, 0.04, 0.48))
	var jolt := 0.0
	if enabled and _options.get("camera_shake", true):
		for age: int in [shock, lightning, impact]:
			if age >= 0 and age < 9:
				jolt = maxf(jolt, 0.10 * (1.0 - age / 9.0))
	_camera.h_offset = jolt * sin(frame * 2.2)
	_camera.v_offset = jolt * cos(frame * 2.8)


func _socket_position(attachment: BoneAttachment3D) -> Vector3:
	# Manual animation advance can precede the deferred attachment transform notification.
	return _skeleton.to_global(_skeleton.get_bone_global_pose(attachment.bone_idx).origin)


func _draw_lightning(base: Vector3, age: int) -> void:
	var wobble := 0.40 * sin(age * 1.7)
	var points := [Vector3(0.1, 0, 0), Vector3(0.9 + wobble, 2.6, 0.2),
		Vector3(-0.7, 3.7, -0.5), Vector3(0.7 - wobble, 6.9, 0.3), Vector3(-0.8, 10.0, 0)]
	for i in 4:
		_segment(_bolts[i], base + points[i], base + points[i + 1])
	var fork := base + Vector3(1.9, 2.7, -0.6)
	_segment(_bolts[4], base + points[2], fork)
	_segment(_bolts[5], fork, base + Vector3(1.4, 0.7, -1.0))


func _segment(mesh: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var direction := b - a
	mesh.global_position = (a + b) * 0.5
	mesh.global_basis = Basis(Quaternion(Vector3.UP, direction.normalized())).scaled_local(Vector3(1, direction.length(), 1))
