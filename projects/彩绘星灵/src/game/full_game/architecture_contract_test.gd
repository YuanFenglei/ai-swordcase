extends SceneTree
## Module contracts run without a world; integration checks exercise the actual public boundary.
const Attributes = preload("res://full_game/attack_attributes.gd")
const Rules = preload("res://full_game/starling_rules.gd")
const Repository = preload("res://full_game/save_repository.gd")
const Run = preload("res://full_game/run_state.gd")
var checks := 0
var failures: Array[String] = []


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	_attribute_contracts()
	_repository_contracts()
	_integration_contracts()
	_world_contracts()
	_detached_validation()
	_standalone_level_and_deaths()
	_restoration_contracts()
	print("ARCHITECTURE_CONTRACT checks=%d failures=%s" % [checks, failures])
	quit(0 if failures.is_empty() else 1)


func _attribute_contracts() -> void:
	var first := {"id": 10, "species": "fox", "stage": 2, "used": true}
	var second := {"id": 11, "species": "bird", "stage": 3, "used": false}
	var upgrades := {"power": 2, "haste": 3, "width": 1, "sweep_length": 2}
	var originals := [first.duplicate(true), second.duplicate(true), upgrades.duplicate(true)]
	var values := Attributes.ordinary(first, upgrades)
	check(is_equal_approx(values.damage, 53.76), "stage and power apply exactly once")
	check(is_equal_approx(values.interval, float(Run.C.SPECIES.fox.attack.interval) / 1.3),
		"haste changes interval once")
	check(values.life == 0.0 and values.range == Run.C.ATTACK_RANGE,
		"ordinary preview has permanent colour and shared ten-metre range")
	var retired := {"life": 1, "reach": 2}
	var retired_values := Attributes.ordinary(first, retired)
	check(retired_values.life == 0.0 and retired_values.range == Run.C.ATTACK_RANGE
		and not retired_values.mods.has("reach"), "retired life and reach stacks cannot alter current attack contracts")
	check(retired == {"life": 1, "reach": 2}, "retired modifier filtering does not edit saved upgrades")
	var evolution := Rules.evolution(first, [100, 0, 0, 0, 0, 0], upgrades, true)
	check(evolution.available and evolution.cost == 24, "stage two consumes established red cost")
	check(is_equal_approx(evolution.next_damage, 80.64), "next stage uses the same attributes")
	var product := Rules.harmonization(first, second, upgrades)
	check(product.species == "fusion" and product.stage == 3 and product.used,
		"harmonization plan inherits stage and legacy metadata without creating an actor")
	check(is_equal_approx(product.output.length, 10.5), "fusion preview includes sweep upgrade geometry")
	check(Rules.harmonization(first, first, upgrades).is_empty(), "same material cannot be consumed twice")
	check([first, second, upgrades] == originals, "pure rules preserve all input records")
	values.mods.power = 999
	check(upgrades.power == 2, "attribute result does not expose writable configuration")


func _repository_contracts() -> void:
	var codec = Repository.Codec
	for malformed in [{"_v2": []}, {"_v2": [1]}, {"_v2": [1, "bad"]},
		{"_v3": [1, 2]}, {"_v2": [1, 2], "other": true}]:
		check(codec.decode(malformed) == null, "malformed vector rejected without indexing failure")
	var value := {"point": Vector2(3, 4), "normal": Vector3(0, 1, 0), "rng": "9223372036854775806"}
	check(codec.decode(codec.encode(value)) == value, "vector and large integer string round trip")
	var repository := Repository.new()
	repository.path = "user://tests/repository-contract.json"
	for suffix in ["", ".bak", ".tmp", ".rejected"]:
		var path := ProjectSettings.globalize_path(repository.path + suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var live := {"untouched": 41}
	check(repository.write({"version": 3, "marker": 7}), "repository stores without a simulation object")
	check(repository.write({"version": 3, "marker": 8}), "repository rotates a backup")
	var invalid := FileAccess.open(repository.path, FileAccess.WRITE)
	invalid.store_string("{invalid")
	invalid.close()
	var candidate := repository.read_candidate(func(p: Dictionary) -> bool: return p.get("marker") == 7)
	check(candidate.backup and candidate.payload.marker == 7, "corrupt primary selects validated backup")
	check(live == {"untouched": 41}, "candidate selection does not touch active caller state")
	repository.accept(candidate)
	check(repository.write({"version": 3, "marker": 9}), "save after recovery quarantines rejected primary")
	var backup: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(repository.path + ".bak"))
	check(backup.marker == 7, "good backup survives the first write after recovery")


func _integration_contracts() -> void:
	var run := Run.new()
	run.save_path = "user://tests/architecture-integration.json"
	run.new_run(1501)
	run.choose_starter(0)
	var slot: Dictionary = run.data.slots[0]
	var before := run.data.duplicate(true)
	var node: Dictionary = run.data.node
	node.schemes[0].color = (int(Run.C.SPECIES[slot.species].color) + 1) % 6
	before = run.data.duplicate(true)
	var rng_before: int = run.rng.state
	var revision_before: int = run.revision
	run.targets.targets(slot)
	run.pet_target(slot)
	check(run.data == before and run.rng.state == rng_before and run.revision == revision_before,
		"target queries do not initialize state or mutate node colour, RNG, revisions")
	var snapshot := run.snapshot()
	snapshot.settings.low_fx = not run.settings.low_fx
	snapshot.discoveries.clear()
	snapshot.albums.append({"fake": true})
	check(run.profile.discoveries.size() == 1 and run.profile.albums.is_empty(), "profile snapshots are detached")
	check(snapshot.settings.low_fx != run.settings.low_fx, "settings snapshot is detached")
	for species in Run.C.SPECIES:
		for stage in range(1, 4):
			var source := run.instance(species)
			source.stage = stage
			run.data.slots = [source]
			run.data.upgrades = {"power": 2, "haste": 3, "near": 1}
			run.data.effects = []
			var preview: Dictionary = run.snapshot().slots[0].preview
			run.release_brush(source, Vector2.RIGHT)
			var effect: Dictionary = run.data.effects[0]
			check(is_equal_approx(effect.instant, preview.damage) and is_equal_approx(effect.dot, preview.dot),
				"actual and preview damage " + species + str(stage))
			check(is_equal_approx(source.attack_cooldown, preview.interval),
				"actual and preview cooldown " + species + str(stage))
			check(effect.paint_life == preview.life and effect.paint_life == 0.0
				and float(effect.mods.base_reach) == Run.C.ATTACK_RANGE,
				"actual and preview permanent colour and fixed reach " + species + str(stage))
	run._tick_paint(0.65)
	var damaging: Array = run.data.ground.values().filter(func(tile): return float(tile.damage) > 0.0)
	check(not damaging.is_empty() and damaging.all(func(tile):
		return tile.life == 0.0 and tile.damage_life == Run.C.GROUND_DAMAGE_LIFE),
		"real brush deposition separates permanent colour from eight-second ground damage")
	var painted_cells: int = run.data.ground.size()
	run.PaintSystem.State.tick_ground(run.paint_system, Run.C.GROUND_DAMAGE_LIFE + 0.1)
	check(run.data.ground.size() == painted_cells and run.data.ground.values().all(func(tile):
		return tile.life == 0.0 and tile.damage == 0.0), "damage expires without deleting deposited colour")
	var payload := Repository.Codec.payload(run.data, run.data, run.profile, run.settings)
	payload = Repository.Codec.decode(Repository.Codec.encode(payload))
	payload.checkpoint.erase("health")
	check(not run.valid_save(payload), "checkpoint receives full run validation")
	var file := FileAccess.open(run.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(Repository.Codec.encode(payload)))
	file.close()
	var backup_path := ProjectSettings.globalize_path(run.save_path + ".bak")
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	before = run.data.duplicate(true)
	rng_before = run.rng.state
	check(not run.load_game(), "invalid checkpoint fails load")
	check(run.data == before and run.rng.state == rng_before, "failed candidate leaves active state and RNG intact")


func _actor_indices(world: RefCounted) -> void:
	var saved: Array = world.data.enemies
	var first := {"id": 101}
	var second := {"id": 102}
	world.data.enemies = [first, second]
	check(is_same(world.characters.find_enemy(102), second), "live lookup finds the current record")
	var replacement := {"id": 102}
	check(is_same(world.characters.find_enemy_in(102, [replacement]), replacement), "subset resolves its own ID")
	world.data.enemies = [replacement, first]
	check(is_same(world.characters.find_enemy(102), replacement), "same-length replacement rechecks cached position")
	world.data.enemies.erase(replacement)
	check(world.characters.find_enemy(102).is_empty() and is_same(world.characters.find_enemy(101), first), "erase repairs shifted lookup")
	world.data.enemies = saved


func _world_contracts() -> void:
	var world := preload("res://full_game/game_world.gd").new()
	world.new_run(1501)
	world.choose_starter(0)
	_actor_indices(world)
	world.data.spawn_clock = 1000.0
	var calls := [0]
	var motion := func(dt: float, _speed: float) -> Vector2:
		calls[0] += 1
		return world.characters.player_position() + Vector2.RIGHT * dt
	var before: Dictionary = world.data.duplicate(true)
	world.advance(0.1, true, motion)
	check(world.data == before and calls[0] == 0, "suspended world does not invoke movement or clocks")
	world.data.panel = "upgrades"
	before = world.data.duplicate(true)
	world.advance(0.1, false, motion)
	check(world.data == before and calls[0] == 0, "panel freezes all simulation including movement")
	world.data.panel = ""
	for delta in [-1.0, 0.0, NAN, INF]:
		world.advance(delta, false, motion)
	check(calls[0] == 0 and world.data.elapsed == 0, "invalid and zero delta cannot reverse or advance clocks")
	world.advance(2.0, false, motion)
	check(calls[0] == 1 and is_equal_approx(world.data.elapsed, 0.1), "one movement and one clamped simulation step")
	check(world.data.player.is_equal_approx(Vector2(0.1, 0)), "movement uses the same clamped time as combat")
	var view := world.presentation_snapshot()
	view.data.slots.clear()
	view.data.node.schemes.clear()
	view.settings.low_fx = not view.settings.low_fx
	view.surfaces.surfaces.clear()
	check(world.data.slots.size() == 1 and not world.data.node.schemes.is_empty(), "render snapshots cannot edit actors or node rules")
	check(not world.paint_system.space.surfaces.is_empty(), "surface descriptors are detached from collision registry")
	var generation: int = world.paint_system.space.generation
	world.new_run(1501)
	world.choose_starter(0)
	check(world.paint_system.space.generation > generation, "same seed new session rebuilds spatial generation")
	var first := func(_a: Vector3, _b: Vector3, _id: int) -> Dictionary: return {}
	var second := func(_a: Vector3, _b: Vector3, _id: int) -> Dictionary: return {}
	world.spatial.attach_actor_query(first)
	world.spatial.attach_actor_query(second)
	world.spatial.detach_actor_query(first)
	check(world.paint_system.space.actor_query == second, "retired view cannot detach replacement pixel provider")
	world.spatial.detach_view()
	check(not world.spatial.capabilities().actor_pixels, "view teardown releases pixel callback")
	world.finish("测试结束")
	var albums: int = world.profile.albums.size()
	world.finish("重复结束")
	check(world.profile.albums.size() == albums and world.data.effects.is_empty(), "finish is idempotent and clears attacks")


func _detached_validation() -> void:
	var world := Run.new()
	world.new_run(1501)
	world.choose_starter(0)
	var payload := Repository.Codec.payload(world.data, world.data, world.profile, world.settings)
	check(world.valid_save(payload), "fresh payload and checkpoint validate before corruption")
	var mutations: Array[Callable] = [
		func(d: Dictionary): d.health = "bad",
		func(d: Dictionary): d.player = Vector2(INF, 0),
		func(d: Dictionary): d.map_nodes[0].schemes = [],
		func(d: Dictionary): d.map_nodes[0].obstacles = [null],
		func(d: Dictionary): d.node.locked = [],
		func(d: Dictionary): d.enemies[0].hp = "bad",
		func(d: Dictionary): d.enemies[0].colors = [1],
		func(d: Dictionary): d.slots[0].stage = {},
		func(d: Dictionary): d.slots[0].id = d.enemies[0].id,
		func(d: Dictionary): d.pending_reward = {"id": 500},
		func(d: Dictionary): d.waves = [{"pos": Vector2.ZERO}],
		func(d: Dictionary): d.effects = [{"pos": Vector2.ZERO, "life": 1}],
		func(d: Dictionary): d.ground = {"0,0": {"pos": Vector2.ZERO}},
		func(d: Dictionary): d.corpses = [{"pos": Vector2.ZERO}],
		func(d: Dictionary): d.ecology = [{"pos": Vector2.ZERO, "id": 3}],
		func(d: Dictionary): d.upgrade_choices = [{"id": "power", "description": []}],
		func(d: Dictionary): d.enemies[0].combo = {},
		func(d: Dictionary): d.enemies[0].bands = [{"color": 8, "end": 1}],
		func(d: Dictionary): d.slots[0].attack_direction = "bad",
		func(d: Dictionary): d.fragments = [{"id": d.slots[0].id, "pos": Vector2.ZERO, "color": 0, "amount": 1}],
		func(d: Dictionary): d.rng_seed = [],
		func(d: Dictionary): d.restored = [{"pos": Vector2.ZERO, "radius": "bad"}]]
	var original := world.data.duplicate(true)
	var random_state: int = world.rng.state
	world.save_path = "user://tests/architecture-rejections.json"
	var backup := ProjectSettings.globalize_path(world.save_path + ".bak")
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	var profile := world.profile.duplicate(true)
	var settings := world.settings.duplicate(true)
	var checkpoint := world.checkpoint.duplicate(true)
	var generation: int = world.paint_system.space.generation
	for field in ["run", "checkpoint"]:
		for mutation in mutations:
			var candidate := payload.duplicate(true)
			mutation.call(candidate[field])
			check(not world.valid_save(candidate), "reject malformed " + field + " before construction")
			var file := FileAccess.open(world.save_path, FileAccess.WRITE)
			file.store_string(JSON.stringify(Repository.Codec.encode(candidate)))
			file.close()
			check(not world.load_game(), "actual load rejects malformed " + field)
	check(world.data == original and world.rng.state == random_state, "validation leaves live world and RNG untouched")
	check(world.profile == profile and world.settings == settings and world.checkpoint == checkpoint
		and world.paint_system.space.generation == generation, "failed loads preserve profile, settings, checkpoint and geometry")
	for mutation in [func(p: Dictionary): p.profile.albums = [{"result": "bad", "ecology": [], "regions": []}],
		func(p: Dictionary): p.profile.discoveries = [{}], func(p: Dictionary): p.settings.low_fx = []]:
		var candidate := payload.duplicate(true)
		mutation.call(candidate)
		check(not world.valid_save(candidate), "nested metadata rejects before candidate publication")


func _standalone_level_and_deaths() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1501
	var state := preload("res://full_game/session_lifecycle.gd").create(rng)
	var actors := preload("res://full_game/character_system.gd").new()
	actors.bind(state)
	var paint := preload("res://full_game/paint_system.gd").new()
	paint.State.initialize(state)
	var spatial := preload("res://full_game/spatial_adapter.gd").new(paint.space, 50.0)
	spatial.bind(state)
	var encounters := preload("res://full_game/encounter_system.gd").new()
	encounters.bind(state, actors, spatial, rng)
	var level := preload("res://full_game/level_system.gd").new()
	level.bind(state, actors, spatial, rng, encounters)
	level.prepare_planet()
	paint.attach(state, 50.0, actors)
	check(state.map_nodes.size() == 7 and state.enemies.size() == 1, "level constructs nodes and resident through character factory without world")
	check(not level.activate_node(state.node.id), "standalone activation cannot bypass range and timer")
	var deaths := preload("res://full_game/death_system.gd").new()
	deaths.bind(state, actors)
	var victim: Dictionary = state.enemies[0]
	deaths.defeat_enemy(victim, 0)
	var next_id: int = state.next_id
	deaths.defeat_enemy(victim, 0)
	check(state.kills == 1 and state.fragments.size() == 1 and state.next_id == next_id,
		"death transaction removes actor and grants exactly one drop without a world")


func _restoration_contracts() -> void:
	var world := Run.new()
	world.new_run(1501)
	world.choose_starter(0)
	var request := Run.EnemyConfig.spawn({"pos": Vector2.ZERO, "boss": false,
		"elite": false, "archetype": "scraper"}, 1, "crown")
	var enemy := world.characters.create_enemy(request)
	world.data.restored.append({"pos": Vector2.ZERO, "id": 0, "radius": 10.0})
	var payload := Repository.Codec.payload(world.data, world.data, world.profile, world.settings)
	var original := world.data.duplicate(true)
	check(world._prepare_saved_payload(payload), "protected-area restoration prepares a valid detached candidate")
	check(world.data == original, "candidate settlement never edits live actors or drops")
	check(payload.run.kills == 1 and payload.checkpoint.kills == 1
		and payload.run.fragments.size() == 1, "run and checkpoint each settle protected occupant once")
	check(world._prepare_saved_payload(payload) and payload.run.kills == 1
		and payload.run.fragments.size() == 1, "repeated candidate preparation cannot grant duplicate rewards")
	check(world.characters.find_enemy(int(enemy.id)) == enemy, "live occupant remains until candidate publication")
	var legacy := Repository.Codec.payload(original, {}, world.profile, world.settings)
	legacy.run.restored = []
	for actor in legacy.run.enemies:
		for key in ["archetype", "ai_state", "combo", "turn", "threat_id", "bands", "color_order",
			"age", "attack", "attack_pos", "attack_from", "facing", "clean_warn", "recovery_left"]:
			actor.erase(key)
	check(world._prepare_saved_payload(legacy), "legacy missing additive actor fields normalize before attachment")
	world.data = legacy.run
	world.advance(0.1)
	check(world.data.enemies.all(func(e): return e.has("ai_state") and e.has("attack_from")),
		"migrated complete actors tick without repeated initialization")
	var generation: int = world.paint_system.space.generation
	world.data = world.data.duplicate(true)
	check(world.paint_system.space.generation > generation, "same-seed whole-state replacement invalidates geometry")
