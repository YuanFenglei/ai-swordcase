extends RefCounted
## Tessellated artwork on a spherical surface, never a camera-facing quad.
const EDGE_METRES := 0.4


static func append(
	world: Node3D,
	mesh: ImmediateMesh,
	point: Vector2,
	direction: Vector2,
	size: Vector2,
	height: float,
	color: Color,
	frame: int
) -> void:
	var forward := direction.normalized() if direction.length_squared() > 0.000001 else Vector2.UP
	var side := Vector2(forward.y, -forward.x)
	var columns := maxi(1, int(ceil(size.x / EDGE_METRES)))
	var rows := maxi(1, int(ceil(size.y / EDGE_METRES)))
	var origin := Vector2(frame % 4, frame / 4) / Vector2(4, 2)
	for y in rows:
		for x in columns:
			var a := Vector2(float(x) / columns, float(y) / rows)
			var b := Vector2(float(x + 1) / columns, float(y + 1) / rows)
			for uv in [a, Vector2(a.x, b.y), b, a, b, Vector2(b.x, a.y)]:
				var surface_point: Vector2 = (
					point + forward * (uv.x - 0.5) * size.x + side * (0.5 - uv.y) * size.y
				)
				mesh.surface_set_uv(origin + uv / Vector2(4, 2))
				mesh.surface_set_color(color)
				mesh.surface_set_normal(world.normal(surface_point))
				mesh.surface_add_vertex(world.position_on(surface_point, height))
