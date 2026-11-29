extends RefCounted
## Structural guards run before migration or any geometry construction.
const C = preload("res://full_game/catalog.gd")
const Numbers = preload("res://full_game/combat_save.gd")
const Config = preload("res://full_game/enemy_config.gd")
const LIMIT := 9007199254740991.0


static func integer(value: Variant, minimum: float = 0, maximum: float = LIMIT) -> bool:
	return Numbers.number(value, minimum, maximum) and float(value) == floor(float(value))


static func point(value: Variant) -> bool:
	return Numbers.point(value) and value.length() < 100000.0


static func finite_tree(value: Variant, depth: int = 0) -> bool:
	if depth > 32:
		return false
	if value is float:
		return is_finite(value)
	if value is Vector2 or value is Vector3:
		return value.is_finite()
	if value is Array or value is Dictionary:
		for item in value.values() if value is Dictionary else value:
			if not finite_tree(item, depth + 1):
				return false
	return true


static func scalar_state(d: Dictionary) -> bool:
	if not finite_tree(d) or not point(d.player) or not point(d.facing):
		return false
	for key in ["next_id", "step", "normal_clears", "elite_clears", "cycle", "kills", "round",
		"planet", "planet_clears", "xp", "level", "xp_required", "pending_levels"]:
		if not integer(d[key]):
			return false
	for key in ["health", "max_health", "cooldown", "recovery", "battle_time", "invulnerable", "elapsed", "ink_cap"]:
		if not Numbers.number(d[key], 0, LIMIT):
			return false
	if not Numbers.number(d.spawn_clock, 0, LIMIT) or d.max_health <= 0 or d.health > d.max_health:
		return false
	# Capacity is a legacy scalar, not a limit on the number of valid starling records.
	if not integer(d.capacity) or not integer(d.color, 0, 5) or not integer(d.target_id, -1):
		return false
	if not saved_integer(d.seed) or not saved_integer(d.rng):
		return false
	for key in ["firing", "scouted", "planet_won", "slot_chosen", "boss_reward_pending"]:
		if not d[key] is bool:
			return false
	for key in ["phase", "panel", "result", "next_species"]:
		if not d[key] is String:
			return false
	for value in d.upgrades.values():
		if not integer(value):
			return false
	return true


static func saved_integer(value: Variant) -> bool:
	if value is String:
		return value.is_valid_int()
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value))


static func scheme(value: Variant) -> bool:
	return (value is Dictionary and integer(value.get("color"), 0, 5)
		and value.get("species", "") in C.SPECIES and value.get("label") is String)


static func node(value: Variant) -> bool:
	if not value is Dictionary or not integer(value.get("id")) or not point(value.get("pos")):
		return false
	if value.has("region_radius") and not Numbers.number(value.region_radius, 0.1, 50.0):
		return false
	if value.get("type") not in ["normal", "elite", "boss"] or not value.get("title") is String:
		return false
	if not value.get("cleared") is bool or not value.get("reward_claimed") is bool:
		return false
	if not Numbers.number(value.get("charge"), 0, 100) or not point(value.get("rest_pos")):
		return false
	if not value.get("schemes") is Array or value.schemes.is_empty():
		return false
	for entry in value.schemes:
		if not scheme(entry):
			return false
	if not value.get("locked") is Dictionary or (not value.locked.is_empty() and not scheme(value.locked)):
		return false
	if not value.get("supplies") is Array or not value.get("obstacles") is Array:
		return false
	for supply in value.supplies:
		if not supply is Dictionary or not point(supply.get("pos")) or not integer(supply.get("color"), 0, 5):
			return false
	for obstacle in value.obstacles:
		if (not obstacle is Dictionary or not point(obstacle.get("pos"))
			or not Numbers.number(obstacle.get("radius"), 0, 1000)):
			return false
	if value.has("reward_choices"):
		if not value.reward_choices is Array or value.reward_choices.size() != 3:
			return false
		var seen: Array = []
		for species in value.reward_choices:
			if species not in C.SPECIES or species in seen:
				return false
			seen.append(species)
	return not value.has("reward_species") or value.reward_species in C.SPECIES


static func enemy(e: Variant, next_id: int) -> bool:
	if not e is Dictionary or not integer(e.get("id"), 1, next_id) or not point(e.get("pos")):
		return false
	if not e.get("boss") is bool or not e.get("elite") is bool or not integer(e.get("kind"), 0, 2):
		return false
	if e.get("archetype", "scraper") not in Config.NAMES:
		return false
	if not Numbers.number(e.get("max_hp"), 0.001, LIMIT) or not Numbers.number(e.get("hp"), 0, e.max_hp):
		return false
	if not e.get("colors") is Array or e.colors.size() != 6:
		return false
	for value in e.colors:
		if not Numbers.number(value, 0, 1.000001):
			return false
	for key in ["cooldown", "clean", "clean_warn", "attack", "dot", "age", "recovery_left"]:
		if not Numbers.number(e.get(key, 0), -1, LIMIT):
			return false
	for key in ["facing", "target", "attack_pos", "attack_from"]:
		if e.has(key) and not point(e[key]):
			return false
	if not integer(e.get("last_color", 0), 0, 5):
		return false
	if e.has("primer_color") and not integer(e.primer_color, -1, 2):
		return false
	for key in ["primer_time", "slow_time"]:
		if e.has(key) and not Numbers.number(e[key], 0, LIMIT):
			return false
	return bands(e)


static func bands(record: Dictionary) -> bool:
	if not record.get("bands", []) is Array or not record.get("color_order", []) is Array:
		return false
	if record.has("color_order") and record.color_order.size() != 6:
		return false
	for value in record.get("color_order", []):
		if not integer(value):
			return false
	for band in record.get("bands", []):
		if (not band is Dictionary or not integer(band.get("color"), 0, 5)
			or not Numbers.number(band.get("end"), 0, 1.000001)):
			return false
	return true


static func collections(d: Dictionary) -> bool:
	for key in ["corpses", "ecology", "gardens", "waves", "effects", "restored", "fragments", "upgrade_choices"]:
		for item in d[key]:
			if not item is Dictionary:
				return false
	for key in ["corpses", "ecology", "gardens", "waves", "restored", "fragments"]:
		for item in d[key]:
			if not point(item.get("pos")):
				return false
	for wave in d.waves:
		if not Numbers.number(wave.get("time"), 0, LIMIT) or not Numbers.number(wave.get("warn"), 0, 10):
			return false
		for key in ["spawned", "boss", "elite"]:
			if not wave.get(key) is bool:
				return false
		if not integer(wave.get("kind"), 0, 2) or wave.get("archetype", "scraper") not in Config.NAMES:
			return false
	for tile in d.ground.values():
		if not tile is Dictionary or not point(tile.get("pos")) or not integer(tile.get("color"), 0, 5):
			return false
		if not Numbers.number(tile.get("life"), 0, LIMIT) or not Numbers.number(tile.get("damage"), 0, LIMIT):
			return false
		if tile.has("damage_life") and not Numbers.number(tile.damage_life, 0, C.GROUND_DAMAGE_LIFE):
			return false
		if tile.has("wet_at") and not Numbers.number(tile.wet_at, -LIMIT, LIMIT):
			return false
	for drop in d.fragments:
		if (not integer(drop.get("id"), 1, d.next_id) or not integer(drop.get("color"), 0, 5)
			or not integer(drop.get("amount"), 0)):
			return false
	for region in d.restored:
		if not integer(region.get("id")) or not Numbers.number(region.get("radius"), 0, 1000):
			return false
	for garden in d.gardens:
		if not Numbers.number(garden.get("life"), 0, LIMIT):
			return false
	if not d.partner.is_empty() and (not point(d.partner.get("pos")) or d.partner.get("species") not in C.SPECIES
		or not Numbers.number(d.partner.get("age"), 0, LIMIT)):
		return false
	return true
