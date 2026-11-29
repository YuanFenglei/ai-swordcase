extends RefCounted
## Persistent tangent-space GPU stamps. Ground cells reference their cast slots.
## Overflow uses the identical mask function directly until the slot is recycled.
const Shape = preload("res://full_game/spray_shape.gd")
const TILE := 128
const SIDE := 16
var viewport: SubViewport
var pending: Array[ColorRect] = []
var parent: Node


func stamp(slot: int, spray: Dictionary) -> bool:
	if slot >= SIDE * SIDE or DisplayServer.get_name() == "headless" or not is_instance_valid(parent):
		return false
	if not is_instance_valid(viewport):
		viewport = SubViewport.new()
		viewport.size = Vector2i.ONE * SIDE * TILE
		viewport.world_2d = World2D.new()
		viewport.disable_3d = true
		viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
		parent.add_child(viewport)
	var index := int(spray.kind)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://full_game/spray_stamp.gdshader")
	mat.set_shader_parameter("spray_masks", Shape.ATLAS)
	mat.set_shader_parameter("shape", Vector4(spray.w0 / spray.width, Shape.root_of(spray), float(spray.get("variant", -1)), 0))
	mat.set_shader_parameter("mask_size", Vector2(Shape.SIZES[index]))
	mat.set_shader_parameter("kind", index)
	var patch := ColorRect.new()
	patch.position = Vector2(slot % SIDE, floori(float(slot) / SIDE)) * TILE
	patch.size = Vector2.ONE * TILE
	patch.material = mat
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(patch)
	pending.append(patch)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(finish):
		RenderingServer.frame_post_draw.connect(finish, CONNECT_ONE_SHOT)
	return true


func finish() -> void:
	for patch in pending:
		if is_instance_valid(patch):
			patch.queue_free()
	pending.clear()


func reset() -> void:
	if RenderingServer.frame_post_draw.is_connected(finish):
		RenderingServer.frame_post_draw.disconnect(finish)
	pending.clear()
	if is_instance_valid(viewport):
		viewport.queue_free()
	viewport = null
