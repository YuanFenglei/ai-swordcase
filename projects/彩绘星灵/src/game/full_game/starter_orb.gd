extends "res://通用组件/touch_button.gd"
## One independently tappable offer. The portrait stays hidden throughout the opening burst.
signal awakened
signal chosen

const Catalog = preload("res://full_game/catalog.gd")
const ActivePortrait = preload("res://full_game/active_portrait.gd")
const BLOOM := "res://full_game/art/ui/starter_bloom.png"
const TAPS := 3
const WAKE_PROGRESS := "轻点唤醒  %d/%d"
const TINTS := [Color("b45e63"), Color("ab843f"), Color("54899c")]
const NAMES := ["赤红星灵球", "金黄星灵球", "湛蓝星灵球"]
const STATUS_INK := Color("f5efe0")
const CHOSEN_INK := Color("ffdb83")

var species := ""
var _tint := Color.WHITE
var _orb: TextureRect
var _bloom: TextureRect
var _portrait: TextureRect
var _name_plate: TextureRect
var _name_label: Label
var _progress: Label
var _taps := 0
var _revealed := false
var _selected := false
var _quiet := false
var _burst := 0.0
var _tap_tween: Tween


func setup(index: int, pet: String, atlas: Texture2D, settings: Dictionary, plate_texture: Texture2D) -> void:
	species = pet
	_tint = TINTS[index]
	_quiet = settings.get("reduce_flash", false) or settings.get("low_fx", false)
	touch_allowed = is_visible_in_tree
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_orb = _image("Shell")
	_orb.texture = _slice(atlas, index)
	_bloom = _image("Bloom")
	_bloom.texture = load(BLOOM)
	_bloom.modulate = Color.WHITE.lerp(_tint, 0.20)
	_bloom.hide()
	_portrait = _image("Portrait")
	_portrait.hide()
	_name_plate = _image("NamePlate")
	_name_plate.texture = plate_texture
	_name_plate.stretch_mode = TextureRect.STRETCH_SCALE
	_name_label = _label("NameLabel", NAMES[index], Color("fff3d9"))
	_name_label.add_theme_color_override("font_outline_color", Color("15202bd0"))
	_name_label.add_theme_constant_override("outline_size", 2)
	_progress = _label("Progress", WAKE_PROGRESS % [_taps, TAPS], STATUS_INK)
	_progress.add_theme_color_override("font_outline_color", Color("14212de0"))
	_progress.add_theme_constant_override("outline_size", 2)
	pressed.connect(_tap)
	resized.connect(_layout)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_layout()


func _slice(atlas: Texture2D, index: int) -> Texture2D:
	if atlas == null:
		return null
	var region := AtlasTexture.new()
	var width := atlas.get_width() / 3.0
	region.atlas = atlas
	region.region = Rect2(index * width, 0, width, atlas.get_height())
	region.filter_clip = true
	return region


func _image(node_name: String) -> TextureRect:
	var image := TextureRect.new()
	image.name = node_name
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(image)
	return image


func _label(node_name: String, value: String, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_name_label.add_theme_font_size_override("font_size", clampi(roundi(size.y * 0.087), 14, 23))
	_progress.add_theme_font_size_override("font_size", clampi(roundi(size.y * 0.066), 12, 17))
	var name_h := _name_label.get_minimum_size().y
	var progress_h := _progress.get_minimum_size().y
	var padding := clampf(size.y * 0.018, 3, 6)
	var plate_h := name_h + 2.0 * padding
	var plate_w := minf(size.x - 4.0 * padding, maxf(plate_h * 4.0, _name_label.get_minimum_size().x + 18))
	_progress.position = Vector2(0, size.y - padding - progress_h)
	_progress.size = Vector2(size.x, progress_h)
	_name_plate.position = Vector2((size.x - plate_w) * 0.5, _progress.position.y - padding - plate_h)
	_name_plate.size = Vector2(plate_w, plate_h)
	_name_label.position = _name_plate.position + Vector2(0, padding)
	_name_label.size = Vector2(plate_w, name_h)
	var extent := minf(maxf(_name_plate.position.y - 2.0 * padding, 1.0), size.x * 0.92)
	var center := Vector2(size.x * 0.5, _name_plate.position.y * 0.5)
	var layers: Array[TextureRect] = [_orb, _bloom, _portrait]
	for art in layers:
		art.position = (center - Vector2.ONE * extent * 0.5).round()
		art.size = Vector2.ONE * extent
		art.pivot_offset = art.size * 0.5
	queue_redraw()


func _tap() -> void:
	if _revealed:
		chosen.emit()
		return
	if _taps >= TAPS:
		return
	_taps += 1
	_progress.text = WAKE_PROGRESS % [_taps, TAPS]
	if _tap_tween != null:
		_tap_tween.kill()
	_orb.scale = Vector2.ONE
	_orb.rotation = 0.0
	if _taps == TAPS:
		_open()
	elif not _quiet:
		_tap_tween = create_tween().set_parallel(true)
		_orb.scale = Vector2(1.09, 0.94)
		_orb.rotation = 0.075 if _taps % 2 == 0 else -0.075
		_tap_tween.tween_property(_orb, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
		_tap_tween.tween_property(_orb, "rotation", 0.0, 0.19)
	queue_redraw()


func _open() -> void:
	_progress.text = "星光绽放中…"
	var opening := create_tween()
	var duration := 0.24 if _quiet else 0.50
	opening.tween_method(_set_burst, 0.01, 0.66, duration)
	opening.parallel().tween_property(_orb, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD)
	if not _quiet:
		opening.parallel().tween_property(_orb, "scale", Vector2.ONE * 1.14, duration)
	opening.tween_callback(_show_pet)
	opening.tween_method(_set_burst, 0.66, 1.0, 0.30)
	opening.parallel().tween_property(_portrait, "modulate:a", 1.0, 0.20)
	if not _quiet:
		opening.parallel().tween_property(_portrait, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK)


func _show_pet() -> void:
	var full_art: Texture2D = load(Catalog.portrait_path(species))
	if full_art != null:
		var cropped := AtlasTexture.new()
		cropped.atlas = full_art
		cropped.region = ActivePortrait.portrait_region(full_art)
		_portrait.texture = cropped
	_revealed = true
	_orb.hide()
	_portrait.modulate.a = 0
	_portrait.scale = Vector2.ONE if _quiet else Vector2.ONE * 0.78
	_portrait.show()
	_name_label.text = str(Catalog.SPECIES[species].name)
	_progress.text = "点击选择"
	_layout()
	awakened.emit()


func set_chosen(value: bool) -> void:
	_selected = value
	_progress.text = "已选中" if value else "点击选择"
	_name_plate.self_modulate = Color("ffe8b5") if value else Color.WHITE
	_progress.add_theme_color_override("font_color", CHOSEN_INK if value else STATUS_INK)
	queue_redraw()


func _set_burst(value: float) -> void:
	_burst = value
	_bloom.visible = value > 0.0 and value < 1.0
	_bloom.modulate.a = sin(value * PI) * (0.55 if _quiet else 1.0)
	var spread := 0.90 if _quiet else lerpf(0.64, 1.35, ease(value, 0.65))
	_bloom.scale = Vector2.ONE * spread
	queue_redraw()


func _draw() -> void:
	if _progress == null:
		return
	if _burst > 0 and _burst < 1:
		_draw_burst(_orb.position + _orb.pivot_offset, _orb.size.x * 0.48)
	if has_focus(true):
		var plate := _name_plate.get_rect()
		var y := plate.get_center().y
		_draw_glint(Vector2(plate.position.x - 3.0, y), 4.0)
		_draw_glint(Vector2(plate.end.x + 3.0, y), 4.0)
	if _selected:
		var center := _progress.get_rect().get_center()
		var offset := _progress.get_minimum_size().x * 0.5 + 8.0
		_draw_glint(center - Vector2(offset, 0), 4.5)
		_draw_glint(center + Vector2(offset, 0), 4.5)


func _draw_glint(point: Vector2, length: float) -> void:
	var tall := Vector2(0, length)
	var wide := Vector2(length * 0.55, 0)
	draw_colored_polygon(PackedVector2Array([point - tall, point + wide, point + tall, point - wide]), CHOSEN_INK)


func _draw_burst(center: Vector2, radius: float) -> void:
	var fade := sin(_burst * PI)
	var spread := radius * (0.2 + _burst * 1.05)
	var drops := 5 if _quiet else 12
	draw_circle(center, spread * 0.86, Color(_tint, 0.17 * fade), true, -1, true)
	draw_arc(center, spread, -2.8, 2.4, 64, Color(_tint, fade * 0.75), 2.0, true)
	for index in drops:
		var length := (3.0 + 0.065 * radius * absf(sin(index + 0.8))) * fade
		# At the tail of the tween, a subpixel diamond can collapse to coincident vertices.
		if length < 0.5:
			continue
		var direction := Vector2.from_angle(TAU * index / drops + 0.32)
		var offset := direction * spread * (0.88 + 0.13 * sin(index * 3.7))
		var p := center + offset
		var tip := Vector2.UP * length
		var side := Vector2.RIGHT * length * 0.43
		draw_colored_polygon(PackedVector2Array([p + tip, p + side, p - tip, p - side]), Color(_tint, fade))
		draw_circle(center + offset * 0.77, length * 0.24, Color(1.0, 0.96, 0.78, fade), true, -1, true)
