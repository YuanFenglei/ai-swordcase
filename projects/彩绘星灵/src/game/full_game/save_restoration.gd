extends RefCounted
## Settle legacy protected-area occupants on detached candidates, before publication.
const Characters = preload("res://full_game/character_system.gd")
const Paint = preload("res://full_game/paint_system.gd")
const Deaths = preload("res://full_game/death_system.gd")
const Protection = preload("res://full_game/paint_protection.gd")


static func prepare(payload: Dictionary, radius: float) -> void:
	for state in [payload.run, payload.get("checkpoint", {})]:
		if state.is_empty():
			continue
		state.player = Protection.battle_position(state, state.player, radius)
		if state.restored.is_empty():
			continue
		var actors := Characters.new()
		actors.bind(state)
		var pigment := Paint.new()
		pigment.attach(state, radius, actors)
		pigment.restore()
		var deaths := Deaths.new()
		deaths.bind(state, actors)
		for enemy in actors.enemies().duplicate():
			if Protection.restored(state, enemy.pos, radius):
				deaths.defeat_enemy(enemy, int(enemy.get("last_color", 0)), true)
