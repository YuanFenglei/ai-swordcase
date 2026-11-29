extends RefCounted
## Enemy behavior chooses movement/cleaning/attack transitions; no spawning, rewards or world access.
const Config = preload("res://full_game/enemy_config.gd")
const Factory = preload("res://full_game/actor_factory.gd")
const Attacks = preload("res://full_game/enemy_attacks.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const Balance = preload("res://full_game/enemy_balance.gd")
const HeroInk = preload("res://full_game/hero_ink.gd")
const BUDGET := 60
const ENCOUNTER_RESERVE := 6
const NORMAL = Config.NORMAL
const ELITES = Config.ELITES
const BOSSES = Config.BOSSES
const THEMES = Config.THEMES
const NAMES = Config.NAMES
const STEERING_ANGLES := [0.0, PI / 4, PI / 2, PI * 0.75, -PI / 4, -PI / 2, -PI * 0.75]

const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const Paint = preload("res://full_game/paint_system.gd")
const Execution = preload("res://full_game/enemy_combat.gd")
const Routes = preload("res://full_game/enemy_region_routes.gd")
var routes := Routes.new()
var data: Dictionary = {}
var characters: Characters
var spatial: Spatial
var paint: Paint
var execution: Execution


func bind(state: Dictionary, actors: Characters, geometry: Spatial, pigment: Paint, attacks: Execution) -> void:
	data = state
	characters = actors
	spatial = geometry
	paint = pigment
	execution = attacks


static func initialize(enemy: Dictionary) -> void:
	if Entry.locked(enemy):
		return
	if not enemy.has("archetype"):
		enemy.archetype = (
			"devourer" if enemy.boss else (ELITES[int(enemy.kind) % 3] if enemy.elite else NORMAL[int(enemy.kind) % 3])
		)
	Factory.normalize_enemy(enemy)
	if enemy.ai_state == "spawning":
		enemy.ai_state = "approach"

func tick(dt: float) -> void:
	execution.tick_hazards(dt)
	if data.phase == "summary":
		return
	for enemy in data.enemies.duplicate():
		if enemy.get("dormant", false):
			continue
		if Entry.locked(enemy):
			enemy.grace = maxf(0, float(enemy.grace) - dt)
			if not Entry.locked(enemy):
				enemy.ai_state = "approach"
			continue
		if enemy.ai_state == "spawning":
			enemy.ai_state = "approach"
		enemy.age += dt
		if enemy.ai_state == "attack":
			continue
		if enemy.ai_state == "recover":
			enemy.recovery_left -= dt
			if enemy.recovery_left > 0:
				continue
			enemy.ai_state = "approach"
			enemy.cooldown = 0.0 if not str(enemy.combo).is_empty() else 1.2
		if tick_clean(enemy, dt):
			continue
		enemy.cooldown = maxf(0, float(enemy.cooldown) - dt)
		var distance: float = Vector2(enemy.pos).distance_to(data.player)
		var reach := (
			2.1 if enemy.archetype == "scraper" else (3.3 if enemy.archetype == "shell" else 8.0)
		)
		if (
			distance <= reach and spatial.can_target_player(enemy.pos)
			and enemy.cooldown <= 0
			and spatial.enemy_on_screen(enemy.pos)
			and spatial.enemy_attack_clear(enemy.pos, data.player)
		):
			if execution.start_attack(enemy):
				continue
			# Failed safety checks wait in place, instead of closing the tested escape.
			enemy.cooldown = 0.5
		else:
			move_enemy(enemy, dt)

func tick_clean(enemy: Dictionary, dt: float) -> bool:
	# C4 remains provisional: retain periodic cleanup of temporary ground only.
	enemy.clean -= dt
	if enemy.clean_warn > 0:
		enemy.clean_warn = maxf(0, float(enemy.clean_warn) - dt)
		if enemy.clean_warn <= 0:
			Paint.State.clear_ground(paint, enemy.pos, 1.8)
			enemy.clean = Balance.CLEAN_COOLDOWN
		return true
	if enemy.clean <= 0:
		enemy.clean_warn = Balance.CLEAN_WARNING
		return true
	return false

func move_enemy(enemy: Dictionary, dt: float) -> void:
	var target: Vector2 = data.player
	var speed := (1.4 if enemy.boss else 1.8) * HeroInk.speed_factor(enemy)
	var ring := -1 if data.phase == "battle" else Spatial.Protection.region_at(data, target, spatial.radius)
	if ring >= 0 or not Spatial.Protection.enemy_path(data, enemy.pos, target, spatial.radius):
		routes.prepare(data.restored, spatial.surfaces)
		target = routes.next_step(enemy.pos, target, ring, enemy.id, spatial.radius, speed * dt)
		_steer(enemy, target - Vector2(enemy.pos))
		return
	if paint.has_ground_paint():
		var distance: float = Vector2(enemy.pos).distance_to(target)
		for i in range(1, int(ceil(distance / 0.5)) + 1):
			var point := Vector2(enemy.pos).move_toward(target, float(i) * 0.5)
			if not sample(point).is_empty():
				target = point
				break
	var direction: Vector2 = Vector2(enemy.pos).direction_to(target)
	_steer(enemy, direction * dt * speed)


func _steer(enemy: Dictionary, step: Vector2) -> void:
	if step.is_zero_approx():
		return
	var side := 1.0 if int(enemy.id) % 2 == 0 else -1.0
	for turn in STEERING_ANGLES:
		var next := Vector2(enemy.pos) + step.rotated(turn * side)
		if not spatial.line_clear(enemy.pos, next) or spatial.constrain_enemy_motion(enemy.pos, next) != next:
			continue
		if reserved_for_escape(next):
			return
		enemy.facing = Vector2(enemy.pos).direction_to(next)
		enemy.pos = next
		return


func reserved_for_escape(next: Vector2) -> bool:
	# During warnings, keep the certified walking corridor free of approaching mobs.
	for hazard in data.hazards:
		for point in hazard.get("escape", []):
			if next.distance_to(point) < 1.0:
				return true
	return false

func sample(point: Vector2) -> Dictionary:
	return paint.sample(point)
