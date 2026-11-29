extends RefCounted
## One local-space sacred stele source for both paint collision and visible meshes.
const BASE_COLOUR := Color(0.82, 0.82, 0.79)
const BODY_COLOUR := Color(0.92, 0.92, 0.88)
const CAP_COLOUR := Color(0.98, 0.98, 0.94)
const RELIEF_COLOUR := Color(0.64, 0.64, 0.60)
const SCALE := 1.9
const HALF_WIDTH := 1.12 * SCALE * 0.70710678
const HEIGHT := 3.35 * SCALE
const LABELS := ["双层石阶", "碑身下段", "碑身上段", "四棱碑冠"]


static func arrays(part: int) -> Array:
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	match part:
		0:
			_frustum(vertices, colours, HALF_WIDTH, HALF_WIDTH, 0.0, 0.15 * SCALE, BASE_COLOUR, true)
			_frustum(vertices, colours, 0.88 * SCALE * 0.70710678,
				0.88 * SCALE * 0.70710678, 0.15 * SCALE, 0.28 * SCALE, BASE_COLOUR, true)
		1:
			_frustum(vertices, colours, 0.60 * SCALE, 0.52 * SCALE,
				0.28 * SCALE, 1.505 * SCALE, BODY_COLOUR, false)
			_relief(vertices, colours, 0.28 * SCALE, 1.505 * SCALE)
		2:
			_frustum(vertices, colours, 0.52 * SCALE, 0.44 * SCALE,
				1.505 * SCALE, 2.73 * SCALE, BODY_COLOUR, false)
			_relief(vertices, colours, 1.505 * SCALE, 2.73 * SCALE)
		3:
			_frustum(vertices, colours, 0.44 * SCALE, 0.0,
				2.73 * SCALE, HEIGHT, CAP_COLOUR, false)
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_COLOR] = colours
	result[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return result


static func _frustum(vertices: PackedVector3Array, colours: PackedColorArray,
	bottom: float, top: float, low: float, high: float, colour: Color, lid: bool) -> void:
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var p := Vector3(a.x * bottom, low, a.y * bottom)
		var q := Vector3(b.x * bottom, low, b.y * bottom)
		var r := Vector3(b.x * top, high, b.y * top)
		var s := Vector3(a.x * top, high, a.y * top)
		_triangle(vertices, colours, p, q, r, colour)
		_triangle(vertices, colours, p, r, s, colour)
		if lid:
			_triangle(vertices, colours, Vector3(0, high, 0), s, r, colour)


static func _relief(vertices: PackedVector3Array, colours: PackedColorArray, low: float, high: float) -> void:
	var lo := maxf(low, (0.28 + 2.45 * 0.20) * SCALE)
	var hi := minf(high, (0.28 + 2.45 * 0.82) * SCALE)
	if hi <= lo:
		return
	var z0 := -(0.60 - (lo / SCALE - 0.28) / 2.45 * 0.16) * SCALE - 0.008
	var z1 := -(0.60 - (hi / SCALE - 0.28) / 2.45 * 0.16) * SCALE - 0.008
	var half := 0.60 * SCALE * 0.26
	_triangle(vertices, colours, Vector3(-half, lo, z0), Vector3(half, lo, z0),
		Vector3(half, hi, z1), RELIEF_COLOUR)
	_triangle(vertices, colours, Vector3(-half, lo, z0), Vector3(half, hi, z1),
		Vector3(-half, hi, z1), RELIEF_COLOUR)


static func _triangle(vertices: PackedVector3Array, colours: PackedColorArray,
	a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	vertices.append_array([a, b, c])
	colours.append_array([colour, colour, colour])
