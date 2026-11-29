extends RefCounted
## Encounter scheduling owns the shared population budget and queued entrances.
const Entry = preload("res://full_game/enemy_entry.gd")
const Config = preload("res://full_game/enemy_config.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const BUDGET := 60
const ENCOUNTER_RESERVE := 6
const NORMAL = Config.NORMAL
const ELITES = Config.ELITES
const BOSSES = Config.BOSSES
var data: Dictionary = {}
var characters: Characters
var spatial: Spatial
var rng: RandomNumberGenerator
signal changed


func bind(state: Dictionary, actors: Characters, geometry: Spatial, random: RandomNumberGenerator) -> void:
	data = state
	characters = actors
	spatial = geometry
	rng = random


static func cost(archetype: String) -> int:
	return 6 if archetype in BOSSES else (3 if archetype in ELITES else 1)

static func occupied(data: Dictionary) -> int:
	var total := 0
	for item in data.enemies:
		total += cost(str(item.get("archetype", "scraper")))
	for wave in data.waves:
		if not wave.spawned:
			total += cost(str(wave.get("archetype", "scraper")))
	return total

func queue(
	archetype: String, point: Vector2, encounter: bool = false, time: float = -1
) -> bool:
	var ceiling := BUDGET if encounter else BUDGET - ENCOUNTER_RESERVE
	if occupied(data) + cost(archetype) > ceiling:
		return false
	var legal: Variant = spatial.enemy_spawn(point)
	if legal == null:
		return false
	point = legal
	data.waves.append(
		{
			"time": data.battle_time if time < 0 else time,
			"warn": 0.8,
			"pos": point,
			"kind": maxi(0, NORMAL.find(archetype)),
			"archetype": archetype,
			"spawned": false,
			"boss": archetype in BOSSES,
			"elite": archetype in ELITES,
			"encounter": encounter
		}
	)
	return true

func tick_ambient(dt: float) -> void:
	data.spawn_clock -= dt
	if data.spawn_clock > 0:
		return
	data.spawn_clock = 4.0
	var amount = 1 + int(data.elapsed / 60.0)
	# Keep a bounded live population; spawn batch size still grows with elapsed time.
	var boss_fight: bool = data.phase == "battle" and data.node.type == "boss"
	for i in mini(amount, BUDGET):
		var pos := ambient_position()
		var archetype: String = NORMAL[rng.randi_range(0, 2)]
		if not boss_fight and data.elapsed >= 60 and rng.randf() < 0.18:
			archetype = ELITES[rng.randi_range(0, 2)]
		if not queue(archetype, pos):
			break
	changed.emit()

func ambient_position() -> Vector2:
	var direction := Vector2.from_angle(rng.randf() * TAU)
	# Prefer nearby pressure while allowing ambient entrances across the outer region.
	var distance := lerpf(8.0, spatial.radius * Spatial.SPAWN_ARC, pow(rng.randf(), 3.0))
	var frame := Spatial.Coordinates.frame(data.player, spatial.radius)
	var normal := frame.basis * Spatial.Coordinates.normal(direction * distance, spatial.radius)
	return Spatial.Coordinates.planar_near(normal, spatial.radius, data.player)


static func guards_remaining(state: Dictionary) -> int:
	var count := 0
	for enemy in state.enemies:
		if enemy.get("encounter", false):
			count += 1
	for wave in state.waves:
		if not wave.spawned and wave.get("encounter", false):
			count += 1
	return count

func _wave_in_region(wave: Dictionary) -> bool:
	if spatial.in_spawn_region(wave.pos):
		return true
	wave.warn = Entry.OPEN_TIME
	if not wave.get("encounter", false):
		wave.pos = ambient_position()
	return false

func _escape_blocked(point: Vector2) -> bool:
	if not spatial.escape_walk_clear(point, point):
		return true
	for hazard in data.hazards:
		for waypoint in hazard.get("escape", []):
			if point.distance_to(waypoint) < 1.2:
				return true
	return false


func tick_waves(dt: float) -> void:
	var remove_spawned := false
	for wave in data.waves:
		if wave.spawned:
			remove_spawned = true
			continue
		if data.battle_time < wave.time:
			continue
		if not _wave_in_region(wave):
			continue
		var legal: Variant = spatial.enemy_spawn(wave.pos)
		if legal == null:
			wave.warn = 0.8
			continue
		if legal != wave.pos:
			wave.pos = legal
			wave.warn = 0.8
			continue
		if wave.warn > 0:
			wave.warn = maxf(0, wave.warn - dt)
			continue
		if (
			wave.boss
			and (
				data.enemies.any(func(e): return e.elite) or data.waves.any(func(w): return w.elite)
			)
		):
			continue
		if _escape_blocked(wave.pos):
			wave.warn = 0.8
			continue
		# A player standing on an entrance receives a fresh warning at a safe point.
		if wave.pos.distance_to(data.player) < 3.0:
			wave.pos = data.player + Vector2.from_angle(rng.randf() * TAU) * 6.0
			wave.warn = 0.8
			continue
		var request := Config.spawn(wave, int(data.planet), data.boss_type)
		characters.create_enemy(request)
		wave.spawned = true
		remove_spawned = true
	if remove_spawned:
		data.waves = data.waves.filter(func(w): return not w.spawned)


func summon(enemy: Dictionary) -> void:
	if Entry.locked(enemy):
		return
	for i in 2:
		var point: Vector2 = enemy.pos + Vector2.from_angle(float(i) * PI) * 2.0
		queue(NORMAL[rng.randi_range(0, 2)], point)
