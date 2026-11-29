extends RefCounted
## Starling follow/approach/attack/return behavior. No world, level, reward or save access.
const C = preload("res://full_game/catalog.gd")
const Save = preload("res://full_game/combat_save.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const Queries = preload("res://full_game/target_queries.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
var _characters: Characters
var _targets: Queries
var _spatial: Spatial


func bind(characters: Characters, targets: Queries, spatial: Spatial) -> void:
	_characters = characters
	_targets = targets
	_spatial = spatial

const STATES := ["follow", "acquire", "approach", "attack", "return"]
const ARRIVE_DISTANCE := 0.12


static func config(slot: Dictionary) -> Dictionary:
	return C.PetBehavior.effective(C.SPECIES[slot.species], slot)


static func facing(slot: Dictionary) -> Vector2:
	var direction: Vector2 = slot.get("facing", Vector2.UP)
	return direction.normalized() if direction.length_squared() > 0.00001 else Vector2.UP


static func face(slot: Dictionary, direction: Vector2) -> Vector2:
	if direction.length_squared() > 0.00001:
		slot.facing = direction.normalized()
	return facing(slot)


static func valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	return (
		value.get("state", "") in STATES
		and Save.point(value.get("pos"))
		and Save.number(value.get("target"), -1, 9007199254740991)
		and floor(float(value.target)) == float(value.target)
		and Save.number(value.get("think"), 0, 2.0)
		and (not value.has("policy") or value.policy is String)
	)


## Callers inside one AI step pass the slot's effective settings; others let it be recomputed.
func keep_in_bounds(slot: Dictionary, settings: Dictionary = {}) -> void:
	var player: Vector2 = _characters.player_position()
	var offset: Vector2 = Vector2(slot.ai.pos) - player
	var radius: float = (config(slot) if settings.is_empty() else settings).move_radius
	if offset.length() <= radius:
		return
	var bounded := player + offset.limit_length(radius)
	# The hero moving/teleporting or a shrinking radius can invalidate the old position.
	# Restore the hard boundary. If the radial point is blocked, recall to the safe hero anchor.
	if not _spatial.line_clear(player, bounded) or _spatial.constrain_motion(player, bounded) != bounded:
		bounded = player
	slot.ai.pos = bounded
	slot.ai.target = -1
	slot.ai.think = 0.0


func move(slot: Dictionary, goal: Vector2, dt: float, settings: Dictionary = {}) -> void:
	var origin: Vector2 = slot.ai.pos
	if settings.is_empty():
		settings = config(slot)
	var player: Vector2 = _characters.player_position()
	goal = player + (goal - player).limit_length(settings.move_radius)
	var distance := origin.distance_to(goal)
	if distance <= 0.0001 or dt <= 0:
		return
	var step := minf(distance, float(settings.move_speed) * dt)
	var direction := origin.direction_to(goal)
	for angle in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0]:
		var next := origin + direction.rotated(angle) * step
		next = player + (next - player).limit_length(settings.move_radius)
		if next.distance_to(goal) >= distance or not _spatial.line_clear(origin, next):
			continue
		if _spatial.constrain_motion(origin, next) == next:
			slot.ai.pos = next
			face(slot, next - origin)
			return


func return_home(slot: Dictionary, dt: float, settings: Dictionary = {}) -> void:
	slot.ai.target = -1
	var home := _characters.home(slot, -1, -1, settings)
	move(slot, home, dt, settings)
	slot.ai.state = "follow" if Vector2(slot.ai.pos).distance_to(home) <= ARRIVE_DISTANCE else "return"


func tick(dt: float) -> void:
	_characters.adopt_roster()
	for slot in _characters.roster():
		step(slot, dt)


func step(slot: Dictionary, dt: float) -> void:
	# Effective settings and reach only change with stage, overrides or upgrades, never inside one step.
	var settings := config(slot)
	keep_in_bounds(slot, settings)
	var ai: Dictionary = slot.ai
	var policy: String = str(settings.targeting_template) + ":" + str(settings.tie_break)
	if ai.get("policy", "") != policy:
		ai.policy = policy
		ai.target = -1
		ai.think = 0.0
	ai.think = maxf(0.0, float(ai.think) - dt)
	if _spatial.player_sheltered() or not C.SPECIES[slot.species].attack.enabled:
		return_home(slot, dt, settings)
		return
	var reach: float = _targets.attack_range(slot)
	var target := _targets.locked(slot, settings, reach)
	var lost_range: bool = (
		not target.is_empty()
		and ai.state == "attack"
		and _targets.distance_to(slot, target) > reach
	)
	# Returning is a movement state, never a gate on acquiring another target.
	if ai.think <= 0 or target.is_empty() or lost_range:
		target = _targets.choose(slot, "chase", settings, reach)
		ai.target = -1 if target.is_empty() else int(target.id)
		ai.think = settings.think_interval
	if target.is_empty():
		return_home(slot, dt, settings)
		return
	var distance: float = _targets.distance_to(slot, target)
	if distance > reach:
		ai.state = "approach"
		var approach_distance := maxf(reach * 0.5, reach - 0.25)
		var goal: Vector2 = (
			target.pos + Vector2(target.pos).direction_to(ai.pos) * approach_distance
		)
		move(slot, goal, dt, settings)
		if _targets.distance_to(slot, target) > reach:
			return
	ai.state = "attack"
	face(slot, Vector2(target.pos) - Vector2(ai.pos))


func firing_target(slot: Dictionary) -> Dictionary:
	var settings := config(slot)
	keep_in_bounds(slot, settings)
	if not C.SPECIES[slot.species].attack.enabled:
		return {}
	# Re-evaluate on each new cast, even during pursuit/return. Released effects are untouched.
	var target := _targets.choose(slot, "attack", settings)
	if not target.is_empty():
		slot.ai.target = int(target.id)
		slot.ai.state = "attack"
		face(slot, Vector2(target.pos) - Vector2(slot.ai.pos))
	else:
		slot.ai.target = -1
	return target
