extends RefCounted
## Conservative model bounds against the padded, off-axis camera and the planet horizon.
const SIDE_MARGIN := 0.12
const VERTICAL_MARGIN := 0.04
var planes: Array[Plane] = []
var eye := Vector3.ZERO
var axis := Vector3.DOWN
var horizon_depth := 0.0
var cone_sin := 0.0
var cone_cos := 1.0
var last_transform := Transform3D.IDENTITY
var last_projection := Projection()
var last_radius := -1.0


func capture(camera: Camera3D, planet_radius: float) -> void:
	var transform := camera.get_camera_transform()
	var projection := camera.get_camera_projection()
	if transform == last_transform and projection == last_projection and planet_radius == last_radius:
		return
	last_transform = transform
	last_projection = projection
	last_radius = planet_radius
	eye = transform.origin
	axis = -eye.normalized()
	var distance := eye.length()
	cone_sin = clampf(planet_radius / maxf(0.001, distance), 0.0, 1.0)
	cone_cos = sqrt(1.0 - cone_sin * cone_sin)
	horizon_depth = distance * cone_cos * cone_cos
	var inverse := projection.inverse()
	var corners: Array[Vector3] = []
	var extent := Vector2.ONE + Vector2(SIDE_MARGIN, VERTICAL_MARGIN) * 2.0
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var clip: Vector2 = corner * extent
		var ray := inverse * Vector4(clip.x, clip.y, -1.0, 1.0)
		corners.append(transform.basis * Vector3(ray.x, ray.y, ray.z))
	planes.clear()
	for i in corners.size():
		var inward := corners[(i + 1) % 4].cross(corners[i]).normalized()
		planes.append(Plane(inward, eye))


func contains(center: Vector3, bound: float) -> bool:
	for plane in planes:
		if plane.distance_to(center) < -bound:
			return false
	var offset := center - eye
	var depth := offset.dot(axis)
	if depth - bound <= horizon_depth:
		return true
	var lateral := (offset - axis * depth).length()
	return lateral * cone_cos - depth * cone_sin >= -bound
