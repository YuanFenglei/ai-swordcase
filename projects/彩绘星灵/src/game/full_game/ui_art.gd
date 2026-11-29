extends RefCounted
## Shared visual resources only; gameplay and pointer ownership stay in their existing layers.
const INK := Color("303039")
const MUTED := Color("585e60")
const PAPER := Color("f1efe6")
const PATH := "res://full_game/art/ui/"
const PAGE_ICONS := {
	"menu": "planet",
	"pause": "pause",
	"objective": "route",
	"settings": "settings",
	"brush": "brush",
	"active": "active",
	"active_confirm": "active",
	"team": "team",
	"evolve": "evolve",
	"harmonize": "harmonize",
	"confirm": "confirm",
	"reward": "reward",
	"upgrades": "upgrade",
	"route": "route",
	"camp": "camp",
	"codex": "book",
	"albums": "album",
	"summary": "summary"
}
static var textures: Dictionary = {}


static func texture(id: String) -> Texture2D:
	if not textures.has(id):
		textures[id] = load(PATH + id + (".png" if id == "menu-planet" else ".svg"))
	return textures[id]


static func frame(id: String, compact: bool = false) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture(id.replace("button-", "chip-") if compact else id)
	var panel := id.begins_with("panel-")
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_texture_margin(side, 18 if panel else (12 if compact else 24))
		style.set_content_margin(side, 6 if compact else 18)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		style.set_texture_margin(side, 18)
		style.set_content_margin(side, 4 if compact else 12)
	return style


static func button(button_node: Button, variant: String = "paper", compact: bool = false) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var art: String = {
			"normal": variant,
			"hover": "hover",
			"pressed": "pressed",
			"disabled": "disabled",
			"focus": "focus"
		}[state]
		button_node.add_theme_stylebox_override(state, frame("button-" + art, compact))
	button_node.add_theme_color_override("font_color", INK)
	button_node.add_theme_color_override("font_hover_color", INK)
	button_node.add_theme_color_override("font_pressed_color", INK)
	button_node.add_theme_color_override("font_disabled_color", Color("72756f"))
	button_node.add_theme_constant_override("outline_size", 0)
	button_node.add_theme_constant_override("h_separation", 8)
	button_node.add_theme_constant_override("icon_max_width", 22 if compact else 28)
	button_node.expand_icon = true


static func icon(id: String, extent: float = 52) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture("icon-" + id)
	result.custom_minimum_size = Vector2.ONE * extent
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func page_icon(page: String, data: Dictionary = {}) -> String:
	if page == "confirm":
		return (
			{
				"evolve": "evolve",
				"harmonize": "harmonize",
				"abandon": "warning",
				"begin_encounter": "warning",
				"reward": "warning",
				"upgrade": "upgrade"
			}
			. get(data.get("action", ""), "confirm")
		)
	return PAGE_ICONS.get(page, "planet")


static func decorate_button(button_node: Button, text: String, page: String) -> void:
	var symbol := ""
	var variant := "paper"
	if text.begins_with("返回") or text.begins_with("留在"):
		symbol = "back"
	elif text.contains("放弃") or text.contains("结束本次") or text.begins_with("替换"):
		symbol = "warning"
		variant = "rose"
	elif (
		text.begins_with("开始")
		or text.begins_with("继续探索")
		or text.begins_with("确认")
		or text.begins_with("施放")
		or text.begins_with("前往下一")
	):
		symbol = "active" if text.begins_with("施放") else "planet"
		variant = "lime"
	elif text.contains("图鉴"):
		symbol = "book"
	elif text.contains("画册"):
		symbol = "album"
	elif text.contains("设置"):
		symbol = "settings"
	elif text.contains("进化"):
		symbol = "evolve"
		variant = "mint"
	elif text.contains("阵容"):
		symbol = "team"
	elif text.contains("追踪") or text.contains("目标"):
		symbol = "route"
	elif page == "upgrades":
		symbol = "upgrade"
		variant = "mint"
	button(button_node, variant)
	if not symbol.is_empty():
		button_node.icon = texture("icon-" + symbol)
