extends RefCounted
## Owns allocation and roster lifecycle. It never chooses rewards, progression costs or encounter phases.
const Factory = preload("res://full_game/actor_factory.gd")
const C = preload("res://full_game/catalog.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const Player = preload("res://full_game/player_actor.gd")
var player := Player.new()
var _state: Dictionary = {}
var _slot_indices: Dictionary = {}
var _enemy_indices: Dictionary = {}


func bind(state: Dictionary) -> void:
	_state = state
	_slot_indices.clear()
	_enemy_indices.clear()
	player.bind(state)


func allocate_id() -> int:
	_state.next_id = int(_state.next_id) + 1
	return int(_state.next_id)


func player_position() -> Vector2:
	return player.position()


func roster() -> Array:
	return _state.get("slots", [])


func enemies() -> Array:
	return _state.get("enemies", [])


func find_slot(id: int) -> Dictionary:
	return _find_indexed(roster(), _slot_indices, id)


func find_enemy(id: int) -> Dictionary:
	return _find_indexed(enemies(), _enemy_indices, id)


func find_enemy_in(id: int, actors: Array) -> Dictionary:
	if is_same(actors, enemies()):
		return find_enemy(id)
	var index := _position_of(actors, id)
	return actors[index] if index >= 0 else {}


func _position_of(actors: Array, id: int) -> int:
	for i in actors.size():
		if actors[i].get("id") == id:
			return i
	return -1


func _find_indexed(actors: Array, indices: Dictionary, id: int) -> Dictionary:
	var position := int(indices.get(id, -1))
	if position >= 0 and position < actors.size() and actors[position].get("id") == id:
		return actors[position]
	position = _position_of(actors, id)
	if position < 0:
		indices.erase(id)
		return {}
	# Retire stale hints on roster churn. Only current positions can satisfy a lookup.
	if indices.size() >= actors.size() and not indices.has(id):
		indices.clear()
	indices[id] = position
	return actors[position]


func create_enemy(request: Dictionary) -> Dictionary:
	var actor := Factory.enemy(allocate_id(), request, _state.player)
	_state.enemies.append(actor)
	return actor


func create_starling(species: String) -> Dictionary:
	var actor := Factory.starling(allocate_id(), species, _state.player)
	var facing: Vector2 = _state.get("facing", Vector2.UP)
	actor.facing = facing.normalized() if facing.length_squared() > 0.00001 else Vector2.UP
	actor.ai.pos = home(actor, _state.slots.size(), _state.slots.size() + 1)
	actor.rostered = false
	return actor


func home(slot: Dictionary, index: int = -1, count: int = -1, settings: Dictionary = {}) -> Vector2:
	if index < 0:
		index = maxi(0, _state.slots.find(slot))
	if count < 0:
		count = _state.slots.size()
	if settings.is_empty():
		settings = C.PetBehavior.effective(C.SPECIES[slot.species], slot)
	var angle := float(index) * TAU / maxi(1, count)
	return Vector2(_state.player) + Vector2.from_angle(angle) * float(settings.home_radius)


func adopt_roster() -> void:
	for slot in _state.get("slots", []):
		if not slot.get("rostered", false):
			# Formation placement belongs to admission, not to a rendering/target query.
			if not slot.has("ai") or (slot.ai.state == "follow" and int(slot.ai.target) == -1):
				slot.ai = {"state": "follow", "pos": home(slot), "target": -1, "think": 0.0}
			slot.rostered = true


func reset_positions() -> void:
	for slot in _state.get("slots", []):
		slot.ai = {"state": "follow", "pos": home(slot), "target": -1, "think": 0.0}
		slot.rostered = true
		slot.attack_started = -100.0
		slot.attack_delivery = ""
		slot.attack_cooldown = 0.0
	player.reset_position()


func configure_behavior(id: int, overrides: Dictionary) -> bool:
	var slot := find_slot(id)
	if slot.is_empty() or not C.PetBehavior.valid_override(overrides):
		return false
	slot.behavior_override = overrides.duplicate(true)
	slot.ai.target = -1
	slot.ai.think = 0.0
	return true


func select_starling(id: int) -> bool:
	if _state.is_empty() or _state.phase == "summary" or find_slot(id).is_empty():
		return false
	_state.selected_slot_id = id
	return true


func normalize_instances() -> void:
	# Legacy v3 IDs preserve creation order; use it as the documented migration fallback.
	var ordered: Array = _state.slots.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	for slot in ordered:
		_state.join_sequence = maxi(int(_state.get("join_sequence", 0)), int(slot.get("join_order", 0)))
	for slot in ordered:
		if not slot.has("join_order"):
			_stamp_admission(slot)
	for slot in _state.get("slots", []):
		var defaults := Factory.starling(int(slot.id), slot.species, home(slot))
		slot.merge(defaults, false)
		slot.rostered = true
	for enemy in _state.get("enemies", []):
		Factory.normalize_enemy(enemy)


func reorder(id: int, direction: int) -> bool:
	if direction not in [-1, 1]:
		return false
	var actor := find_slot(id)
	var index: int = _state.slots.find(actor)
	var destination := index + direction
	if actor.is_empty() or destination < 0 or destination >= _state.slots.size():
		return false
	_state.slots[index] = _state.slots[destination]
	_state.slots[destination] = actor
	return true


func apply_growth(id: int, stage: int, next_stage: int) -> bool:
	var actor := find_slot(id)
	if actor.is_empty() or int(actor.stage) != stage or next_stage != stage + 1 or next_stage > C.STAGE_POWER.size():
		return false
	actor.stage = next_stage
	# A nearly ready skill stays ready soon; only cap waits above the new full period.
	actor.active_cooldown = Attributes.pending_skill_time(actor)
	return true


func fuse(plan: Dictionary) -> Dictionary:
	var first := find_slot(int(plan.first_id))
	var second := find_slot(int(plan.second_id))
	if first.is_empty() or second.is_empty() or first == second:
		return {}
	var product := create_starling(plan.species)
	product.stage = plan.stage
	product.active_cooldown = Attributes.skill_interval(int(product.stage))
	product.used = plan.used
	_state.slots.erase(first)
	_state.slots.erase(second)
	_stamp_admission(product)
	_state.slots.append(product)
	if int(_state.get("selected_slot_id", 0)) in [int(first.id), int(second.id)]:
		_state.selected_slot_id = product.id
	adopt_roster()
	return product


func source_position(source: Dictionary) -> Vector2:
	if int(source.id) <= 0 or _state.slots.find(source) < 0:
		return player_position()
	return source.ai.pos if source.has("ai") else home(source)


func _stamp_admission(actor: Dictionary) -> void:
	_state.join_sequence = int(_state.get("join_sequence", 0)) + 1
	actor.join_order = _state.join_sequence


func join(actor: Dictionary) -> void:
	_stamp_admission(actor)
	_state.slots.append(actor)
	adopt_roster()


func replace_slot(id: int, actor: Dictionary) -> bool:
	var previous := find_slot(id)
	if previous.is_empty():
		return false
	_stamp_admission(actor)
	var position: int = _state.slots.find(previous)
	_state.slots[position] = actor
	if int(_state.get("selected_slot_id", 0)) == id:
		_state.selected_slot_id = actor.id
	adopt_roster()
	return true


func remove_enemy(enemy: Dictionary) -> bool:
	var position: int = _state.enemies.find(enemy)
	if position < 0:
		return false
	_state.enemies.remove_at(position)
	return true
