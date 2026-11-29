extends RefCounted
## The run owns this enemy; rendering and queries never create or activate it.
const Config = preload("res://full_game/enemy_config.gd")


static func ensure(run: RefCounted) -> void:
	ensure_state(run.data, run.characters)


static func ensure_state(d: Dictionary, characters: RefCounted) -> void:
	if d.is_empty() or d.planet_won or d.phase == "summary":
		return
	for enemy in d.enemies:
		if enemy.boss:
			return
	# An older checkpoint can already have a pending encounter spawn.
	if d.waves.any(func(w): return w.boss) or (d.phase == "battle" and d.node.type == "boss"):
		return
	for node in d.map_nodes:
		if node.type != "boss" or node.cleared:
			continue
		var request := Config.spawn({"pos": node.pos, "boss": true, "elite": false,
			"archetype": d.boss_type, "dormant": true}, int(d.planet), d.boss_type)
		characters.create_enemy(request)
		return


static func awaken(run: RefCounted) -> bool:
	return awaken_state(run.data)


static func awaken_state(state: Dictionary) -> bool:
	for enemy in state.enemies:
		if enemy.boss and enemy.get("dormant", false):
			enemy.dormant = false
			enemy.encounter = true
			enemy.mode = "追击"
			enemy.ai_state = "approach"
			return true
	return false
