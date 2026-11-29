extends Node3D
## Generated 2D art in the 3D world. Only the owning simulation advances time.
const SPECS := {
	"hero": [1.85, 10.0],
	"fox": [1.35, 9.0],
	"bird": [1.15, 8.0],
	"ray": [1.5, 8.0],
	"fusion": [1.5, 9.0],
	"chaos": [1.45, 7.0],
	"boss": [2.9, 6.0]
}
var sprite: Sprite3D
var asset_id := ""
var walk_time := 0.0
var moving := false
var ground_height: Callable


func setup(id: String) -> void:
	assert(SPECS.has(id), "Missing billboard asset: " + id)
	asset_id = id
	name = "SpriteActor_" + id
	sprite = Sprite3D.new()
	sprite.name = "Art"
	sprite.texture = load("res://art/billboards/%s_walk.png" % id)
	sprite.hframes = 3
	sprite.vframes = 2
	sprite.frame = 1
	sprite.pixel_size = float(SPECS[id][0]) / 224.0
	# The atlas ground point is (128,244); Sprite3D's vertical offset is Y-up.
	sprite.offset = Vector2(0, 116)
	# Stay vertical on slopes: full pitch billboarding can tilt the feet into terrain.
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = 0.32
	sprite.shaded = false
	sprite.no_depth_test = false
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if id == "ray":
		sprite.position.y = 0.35
	add_child(sprite)


func advance(delta: float, velocity: Vector3, camera: Camera3D = null) -> void:
	if delta <= 0.0:
		return
	align_ground(camera)
	var planar := Vector3(velocity.x, 0, velocity.z)
	moving = planar.length_squared() > 0.0025
	if moving:
		walk_time = fmod(walk_time + delta, 6.0 / float(SPECS[asset_id][1]))
		sprite.frame = int(walk_time * float(SPECS[asset_id][1])) % 6
	else:
		walk_time = 0.0
		sprite.frame = 1
	# A small deadzone preserves facing for motion straight towards/away from camera.
	if camera != null and moving:
		var screen_right := planar.dot(camera.global_basis.x)
		if absf(screen_right) > 0.05:
			sprite.flip_h = screen_right < 0.0


func align_ground(camera: Camera3D = null) -> void:
	if not ground_height.is_valid() or not is_inside_tree():
		return
	var right := camera.global_basis.x if camera != null else Vector3.RIGHT
	right.y = 0.0
	right = right.normalized() * float(SPECS[asset_id][0]) * 0.45
	# A flat sprite spans a slope: lift the artwork to the uphill edge, without
	# moving its collision body, logical foot point, shots or damage geometry.
	var floor_y := float(ground_height.call(global_position))
	for offset in [-right, right]:
		floor_y = maxf(floor_y, float(ground_height.call(global_position + offset)))
	sprite.position.y = maxf(0.0, floor_y - global_position.y) + 0.04
	if asset_id == "ray":
		sprite.position.y += 0.35
