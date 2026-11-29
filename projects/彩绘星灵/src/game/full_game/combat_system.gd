extends RefCounted
## Starling attack commands, damage and active abilities. No file IO, level flow or reward creation.
signal changed
signal message_changed(value: String)
signal player_damaged
signal ended(reason: String)
signal enemy_defeated(enemy: Dictionary, color: int)
signal color_ultimate_cast(payload: Dictionary)
signal color_reaction_triggered(payload: Dictionary)
const ColorUltimates = preload("res://full_game/color_ultimate_system.gd")
const HeroInk = preload("res://full_game/hero_ink.gd")
const C = preload("res://full_game/catalog.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const EnemyConfig = preload("res://full_game/enemy_config.gd")
const Entry = preload("res://full_game/enemy_entry.gd")
const PetAI = preload("res://full_game/pet_ai.gd")
const Characters = preload("res://full_game/character_system.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const PaintSystem = preload("res://full_game/paint_system.gd")
const Brushes = preload("res://full_game/brush_system.gd")
const Queries = preload("res://full_game/target_queries.gd")
var data: Dictionary = {}
var characters: Characters
var spatial: Spatial
var paint_system: PaintSystem
var brushes: Brushes
var pet_ai: PetAI
var targets: Queries
var message: String:
	set(value):
		message_changed.emit(value)


func bind(state: Dictionary, actors: Characters, geometry: Spatial, pigment: PaintSystem,
	brush: Brushes, behavior: PetAI, queries: Queries) -> void:
	data = state
	characters = actors
	spatial = geometry
	paint_system = pigment
	brushes = brush
	pet_ai = behavior
	targets = queries


func release_brush(source: Dictionary, direction: Vector2, target_position: Variant = null) -> void:
	if int(source.id) <= 0 or spatial.player_sheltered():
		return
	var info: Dictionary = C.SPECIES[source.species]
	var values := Attributes.ordinary(source, data.upgrades)
	var origin := characters.source_position(source)
	var mods: Dictionary = values.mods
	direction = PetAI.face(source, direction)
	mods.target_distance = values.range
	if target_position is Vector2:
		mods.target_distance = minf(C.ATTACK_RANGE, origin.distance_to(target_position))
	_select_spray(info, mods)
	brushes.paint(info.brush, origin, direction, int(info.color), values.damage, values.dot,
		values.life, int(source.id), false, mods)
	source.attack_started = data.elapsed
	source.attack_delivery = "brush"
	source.attack_direction = direction
	source.attack_cooldown = values.interval

func _select_spray(info: Dictionary, mods: Dictionary) -> void:
	var kind := ["fan", "sweep", "stream", "lob"].find(info.attack.get("spray", ""))
	if kind >= 0:
		mods.spray_kind = kind


func pet_target(slot: Dictionary) -> Dictionary:
	if int(slot.id) > 0:
		var query_slot: Dictionary = slot.duplicate(true)
		if not query_slot.has("ai"):
			query_slot.ai = {"pos": characters.home(slot), "target": -1}
		return targets.choose(query_slot, "attack")
	return {}

func attack_source(source: Dictionary) -> void:
	if int(source.id) <= 0 or float(source.get("attack_cooldown", 0)) > 0 or spatial.player_sheltered():
		return
	var target := pet_ai.firing_target(source)
	var origin := characters.source_position(source)
	var direction := PetAI.facing(source)
	var position := origin + direction * C.ATTACK_RANGE
	if not target.is_empty():
		position = target.pos
		direction = PetAI.face(source, Vector2(position) - origin)
	data.round += 1
	release_brush(source, direction, position)

func hero_target() -> Dictionary:
	var origin := characters.player_position()
	var best: Dictionary = {}
	var best_distance := INF
	for enemy in characters.enemies():
		if float(enemy.hp) <= 0.0 or PaintSystem.Protection.immune(enemy):
			continue
		var point: Vector2 = enemy.pos
		var distance := origin.distance_to(point)
		if distance > HeroInk.HERO_RANGE + 0.00001:
			continue
		if not spatial.visible(point) or not spatial.line_clear(origin, point):
			continue
		if distance < best_distance - 0.00001 or (
			absf(distance - best_distance) <= 0.00001
			and (best.is_empty() or int(enemy.id) < int(best.id))
		):
			best_distance = distance
			best = enemy
	return best


func hero_attack() -> bool:
	if data.is_empty() or not data.has("hero") or spatial.player_sheltered():
		return false
	if data.phase not in ["explore", "battle"] or not str(data.panel).is_empty():
		return false
	if float(data.hero.get("attack_cooldown", 0.0)) > 0.0:
		return false
	var color := HeroInk.sync_selected_color(data)
	if color not in HeroInk.PALETTE_COLORS:
		return false
	var origin := characters.player_position()
	var facing: Vector2 = data.get("facing", Vector2.UP)
	var direction := facing.normalized() if facing.length_squared() > 0.00001 else Vector2.UP
	var target_distance := HeroInk.HERO_RANGE
	var target := hero_target()
	if not target.is_empty():
		var delta := Vector2(target.pos) - origin
		if delta.length_squared() > 0.00001:
			direction = delta.normalized()
		target_distance = minf(HeroInk.HERO_RANGE, delta.length())
	data.round += 1
	brushes.paint("bucket", origin, direction, color, HeroInk.HERO_DAMAGE, HeroInk.HERO_DOT,
		0.0, HeroInk.HERO_SOURCE_ID, false, {
			"spray_kind": 0,
			"hero_spray": true,
			"spray_length": HeroInk.HERO_RANGE,
			"spray_w0": HeroInk.HERO_BASE_WIDTH,
			"spray_width": HeroInk.HERO_END_WIDTH,
			"spray_duration": HeroInk.HERO_DURATION,
			"target_distance": target_distance,
		})
	data.hero.attack_cooldown = HeroInk.HERO_COOLDOWN
	return true


func pet_attacks() -> void:
	if spatial.player_sheltered():
		return
	if data.phase not in ["explore", "battle"] or not str(data.panel).is_empty():
		return
	characters.adopt_roster()
	for slot in data.slots:
		if C.SPECIES[slot.species].attack.enabled:
			attack_source(slot)
			if float(slot.active_cooldown) <= 0.0:
				_automatic_skill(slot)
	ColorUltimates.release_ready(data, characters, spatial, damage_enemy, color_ultimate_cast)


func tick_timers(dt: float) -> void:
	if data.phase not in ["explore", "battle"] or not str(data.panel).is_empty():
		return
	data.cooldown = maxf(0, data.cooldown - dt)
	data.hero.attack_cooldown = maxf(0, float(data.hero.attack_cooldown) - dt)
	for slot in data.slots:
		slot.attack_cooldown = maxf(0, float(slot.get("attack_cooldown", 0)) - dt)
		var remaining := float(slot.get("active_cooldown", Attributes.skill_interval(int(slot.stage)))) - dt
		slot.active_cooldown = 0.0 if remaining <= 0.000001 else remaining
	HeroInk.tick_enemies(data, dt)
	ColorUltimates.tick(data, dt, spatial, damage_enemy)

func damage_player() -> void:
	if data.is_empty() or spatial.player_sheltered() or not characters.player.receive_hit():
		return
	player_damaged.emit()
	if data.health <= 0:
		ended.emit("护心耗尽")

func _tick_ground_damage(dt: float) -> void:
	for enemy in data.enemies.duplicate():
		if Entry.locked(enemy):
			continue
		var tile = paint_system.sample(enemy.pos)
		if tile.is_empty():
			enemy.dot = 0.0
		else:
			enemy.dot += dt
			if enemy.dot >= 1.0:
				enemy.dot -= 1.0
				damage_enemy(enemy, float(tile.damage), int(tile.color))

func on_brush_hit(enemy: Dictionary, damage: float, color: int, origin: Variant,
	source: int, direction: Vector2) -> void:
	if PaintSystem.Protection.immune(enemy) or float(enemy.hp) <= 0.0 or damage <= 0.0:
		return
	var existing_primer := HeroInk.active_primer(enemy)
	damage_enemy(enemy, damage, color, origin)
	if color not in HeroInk.PALETTE_COLORS:
		return
	var alive := float(enemy.hp) > 0.0
	if source != HeroInk.HERO_SOURCE_ID:
		if not alive:
			HeroInk.clear_primer(enemy)
		elif existing_primer < 0:
			HeroInk.apply_primer(enemy, color)
		return
	if existing_primer < 0:
		if alive:
			HeroInk.apply_primer(enemy, color)
		else:
			HeroInk.clear_primer(enemy)
		return
	HeroInk.clear_primer(enemy)
	var reaction := HeroInk.reaction_for(existing_primer, color)
	if reaction.is_empty():
		return
	var hit_pos := Vector2(enemy.pos)
	var hit_dir := (hit_pos - Vector2(origin)) if origin is Vector2 else direction
	if hit_dir.length_squared() <= 0.00001:
		hit_dir = direction
	hit_dir = hit_dir.normalized() if hit_dir.length_squared() > 0.00001 else Vector2.UP
	var affected_ids: Array[int] = []
	match str(reaction.id):
		"rich":
			if float(enemy.hp) > 0.0:
				damage_enemy(enemy, HeroInk.REACTION_DAMAGE, color, null)
				affected_ids.append(int(enemy.id))
		"bloom":
			for other in characters.enemies().duplicate():
				if int(other.id) == int(enemy.id) or float(other.hp) <= 0.0 or PaintSystem.Protection.immune(other):
					continue
				if HeroInk.bloom_hits(hit_pos, Vector2(other.pos)):
					damage_enemy(other, HeroInk.REACTION_DAMAGE, color, null)
					affected_ids.append(int(other.id))
		"splash":
			for other in characters.enemies().duplicate():
				if int(other.id) == int(enemy.id) or float(other.hp) <= 0.0 or PaintSystem.Protection.immune(other):
					continue
				if HeroInk.splash_hits(hit_pos, hit_dir, Vector2(other.pos)):
					damage_enemy(other, HeroInk.REACTION_DAMAGE, color, null)
					affected_ids.append(int(other.id))
		"sticky":
			if float(enemy.hp) > 0.0:
				HeroInk.apply_slow(enemy)
				affected_ids.append(int(enemy.id))
	color_reaction_triggered.emit({
		"id": reaction.id,
		"name": reaction.name,
		"pos": hit_pos,
		"target_id": int(enemy.id),
		"primer_color": existing_primer,
		"trigger_color": color,
		"direction": hit_dir,
		"affected_ids": affected_ids,
		"elapsed": float(data.get("elapsed", 0.0)),
	})


func damage_enemy(enemy: Dictionary, damage: float, color: int, origin: Variant = null) -> void:
	if PaintSystem.Protection.immune(enemy):
		return
	if float(enemy.hp) <= 0 or damage <= 0:
		return
	var actual = minf(float(enemy.hp), damage * EnemyConfig.damage_factor(enemy, origin))
	# A scene with billboard collision writes the exact contact UV in PaintState.apply_hit.
	if not paint_system.space.actor_query.is_valid():
		PaintSystem.State.legacy_body(paint_system, enemy, color, origin)
	if not enemy.has("bands"):
		enemy.bands = []
	if not enemy.has("color_order"):
		enemy.color_order = [0, 0, 0, 0, 0, 0]
	enemy.hit_sequence = int(enemy.get("hit_sequence", 0)) + 1
	enemy.color_order[color] = enemy.hit_sequence
	var end = 1.0 - (float(enemy.hp) - actual) / float(enemy.max_hp)
	if not enemy.bands.is_empty() and int(enemy.bands.back().color) == color:
		enemy.bands.back().end = end
	else:
		enemy.bands.append({"color": color, "end": end})
	enemy.hp -= actual
	enemy.colors[color] += actual / float(enemy.max_hp)
	enemy.last_color = color
	if enemy.hp <= 0:
		enemy_defeated.emit(enemy, color)

func active_offer(id: int) -> Dictionary:
	var slot := characters.find_slot(id) if not data.is_empty() else {}
	if slot.is_empty():
		return {"available": false, "label": "离队", "reason": "伙伴已不在队伍中"}
	var stage := int(slot.stage)
	var interval := Attributes.skill_interval(stage)
	return {"available": false, "label": "自动", "reason": "每 %.0f 秒自动释放" % interval,
		"cooldown": Attributes.pending_skill_time(slot), "interval": interval,
		"area_scale": Attributes.skill_area_scale(stage)}

func active(_id: int) -> bool:
	# Compatibility endpoint only: manual callers cannot trigger an automatic skill.
	return false


func _automatic_skill(slot: Dictionary) -> bool:
	# Consume this clock even when a wall blocks the old two-metre skill origin.
	# The next opportunity is one full interval away, with no queued retries or bursts.
	var stage := int(slot.stage)
	slot.active_cooldown = Attributes.skill_interval(stage)
	var origin := characters.source_position(slot)
	var target := pet_target(slot)
	var direction := PetAI.facing(slot)
	var distance := C.ATTACK_RANGE
	if not target.is_empty():
		direction = PetAI.face(slot, Vector2(target.pos) - origin)
		distance = minf(C.ATTACK_RANGE, origin.distance_to(target.pos))
	if not spatial.line_clear(origin, origin + direction * 2.0):
		return false
	var info: Dictionary = C.SPECIES[slot.species]
	# Keep the old aim point and stage-one reach; snapshot the current stage's coverage.
	var mods := {"base_reach": C.ATTACK_RANGE / C.ACTIVE_GEOMETRY_SCALE, "target_distance": distance,
		"active_area_scale": Attributes.skill_area_scale(stage)}
	if slot.species == "fusion":
		mods.horizontal_length = 1.25
	data.round += 1
	_select_spray(info, mods)
	brushes.paint(info.brush, origin, direction, int(info.color), C.ACTIVE_DAMAGE,
		C.ACTIVE_DOT, C.ACTIVE_PAINT_LIFE, int(slot.id), true, mods)
	slot.attack_started = data.elapsed
	slot.attack_delivery = "brush"
	slot.attack_direction = direction
	changed.emit()
	return true
