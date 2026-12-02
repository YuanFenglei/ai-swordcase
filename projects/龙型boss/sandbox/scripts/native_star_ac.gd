extends Node3D

signal page_requested(index: int)

enum Phase { IDLE, ENTERING_ATK, PLAYING_ATK, RETURNING_IDLE }

const Orbit = preload("res://scripts/orbit_camera.gd")
const ClipLoader = preload("res://scripts/clip_loader.gd")
const StarGraph = preload("res://scripts/star_graph.gd")

const MODEL_PATH := "res://assets/models/L_龙盘旋.glb"
const BAKED_DIR := "res://atk09_compare/baked/"
const HUB_ID := "Idle_Anchor"
const ATK_FPS := 24.0
const ATK_SPECS := [
	{"id": "Atk_00_001", "label": "00 腾跃", "file": "Atk_00_001_Local.glb"},
	{"id": "Atk_01", "label": "01 升空", "file": "Atk_01_Local.glb"},
	{"id": "Atk_02", "label": "02 缠斗", "file": "Atk_02_Local.glb"},
	{"id": "Atk_06", "label": "06 180°连招", "file": "Atk_06_Local.glb"},
	{"id": "Atk_07", "label": "07 疾甩尾", "file": "Atk_07_Local.glb"},
	{"id": "Atk_08", "label": "08 昂首连段", "file": "Atk_08_Local.glb"},
	{"id": "Atk_09", "label": "09 俯冲拉升", "file": "Atk_09_Local.glb"},
]
const PLAY_RATES := [0.5, 1.0, 1.5, 2.0]

const PAPER := Color("#edf2ee")
const MUTED := Color("#a5b6b2")
const JADE := Color("#80debe")
const INK := Color("#131e23f6")
const EDGE := Color("#35464b")

const FLOOR_SHADER := """shader_type spatial;
varying vec2 world_xz;
void vertex() { world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float grid(vec2 coord) {
	vec2 d = max(fwidth(coord), vec2(0.0001));
	vec2 line = abs(fract(coord + 0.5) - 0.5) / d;
	return (1.0 - smoothstep(0.0, 1.0, min(line.x, line.y))) * (1.0 - smoothstep(0.15, 0.9, max(d.x, d.y)));
}
void fragment() {
	vec3 base = vec3(0.12, 0.17, 0.195);
	vec3 minor_c = vec3(0.18, 0.245, 0.265);
	vec3 major_c = vec3(0.23, 0.32, 0.335);
	vec3 ruled = mix(mix(base, minor_c, grid(world_xz)), major_c, grid(world_xz / 5.0));
	float fade = 1.0 - smoothstep(45.0, 150.0, distance(world_xz, CAMERA_POSITION_WORLD.xz));
	ALBEDO = mix(base, ruled, fade * 0.72);
	ROUGHNESS = 1.0;
}"""

var page_host: Node = null
var branch_menu: OptionButton = null
var phase: int = Phase.IDLE
var current_state: String = HUB_ID
var active_atk: String = ""
var last_atk: String = ""
var queued_state: String = ""
var auto_cycle: bool = true
var follow_camera: bool = true
var paused: bool = false
var play_rate: float = 1.0
var enter_blend: float = 0.22
var return_blend: float = 0.25
var interrupt_blend: float = 0.28
var idle_dwell: float = 0.60
var interrupt_dwell: float = 0.06
var running: bool = false
var rng := RandomNumberGenerator.new()

var actor_root: Node3D
var floor_grid: MeshInstance3D
var camera: Orbit
var player: AnimationPlayer
var skeleton: Skeleton3D
var loader := ClipLoader.new()

var _pelvis_idx := -1
var _pelvis_parent_idx := -1
var _head_idx := -1
var _tail_idx := -1
var _anchor_local_yaw := 0.0
var _idle_world_y := 3.80
var _idle_len := 2.0
var _idle_time := 0.0
var _idle_elapsed := 0.0
var _clip_time := 0.0
var _clip_len := 0.0
var _blend_t := 0.0
var _blend_duration := 0.22
var _returning_from := ""
var _snap_pos: PackedVector3Array = PackedVector3Array()
var _snap_rot: Array[Quaternion] = []
var _last_focus := Vector3.ZERO
var _has_focus := false
var _atk_labels: Dictionary = {}

# UI controls
var _ui: CanvasLayer
var _star_graph: StarGraph
var _status_label: Label
var _auto_btn: CheckButton
var _follow_btn: CheckButton
var _rate_menu: OptionButton
var _pause_btn: Button
var _transport_title: Label
var _timeline: ProgressBar
var _counter_label: Label
var _hint_label: Label


func _ready() -> void:
	rng.randomize()
	for spec in ATK_SPECS:
		_atk_labels[spec.id] = spec.label
	_build_stage()
	_build_ui()
	if not _load_assets():
		return
	running = true
	_seek_exact(HUB_ID, 0.0)
	_anchor_local_yaw = _measure_local_yaw()
	_idle_world_y = _pelvis_world_pos().y
	_update_focus_target(true)
	_sync_ui()


func _build_stage() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.11, 0.17, 0.21, 1.0)
	sky_mat.sky_horizon_color = Color(0.24, 0.31, 0.34, 1.0)
	sky_mat.ground_horizon_color = Color(0.24, 0.31, 0.34, 1.0)
	sky_mat.ground_bottom_color = Color(0.13, 0.18, 0.20, 1.0)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.90, 0.94, 1.0, 1.0)
	env.ambient_light_energy = 0.88
	env.fog_enabled = true
	env.fog_light_color = Color(0.20, 0.27, 0.31, 1.0)
	env.fog_density = 0.004
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52.0, -38.0, -10.0)
	key.light_color = Color(1.0, 0.94, 0.84, 1.0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 140.0
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-26.0, 142.0, 0.0)
	fill.light_color = Color(0.68, 0.88, 1.0, 1.0)
	fill.light_energy = 0.65
	add_child(fill)

	floor_grid = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000.0, 2000.0)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = FLOOR_SHADER
	plane.material = mat
	floor_grid.mesh = plane
	floor_grid.position = Vector3(0.0, -0.10, 0.0)
	add_child(floor_grid)

	actor_root = Node3D.new()
	add_child(actor_root)

	camera = Orbit.new()
	camera.fov = 38.0
	camera.near = 0.08
	camera.far = 450.0
	camera.home_target = Vector3(0.0, 3.8, 0.0)
	camera.home_distance = 48.0
	camera.target = camera.home_target
	camera.distance = camera.home_distance
	camera.yaw = 1.95
	camera.pitch = 0.34
	add_child(camera)
	camera.make_current()


func _load_assets() -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(MODEL_PATH, state) != OK:
		_set_hint("无法读取龙模型 " + MODEL_PATH)
		return false
	var model := doc.generate_scene(state)
	if model == null:
		_set_hint("无法实例化龙模型")
		return false
	actor_root.add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		_set_hint("龙模型缺少骨架")
		return false
	skeleton = rigs[0] as Skeleton3D
	_pelvis_idx = skeleton.find_bone("Bip001 Pelvis")
	_pelvis_parent_idx = skeleton.get_bone_parent(_pelvis_idx) if _pelvis_idx >= 0 else -1
	_head_idx = skeleton.find_bone("Bip001 Head")
	_tail_idx = skeleton.find_bone("Bone28")
	if _tail_idx < 0:
		_tail_idx = skeleton.get_bone_count() - 1
	_snap_pos.resize(skeleton.get_bone_count())
	_snap_rot.resize(skeleton.get_bone_count())

	player = AnimationPlayer.new()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	actor_root.add_child(player)
	player.root_node = player.get_path_to(actor_root)

	for spec in ATK_SPECS:
		var err := loader.load_clip(BAKED_DIR + spec.file, player, spec.id, false)
		if not err.is_empty():
			_set_hint("%s 加载失败：%s" % [spec.id, err])
			return false
	_build_idle_anchor()
	_set_hint("点击米字节点随时切换或打断 · 根运动原地续接")
	return true


func _build_idle_anchor() -> void:
	var ref := player.get_animation("Atk_00_001")
	_seek_exact("Atk_00_001", 0.0)
	var parent_world := _pelvis_parent_world()
	var local_up := parent_world.basis.inverse() * Vector3.UP

	var idle := Animation.new()
	idle.length = _idle_len
	idle.loop_mode = Animation.LOOP_LINEAR
	var steps := 24
	var sway_amps := {
		"Bip001 Spine2": Vector2(0.014, 0.010),
		"Bip001 Spine3": Vector2(0.020, 0.014),
		"Bip001 Spine4": Vector2(0.024, 0.016),
		"Bip001 Spine5": Vector2(0.020, 0.014),
		"Bip001 Neck": Vector2(-0.018, 0.012),
		"Bip001 Neck1": Vector2(-0.022, 0.014),
		"Bip001 Neck2": Vector2(-0.016, 0.012),
		"Bone36": Vector2(0.016, 0.018),
		"Bone35": Vector2(0.020, 0.024),
		"Bone34": Vector2(0.024, 0.028),
		"Bone33": Vector2(0.026, 0.032),
		"Bone32": Vector2(0.024, 0.034),
		"Bone31": Vector2(0.020, 0.032),
		"Bone30": Vector2(0.018, 0.028),
		"Bone29": Vector2(0.014, 0.024),
		"Bone28": Vector2(0.012, 0.020),
	}

	for ti in ref.get_track_count():
		var ttype := ref.track_get_type(ti)
		var path := ref.track_get_path(ti)
		var nt := idle.add_track(ttype)
		idle.track_set_path(nt, path)
		idle.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
		var bone := String(path.get_subname(0))
		if ttype == Animation.TYPE_POSITION_3D:
			var p0: Vector3 = ref.position_track_interpolate(ti, 0.0)
			if bone == "Bip001 Pelvis":
				for k in steps + 1:
					var u := float(k) / float(steps)
					idle.position_track_insert_key(nt, u * _idle_len, p0 + local_up * (0.22 * sin(TAU * u)))
			else:
				idle.position_track_insert_key(nt, 0.0, p0)
		elif ttype == Animation.TYPE_ROTATION_3D:
			var q0: Quaternion = ref.rotation_track_interpolate(ti, 0.0)
			if sway_amps.has(bone):
				var amp: Vector2 = sway_amps[bone]
				for k in steps + 1:
					var u := float(k) / float(steps)
					var w := sin(TAU * u)
					var delta_q := Quaternion.from_euler(Vector3(0.0, amp.y * w, amp.x * w))
					idle.rotation_track_insert_key(nt, u * _idle_len, (q0 * delta_q).normalized())
			else:
				idle.rotation_track_insert_key(nt, 0.0, q0)
		elif ttype == Animation.TYPE_SCALE_3D:
			idle.scale_track_insert_key(nt, 0.0, ref.scale_track_interpolate(ti, 0.0))

	var lib := player.get_animation_library(&"")
	lib.add_animation(HUB_ID, idle)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.theme = _make_theme()
	_ui.add_child(root_ctrl)

	# Header bar
	var header := _panel(root_ctrl, Vector2.ZERO, Rect2(12, 12, 0, 54))
	header.anchor_right = 1.0
	header.offset_right = -12
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	header.add_child(hrow)
	if page_host != null:
		branch_menu = OptionButton.new()
		branch_menu.add_item("龙形 Boss 试映台")
		branch_menu.add_item("原版动作对照（7段）")
		branch_menu.add_item("提示词版 AC")
		branch_menu.add_item("原生 7 段米字 AC")
		branch_menu.select(3)
		branch_menu.tooltip_text = "切换试映分支"
		branch_menu.item_selected.connect(func(i: int) -> void: page_requested.emit(i))
		hrow.add_child(branch_menu)
	_status_label = _label("待机锚点", 14, JADE)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hrow.add_child(_status_label)

	_auto_btn = CheckButton.new()
	_auto_btn.text = "自动随机循环"
	_auto_btn.button_pressed = auto_cycle
	_auto_btn.toggled.connect(func(v: bool) -> void:
		auto_cycle = v
		_sync_ui())
	hrow.add_child(_auto_btn)

	_follow_btn = CheckButton.new()
	_follow_btn.text = "相机跟随"
	_follow_btn.button_pressed = follow_camera
	_follow_btn.toggled.connect(func(v: bool) -> void:
		follow_camera = v
		if v:
			_update_focus_target(true))
	hrow.add_child(_follow_btn)

	_rate_menu = OptionButton.new()
	for r in PLAY_RATES:
		_rate_menu.add_item("%s×" % String.num(r))
	_rate_menu.select(1)
	_rate_menu.tooltip_text = "播放倍速"
	_rate_menu.item_selected.connect(func(i: int) -> void: play_rate = PLAY_RATES[i])
	hrow.add_child(_rate_menu)

	_pause_btn = _button("暂停", func() -> void:
		paused = not paused
		_sync_ui())
	hrow.add_child(_pause_btn)
	hrow.add_child(_button("复位原点", func() -> void: reset_actor_origin()))

	# Left Star Graph + Compact Blend Settings
	var left := _panel(root_ctrl, Vector2.ZERO, Rect2(12, 78, 342, 0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	left.add_child(col)
	col.add_child(_label("原生 7 段 · 米字状态机", 17, PAPER))
	_star_graph = StarGraph.new()
	_star_graph.custom_minimum_size = Vector2(318, 318)
	_star_graph.node_clicked.connect(request_node)
	col.add_child(_star_graph)
	col.add_child(_label("点击外围出招 / 播中点击即快速回待机换招", 12, MUTED))
	col.add_child(HSeparator.new())
	_add_spin(col, "入招融合", enter_blend, 0.05, 1.5, 0.02, "s", func(v: float) -> void: enter_blend = v)
	_add_spin(col, "回待机融合", return_blend, 0.05, 1.5, 0.02, "s", func(v: float) -> void: return_blend = v)
	_add_spin(col, "打断回待机", interrupt_blend, 0.05, 1.5, 0.02, "s", func(v: float) -> void: interrupt_blend = v)
	_add_spin(col, "待机停留", idle_dwell, 0.10, 3.0, 0.05, "s", func(v: float) -> void: idle_dwell = v)

	# Bottom compact transport bar
	var bottom := _panel(root_ctrl, Vector2.DOWN, Rect2(12, -92, 0, 80))
	bottom.anchor_right = 1.0
	bottom.offset_right = -12
	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 5)
	bottom.add_child(bcol)
	var top_row := HBoxContainer.new()
	bcol.add_child(top_row)
	_transport_title = _label("", 13, JADE)
	_transport_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_transport_title)
	_counter_label = _label("", 13, JADE)
	top_row.add_child(_counter_label)

	_timeline = ProgressBar.new()
	_timeline.custom_minimum_size.y = 10
	_timeline.show_percentage = false
	bcol.add_child(_timeline)

	var bot_row := HBoxContainer.new()
	bcol.add_child(bot_row)
	_hint_label = _label("", 12, PAPER)
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bot_row.add_child(_hint_label)
	bot_row.add_child(_label("空格 暂停/继续   |   左键旋转   右键平移   滚轮缩放   F 复位", 12, MUTED))


func _add_spin(parent: Control, title: String, init_val: float, low: float, high: float,
		step_val: float, suffix: String, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var cap := _label(title, 13, PAPER)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cap)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = step_val
	spin.value = init_val
	spin.suffix = suffix
	spin.custom_minimum_size.x = 88
	spin.value_changed.connect(on_change)
	row.add_child(spin)


func _process(delta: float) -> void:
	if running and not paused:
		step(delta)


func step(delta: float) -> void:
	if not running or delta <= 0.0:
		return
	var dt := delta * play_rate
	match phase:
		Phase.IDLE:
			_idle_time = fposmod(_idle_time + dt, _idle_len)
			_idle_elapsed += dt
			_seek_exact(HUB_ID, _idle_time)
			if not queued_state.is_empty():
				if _idle_elapsed >= interrupt_dwell:
					var next_id := queued_state
					queued_state = ""
					_begin_enter_atk(next_id)
			elif auto_cycle and _idle_elapsed >= idle_dwell:
				_begin_enter_atk(_pick_random_atk())
		Phase.ENTERING_ATK:
			_clip_time = minf(_clip_time + dt, _clip_len)
			_blend_t += dt
			var u := clampf(_blend_t / maxf(0.001, _blend_duration), 0.0, 1.0)
			_seek_exact(active_atk, _clip_time)
			_apply_blend(_smoothstep(u))
			if _blend_t >= _blend_duration:
				phase = Phase.PLAYING_ATK
		Phase.PLAYING_ATK:
			_clip_time = minf(_clip_time + dt, _clip_len)
			_seek_exact(active_atk, _clip_time)
			if _clip_time >= _clip_len:
				_begin_return_to_idle(false)
		Phase.RETURNING_IDLE:
			_idle_time = fposmod(_idle_time + dt, _idle_len)
			_blend_t += dt
			var u := clampf(_blend_t / maxf(0.001, _blend_duration), 0.0, 1.0)
			_seek_exact(HUB_ID, _idle_time)
			_apply_blend(_smoothstep(u))
			if _blend_t >= _blend_duration:
				phase = Phase.IDLE
				current_state = HUB_ID
				active_atk = ""
				_idle_elapsed = 0.0
	_update_floor_and_camera()
	_sync_ui()


func request_node(id: String) -> void:
	if not running:
		return
	if id == HUB_ID:
		queued_state = ""
		auto_cycle = false
		if _auto_btn:
			_auto_btn.set_pressed_no_signal(false)
		if phase != Phase.IDLE and phase != Phase.RETURNING_IDLE:
			_begin_return_to_idle(true)
		_sync_ui()
		return
	if not _atk_labels.has(id):
		return
	match phase:
		Phase.IDLE:
			queued_state = ""
			_begin_enter_atk(id)
		Phase.ENTERING_ATK, Phase.PLAYING_ATK:
			queued_state = id
			_begin_return_to_idle(true)
		Phase.RETURNING_IDLE:
			queued_state = id
	_sync_ui()


func _pick_random_atk() -> String:
	var pool: Array[String] = []
	for spec in ATK_SPECS:
		if spec.id != last_atk:
			pool.append(spec.id)
	return pool[rng.randi_range(0, pool.size() - 1)]


func _begin_enter_atk(id: String) -> void:
	_snapshot_and_reanchor()
	active_atk = id
	last_atk = id
	current_state = id
	_clip_time = 0.0
	_clip_len = player.get_animation(id).length
	_blend_t = 0.0
	_blend_duration = maxf(0.01, enter_blend)
	phase = Phase.ENTERING_ATK
	_seek_exact(active_atk, 0.0)
	_apply_blend(0.0)
	_update_floor_and_camera()


func _begin_return_to_idle(interrupted: bool) -> void:
	var cur_y := _pelvis_world_pos().y
	_snapshot_and_reanchor()
	_returning_from = active_atk
	current_state = HUB_ID
	_idle_time = 0.0
	_idle_elapsed = 0.0
	_blend_t = 0.0
	var base := interrupt_blend if interrupted else return_blend
	if absf(cur_y - _idle_world_y) > 2.0:
		base = maxf(base, 0.45)
	_blend_duration = maxf(0.01, base)
	phase = Phase.RETURNING_IDLE
	_seek_exact(HUB_ID, _idle_time)
	_apply_blend(0.0)
	_update_floor_and_camera()


func _snapshot_and_reanchor() -> void:
	var world_pelvis := skeleton.global_transform * skeleton.get_bone_global_pose(_pelvis_idx)
	var p_pelvis := world_pelvis.origin
	var p_head := _bone_world_pos(_head_idx)
	for i in skeleton.get_bone_count():
		_snap_pos[i] = skeleton.get_bone_pose_position(i)
		_snap_rot[i] = skeleton.get_bone_pose_rotation(i)
	var horiz := Vector2(p_head.x - p_pelvis.x, p_head.z - p_pelvis.z)
	var cur_world_yaw := actor_root.rotation.y + _anchor_local_yaw
	if horiz.length_squared() > 0.04:
		cur_world_yaw = atan2(horiz.x, horiz.y)
	actor_root.position = Vector3(p_pelvis.x, 0.0, p_pelvis.z)
	actor_root.rotation = Vector3(0.0, cur_world_yaw - _anchor_local_yaw, 0.0)
	var parent_world := _pelvis_parent_world()
	var reanchored := parent_world.affine_inverse() * world_pelvis
	_snap_pos[_pelvis_idx] = reanchored.origin
	_snap_rot[_pelvis_idx] = reanchored.basis.orthonormalized().get_rotation_quaternion()


func _apply_blend(weight: float) -> void:
	var w := clampf(weight, 0.0, 1.0)
	for i in skeleton.get_bone_count():
		var dst_p := skeleton.get_bone_pose_position(i)
		var dst_q := skeleton.get_bone_pose_rotation(i)
		var src_q := _snap_rot[i]
		if src_q.dot(dst_q) < 0.0:
			dst_q = -dst_q
		skeleton.set_bone_pose_position(i, _snap_pos[i].lerp(dst_p, w))
		skeleton.set_bone_pose_rotation(i, src_q.slerp(dst_q, w))


func _seek_exact(clip_id: String, t: float) -> void:
	player.assigned_animation = clip_id
	var anim := player.get_animation(clip_id)
	player.seek(clampf(t, 0.0, anim.length), true)


func _pelvis_parent_world() -> Transform3D:
	if _pelvis_parent_idx >= 0:
		return skeleton.global_transform * skeleton.get_bone_global_pose(_pelvis_parent_idx)
	return skeleton.global_transform


func _pelvis_world_pos() -> Vector3:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(_pelvis_idx)).origin


func _bone_world_pos(idx: int) -> Vector3:
	if idx < 0:
		return _pelvis_world_pos()
	return (skeleton.global_transform * skeleton.get_bone_global_pose(idx)).origin


func _measure_local_yaw() -> float:
	var p_pelvis := _pelvis_world_pos()
	var p_head := _bone_world_pos(_head_idx)
	return atan2(p_head.x - p_pelvis.x, p_head.z - p_pelvis.z) - actor_root.rotation.y


func _smoothstep(u: float) -> float:
	var x := clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _update_floor_and_camera() -> void:
	if floor_grid:
		floor_grid.position = Vector3(snappedf(actor_root.position.x, 5.0), -0.10, snappedf(actor_root.position.z, 5.0))
	if follow_camera:
		_update_focus_target(false)


func _update_focus_target(snap_now: bool) -> void:
	if not skeleton or not camera:
		return
	var focus := 0.5 * _pelvis_world_pos() + 0.25 * _bone_world_pos(_head_idx) + 0.25 * _bone_world_pos(_tail_idx)
	if snap_now or not _has_focus:
		var delta := focus - _last_focus if _has_focus else (focus - camera.target)
		camera.target += delta
		camera.home_target = focus
		_last_focus = focus
		_has_focus = true
	else:
		var smoothed := _last_focus.lerp(focus, 0.18)
		camera.target += smoothed - _last_focus
		camera.home_target = smoothed
		_last_focus = smoothed
	camera._refresh()


func reset_actor_origin() -> void:
	actor_root.position = Vector3.ZERO
	actor_root.rotation = Vector3.ZERO
	_has_focus = false
	_update_focus_target(true)


func set_active_view(enabled: bool) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	if camera:
		camera.set_process_input(enabled)
		camera.set_process_unhandled_input(enabled)
		if enabled:
			camera.make_current()
	if enabled and branch_menu:
		branch_menu.select(3)


func _sync_ui() -> void:
	if not _star_graph:
		return
	var edge_node := ""
	var edge_dir := 0
	var blend_u := 0.0
	var status := "待机锚点 · 悬停"
	var title := "待机锚点 · Idle_Anchor"
	var progress := _idle_time / maxf(0.01, _idle_len)
	var counter := "%.2f / %.2fs" % [_idle_time, _idle_len]

	match phase:
		Phase.IDLE:
			if not queued_state.is_empty():
				status = "待机过渡 → 准备切入【%s】" % _atk_labels.get(queued_state, queued_state)
			elif auto_cycle:
				status = "待机锚点 · %.2fs 后随机下一招" % maxf(0.0, idle_dwell - _idle_elapsed)
		Phase.ENTERING_ATK:
			edge_node = active_atk
			edge_dir = 1
			blend_u = _blend_t / maxf(0.01, _blend_duration)
			status = "融合入招：待机 →【%s】" % _atk_labels.get(active_atk, active_atk)
			title = "%s · %s" % [_atk_labels.get(active_atk, active_atk), active_atk]
			progress = _clip_time / maxf(0.01, _clip_len)
			counter = "%d / %d 帧   %.2fs" % [roundi(_clip_time * ATK_FPS), roundi(_clip_len * ATK_FPS), _clip_time]
		Phase.PLAYING_ATK:
			status = "正在播放：【%s】" % _atk_labels.get(active_atk, active_atk)
			title = "%s · %s" % [_atk_labels.get(active_atk, active_atk), active_atk]
			progress = _clip_time / maxf(0.01, _clip_len)
			counter = "%d / %d 帧   %.2f / %.2fs" % [
				roundi(_clip_time * ATK_FPS), roundi(_clip_len * ATK_FPS), _clip_time, _clip_len]
		Phase.RETURNING_IDLE:
			edge_node = _returning_from
			edge_dir = -1
			blend_u = _blend_t / maxf(0.01, _blend_duration)
			if queued_state.is_empty():
				status = "回待机：【%s】→ 待机锚点" % _atk_labels.get(_returning_from, _returning_from)
			else:
				status = "打断回待机：【%s】→ 待机 →【%s】" % [
					_atk_labels.get(_returning_from, _returning_from),
					_atk_labels.get(queued_state, queued_state)]
			title = "归位融合 · Idle_Anchor"
			progress = blend_u
			counter = "%.2f / %.2fs" % [_blend_t, _blend_duration]

	var phase_name: String = ["IDLE", "ENTERING_ATK", "PLAYING_ATK", "RETURNING_IDLE"][phase]
	_star_graph.set_view_state(current_state, phase_name, edge_node, edge_dir, blend_u, queued_state)
	_status_label.text = status
	_transport_title.text = title
	_timeline.value = clampf(progress * 100.0, 0.0, 100.0)
	_counter_label.text = counter
	_pause_btn.text = "播放" if paused else "暂停"


func _set_hint(msg: String) -> void:
	if _hint_label:
		_hint_label.text = msg


func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		paused = not paused
		_sync_ui()
		get_viewport().set_input_as_handled()


func _panel(parent: Control, anchor: Vector2, bounds: Rect2) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	panel.anchor_left = anchor.x
	panel.anchor_right = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_bottom = anchor.y
	panel.offset_left = bounds.position.x
	panel.offset_top = bounds.position.y
	panel.offset_right = bounds.end.x
	panel.offset_bottom = bounds.end.y
	return panel


func _label(title: String, font_size: int, color: Color) -> Label:
	var item := Label.new()
	item.text = title
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	return item


func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	return button


func _make_theme() -> Theme:
	var th := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	th.default_font = font
	th.default_font_size = 14
	th.set_stylebox("panel", "PanelContainer", _box(INK, EDGE, 12, 10))
	th.set_stylebox("normal", "Button", _box(Color("#203035"), Color("#38494e"), 9, 4))
	th.set_stylebox("hover", "Button", _box(Color("#2d4347"), Color("#607873"), 9, 4))
	var active := _box(Color("#21483e"), Color("#64b89c"), 9, 4)
	th.set_stylebox("pressed", "Button", active)
	th.set_stylebox("hover_pressed", "Button", active)
	th.set_color("font_color", "Button", PAPER)
	th.set_color("font_pressed_color", "Button", Color("#bcf8df"))
	th.set_color("font_color", "CheckButton", PAPER)
	th.set_stylebox("normal", "LineEdit", _box(Color("#0f191e"), EDGE, 5, 2))
	th.set_stylebox("background", "ProgressBar", _box(Color("#0f191e"), EDGE, 0, 0))
	th.set_stylebox("fill", "ProgressBar", _box(JADE, JADE, 0, 0))
	return th


func _box(fill: Color, border: Color, horizontal: int, vertical: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style
