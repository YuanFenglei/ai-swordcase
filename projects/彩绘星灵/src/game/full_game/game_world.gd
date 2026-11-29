extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
signal player_damaged
signal lifecycle_changed(reason: String)
const Lifecycle = preload("res://full_game/session_lifecycle.gd")
const SurfaceReadModel = preload("res://full_game/surface_read_model.gd")
const UIReadModel = preload("res://full_game/ui_read_model.gd")
const C = preload("res://full_game/catalog.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const StarlingRules = preload("res://full_game/starling_rules.gd")
const SaveRepository = preload("res://full_game/save_repository.gd")
const SaveMigration = preload("res://full_game/save_migration.gd")
const SaveRestoration = preload("res://full_game/save_restoration.gd")
const SaveSchema = preload("res://full_game/save_schema.gd")
var saves := SaveRepository.new()
const CombatSave = preload("res://full_game/combat_save.gd")
const ResidentBoss = preload("res://full_game/resident_boss.gd")
const ActorFactory = preload("res://full_game/actor_factory.gd")
const EnemyConfig = preload("res://full_game/enemy_config.gd")
const Enemies = preload("res://full_game/enemy_director.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const PetAI = preload("res://full_game/pet_ai.gd")
const PaintSystem = preload("res://full_game/paint_system.gd")
const PaintSave = preload("res://full_game/paint_save.gd")
const NodeActivation = preload("res://full_game/node_activation.gd")
var paint_system := PaintSystem.new()
const CELL = 0.5
const SMALL_NODES = 6
const NODE_INTERACTION_RANGE = NodeActivation.RANGE
const EVOLUTION_COST = StarlingRules.EVOLUTION_COST
const SPECIES_POOL = ["fox", "bird", "ray", "squirrel", "turtle", "moth"]
static var _default_world_profile: Dictionary = JSON.parse_string(
	FileAccess.get_file_as_string("res://art/small-planets/wide_b.json")
)
var world_radius := float(_default_world_profile.expected_radius_m)
const SpatialAdapter = preload("res://full_game/spatial_adapter.gd")
var spatial := SpatialAdapter.new(paint_system.space, world_radius)
var rng := RandomNumberGenerator.new()
var starter_candidates: Array = []
var _starter_seed := 0
const Characters = preload("res://full_game/character_system.gd")
var characters := Characters.new()
const Progression = preload("res://full_game/progression_system.gd")
var progression := Progression.new()
const Level = preload("res://full_game/level_system.gd")
var level := Level.new()
const Encounters = preload("res://full_game/encounter_system.gd")
var encounters := Encounters.new()
const Deaths = preload("res://full_game/death_system.gd")
var deaths := Deaths.new()
const TargetQueries = preload("res://full_game/target_queries.gd")
var targets := TargetQueries.new()
var pet_ai := PetAI.new()
var enemy_ai := Enemies.new()
const EnemyCombat = preload("res://full_game/enemy_combat.gd")
var enemy_combat := EnemyCombat.new()
const Brushes = preload("res://full_game/brush_system.gd")
var brushes := Brushes.new()
const Combat = preload("res://full_game/combat_system.gd")
var combat := Combat.new()
const HeroInk = preload("res://full_game/hero_ink.gd")
var data: Dictionary = {}:
	set(value):
		data = value
		ground_revision += 1
		paint_system.data = value
		characters.bind(value)
		deaths.bind(value, characters)
		spatial.bind(value)
		progression.bind(value, profile, characters, rng)
		encounters.bind(value, characters, spatial, rng)
		level.bind(value, characters, spatial, rng, encounters)
		targets.bind(value, characters, spatial)
		pet_ai.bind(characters, targets, spatial)
		enemy_combat.bind(value, characters, spatial, paint_system)
		brushes.bind(value, characters, spatial, paint_system)
		combat.bind(value, characters, spatial, paint_system, brushes, pet_ai, targets)
		enemy_ai.bind(value, characters, spatial, paint_system, enemy_combat)
		paint_system.space.identity = ""
		paint_system.space.surfaces.clear()
		paint_system.space.spatial.clear()
		if not value.get("map_nodes", []).is_empty() and value.has("paint"):
			paint_system.attach(value, world_radius, characters)
var profile: Dictionary = {
	"discoveries": [], "recipes": [], "albums": [], "tutorial": false, "milestones": []
}
var settings: Dictionary = {
	"left_handed": false,
	"low_fx": false,
	"reduce_flash": false,
	"color_assist": true,
	"vibration": false
}
var dirty := false
var revision := 0
var ground_revision: int:
	get:
		return paint_system.ground_revision
	set(value):
		paint_system.ground_revision = value
		paint_system.changes_since = -1
		paint_system.changed_cells.clear()
var message := "为灰色星球画回春天"
var autosave_clock := 0.0
var checkpoint: Dictionary = {}
var save_error: String:
	get:
		return saves.error
	set(value):
		saves.error = value
var recovered_backup_path: String:
	get:
		return saves.recovered_backup_path
	set(value):
		saves.recovered_backup_path = value
var save_path: String:
	get:
		return saves.path
	set(value):
		saves.path = value
var attack_visible: Callable:
	get:
		return spatial.visibility
	set(value):
		spatial.visibility = value


static func default_world_profile() -> Dictionary:
	return _default_world_profile.duplicate(true)


func _init() -> void:
	var _startup_span := StartupTrace.scope("game_world.gd:_init")
	level.changed.connect(commit)
	level.message_changed.connect(_set_message)
	level.planet_preparing.connect(_prepare_planet_paint)
	level.planet_prepared.connect(_planet_prepared)
	level.checkpoint_cleared.connect(_clear_checkpoint)
	level.region_restored.connect(_restore_paint)
	level.fragments_arrived.connect(progression.collect_restored_fragments)
	level.final_restoration_finished.connect(_finish_final_restoration)
	level.enemy_defeated.connect(deaths.defeat_enemy.bind(true))
	deaths.changed.connect(commit)
	enemy_combat.player_hit.connect(combat.damage_player)
	brushes.direct_hit.connect(combat.on_brush_hit)
	combat.enemy_defeated.connect(deaths.defeat_enemy)
	combat.player_damaged.connect(_forward_player_damaged)
	combat.ended.connect(finish)
	combat.changed.connect(commit)
	combat.message_changed.connect(_set_message)
	enemy_combat.summon_requested.connect(encounters.summon)
	encounters.changed.connect(commit)
	paint_system.changed.connect(_mark_dirty)
	paint_system.node_painted.connect(level.record_paint)
	paint_system.coverage_changed.connect(level.record_coverage)
	level.dirty_requested.connect(_mark_dirty)
	progression.changed.connect(commit)
	progression.message_changed.connect(_set_message)


func _prepare_planet_paint() -> void:
	PaintSystem.State.initialize(data)


func _planet_prepared() -> void:
	paint_system.attach(data, world_radius, characters)
	ground_revision += 1
	lifecycle_changed.emit("planet")


func _clear_checkpoint() -> void:
	checkpoint.clear()


func _restore_paint() -> void:
	paint_system.restore()


func _mark_dirty() -> void:
	dirty = true


func tick_node_activation(delta: float) -> void:
	level.tick_activation(delta)


func _set_message(value: String) -> void:
	message = value


func begin_starter_encounter(seed_value: int = 0) -> Array:
	if not starter_candidates.is_empty():
		return starter_candidates.duplicate()
	starter_candidates = C.starter_candidates()
	_starter_seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	return starter_candidates.duplicate()


func cancel_starter_encounter() -> void:
	starter_candidates.clear()
	_starter_seed = 0


func start_with_candidate(species: String) -> bool:
	if species not in starter_candidates:
		return false
	_create_run(_starter_seed, species)
	return true


func new_run(seed_value: int) -> void:
	_create_run(seed_value, "")


func _create_run(seed_value: int, starter: String) -> void:
	cancel_starter_encounter()
	paint_system.space.identity = ""
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	data = Lifecycle.create(rng)
	checkpoint.clear()
	prepare_planet()
	progression.initial_partner(level.initial_species() if starter.is_empty() else starter)
	level.match_colors()
	paint_system.attach(data, world_radius, characters)
	lifecycle_changed.emit("new_run")
	commit()


func prepare_planet() -> void:
	level.prepare_planet()


func choose_starter(index: int) -> bool:
	var accepted := progression.choose_starter(index)
	if accepted:
		level.match_colors()
	return accepted


func choose_reward(index: int, expected: int) -> bool:
	return progression.choose_reward(index, expected)


func skip_upgrade(expected: int) -> bool:
	return progression.skip_upgrade(expected)


func source_position(source: Dictionary) -> Vector2:
	return characters.source_position(source)


func select_hero_attack(_species: String) -> bool:
	# Keep the v3 field readable without restoring a retired player attack.
	return false


func available_node(node: Dictionary) -> bool:
	return level.available_node(node)


func node_activation_offer() -> Dictionary:
	return level.node_activation_offer()


func activate_node(expected_id: int = -1) -> bool:
	return level.activate_node(expected_id)


func focus_node() -> void:
	level.focus_node()


func next_planet(expected_planet: int = -1) -> bool:
	return level.next_planet(expected_planet)


func portal_snapshot() -> Dictionary:
	return level.portal_snapshot()


func small_world_normal(point: Vector2) -> Vector3:
	if point.length() < 0.00001:
		return Vector3.UP
	var tangent = Vector3(point.x, 0, point.y)
	return Basis(Vector3.UP.cross(tangent).normalized(), point.length() / world_radius) * Vector3.UP


func small_world_origin(_branch: int) -> Vector2:
	return data.node.pos


func tick(delta: float) -> void:
	advance(delta)


func allows_simulation(suspended: bool = false) -> bool:
	return (not suspended and not data.is_empty()
		and data.phase not in ["summary", "menu", "restoring"] and str(data.panel).is_empty())


func advance(delta: float, suspended: bool = false, motion: Callable = Callable()) -> void:
	if suspended or data.is_empty() or not is_finite(delta) or delta <= 0:
		return
	var dt = minf(delta, 0.1)
	if data.phase == "restoring":
		level.tick_restoration(dt)
		return
	if not allows_simulation():
		return
	if motion.is_valid():
		var requested: Vector2 = motion.call(dt, 1.0 + 0.08 * float(data.upgrades.get("speed", 0)))
		characters.player.move_to(spatial.player_motion(characters.player_position(), requested))
	spatial.view_step(_simulate.bind(dt))


func _finish_final_restoration() -> void:
	var departure_notice := message
	progression.auto_grow()
	if message != departure_notice:
		message = departure_notice + "\n" + message
	open_pending_upgrade()


func _simulate(dt: float) -> void:
	level.match_colors()
	data.elapsed += dt
	data.battle_time += dt
	characters.player.tick(dt)
	combat.tick_timers(dt)
	PaintSystem.State.tick_ground(paint_system, dt)
	focus_node()
	_tick_ambient(dt)
	_tick_waves(dt)
	_tick_enemies(dt)
	if data.phase == "summary":
		return
	paint_system.tick(dt)
	level.tick_activation(dt)
	if level.tick_portal(dt):
		return
	_tick_paint(dt)
	pet_ai.tick(dt)
	pet_attacks()
	hero_attack()
	_tick_ground_damage(dt)
	if data.phase == "battle":
		complete_node()
	if not allows_simulation():
		return
	_tick_fragments()
	progression.tick_partner(dt)
	open_pending_upgrade()
	if int(data.elapsed / 2.0) != int((data.elapsed - dt) / 2.0):
		commit()
	revision += 1


func autosave(delta: float) -> void:
	autosave_clock += delta
	if dirty and autosave_clock >= 0.5:
		save_game()
		autosave_clock = 0.0


func track_node(id: int) -> void:
	if not data.is_empty():
		data.nav_node = id


func change_setting(key: String, value: bool) -> void:
	if settings.has(key):
		settings[key] = value
		commit()


func _tick_ambient(dt: float) -> void:
	encounters.tick_ambient(dt)


func _tick_fragments() -> void:
	progression.tick_fragments()


func fragment_pickup_radius() -> float:
	return progression.fragment_pickup_radius()


func upgrade_choices() -> Array:
	return progression.upgrade_choices()


func open_pending_upgrade() -> void:
	progression.open_pending_upgrade()


func valid_scheme(color: int) -> bool:
	for scheme in data.node.get("schemes", []):
		if scheme.color == color:
			return true
	return false


func select_color(_color: int) -> void:
	# Legacy callers cannot restore manual team colouring.
	pass


func select_hero_color(color: int) -> Dictionary:
	var result := HeroInk.select_color(data, color)
	if bool(result.get("ok", false)):
		commit()
	return result


func hero_palette_state() -> Dictionary:
	return {
		"selected": HeroInk.selected_color(data),
		"unlocked": HeroInk.unlocked_mask(data),
	}


func aim_direction() -> Vector2:
	var nearest = INF
	var target: Dictionary = {}
	for enemy in data.enemies:
		if (
			enemy.hp <= 0
			or Enemies.Entry.locked(enemy)
			or not line_clear(data.player, enemy.pos)
		):
			continue
		if attack_visible.is_valid() and not attack_visible.call(enemy.pos):
			continue
		var distance: float = data.player.distance_to(enemy.pos)
		if distance < nearest:
			nearest = distance
			target = enemy
	if not target.is_empty():
		return (target.pos - data.player).normalized()
	return data.facing


func current_source() -> Dictionary:
	if data.is_empty() or data.slots.is_empty():
		return {"id": 0, "species": "base", "stage": 1}
	var selected = find_slot(int(data.get("selected_slot_id", 0)))
	return data.slots[0] if selected.is_empty() else selected


func normalize_selection(state: Dictionary) -> void:
	SaveMigration.normalize_selection(state)


func normalize_retired_player_paint(state: Dictionary) -> void:
	SaveMigration.retired_player_paint(state)


func select_starling(id: int) -> bool:
	if not characters.select_starling(id):
		return false
	# A selection is a preference, also retained when resuming the battle checkpoint.
	if not checkpoint.is_empty():
		checkpoint.selected_slot_id = id
	message = C.SPECIES[find_slot(id).species].name + "探索执笔 · 战斗中全队自动攻击"
	commit()
	return true


func ordinary_round() -> bool:
	# Legacy callers cannot reintroduce player paint or automatic core charging.
	return false


func attack_mods(source: Dictionary) -> Dictionary:
	return Attributes.modifiers(source, data.upgrades)


func release_brush(source: Dictionary, direction: Vector2, target_position: Variant = null) -> void:
	combat.release_brush(source, direction, target_position)


func attack_range(slot: Dictionary) -> float:
	return float(Attributes.ordinary(slot, data.upgrades).range)


func configure_pet_behavior(id: int, overrides: Dictionary) -> bool:
	if not characters.configure_behavior(id, overrides):
		return false
	commit()
	return true


func pet_target(slot: Dictionary) -> Dictionary:
	return combat.pet_target(slot)


func attack_source(source: Dictionary) -> void:
	combat.attack_source(source)


func hero_attack() -> bool:
	return combat.hero_attack()


func pet_attacks() -> void:
	combat.pet_attacks()


func paint(
	brush: String,
	origin: Vector2,
	direction: Vector2,
	color: int,
	instant: float,
	dot: float,
	life: float,
	source: int,
	active: bool,
	extra: Dictionary = {}
) -> void:
	brushes.paint(brush, origin, direction, color, instant, dot, life, source, active, extra)


func _tick_paint(dt: float) -> void:
	brushes._tick_paint(dt)


func _contact_core(_effect: Dictionary) -> void:
	# In-flight v3 paint cannot start a challenge after resuming an old save.
	pass


func _source_stage(id: int) -> int:
	for slot in data.slots:
		if int(slot.id) == id:
			return int(slot.stage)
	return 1


func sample(point: Vector2) -> Dictionary:
	return paint_system.sample(point)


func clear_paint(center: Vector2, radius: float) -> void:
	PaintSystem.State.clear_ground(paint_system, center, radius)


func line_clear(a: Vector2, b: Vector2) -> bool:
	return spatial.line_clear(a, b)


func constrain_motion(old: Vector2, next: Vector2) -> Vector2:
	return spatial.player_motion(old, next)


func constrain_enemy_motion(old: Vector2, next: Vector2) -> Vector2:
	return spatial.constrain_enemy_motion(old, next)


func begin_battle() -> void:
	level.begin_battle()


func _tick_waves(dt: float) -> void:
	encounters.tick_waves(dt)


func _tick_enemies(dt: float) -> void:
	enemy_ai.tick(dt)


func resolve_attack(enemy: Dictionary) -> void:
	# Explicit scheduling replaces legacy immediate foot-target damage.
	Enemies.initialize(enemy)
	enemy_combat.start_attack(enemy)


func damage_player() -> void:
	combat.damage_player()


func _tick_ground_damage(dt: float) -> void:
	combat._tick_ground_damage(dt)


func damage_enemy(enemy: Dictionary, damage: float, color: int, origin: Variant = null) -> void:
	combat.damage_enemy(enemy, damage, color, origin)


func defeat_enemy(enemy: Dictionary, color: int) -> void:
	deaths.defeat_enemy(enemy, color)


func active_offer(id: int) -> Dictionary:
	return combat.active_offer(id)


func active(id: int) -> bool:
	return combat.active(id)


func complete_node() -> void:
	level.complete_node()


func ecology_position(original: Vector2) -> Vector2:
	return level.ecology_position(original)


func ecology_legal(point: Vector2) -> bool:
	return level.ecology_legal(point)


func instance(species: String) -> Dictionary:
	return characters.create_starling(species)


func discover(species: String) -> void:
	progression.discover(species)


func claim_partner() -> void:
	progression.claim_partner()


func reward(mode: String, target_id: int = -1, expected_id: int = -1) -> bool:
	return progression.reward(mode, target_id, expected_id)


func find_slot(id: int) -> Dictionary:
	return characters.find_slot(id)


func safe() -> bool:
	return progression.safe()


func evolution_offer(id: int) -> Dictionary:
	return progression.evolution_offer(id)


func evolve(_keep_id: int, _material_id: int = -1, _expected_stage: int = -1) -> bool:
	# Retired manual requests cannot bypass automatic admission priority.
	return false


func departure_offer() -> Dictionary:
	return level.departure_offer()


func harmonize(first_id: int, second_id: int) -> bool:
	return progression.harmonize(first_id, second_id)


func can_harmonize() -> bool:
	return progression.can_harmonize()


func harmonization_view(previous_inputs: Dictionary = {}) -> Dictionary:
	return progression.harmonization_view(previous_inputs)


func reorder(id: int, direction: int) -> bool:
	if not safe() or not characters.reorder(id, direction):
		return false
	commit()
	return true


func after_reward() -> void:
	progression.after_reward()


func make_upgrades() -> void:
	progression.make_upgrades()


func upgrade(index: int, expected: int = -1) -> bool:
	return progression.upgrade(index, expected)


func finish(reason: String) -> void:
	if not Lifecycle.finish(data, profile, reason):
		return
	paint_system.damaging_cells.clear()
	checkpoint.clear()
	ground_revision += 1
	message = "本局构筑已清空；图鉴与景观记录已保留"
	lifecycle_changed.emit("finish")
	commit()


func snapshot(include_ground_fragments: bool = true) -> Dictionary:
	return UIReadModel.snapshot(data, profile, settings,
		save_error if not save_error.is_empty() else message, {
			"upgrade_choices": progression.upgrade_choices,
			"fragment_pickup_radius": progression.fragment_pickup_radius,
			"active_offer": combat.active_offer, "can_harmonize": progression.can_harmonize,
			"safe": progression.safe, "evolution_offer": progression.evolution_offer,
			"departure_offer": level.departure_offer, "node_activation_offer": level.node_activation_offer,
			"portal_snapshot": level.portal_snapshot},
		include_ground_fragments)


func commit() -> void:
	normalize_selection(data)
	if not data.is_empty():
		data.rng = str(rng.state)
	dirty = true
	revision += 1


func encode(value: Variant) -> Variant:
	return SaveRepository.Codec.encode(value)


func decode(value: Variant) -> Variant:
	return SaveRepository.Codec.decode(value)


func save_game() -> bool:
	var payload := SaveRepository.Codec.payload(data, checkpoint, profile, settings)
	if not saves.write(payload):
		return false
	dirty = false
	return true


func save_profile() -> bool:
	return saves.write(SaveRepository.Codec.payload({}, {}, profile, settings))


func load_profile() -> bool:
	var candidate := saves.read_candidate(valid_save)
	if candidate.is_empty():
		return false
	profile = candidate.payload.profile
	settings.merge(candidate.payload.get("settings", {}), true)
	saves.accept(candidate)
	return true


func load_game() -> bool:
	var _startup_span := StartupTrace.scope("game_world.gd:load_game")
	var candidate := saves.read_candidate(_prepare_saved_payload)
	if candidate.is_empty():
		return false
	var value: Dictionary = candidate.payload
	# Validation and v3 migration have finished on detached data; publish the candidate once.
	profile = value.profile
	settings.merge(value.get("settings", {}), true)
	data = value.run
	checkpoint = value.get("checkpoint", {})
	if not data.is_empty():
		rng.seed = int(data.get("rng_seed", data.seed))
		rng.state = int(data.rng)
		paint_system.space.identity = ""
		paint_system.attach(data, world_radius, characters)
		level.refresh_portal()
	ground_revision += 1
	lifecycle_changed.emit("load")
	saves.accept(candidate)
	message = "已恢复星球、战斗现场、碎片与待选奖励"
	if candidate.backup:
		message = "主存档缺失或校验失败，已从备份恢复战斗与染色现场"
	commit()
	return true


func _prepare_saved_payload(payload: Dictionary) -> bool:
	var _startup_span := StartupTrace.scope("game_world.gd:_prepare_saved_payload")
	if not valid_save(payload):
		return false
	SaveMigration.prepare(payload, world_radius)
	SaveRestoration.prepare(payload, world_radius)
	return valid_save(payload)


func valid_save(payload: Dictionary) -> bool:
	var _startup_span := StartupTrace.scope("game_world.gd:valid_save")
	return SaveSchema.valid(payload, world_radius)


func _forward_player_damaged() -> void:
	player_damaged.emit()


func presentation_snapshot() -> Dictionary:
	var _startup_span := StartupTrace.scope("game_world.gd:presentation_snapshot")
	var surfaces := SurfaceReadModel.new()
	surfaces.capture(paint_system.space)
	var view := data.duplicate()
	view.erase("color_score_cells")
	return {"data": view.duplicate(true), "settings": settings.duplicate(true),
		"ground_revision": ground_revision, "radius": world_radius, "surfaces": surfaces, "portal": portal_snapshot()}


func collision_snapshot() -> Dictionary:
	var corpses: Array = data.get("corpses", []).filter(func(c): return Deaths.opacity(c, data.elapsed) > 0.0)
	return {"invulnerable": data.get("invulnerable", 0.0), "node": data.get("node", {}).duplicate(true),
		"enemies": data.get("enemies", []).duplicate(true), "corpses": corpses.duplicate(true),
		"slots": data.get("slots", []).duplicate(true)}


func collision_stamp() -> Vector3:
	return Vector3(float(data.get("elapsed", 0.0)), revision, paint_system.space.generation)
