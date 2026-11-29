extends Node3D
## Paper-cut arch and the shared stele progress dial. No gameplay or collision state.
const Style = preload("res://full_game/render_style.gd")
const ActivationRing = preload("res://full_game/stele_activation_ring.gd")
const SIDES := [
	Vector2(-1.0, -0.55), Vector2(-0.70, -1.0), Vector2(0.10, -1.0),
	Vector2(0.62, -1.0), Vector2(1.0, -0.55), Vector2(1.0, 0.55),
	Vector2(0.62, 1.0), Vector2(0.10, 1.0), Vector2(-0.70, 1.0), Vector2(-1.0, 0.55)
]
const PIGMENTS := [
	Color("44645f"), Color("75b7b3"), Color("edc572"), Color("d77e8e"), Color("915468"),
	Color("d77e8e"), Color("edc572"), Color("75b7b3"), Color("5b8e88"), Color("44645f")
]
const ARC_STEPS := 22
const LEG_STEPS := 5
const SPAN := 1.68
const SHOULDER := 1.70

var label: Label3D
var body := Node3D.new()
var ring: ActivationRing
var ink: ShaderMaterial
var gold: ShaderMaterial
var _generation := -1
var _point := Vector2.ZERO
var _strength := -1.0


func setup(style: Style, font: Font) -> void:
	name = "PlanetPortal"
	add_child(body)
	ink = style.surface(Color.WHITE).duplicate() as ShaderMaterial
	ink.set_shader_parameter("use_vertex_color", true)
	gold = style.surface(Color("ffe3a2"), false).duplicate() as ShaderMaterial
	_add_mesh(_ribbon_mesh(), ink, "PaintRibbon")
	_add_mesh(_star_mesh(), gold, "StarInlays")
	label = Label3D.new()
	label.font = font
	label.font_size = 28
	label.pixel_size = 0.012
	label.outline_size = 10
	label.modulate = Color("fff4d7")
	label.outline_modulate = Color("240e16")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 4.20
	label.hide()
	body.add_child(label)


func sync(portal: Dictionary, generation: int, settings: Dictionary, surface: Callable, place: Callable) -> void:
	var point: Vector2 = portal.pos
	if ring == null or point != _point or generation != _generation:
		_point = point
		_generation = generation
		place.call(body, point)
		if ring != null:
			remove_child(ring)
			ring.queue_free()
		ring = ActivationRing.new()
		ring.setup(surface, point)
		add_child(ring)
	var progress := clampf(float(portal.progress), 0.0, 1.0)
	var nearby: bool = portal.nearby
	var quiet := bool(settings.get("reduce_flash", false) or settings.get("low_fx", false))
	ring.set_progress(progress, 0.82 if quiet else (1.0 if nearby else 0.62))
	# Only snapshot progress drives pigment; neither mode emits light, strobes or pulses.
	var strength := progress * (0.24 if quiet else 0.55)
	strength += 0.48 if quiet else (0.38 if nearby else 0.22)
	if not is_equal_approx(strength, _strength):
		_strength = strength
		ink.set_shader_parameter("base_color", Color("c5afbb").lerp(Color.WHITE, strength))
		gold.set_shader_parameter("base_color", Color("e1b877").lerp(Color("fff1c9"), strength))
	var title: String = portal.title
	if label.text != title:
		label.text = title


func _add_mesh(mesh: Mesh, material: Material, part: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = part
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)


func _ribbon_mesh() -> ImmediateMesh:
	var ribbon := ImmediateMesh.new()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in ARC_STEPS + LEG_STEPS * 2:
		for lane in SIDES.size():
			var next := (lane + 1) % SIDES.size()
			var a := _ribbon_point(step, SIDES[lane])
			var b := _ribbon_point(step, SIDES[next])
			var c := _ribbon_point(step + 1, SIDES[next])
			var d := _ribbon_point(step + 1, SIDES[lane])
			var normal := (b - a).cross(d - a).normalized()
			_vertex(ribbon, normal, PIGMENTS[lane], a)
			_vertex(ribbon, normal, PIGMENTS[lane], c)
			_vertex(ribbon, normal, PIGMENTS[lane], b)
			_vertex(ribbon, normal, PIGMENTS[lane], a)
			_vertex(ribbon, normal, PIGMENTS[lane], d)
			_vertex(ribbon, normal, PIGMENTS[lane], c)
	ribbon.surface_end()
	return ribbon


func _ribbon_point(step: int, section: Vector2) -> Vector3:
	var outward := Vector2.LEFT
	var center := Vector2(-SPAN, lerpf(-0.16, SHOULDER, float(step) / LEG_STEPS))
	if step >= LEG_STEPS and step <= LEG_STEPS + ARC_STEPS:
		var theta := PI * (1.0 - float(step - LEG_STEPS) / ARC_STEPS)
		outward = Vector2.from_angle(theta)
		center = Vector2(0.0, SHOULDER) + outward * SPAN
	elif step > LEG_STEPS + ARC_STEPS:
		outward = Vector2.RIGHT
		var descent := float(step - LEG_STEPS - ARC_STEPS) / LEG_STEPS
		center = Vector2(SPAN, lerpf(SHOULDER, -0.16, descent))
	var phase := float(step)
	# Slightly irregular edges read as a painted ribbon rather than a machined pipe.
	var width := 0.42 + 0.023 * sin(phase * 1.43) + 0.02 * sin(phase * 0.54)
	center += outward * (section.x * width + 0.022 * sin(phase * 1.20 + section.x * 4.0))
	var depth := section.y * 0.26 + 0.024 * sin(phase * 0.65)
	return Vector3(center.x, center.y, depth)


func _star_mesh() -> ImmediateMesh:
	var stars := ImmediateMesh.new()
	stars.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [-1.0, 1.0]:
		_star(stars, Vector2(0.0, 3.39), Vector2(0.30, 0.35), face)
		_star(stars, Vector2(-0.60, 3.29), Vector2(0.11, 0.14), face)
		_star(stars, Vector2(0.60, 3.29), Vector2(0.11, 0.14), face)
		_star(stars, Vector2(-1.70, 1.41), Vector2(0.17, 0.22), face)
		_star(stars, Vector2(1.70, 1.41), Vector2(0.17, 0.22), face)
	stars.surface_end()
	return stars


func _star(mesh: ImmediateMesh, center: Vector2, extent: Vector2, face: float) -> void:
	var depth := face * 0.305
	var origin := Vector3(center.x, center.y, depth)
	var normal := Vector3.BACK * face
	for ray in 8:
		var angle := float(ray) * -face * TAU / 8.0
		var tip := Vector2.from_angle(angle) * extent * (1.0 if ray % 2 == 0 else 0.30)
		var next_angle := float(ray + 1) * -face * TAU / 8.0
		var next := Vector2.from_angle(next_angle) * extent * (0.30 if ray % 2 == 0 else 1.0)
		_vertex(mesh, normal, Color.WHITE, origin)
		_vertex(mesh, normal, Color.WHITE, origin + Vector3(tip.x, tip.y, 0.0))
		_vertex(mesh, normal, Color.WHITE, origin + Vector3(next.x, next.y, 0.0))


func _vertex(mesh: ImmediateMesh, normal: Vector3, color: Color, point: Vector3) -> void:
	mesh.surface_set_normal(normal)
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(point)
