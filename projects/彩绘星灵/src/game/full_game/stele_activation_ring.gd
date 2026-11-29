extends MeshInstance3D
## Ground-only progress readout. The level owns both activation and its clock.
const Activation = preload("res://full_game/node_activation.gd")
const Ink = preload("res://full_game/stele_activation_ring.gdshader")
const DOT_COUNT := 24
const DOT_RADIUS := 0.17
const SURFACE_LIFT := 0.048
const QUAD := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1),
	Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]

var lit_count := -1
var emphasis := -1.0
var ink := ShaderMaterial.new()


func setup(surface_at: Callable, centre: Vector2) -> void:
	name = "ActivationRing"
	var marks := ImmediateMesh.new()
	marks.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in DOT_COUNT:
		var dot := centre + dot_offset(index)
		var extent: float = DOT_RADIUS * (1.18 if index == 0 else 1.0)
		for corner in QUAD:
			marks.surface_set_uv((corner + Vector2.ONE) * 0.5)
			marks.surface_set_uv2(Vector2(index, float(index) / (DOT_COUNT - 1)))
			marks.surface_add_vertex(surface_at.call(dot + corner * extent, SURFACE_LIFT))
	marks.surface_end()
	mesh = marks
	ink.shader = Ink
	material_override = ink
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_progress(0.0, 0.25)


static func dot_offset(index: int) -> Vector2:
	# As seen from above, map north -> east -> south -> west.
	return Activation.RANGE * Vector2.from_angle(-PI * 0.5 + TAU * float(index) / DOT_COUNT)


func set_progress(progress: float, weight: float) -> void:
	var next := clampi(floori(progress * DOT_COUNT + 0.0001), 0, DOT_COUNT)
	if lit_count != next:
		lit_count = next
		ink.set_shader_parameter("lit_count", lit_count)
	if not is_equal_approx(emphasis, weight):
		emphasis = weight
		ink.set_shader_parameter("emphasis", emphasis)
