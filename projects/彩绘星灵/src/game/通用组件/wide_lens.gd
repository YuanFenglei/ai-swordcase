extends RefCounted
## Off-axis perspective composition. Never changes world geometry or simulation coordinates.
const FIELDS = {
	"horizontal_fov_degrees": Vector2(35, 55),
	"pitch_degrees": Vector2(35, 70),
	"distance_m": Vector2(5, 35),
	"hero_screen_y": Vector2(0.55, 0.72),
}


static func validate(value: Variant) -> String:
	if not value is Dictionary or value.size() != FIELDS.size():
		return "wide_camera需要完整的水平视角、俯角、距离和人物画面位置"
	for key in FIELDS:
		var number = value.get(key, null)
		if not (number is float or number is int) or not is_finite(float(number)):
			return "开阔镜头参数必须为有限数字：" + key
		if float(number) < FIELDS[key].x or float(number) > FIELDS[key].y:
			return "开阔镜头参数超出范围：" + key
	return ""


static func project(game: Node3D, settings: Dictionary) -> void:
	var camera: Camera3D = game.camera
	var viewport: Vector2 = game.get_viewport().get_visible_rect().size
	var aspect = viewport.x / maxf(viewport.y, 1.0)
	var vertical_fov = rad_to_deg(
		2.0 * atan(tan(deg_to_rad(float(settings.horizontal_fov_degrees)) * 0.5) / aspect)
	)
	# Measure the unshifted foot position, then move the optical centre, not the world.
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.set_perspective(vertical_fov, camera.near, camera.far)
	var foot_y = camera.unproject_position(game.player.global_position).y / viewport.y
	var near_height = 2.0 * camera.near * tan(deg_to_rad(vertical_fov) * 0.5)
	var shift = float(settings.hero_screen_y) - foot_y
	camera.set_frustum(near_height, Vector2(0, shift * near_height), camera.near, camera.far)


static func face_camera(sprite: Sprite3D, camera: Camera3D) -> void:
	# Tilt only the presentation plane around its existing foot anchor.
	var local = (
		sprite.get_parent().global_basis.inverse()
		* (camera.global_position - sprite.global_position)
	)
	sprite.rotation.x = -atan2(local.y, Vector2(local.x, local.z).length())


static func orient_overlay(node: Node3D, orientation: Basis, enabled: bool) -> void:
	if not node.has_meta("lens_rest_transform"):
		node.set_meta("lens_rest_transform", node.transform)
	var original: Transform3D = node.get_meta("lens_rest_transform")
	node.transform = (
		Transform3D(orientation * original.basis, orientation * original.origin)
		if enabled
		else original
	)


static func ray(camera: Camera3D, screen: Vector2, viewport: Vector2) -> Vector3:
	# Inverse projection includes frustum offset; Camera3D.project_ray_normal omits it in 4.7.2.
	var ndc = Vector4(2.0 * screen.x / viewport.x - 1.0, 1.0 - 2.0 * screen.y / viewport.y, -1, 1)
	var view = camera.get_camera_projection().inverse() * ndc
	return (camera.global_basis * Vector3(view.x, view.y, view.z)).normalized()
