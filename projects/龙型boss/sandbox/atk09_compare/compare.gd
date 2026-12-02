extends MarginContainer

signal page_requested(index: int)

const Orbit = preload("res://scripts/orbit_camera.gd")
const Original = preload("res://scripts/original_preview.gd")
const TARGET := "res://atk09_compare/baked/Atk_09_Local.glb"
const ClipLoader := preload("res://scripts/clip_loader.gd")
const ACTIONS := ["Atk_00.001", "Atk_01", "Atk_02", "Atk_06", "Atk_07", "Atk_08", "Atk_09"]
const RATES := [0.25, 0.5, 1.0, 1.5, 2.0]
const NATIVE := "AS_LYS_KJLDragon_Atk_09"
# Source centimetres converted to the local dragon's head-to-tail bind length.
const SCALE := 0.0045594492
const FPS := Original.FPS
const GRID := """shader_type spatial;
varying vec2 p;
void vertex(){ p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz/2.; }
void fragment(){
 vec2 line=abs(fract(p+.5)-.5)/max(fwidth(p),vec2(.0001));
 float grid=1.-smoothstep(0.,1.,min(line.x,line.y));
 ALBEDO=mix(vec3(.083,.112,.124),vec3(.122,.156,.17),grid);
 ROUGHNESS=1.;
}"""

var players: Array[AnimationPlayer] = []
var rigs: Array[Skeleton3D] = []
var markers: Array[PackedInt32Array] = []
var cameras: Array[Orbit] = []
var screens: Array[SubViewportContainer] = []
var ready_to_play := false
var elapsed := 0.0
var last := 0
var playing := true
var rate := 1.0
var status := Label.new()
var slider := HSlider.new()
var play := Button.new()
var follow := CheckButton.new()
var angle := OptionButton.new()
var chosen_action := ACTIONS.find("Atk_09")
var action_menu := OptionButton.new()
var speed := OptionButton.new()
var clip_bounds := {}
var zoom_factor := 1.0
var counter := Label.new()
var fixed_bounds := AABB()
var views := [Vector2(1.12, 0.23), Vector2(PI/2, 0), Vector2(0, PI/2-0.001)]
var page_host: Node = null
var branch_menu: OptionButton = null


func _ready() -> void:
	if page_host == null:
		get_window().title = "亢金龙动作对照"
	var font := SystemFont.new()
	font.font_names = ["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"]
	theme = Theme.new()
	theme.default_font = font
	for key in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		add_theme_constant_override(key, 12)
	var col := VBoxContainer.new()
	add_child(col)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	col.add_child(title)
	var heading := Label.new()
	if page_host != null:
		branch_menu = OptionButton.new()
		branch_menu.add_item("龙形 Boss 试映台")
		branch_menu.add_item("原版动作对照（7段）")
		branch_menu.add_item("提示词版 AC")
		branch_menu.add_item("原生 7 段米字 AC")
		branch_menu.select(1)
		branch_menu.tooltip_text = "切换试映分支"
		branch_menu.item_selected.connect(func(i: int): page_requested.emit(i))
		title.add_child(branch_menu)
		heading.text = "原版 511 骨 / 本地 94 骨 · 7 段同屏对照"
		heading.add_theme_font_size_override("font_size", 18)
	else:
		heading.text = "亢金龙动作对照"
		heading.add_theme_font_size_override("font_size", 22)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(heading)
	for action in ACTIONS:
		action_menu.add_item(action)
	action_menu.select(chosen_action)
	action_menu.disabled = true
	action_menu.tooltip_text = "选择两侧同步播放的动作"
	action_menu.item_selected.connect(select_action)
	title.add_child(action_menu)
	for caption in ["斜视", "侧视", "俯视"]:
		angle.add_item(caption)
	angle.item_selected.connect(func(_id): refresh_views())
	title.add_child(angle)
	var zoom := OptionButton.new()
	for text in ["全身", "放大 1.5×", "放大 2×"]:
		zoom.add_item(text)
	zoom.item_selected.connect(func(i):
		zoom_factor = [1., 1.5, 2.][i]
		refresh_views())
	title.add_child(zoom)
	follow.text = "跟随龙身"
	follow.button_pressed = true
	follow.toggled.connect(func(_on): refresh_views())
	title.add_child(follow)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	add_stage(row, "亢金龙原版   /   511 骨", Original.SOURCE, NATIVE, SCALE)
	add_stage(row, "本地龙   /   94 骨", TARGET, "Atk_09_Local", 1.0)
	col.add_child(status)
	var bar := HBoxContainer.new()
	col.add_child(bar)
	play.text = "暂停"
	play.pressed.connect(toggle_play)
	bar.add_child(play)
	for step in [-1, 1]:
		var btn := Button.new()
		btn.text = "上一帧" if step < 0 else "下一帧"
		btn.pressed.connect(func(): seek_frame(roundi(elapsed*FPS)+step))
		bar.add_child(btn)
	speed.tooltip_text = "播放速度"
	for value in RATES:
		speed.add_item("%s×" % String.num(value))
	speed.select(2)
	speed.item_selected.connect(func(i): rate = RATES[i])
	bar.add_child(speed)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.step = 1
	slider.value_changed.connect(func(f): seek_frame(roundi(f)))
	bar.add_child(slider)
	counter.custom_minimum_size.x = 178
	bar.add_child(counter)
	if players.size() != 2:
		return
	action_menu.disabled = false
	resized.connect(refresh_views)
	select_action(chosen_action)


func select_action(index: int) -> void:
	var name_key: String = ACTIONS[index].replace(".", "_")
	var native_clip := "AS_LYS_KJLDragon_" + name_key
	var local_clip := name_key + "_Local"
	var target := players[1]
	var error := ""
	if not players[0].has_animation(native_clip):
		error = "找不到原版动作 " + native_clip
	elif not target.has_animation(local_clip):
		var path := TARGET.get_base_dir().path_join(local_clip + ".glb")
		error = ClipLoader.new().load_clip(path, target, local_clip, false)
	if error.is_empty() and absf(players[0].get_animation(native_clip).length-target.get_animation(local_clip).length)>0.001:
		error = "原版与本地动作时长不一致"
	if not error.is_empty():
		action_menu.select(chosen_action)
		status.text = error
		return
	chosen_action = index
	players[0].play(native_clip)
	target.play(local_clip)
	last = roundi(target.get_animation(local_clip).length*FPS)
	slider.set_block_signals(true)
	slider.max_value = last
	slider.set_block_signals(false)
	if not clip_bounds.has(index):
		for f in range(0,last+8,8):
			pose(mini(f,last)/FPS)
			var b := bounds_now()
			fixed_bounds = b if f == 0 else fixed_bounds.merge(b)
		clip_bounds[index] = fixed_bounds
	else:
		fixed_bounds = clip_bounds[index]
	ready_to_play = true
	status.text = "同帧 · 同机位 · 按体长等比显示      空格 播放 / 暂停      ← → 逐帧"
	draw_time(0.0)


func add_stage(row: Control, caption: String, path: String, clip: String, model_scale: float) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var label := Label.new()
	label.text = caption
	col.add_child(label)
	var screen := SubViewportContainer.new()
	screen.stretch = true
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(screen)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen.add_child(viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#354953")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#edf4ff")
	env.ambient_light_energy = 0.85
	var environment := WorldEnvironment.new()
	environment.environment = env
	viewport.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48,-36,0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 170
	viewport.add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(500,500)
	floor_mesh.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = GRID
	floor_mesh.material_override = material
	floor_mesh.position.y = -2.5
	viewport.add_child(floor_mesh)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path,state) != OK:
		status.text = "无法读取 " + path
		return
	var model := doc.generate_scene(state,FPS)
	if not model:
		status.text = "无法实例化 " + path
		return
	model.scale *= model_scale
	viewport.add_child(model)
	var clips := model.find_children("*","AnimationPlayer",true,false)
	var bones := model.find_children("*","Skeleton3D",true,false)
	if clips.is_empty() or bones.is_empty() or not clips[0].has_animation(clip):
		status.text = "找不到骨架或动作 " + clip
		return
	var player: AnimationPlayer = clips[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.get_animation(clip).loop_mode = Animation.LOOP_NONE
	player.play(clip)
	player.advance(0)
	players.append(player)
	var rig: Skeleton3D = bones[0]
	rigs.append(rig)
	var ids := PackedInt32Array()
	for i in rig.get_bone_count():
		var id := String(rig.get_bone_name(i))
		if id.begins_with("weiba_") or id.begins_with("neck_") or id.begins_with("spine_") or id in ["head","WeiBa_22","foot_r","foot_l","hand_l","hand_r"] or clip == "Atk_09_Local":
			ids.append(i)
	markers.append(ids)
	var cam := Orbit.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.distance = 95
	cam.far = 320
	viewport.add_child(cam)
	cam.set_process_input(false)
	cam.set_process_unhandled_input(false)
	cameras.append(cam)
	screens.append(screen)


func bounds_now() -> AABB:
	var first := rigs[0].to_global(rigs[0].get_bone_global_pose(markers[0][0]).origin)
	var box := AABB(first,Vector3.ZERO)
	for i in rigs.size():
		for bone in markers[i]:
			box = box.expand(rigs[i].to_global(rigs[i].get_bone_global_pose(bone).origin))
	return box


func refresh_views() -> void:
	if not ready_to_play:
		return
	var box := bounds_now() if follow.button_pressed else fixed_bounds
	var angles: Vector2 = views[angle.selected]
	for i in cameras.size():
		var cam := cameras[i]
		cam.yaw = angles.x
		cam.pitch = angles.y
		cam.target = box.get_center()
		cam._refresh()
		var aspect := screens[i].size.x/maxf(1,screens[i].size.y)
		if follow.button_pressed:
			# Stable zoom while following; one unit has the same size in both panes.
			cam.size = maxf(30., 33./maxf(.1,aspect))
		else:
			var axes := cam.global_basis
			cam.size = 1.12*maxf(axes.y.abs().dot(box.size)+3, (axes.x.abs().dot(box.size)+3)/maxf(.1,aspect))
		cam.size /= zoom_factor


func pose(seconds: float) -> void:
	for p in players:
		p.seek(minf(seconds,p.current_animation_length),true)


func draw_time(seconds: float) -> void:
	elapsed = seconds
	pose(elapsed)
	refresh_views()
	var f := roundi(elapsed*FPS)
	slider.set_value_no_signal(f)
	counter.text = "%d / %d 帧     %.2f 秒" % [f,last,elapsed]


func seek_frame(frame: int) -> void:
	if ready_to_play:
		playing = false
		play.text = "播放"
		draw_time(clampi(frame,0,last)/FPS)


func toggle_play() -> void:
	if ready_to_play:
		playing = not playing
		play.text = "暂停" if playing else "播放"


func _process(delta: float) -> void:
	if ready_to_play and playing:
		draw_time(fposmod(elapsed+delta*rate,last/FPS))


func set_active_view(enabled: bool) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	for screen in screens:
		if screen.get_child_count() > 0 and screen.get_child(0) is SubViewport:
			var viewport: SubViewport = screen.get_child(0)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	if enabled:
		if branch_menu:
			branch_menu.select(1)
		call_deferred("refresh_views")


func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and ready_to_play:
		match event.keycode:
			KEY_SPACE:
				if not event.echo: toggle_play()
			KEY_LEFT: seek_frame(roundi(elapsed*FPS)-1)
			KEY_RIGHT: seek_frame(roundi(elapsed*FPS)+1)
			_: return
		get_viewport().set_input_as_handled()
