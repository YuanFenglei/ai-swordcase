extends CanvasLayer

signal original_requested(enabled: bool)
signal page_requested(index: int)
signal original_clip_requested(index: int)
signal node_requested(id: String)
signal edge_selected(id: String)
signal layer_requested(id: String)
signal layer_edge_selected(id: String)
signal setting_changed(key: String, value: float)
signal clear_requested
signal presentation_changed(enabled: bool)
signal save_requested
signal pause_requested
signal demo_requested
signal seek_requested(frame: int)

const Graph := preload("res://scripts/blueprint_canvas.gd")
const PAPER := Color("#edf2ee")
const MUTED := Color("#a5b6b2")
const JADE := Color("#80debe")
const INK := Color("#131e23f6")
const EDGE := Color("#35464b")
const MARKERS := {
	"windup_end_frame": "前摇结束", "hitbox_start_frame": "判定开始",
	"hitbox_end_frame": "判定结束", "recovery_start_frame": "后摇开始"
}

var _branch := OptionButton.new()
var prompt_page := false
var _original_clips := OptionButton.new()
var _graph_panel: PanelContainer
var _legend: Label
var _root: Control
var graph: Graph
var _blueprint: Dictionary
var _layers: Dictionary
var _tabs: HBoxContainer
var _tab_buttons: Dictionary
var _edge_list: VBoxContainer
var _edge_buttons: Dictionary
var _edge_prefixes: Dictionary
var _edge_captions: Dictionary
var _layer_edges: MenuButton
var _layer_edge_ids: Array[String]
var _left_title: Label
var _phase_label: Label
var _inspector: PanelContainer
var _inspector_toggle: Button
var _demo_button: Button
var _transition_strip: PanelContainer
var _transition_banner: Label
var _progress: ProgressBar
var _editing: Label
var _source: Label
var _sample: Label
var _clear: Button
var _feedback_toggle: CheckButton
var _fields: Dictionary
var _node_group: VBoxContainer
var _edge_group: VBoxContainer
var _play: Button
var _timeline: HSlider
var _track: Control
var _transport_title: Label
var _counter: Label
var _feedback: Label
var _lamp: Label
var _view: Dictionary
var _layer_id := ""
var _running_data: Dictionary


func _ready() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _make_theme()
	_build_header()
	_build_graph()
	_build_inspector()
	_build_transition_banner()
	_build_transport()


func _panel(anchor: Vector2, bounds: Rect2) -> PanelContainer:
	var panel := PanelContainer.new()
	_root.add_child(panel)
	panel.anchor_left = anchor.x
	panel.anchor_right = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_bottom = anchor.y
	panel.offset_left = bounds.position.x
	panel.offset_top = bounds.position.y
	panel.offset_right = bounds.end.x
	panel.offset_bottom = bounds.end.y
	return panel


func _build_header() -> void:
	var header := _panel(Vector2.ZERO, Rect2(12, 12, 0, 54))
	header.anchor_right = 1
	header.offset_right = -12
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	header.add_child(row)
	_branch.add_item("龙形 Boss 试映台")
	_branch.add_item("原版动作对照（7段）")
	_branch.add_item("提示词版 AC")
	_branch.add_item("原生 7 段米字 AC")
	_branch.tooltip_text = "切换试映分支"
	_branch.item_selected.connect(func(index: int): page_requested.emit(index))
	row.add_child(_branch)
	_original_clips.item_selected.connect(func(index: int): original_clip_requested.emit(index))
	_original_clips.hide()
	row.add_child(_original_clips)
	row.add_child(VSeparator.new())
	_tabs = HBoxContainer.new()
	row.add_child(_tabs)
	_phase_label = _label("", 13, JADE)
	_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phase_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_phase_label)
	_demo_button = _button("连播演示", func() -> void: demo_requested.emit())
	row.add_child(_demo_button)
	_layer_edges = MenuButton.new()
	_layer_edges.text = "选择层级转场 ▾"
	_layer_edges.get_popup().id_pressed.connect(func(i: int) -> void: layer_edge_selected.emit(_layer_edge_ids[i]))
	row.add_child(_layer_edges)
	_inspector_toggle = Button.new()
	_inspector_toggle.text = "调校面板"
	_inspector_toggle.toggle_mode = true
	_inspector_toggle.toggled.connect(_show_inspector)
	row.add_child(_inspector_toggle)


func _build_transition_banner() -> void:
	_transition_strip = _panel(Vector2.ZERO, Rect2(366, 78, 0, 0))
	_transition_strip.anchor_right = 1
	_transition_strip.offset_right = -12
	_transition_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	_transition_strip.add_child(row)
	_transition_banner = _label("", 16, Color("#ffcf91"))
	_transition_banner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_transition_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_transition_banner)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(82, 8)
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.show_percentage = false
	row.add_child(_progress)
	_transition_strip.hide()


func _show_inspector(enabled: bool) -> void:
	_inspector.visible = enabled
	_transition_strip.offset_right = -260 if enabled else -12


func _build_graph() -> void:
	var panel := _panel(Vector2.ZERO, Rect2(12, 78, 342, 0))
	var col := _column(6)
	_graph_panel = panel
	panel.add_child(col)
	_left_title = _label("状态蓝图", 18, PAPER)
	col.add_child(_left_title)
	graph = Graph.new()
	graph.custom_minimum_size = Vector2(306, 255)
	graph.node_requested.connect(func(id: String) -> void: node_requested.emit(id))
	graph.edge_selected.connect(func(id: String) -> void: edge_selected.emit(id))
	col.add_child(graph)
	col.add_child(_label("有向连线     ◆ 动作过渡     ┄ 纯混合", 13, JADE))
	_edge_list = _column(1)
	col.add_child(_edge_list)


func _build_inspector() -> void:
	_inspector = _panel(Vector2.RIGHT, Rect2(-248, 78, 236, 0))
	_inspector.hide()
	var col := _column(6)
	_inspector.add_child(col)
	col.add_child(_label("动作调校", 18, PAPER))
	_editing = _label("", 15, JADE)
	_editing.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_editing)
	col.add_child(HSeparator.new())
	_node_group = _column(6)
	col.add_child(_node_group)
	_add_field(_node_group, "play_rate", "播放倍速", 0.1, 4, 0.05, "×")
	for key in MARKERS:
		_add_field(_node_group, key, MARKERS[key], 0, 100000, 1, "")
	_edge_group = _column(5)
	col.add_child(_edge_group)
	_add_field(_edge_group, "xfade_time", "混合时长", 0, 5, 0.01, "s")
	_clear = _button("清除过渡片段", func() -> void: clear_requested.emit())
	_edge_group.add_child(_clear)
	col.add_child(HSeparator.new())
	col.add_child(_label("动作来源", 13, JADE))
	_sample = _label("", 14, PAPER)
	_source = _label("", 12, MUTED)
	for item in [_sample, _source]:
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(item)
	col.add_child(_label("拖入 GLB 替换选中槽位", 13, MUTED))
	col.add_child(HSeparator.new())
	_feedback_toggle = CheckButton.new()
	_feedback_toggle.text = "演出反馈"
	_feedback_toggle.toggled.connect(func(v: bool) -> void: presentation_changed.emit(v))
	col.add_child(_feedback_toggle)
	col.add_child(_button("保存配置", func() -> void: save_requested.emit()))


func _add_field(parent: Control, key: String, title: String, low: float, high: float, step: float, suffix: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var caption := _label(title, 14, PAPER)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var field := SpinBox.new()
	field.min_value = low
	field.max_value = high
	field.step = step
	field.suffix = suffix
	field.custom_minimum_size.x = 88
	field.select_all_on_focus = true
	field.value_changed.connect(func(v: float) -> void: setting_changed.emit(key, v))
	row.add_child(field)
	_fields[key] = field


func _build_transport() -> void:
	var panel := _panel(Vector2.DOWN, Rect2(12, -114, 0, 102))
	panel.anchor_right = 1
	panel.offset_right = -12
	var col := _column(4)
	panel.add_child(col)
	var heading := HBoxContainer.new()
	col.add_child(heading)
	_transport_title = _label("", 13, JADE)
	_transport_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_transport_title)
	_lamp = _label("", 13, Color("#ff9587"))
	heading.add_child(_lamp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_play = _button("暂停", func() -> void: pause_requested.emit())
	row.add_child(_play)
	row.add_child(_button("上一帧", func() -> void: seek_requested.emit(maxi(0, int(_view.get("frame", 0)) - 1))))
	row.add_child(_button("下一帧", func() -> void: seek_requested.emit(mini(int(_view.get("last_frame", 0)), int(_view.get("frame", 0)) + 1))))
	var scrub := _column(1)
	scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(scrub)
	_timeline = HSlider.new()
	_timeline.step = 1
	_timeline.value_changed.connect(func(v: float) -> void: seek_requested.emit(roundi(v)))
	scrub.add_child(_timeline)
	_track = Control.new()
	_track.custom_minimum_size.y = 6
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	scrub.add_child(_track)
	_counter = _label("", 14, JADE)
	_counter.custom_minimum_size.x = 85
	row.add_child(_counter)
	var info := HBoxContainer.new()
	col.add_child(info)
	_feedback = _label("准备预览", 13, PAPER)
	_feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_feedback)
	_legend = _label("金 前摇   /   红 判定   /   青 后摇", 12, MUTED)
	info.add_child(_legend)
	info.add_child(_label("左键旋转   右键平移   滚轮缩放   F 复位", 12, MUTED))


func show_original(enabled: bool, labels: PackedStringArray) -> void:
	_branch.select(1 if enabled else 0)
	if enabled and _original_clips.item_count == 0:
		for label in labels:
			_original_clips.add_item(label)
	_original_clips.visible = enabled
	for item in [_tabs, _graph_panel, _demo_button, _layer_edges, _inspector_toggle, _legend, _track]:
		item.visible = not enabled
	_inspector.visible = not enabled and _inspector_toggle.button_pressed
	if enabled:
		_transition_strip.hide()
		_lamp.text = ""
		_phase_label.text = "原模型 · 原骨架"
		_phase_label.tooltip_text = _phase_label.text


func display_original(frame: int, last: int, paused: bool) -> void:
	_view = {"frame": frame, "last_frame": last}
	_transport_title.text = "亢金龙   /   %s   ·   24 帧/秒" % _original_clips.text
	_update_transport(frame, last, paused)


func _draw_track() -> void:
	var width := _track.size.x
	var height := _track.size.y
	_track.draw_rect(Rect2(0, 0, width, height), EDGE)
	if _running_data.is_empty() or int(_running_data.get("recovery_start_frame", 0)) <= 0:
		return
	var total := float(maxi(1, int(_view.get("last_frame", 0)) + 1))
	var ranges := [[0, int(_running_data.get("windup_end_frame", -1)), Color("#d9ae6c")],
		[int(_running_data.get("recovery_start_frame", total)), int(total) - 1, Color("#62bcae")],
		[int(_running_data.get("hitbox_start_frame", -1)), int(_running_data.get("hitbox_end_frame", -1)), Color("#ed8273")]]
	for interval in ranges:
		if interval[0] >= 0 and interval[1] > 0 and interval[1] >= interval[0]:
			var x := clampf(interval[0] / total, 0, 1) * width
			var end := clampf((interval[1] + 1) / total, 0, 1) * width
			_track.draw_rect(Rect2(x, 0, end - x, height), interval[2])


func setup(blueprint: Dictionary) -> void:
	_blueprint = blueprint
	_layer_id = ""
	_layers.clear()
	_tab_buttons.clear()
	_empty(_tabs)
	for item in blueprint.layers:
		var id := str(item.id)
		_layers[id] = item
		var btn := _button(str(item.label), func() -> void: layer_requested.emit(id))
		btn.toggle_mode = true
		_tabs.add_child(btn)
		_tab_buttons[id] = btn


func _empty(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _change_layer(id: String) -> void:
	_layer_id = id
	var data: Dictionary = _layers[id]
	_left_title.text = "%s · 状态蓝图" % data.label
	graph.set_layer(data)
	_empty(_edge_list)
	_edge_buttons.clear()
	_edge_prefixes.clear()
	_edge_captions.clear()
	var labels: Dictionary = {}
	for n in data.nodes:
		labels[n.id] = n.label
	for i in data.edges.size():
		var edge: Dictionary = data.edges[i]
		var eid := str(edge.id)
		_edge_prefixes[eid] = "%02d   %s → %s" % [i + 1, labels[edge.from], labels[edge.to]]
		var btn := _button("", func() -> void: edge_selected.emit(eid))
		_edge_buttons[eid] = btn
		btn.add_theme_font_size_override("font_size", 12)
		btn.clip_text = true
		btn.tooltip_text = btn.text
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_edge_list.add_child(btn)
	var popup := _layer_edges.get_popup()
	popup.clear()
	_layer_edge_ids.clear()
	for e in _blueprint.get("layer_transitions", []):
		if e.from_layer == id:
			popup.add_item(str(e.label), _layer_edge_ids.size())
			_layer_edge_ids.append(str(e.id))
	_layer_edges.disabled = _layer_edge_ids.is_empty()


func _update_edge_caption(edge: Dictionary) -> void:
	var id := str(edge.id)
	var clip := str(edge.get("transition_clip", ""))
	var caption := "自动回流" if edge.get("auto_exit", false) else "混合"
	if not clip.is_empty():
		caption = str(_blueprint.clips.get(clip, {}).get("sample_label", clip))
	if _edge_captions.get(id) != caption:
		graph.queue_redraw()
		_edge_captions[id] = caption
		var button: Button = _edge_buttons[id]
		button.text = "%s   ·   %s" % [_edge_prefixes[id], caption]
		button.tooltip_text = button.text


func display(view: Dictionary) -> void:
	_view = view
	var id := str(view.get("layer", ""))
	if _layers.has(id) and id != _layer_id:
		_change_layer(id)
	if _layers.has(id):
		for edge: Dictionary in _layers[id].edges:
			_update_edge_caption(edge)
	for key in _tab_buttons:
		_tab_buttons[key].set_pressed_no_signal(key == id)
	var phase := str(view.get("phase", "")).to_upper()
	var in_transition := phase.contains("TRANSITION")
	var state := str(view.get("state", ""))
	var clip := str(view.get("clip", ""))
	var selected := str(view.get("selected_id", ""))
	var queued: Array = view.get("queued_edges", [])
	var frame := int(view.get("frame", 0))
	var last := maxi(0, int(view.get("last_frame", 0)))
	var progress := float(frame) / maxi(1, last) if in_transition else 0.0
	graph.highlight(state, str(view.get("active_edge", "")), queued, selected, progress,
		str(view.get("target_label", "")) if phase == "LAYER_TRANSITION" else "")
	_demo_button.text = "停止连播" if view.get("demo_active", false) else "连播演示"
	_transition_strip.visible = in_transition
	_transition_banner.visible = in_transition
	if in_transition:
		_transition_banner.text = "正在过渡：%s →【%s】→ %s   %d / %d 帧" % [
			view.source_label, _blueprint.clips.get(clip, {}).get("sample_label", clip), view.target_label, frame, last]
		_transition_banner.tooltip_text = _transition_banner.text
	_progress.visible = in_transition
	_progress.value = 100.0 * progress
	var mode := "状态过渡" if in_transition else "正在播放"
	var route := str(_layers.get(id, {}).get("label", id))
	if phase == "LAYER_TRANSITION":
		for edge in _blueprint.layer_transitions:
			if edge.id == view.get("active_edge"):
				mode = "正在下P" if edge.to_layer == "P2_Enrage" else "正在切层"
				route = "%s → %s" % [route, _layers[edge.to_layer].label]
				break
	_phase_label.text = "%s · %s" % [mode, _blueprint.clips.get(clip, {}).get("sample_label", clip)]
	_transport_title.text = "%s   /   %s" % [route, clip]
	if not queued.is_empty():
		_phase_label.text += "   排队 %d" % queued.size()
	_phase_label.tooltip_text = _phase_label.text + "  " + " → ".join(queued)
	_update_transport(frame, last, view.get("paused", false))
	_lamp.text = "● 判定生效" if view.get("hit_active", false) and view.get("feedback_enabled", true) else ""
	_running_data = {}
	if not in_transition and _layers.has(id):
		for n in _layers[id].nodes:
			if n.id == state:
				_running_data = n
				break
	_track.queue_redraw()
	var data: Dictionary = view.get("selected_data", {})
	var node_selected := str(view.get("selected_kind", "node")) == "node"
	_node_group.visible = node_selected
	_edge_group.visible = not node_selected
	var kind := "状态" if node_selected else ("层级转场" if view.get("selected_kind") == "layer_edge" else "连线")
	var title := str(data.get("label", selected))
	if view.get("selected_kind") == "edge" and _layers.has(id):
		var names := {}
		for n in _layers[id].nodes:
			names[n.id] = n.label
		title = "%s → %s" % [names.get(data.get("from"), data.get("from")), names.get(data.get("to"), data.get("to"))]
	_editing.text = "%s · %s" % [kind, title]
	_editing.tooltip_text = _editing.text
	var slot := str(view.get("selected_clip", ""))
	var source: Dictionary = _blueprint.get("clips", {}).get(slot, {})
	_sample.text = str(source.get("sample_label", slot)) if not slot.is_empty() else "纯混合"
	_sample.tooltip_text = _sample.text
	var path := str(source.get("glb_source", ""))
	_source.text = path.get_file() if not path.is_empty() else "—"
	_source.tooltip_text = path
	_clear.disabled = slot.is_empty()
	_feedback_toggle.set_pressed_no_signal(view.get("feedback_enabled", true))
	for key in _fields:
		if data.has(key):
			var field: SpinBox = _fields[key]
			field.set_block_signals(true)
			if MARKERS.has(key):
				field.max_value = maxi(0, int(view.get("selected_last_frame", 0)))
			field.set_value_no_signal(float(data[key]))
			field.set_block_signals(false)


func _update_transport(frame: int, last: int, paused: bool) -> void:
	_timeline.set_block_signals(true)
	_timeline.max_value = last
	_timeline.value = frame
	_timeline.set_block_signals(false)
	_counter.text = "%d / %d 帧" % [frame, last]
	_play.text = "播放" if paused else "暂停"


func reject_node(id: String) -> void:
	graph.reject_node(id)


func status(message: String) -> void:
	_feedback.text = message
	_feedback.tooltip_text = message

func _column(gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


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
	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	theme.default_font = font
	theme.default_font_size = 14
	theme.set_stylebox("panel", "PanelContainer", _box(INK, EDGE, 12, 11))
	theme.set_stylebox("normal", "Button", _box(Color("#203035"), Color("#38494e"), 9, 4))
	theme.set_stylebox("hover", "Button", _box(Color("#2d4347"), Color("#607873"), 9, 4))
	var active := _box(Color("#21483e"), Color("#64b89c"), 9, 4)
	theme.set_stylebox("pressed", "Button", active)
	theme.set_stylebox("hover_pressed", "Button", active)
	theme.set_color("font_color", "Button", PAPER)
	theme.set_color("font_pressed_color", "Button", Color("#bcf8df"))
	theme.set_color("font_color", "CheckButton", PAPER)
	theme.set_stylebox("normal", "LineEdit", _box(Color("#0f191e"), EDGE, 5, 2))
	theme.set_stylebox("grabber_area", "HSlider", _box(Color("#5aa88f"), Color("#5aa88f"), 0, 2))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _box(JADE, JADE, 0, 2))
	return theme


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



