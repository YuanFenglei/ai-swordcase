extends RefCounted
## Enemy attack schedules and contacts; geometry is shared with the visible warnings.
signal player_hit
signal summon_requested(enemy: Dictionary)
const Attacks = preload("res://full_game/enemy_attacks.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const Paint = preload("res://full_game/paint_system.gd")
var data: Dictionary = {}
var characters: Characters
var spatial: Spatial
var paint: Paint


func bind(state: Dictionary, actors: Characters, geometry: Spatial, pigment: Paint) -> void:
	data = state
	characters = actors
	spatial = geometry
	paint = pigment


func next_kind(enemy: Dictionary) -> String:
	if not str(enemy.combo).is_empty():
		return enemy.combo
	match str(enemy.archetype):
		"scraper":
			return "fan"
		"charger", "crusher":
			return "dash"
		"hollow":
			return "shot"
		"shell":
			return "heavy_fan"
		"nest":
			return "stamp"
		"devourer":
			return "dash" if int(enemy.turn) % 2 == 0 else "stamp"
		"crown":
			return "fan" if int(enemy.turn) % 2 == 0 else "stamp"
		"erosion":
			return "stamp" if int(enemy.turn) % 2 == 0 else "gap_ring"
	return "fan"

func start_attack(enemy: Dictionary) -> bool:
	if Entry.locked(enemy) or not spatial.can_target_player(enemy.pos) or not spatial.enemy_on_screen(enemy.pos):
		return false
	if data.hazards.size() >= 3 or not spatial.enemy_attack_clear(enemy.pos, data.player):
		return false
	var kind := next_kind(enemy)
	var target: Vector2 = (
		enemy.pos
		if kind == "stamp" and enemy.archetype in ["devourer", "crusher"]
		else data.player
	)
	var attack := Attacks.create(kind, enemy.pos, target, enemy.boss)
	if kind == "dash":
		attack.target = clipped_endpoint(attack.origin, attack.target)
		if Vector2(attack.origin).distance_to(attack.target) < 0.5:
			return false
	var path := Attacks.escape_path(data.player, data.hazards, spatial.arena_escape_clear, attack)
	if path.is_empty() or not preserves_escapes(attack):
		return false
	attack.id = characters.allocate_id()
	attack.owner = enemy.id
	attack.escape = path
	data.hazards.append(attack)
	enemy.last_attack_kind = kind
	enemy.threat_id = attack.id
	enemy.ai_state = "attack"
	enemy.facing = attack.direction
	enemy.attack = attack.delay
	enemy.attack_pos = attack.target
	enemy.attack_from = attack.origin
	var following := not str(enemy.combo).is_empty()
	enemy.combo = ""
	if not following:
		enemy.turn += 1
		if enemy.archetype == "crusher" or (enemy.boss and enemy.hp <= enemy.max_hp * 0.5):
			if kind in ["dash", "fan"]:
				enemy.combo = "stamp"
			elif enemy.archetype == "erosion" and kind == "stamp":
				enemy.combo = "gap_ring"
	return true

func preserves_escapes(attack: Dictionary) -> bool:
	for existing in data.hazards:
		var path: Array = existing.get("escape", [])
		var first := int(ceil(float(existing.age) / 0.1))
		for i in range(first, path.size()):
			var time := maxf(0, float(i) * 0.1 - float(existing.age))
			if Attacks.touches(attack, path[i], maxf(0, time - 0.1), time):
				return false
	return true

func clipped_endpoint(origin: Vector2, end: Vector2) -> Vector2:
	var previous := origin
	var steps := maxi(1, int(ceil(origin.distance_to(end) / 0.2)))
	for i in range(1, steps + 1):
		var point := origin.lerp(end, float(i) / steps)
		if not spatial.enemy_attack_clear(previous, point) or spatial.constrain_enemy_motion(previous, point) != point:
			break
		previous = point
	return previous

func tick_hazards(dt: float) -> void:
	for attack in data.hazards.duplicate():
		var enemy := characters.find_enemy(int(attack.owner))
		if enemy.is_empty() and (attack.kind != "shot" or attack.age < attack.delay):
			data.hazards.erase(attack)
			continue
		var previous: float = attack.age
		attack.age += dt
		if not enemy.is_empty():
			enemy.attack = maxf(0, float(attack.delay) - float(attack.age))
		if attack.kind == "dash" and not enemy.is_empty():
			var next := Vector2(attack.origin).lerp(attack.target, Attacks.extent(attack, attack.age))
			var safe: Vector2 = spatial.constrain_enemy_motion(enemy.pos, next)
			if safe != next:
				attack.cancelled = true
				attack.age = attack.delay + attack.duration
			enemy.pos = safe
		if attack.kind == "shot" and attack.age >= attack.delay:
			var a := Attacks.projectile_position(attack, previous)
			var b := Attacks.projectile_position(attack, attack.age)
			if not spatial.enemy_attack_clear(a, b):
				attack.age = attack.delay + attack.duration + 1.0
				attack.cancelled = true
		if (
			not attack.get("cancelled", false)
			and not attack.hit
			and Attacks.touches(attack, data.player, previous, attack.age)
			and spatial.enemy_attack_clear(attack.origin, data.player)
		):
			attack.hit = true
			player_hit.emit()
			if data.phase == "summary":
				return
		if not attack.resolved and attack.age >= attack.delay:
			attack.resolved = true
			# Keep the existing provisional temporary-ground cleanup, never body paint.
			if attack.kind != "shot":
				Paint.State.clear_ground(paint, attack.target, 1.8)
		if attack.age >= attack.delay + attack.duration:
			data.hazards.erase(attack)
			if attack.kind != "shot":
				data.effects.append(
					{
						"kind": "enemy_trace",
						"pos": attack.target,
						"trace": attack.duplicate(true),
						"life": 0.45,
						"color": 0
					}
				)
			if not enemy.is_empty():
				enemy.ai_state = "recover"
				enemy.recovery_left = attack.recover
				enemy.attack = 0.0
				if enemy.archetype == "nest" and int(enemy.turn) % 2 == 0:
					summon_requested.emit(enemy)
