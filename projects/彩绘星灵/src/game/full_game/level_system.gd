extends RefCounted
## Owns node selection/activation and travel eligibility; emits requests instead of executing combat.
signal changed
signal message_changed(value: String)
signal planet_preparing
signal planet_prepared
signal checkpoint_cleared
signal region_restored
signal final_restoration_finished
signal fragments_arrived
signal enemy_defeated(enemy: Dictionary, color: int)
signal dirty_requested
const Restoration = preload("res://full_game/node_restoration.gd")
const Score = preload("res://full_game/color_score.gd")
const NodeActivation = preload("res://full_game/node_activation.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const NODE_INTERACTION_RANGE = NodeActivation.RANGE
const C = preload("res://full_game/catalog.gd")
const Scene = preload("res://full_game/planet_scene.gd")
const Seasons = preload("res://full_game/planet_seasons.gd")
const Config = preload("res://full_game/enemy_config.gd")
const ResidentBoss = preload("res://full_game/resident_boss.gd")
const Encounters = preload("res://full_game/encounter_system.gd")
const Region = preload("res://full_game/paint_protection.gd")
const SPECIES_POOL = ["fox", "bird", "ray", "squirrel", "turtle", "moth"]
var rng: RandomNumberGenerator
var encounters: Encounters
var message: String:
	set(value):
		message_changed.emit(value)
var _state: Dictionary = {}
var _characters: Characters
var _spatial: Spatial
var _portal := preload("res://full_game/planet_portal.gd").new()


func bind(state: Dictionary, characters: Characters, spatial: Spatial,
	random: RandomNumberGenerator, spawns: Encounters) -> void:
	_state = state
	_characters = characters
	_spatial = spatial
	rng = random
	encounters = spawns
	_portal.reset()


func initial_species() -> String:
	return C.STARTER_PET_SPECIES[rng.randi_range(0, C.STARTER_PET_SPECIES.size() - 1)]


func pet_choices() -> Array:
	var pool: Array = C.pet_candidates()
	var choices: Array = []
	while choices.size() < 3 and not pool.is_empty():
		choices.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return choices


func node_eligible() -> bool:
	if _state.is_empty() or _state.node.is_empty():
		return false
	return (_state.phase == "explore" and str(_state.panel).is_empty()
		and available_node(_state.node)
		and _characters.player_position().distance_to(_state.node.pos) <= NODE_INTERACTION_RANGE
		and _spatial.line_clear(_characters.player_position(), _state.node.pos))


func tick_activation(delta: float) -> void:
	if _state.is_empty() or _state.phase != "explore" or not str(_state.panel).is_empty():
		return
	var result := NodeActivation.tick(_state.map_nodes, _state.node, delta, node_eligible())
	if result.changed:
		dirty_requested.emit()
	if result.ready:
		activate_node(int(_state.node.id))


func available_node(node: Dictionary) -> bool:
	return NodeActivation.available(node, int(_state.planet_clears))


func node_activation_offer() -> Dictionary:
	var offer := {
		"available": false, "id": -1, "label": "靠近彩碑", "reason": "3米内停留2秒自动开启"
	}
	if _state.is_empty() or _state.node.is_empty():
		return offer
	offer.id = int(_state.node.id)
	if _state.phase != "explore" or not str(_state.panel).is_empty():
		offer.reason = "当前挑战或面板结束后再开启彩碑"
		return offer
	if not available_node(_state.node):
		offer.reason = "先完成三个彩碑" if not _state.node.cleared else "彩碑已完成"
		return offer
	var distance: float = _characters.player_position().distance_to(_state.node.pos)
	offer.nearby = distance <= NODE_INTERACTION_RANGE
	if distance > NODE_INTERACTION_RANGE:
		var shown := ceilf(distance * 10.0) / 10.0
		offer.label = "距彩碑 %.1f米\n3米内自动开启" % shown
		offer.reason = "距彩碑 %.1f米，3米内停留2秒自动开启，离开重置" % shown
		return offer
	if not _spatial.line_clear(_characters.player_position(), _state.node.pos):
		offer.label = "前方有遮挡"
		offer.reason = "绕过障碍，靠近彩碑开启挑战"
		return offer
	offer.available = NodeActivation.progress(_state.node) >= 1.0
	offer.label = "%.1f秒后自动开启" % (NodeActivation.DURATION * (1.0 - NodeActivation.progress(_state.node)))
	offer.reason = "开启守卫战，击败彩碑守卫后恢复区域并领取奖励"
	return offer


func activate_node(expected_id: int = -1) -> bool:
	var offer := node_activation_offer()
	if not offer.available or (expected_id != -1 and expected_id != int(offer.id)):
		return false
	begin_battle()
	return _state.phase == "battle"


func focus_node() -> void:
	if _state.phase != "explore":
		return
	var nearest = INF
	var chosen: Dictionary = {}
	for node in _state.map_nodes:
		if not available_node(node):
			continue
		var distance: float = _characters.player_position().distance_to(node.pos)
		if distance < nearest:
			chosen = node
			nearest = distance
	if not chosen.is_empty() and chosen.id != _state.node.id:
		_state.node = chosen
		_state.color = int(chosen.schemes[0].color)


func departure_offer() -> Dictionary:
	if _state.is_empty():
		return {}
	var fragments := 0
	var remaining := 0
	for drop in _state.fragments:
		fragments += int(drop.amount)
	for node in _state.map_nodes:
		if node.type == "normal" and not node.cleared:
			remaining += 1
	var reason := _departure_reason()
	return {
		"available": reason.is_empty(),
		"reason": reason,
		"planet": int(_state.planet),
		"fragments": fragments,
		"remaining_nodes": remaining,
		"unused_slot": false
	}


func _departure_reason() -> String:
	if not _state.planet_won:
		return "击败当前星球首领后才能出发"
	if _state.phase == "restoring":
		return "请先看完恢复颜色的演出"
	if (not _state.partner.is_empty() or not _state.pending_reward.is_empty()
		or not _state.get("reward_choices", []).is_empty()):
		return "请先领取或处理当前伙伴奖励"
	if not str(_state.panel).is_empty():
		return "请先结束当前面板"
	if _state.phase != "explore":
		return "探索时才能使用传送门"
	return ""


func refresh_portal() -> void:
	_portal.place(_state, _spatial)


func portal_snapshot() -> Dictionary:
	if _state.is_empty() or _state.phase in ["menu", "summary"]:
		return {}
	return _portal.snapshot(_departure_reason().is_empty(), _characters.player_position(), _spatial)


func tick_portal(delta: float) -> bool:
	if _portal.tick(delta, _departure_reason().is_empty(), _characters.player_position(), _spatial):
		return next_planet(int(_state.planet))
	return false


func prepare_planet(previous_season: String = "") -> void:
	_portal.reset()
	planet_preparing.emit()
	checkpoint_cleared.emit()
	_state.map_nodes = []
	_state.nodes = []
	_state.node = {}
	_state.planet_clears = 0
	_state.planet_won = false
	_state.slot_chosen = false
	_state.boss_reward_pending = false
	_state.erase("restoration")
	_state.phase = "explore"
	_state.panel = ""
	_state.player = Vector2.ZERO
	_characters.reset_positions()
	_state.enemies = []
	_state.hazards = []
	_state.corpses = []
	_state.waves = []
	_state.fragments = []
	_state.nav_node = -1
	_state.ecology = []
	_state.restored = []
	_state.ground = {}
	_state.color_score_cells = {}
	_state.effects = []
	_state.gardens = []
	_state.partner = {}
	_state.spawn_clock = 0.0
	_state.battle_time = 0.0
	_state.boss_type = Config.BOSSES[rng.randi_range(0, Config.BOSSES.size() - 1)]
	_state.planet_theme = Config.THEMES[_state.boss_type]
	_state.planet_season = Seasons.draw(int(_state.seed), int(_state.planet), previous_season)
	_state.map_nodes = Scene.nodes(int(_state.planet), rng, _spatial.radius)
	ResidentBoss.ensure_state(_state, _characters)
	_state.node = _state.map_nodes[0]
	_state.color = _state.node.schemes[0].color
	planet_prepared.emit()
	changed.emit()

func next_planet(expected_planet: int = -1) -> bool:
	if _state.is_empty() or (expected_planet != -1 and expected_planet != int(_state.planet)):
		return false
	if not _departure_reason().is_empty() or not _portal.ready(_characters.player_position(), _spatial):
		return false
	_state.planet += 1
	prepare_planet(_state.planet_season)
	for slot in _state.slots:
		slot.used = false
	message = "已抵达下一颗随机星球"
	changed.emit()
	return true

func begin_battle() -> void:
	if _state.phase != "explore" or not available_node(_state.node):
		return
	if not node_eligible() or NodeActivation.progress(_state.node) < 1.0:
		return
	if not _state.node.schemes.is_empty():
		_state.node.locked = _state.node.schemes[0].duplicate(true)
	if _state.node.locked.is_empty():
		return
	_state.node.reward_choices = pet_choices()
	_state.node.reward_species = _state.node.reward_choices[0]
	_state.phase = "battle"
	_state.cycle += 1
	for slot in _state.slots:
		slot.used = false
	var boss = _state.node.type == "boss"
	var awakened: bool = boss and ResidentBoss.awaken_state(_state)
	for i in (0 if awakened else 1) if boss else 6:
		var pos: Vector2 = _state.node.pos + Vector2.from_angle(rng.randf() * TAU) * 7.2
		var archetype: String = _state.boss_type if boss else Config.NORMAL[rng.randi_range(0, 2)]
		encounters.queue(
			archetype, pos, true, _state.battle_time + (0.0 if boss else float(i / 2) * 6.0)
		)
	message = "星球最终Boss苏醒！" if boss else "彩碑守卫来袭 · 周围仍持续出现敌人"
	changed.emit()

func complete_node() -> void:
	if _state.phase != "battle" or _state.node.cleared:
		return
	if Encounters.guards_remaining(_state) > 0:
		return
	_state.node.cleared = true
	_state.color_score += Score.STELE_POINTS
	_state.restored.append({"pos": _state.node.pos, "id": _state.node.id, "radius": Region.node_radius(_state.node)})
	restore_regions()
	convert_remains()
	_state.node.rest_pos = _state.node.pos
	_state.nodes.append(_state.node.duplicate(true))
	checkpoint_cleared.emit()
	_state.step += 1
	var fragment_id := _characters.allocate_id()
	_state.fragments.append(
		{
			"id": fragment_id,
			"pos": _state.node.pos,
			"color": int(_state.node.locked.color),
			"amount": 6
		}
	)
	if _state.node.type == "boss":
		_state.planet_won = true
		_state.boss_reward_pending = false
		message = "Boss已击败 · 正在还原星球颜色"
	else:
		_state.normal_clears += 1
		_state.planet_clears += 1
		# Preserve already-generated old v3 rewards instead of rerolling them on load.
		_state.reward_choices = _state.node.get("reward_choices", [_state.node.reward_species]).duplicate()
		_state.partner = {}
		message = "彩碑完成 · 正在还原区域颜色"
	_state.phase = "restoring"
	_state.panel = ""
	_state.restoration = {"node_id": int(_state.node.id), "elapsed": 0.0}
	changed.emit()


func tick_restoration(delta: float) -> void:
	if _state.is_empty() or _state.phase != "restoring":
		return
	_state.restoration.elapsed = minf(Restoration.DURATION, float(_state.restoration.elapsed) + delta)
	if _state.restoration.elapsed + 0.000001 >= Restoration.REVEAL_SECONDS and not _state.fragments.is_empty():
		fragments_arrived.emit()
	if float(_state.restoration.elapsed) + 0.000001 < Restoration.DURATION:
		dirty_requested.emit()
		return
	_state.erase("restoration")
	if _state.node.type == "boss":
		_state.phase = "explore"
		refresh_portal()
		message = "首领已击败 · 可继续收集；在传送门3米内停留2秒前往下一颗星球"
		final_restoration_finished.emit()
	else:
		_state.phase = "reward"
		_state.panel = "pet_reward"
		_state.decision_id = int(_state.get("decision_id", 0)) + 1
		message = "彩碑完成 · 选择一只伙伴，也可跳过本次奖励"
	changed.emit()

func ecology_position(original: Vector2) -> Vector2:
	return Scene.ecology_position(_state.node, original)

func ecology_legal(point: Vector2) -> bool:
	return Scene.ecology_legal(_state.node, point)

func restore_regions() -> void:
	# Paint removes protected pigment; level settles actors exactly once through death ownership.
	region_restored.emit()
	for enemy in _characters.enemies().duplicate():
		if Region.restored(_state, enemy.pos, _spatial.radius):
			enemy_defeated.emit(enemy, int(enemy.get("last_color", 0)))


func match_colors() -> void:
	var colors: Array[int] = []
	for slot in _state.slots:
		var color := int(C.SPECIES[slot.species].color)
		if color not in colors:
			colors.append(color)
	if colors.is_empty():
		return
	for node in _state.map_nodes:
		if node.cleared or node.get("paint_started", false) or not node.locked.is_empty():
			continue
		if int(node.schemes[0].color) in colors:
			continue
		var color: int = colors[int(node.id) % colors.size()]
		node.schemes = [{"color": color, "species": SPECIES_POOL[color], "label": C.COLOR_NAMES[color] + "色建筑"}]
		if int(node.id) == int(_state.node.id):
			_state.color = color


func record_paint(id: int) -> void:
	for node in _state.map_nodes:
		if int(node.id) == id:
			node.paint_started = true
			return


func record_coverage(id: int, value: float) -> void:
	for node in _state.map_nodes:
		if int(node.id) == id and not node.cleared and node.locked.is_empty():
			node.charge = value
			return


func convert_remains() -> void:
	for corpse in _state.corpses:
		if corpse.converted:
			continue
		var pos: Vector2 = ecology_position(corpse.pos)
		_state.ecology.append(
			{
				"id": corpse.id,
				"pos": pos,
				"color": corpse.major,
				"variant": (int(corpse.id) + int(_state.seed)) % 2,
				"node": _state.node.id,
				"boss": corpse.boss
			}
		)
		corpse.converted = true
	_state.corpses = []
