extends Node3D
## Optional existing GLB presentation. Geometry and source animations remain untouched.
var model: Node3D
var animator: AnimationPlayer


func setup(path: String, style: RefCounted, height: float = 1.8) -> void:
	model = load(path).instantiate()
	add_child(model)
	var bounds := _bounds(model, Transform3D.IDENTITY)
	var ratio := height / maxf(maxf(bounds.size.y, bounds.size.x / 1.5), 0.001)
	model.scale = Vector3.ONE * ratio
	model.position = (
		-Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * ratio
	)
	style.apply_model(model)
	animator = model.find_child("AnimationPlayer", true, false) as AnimationPlayer


func advance(delta: float, moving: bool) -> void:
	if animator == null:
		return
	var animation := "move" if moving else "idle"
	if not animator.has_animation(animation):
		return
	if animator.current_animation != animation or not animator.is_playing():
		animator.play(animation)
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animator.advance(delta)


func _bounds(node: Node3D, parent_transform: Transform3D) -> AABB:
	var transform := parent_transform * node.transform
	var result := AABB()
	var found := false
	if node is MeshInstance3D and node.mesh != null:
		result = transform * node.get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var box := _bounds(child, transform)
			if box.size.length_squared() > 0.0:
				result = result.merge(box) if found else box
				found = true
	return result
