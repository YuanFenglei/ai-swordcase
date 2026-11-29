extends RefCounted
## Pure hero palette, auto-spray constants, primer state and four colour reactions.
## No scene objects, timers, or file IO.
const C = preload("res://full_game/catalog.gd")
const PALETTE_COLORS: Array[int] = [0, 1, 2]
const HERO_SOURCE_ID := -1
const HERO_RANGE := 14.0
const HERO_DAMAGE := 8.0
const HERO_DOT := 0.0
const HERO_COOLDOWN := 0.8
const HERO_BASE_WIDTH := 1.0
const HERO_END_WIDTH := 4.0
const HERO_DURATION := 0.52
const PRIMER_DURATION := 3.0
const REACTION_DAMAGE := 8.0
const BLOOM_RADIUS := 3.0
const SPLASH_LENGTH := 5.0
const SPLASH_HALF_WIDTH := 0.85
const STICKY_DURATION := 2.0
const STICKY_SPEED_FACTOR := 0.5
const REACTION_NAMES := {
	"rich": "浓彩",
	"bloom": "洇开",
	"splash": "飞溅",
	"sticky": "黏彩",
}


static func unlocked_mask(state: Dictionary) -> Array[bool]:
	var mask: Array[bool] = [false, false, false]
	if state.is_empty():
		return mask
	for slot in state.get("slots", []):
		var species: String = str(slot.get("species", ""))
		if not C.SPECIES.has(species):
			continue
		var color := int(C.SPECIES[species].color)
		if color >= 0 and color < mask.size():
			mask[color] = true
	return mask


static func unlocked_colors(state: Dictionary) -> Array[int]:
	var mask := unlocked_mask(state)
	var result: Array[int] = []
	for color in PALETTE_COLORS:
		if mask[color]:
			result.append(color)
	return result


static func is_unlocked(state: Dictionary, color: int) -> bool:
	if color not in PALETTE_COLORS:
		return false
	return unlocked_mask(state)[color]


static func locked_hint(color: int) -> String:
	if color not in PALETTE_COLORS:
		return ""
	return "获得%s色星灵后解锁" % C.COLOR_NAMES[color]


static func first_roster_color(state: Dictionary) -> int:
	if state.is_empty():
		return -1
	for slot in state.get("slots", []):
		var species: String = str(slot.get("species", ""))
		if not C.SPECIES.has(species):
			continue
		var color := int(C.SPECIES[species].color)
		if color in PALETTE_COLORS:
			return color
	return -1


static func selected_color(state: Dictionary) -> int:
	if state.is_empty():
		return -1
	var mask := unlocked_mask(state)
	var hero: Dictionary = state.get("hero", {})
	if hero.has("color"):
		var current := int(hero.color)
		if current in PALETTE_COLORS and mask[current]:
			return current
	return first_roster_color(state)


static func sync_selected_color(state: Dictionary) -> int:
	var chosen := selected_color(state)
	if state.has("hero") and state.hero is Dictionary and chosen in PALETTE_COLORS:
		state.hero.color = chosen
	return chosen


static func select_color(state: Dictionary, color: int) -> Dictionary:
	if state.is_empty() or color not in PALETTE_COLORS:
		return {"ok": false, "color": selected_color(state), "hint": ""}
	if not is_unlocked(state, color):
		return {"ok": false, "color": selected_color(state), "hint": locked_hint(color)}
	if state.has("hero") and state.hero is Dictionary:
		state.hero.color = color
	return {"ok": true, "color": color, "hint": ""}


static func active_primer(enemy: Dictionary) -> int:
	var remaining := float(enemy.get("primer_time", 0.0))
	if remaining <= 0.0:
		return -1
	var color := int(enemy.get("primer_color", -1))
	return color if color in PALETTE_COLORS else -1


static func apply_primer(enemy: Dictionary, color: int) -> void:
	if color not in PALETTE_COLORS:
		return
	enemy.primer_color = color
	enemy.primer_time = PRIMER_DURATION


static func clear_primer(enemy: Dictionary) -> void:
	enemy.primer_color = -1
	enemy.primer_time = 0.0


static func apply_slow(enemy: Dictionary) -> void:
	enemy.slow_time = STICKY_DURATION


static func speed_factor(enemy: Dictionary) -> float:
	return STICKY_SPEED_FACTOR if float(enemy.get("slow_time", 0.0)) > 0.0 else 1.0


static func tick_enemies(state: Dictionary, dt: float) -> void:
	if dt <= 0.0:
		return
	for enemy in state.get("enemies", []):
		var primer_left := float(enemy.get("primer_time", 0.0))
		if primer_left > 0.0:
			primer_left -= dt
			if primer_left <= 0.000001:
				clear_primer(enemy)
			else:
				enemy.primer_time = primer_left
		var slow_left := float(enemy.get("slow_time", 0.0))
		if slow_left > 0.0:
			slow_left -= dt
			enemy.slow_time = 0.0 if slow_left <= 0.000001 else slow_left


static func reaction_for(primer: int, trigger: int) -> Dictionary:
	if primer not in PALETTE_COLORS or trigger not in PALETTE_COLORS:
		return {}
	var id := ""
	if primer == trigger:
		id = "rich"
	else:
		var pair := mini(primer, trigger) * 10 + maxi(primer, trigger)
		match pair:
			2: # 0 (red) + 2 (blue)
				id = "bloom"
			1: # 0 (red) + 1 (yellow)
				id = "splash"
			12: # 1 (yellow) + 2 (blue)
				id = "sticky"
	if id.is_empty():
		return {}
	return {"id": id, "name": REACTION_NAMES[id]}


static func bloom_hits(anchor: Vector2, other_pos: Vector2) -> bool:
	return anchor.distance_to(other_pos) <= BLOOM_RADIUS + 0.00001


static func splash_hits(anchor: Vector2, direction: Vector2, other_pos: Vector2) -> bool:
	var forward := direction.normalized()
	if forward.is_zero_approx():
		forward = Vector2.UP
	var side := Vector2(-forward.y, forward.x)
	var rel := other_pos - anchor
	var along := rel.dot(forward)
	var lateral := absf(rel.dot(side))
	return along >= -0.00001 and along <= SPLASH_LENGTH + 0.00001 and lateral <= SPLASH_HALF_WIDTH + 0.00001
