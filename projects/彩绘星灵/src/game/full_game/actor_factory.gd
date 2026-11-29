extends RefCounted
## Complete instance records. No RNG, ID allocation, phase, rewards or attack execution here.
const C = preload("res://full_game/catalog.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const Balance = preload("res://full_game/enemy_balance.gd")
const Config = preload("res://full_game/enemy_config.gd")


static func enemy(id: int, request: Dictionary, player: Vector2) -> Dictionary:
	var dormant: bool = request.get("dormant", false)
	var result := {
		"id": id, "encounter": request.get("encounter", false), "archetype": request.archetype,
		"pos": request.pos, "hp": request.health, "max_hp": request.health,
		"colors": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "last_color": 0,
		"color_order": [0, 0, 0, 0, 0, 0], "bands": [], "hit_sequence": 0,
		"kind": int(request.get("kind", 0)), "boss": request.boss, "elite": request.elite,
		"dormant": dormant, "grace": 0.0 if dormant else Entry.EXIT_TIME, "entering": not dormant,
		"ai_state": "dormant" if dormant else "spawning", "recovery_left": 0.0,
		"facing": Vector2.UP, "combo": "", "turn": 0, "threat_id": -1,
		"clean": Balance.CLEAN_INITIAL_COOLDOWN if dormant else Balance.first_cleanup(id),
		"clean_warn": 0.0, "rethink": 0.0, "target": player,
		"mode": "沉睡中" if dormant else "追击", "attack": 0.0, "cooldown": 1.0,
		"attack_pos": player, "attack_from": request.pos, "dot": 0.0, "age": 0.0
	}
	if request.boss:
		result.boss_health_version = request.boss_health_version
	return result


static func starling(id: int, species: String, home: Vector2) -> Dictionary:
	return {"id": id, "species": species, "stage": 1, "used": false, "attack_cooldown": 0.0,
		"active_cooldown": C.AUTO_SKILL_INTERVAL, "facing": Vector2.UP,
		"behavior_override": {}, "attack_started": -100.0, "attack_delivery": "",
		"attack_direction": Vector2.UP,
		"ai": {"state": "follow", "pos": home, "target": -1, "think": 0.0}}


static func normalize_enemy(enemy: Dictionary) -> void:
	# Boundary-only compatibility for old instances. Existing clocks and behavior are retained.
	var kind := int(enemy.kind) % 3
	var archetype: String = "devourer" if enemy.boss else (Config.ELITES[kind] if enemy.elite else Config.NORMAL[kind])
	var defaults := enemy(int(enemy.id), {"archetype": enemy.get("archetype", archetype),
		"pos": enemy.pos, "health": enemy.max_hp, "boss": enemy.boss, "elite": enemy.elite,
		"kind": kind, "dormant": enemy.get("dormant", false), "boss_health_version": 1}, enemy.pos)
	# Old v3 records without entry metadata were already active, not newly spawned.
	defaults.grace = 0.0
	defaults.entering = false
	defaults.ai_state = "dormant" if enemy.get("dormant", false) else "approach"
	enemy.merge(defaults, false)
