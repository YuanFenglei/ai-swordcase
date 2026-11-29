extends RefCounted
## Validate both the current run and checkpoint before any live state is replaced.
const Restoration = preload("res://full_game/node_restoration.gd")
const Score = preload("res://full_game/color_score.gd")
const C = preload("res://full_game/catalog.gd")
const Records = preload("res://full_game/save_records.gd")
const Effects = preload("res://full_game/save_effects.gd")
const Details = preload("res://full_game/save_details.gd")
const CombatSave = preload("res://full_game/combat_save.gd")
const PaintSave = preload("res://full_game/paint_save.gd")
const PaintSpace = preload("res://full_game/paint_space.gd")
const NodeActivation = preload("res://full_game/node_activation.gd")
const PetAI = preload("res://full_game/pet_ai.gd")
const HERO_SPECIES := ["fox", "bird", "ray", "squirrel", "turtle", "moth"] + C.RANDOM_PET_SPECIES
const REQUIRED := [
	"seed", "rng", "phase", "panel", "health",
	"max_health", "ink", "color", "firing", "cooldown",
	"recovery", "slots", "capacity", "next_id", "step",
	"normal_clears", "elite_clears", "cycle", "player", "facing",
	"nodes", "node", "enemies", "corpses", "ecology",
	"ground", "gardens", "waves", "battle_time", "pending_reward",
	"partner", "upgrade_choices", "upgrades", "route_options", "invulnerable",
	"result", "kills", "elapsed", "round", "target_id",
	"next_species", "scouted", "restored", "effects", "planet",
	"planet_clears", "planet_won", "slot_chosen", "map_nodes", "fragments",
	"color_fragments", "xp", "level", "xp_required", "pending_levels",
	"boss_reward_pending", "spawn_clock", "ink_cap", "starter_choices",
]


static func valid(payload: Dictionary, world_radius: float) -> bool:
	if not payload.get("profile") is Dictionary or not payload.get("run") is Dictionary:
		return false
	var profile: Dictionary = payload.profile
	for key in ["discoveries", "recipes", "albums", "milestones"]:
		if not profile.get(key) is Array:
			return false
	if not profile.get("tutorial") is bool or not payload.get("settings", {}) is Dictionary:
		return false
	for album in profile.albums:
		if not album is Dictionary or not album.get("result") is String:
			return false
		for key in ["ecology", "regions"]:
			if not album.get(key) is Array:
				return false
	for value in payload.get("settings", {}).values():
		if not value is bool:
			return false
	if not payload.get("checkpoint", {}) is Dictionary:
		return false
	if not Details.profile(profile):
		return false
	return state(payload.run, world_radius) and state(payload.get("checkpoint", {}), world_radius)


static func state(d: Dictionary, world_radius: float) -> bool:
	if d.is_empty():
		return true
	for key in REQUIRED:
		if not d.has(key):
			return false
	if not _containers(d) or not Records.scalar_state(d) or not Records.collections(d):
		return false
	if not _color_score(d):
		return false
	if not _nodes(d) or not _slots(d) or not _actors(d) or not CombatSave.valid(d) or not Effects.valid(d):
		return false
	if not PaintSave.valid(d) or not NodeActivation.valid(d) or not Restoration.valid(d):
		return false
	if not _base(d) or not _resources(d):
		return false
	if not Details.state(d):
		return false
	var space := PaintSpace.new()
	space.validate_retired_stands = true
	space.retired_side_geometry = PaintSave.has_retired_side_records(d)
	space.legacy_geometry = int(d.get("paint", {}).get("surface_geometry", 1)) == 1
	space.ensure_state(d, world_radius)
	return PaintSave.valid_geometry(d, space)


static func _color_score(d: Dictionary) -> bool:
	if not d.has("color_score") and not d.has("color_score_cells"):
		return true # Legacy v3 before scoring.
	if not Records.integer(d.get("color_score")) or not d.get("color_score_cells") is Dictionary:
		return false
	for key in d.color_score_cells:
		if not key is String or not is_same(d.color_score_cells[key], true):
			return false
		var parts: PackedStringArray = key.split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			return false
		if key != "%d,%d" % [int(parts[0]), int(parts[1])]:
			return false
	return d.color_score >= floori(float(d.color_score_cells.size()) / Score.CELLS_PER_POINT)


static func _containers(d: Dictionary) -> bool:
	for key in ["node", "pending_reward", "partner", "ground", "upgrades"]:
		if not d[key] is Dictionary:
			return false
	for key in ["slots", "nodes", "map_nodes", "enemies", "corpses", "ecology", "gardens",
		"waves", "effects", "restored", "fragments", "upgrade_choices", "starter_choices", "route_options"]:
		if not d[key] is Array:
			return false
	return true


static func _base(d: Dictionary) -> bool:
	if not d.ink is Array or d.ink.size() != 6:
		return false
	for value in d.ink:
		if (
			not (value is float or value is int)
			or not is_finite(float(value))
			or value < 0
			or value > float(d.get("ink_cap", 100))
		):
			return false
	if not d.player is Vector2 or not d.facing is Vector2:
		return false
	if str(d.phase) not in ["explore", "battle", "reward", "camp", "summary", "restoring"] or int(d.step) < 0:
		return false

	return true


static func _resources(d: Dictionary) -> bool:
	if not d.map_nodes is Array or d.map_nodes.size() != 7 or not d.fragments is Array:
		return false
	if not d.color_fragments is Array or d.color_fragments.size() != 6:
		return false
	for count in d.color_fragments:
		if not (count is int or count is float) or not is_finite(float(count)) or count < 0:
			return false
	for key in [
		"xp",
		"level",
		"xp_required",
		"pending_levels",
		"planet",
		"planet_clears",
		"ink_cap",
		"spawn_clock"
	]:
		if not (d[key] is int or d[key] is float) or not is_finite(float(d[key])) or d[key] < 0:
			return false
	if d.xp_required < 1 or d.level < 1 or d.planet < 1:
		return false
	return true


static func _nodes(d: Dictionary) -> bool:
	var map_ids = []
	for node in d.map_nodes:
		if not Records.node(node):
			return false
		if (
			not node is Dictionary
			or not node.get("pos") is Vector2
			or not node.has("id")
			or node.id in map_ids
		):
			return false
		for key in ["type", "cleared", "charge", "schemes", "reward_claimed"]:
			if not node.has(key):
				return false
		map_ids.append(node.id)
	if not Records.node(d.node) or not d.node.get("id", -1) in map_ids:
		return false
	for node in d.nodes:
		if not Records.node(node):
			return false
	return true


static func _slots(d: Dictionary) -> bool:
	if d.has("hero"):
		if not d.hero is Dictionary or d.hero.get("species", "") not in HERO_SPECIES:
			return false
		var cooldown = d.hero.get("attack_cooldown")
		if (
			not (cooldown is float or cooldown is int)
			or not is_finite(float(cooldown))
			or cooldown < 0
		):
			return false
		if not Records.integer(d.hero.get("id"), -1, -1) or not Records.integer(d.hero.get("stage"), 1, 1):
			return false
		if d.hero.has("color") and not Records.integer(d.hero.color, 0, 2):
			return false
	var ids = []
	var roster: Array = d.slots.duplicate()
	if not d.pending_reward.is_empty():
		roster.append(d.pending_reward)
	for slot in roster:
		if not slot is Dictionary or not Records.integer(slot.get("id"), 1, d.next_id):
			return false
		# v3 stage four is valid input and is normalized by SaveMigration before attaching the run.
		if (
			not slot is Dictionary
			or not C.SPECIES.has(slot.get("species", ""))
			or not Records.integer(slot.get("stage"), 1, 4)
			or not slot.get("used") is bool
			or int(slot.get("id", -1)) in ids
		):
			return false
		var cooldown = slot.get("attack_cooldown", 0.0)
		if not C.PetBehavior.valid_override(slot.get("behavior_override", {})):
			return false
		if not Details.actor(slot, true):
			return false
		if slot.has("ai") and not PetAI.valid(slot.ai):
			return false
		if (
			not (cooldown is float or cooldown is int)
			or not is_finite(float(cooldown))
			or cooldown < 0
		):
			return false
		ids.append(int(slot.id))
	return true


static func _actors(d: Dictionary) -> bool:
	var ids: Array = []
	for slot in d.slots:
		ids.append(int(slot.id))
	for enemy in d.enemies:
		if not Records.enemy(enemy, int(d.next_id)) or int(enemy.id) in ids:
			return false
		if not Details.actor(enemy, false):
			return false
		ids.append(int(enemy.id))
	return true
