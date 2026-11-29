extends Control
## Visualisation shares the game's coverage predicate; never deals damage.
const Motion = preload("res://full_game/brush_motion.gd")
const Catalog = preload("res://full_game/catalog.gd")
const Art = preload("res://full_game/ui_art.gd")
var species := "fusion"
var ink_color := Color("eda572")
var upgrades: Dictionary = {}
var reduced_motion := false
var progress := 0.0


func _ready() -> void:
	custom_minimum_size.y = 150
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if reduced_motion:
		progress = 1.0
	set_process(not reduced_motion)


func _process(delta: float) -> void:
	progress = minf(1.0, progress + delta * 1.7)
	queue_redraw()
	if progress >= 1.0:
		set_process(false)


func _draw() -> void:
	var background := Art.frame("panel-sketch")
	draw_style_box(background, Rect2(Vector2.ZERO, size))
	var scale_factor := minf(size.x / 18.0, size.y / 12.0)
	var origin := Vector2(size.x / 2.0, size.y - 28)
	var brush: String = Catalog.SPECIES.get(species, {}).get("brush", "horizontal")
	var mods := upgrades.duplicate(true)
	mods.merge(Catalog.SPECIES.get(species, {}).get("attack", {}).get("mods", {}), true)
	mods.target_distance = 2.5 if brush == "bucket" else 4.5
	var effect := {
		"pos": Vector2.ZERO,
		"direction": Vector2.UP,
		"brush": brush,
		"mods": mods,
		"active": false,
		"age": progress
	}
	for x in range(-40, 41):
		for y in range(-46, 25):
			var point := Vector2(x, y) * 0.2
			var painted := (
				Catalog.ground_inside(brush, point, Vector2.ZERO, Vector2.UP, mods, false)
				and Motion.arrival(effect, point) <= progress
			)
			var wave := brush == "ring" and Motion.contact(effect, point, maxf(0, progress - 0.04))
			var circle_warning := (
				brush == "circle"
				and progress < Motion.draw_time(effect)
				and (
					absf(
						(
							point.distance_to(Vector2.UP * float(mods.target_distance))
							- float(Catalog.geometry(brush, mods).radius)
						)
					)
					< 0.12
				)
			)
			if painted or wave or circle_warning:
				draw_rect(
					Rect2(
						origin + point * scale_factor, Vector2.ONE * maxf(2.0, scale_factor * 0.21)
					),
					ink_color
				)
	draw_circle(origin, 5, Art.INK)
	draw_circle(origin + Vector2.UP * float(mods.target_distance) * scale_factor, 3, Color.WHITE)
	draw_line(origin - Vector2(0, 8), origin - Vector2(0, 19), Art.INK, 2)
	var font := get_theme_font("font")
	draw_string(
		font, Vector2(12, 23), "笔触预览 · 下方施放者，上方锁定点", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Art.MUTED
	)
