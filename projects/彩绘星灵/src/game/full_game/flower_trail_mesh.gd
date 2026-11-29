extends RefCounted
## Small cut-paper bloom shared by every trail instance. Local +Y is the surface normal.
const CROWN_SCALE := 1.35


static func build() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color("62864b")
	var leaf := Color("8aaa65")
	var crown := Vector3(0.025, 0.34, 0.0)
	for direction in [Vector3.RIGHT, Vector3.BACK]:
		var edge: Vector3 = direction * 0.013
		_quad(mesh, -edge, edge, crown + edge * 0.62, crown - edge * 0.62, stem)
	_leaf(mesh, Vector3(0.012, 0.11, 0.0), Vector3(0.128, 0.195, 0.023), leaf)
	_leaf(mesh, Vector3(0.018, 0.195, 0.0), Vector3(-0.095, 0.252, -0.027), leaf)
	for petal in 5:
		var angle := float(petal) * TAU / 5.0
		var axis := Vector3(cos(angle), 0.0, sin(angle)) * CROWN_SCALE
		var edge := Vector3.UP.cross(axis)
		var root := crown + axis * 0.017
		var left := crown + axis * 0.063 - edge * 0.037 + Vector3.UP * 0.019
		var tip := crown + axis * 0.112 + Vector3.UP * 0.028
		var right := crown + axis * 0.063 + edge * 0.037 + Vector3.UP * 0.019
		var fold := crown + axis * 0.064 + Vector3.UP * 0.032
		_face(mesh, root, left, fold, Color("fff5db"))
		_face(mesh, left, tip, fold, Color("fffbea"))
		_face(mesh, tip, right, fold, Color("ffeac9"))
		_face(mesh, right, root, fold, Color("ffefce"))
	for i in 6:
		var a := float(i) * TAU / 6.0
		var b := float(i + 1) * TAU / 6.0
		var center := crown + Vector3.UP * 0.023
		var width := 0.032 * CROWN_SCALE
		var edge_a := crown + Vector3(cos(a) * width, 0.01, sin(a) * width)
		var edge_b := crown + Vector3(cos(b) * width, 0.01, sin(b) * width)
		_face(mesh, center, edge_a, edge_b, Color("e6ae4b"))
	mesh.surface_end()
	return mesh


static func _leaf(mesh: ImmediateMesh, root: Vector3, tip: Vector3, color: Color) -> void:
	var side := Vector3.UP.cross(tip - root).normalized() * 0.035
	var middle := root.lerp(tip, 0.54)
	var fold := middle + Vector3.UP * 0.016
	_face(mesh, root, middle - side, fold, color)
	_face(mesh, middle - side, tip, fold, color.lightened(0.07))
	_face(mesh, tip, middle + side, fold, color)
	_face(mesh, middle + side, root, fold, color.darkened(0.13))


static func _quad(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_face(mesh, a, b, c, color)
	_face(mesh, a, c, d, color)


static func _face(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	# The paper shapes must also show from behind. Godot uses clockwise front faces.
	var normal := (c - a).cross(b - a).normalized()
	mesh.surface_set_color(color)
	mesh.surface_set_normal(normal)
	mesh.surface_add_vertex(a)
	mesh.surface_add_vertex(b)
	mesh.surface_add_vertex(c)
	mesh.surface_set_normal(-normal)
	mesh.surface_add_vertex(c)
	mesh.surface_add_vertex(b)
	mesh.surface_add_vertex(a)
