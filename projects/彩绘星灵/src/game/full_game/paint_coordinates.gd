extends RefCounted
## One spherical coordinate mapping for simulation, collision and presentation.


static func normal(point: Vector2, radius: float) -> Vector3:
	if point.length_squared() < 0.0000001:
		return Vector3.UP
	var tangent := Vector3(point.x, 0, point.y)
	return Basis(Vector3.UP.cross(tangent).normalized(), point.length() / radius) * Vector3.UP


static func position(point: Vector2, radius: float, height: float = 0.0) -> Vector3:
	return normal(point, radius) * (radius + height)


static func planar(point: Vector3, radius: float) -> Vector2:
	var up := point.normalized()
	var tangent := Vector2(up.x, up.z)
	return tangent.normalized() * atan2(tangent.length(), up.y) * radius


static func planar_near(position_on_sphere: Vector3, radius: float, reference: Vector2) -> Vector2:
	var principal := planar(position_on_sphere, radius)
	if principal.is_zero_approx():
		return principal
	var folded := principal - principal.normalized() * (TAU * radius)
	return folded if reference.distance_squared_to(folded) < reference.distance_squared_to(principal) else principal


static func frame(point: Vector2, radius: float) -> Transform3D:
	var up := normal(point, radius)
	var back := Vector3.BACK - up * Vector3.BACK.dot(up)
	if back.length_squared() < 0.00001:
		back = Vector3.RIGHT
	back = back.normalized()
	return Transform3D(Basis(up.cross(back).normalized(), up, back), up * radius)
