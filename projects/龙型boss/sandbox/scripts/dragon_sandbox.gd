extends Node3D

const COMPARE_SCENE := "res://atk09_compare/compare.tscn"
const STAR_AC_SCENE := "res://scenes/native_star_ac.tscn"
const Runtime = preload("res://scripts/ac_runtime.gd")
const ClipLoader = preload("res://scripts/clip_loader.gd")
const Effects = preload("res://scripts/boss_vfx.gd")
const CONFIG_PATH := "res://configs/ac_blueprint.json"
const PROMPT_CONFIG := "res://configs/prompt_ac.json"
const MODEL_PATH := "res://assets/models/L_龙盘旋.glb"
const MARKERS := ["windup_end_frame", "hitbox_start_frame", "hitbox_end_frame", "recovery_start_frame"]
# Attacks, recovery edges and layer transitions run to their real clip boundaries.
# Each cue waits for its source state to return and reach the indicated frame.
const DEMO_CUES := [
	{"state": "Idle_Air", "frame": 22, "node": "Atk_Bite"},
	{"state": "Idle_Air", "frame": 12, "layer": "Ground_Pressure"},
	{"state": "Idle_Ground", "frame": 18, "node": "Atk_TailSweep"},
	{"state": "Recovery_Pant", "frame": 32, "node": "Stagger_Down"},
	{"state": "Idle_Ground", "frame": 16, "layer": "P2_Enrage"},
	{"state": "Idle_Enrage", "frame": 22, "node": "Atk_DragonSpin"},
	{"state": "Idle_Enrage", "frame": 12},
]

@onready var player: AnimationPlayer = $DragonRoot/AnimationPlayer
@onready var panel = $UI
var motion := Runtime.new()
var loader := ClipLoader.new()
var vfx := Effects.new()
var blueprint: Dictionary
var nodes := {}
var edges := {}
var layer_edges := {}
var selected_kind := "node"
var selected_id := ""
var _layer_edit_target := ""
var original: CanvasLayer
var compare_screen: CanvasLayer
var compare_instance: Control
var running := false
var demo_active := false
var _demo_index := 0
var config_path := CONFIG_PATH
var prompt_screen: CanvasLayer
var prompt_instance: Node3D
var star_screen: CanvasLayer
var star_viewport: SubViewport
var star_instance: Node3D
var page_host: Node3D
var demo_cues: Array = DEMO_CUES


func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(config_path))
	if not parsed is Dictionary or not parsed.has_all(["clips", "layers", "layer_transitions", "presentation"]):
		panel.status("无法读取 " + config_path)
		return
	blueprint = parsed
	demo_cues = blueprint.get("demo_cues", DEMO_CUES)
	if page_host:
		panel.prompt_page = true
		panel._branch.select(2)
		_setup_prompt_stage()
	for layer: Dictionary in blueprint.layers:
		for node: Dictionary in layer.nodes:
			nodes[node.id] = node
		for edge: Dictionary in layer.edges:
			edges[edge.id] = edge
	for edge: Dictionary in blueprint.layer_transitions:
		layer_edges[edge.id] = edge
	panel.setup(blueprint)
	var document := GLTFDocument.new()
	var gltf := GLTFState.new()
	if document.append_from_file(MODEL_PATH, gltf) != OK:
		panel.status("无法读取龙模型")
		return
	var model := document.generate_scene(gltf)
	if model == null:
		panel.status("无法实例化龙模型")
		return
	$DragonRoot.add_child(model)
	var notices := PackedStringArray()
	for id: String in blueprint.clips.keys():
		var record: Dictionary = blueprint.clips[id]
		var path: String = record.glb_source
		var looped := _is_looped(id)
		var error := _load_clip(id, path, looped)
		if not error.is_empty():
			var fallback := str(record.get("builtin_source", ""))
			if fallback != "" and fallback != path:
				error = _load_clip(id, fallback, looped)
				if error.is_empty():
					record.glb_source = fallback
					_restore_source(record)
					notices.append("%s 的外部动作不可用，已恢复内置片段" % id)
			elif fallback.is_empty() and id.begins_with("Slot_"):
				for edge: Dictionary in edges.values() + layer_edges.values():
					if edge.transition_clip == id:
						edge.transition_clip = ""
				blueprint.clips.erase(id)
				notices.append("%s 的外部过渡不可用，已恢复纯混合" % id)
				continue
		if not error.is_empty():
			panel.status("%s · %s" % [id, error])
			return
	for node: Dictionary in nodes.values():
		_bound_markers(node)
	$DragonRoot.add_child(vfx)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	vfx.setup(skeleton, $OrbitCamera, $WorldEnvironment.environment, blueprint.presentation)
	add_child(motion)
	motion.notice.connect(panel.status)
	motion.layer_transition_started.connect(_layer_transition_started)
	motion.clip_changed.connect(vfx.reset_clip)
	motion.frame_event.connect(_on_event)
	selected_id = blueprint.layers[0].entry_state
	motion.setup(player, $AnimationTree, blueprint)
	panel.page_requested.connect(_select_page)
	panel.node_requested.connect(_node_requested)
	panel.layer_requested.connect(_layer_requested)
	panel.edge_selected.connect(func(id: String): _select("edge", id))
	panel.layer_edge_selected.connect(func(id: String): _select("layer_edge", id))
	panel.setting_changed.connect(_change)
	panel.pause_requested.connect(_pause)
	panel.demo_requested.connect(_toggle_demo)
	panel.seek_requested.connect(_seek)
	panel.presentation_changed.connect(_set_feedback)
	panel.clear_requested.connect(_clear_transition)
	panel.save_requested.connect(_save)
	get_window().files_dropped.connect(_on_files_dropped)
	running = true
	_display()
	panel.status("点击节点预演动作，点击连线调校过渡" if notices.is_empty() else " · ".join(notices))


func _setup_prompt_stage() -> void:
	var environment: Environment = $WorldEnvironment.environment.duplicate()
	environment.fog_enabled = false
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#3c4044")
	$WorldEnvironment.environment = environment
	var grid: ShaderMaterial = $FloorGrid.mesh.material.duplicate()
	grid.set_shader_parameter("grid_base", Vector3(.094, .100, .110))
	grid.set_shader_parameter("grid_minor", Vector3(.16, .17, .18))
	grid.set_shader_parameter("grid_major", Vector3(.19, .20, .21))
	$FloorGrid.material_override = grid
	var camera = $OrbitCamera
	camera.home_target = Vector3(2.8, 5.8, 8.5)
	camera.home_distance = 63.0
	camera.target = camera.home_target
	camera.distance = camera.home_distance
	camera._refresh()


func _select_page(index: int) -> void:
	if page_host:
		page_host._select_page(index)
		return
	if index == 1 and not compare_instance:
		compare_screen = CanvasLayer.new()
		compare_screen.layer = 5
		add_child(compare_screen)
		var backdrop := ColorRect.new()
		backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		backdrop.color = Color(0.12, 0.17, 0.20, 1.0)
		compare_screen.add_child(backdrop)
		compare_instance = load(COMPARE_SCENE).instantiate()
		compare_instance.page_host = self
		compare_instance.page_requested.connect(_select_page)
		compare_screen.add_child(compare_instance)
		original = compare_screen
	if index == 2 and not prompt_instance:
		# Isolate the camera, lighting, player, timeline and unsaved settings.
		prompt_screen = CanvasLayer.new()
		prompt_screen.layer = 5
		add_child(prompt_screen)
		var container := SubViewportContainer.new()
		prompt_screen.add_child(container)
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		container.stretch = true
		var viewport := SubViewport.new()
		viewport.own_world_3d = true
		container.add_child(viewport)
		prompt_instance = load("res://scenes/dragon_sandbox.tscn").instantiate()
		prompt_instance.config_path = PROMPT_CONFIG
		prompt_instance.page_host = self
		viewport.add_child(prompt_instance)
		if not prompt_instance.running:
			var message: String = prompt_instance.panel._feedback.text
			prompt_screen.queue_free()
			prompt_screen = null
			prompt_instance = null
			panel._branch.select(1 if compare_screen and compare_screen.visible else 0)
			panel.status(message)
			return
	if index == 3 and not star_instance:
		star_screen = CanvasLayer.new()
		star_screen.layer = 5
		add_child(star_screen)
		var star_container := SubViewportContainer.new()
		star_screen.add_child(star_container)
		star_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		star_container.stretch = true
		star_viewport = SubViewport.new()
		star_viewport.own_world_3d = true
		star_viewport.msaa_3d = Viewport.MSAA_4X
		star_container.add_child(star_viewport)
		star_instance = load(STAR_AC_SCENE).instantiate()
		star_instance.page_host = self
		star_instance.page_requested.connect(_select_page)
		star_viewport.add_child(star_instance)
	var on_host := index == 0
	var on_compare := index == 1
	var on_prompt := index == 2
	var on_star := index == 3
	panel.visible = on_host
	$DragonRoot.visible = on_host
	set_process(on_host)
	$OrbitCamera.set_process_input(on_host)
	$OrbitCamera.set_process_unhandled_input(on_host)
	if on_host:
		panel._branch.select(0)
		$OrbitCamera.make_current()
		_display()
	if compare_screen:
		compare_screen.visible = on_compare
		compare_instance.set_active_view(on_compare)
	if prompt_screen:
		prompt_screen.visible = on_prompt
		prompt_instance.process_mode = Node.PROCESS_MODE_INHERIT if on_prompt else Node.PROCESS_MODE_DISABLED
		if on_prompt:
			prompt_instance.panel._branch.select(2)
	if star_screen:
		star_screen.visible = on_star
		star_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on_star else SubViewport.UPDATE_DISABLED
		star_instance.set_active_view(on_star)


func _load_clip(id: String, path: String, looped: bool) -> String:
	return loader.load_clip(path if path.is_absolute_path() else "res://" + path, player, id, looped)


func _is_looped(id: String) -> bool:
	for node: Dictionary in nodes.values():
		if node.clip_id == id and node.loop:
			return true
	return false


func _bound_markers(node: Dictionary) -> void:
	var last := Runtime.clip_last_frame(player.get_animation(node.clip_id))
	var low := 0
	for key: String in MARKERS:
		low = clampi(int(node[key]), low, last)
		node[key] = low


func _process(delta: float) -> void:
	if running:
		_tick(delta)


func _tick(delta: float) -> void:
	var remaining := delta
	while demo_active and not motion.paused and remaining > Runtime.EPSILON:
		var step := minf(remaining, 1.0 / Runtime.FPS)
		motion.update(step)
		remaining -= step
		_advance_demo()
	if remaining > Runtime.EPSILON:
		motion.update(remaining)
	_display()


func _toggle_demo() -> void:
	if demo_active:
		demo_active = false
		panel.status("已停止连播")
	else:
		_layer_edit_target = ""
		selected_kind = "node"
		selected_id = "Idle_Air"
		_demo_index = 0
		demo_active = true
		motion.start_preview_at("P1_Air", selected_id)
		panel.status("连播中 · 点击蓝图节点即可接管")
	_display()


func _advance_demo() -> void:
	var cue: Dictionary = demo_cues[_demo_index]
	if motion.phase != Runtime.STATE or motion.current_state != cue.state:
		return
	# A replacement GLB may be shorter than the built-in state.
	var trigger := mini(int(cue.frame), maxi(0, motion.last_frame() - 1))
	if motion.frame_index() < trigger:
		return
	_demo_index += 1
	if cue.has("node"):
		motion.request_state(cue.node)
	elif cue.has("layer"):
		motion.request_layer(cue.layer)
	else:
		demo_active = false
		panel.status("连播结束 · " + str(nodes[motion.current_state].label) if page_host else "连播结束 · 龙电旋已收招")


func _data() -> Dictionary:
	match selected_kind:
		"edge": return edges[selected_id]
		"layer_edge": return layer_edges[selected_id]
	return nodes[selected_id]


func _select(kind: String, id: String) -> void:
	_layer_edit_target = ""
	selected_kind = kind
	selected_id = id
	_display()


func _node_requested(id: String) -> void:
	var take_over := demo_active
	demo_active = false
	if take_over and not page_host:
		motion.start_preview_at(motion.current_layer, id)
		_select("node", id)
		panel.status("已接管 · %s" % str(nodes[id].label))
		return
	_select("node", id)
	panel.status("预演 · %s" % str(nodes[id].label))
	if not motion.request_state(id):
		panel.reject_node(id)
	_display()


func _layer_requested(id: String) -> void:
	demo_active = false
	var source := motion.current_layer
	if motion.phase == Runtime.LAYER_TRANSITION:
		source = layer_edges[motion.active_edge].to_layer
	_layer_edit_target = ""
	for edge: Dictionary in layer_edges.values():
		if edge.from_layer == source and edge.to_layer == id:
			_select("layer_edge", edge.id)
			_layer_edit_target = id
			panel.status(edge.label)
			break
	if not motion.request_layer(id):
		_layer_edit_target = ""
	_display()


func _layer_transition_started(id: String) -> void:
	# Bind a deferred layer click to the edge actually taken. A manual selection
	# in the meantime clears the intent and keeps its own drag-and-drop target.
	if _layer_edit_target == str(layer_edges[id].to_layer):
		selected_kind = "layer_edge"
		selected_id = id
		_layer_edit_target = ""


func _display() -> void:
	var data := _data()
	var slot := str(data.get("clip_id", data.get("transition_clip", "")))
	var frame := motion.frame_index()
	var settings: Dictionary = nodes[motion.current_state] if motion.phase == Runtime.STATE else blueprint.clips[motion.current_clip]
	var hit: bool = settings.has("socket") and frame >= settings.hitbox_start_frame and frame <= settings.hitbox_end_frame
	var target := ""
	if motion.phase == Runtime.LAYER_TRANSITION:
		target = layer_edges[motion.active_edge].target_state
	elif motion.phase == Runtime.STATE_TRANSITION:
		target = edges[motion.active_edge].to
	vfx.display_pose(motion.current_layer, settings, frame, hit)
	panel.display({"layer": motion.current_layer, "state": motion.current_state, "clip": motion.current_clip,
		"phase": motion.phase, "active_edge": motion.active_edge, "queued_edges": motion.queued_edges(),
		"frame": frame, "last_frame": motion.last_frame(), "paused": motion.paused,
		"demo_active": demo_active, "source_label": nodes[motion.current_state].label,
		"target_label": nodes[target].label if nodes.has(target) else "",
		"selected_kind": selected_kind, "selected_id": selected_id, "selected_data": data,
		"selected_clip": slot, "selected_last_frame": Runtime.clip_last_frame(player.get_animation(slot)) if player.has_animation(slot) else 0,
		"hit_active": hit and blueprint.presentation.get("hit_indicator", true), "feedback_enabled": blueprint.presentation.enabled})


func _on_event(kind: String, _clip: String) -> void:
	vfx.on_event(kind)


func _pause() -> void:
	motion.set_paused(not motion.paused)
	_display()


func _seek(frame: int) -> void:
	motion.seek_frame(frame)
	var settings: Dictionary = nodes[motion.current_state] if motion.phase == Runtime.STATE else blueprint.clips[motion.current_clip]
	vfx.sample_events(settings, motion.frame_index())
	_display()


func _set_feedback(enabled: bool) -> void:
	blueprint.presentation.enabled = enabled
	_display()


func _change(key: String, value: float) -> void:
	var data := _data()
	if selected_kind == "node" and key in MARKERS:
		var last := Runtime.clip_last_frame(player.get_animation(data.clip_id))
		var frame := clampi(roundi(value), 0, last)
		var index := MARKERS.find(key)
		data[key] = frame
		for i in range(index):
			data[MARKERS[i]] = mini(data[MARKERS[i]], frame)
		for i in range(index + 1, MARKERS.size()):
			data[MARKERS[i]] = maxi(data[MARKERS[i]], frame)
	elif selected_kind == "node" and key == "play_rate":
		data[key] = clampf(value, 0.1, 4.0)
		motion.refresh_settings()
	elif selected_kind != "node" and key == "xfade_time":
		data[key] = clampf(value, 0.0, 5.0)
	_display()


func _clear_transition() -> void:
	if selected_kind != "node":
		_data().transition_clip = ""
		_display()
		panel.status("已清除所选过渡，下次经过该连线时使用混合")


func _restore_source(record: Dictionary) -> void:
	for key in ["sample_label", "asset_status"]:
		if record.has("builtin_" + key):
			record[key] = record["builtin_" + key]


func _on_files_dropped(files: PackedStringArray) -> void:
	if (prompt_screen and prompt_screen.visible) or (compare_screen and compare_screen.visible) or (star_screen and star_screen.visible) or (page_host and not page_host.prompt_screen.visible):
		return
	if files.size() != 1:
		panel.status("请一次拖入一个骨骼动作 GLB")
		return
	var data := _data()
	var is_node := selected_kind == "node"
	var id := str(data.clip_id) if is_node else "Slot_" + selected_id
	var original := str(data.get("transition_clip", ""))
	var record: Dictionary = {}
	if is_node:
		record = blueprint.clips[id].duplicate(true)
	elif original != "":
		record = blueprint.clips[original].duplicate(true)
	var error := _load_clip(id, files[0], is_node and data.loop)
	if not error.is_empty():
		panel.status(error)
		return
	if not record.has("builtin_sample_label"):
		record.builtin_sample_label = record.get("sample_label", "")
		record.builtin_asset_status = record.get("asset_status", "authored")
	record.glb_source = ProjectSettings.localize_path(files[0]).trim_prefix("res://")
	record.sample_label = "外部动作 · " + files[0].get_file().get_basename()
	record.asset_status = "authored"
	blueprint.clips[id] = record
	if is_node:
		_bound_markers(data)
	else:
		data.transition_clip = id
	motion.refresh_clip(id)
	if is_node and motion.phase == Runtime.STATE:
		motion.request_state(selected_id)
	_display()
	panel.status("已替换 · %s。保存配置后下次启动继续使用" % data.label)


func _save() -> void:
	var saved := blueprint.duplicate(true)
	var used := {}
	for edge: Dictionary in edges.values() + layer_edges.values():
		used[edge.transition_clip] = true
	for id: String in saved.clips.keys():
		if id.begins_with("Slot_") and not used.has(id):
			saved.clips.erase(id)
	var temp := "%s.%d.tmp" % [config_path, OS.get_process_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		panel.status("无法写入配置 · %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(saved, "  ", false) + "\n")
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temp, config_path)
	if error == OK:
		panel.status("已保存 · " + config_path.trim_prefix("res://"))
	else:
		panel.status("配置保存失败 · %s" % error_string(error))
