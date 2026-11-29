extends "res://通用组件/touch_button.gd"
## Shared watercolor card for an experience upgrade or a stele companion.
const Copy = preload("res://full_game/upgrade_presentation.gd")
const PAPER = preload("res://full_game/art/ui/强化水彩贴纸/空白强化卡.png")
const ICONS = preload("res://full_game/art/ui/强化水彩贴纸/强化图标九宫格.png")
const ICON_MAP = preload("res://full_game/art/ui/强化水彩贴纸/图标映射.json")
const ACCENT := Color("#14714f")
static var numbers := RegEx.create_from_string(r"[+−-]?\d+(?:\.\d+)?(?:/\d+)?[%°]?")
static var upgrades := RegEx.create_from_string(r"(?<=→)\s*\d+(?:\.\d+)?(?:/\d+)?[%°]?")
var row := HBoxContainer.new()
var icon_view := TextureRect.new()


func _ready() -> void:
	super._ready()
	get_viewport().size_changed.connect(_fit)
	_fit()


func configure(choice: Dictionary, state: Dictionary) -> void:
	var id := str(choice.get("id", ""))
	var title := str(choice.get("title", choice.get("name", "强化")))
	set_meta("choice_title", title)
	set_meta("upgrade_id", id)
	disabled = int(state.get("upgrades", {}).get(id, 0)) >= int(choice.get("max", 1))
	var preview := Copy.preview(choice, state)
	var scope := Copy.scope(choice)
	var stacks := Copy.stacks(choice, state)
	var details := [title, scope, choice.get("description", ""), preview, stacks]
	tooltip_text = "\n".join(details)
	accessibility_name = tooltip_text
	var tag := scope.get_slice(" · ", 0).replace("全队普通攻击", "全队普攻").replace("除环笔刷外的普通笔触", "非环普攻")
	var level := stacks.replace(" → ", "→").replace(" / ", "/").replace(" · 无上限", "/∞")
	var summary := str(choice.get("description", "")).get_slice("；", 0)
	_build_card(tag.replace("笔刷", "刷").replace("、", "·"), _upgrade_icon(id))
	var lines := _heading(title, level)
	_stat_line(lines, summary, numbers)
	if not preview.is_empty():
		_stat_line(lines, preview.get_slice("\n", 0).trim_prefix("移动速度：基础的 "), upgrades)


func configure_partner(title: String, tag: String, brush: String, portrait: Texture2D, stats: Array[String]) -> void:
	set_meta("choice_title", "选择 " + title)
	accessibility_name = "选择 %s，%s，%s，%s" % [title, tag, brush, "，".join(stats)]
	_build_card(tag, portrait)
	var lines := _heading(title, brush)
	for stat in stats:
		_stat_line(lines, stat, numbers)


func _build_card(tag: String, icon_texture: Texture2D) -> void:
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for mode in ["normal", "hover", "pressed", "disabled", "focus"]:
		var paper := StyleBoxTexture.new()
		paper.texture = PAPER
		paper.region_rect = Rect2(0, 25, PAPER.get_width(), PAPER.get_height() - 50)
		if mode == "disabled":
			paper.modulate_color = Color("#c7c2b8")
		elif mode == "pressed":
			paper.modulate_color = Color("#e1eddc")
		add_theme_stylebox_override(mode, paper)
	add_child(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.offset_top = 16
	row.offset_bottom = -10
	row.add_theme_constant_override("separation", 8)
	_add_icon(tag, icon_texture)
	resized.connect(_fit)
	row.minimum_size_changed.connect(_fit)
	_fit()


func _add_icon(tag_text: String, icon_texture: Texture2D) -> void:
	var rail := VBoxContainer.new()
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_theme_constant_override("separation", 1)
	row.add_child(rail)
	if not tag_text.is_empty():
		var tag := _label(rail, tag_text, &"UpgradeTag")
		tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	icon_view.texture = icon_texture
	icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(icon_view)


func _upgrade_icon(id: String) -> AtlasTexture:
	var mapping: Dictionary = ICON_MAP.data
	var index := int(mapping.index_by_upgrade_id.get(id, 8))
	var columns := int(mapping.columns)
	var cell := int(mapping.cell_size)
	var atlas := AtlasTexture.new()
	atlas.atlas = ICONS
	atlas.region = Rect2i((index % columns) * cell, floori(float(index) / columns) * cell, cell, cell)
	atlas.filter_clip = true
	return atlas


func _heading(title: String, subtitle: String) -> VBoxContainer:
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 2)
	row.add_child(lines)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(heading)
	heading.add_theme_constant_override("separation", 6)
	_label(heading, title, &"UpgradeTitle")
	var rank := _label(heading, subtitle, &"UpgradeRank")
	rank.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lines


func _stat_line(parent: Control, value: String, highlights: RegEx) -> void:
	var line := RichTextLabel.new()
	line.fit_content = true
	line.scroll_active = false
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	var cursor := 0
	for hit in highlights.search_all(value):
		line.add_text(value.substr(cursor, hit.get_start() - cursor))
		line.push_color(ACCENT)
		line.push_bold()
		line.add_text(hit.get_string())
		line.pop()
		line.pop()
		cursor = hit.get_end()
	line.add_text(value.substr(cursor))


func _label(parent: Control, value: String, style: StringName) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = style
	parent.add_child(label)
	return label


func _fit() -> void:
	var compact := is_inside_tree() and get_viewport_rect().size.y <= 640
	row.offset_left = 10 if compact else 14
	row.offset_right = -row.offset_left
	row.offset_top = 8 if compact else 16
	row.offset_bottom = -6 if compact else -10
	var gap := 5 if compact else 8
	if row.get_theme_constant("separation") != gap:
		row.add_theme_constant_override("separation", gap)
	var extent := clampf(62.0 + (size.x - 280.0) * 0.2, 62, 108)
	icon_view.custom_minimum_size = Vector2(48 if compact else extent, 42)
	var content_height := row.get_combined_minimum_size().y + row.offset_top - row.offset_bottom
	custom_minimum_size.y = maxf(100 if compact else maxf(108, size.x * 0.30), content_height)


func _draw() -> void:
	self_modulate = Color("#dcebdc") if touch_id >= 0 and touch_inside else Color.WHITE


func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == touch_id and touch_scroll != null:
		if absf(event.position.x - touch_scroll.start_point.x) > 10.0:
			touch_scroll.dragging = true
	super._input(event)
