extends RefCounted
## Death is one transaction: remove the live actor, record remains and grant one drop.
const Characters = preload("res://full_game/character_system.gd")
const Score = preload("res://full_game/color_score.gd")
const MAX_CORPSES := 10
const FADE_SECONDS := 2.0
signal changed
var data: Dictionary = {}
var characters: Characters


func bind(state: Dictionary, actors: Characters) -> void:
	data = state
	characters = actors


static func opacity(corpse: Dictionary, elapsed: float) -> float:
	return clampf(1.0 - (elapsed - float(corpse.get("died_at", elapsed))) / FADE_SECONDS, 0.0, 1.0)


func defeat_enemy(enemy: Dictionary, color: int, by_restoration := false) -> void:
	if not characters.remove_enemy(enemy):
		return
	if not enemy.has("color_order"):
		enemy.color_order = [0, 0, 0, 0, 0, 0]
	if not enemy.has("bands"):
		enemy.bands = []
	enemy.hp = 0.0
	var major = 0
	for i in 6:
		if float(enemy.colors[i]) > float(enemy.colors[major]) + 0.000001:
			major = i
	for i in 6:
		if (
			is_equal_approx(float(enemy.colors[i]), float(enemy.colors[major]))
			and int(enemy.color_order[i]) > int(enemy.color_order[major])
		):
			major = i
	data.corpses.append(
		{
			"id": enemy.id,
			"died_at": data.elapsed,
			"node": data.node.id,
			"archetype": enemy.get("archetype", "scraper"),
			"pos": enemy.pos,
			"colors": enemy.colors.duplicate(),
			"major": major,
			"last_color": color,
			"color_order": enemy.color_order.duplicate(),
			"bands": enemy.bands.duplicate(true),
			"boss": enemy.boss,
			"converted": false
		}
	)
	data.kills += 1
	if not by_restoration:
		Score.record_kill(data, enemy)
	var fragment_id := characters.allocate_id()
	data.fragments.append(
		{
			"id": fragment_id,
			"pos": enemy.pos,
			"color": major,
			"amount": 12 if enemy.boss else 2
		}
	)
	# Ambient remains cannot accumulate unbounded corpses during long exploration.
	while data.corpses.size() > MAX_CORPSES:
		data.corpses.pop_front()
	changed.emit()
