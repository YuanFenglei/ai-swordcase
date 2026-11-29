extends Node3D
var Scale := preload("res://球面基础/scale.gd").new()
var config_path := "res://球面基础/tuning.cfg"
const Actor = preload("res://通用组件/billboard_actor.gd")
const Stick = preload("res://通用组件/joystick.gd")
const TouchButton = preload("res://通用组件/touch_button.gd")
const Combat = preload("res://球面基础/combat.gd")
var radius := Scale.RADII[Scale.DEFAULT_INDEX]
var radius_index := Scale.DEFAULT_INDEX
# Parallel-transported frame avoids longitude/pole singularities and control flips.
var surface_frame := Basis.IDENTITY
var player: Node3D
var hero
var camera: Camera3D
var planet: MeshInstance3D
var planet_material: ShaderMaterial
var markers: Node3D
var joystick
var yaw := 0.0
var pitch := Scale.CAMERA_PITCH
var distance := Scale.CAMERA_DISTANCE
var overview := false
var paused := false
var drag_mouse := false
var drag_touch := -1
var travelled := 0.0
var walk_time := 0.0
var stats: Label
var pause_button: Button
var overview_button: Button
var size_buttons: Array[Button] = []
var combat
var facing_local := Vector3.FORWARD
var facing_arrow: Node3D
var fire_button: Button
var combat_status: Label
var health_bar: ProgressBar
var settings_panel: Control
var settings_was_paused := false
var retry_button: Button
var ui_root: Control


func _ready() -> void:
	var config_error: String = Scale.load_file(config_path)
	if not config_error.is_empty():
		push_error(config_error)
		get_tree().quit(1)
		return
	radius_index = Scale.DEFAULT_INDEX
	radius = Scale.RADII[radius_index]
	yaw = Scale.CAMERA_YAW
	pitch = Scale.CAMERA_PITCH
	distance = Scale.CAMERA_DISTANCE
	get_window().title = "彩绘星灵 · 星球竖屏试玩"
	_build_world()
	_build_player()
	_build_ui()
	apply_radius(radius_index)
	combat = Combat.new()
	add_child(combat)
	combat.setup(self)
	update_camera(0.0, true)


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://球面基础/space.gdshader")
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b4cfdf")
	environment.ambient_light_energy = 0.68
	env.environment = environment
	add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -32, 0)
	light.light_color = Color("fff0d1")
	light.light_energy = 1.15
	add_child(light)
	planet = MeshInstance3D.new()
	planet.name = "SphericalGround"
	planet_material = ShaderMaterial.new()
	planet_material.shader = preload("res://球面基础/planet.gdshader")
	planet.material_override = planet_material
	add_child(planet)
	markers = Node3D.new()
	add_child(markers)
	camera = Camera3D.new()
	camera.fov = Scale.CAMERA_FOV
	camera.near = 0.1
	camera.far = 1000.0
	camera.current = true
	add_child(camera)


func _build_player() -> void:
	player = Node3D.new()
	player.name = "Player"
	add_child(player)
	hero = Actor.new()
	hero.setup("hero")
	hero.sprite.pixel_size = Scale.HERO_HEIGHT / 224.0
	# Existing atlas, size and animation; world-Y billboard cannot stand on a sphere.
	hero.sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	player.add_child(hero)
	var shadow := MeshInstance3D.new()
	var disk := CylinderMesh.new()
	disk.top_radius = 0.43
	disk.bottom_radius = 0.43
	disk.height = 0.008
	shadow.mesh = disk
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.025, 0.08, 0.10, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = mat
	shadow.position.y = 0.015
	player.add_child(shadow)
	facing_arrow = MeshInstance3D.new()
	var arrow := ImmediateMesh.new()
	arrow.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	arrow.surface_add_vertex(Vector3(-0.22, 0.07, -0.85))
	arrow.surface_add_vertex(Vector3(0, 0.07, -1.55))
	arrow.surface_add_vertex(Vector3(0.22, 0.07, -0.85))
	arrow.surface_end()
	facing_arrow.mesh = arrow
	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.albedo_color = Color(0.49, 0.97, 1.0, 0.85)
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Direction is a HUD aid: keep it readable when the billboard covers the floor.
	arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arrow_mat.no_depth_test = true
	arrow_mat.render_priority = 2
	facing_arrow.material_override = arrow_mat
	player.add_child(facing_arrow)


func apply_radius(index: int) -> void:
	radius_index = clampi(index, 0, Scale.RADII.size() - 1)
	radius = Scale.RADII[radius_index]
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 512
	sphere.rings = 256
	planet.mesh = sphere
	planet_material.set_shader_parameter("radius", radius)
	for child in markers.get_children():
		markers.remove_child(child)
		child.queue_free()
	_build_ruler()
	_build_start_landmark()
	if is_instance_valid(combat):
		combat.reset()
	for i in size_buttons.size():
		size_buttons[i].disabled = i == radius_index
	_sync_player()
	update_camera(0, true)
	_refresh_stats()


func _build_ruler() -> void:
	# Paint-only metre markers sit on the true sphere and never obstruct walking.
	for i in 9:
		var arc := float(i) * Scale.MARKER_SPACING / radius
		var frame := Basis(Vector3.RIGHT, -arc)
		var tick := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.025, 0.12)
		tick.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("f6d49a")
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tick.material_override = mat
		markers.add_child(tick)
		tick.transform = Transform3D(frame, frame.y * (radius + 0.02))
		var label := Label3D.new()
		label.text = "%d m" % (i * 5)
		label.font_size = 40
		label.pixel_size = 0.012
		label.modulate = Color("ffe5b1")
		label.outline_size = 8
		label.visibility_range_end = 18.0
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		markers.add_child(label)
		label.transform = Transform3D(frame, frame.y * (radius + 0.20) + frame.x * 1.2)


func _build_start_landmark() -> void:
	# Fixed 2.5 metres left/front of spawn, clear of the W-only circuit.
	var anchor := Node3D.new()
	anchor.name = "StartLandmark"
	markers.add_child(anchor)
	var tangent := Vector3(-2.0, 0, -1.5)
	var frame := Basis(Vector3.UP.cross(tangent).normalized(), tangent.length() / radius)
	anchor.transform = Transform3D(frame, frame.y * radius)
	var mast := preload("res://art/af/AF_11_mast.glb").instantiate()
	mast.scale = Vector3.ONE * (4.2 / 32.226967)
	mast.position.y = 0.12
	anchor.add_child(mast)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffc35c")
	gold.emission_enabled = true
	gold.emission = Color("ffab38")
	gold.emission_energy_multiplier = 0.35
	gold.roughness = 0.6
	for mesh in mast.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = gold
	var base := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.85
	cylinder.bottom_radius = 1.0
	cylinder.height = 0.2
	base.mesh = cylinder
	base.material_override = gold
	base.position.y = 0.08
	anchor.add_child(base)
	var sign := Label3D.new()
	sign.text = "起点"
	sign.font = preload("res://球面基础/fonts/NotoSansSC.ttf")
	sign.font_size = 40
	sign.pixel_size = 0.01
	sign.modulate = Color("ffe3a0")
	sign.outline_size = 10
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position.y = 4.75
	sign.visibility_range_end = 35.0
	anchor.add_child(sign)


func _physics_process(delta: float) -> void:
	if paused:
		return
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		input.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		input.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		input.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		input.y += 1
	step_motion((input + joystick.direction).limit_length(), delta)
	update_camera(delta)
	if is_instance_valid(combat):
		combat.tick(delta)
	_refresh_stats()


func step_motion(input: Vector2, delta: float, animate_billboard: bool = true) -> void:
	if paused or delta <= 0.0:
		return
	if is_instance_valid(combat) and combat.health <= 0.0:
		return
	input = input.limit_length()
	var view_frame := surface_frame * Basis(Vector3.UP, yaw)
	var tangent := view_frame * Vector3(input.x, 0, input.y)
	if tangent.length_squared() > 0.000001:
		facing_local = (Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)).normalized()
		var arc_length := tangent.length() * Scale.MOVE_SPEED * delta
		var axis := surface_frame.y.cross(tangent.normalized()).normalized()
		surface_frame = (Basis(axis, arc_length / radius) * surface_frame).orthonormalized()
		travelled += arc_length
		if animate_billboard:
			walk_time = fmod(walk_time + delta, 0.6)
			hero.sprite.frame = int(walk_time * 10.0) % 6
			if absf(input.x) > 0.01:
				hero.sprite.flip_h = input.x < 0
	elif animate_billboard:
		walk_time = 0.0
		hero.sprite.frame = 1
	_sync_player()


func _sync_player() -> void:
	player.transform = Transform3D(surface_frame, surface_frame.y * radius)
	hero.rotation.y = yaw
	if is_instance_valid(facing_arrow):
		facing_arrow.rotation.y = atan2(-facing_local.x, -facing_local.z)
	var screen_right := facing_local.dot(Basis(Vector3.UP, yaw).x)
	if absf(screen_right) > 0.05:
		hero.sprite.flip_h = screen_right < 0


func update_camera(delta: float, immediate := false) -> void:
	pitch = clampf(pitch, Scale.CAMERA_MIN_PITCH, Scale.CAMERA_MAX_PITCH)
	camera.fov = Scale.OVERVIEW_FOV if overview else Scale.CAMERA_FOV
	# Limit extreme horizontal perspective on ultrawide windows.
	var viewport_size := get_viewport().get_visible_rect().size
	if not overview and Scale.WIDE_ASPECT_LIMIT > 0.0:
		var aspect := viewport_size.x / maxf(1.0, viewport_size.y)
		camera.fov = rad_to_deg(
			(
				2.0
				* atan(
					(
						tan(deg_to_rad(Scale.CAMERA_FOV) * 0.5)
						* minf(1.0, Scale.WIDE_ASPECT_LIMIT / aspect)
					)
				)
			)
		)
	camera.far = maxf(1000.0, radius * 12.0)
	var up := surface_frame.y
	var frame := surface_frame * Basis(Vector3.UP, yaw)
	var focus := player.position + up * Scale.CAMERA_FOCUS_HEIGHT
	var desired := focus + (frame.z * cos(pitch) + up * sin(pitch)) * distance
	if overview:
		focus = Vector3.ZERO
		# Fit the entire globe in either portrait or landscape using the short FOV.
		var half_fov := deg_to_rad(camera.fov) * 0.5
		if viewport_size.x < viewport_size.y:
			half_fov = atan(tan(half_fov) * viewport_size.x / viewport_size.y)
		desired = (
			(up * 0.9 + frame.z * 0.43).normalized()
			* radius
			/ sin(half_fov)
			* Scale.OVERVIEW_MARGIN
		)
	camera.position = (
		desired
		if immediate or overview
		else camera.position.lerp(desired, 1 - exp(-delta * Scale.CAMERA_FOLLOW_SPEED))
	)
	# Clamp the smoothed camera outside the solid globe during fast turns/scale edits.
	if camera.position.length() < radius + 0.4:
		camera.position = camera.position.normalized() * (radius + 0.4)
	var look_up := up if not overview else frame.y
	camera.look_at(focus, look_up)


func reset_view() -> void:
	yaw = Scale.CAMERA_YAW
	pitch = Scale.CAMERA_PITCH
	distance = Scale.CAMERA_DISTANCE
	overview = false
	overview_button.text = "星球全景"
	_sync_player()
	update_camera(0, true)


func toggle_overview() -> void:
	overview = not overview
	overview_button.text = "回到角色" if overview else "星球全景"
	update_camera(0, true)


func set_paused(value: bool) -> void:
	paused = value
	joystick.release()
	joystick.input_enabled = not paused
	drag_touch = -1
	drag_mouse = false
	pause_button.text = "继续" if paused else "暂停"
	_refresh_stats()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(joystick):
		set_paused(true)


func _input(event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		and not event.pressed
		and event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	):
		drag_mouse = false
	if (
		event is InputEventScreenTouch
		and event.index == drag_touch
		and (not event.pressed or event.canceled)
	):
		drag_touch = -1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if settings_panel.visible:
				close_settings()
			else:
				set_paused(not paused)
		if paused:
			return
		if event.physical_keycode == KEY_R:
			reset_view()
		if event.physical_keycode == KEY_O:
			toggle_overview()
		if event.physical_keycode == KEY_P:
			toggle_fire()
	if paused:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			drag_mouse = true
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(
				distance - Scale.WHEEL_ZOOM_STEP,
				Scale.CAMERA_MIN_DISTANCE,
				Scale.CAMERA_MAX_DISTANCE
			)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(
				distance + Scale.WHEEL_ZOOM_STEP,
				Scale.CAMERA_MIN_DISTANCE,
				Scale.CAMERA_MAX_DISTANCE
			)
	if event is InputEventMouseMotion and drag_mouse:
		orbit(event.relative)
	if (
		event is InputEventScreenTouch
		and event.pressed
		and not event.canceled
		and drag_touch < 0
		and event.position.x > get_viewport().get_visible_rect().size.x * 0.45
	):
		drag_touch = event.index
	if event is InputEventScreenDrag and event.index == drag_touch:
		orbit(event.relative)


func orbit(relative: Vector2) -> void:
	yaw -= relative.x * Scale.YAW_SENSITIVITY
	pitch = clampf(
		pitch + relative.y * Scale.PITCH_SENSITIVITY, Scale.CAMERA_MIN_PITCH, Scale.CAMERA_MAX_PITCH
	)
	_sync_player()


func toggle_fire() -> void:
	if is_instance_valid(combat):
		combat.set_firing(not combat.firing)
	_refresh_stats()


func restart_combat() -> void:
	if paused or not is_instance_valid(combat):
		return
	combat.reset()
	_refresh_stats()


func _button(text: String, action: Callable, parent: Node) -> Button:
	var button := TouchButton.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.focus_mode = Control.FOCUS_NONE
	button.touch_allowed = func():
		return (
			not is_instance_valid(settings_panel)
			or not settings_panel.visible
			or settings_panel.is_ancestor_of(button)
		)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := Control.new()
	ui_root = ui
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	var theme := Theme.new()
	theme.default_font_size = 20
	var font := FontVariation.new()
	font.base_font = preload("res://球面基础/fonts/NotoSansSC.ttf")
	font.variation_opentype = {"wght": 500.0}
	font.variation_embolden = 0.5
	theme.default_font = font
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("243e50") if state != "pressed" else Color("3d6c78")
		if state == "disabled":
			style.bg_color = Color("26323e")
		style.set_corner_radius_all(14)
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		theme.set_stylebox(state, "Button", style)
	ui.theme = theme
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 28
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(top)
	var heading := HBoxContainer.new()
	top.add_child(heading)
	var title := Label.new()
	title.text = "彩绘星灵"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	pause_button = _button("暂停", func(): set_paused(not paused), heading)
	pause_button.custom_minimum_size = Vector2(88, 66)
	var settings_button := _button("设置", open_settings, heading)
	settings_button.custom_minimum_size = Vector2(88, 66)
	var subtitle := Label.new()
	subtitle.text = "星球漫步  ·  竖屏试玩"
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.modulate = Color("a9c9ce")
	top.add_child(subtitle)
	combat_status = Label.new()
	combat_status.add_theme_color_override("font_color", Color("ffd1bd"))
	top.add_child(combat_status)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size.y = 8
	health_bar.show_percentage = false
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_fill := StyleBoxFlat.new()
	health_fill.bg_color = Color("8fdfbe")
	health_fill.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("fill", health_fill)
	top.add_child(health_bar)
	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 24
	bottom.offset_right = -24
	bottom.offset_top = -214
	bottom.offset_bottom = -54
	bottom.add_theme_constant_override("separation", 16)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bottom)
	joystick = Stick.new()
	joystick.custom_minimum_size = Vector2(146, 146)
	joystick.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(joystick)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(spacer)
	var controls := VBoxContainer.new()
	controls.custom_minimum_size.x = 166
	controls.add_theme_constant_override("separation", 10)
	bottom.add_child(controls)
	overview_button = _button("星球全景", toggle_overview, controls)
	fire_button = _button("开启射击", toggle_fire, controls)
	fire_button.custom_minimum_size.y = 90
	var fire_style := StyleBoxFlat.new()
	fire_style.bg_color = Color("347d80")
	fire_style.set_corner_radius_all(20)
	fire_button.add_theme_stylebox_override("normal", fire_style)
	retry_button = _button("重新试打", restart_combat, controls)
	retry_button.hide()
	var hint := Label.new()
	hint.text = "左侧摇杆移动 · 右侧滑动观察 · 沿青色箭头射击"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.modulate = Color("c6d1e5")
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_left = 24
	hint.offset_right = -24
	hint.offset_top = -42
	hint.offset_bottom = -18
	ui.add_child(hint)
	_build_settings(ui)
	ui.resized.connect(_layout_ui)
	_layout_ui()


func _build_settings(ui: Control) -> void:
	settings_panel = Control.new()
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(settings_panel)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.05, 0.09, 0.92)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	settings_panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)
	_button("返回试玩", close_settings, box)
	var title := Label.new()
	title.text = "视角与试作设置"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	stats = Label.new()
	stats.add_theme_font_size_override("font_size", 18)
	box.add_child(stats)
	var zoom := HBoxContainer.new()
	box.add_child(zoom)
	_button(
		"拉近 ＋",
		func(): distance = maxf(Scale.CAMERA_MIN_DISTANCE, distance - Scale.BUTTON_ZOOM_STEP),
		zoom
	)
	_button(
		"拉远 －",
		func(): distance = minf(Scale.CAMERA_MAX_DISTANCE, distance + Scale.BUTTON_ZOOM_STEP),
		zoom
	)
	_button("重置视角", reset_view, box)
	_button(
		"测量网格",
		func():
			planet_material.set_shader_parameter(
				"show_grid", not planet_material.get_shader_parameter("show_grid")
			),
		box
	)
	for i in Scale.RADII.size():
		var index := i
		size_buttons.append(
			_button(
				["小", "中", "大"][i] + " · %d m" % (Scale.RADII[i] * 2.0),
				func(): apply_radius(index),
				box
			)
		)
	_button(
		"重新试打",
		func():
			close_settings()
			set_paused(false)
			restart_combat(),
		box
	)
	var help := Label.new()
	help.text = "移动决定射击方向，停步后仍沿原方向发射。\n避开敌人脚下的红圈；生命耗尽后可以重试。\n设置期间暂停，返回后恢复原状态。\n\n桌面辅助：WASD 移动，P 射击，Esc 暂停。"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 18)
	box.add_child(help)
	settings_panel.hide()


func _layout_ui() -> void:
	# Keep touch targets legible in a narrow portrait window without changing 3D scale.
	var view_size := get_viewport().get_visible_rect().size
	ui_root.scale = Vector2.ONE
	if view_size.x < 500.0:
		var factor := view_size.x / 540.0
		ui_root.scale = Vector2.ONE * factor
		ui_root.size = view_size / factor


func open_settings() -> void:
	if settings_panel.visible:
		return
	settings_was_paused = paused
	set_paused(true)
	settings_panel.show()


func close_settings() -> void:
	settings_panel.hide()
	set_paused(settings_was_paused)


func _refresh_stats() -> void:
	if not is_instance_valid(stats):
		return
	stats.text = (
		"星球直径 %d m · 人物 %.1f m\n移速 %.1f m/s · 已走 %.1f m"
		% [radius * 2, Scale.HERO_HEIGHT, Scale.MOVE_SPEED, travelled]
	)
	if is_instance_valid(combat):
		combat_status.text = (
			"生命 %d / 100   ·   击败 %d%s"
			% [combat.health, combat.defeated, "  ·  已暂停" if paused else ""]
		)
		if combat.health <= 0:
			combat_status.text = "已倒下  ·  点击右下方重新试打"
		health_bar.value = combat.health
		retry_button.visible = combat.health <= 0
		fire_button.visible = combat.health > 0
		fire_button.text = "停止射击" if combat.firing else "开启射击"
		fire_button.disabled = paused or combat.health <= 0
