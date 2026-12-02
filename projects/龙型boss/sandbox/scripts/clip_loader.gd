extends RefCounted


func load_clip(path: String, player: AnimationPlayer, state_name: String, looped: bool) -> String:
	if not is_instance_valid(player):
		return "目标动画播放器不可用。"
	if state_name.strip_edges().is_empty() or state_name == "RESET":
		return "动作状态名为空或使用了保留名 RESET。"
	for character in ["/", ":", ",", "[", "]"]:
		if state_name.contains(character):
			return "动作状态名含有无效字符 %s。" % character
	if path.get_extension().to_lower() != "glb" or not FileAccess.file_exists(path):
		return "找不到可读取的 GLB 文件：%s" % path

	var target_root := player.get_node_or_null(player.root_node)
	if target_root == null:
		return "目标动画播放器的根节点无效。"
	var targets := target_root.find_children("*", "Skeleton3D", true, false)
	if target_root is Skeleton3D:
		targets.append(target_root)
	if targets.size() != 1:
		return "目标模型需要恰好一个骨架，实际找到 %d 个。" % targets.size()

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(path, state)
	if error != OK:
		return "GLB 解析失败：%s" % error_string(error)
	var source_scene := document.generate_scene(state)
	if source_scene == null:
		return "GLB 无法生成场景。"
	var target := targets[0] as Skeleton3D
	var message := _import_animation(source_scene, player, target_root, target, state_name, looped)
	source_scene.free()
	return message


func _import_animation(source_scene: Node, player: AnimationPlayer, target_root: Node,
		target: Skeleton3D, state_name: String, looped: bool) -> String:
	for source_player: AnimationPlayer in source_scene.find_children("*", "AnimationPlayer", true, false):
		var source_root := source_player.get_node_or_null(source_player.root_node)
		if source_root == null:
			continue
		# AnimationPlayer returns the clip names sorted, including library prefixes.
		for clip_name in source_player.get_animation_list():
			if String(clip_name).get_file() == "RESET":
				continue
			var clip := source_player.get_animation(clip_name)
			var source_skeleton := _first_animated_skeleton(clip, source_root)
			if source_skeleton == null:
				continue
			var mismatch := _skeleton_mismatch(source_skeleton, target)
			if not mismatch.is_empty():
				return mismatch
			var copy := clip.duplicate() as Animation
			var target_path := String(target_root.get_path_to(target))
			for track in copy.get_track_count():
				var path := copy.track_get_path(track)
				if _bone_track_skeleton(copy, track, source_root) != source_skeleton:
					return "动作 %s 含有无法绑定到同一骨架的轨道：%s" % [clip_name, path]
				copy.track_set_path(track, NodePath(target_path + ":" + String(path.get_subname(0))))
			copy.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
			return _install_animation(player, state_name, copy)
	return "GLB 中没有可用的骨骼动作。"


func _first_animated_skeleton(clip: Animation, root: Node) -> Skeleton3D:
	for track in clip.get_track_count():
		var skeleton := _bone_track_skeleton(clip, track, root)
		if skeleton != null:
			return skeleton
	return null


func _bone_track_skeleton(clip: Animation, track: int, root: Node) -> Skeleton3D:
	var type := clip.track_get_type(track)
	if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
		return null
	var path := clip.track_get_path(track)
	if path.get_subname_count() != 1:
		return null
	var skeleton := root.get_node_or_null(NodePath(path.get_concatenated_names())) as Skeleton3D
	if skeleton == null or skeleton.find_bone(path.get_subname(0)) < 0:
		return null
	return skeleton


func _skeleton_mismatch(source: Skeleton3D, target: Skeleton3D) -> String:
	if source.get_bone_count() != target.get_bone_count():
		return "骨架不兼容：动作有 %d 根骨骼，目标有 %d 根。" % [
			source.get_bone_count(), target.get_bone_count()]
	for index in source.get_bone_count():
		var bone := source.get_bone_name(index)
		var dest_index := target.find_bone(bone)
		if dest_index < 0:
			return "骨架不兼容：目标缺少骨骼 %s。" % bone
		var parent := source.get_bone_parent(index)
		var dest_parent := target.get_bone_parent(dest_index)
		if (parent < 0) != (dest_parent < 0):
			return "骨架不兼容：%s 的根骨关系不同。" % bone
		if parent >= 0 and source.get_bone_name(parent) != target.get_bone_name(dest_parent):
			return "骨架不兼容：%s 的父骨不同。" % bone
		if not source.get_bone_rest(index).is_equal_approx(target.get_bone_rest(dest_index)):
			return "骨架不兼容：%s 的静止姿势不同。" % bone
	return ""


func _install_animation(player: AnimationPlayer, state_name: String, clip: Animation) -> String:
	var has_library := player.has_animation_library(&"")
	var library := player.get_animation_library(&"") if has_library else AnimationLibrary.new()
	# Godot replaces the existing entry only after checking the new name and clip.
	var error := library.add_animation(state_name, clip)
	if error == OK and not has_library:
		error = player.add_animation_library(&"", library)
	if error != OK:
		return "无法注册动作 %s：%s" % [state_name, error_string(error)]
	return ""
