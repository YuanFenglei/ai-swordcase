extends RefCounted
## Nested metadata guards; additive fields remain optional for legacy v3 records.
const R = preload("res://full_game/save_records.gd")
const N = preload("res://full_game/combat_save.gd")
const C = preload("res://full_game/catalog.gd")
const ColorUltimates = preload("res://full_game/color_ultimate_save.gd")
const Seasons = preload("res://full_game/planet_seasons.gd")


static func profile(value: Dictionary) -> bool:
	if not R.finite_tree(value):
		return false
	for key in ["discoveries", "recipes", "milestones"]:
		for item in value[key]:
			if not item is String:
				return false
	for album in value.albums:
		if album.has("color_score") and not R.integer(album.color_score):
			return false
		if not R.saved_integer(album.get("seed")) or not R.integer(album.get("cleared")):
			return false
		if not R.integer(album.get("kills")) or not N.number(album.get("elapsed"), 0, R.LIMIT):
			return false
		for item in album.ecology:
			if not ecology(item):
				return false
		for region in album.regions:
			if (not region is Dictionary or not R.point(region.get("pos"))
				or not R.integer(region.get("id")) or not N.number(region.get("radius"), 0, 1000)):
				return false
	return true


static func ecology(item: Variant) -> bool:
	return (item is Dictionary and R.point(item.get("pos")) and R.integer(item.get("id"), 1)
		and R.integer(item.get("color"), 0, 5) and R.integer(item.get("variant"), 0, 1)
		and R.integer(item.get("node")) and item.get("boss") is bool)


static func corpse(item: Dictionary) -> bool:
	if (not R.integer(item.get("major"), 0, 5) or not R.integer(item.get("node"))
		or not item.get("converted") is bool or not item.get("boss") is bool):
		return false
	if not item.get("colors") is Array or item.colors.size() != 6 or not R.bands(item):
		return false
	for value in item.colors:
		if not N.number(value, 0, 1.000001):
			return false
	return true


static func actor(actor: Dictionary, starling: bool) -> bool:
	if starling:
		if actor.has("active_cooldown") and not N.number(actor.active_cooldown, 0, C.AUTO_SKILL_INTERVAL):
			return false
		if actor.has("facing") and (not R.point(actor.facing)
			or actor.facing.length_squared() < 0.99 or actor.facing.length_squared() > 1.01):
			return false
	var numbers := ["attack_started"] if starling else ["rethink", "hit_sequence", "turn", "threat_id"]
	for key in numbers:
		if actor.has(key) and not N.number(actor[key], -R.LIMIT, R.LIMIT):
			return false
	var strings := ["attack_delivery"] if starling else ["ai_state", "combo", "mode"]
	for key in strings:
		if actor.has(key) and not actor[key] is String:
			return false
	if actor.has("attack_direction") and not R.point(actor.attack_direction):
		return false
	for key in ["rostered", "encounter"]:
		if actor.has(key) and not actor[key] is bool:
			return false
	return true


static func state(d: Dictionary) -> bool:
	if d.has("player_state") and d.player_state not in ["idle", "moving", "hurt", "dead"]:
		return false
	if d.has("planet_theme") and not d.planet_theme is String:
		return false
	if d.has("planet_season") and (not d.planet_season is String or not Seasons.PALETTES.has(d.planet_season)):
		return false
	for item in d.corpses:
		if not corpse(item) or not N.number(item.get("died_at", d.elapsed), 0.0, d.elapsed):
			return false
	for item in d.ecology:
		if not ecology(item):
			return false
	for choice in d.upgrade_choices:
		if not choice.get("id") is String:
			return false
		if choice.id != "slot" and C.upgrade_entry(choice.id).is_empty():
			return false
		for key in ["name", "description", "tag"]:
			if not choice.get(key, "") is String:
				return false
	for species in d.starter_choices:
		if species not in C.SPECIES:
			return false
	for key in ["rng_seed", "selected_slot_id", "nav_node"]:
		if d.has(key) and not R.saved_integer(d[key]):
			return false
	return progression(d) and ColorUltimates.valid(d) and unique_ids(d)


static func progression(d: Dictionary) -> bool:
	for key in ["join_sequence", "decision_id"]:
		if d.has(key) and not R.integer(d[key]):
			return false
	if not d.get("reward_choices", []) is Array:
		return false
	var choices: Array = d.get("reward_choices", [])
	if choices.size() > 3:
		return false
	var species_seen: Array = []
	for species in choices:
		if species not in C.SPECIES or species in species_seen:
			return false
		species_seen.append(species)
	var received: Variant = d.get("fragment_received", [0, 0, 0, 0, 0, 0])
	if not received is Array or received.size() != 6:
		return false
	for count in received:
		if not R.integer(count):
			return false
	var orders: Array = []
	for slot in d.slots:
		if slot.has("join_order"):
			if (not R.integer(slot.join_order, 1, d.get("join_sequence", 0))
				or int(slot.join_order) in orders):
				return false
			orders.append(int(slot.join_order))
		if slot.has("growth_started") and not N.number(slot.growth_started, 0, d.elapsed):
			return false
		if slot.has("growth_from") and not R.integer(slot.growth_from, 1, int(slot.stage)):
			return false
	if d.panel == "pet_reward" and (choices.is_empty() or not d.pending_reward.is_empty()):
		return false
	if d.panel == "starter" and (d.starter_choices.is_empty() or not d.slots.is_empty()):
		return false
	return true


static func unique_ids(d: Dictionary) -> bool:
	var ids: Dictionary = {}
	var records: Array = []
	for key in ["slots", "enemies", "corpses", "ecology", "fragments", "hazards"]:
		records.append_array(d.get(key, []))
	if not d.pending_reward.is_empty():
		records.append(d.pending_reward)
	for item in records:
		if not item is Dictionary or not R.integer(item.get("id"), 1, d.next_id):
			return false
		if ids.has(int(item.id)):
			return false
		ids[int(item.id)] = true
	return true
