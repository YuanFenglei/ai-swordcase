extends Control
## Presentation for a pending new expedition. The host commits only the confirmed species.
signal confirmed(species: String)
signal cancelled

const Orb = preload("res://full_game/starter_orb.gd")
const TouchButton = preload("res://通用组件/touch_button.gd")
const Catalog = preload("res://full_game/catalog.gd")
const STARFIELD := "res://full_game/art/ui/starter_starfield.webp"
const ORBS := "res://full_game/art/ui/starter_orbs.png"
const PLATES := preload("res://full_game/art/ui/选宠水彩图素/01-星轨烫金.png")
const BUTTON_TINTS := {
	"normal": Color("eeeae5"),
	"hover": Color.WHITE,
	"pressed": Color("c2b8ae"),
	"hover_pressed": Color("c2b8ae"),
	"disabled": Color("afafb8bb"),
}

var _orbs: Array[Orb] = []
var _chosen: Orb
var _header: Label
var _hint: Label
var _back: Button
var _begin: Button
var _finished := false


func setup(candidates: Array, settings: Dictionary) -> void:
	name = "StarterEncounter"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	var paper := ColorRect.new()
	paper.color = Color("18212c")
	_add_backdrop(paper)
	var sky := TextureRect.new()
	sky.texture = load(STARFIELD)
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_add_backdrop(sky)
	_header = _label("Title", "选择你的初始星灵", Color("f7f1df"))
	_hint = _label("Hint", "轻点同一颗星灵球 %d 次，唤醒其中的伙伴。" % Orb.TAPS, Color("d5dde0"))
	var atlas: Texture2D = load(ORBS)
	var name_plate := _plate(2)
	for index in candidates.size():
		var orb := Orb.new()
		orb.name = "Orb%d" % index
		add_child(orb)
		orb.setup(index, str(candidates[index]), atlas, settings, name_plate)
		orb.awakened.connect(_on_awakened)
		orb.chosen.connect(_select.bind(orb))
		_orbs.append(orb)
	_back = _button("BackButton", "返回", _plate(0))
	_begin = _button("BeginButton", "开始游戏", _plate(1))
	_begin.disabled = true
	_back.pressed.connect(_cancel)
	_begin.pressed.connect(_confirm)
	resized.connect(_layout)
	_layout()
	if not _orbs.is_empty():
		_orbs.front().grab_focus(true)


func _plate(row: int) -> AtlasTexture:
	var plate := AtlasTexture.new()
	plate.atlas = PLATES
	var row_height := PLATES.get_height() / 3.0
	plate.region = Rect2(0, row * row_height, PLATES.get_width(), row_height)
	plate.filter_clip = true
	return plate


func _add_backdrop(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _label(node_name: String, value: String, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("17212bd0"))
	label.add_theme_constant_override("outline_size", 2)
	add_child(label)
	return label


func _button(node_name: String, value: String, plate: AtlasTexture) -> Button:
	var button := TouchButton.new()
	button.name = node_name
	button.text = value
	button.touch_allowed = is_visible_in_tree
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color("fff3d7"))
	button.add_theme_color_override("font_disabled_color", Color("c3c1b8"))
	button.add_theme_color_override("font_outline_color", Color("13232ade"))
	button.add_theme_constant_override("outline_size", 2)
	for state in BUTTON_TINTS:
		var frame := StyleBoxTexture.new()
		frame.texture = plate.atlas
		frame.region_rect = plate.region
		frame.modulate_color = BUTTON_TINTS[state]
		button.add_theme_stylebox_override(state, frame)
	var focus_ring := StyleBoxFlat.new()
	focus_ring.draw_center = false
	focus_ring.set_border_width_all(2)
	focus_ring.set_corner_radius_all(10)
	focus_ring.border_color = Color("ffdf99")
	button.add_theme_stylebox_override("focus", focus_ring)
	add_child(button)
	return button


func _on_awakened() -> void:
	if _chosen == null:
		_hint.text = "点选已苏醒的星灵，也可以继续唤醒其他伙伴。"


func _select(orb: Orb) -> void:
	if _finished:
		return
	if _chosen != null:
		_chosen.set_chosen(false)
	_chosen = orb
	_chosen.set_chosen(true)
	_begin.disabled = false
	_hint.text = "已选择%s，点击「开始游戏」一同出发。" % Catalog.SPECIES[orb.species].name


func _cancel() -> void:
	if not _finished:
		_finished = true
		cancelled.emit()


func _confirm() -> void:
	if not _finished and _chosen != null:
		_finished = true
		confirmed.emit(_chosen.species)


func _place(control: Control, center: Vector2, extent: Vector2) -> void:
	control.position = (center - extent * 0.5).round()
	control.size = extent.round()


func _layout() -> void:
	if _begin == null or size.x <= 0 or size.y <= 0:
		return
	var w := size.x
	var h := size.y
	var wide := w > h * 0.94
	var u := clampf(minf(w / 540.0, h / 960.0), 0.60, 1.35)
	var top := clampf(h * 0.128, 52.0 * u, 138.0 * u)
	var footer_y := h - clampf(h * 0.095, 34.0 * u, 84.0 * u)
	_header.add_theme_font_size_override("font_size", int(36 * u))
	_hint.add_theme_font_size_override("font_size", maxi(13, roundi(17 * u)))
	_back.add_theme_font_size_override("font_size", maxi(14, roundi(17 * u)))
	_begin.add_theme_font_size_override("font_size", maxi(17, roundi(23 * u)))
	_hint.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	var back_w := maxf(94, 124 * u)
	var back_x := 14 * u + back_w * 0.5
	_place(_back, Vector2(back_x, maxf(26, 39 * u)), Vector2(back_w, maxf(44, 44 * u)))
	_place(_header, Vector2(w * 0.5, top), Vector2(w * 0.93, 58 * u))
	_place(_hint, Vector2(w * 0.5, top + 56 * u), Vector2(w * 0.92, 58 * u))
	_place(_begin, Vector2(w * 0.5, footer_y), Vector2(minf(w * 0.68, 330 * u), maxf(44, 60 * u)))
	var area_top := top + 86 * u
	var area_height := maxf(1.0, footer_y - 42 * u - area_top)
	var rows := 1.0 if wide else 2.0
	var columns := 3.0 if wide else 2.0
	var cell_h := minf(area_height / rows, 250 * u)
	var cell_w := minf(w * 0.92 / columns, cell_h * 1.06)
	for index in _orbs.size():
		var col := float(index) - 1.0 if wide else (0.0 if index == 0 else float(index) - 1.5)
		var row := 0.0 if wide else (-0.5 if index == 0 else 0.5)
		var x := w * 0.5 + col * cell_w
		var y := area_top + area_height * 0.5 + row * cell_h
		_place(_orbs[index], Vector2(x, y), Vector2(cell_w, cell_h))
