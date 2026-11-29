extends CanvasLayer
const StartupTrace = preload("res://full_game/startup_trace.gd")
## HUD and management pages. Simulation and automatic skill timing remain in the host.
signal action_requested(action: String, payload: Dictionary)
const TouchButton = preload("res://full_game/sticker_button.gd")
const TouchScroll = preload("res://通用组件/touch_scroll.gd")
const Stick = preload("res://full_game/sticker_joystick.gd")
const Art = preload("res://full_game/ui_art.gd")
const MainMenu = preload("res://full_game/main_menu.tscn")
const StarterEncounter = preload("res://full_game/starter_encounter.gd")
const PlanetLoading = preload("res://full_game/planet_loading.tscn")
# Cumulative share of measured entry time at each task boundary.
const ENTRY_STAGES := {
	&"landing": ["正在加载出生点与碰撞", 0],
	&"terrain": ["正在加载星球地形", 7],
	&"landmarks": ["正在加载彩碑与溪流", 17],
	&"decor": ["正在加载草木与岩石", 21],
	&"actors": ["正在加载星灵与角色", 67],
	&"ready": ["加载完成", 100],
}
const COLOR_IDS := ["red", "yellow", "blue", "orange", "green", "purple"]
const BrushPreview = preload("res://full_game/brush_preview.gd")
const Catalog = preload("res://full_game/catalog.gd")
const NodeActivation = preload("res://full_game/node_activation.gd")
const Navigation = preload("res://full_game/navigation_hints.gd")
const ExplorationHud = preload("res://full_game/exploration_hud.tscn")
const UpgradeCard = preload("res://full_game/upgrade_card.gd")
const CHOICE_PAGES := ["upgrades", "pet_reward"]
const AttackAttributes = preload("res://full_game/attack_attributes.gd")
const COLORS := [
	Color("ed7d89"),
	Color("efd278"),
	Color("7dc1e6"),
	Color("f0a871"),
	Color("95cf9d"),
	Color("baa0df")
]
const COLOR_NAMES := ["红 △", "黄 ◇", "蓝 ≈", "橙 ⬡", "绿 ♧", "紫 ☆"]
const STAGES := ["幼体", "成长体", "成熟体"]
var root: Control
var joystick
var modal_open := false
var snapshot: Dictionary = {}
var read_harmonizations: Callable
var _harmonization_inputs: Dictionary = {}
var _page := ""
var _automatic := false
var _prior_paused := false
var _focus_lost := false
var _auto_signature := ""
var _page_data: Dictionary = {}
var _modal: Control
var _content: VBoxContainer
var _hud: Control
var _bottom: CenterContainer
var hero_hearts := preload("res://full_game/hero_hearts.gd").new()
var enemy_overhead := preload("res://full_game/enemy_overhead.gd").new()
var hero_palette := preload("res://full_game/hero_palette.gd").new()
var reaction_popups := preload("res://full_game/reaction_popups.gd").new()
var _top_panel: VBoxContainer
var _level_label: Label
var _color_score: Label
var _xp: TextureProgressBar
var _stele_count: Label
var _collection_hint: Label
var _pause_button: TouchButton
var _starter_guide := TouchButton.new()
var _node_label: Label
var _node_pin: Label
var _message: Label
var _coverage: Label
var _charge: ProgressBar
var _edge_labels: Array[Label] = []


func _ready() -> void:
	if root == null:
		_build()


func _build() -> void:
	var _startup_span := StartupTrace.scope("ui.gd:_build")
	layer = 20
	root = Control.new()
	root.name = "GameInterface"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.theme = _make_theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hud)
	_hud.add_child(enemy_overhead)
	_hud.add_child(hero_hearts)
	_hud.add_child(hero_palette)
	_hud.add_child(reaction_popups)
	hero_palette.color_selected.connect(func(color: int): _emit("hero_color", {"index": color}))
	_top_panel = ExplorationHud.instantiate()
	root.add_child(_top_panel)
	_level_label = _top_panel.get_node("Paper/Experience/Level")
	_color_score = _top_panel.get_node("ScoreMargins/ColorScore")
	_xp = _top_panel.get_node("Paper/Experience/Bar")
	_stele_count = _top_panel.get_node("StatusMargins/Status/Count")
	_collection_hint = _top_panel.get_node("StatusMargins/Status/CollectionHint")
	_pause_button = _top_panel.get_node("Paper/Experience/Pause")
	_pause_button.touch_allowed = func(): return not modal_open or _page in CHOICE_PAGES
	_pause_button.pressed.connect(func(): open_page("pause"))
	_node_label = _guidance_label(15)
	_coverage = _guidance_label(14)
	_message = _guidance_label(14)
	_charge = _bar(_top_panel, Color("d9f653"), 3)
	_charge.hide()
	_build_starter_guide()
	_node_pin = _label("▼", 22, _hud, Color("87ffed"))
	_node_pin.add_theme_color_override("font_outline_color", Color("193f4c"))
	_node_pin.add_theme_constant_override("outline_size", 5)
	_node_pin.hide()
	_bottom = CenterContainer.new()
	_bottom.anchor_left = 0.5
	_bottom.anchor_right = 0.5
	_bottom.anchor_top = 0.82
	_bottom.anchor_bottom = 0.82
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_bottom)
	joystick = Stick.new()
	joystick.name = "MovementStick"
	joystick.point_allowed = _movement_point_allowed
	_bottom.add_child(joystick)
	for i in 6:
		var warning := _label("", 15, _hud, Color("ffc1b1"))
		warning.add_theme_color_override("font_shadow_color", Color("20111b"))
		warning.add_theme_constant_override("shadow_offset_x", 1)
		warning.add_theme_constant_override("shadow_offset_y", 2)
		warning.add_theme_color_override("font_outline_color", Color("20111b"))
		warning.add_theme_constant_override("outline_size", 5)
		warning.hide()
		_edge_labels.append(warning)
	_modal = Control.new()
	_modal.name = "Modal"
	_modal.z_index = 200
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_modal)
	_top_panel.resized.connect(_layout_modal)
	_modal.hide()
	root.resized.connect(_layout)
	_layout()


func _bar(parent: Node, color: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("c4c8b8")
	background.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar


func _guidance_label(font_size: int) -> Label:
	var label := _label("", font_size, _top_panel, Color("fff6dc"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_outline_color", Color("403429"))
	label.add_theme_constant_override("outline_size", 4)
	label.hide()
	return label


func _build_starter_guide() -> void:
	_starter_guide.name = "StarterGuide"
	_starter_guide.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_starter_guide.anchor_top = 0.20
	_starter_guide.anchor_bottom = 0.20
	_starter_guide.offset_left = 18
	_starter_guide.offset_right = -18
	_starter_guide.custom_minimum_size.y = 72
	_starter_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_starter_guide.add_theme_font_size_override("font_size", 16)
	Art.button(_starter_guide)
	_starter_guide.touch_allowed = func(): return not modal_open
	_starter_guide.pressed.connect(dismiss_starter_guide)
	_hud.add_child(_starter_guide)
	_starter_guide.hide()


func show_starter_guide(species: String) -> void:
	_starter_guide.text = "拖动摇杆移动，%s自动攻击。\n靠近彩碑停留 2 秒，开启守卫战。" % _species_name(species)
	_starter_guide.show()


func dismiss_starter_guide() -> void:
	_starter_guide.hide()


func _movement_point_allowed(point: Vector2) -> bool:
	if modal_open or not joystick.input_enabled:
		return false
	if not root.get_global_rect().has_point(point):
		return false
	if _starter_guide.is_visible_in_tree() and _starter_guide.get_global_rect().has_point(point):
		return false
	if hero_palette.point_hits(point):
		return false
	# Reserve the full top GUI band, including its outer margins.
	if _top_panel.is_visible_in_tree() and point.y <= _top_panel.get_global_rect().end.y:
		return false
	return true


func playfield_rect() -> Rect2:
	var top = maxf(12, _top_panel.get_global_rect().end.y + 12)
	var bottom = maxf(top, _bottom.get_global_rect().position.y - 12)
	return Rect2(12, top, maxf(0, root.size.x - 24), bottom - top)


func _objective_page() -> void:
	_title("星球 %d · %s" % [snapshot.get("planet", 1), snapshot.get("planet_theme", "地图")])
	var portal: Dictionary = snapshot.get("portal", {})
	if portal.is_empty():
		_body("完成任意三个彩碑，即可解锁最终彩碑。靠近3米内停留2秒自动开启；离开会重置进度。击败守卫，周围景物会重新上色；完成最终彩碑，整颗星球都会恢复颜色。")
	else:
		_portal_option(portal)
	for node in snapshot.get("map_nodes", []):
		var locked: bool = node.type == "boss" and int(snapshot.get("planet_clears", 0)) < 3
		var state: String = (
			"已完成"
			if node.cleared
			else ("未解锁" if locked else "奖励色 " + COLOR_NAMES[int(node.schemes[0].color)])
		)
		var distance: float = Vector2(snapshot.get("player", Vector2.ZERO)).distance_to(node.pos)
		var button := _button(
			"%s · %s · %.0f米\n追踪此彩碑" % [Navigation.stele_text(node.title), state, distance],
			func():
				_emit("track_node", {"id": node.id})
				close_page()
		)
		button.disabled = node.cleared or locked
		button.icon = Art.texture(
			(
				"icon-"
				+ (
					"confirm"
					if node.cleared
					else ("lock" if locked else ("active" if node.type == "boss" else "fragment"))
				)
			)
		)
	_button("查看阵容与自动成长", func(): _show_page("team"))
	_button("留在当前星球", close_page)


func _portal_option(portal: Dictionary) -> void:
	_body("已击败首领，恢复 %d 座彩碑。你可以留在本星球继续收集碎片、完成其他彩碑。"
		% (int(snapshot.get("planet_clears", 0)) + 1))
	_body("在%s 3 米内停留 2 秒，将自动前往下一颗星球。离开后无法返回；地面未拾取的碎片不会带走。"
		% portal.title)
	var track := _button("追踪传送门", func():
		_emit("track_portal")
		close_page())
	track.icon = Art.texture("icon-route")


func _make_theme() -> Theme:
	var _startup_span := StartupTrace.scope("ui.gd:_make_theme")
	var result := Theme.new()
	var font := FontVariation.new()
	font.base_font = preload("res://球面基础/fonts/NotoSansSC.ttf")
	font.variation_opentype = {"wght": 700.0}
	font.variation_embolden = 0.4
	result.default_font = font
	result.default_font_size = 18
	result.set_color("font_color", "Label", Art.INK)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		result.set_stylebox(
			state, "Button", Art.frame("button-" + ("paper" if state == "normal" else state))
		)
	result.set_color("font_color", "Button", Art.INK)
	result.set_color("font_disabled_color", "Button", Art.MUTED)
	result.set_stylebox("normal", "LineEdit", Art.frame("button-paper"))
	result.set_stylebox("focus", "LineEdit", Art.frame("button-focus"))
	result.set_color("font_color", "LineEdit", Art.INK)
	result.set_color("font_placeholder_color", "LineEdit", Art.MUTED)
	result.set_color("caret_color", "LineEdit", Art.INK)
	return result


func _label(value: String, font_size: int, parent: Node, color: Color = Art.INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _body(value: String, parent: Node = null) -> Label:
	var label := _label(value, 17, parent if parent != null else _content, Art.MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(value: String, callback: Callable, parent: Node = null, width: float = 0) -> Button:
	var button := TouchButton.new()
	button.text = value
	button.custom_minimum_size = Vector2(width, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Art.decorate_button(button, value, _page if parent == null else "")
	button.touch_allowed = func(): return not modal_open or _modal.is_ancestor_of(button)
	button.pressed.connect(callback)
	(parent if parent != null else _content).add_child(button)
	return button


func _layout() -> void:
	if not is_instance_valid(joystick):
		return
	var compact := root.size.x < 440.0 or root.size.y < 500.0
	joystick.radius = 40.0 if compact else 48.0
	var extent: float = joystick.radius + 8.0
	joystick.custom_minimum_size = Vector2.ONE * extent * 2.0
	_bottom.offset_left = -extent
	_bottom.offset_right = extent
	_bottom.offset_top = -extent
	_bottom.offset_bottom = extent
	hero_palette.layout_in(root.size)


func refresh(data: Dictionary) -> void:
	var _startup_span := StartupTrace.scope("ui.gd:refresh")
	var was_allowed: bool = snapshot.get("can_harmonize", false)
	snapshot = data.duplicate(true)
	if root == null:
		_build()
	var phase: String = snapshot.get("phase", "menu")
	var panel: String = snapshot.get("panel", "")
	if phase == "menu":
		panel = "menu"
	if phase == "summary":
		panel = "summary"
	var auto_sig := (
		panel
		+ ":"
		+ str(snapshot.get("pending_reward", {}))
		+ ":"
		+ str(snapshot.get("upgrade_choices", []))
		+ ":"
		+ str(snapshot.get("route_options", []))
		+ ":" + str(snapshot.get("decision_id", 0))
		+ ":" + str(snapshot.get("starter_choices", []))
		+ ":" + str(snapshot.get("reward_choices", []))
	)
	if not panel.is_empty() and (_auto_signature != auto_sig or _page.is_empty()):
		_auto_signature = auto_sig
		_automatic = true
		_show_page(panel)
	elif panel.is_empty() and _automatic:
		_auto_signature = ""
		_automatic = false
		_page = ""
		_modal.hide()
		modal_open = false
	if (
		snapshot.get("paused", false)
		and _page.is_empty()
	):
		_prior_paused = false
		_show_page("pause")
	if _page == "harmonize" or (_page == "confirm" and _page_data.get("action") == "harmonize"):
		_refresh_harmonizations()
	elif _page == "team" and was_allowed != snapshot.get("can_harmonize", false):
		_show_page("team")
	_top_panel.visible = phase not in ["menu", "summary"]
	_hud.visible = _top_panel.visible and _page not in CHOICE_PAGES
	_level_label.text = "Lv.%d" % int(snapshot.get("level", 1))
	_color_score.text = "上色积分 %d" % int(snapshot.get("color_score", 0))
	_xp.max_value = maxi(1, int(snapshot.get("xp_required", 12)))
	_xp.value = int(snapshot.get("xp", 0))
	_refresh_stele_status(phase)
	var show_guidance := _hud.visible and not modal_open
	_refresh_nearby_progress(phase, show_guidance)
	_message.text = Navigation.stele_text(snapshot.get("message", ""))
	_message.visible = show_guidance and not _message.text.is_empty()
	joystick.input_enabled = (
		not modal_open and not snapshot.get("paused", false) and phase != "restoring"
	)
	hero_palette.visible = _hud.visible and phase in ["explore", "battle", "restoring"]
	hero_palette.sync(snapshot.get("hero_palette", {}), joystick.input_enabled and hero_palette.visible)
	if not joystick.input_enabled:
		joystick.release()
	_layout()
	refresh_guidance()


func _refresh_stele_status(phase: String) -> void:
	var activated := 0
	var total := 0
	for node in snapshot.get("map_nodes", []):
		if node.get("type", "") != "normal":
			continue
		total += 1
		if node.get("cleared", false) or not node.get("locked", {}).is_empty():
			activated += 1
	_stele_count.text = "%d/%d" % [activated, total]
	var node: Dictionary = snapshot.get("node", {})
	var portal: Dictionary = snapshot.get("portal", {})
	if phase == "battle":
		_collection_hint.text = ("已点亮 · 击败首领恢复星球" if node.get("type") == "boss"
			else "已点亮 · 清除守卫后选伙伴")
	elif phase == "restoring" and node.get("type") == "boss":
		_collection_hint.text = "首领已击败 · 星球复色中"
	elif phase == "restoring":
		_collection_hint.text = "守卫已击败 · 彩碑复色中"
	elif phase == "reward" and snapshot.get("panel") == "pet_reward":
		_collection_hint.text = "彩碑已复色 · 选择伙伴或跳过"
	elif not portal.is_empty():
		_collection_hint.text = "%s已开放" % portal.title
	elif not snapshot.get("planet_won", false) and int(snapshot.get("planet_clears", 0)) >= 3:
		_collection_hint.text = "最终回彩碑已开放"
	else:
		_collection_hint.text = "（点亮彩碑收集星灵伙伴）"


func _refresh_nearby_progress(phase: String, show_guidance: bool) -> void:
	var node: Dictionary = snapshot.get("node", {})
	var activation: Dictionary = snapshot.get("node_activation", {})
	var portal: Dictionary = snapshot.get("portal", {})
	var exploring := show_guidance and phase == "explore"
	var near_portal: bool = exploring and portal.get("nearby", false)
	_charge.visible = exploring and (near_portal or activation.get("nearby", false))
	_coverage.visible = _charge.visible or (show_guidance and phase == "battle")
	if near_portal:
		_charge.value = float(portal.progress) * 100.0
		_coverage.text = "附近 · %s · %s" % [portal.title, portal.label]
	elif _charge.visible:
		_charge.value = NodeActivation.progress(node) * 100.0
		_coverage.text = "附近 · %s · %s" % [Navigation.display_title(node), Navigation.stele_text(activation.label)]
	elif phase == "battle":
		_coverage.text = ("首领战" if node.get("type") == "boss"
			else "彩碑守卫剩余 %d" % int(snapshot.get("guards_remaining", 0)))


func refresh_guidance() -> void:
	var goal: Dictionary = snapshot.get("guidance", {})
	_node_label.text = ("%s · %.1f米" % [Navigation.stele_text(goal.title), goal.distance] if not goal.is_empty()
		else Navigation.display_title(snapshot.get("node", {})))
	_node_label.visible = _hud.visible and not modal_open and not goal.is_empty()
	_node_pin.visible = _node_label.visible and snapshot.has("node_pin")
	if _node_pin.visible:
		var point: Vector2 = snapshot.node_pin
		var field := playfield_rect()
		_node_pin.position = (point - Vector2(_node_pin.size.x * 0.5, _node_pin.size.y)).clamp(
			field.position, (field.end - _node_pin.size).max(field.position))
	_refresh_edge_warnings()


func _refresh_edge_warnings() -> void:
	var warnings: Array = snapshot.get("edge_warnings", [])
	var min_y := playfield_rect().position.y
	var max_y := maxf(min_y, playfield_rect().end.y - 36)
	for i in 6:
		var label := _edge_labels[i]
		label.visible = i < warnings.size() and snapshot.get("phase", "") not in ["menu", "summary"]
		if not label.visible:
			continue
		var item: Dictionary = warnings[i]
		var x := float(item.get("x", 0.5))
		var y := float(item.get("y", 0.5))
		var arrow := "◀ " if x < 0.15 else (" ▶" if x > 0.85 else ("▲ " if y < 0.4 else "▼ "))
		arrow = str(item.get("arrow", arrow))
		label.text = arrow + Navigation.stele_text(item.get("text", "混沌来袭"))
		label.size = label.get_minimum_size()
		label.position = Vector2(
			clampf(x * root.size.x - label.size.x * 0.5, 12, root.size.x - label.size.x - 12),
			clampf(y * root.size.y, min_y, max_y)
		)
		if hero_palette.visible and label.get_rect().intersects(hero_palette.get_rect().grow(6.0)):
			label.position.x = maxf(12.0, hero_palette.position.x - label.size.x - 8.0)
		if arrow.strip_edges() == "▼":
			label.position = _bottom_hint_position(label.get_rect())


func _bottom_hint_position(hint: Rect2) -> Vector2:
	const GAP := 8.0
	hint.position.y = root.size.y - GAP - hint.size.y
	var stick: Rect2 = joystick.artwork_rect().grow(GAP)
	if hint.intersects(stick):
		var more_space_left := stick.get_center().x >= root.size.x * 0.5
		hint.position.x = GAP if more_space_left else root.size.x - GAP - hint.size.x
		if hint.intersects(stick):
			hint.position.y = stick.position.y - hint.size.y
	return hint.position


func _color_index(value) -> int:
	if value is String:
		return maxi(0, COLOR_IDS.find(value))
	return clampi(int(value), 0, 5)


func _natural(species: String) -> int:
	return _color_index(
		snapshot.get("species_info", {}).get(species, {}).get(
			"color", Catalog.SPECIES.get(species, {}).get("color", 0)
		)
	)


func _species_name(species: String) -> String:
	return str(
		snapshot.get("species_info", {}).get(species, {}).get(
			"name", Catalog.SPECIES.get(species, {}).get("name", species)
		)
	)


func _emit(action: String, payload: Dictionary = {}) -> void:
	action_requested.emit(action, payload)


func open_page(page: String) -> void:
	if page in ["active", "active_confirm"]:
		return
	if not modal_open:
		_prior_paused = snapshot.get("paused", false)
		_automatic = false
		_emit("pause", {"value": true})
	elif page == "pause" and _page in CHOICE_PAGES:
		_emit("pause", {"value": true})
	_show_page(page)


func close_page() -> void:
	if _automatic:
		_show_page(str(snapshot.get("panel", "menu")))
		return
	_page = ""
	modal_open = false
	_modal.hide()
	_emit("pause", {"value": _prior_paused or _focus_lost})


func reset_session() -> void:
	dismiss_starter_guide()
	hero_palette.clear_hint()
	enemy_overhead.reset()
	reaction_popups.reset()
	_focus_lost = false
	_prior_paused = false
	_automatic = false
	_auto_signature = ""
	_page = ""
	modal_open = false
	_modal.hide()


func _resume() -> void:
	if _automatic and snapshot.get("panel", "") in CHOICE_PAGES:
		_focus_lost = false
		_show_page(snapshot.panel)
		_emit("pause", {"value": false})
		return
	reset_session()
	_emit("pause", {"value": false})


func _show_page(page: String, data: Dictionary = {}) -> void:
	if page in ["active", "active_confirm"]:
		return
	_page = page
	_layout_modal()
	_page_data = data
	modal_open = true
	joystick.input_enabled = false
	joystick.release()
	for child in _modal.get_children():
		_modal.remove_child(child)
		child.queue_free()
	if page in ["menu", "starter_encounter", "planet_loading"]:
		if page == "menu":
			_menu_page()
		elif page == "planet_loading":
			_modal.add_child(PlanetLoading.instantiate())
		else:
			_starter_page(data.candidates)
		_modal.show()
		return
	_build_page_content(page)
	_modal.show()
	match page:
		"pause":
			_pause_page()
		"objective":
			_objective_page()
		"settings":
			_settings_page()
		"brush":
			_brush_page()
		"team":
			_team_page()
		"evolve":
			_evolve_page()
		"harmonize":
			_harmonize_page()
		"confirm":
			_confirm_page(data)
		"pet_reward":
			_pet_choices_page()
		"reward":
			_reward_page()
		"upgrades":
			_upgrade_page()
		"route":
			_route_page()
		"camp":
			_camp_page()
		"codex":
			_codex_page()
		"albums":
			_albums_page()
		"summary":
			_summary_page()
		_:
			_title("彩绘星灵")
			_button("返回", close_page)


func _layout_modal() -> void:
	_modal.offset_top = _top_panel.size.y if _page in CHOICE_PAGES else 0.0


func _build_page_content(page: String) -> void:
	var shade: Control
	if page in CHOICE_PAGES:
		var dim := ColorRect.new()
		dim.color = Color(0.18, 0.22, 0.19, 0.18)
		shade = dim
	else:
		var paper := TextureRect.new()
		paper.texture = Art.texture("page-background")
		paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		paper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		shade = paper
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6 if page in CHOICE_PAGES else 24)
	_modal.add_child(margin)
	var scroll := TouchScroll.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_content)


func _title(value: String, eyebrow: String = "星野航行记录") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_content.add_child(row)
	row.add_child(Art.icon(Art.page_icon(_page, _page_data), 56))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_label(eyebrow, 13, words, Color("48746b")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(value, 28, words).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _back(page: String = "pause") -> void:
	_button("返回", func(): _show_page(page))


func _menu_page() -> void:
	var _startup_span := StartupTrace.scope("ui.gd:_menu_page")
	var menu := MainMenu.instantiate()
	menu.motion_enabled = not snapshot.get("settings", {}).get("low_fx", false)
	menu.start_requested.connect(_start_new_run)
	_modal.add_child(menu)


func show_starter_encounter(candidates: Array) -> void:
	_show_page("starter_encounter", {"candidates": candidates})


func show_planet_loading() -> void:
	_show_page("planet_loading")
	update_planet_loading(&"landing")


func update_planet_loading(step: StringName) -> void:
	var page := _modal.get_node("PlanetLoading")
	var stage: Array = ENTRY_STAGES[step]
	page.get_node("Stage").text = stage[0]
	page.get_node("Progress").value = stage[1]


func _starter_page(candidates: Array) -> void:
	if candidates.size() != 3:
		_build_page_content("starter_encounter")
		_title("尚未寻到三色星灵")
		_body("暂时无法备齐三色星灵，请返回星图后重试。")
		_button("返回星图", func(): _emit("cancel_encounter"))
		return
	var encounter := StarterEncounter.new()
	encounter.confirmed.connect(func(species: String): _emit("confirm_starter", {"species": species}))
	encounter.cancelled.connect(func(): _emit("cancel_encounter"))
	_modal.add_child(encounter)
	encounter.setup(candidates, snapshot.get("settings", {}))


func _start_new_run() -> void:
	if snapshot.get("can_continue", false):
		_confirm(
			"开始一段新探索？",
			"当前尚有未完成的探索。开始新局会重置旧局的队伍、碎片和强化；已发现物种与已完成景观保留。",
			"begin_encounter",
			{"seed": 0},
			"menu"
		)
	else:
		_emit("begin_encounter", {"seed": 0})


func _pause_page() -> void:
	_title("星野已暂停", "稍作停留，颜色也会等你")
	_body("所有战斗与补给计时已冻结。返回后继续当前探索。")
	_button("继续探索", _resume)
	_button("当前目标与生态方案", func(): _show_page("objective"))
	_button("星灵阵容 · 成长与调和", func(): _show_page("team"))
	_button("星灵图鉴与配方", func(): _show_page("codex"))
	_button("星野画册", func(): _show_page("albums"))
	_button("操作与辅助设置", func(): _show_page("settings"))
	_button(
		"结束本次探索",
		func(): _confirm("结束探索？", "本局队伍、形态、强化与碎片将清空。已发现物种和已完成景观保留。", "abandon", {}, "pause")
	)


func _settings_page() -> void:
	_title("操作与辅助", "让色彩清楚，让双手自在")
	var settings: Dictionary = snapshot.get("settings", {})
	for entry in [
		["low_fx", "低特效"],
		["reduce_flash", "降低闪烁"],
		["color_assist", "色觉辅助符号"],
		["vibration", "触觉反馈"]
	]:
		var key: String = entry[0]
		var enabled: bool = settings.get(key, key == "color_assist")
		var toggle := _button(
			("✓  " if enabled else "○  ") + str(entry[1]),
			func():
				_emit("settings", {"key": key, "value": not enabled})
				_show_page("settings")
		)
		Art.button(toggle, "mint" if enabled else "paper")
	_body(
		"移动：在场景任意位置按下并拖动，松手停止；拖入顶部界面或操作按钮区域会取消移动，需重新按下。"
		+ "鼠标左键拖动与触屏相同。"
		+ "星灵按自身颜色自动攻击，无敌人时朝面向出手。进化后自带技能放得更勤、范围更广。"
		+ "解锁红、黄、蓝绝技后，同色星灵仍每40秒自动施放。地图页可追踪彩碑、通关后换星球。\n\n"
		+ "桌面辅助：Esc 暂停。\n\n"
		+ "切后台后保持暂停，点继续才恢复。"
	)
	_back("menu" if snapshot.get("phase", "") == "menu" else "pause")


func _portrait(species: String, parent: Node, extent: float = 70, stage: int = 1) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(extent, extent)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture = _portrait_texture(species, stage)
	if rect.texture == null:
		rect.tooltip_text = str(Catalog.SPECIES[species].name) + "（立绘缺失）"
	parent.add_child(rect)
	return rect


func _portrait_texture(species: String, stage: int) -> Texture2D:
	var path: String = Catalog.portrait_path(species, stage)
	if not path.is_empty() and ResourceLoader.exists(path):
		if path.ends_with("_walk.png"):
			var atlas := AtlasTexture.new()
			atlas.atlas = load(path)
			atlas.region = Rect2(256, 0, 256, 256)
			return atlas
		return load(path)
	return null


func _slot_card(slot: Dictionary, parent: Node = null) -> void:
	var panel := PanelContainer.new()
	var species: String = slot.get("species", "fox")
	panel.add_theme_stylebox_override("panel", Art.frame("panel-paper"))
	(parent if parent != null else _content).add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	_portrait(species, row, 68, int(slot.get("stage", 1)))
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	_label(
		_species_name(species) + " · " + STAGES[clampi(int(slot.get("stage", 1)) - 1, 0, STAGES.size() - 1)],
		19,
		box
	)
	_body(_brush_name(species), box)
	if slot.has("preview"):
		_body("普攻 %.1f · 地面 %.1f" % [slot.preview.damage, slot.preview.dot], box)
	_body(_skill_stats(int(slot.get("stage", 1))), box)
	var evolution: Dictionary = slot.get("evolution", {})
	if evolution.get("available", false):
		_body(
			(
				"可进化 · %s碎片 %d/%d"
				% [COLOR_NAMES[int(evolution.color)], evolution.owned, evolution.cost]
			),
			box
		)
	_body(
		(
			"自动攻击 · %.1f 秒 · %s"
			% [
				float(slot.get("preview", {}).get("interval", 0)),
				(
					"就绪"
					if float(slot.get("attack_cooldown", 0)) <= 0
					else "冷却 %.1f 秒" % slot.attack_cooldown
				)
			]
		),
		box
	)


func _skill_stats(stage: int) -> String:
	return "技能 %.0f 秒/次 · 范围 %.0f%%" % [AttackAttributes.skill_interval(stage),
		AttackAttributes.skill_area_scale(stage) * 100.0]


func _brush_page() -> void:
	_title("精灵自动攻击", "精灵按自身笔触独立出手")
	_body("主角负责移动探索。星灵进化后，自带技能从每10秒一次逐步加快到每7秒一次，范围也会变大。红黄蓝绝技解锁后仍由同色星灵每40秒施放。")
	_button("返回探索", close_page)


func _team_page() -> void:
	_title("同行的星灵", "队伍数量不限 · 星灵环绕守护")
	_body(str(snapshot.get("message", "")))
	_body("对应色碎片足够时自动升阶；同色伙伴优先培养先入队者，阵容排序不改变优先级。")
	var slots: Array = snapshot.get("slots", [])
	_body("当前有 %d 只伙伴，新伙伴可直接加入，无需解锁槽位或替换。" % slots.size())
	for i in slots.size():
		var slot: Dictionary = slots[i]
		_slot_card(slot)
		if snapshot.get("can_reorder", false) and slots.size() > 1:
			var order := HBoxContainer.new()
			_content.add_child(order)
			var previous := _button(
				"前移",
				func():
					_emit("reorder", {"id": slot.id, "direction": -1})
					_show_page("team"),
				order
			)
			previous.disabled = i == 0
			var next := _button(
				"后移",
				func():
					_emit("reorder", {"id": slot.id, "direction": 1})
					_show_page("team"),
				order
			)
			next.disabled = i == slots.size() - 1
	if slots.is_empty():
		_body("队伍还空着。彩碑奖励可选择伙伴加入。")
	var safe: bool = snapshot.get("phase", "") != "summary"
	var evolve := _button("查看自动成长", func(): _show_page("evolve"))
	evolve.disabled = not safe
	var mix := _button("消耗式调和 · 两只合成一只", func(): _show_page("harmonize"))
	var can_mix: bool = snapshot.get("can_harmonize", safe)
	mix.disabled = not can_mix
	if not safe:
		_body("本局已结束，不能再进化或调和。")
	elif not can_mix:
		_body("调和仅在清场奖励、营地或星核门前开放。")
	_back(
		(
			str(snapshot.get("panel"))
			if snapshot.get("panel", "") in ["reward", "camp", "route"]
			else "pause"
		)
	)


func _evolve_page() -> void:
	_title("自动成长", "先入队者优先 · 只扣对应色碎片，经验保留")
	var fragments: Array = snapshot.get("color_fragments", [0, 0, 0, 0, 0, 0])
	var counts := PackedStringArray()
	for color in 6:
		counts.append("%s %d" % [COLOR_NAMES[color], fragments[color]])
	_body(" / ".join(counts))
	for slot in snapshot.get("slots", []):
		_slot_card(slot)
		var offer: Dictionary = slot.get("evolution", {})
		if offer.is_empty():
			continue
		if offer.maximum:
			_body("已达最高三阶")
			continue
		_body(_evolution_details(slot, offer))
		_body("材料足够后自动升阶，无需手动确认。")
		if int(offer.missing) > 0:
			_body("还需 %d 枚%s碎片" % [offer.missing, COLOR_NAMES[int(offer.color)]])
	_back("team")


func _evolution_details(slot: Dictionary, offer: Dictionary) -> String:
	return (
		("伙伴 #%s · %s → %s\n普攻伤害 %.1f → %.1f；地面伤害 %.1f → %.1f"
			+ "\n自动技能每 %.0f → %.0f 秒；范围 %.0f%% → %.0f%%"
			+ "\n消耗%s碎片 %d，库存 %d → %d。共享经验不扣除；已有技能冷却不会变长。")
		% [
			slot.id,
			STAGES[int(offer.stage) - 1],
			STAGES[int(offer.next_stage) - 1],
			offer.damage,
			offer.next_damage,
			offer.dot,
			offer.next_dot,
			offer.skill_interval,
			offer.next_skill_interval,
			offer.skill_area_scale * 100.0,
			offer.next_skill_area_scale * 100.0,
			COLOR_NAMES[int(offer.color)],
			offer.cost,
			offer.owned,
			maxi(0, int(offer.owned) - int(offer.cost))
		]
	)


func _harmonize_page() -> void:
	_title("消耗式调和", "两只化作色线，重组为新的同行者")
	var view := _page_data
	if view.is_empty() and read_harmonizations.is_valid():
		view = read_harmonizations.call({})
	_harmonization_inputs = view.get("inputs", {})
	var inputs := _harmonization_inputs
	var offers: Array = view.get("offers", [])
	for offer in offers:
		var label := "%s + %s → %s" % [
			_species_name(offer.first_species), _species_name(offer.second_species), _species_name(offer.species)]
		_button(label, func():
			if _page != "harmonize" or not is_same(inputs, _harmonization_inputs) or _refresh_harmonizations():
				return
			_confirm("确认消耗式调和", _harmonize_description(offer, label), "harmonize",
				{"first_id": offer.first_id, "second_id": offer.second_id}, "harmonize", offer.species))
	if not inputs.get("allowed", false):
		_body("调和仅在清场奖励、营地或星核门前开放。")
	elif offers.is_empty():
		_body("当前材料不足。首个配方：赤绒狐 + 金穗雀 → 霞冠狐。两只实际入槽的材料都会消耗；图鉴发现不代表持有材料。")
	_back("team")


func _refresh_harmonizations() -> bool:
	if not read_harmonizations.is_valid():
		return false
	var view: Dictionary = read_harmonizations.call(_harmonization_inputs)
	if view.is_empty():
		return false
	_show_page("harmonize", view)
	return true


func _harmonize_description(offer: Dictionary, label: String) -> String:
	var description := (
		"%s\n两只材料 #%s / #%s 将永久消耗，生成%s%s；占用 %d → %d 槽。\n"
		+ "普通攻击：%s；自然色：%s。\n技能按周期自动释放。物种专属收益不随材料复制，强化仅按产物标签生效。"
	) % [label, str(offer.first_id), str(offer.second_id), STAGES[int(offer.stage) - 1],
		_species_name(offer.species), offer.slots_before, offer.slots_after,
		_brush_name(offer.species), COLOR_NAMES[_natural(offer.species)]]
	return description + _harmonize_details(offer)


func _harmonize_details(offer: Dictionary) -> String:
	var result := (
		"\n\n当前普通攻击 · 各自冷却\n材料各自攻击：%.1f / %.1f 即时伤害\n"
		+ "产物：%.1f 即时 / %.1f 地形每跳\n全队自动攻击；地形后绘覆盖。"
	) % [offer.first.damage, offer.second.damage, offer.output.damage, offer.output.dot]
	if offer.species == "fusion":
		result += "\n产物横刷：长 %.1f 米，宽 %.1f 米。" % [offer.output.length, offer.output.width]
		if offer.ring_inapplicable:
			result += "\n环刷外沿不作用于横笔刷产物。"
		if offer.has_near_bonus:
			result += "\n近距额外加成仅在 2 米内即时命中时生效。"
	return result


func _confirm(
	title: String,
	description: String,
	action: String,
	payload: Dictionary,
	back: String,
	portrait: String = ""
) -> void:
	_show_page(
		"confirm",
		{
			"title": title,
			"description": description,
			"action": action,
			"payload": payload,
			"back": back,
			"portrait": portrait
		}
	)


func _confirm_page(data: Dictionary) -> void:
	_title(data.get("title", "确认操作"), "请查看本次操作的收益与消耗")
	if data.get("action", "") == "evolve":
		for slot in snapshot.get("slots", []):
			if slot.id == data.get("payload", {}).get("keep_id"):
				var evolution := HBoxContainer.new()
				evolution.alignment = BoxContainer.ALIGNMENT_CENTER
				_content.add_child(evolution)
				_portrait(slot.species, evolution, 100, int(slot.stage))
				evolution.add_child(Art.icon("evolve", 48))
				_portrait(slot.species, evolution, 110, mini(Catalog.STAGE_POWER.size(), int(slot.stage) + 1))
	if not str(data.get("portrait", "")).is_empty():
		_portrait(data.portrait, _content, 140)
		var preview := BrushPreview.new()
		preview.species = data.portrait
		preview.upgrades = snapshot.get("upgrades", {})
		if data.get("action") == "harmonize":
			preview.upgrades = _harmonization_inputs.upgrades
		preview.ink_color = COLORS[_color_index(snapshot.get("color", 0))]
		preview.reduced_motion = snapshot.get("settings", {}).get("reduce_flash", false)
		_content.add_child(preview)
	var note := PanelContainer.new()
	note.add_theme_stylebox_override("panel", Art.frame("panel-paper"))
	_content.add_child(note)
	_body(data.get("description", ""), note)
	var confirm_button := _button("确认", _submit_confirmation.bind(data))
	confirm_button.icon = Art.texture("icon-" + Art.page_icon("confirm", data))
	if data.get("action", "") in ["abandon", "begin_encounter", "reward"]:
		Art.button(confirm_button, "rose")
	_back(data.get("back", "pause"))


func _submit_confirmation(data: Dictionary) -> void:
	var action: String = data.get("action", "")
	if action == "harmonize":
		if _page != "confirm" or not is_same(_page_data, data) or _refresh_harmonizations():
			return
		# Dispatch refreshes the HUD synchronously and may open a mandatory panel.
		_page = "team"
	_emit(action, data.get("payload", {}))
	if action == "evolve" or (action == "harmonize" and _page == "team"):
		_show_page("team")


func _commit_choice(action: String, payload: Dictionary) -> void:
	# Disable the whole old decision before emitting; queued choices get a fresh page/decision ID.
	for child in _content.get_children():
		if child is Button:
			child.disabled = true
	_emit(action, payload)


func _pet_choices_page() -> void:
	var choices: Array = snapshot.get("reward_choices", [])
	_choice_header("选择星灵伙伴")
	if snapshot.get("phase") == "reward":
		var restored := int(snapshot.get("planet_clears", 0))
		if snapshot.get("planet_won", false):
			restored += 1
		var result := _label("已击败守卫 · 已恢复 %d 座彩碑" % restored, 14, _content, Art.MUTED)
		result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var decision := int(snapshot.get("decision_id", 0))
	for i in choices.size():
		var species: String = choices[i]
		if not Catalog.pet_resources_ready(species):
			continue
		var index := i
		var interval := float(AttackAttributes.ordinary(
			{"species": species, "stage": 1}, snapshot.get("upgrades", {})).interval)
		var stats: Array[String] = ["普攻 %.2f 秒/次 · 射程 %.0f 米" % [interval, Catalog.ATTACK_RANGE],
			"自动技能每 %.0f 秒施放" % Catalog.AUTO_SKILL_INTERVAL]
		var option := UpgradeCard.new()
		option.configure_partner(_species_name(species), Catalog.partner_label(species), _brush_name(species),
			_portrait_texture(species, 1), stats)
		option.pressed.connect(func(): _commit_choice("choose_reward", {"index": index, "decision_id": decision}))
		_content.add_child(option)
	_choice_skip("跳过本次奖励", func():
		_commit_choice("choose_reward", {"index": -1, "decision_id": decision}))


func _reward_page() -> void:
	_title("领取旧存档伙伴", "队伍数量不限 · 无需替换")
	var reward: Dictionary = snapshot.get("pending_reward", {})
	if reward.is_empty():
		_body("新伙伴会直接加入队伍。")
		return
	if Catalog.pet_resources_ready(reward.species):
		var preview := reward.duplicate(true)
		preview.preview = preload("res://full_game/attack_attributes.gd").ordinary(reward, snapshot.get("upgrades", {}))
		_slot_card(preview)
		_button("加入队伍", func():
			_commit_choice("reward", {"mode": "join", "expected_id": reward.id}))
	else:
		_body(_species_name(reward.species) + "资源缺失，暂时无法加入；可放弃本次奖励。")
	_button("放弃本次奖励", func():
		_commit_choice("reward", {"mode": "discard", "expected_id": reward.id}))


func _choice_header(title: String) -> void:
	_content.theme = preload("res://full_game/upgrade_theme.tres")
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 3)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var banner := Label.new()
	banner.theme_type_variation = &"UpgradeBanner"
	banner.text = title
	banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(banner)


func _upgrade_page() -> void:
	_choice_header("等级 %d" % int(snapshot.get("level", 1)))
	var choices: Array = snapshot.get("upgrade_choices", [])
	var decision := int(snapshot.get("decision_id", 0))
	for i in choices.size():
		var index := i
		var option := UpgradeCard.new()
		option.configure(choices[i], snapshot)
		option.pressed.connect(func(): _commit_choice("upgrade", {"index": index, "decision_id": decision}))
		_content.add_child(option)
	_choice_skip("跳过本次强化", func(): _commit_choice("skip_upgrade", {"decision_id": decision}))


func _choice_skip(title: String, callback: Callable) -> void:
	var skip := TouchButton.new()
	skip.text = title
	skip.custom_minimum_size = Vector2(144, 48)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(callback)
	_content.add_child(skip)


func _route_page() -> void:
	_title("下一段星野", "已恢复的色彩留在身后")
	_body("选择相邻支路。到达核心后，仍可按启动颜色决定生态方案。")
	var routes: Array = snapshot.get("route_options", [])
	for i in routes.size():
		var option = routes[i]
		var index := i
		var title := (
			str(option.get("title", "支路 %d" % (i + 1))) if option is Dictionary else str(option)
		)
		var description := str(option.get("description", "")) if option is Dictionary else ""
		_button(title + "\n" + description, func(): _emit("route", {"index": index}))
	_button("出发前整理阵容", func(): _show_page("team"))


func _camp_page() -> void:
	_title("林间营地", "安全的停靠，也是构筑的余地")
	_body("从有效事件中选择一次。事件不增加星灵或强化的领取次数。")
	var heal := _button("休憩 · 回复两格护心", func(): _emit("camp", {"kind": "heal"}))
	heal.disabled = int(snapshot.get("health", 5)) >= int(snapshot.get("max_health", 5))
	_button("侦察 · 预览下一分支", func(): _emit("camp", {"kind": "scout"}))
	var discoveries = snapshot.get("discoveries", [])
	for species in Catalog.SPECIES:
		if species == "fusion" or not _discovered(species, discoveries):
			continue
		_button(
			"约定相遇 · 下次奖励指定" + _species_name(species),
			func(): _emit("camp", {"kind": "target", "species": species})
		)
	_button("整理阵容与调和", func(): _show_page("team"))


func _discovered(species: String, discoveries) -> bool:
	if discoveries is Dictionary:
		return discoveries.has(species)
	return species in discoveries


func _codex_page() -> void:
	_title("星灵图鉴", "记住相遇，不带走战斗库存")
	var discoveries = snapshot.get("discoveries", [])
	for species in Catalog.SPECIES:
		if _discovered(species, discoveries):
			_slot_card({"species": species, "stage": 1, "used": false})
			_body(
				(
					"自然色：%s · %s\n三阶依次为幼体、成长体、成熟体。"
					% [COLOR_NAMES[_natural(species)], _brush_name(species)]
				)
			)
		else:
			_body("尚未相遇 · " + _species_name(species))
	_label("调和配方", 23, _content)
	if _discovered("fox", discoveries) and _discovered("bird", discoveries):
		_body("赤绒狐 + 金穗雀 → 霞冠狐\n消耗两只已入槽材料，生成一只；继承较高形态。范围技能按时间自动施放。")
	else:
		_body("见到赤绒狐与金穗雀后，可预览第一张配方。")
	_back(
		(
			"menu"
			if snapshot.get("phase", "") == "menu"
			else ("summary" if snapshot.get("phase", "") == "summary" else "pause")
		)
	)


func _albums_page() -> void:
	_title("星野画册", "每一次恢复，都有自己的配色")
	var albums: Array = snapshot.get("albums", [])
	if albums.is_empty():
		_body("还没有完成的景观记录。彩碑清场后，原有景观与尸体转化生态会一起留下。")
	for album in albums:
		if album is Dictionary:
			_label(str(album.get("title", "星野 · 种子 %s" % str(album.get("seed", 0)))), 22, _content)
			if album.has("color_score"):
				_body("上色积分 %d" % int(album.color_score))
			var ecology: Array = album.get("ecology", [])
			_body(
				(
					"%s · 恢复 %d 个彩碑\n留下 %d 处生态 · 行走了 %d 分钟"
					% [
						str(album.get("result", "探索记录")),
						int(album.get("cleared", 0)),
						ecology.size(),
						int(float(album.get("elapsed", 0)) / 60.0)
					]
				)
			)
			var counts := [0, 0, 0, 0, 0, 0]
			for item in ecology:
				if item is Dictionary:
					counts[_color_index(item.get("color", 0))] += 1
			var colors := PackedStringArray()
			for i in 6:
				if counts[i] > 0:
					colors.append("%s × %d" % [COLOR_NAMES[i], counts[i]])
			if not colors.is_empty():
				_body(" / ".join(colors))
		else:
			_body(str(album))
	_body("画册保存发现与景观，不重复领取伙伴。")
	_back(
		(
			"menu"
			if snapshot.get("phase", "") == "menu"
			else ("summary" if snapshot.get("phase", "") == "summary" else "pause")
		)
	)


func _summary_page() -> void:
	var result: String = str(snapshot.get("result", "探索结束"))
	_title(
		{"victory": "星核重新亮起", "defeat": "本次探索落幕", "abandoned": "留待下一次相遇"}.get(result, result),
		"本局航行结算"
	)
	var stats: Dictionary = snapshot.get("stats", {})
	_label("上色积分 %d" % int(snapshot.get("color_score", 0)), 28, _content, Color("936416"))
	_body(
		(
			"路线种子：%s\n已清场并恢复的彩碑：%s\n化解混沌：%s\n留下生态：%s\n探索时长：%d 分 %02d 秒"
			% [
				str(snapshot.get("seed", 0)),
				str(stats.get("nodes", stats.get("completed", 0))),
				str(stats.get("kills", 0)),
				str(stats.get("ecology", snapshot.get("ecology", []).size())),
				int(float(stats.get("elapsed", 0)) / 60.0),
				int(stats.get("elapsed", 0)) % 60
			]
		)
	)
	_body("图鉴与已完成景观已保留。新局会重置本局队伍、形态、强化与碎片，并可重新选择首位星灵伙伴。")
	_button("回看星野画册", func(): _show_page("albums"))
	_button("查看星灵图鉴", func(): _show_page("codex"))
	_button("以新种子再出发", _start_new_run)
	_button("返回星图", func(): _emit("menu"))


func _input(event: InputEvent) -> void:
	if _page == "planet_loading":
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not event.echo:
		if event.physical_keycode == KEY_ESCAPE and event.pressed:
			if _page == "starter_encounter":
				_emit("cancel_encounter")
			elif _page == "pause":
				_resume()
			elif not modal_open:
				open_page("pause")
			elif not _automatic:
				_show_page("pause")
			get_viewport().set_input_as_handled()



func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(root):
		_focus_lost = true
		joystick.release()
		_emit("pause", {"value": true})
		if not modal_open and snapshot.get("phase", "menu") not in ["menu", "summary"]:
			_prior_paused = false
			_show_page("pause")


func _brush_name(species: String) -> String:
	var info: Dictionary = Catalog.SPECIES.get(species, {})
	var name: String = Catalog.BRUSH_NAMES.get(info.get("brush", "bucket"), "笔触")
	if float(info.get("attack", {}).get("mods", {}).get("horizontal_length", 1.0)) > 1.0:
		name = "加宽" + name
	return name
