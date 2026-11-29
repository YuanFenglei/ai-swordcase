extends "res://通用组件/touch_button.gd"
## Presentation only: availability comes from the run's per-instance offer.
const Catalog = preload("res://full_game/catalog.gd")
const READY_RING = preload("res://full_game/art/ui/大招就绪光环.svg")
const READY_SPARKS = preload("res://full_game/art/ui/大招就绪星芒.svg")
static var portraits: Dictionary = {}
var slot_id := -1
var portrait: Texture2D
var tint := Color.WHITE
var status := ""
var is_ready := false
var animate := false
var clock := 0.0


func _ready() -> void:
	super._ready()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


static func portrait_region(texture: Texture2D) -> Rect2:
	var image := texture.get_image()
	image.resize(128, 128, Image.INTERPOLATE_NEAREST)
	var first := Vector2i(128, 128)
	var last := Vector2i.ZERO
	for y in 128:
		for x in 128:
			# Ignore nearly invisible source pixels outside the actual artwork.
			if image.get_pixel(x, y).a < 0.15:
				continue
			first = first.min(Vector2i(x, y))
			last = last.max(Vector2i(x + 1, y + 1))
	if last.x <= first.x or last.y <= first.y:
		return Rect2(Vector2.ZERO, texture.get_size())
	var scale := texture.get_size() / 128.0
	return Rect2(Vector2(first) * scale, Vector2(last - first) * scale)


func configure(slot: Dictionary, blocked: bool, settings: Dictionary) -> void:
	if slot_id != int(slot.id):
		release_touch()
	slot_id = int(slot.id)
	var path := Catalog.portrait_path(slot.species, int(slot.get("stage", 1)))
	var present := not path.is_empty() and ResourceLoader.exists(path)
	if present and not portraits.has(path):
		var texture: Texture2D = load(path)
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		# Original portraits contain large transparent margins; trim only at display time.
		atlas.region = portrait_region(texture)
		portraits[path] = atlas
	portrait = portraits.get(path) if present else null
	tint = Catalog.COLORS[int(Catalog.SPECIES[slot.species].color)]
	var offer: Dictionary = slot.get("active_offer", {})
	is_ready = offer.get("available", false) and not blocked
	disabled = not is_ready
	status = "暂停" if blocked else str(offer.get("label", "不可用"))
	tooltip_text = str(Catalog.SPECIES[slot.species].name) + " · " + str(offer.get("reason", ""))
	animate = is_ready and not settings.get("reduce_flash", false) and not settings.get("low_fx", false)
	set_process(animate)
	if disabled:
		release_touch()
	queue_redraw()


func _process(delta: float) -> void:
	clock = fmod(clock + delta, TAU * 5.0)
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= size.x * 0.5


func _contains(point: Vector2) -> bool:
	return super._contains(point) and _has_point(point - global_position)


func _draw() -> void:
	var center := size * 0.5
	var radius := size.x * 0.39
	var held := touch_inside and touch_id >= 0 or is_pressed()
	draw_circle(center + Vector2(0, 2), radius + 2, Color("303039"))
	draw_circle(center, radius, Color("f1efe6") if not held else Color("d2e9dd"))
	draw_arc(center, radius, 0, TAU, 64, tint if is_ready else Color("8c9393"), 3, true)
	if portrait != null:
		var extent := Vector2.ONE * radius * 1.55
		var scale := minf(extent.x / portrait.get_width(), extent.y / portrait.get_height())
		var fitted := portrait.get_size() * scale
		draw_texture_rect(portrait, Rect2(center - fitted * 0.5, fitted), false,
			Color.WHITE if is_ready else Color(0.65, 0.65, 0.65, 0.8))
	if is_ready:
		var alpha := 0.82 + 0.18 * sin(clock * 2.0) if animate else 1.0
		draw_texture_rect(READY_RING, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, alpha))
		draw_set_transform(center, clock * 0.3 if animate else 0.0)
		draw_texture_rect(READY_SPARKS, Rect2(-center, size), false)
		draw_set_transform(Vector2.ZERO)
	var font := get_theme_font("font")
	var text_size := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var baseline := Vector2(center.x - text_size.x * 0.5, size.y - 3)
	draw_string_outline(font, baseline, status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color("303039"))
	draw_string(font, baseline, status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("fff4d7"))
