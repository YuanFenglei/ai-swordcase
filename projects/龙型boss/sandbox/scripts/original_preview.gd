extends Node3D

const SOURCE := "res://assets/original/kjwl.glb"
const FPS := 24.0
const Orbit := preload("res://scripts/orbit_camera.gd")

var player: AnimationPlayer
var clips: PackedStringArray
var labels := PackedStringArray()
var camera: Orbit
var _skeleton: Skeleton3D
var _body_bones: Array[int] = []


func load_source() -> Error:
	if player:
		return OK
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var err := document.append_from_file(SOURCE, state)
	if err != OK:
		return err
	var model := document.generate_scene(state, FPS)
	if not model:
		return ERR_INVALID_DATA
	var players := model.find_children("*", "AnimationPlayer", true, false)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or rigs.is_empty():
		model.free()
		return ERR_INVALID_DATA
	player = players[0]
	clips = player.get_animation_list()
	if clips.is_empty():
		player = null
		model.free()
		return ERR_INVALID_DATA
	# Godot replaces dots in animation keys. Display the original GLB names.
	for anim in state.get_animations():
		labels.append(anim.original_name.trim_prefix("AS_LYS_KJLDragon_"))
	# The GLB uses centimetres for both the mesh and the animated root motion.
	model.scale *= 0.01
	model.position.y += 5.0
	add_child(model)
	_skeleton = rigs[0]
	for i in _skeleton.get_bone_count():
		var bone := _skeleton.get_bone_name(i)
		if bone.begins_with("spine_") or bone.begins_with("neck_") or bone.begins_with("weiba_") or bone == "FX_head":
			_body_bones.append(i)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	camera = Orbit.new()
	camera.fov = 38
	camera.far = 400
	camera.home_distance = 79
	camera.distance = camera.home_distance
	add_child(camera)
	return OK


func select_clip(index: int) -> void:
	player.stop()
	var clip := clips[index]
	player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play(clip)
	player.advance(0)
	follow_body()


func follow_body() -> void:
	if _body_bones.is_empty():
		return
	var bounds := AABB(_skeleton.get_bone_global_pose(_body_bones[0]).origin, Vector3.ZERO)
	for bone in _body_bones:
		bounds = bounds.expand(_skeleton.get_bone_global_pose(bone).origin)
	var center := _skeleton.to_global(bounds.get_center()) - Vector3.UP * 1.8
	camera.target += center - camera.home_target
	camera.home_target = center
	camera._refresh()


func toggle_pause() -> void:
	if player.is_playing():
		player.pause()
	else:
		player.get_animation(player.assigned_animation).loop_mode = Animation.LOOP_LINEAR
		player.play()


func last_frame() -> int:
	return roundi(player.current_animation_length * FPS)


func seek_frame(frame: int) -> void:
	player.pause()
	# Linear looping maps a seek to the exact clip end back to frame zero.
	player.get_animation(player.assigned_animation).loop_mode = Animation.LOOP_NONE
	player.seek(minf(clampi(frame, 0, last_frame()) / FPS, player.current_animation_length), true)
	follow_body()
