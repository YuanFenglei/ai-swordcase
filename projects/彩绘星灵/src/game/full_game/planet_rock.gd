extends RefCounted
## A steep stone outcrop with the same square footprint as a solid scene landmark.
const Stele = preload("res://full_game/stele.gd")


static func mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two weathered crests separated by a notch; slopes break up the square navigation footprint.
	var rim := PackedVector3Array([Vector3(-0.70, 0.50, -1), Vector3(0.46, 1.14, -0.99),
		Vector3(1, 0.62, -0.55), Vector3(0.94, 0.44, 0.12), Vector3(0.79, 0.93, 0.88),
		Vector3(-0.03, 0.75, 1), Vector3(-0.91, 0.39, 0.69), Vector3(-1, 0.81, -0.25)])
	var crest := PackedVector3Array([Vector3(-0.12, 2.40, -0.82), Vector3(0.06, 1.49, -0.03),
		Vector3(-0.31, 1.95, 0.67)])
	var crown := PackedInt32Array([0, 0, 0, 1, 2, 2, 2, 1])
	for i in rim.size():
		var next := (i + 1) % rim.size()
		var a := Vector3(rim[i].x, 0, rim[i].z) * Stele.HALF_WIDTH
		var b := Vector3(rim[next].x, 0, rim[next].z) * Stele.HALF_WIDTH
		var low_a := a - Vector3.UP * 0.48
		var low_b := b - Vector3.UP * 0.48
		var high_a := a * 0.75 + Vector3.UP * rim[i].y
		var high_b := b * 0.75 + Vector3.UP * rim[next].y
		_face(surface, low_a, low_b, high_b, Color("87916c"))
		_face(surface, low_a, high_b, high_a, Color("8e947b"))
		_face(surface, high_a, high_b, crest[crown[i]], Color("95a29d"))
		if crown[i] != crown[next]:
			_face(surface, high_b, crest[crown[next]], crest[crown[i]], Color("b4b6a3"))
	surface.index()
	return surface.commit()


static func _face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_normal((c - a).cross(b - a).normalized())
	surface.set_color(color)
	for point in [a, b, c]:
		surface.add_vertex(point)
