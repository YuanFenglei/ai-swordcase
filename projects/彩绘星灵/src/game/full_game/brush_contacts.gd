extends RefCounted
## The public arrays remain ordered and may be replaced or edited by synchronous callers.
const EMPTY_ROSTER: Array = []
var _roster: Array = EMPTY_ROSTER
var _hit_ids: Dictionary = {}


func enemies(current: Array) -> Array:
	if not _same_members(current):
		_roster = current.duplicate()
		_roster.make_read_only()
	return _roster


func _same_members(current: Array) -> bool:
	if current.size() != _roster.size():
		return false
	for index in current.size():
		if not is_same(current[index], _roster[index]):
			return false
	return true


func refresh_hits(effect: Dictionary) -> void:
	_hit_ids.clear()
	for id in effect.hits:
		_hit_ids[int(id)] = true


func has_hit(id: int) -> bool:
	return _hit_ids.has(id)


func emit_hit(notify: Signal, effect: Dictionary, enemy: Dictionary, direct_notify: Signal = Signal()) -> void:
	effect.hits.append(enemy.id)
	var damage: float = effect.instant
	if Vector2(effect.pos).distance_to(enemy.pos) <= 2.0:
		damage += effect.near_bonus
	if not direct_notify.is_null():
		direct_notify.emit(enemy, damage, int(effect.color), effect.pos, int(effect.source), Vector2(effect.direction))
	notify.emit(enemy, damage, int(effect.color), effect.pos)
	# A synchronous listener may change hits in-place or start another brush.
	refresh_hits(effect)


func clear() -> void:
	_roster = EMPTY_ROSTER
	_hit_ids.clear()
