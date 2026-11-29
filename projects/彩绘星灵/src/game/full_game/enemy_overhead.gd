extends Node2D
## Screen-space health bars with delayed white damage trail and centred primer colour dot above living enemies.
## Reduce-flash mode intentionally retains the white damage trail.
const HeroInk = preload("res://full_game/hero_ink.gd")
const EnemyVisual = preload("res://full_game/enemy_visual.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const PRIMER_COLORS: Array[Color] = [
	Color("ef696f"),
	Color("f4cf67"),
	Color("69bde7"),
]
const BAR_BG := Color("1f141d", 0.86)
const BAR_BORDER := Color("3b2633", 0.95)
const BAR_FILL := Color("ef5a66")
const TRAIL_FILL := Color(0.98, 0.98, 0.99, 0.95)
const TRAIL_HOLD_SECONDS := 0.22
const TRAIL_DECAY_RATE := 1.35
const DOT_RADIUS := 5.5
const DOT_GAP := 8.5
var _trails: Dictionary = {}
var entries: Dictionary = {}


func _init() -> void:
	name = "EnemyOverhead"
	z_index = 40


func reset() -> void:
	_trails.clear()
	entries.clear()
	queue_redraw()


func sync(world: Node3D, camera: Camera3D, data: Dictionary, _settings: Dictionary, delta: float, active: bool) -> void:
	entries.clear()
	if world == null or camera == null or data.is_empty() or data.get("phase", "") in ["menu", "summary"]:
		_trails.clear()
		queue_redraw()
		return
	var living_ids: Dictionary = {}
	var step := maxf(0.0, delta) if active else 0.0
	var to_local: Transform2D = get_parent().get_global_transform_with_canvas().affine_inverse() if get_parent() is CanvasItem else Transform2D.IDENTITY
	var viewport_rect := get_viewport().get_visible_rect() if get_viewport() != null else Rect2(0, 0, 540, 960)
	var default_height := float(world.game.world_profile.actors.enemy_height_m) if world.game != null and world.game.get("world_profile") != null else 1.6
	for enemy in data.get("enemies", []):
		var id := int(enemy.get("id", -1))
		var hp := float(enemy.get("hp", 0.0))
		var max_hp := maxf(1.0, float(enemy.get("max_hp", 1.0)))
		if id <= 0 or hp <= 0.0:
			continue
		living_ids[id] = true
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var trail_state: Dictionary = _update_trail(id, ratio, step)
		if bool(enemy.get("dormant", false)) or not Entry.revealed(enemy):
			continue
		var key := "enemy_" + str(id)
		var actor: Node3D = world.actors.get(key)
		var head_world: Vector3
		var scale_factor := 1.65 if bool(enemy.get("boss", false)) else (1.2 if bool(enemy.get("elite", false)) else 1.0)
		if is_instance_valid(actor) and actor.visible:
			var up_axis := camera.global_basis.y.normalized()
			head_world = actor.global_position + up_axis * (default_height * scale_factor + 0.32)
		else:
			head_world = world.position_on(enemy.pos, default_height * scale_factor + 0.32)
		if camera.is_position_behind(head_world):
			continue
		if world.game != null and not world.game.world_point_visible(head_world):
			continue
		var screen: Vector2 = camera.unproject_position(head_world)
		if not viewport_rect.grow(40.0).has_point(screen):
			continue
		var local_anchor: Vector2 = to_local * screen
		var bar_width := 72.0 if bool(enemy.get("boss", false)) else (56.0 if bool(enemy.get("elite", false)) else 46.0)
		var bar_height := 8.0 if bool(enemy.get("boss", false)) else (7.0 if bool(enemy.get("elite", false)) else 6.0)
		var bar_rect := Rect2(local_anchor.x - bar_width * 0.5, local_anchor.y - bar_height, bar_width, bar_height)
		var primer := HeroInk.active_primer(enemy)
		var dot_center := Vector2(bar_rect.get_center().x, bar_rect.position.y - DOT_GAP)
		entries[id] = {
			"visible": true,
			"bar_rect": bar_rect,
			"hp_ratio": ratio,
			"trail_ratio": float(trail_state.trail),
			"primer_color": primer,
			"dot_center": dot_center,
			"boss": bool(enemy.get("boss", false)),
			"elite": bool(enemy.get("elite", false)),
		}
	for id in _trails.keys():
		if not living_ids.has(id):
			_trails.erase(id)
	queue_redraw()


func _update_trail(id: int, hp_ratio: float, dt: float) -> Dictionary:
	if not _trails.has(id):
		_trails[id] = {"hp": hp_ratio, "trail": hp_ratio, "hold": 0.0}
		return _trails[id]
	var state: Dictionary = _trails[id]
	var prev_hp := float(state.hp)
	if hp_ratio < prev_hp - 0.00001:
		state.trail = maxf(float(state.trail), prev_hp)
		state.hold = TRAIL_HOLD_SECONDS
	elif hp_ratio > float(state.trail):
		state.trail = hp_ratio
		state.hold = 0.0
	state.hp = hp_ratio
	if dt > 0.0 and float(state.trail) > hp_ratio:
		var hold := float(state.hold)
		if hold > 0.0:
			state.hold = maxf(0.0, hold - dt)
		else:
			state.trail = maxf(hp_ratio, float(state.trail) - TRAIL_DECAY_RATE * dt)
	return state


func _draw() -> void:
	for entry in entries.values():
		var rect: Rect2 = entry.bar_rect
		var hp_ratio: float = float(entry.hp_ratio)
		var trail_ratio: float = float(entry.trail_ratio)
		draw_rect(rect.grow(1.5), BAR_BORDER, true)
		draw_rect(rect, BAR_BG, true)
		if trail_ratio > hp_ratio + 0.001:
			var trail_rect := Rect2(rect.position, Vector2(rect.size.x * trail_ratio, rect.size.y))
			draw_rect(trail_rect, TRAIL_FILL, true)
		if hp_ratio > 0.0:
			var fill_rect := Rect2(rect.position, Vector2(rect.size.x * hp_ratio, rect.size.y))
			draw_rect(fill_rect, BAR_FILL, true)
		var primer: int = int(entry.primer_color)
		if primer in HeroInk.PALETTE_COLORS:
			var center: Vector2 = entry.dot_center
			draw_circle(center, DOT_RADIUS + 2.0, Color("24131c", 0.92))
			draw_circle(center, DOT_RADIUS + 0.9, Color("fff7e8", 0.95))
			draw_circle(center, DOT_RADIUS - 0.2, PRIMER_COLORS[primer])
