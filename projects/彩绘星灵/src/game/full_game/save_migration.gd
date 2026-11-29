extends RefCounted
## Mutates detached, validated v3 candidates only. Never touches active systems or RNG.
const Characters = preload("res://full_game/character_system.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const C = preload("res://full_game/catalog.gd")
const EnemyConfig = preload("res://full_game/enemy_config.gd")
const ResidentBoss = preload("res://full_game/resident_boss.gd")
const PaintState = preload("res://full_game/paint_state.gd")
const Score = preload("res://full_game/color_score.gd")
const PaintSave = preload("res://full_game/paint_save.gd")
const Progression = preload("res://full_game/progression_system.gd")
const Level = preload("res://full_game/level_system.gd")
const Deaths = preload("res://full_game/death_system.gd")
const Stamps = preload("res://full_game/paint_stamps.gd")
const HeroInk = preload("res://full_game/hero_ink.gd")
const SPECIES_POOL := ["fox", "bird", "ray", "squirrel", "turtle", "moth"]


static func prepare(payload: Dictionary, radius: float = 50.0) -> void:
	for state in [payload.run, payload.get("checkpoint", {})]:
		if not state.is_empty():
			_normalize(state, payload.profile)
			Score.migrate(state, radius)


static func _normalize(state: Dictionary, profile: Dictionary) -> void:
	# Keep the v3 compatibility container empty; never revive retired garden effects.
	state.gardens = []
	PaintState.migrate(state)
	PaintSave.normalize(state)
	state.firing = state.phase != "summary"
	retired_player_paint(state)
	EnemyConfig.Balance.migrate_boss_health(state)
	state.next_id = int(state.next_id)
	state.decision_id = int(state.get("decision_id", 0))
	state.reward_choices = state.get("reward_choices", [])
	state.fragment_received = state.get("fragment_received", [0, 0, 0, 0, 0, 0])
	# Retained v3 scalar only; zero marks an unlimited roster, never an admission gate.
	state.capacity = 0
	for node in state.map_nodes:
		if int(node.id) == int(state.node.id):
			state.node = node
	state.hazards = state.get("hazards", [])
	state.boss_type = state.get("boss_type", EnemyConfig.BOSSES[(int(state.planet) - 1) % 3])
	state.planet_theme = state.get("planet_theme", EnemyConfig.THEMES[state.boss_type])
	state.planet_season = state.get("planet_season", Level.Seasons.SPRING)
	var characters := Characters.new()
	characters.bind(state)
	_retire_starter(state, profile, characters)
	state.starter_choices = []
	if not state.has("hero"):
		_legacy_hero(state)
	HeroInk.sync_selected_color(state)
	_normalize_starling_rules(state)
	characters.normalize_instances()
	for effect in state.effects:
		effect.kind = effect.get("kind", "brush")
	state.player_state = state.get("player_state", "hurt" if state.invulnerable > 0 else "idle")
	normalize_selection(state)
	ResidentBoss.ensure_state(state, characters)


static func _normalize_starling_rules(state: Dictionary) -> void:
	while state.corpses.size() > Deaths.MAX_CORPSES:
		state.corpses.pop_front()
	for corpse in state.corpses:
		if not corpse.has("died_at"):
			corpse.died_at = state.elapsed
	var roster: Array = state.slots.duplicate()
	if not state.pending_reward.is_empty():
		roster.append(state.pending_reward)
	for slot in roster:
		if int(slot.stage) > C.STAGE_POWER.size():
			slot.stage = C.STAGE_POWER.size()
			if int(slot.get("growth_from", 0)) >= int(slot.stage):
				slot.erase("growth_from")
				slot.erase("growth_started")
		slot.active_cooldown = Attributes.pending_skill_time(slot)
		var facing: Vector2 = slot.get("facing", slot.get("attack_direction", state.facing))
		slot.facing = facing.normalized() if facing.length_squared() > 0.00001 else Vector2.UP
		slot.get("behavior_override", {}).erase("attack_range_multiplier")
	var previous_choices: int = state.upgrade_choices.size()
	state.upgrade_choices = state.upgrade_choices.filter(
		func(choice: Dictionary) -> bool: return choice.id not in Progression.C.RETIRED_UPGRADES)
	if previous_choices != state.upgrade_choices.size():
		state.decision_id += 1
	if state.panel == "upgrades" and state.upgrade_choices.is_empty():
		state.panel = ""
		state.pending_levels += 1
	if state.panel == "active":
		state.panel = ""


static func _retire_starter(state: Dictionary, profile: Dictionary, characters: Characters) -> void:
	if state.panel != "starter" or not state.slots.is_empty():
		return
	# Work on the detached candidate and its saved stream, never the active world's RNG.
	var random := RandomNumberGenerator.new()
	random.seed = int(state.get("rng_seed", state.seed))
	random.state = int(state.rng)
	var progression := Progression.new()
	progression.bind(state, profile, characters, random)
	var level := Level.new()
	level.bind(state, characters, null, random, null)
	progression.initial_partner(level.initial_species())
	level.match_colors()
	state.rng = str(random.state)


static func _legacy_hero(state: Dictionary) -> void:
	var species: String = state.slots[0].species if not state.slots.is_empty() else "fox"
	state.hero = {"id": -1, "species": species if species in SPECIES_POOL else "squirrel",
		"stage": 1, "attack_cooldown": 0.0}
	if state.panel == "starter" or state.get("upgrade_origin", "") == "boss":
		state.panel = ""
		state.upgrade_choices = []
	state.starter_choices = []
	state.boss_reward_pending = false


static func normalize_selection(state: Dictionary) -> void:
	if state.is_empty():
		return
	var selected := int(state.get("selected_slot_id", 0))
	for slot in state.slots:
		if int(slot.id) == selected:
			return
	state.selected_slot_id = 0 if state.slots.is_empty() else int(state.slots[0].id)


static func retired_player_paint(state: Dictionary) -> void:
	var stamps: Dictionary = state.get("paint", {}).get("stamps", {})
	state.effects = state.get("effects", []).filter(
		func(effect: Dictionary) -> bool:
			if effect.get("kind", "brush") != "brush" or int(effect.get("source", 0)) > 0:
				return true
			return int(effect.get("source", 0)) == HeroInk.HERO_SOURCE_ID and effect.has("spray"))
	for key in state.get("ground", {}).keys():
		var tile: Dictionary = state.ground[key]
		if int(tile.get("source", 0)) <= 0:
			var stamp_id: String = str(tile.get("stamp_id", ""))
			if int(tile.get("source", 0)) == HeroInk.HERO_SOURCE_ID and stamps.has(stamp_id) and stamps[stamp_id].has("spray"):
				continue
			Stamps.remove_cell(state, tile)
			state.ground.erase(key)
