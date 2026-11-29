extends SceneTree
## Friendly paint exclusion, permanent cell/save semantics and bounded remains.
const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const State = preload("res://full_game/paint_state.gd")
const Save = preload("res://full_game/paint_save.gd")
const Stamps = preload("res://full_game/paint_stamps.gd")
const Bridge = preload("res://full_game/paint_actor_bridge.gd")
const Splash = preload("res://full_game/splash_frame_fx.gd")
const Frames = preload("res://full_game/splash_frames.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const Death = preload("res://full_game/death_system.gd")
var checks := 0
var failures: Array[String] = []
var atlas_images: Dictionary = {}

class BridgeWorld extends Node3D:
	var actors: Dictionary = {}
	var game: Dictionary = {}
	var read_model: Dictionary = {}

class DecorWorld extends Node3D:
	var static_root := Node3D.new()
	var read_model := {"data": {"elapsed": 1.0}}
	var paint_pages := preload("res://full_game/ground_paint_pages.gd").new()
	var last_paint_settings := 0
	var game := {"radius": 50.0, "planet_material": ShaderMaterial.new()}


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh() -> RefCounted:
	var run := Run.new()
	run.new_run(160011)
	run.data.spawn_clock = 10000.0
	run.data.node.obstacles = []
	return run


func stroke(run: RefCounted, active: bool = false, origin: Vector2 = Vector2(60, 60), color: int = 0) -> Dictionary:
	var source: int = run.data.slots[0].id
	run.paint("bucket", origin, Vector2.UP, color, 24.0, 4.0, 8.0,
		source, active, {"base_reach": 3.0})
	return run.data.effects.back()


func settle(run: RefCounted) -> void:
	for i in 70:
		run.data.elapsed += 0.02
		run._tick_paint(0.02)


func friendly_writes() -> void:
	var run := fresh()
	var friend_id: int = run.data.slots[0].id
	var reward_id: int = -4000000000 - int(run.data.node.id)
	for id in [-1, friend_id, reward_id]:
		State.body(run.paint_system, id, Vector2(0.5, 0.5), 2)
		check(not run.data.paint.bodies.has(str(id)), "direct friendly mask rejected: " + str(id))
		var hit := {"position": Coordinates.position(Vector2.ZERO, run.world_radius),
			"actor": id, "uv": Vector2(0.5, 0.5), "height": 1.5, "immune": false}
		State.apply_hit(run.paint_system, run.paint_system.space, hit, {"color": 2}, 0.35)
		check(not run.data.paint.bodies.has(str(id)), "friendly impact rejected: " + str(id))
	State.body(run.paint_system, 9001, Vector2(0.5, 0.5), 3)
	State.body(run.paint_system, -3000000001, Vector2(0.5, 0.5), 4)
	check(run.data.paint.bodies.has("9001"), "enemy body still accepts local pigment")
	check(run.data.paint.bodies.has("-3000000001"), "ecology still accepts local pigment")
	for id in [-1, friend_id, reward_id]:
		run.data.paint.bodies[str(id)] = {"colors": {"0": 1}, "revision": 1}
	Save.normalize(run.data)
	check(not run.data.paint.bodies.has("-1") and not run.data.paint.bodies.has(str(friend_id)),
		"old player and party masks removed during normalization")
	check(not run.data.paint.bodies.has(str(reward_id)) and run.data.paint.bodies.has("9001"),
		"old reward mask removed without erasing enemy pigment")


func permanent_strokes() -> void:
	for active in [false, true]:
		var run := fresh()
		var effect := stroke(run, active)
		check(effect.paint_life == 0.0, "new ordinary/active snapshot has no paint countdown")
		var animation_life: float = effect.life
		settle(run)
		check(not run.data.ground.is_empty(), "actual ordinary/active contacts leave pigment")
		check(run.data.effects.is_empty() and animation_life > 0.0, "attack animation still finishes")
		var before: Dictionary = run.data.ground.duplicate(true)
		for tile in before.values():
			tile.damage = 0.0
			tile.damage_life = 0.0
		run.data.elapsed += 3600.0
		State.tick_ground(run.paint_system, 3600.0)
		Stamps.prune(run.data)
		check(run.data.ground == before, "one hour ends damage without erasing permanent colour snapshots")
		check(not run.data.paint.stamps.is_empty(), "permanent contact stamp survives pruning")
		var renderer := Splash.new()
		var deposits: Array = renderer._deposits(run.data)
		check(not deposits.is_empty() and deposits[0].deposit_life == 1.0,
			"aged permanent splash retains visible opacity")
		for tile in run.data.ground.values():
			check(tile.life == 0.0, "persisted fresh cell uses zero-life encoding")


func clearing_and_overwrite() -> void:
	var run := fresh()
	var point := Vector2(8.25, 8.25)
	var payload := {"color": 0, "life": 8.0, "damage": 4.0,
		"source": int(run.data.slots[0].id), "round": 0}
	check(State.ground(run.paint_system, point, payload), "ground write accepted")
	payload.color = 2
	check(State.ground(run.paint_system, point, payload) and run.paint_system.sample(point).color == 2,
		"new colour still replaces previous permanent cell")
	State.clear_ground(run.paint_system, point, 1.0)
	check(run.paint_system.sample(point).is_empty(), "enemy clear still removes permanent ground")
	State.ground(run.paint_system, point, payload)
	run.data.restored = [{"id": int(run.data.node.id), "pos": point, "radius": 1.0}]
	State.restore(run.paint_system, run.paint_system.space)
	check(run.paint_system.sample(point).is_empty(), "node restoration still removes permanent ground")
	check(not State.ground(run.paint_system, point, payload), "restored ground rejects new pigment")
	run.data.restored = []
	stroke(run)
	settle(run)
	run.data.planet_won = true
	check(Fixture.enter_portal(run), "the portal uses the existing travel transaction")
	check(run.data.ground.is_empty() and run.data.paint.get("stamps", {}).is_empty(),
		"new planet resets previous planet pigment")


func saved_legacy_pigment() -> void:
	var run := fresh()
	var effect := stroke(run)
	run.data.elapsed += 0.2
	run._tick_paint(0.2)
	var payload: Dictionary = Run.SaveRepository.Codec.payload(run.data, run.data, run.profile, run.settings)
	for state in [payload.run, payload.checkpoint]:
		for tile in state.ground.values():
			tile.life = 0.01
			tile.erase("damage_life")
		for stamp in state.paint.get("stamps", {}).values():
			stamp.paint_life = 8.0
		for old_effect in state.effects:
			old_effect.paint_life = 8.0
		state.paint.bodies["-1"] = {"colors": {"0": 1}, "revision": 1}
		state.paint.bodies[str(state.slots[0].id)] = {"colors": {"0": 2}, "revision": 1}
	var visual_life: float = payload.run.effects[0].life
	var visual_age: float = payload.run.effects[0].age
	check(run.valid_save(payload), "finite historical pigment remains valid before migration")
	check(run._prepare_saved_payload(payload), "old run and checkpoint migrate through guarded load path")
	for state in [payload.run, payload.checkpoint]:
		check(state.effects[0].paint_life == 0.0, "old released paint lifetime retired")
		check(state.effects[0].life == visual_life and state.effects[0].age == visual_age,
			"migration preserves in-flight animation lifetime and age")
		check(not state.paint.bodies.has("-1") and not state.paint.bodies.has(str(state.slots[0].id)),
			"run/checkpoint no longer retain friendly masks")
		for tile in state.ground.values():
			check(tile.life == 0.0, "nearly expired historical ground becomes permanent")
			check(is_equal_approx(float(tile.damage_life), 0.01), "old ground damage keeps its remaining time")
		for stamp in state.paint.get("stamps", {}).values():
			check(stamp.paint_life == 0.0, "historical deposited stamp becomes permanent")
	var encoded: Variant = Run.SaveRepository.Codec.encode(payload)
	var restored: Dictionary = Run.SaveRepository.Codec.decode(JSON.parse_string(JSON.stringify(encoded)))
	check(run.valid_save(restored), "zero-life cells and stamps survive JSON validation round trip")
	var malformed: Dictionary = payload.duplicate(true)
	malformed.run.effects[0].paint_life = -1.0
	check(not run._prepare_saved_payload(malformed), "invalid negative lifetime is rejected before migration")
	check(effect.paint_life == 0.0, "migration leaves original live release detached")


func damage_duration() -> void:
	var run := fresh()
	var point := Vector2(8.25, 8.25)
	var payload := {"color": 0, "life": 0.0, "damage": 4.0,
		"source": int(run.data.slots[0].id), "round": 0}
	State.ground(run.paint_system, point, payload)
	State.tick_ground(run.paint_system, 7.9)
	check(run.paint_system.sample(point).damage == 4.0, "ground still damages before eight seconds")
	State.tick_ground(run.paint_system, 0.2)
	var tile: Dictionary = run.paint_system.sample(point)
	check(tile.damage == 0.0 and tile.damage_life == 0.0 and tile.life == 0.0,
		"eight-second damage expires while permanent colour stays")
	State.ground(run.paint_system, point, payload)
	check(run.paint_system.sample(point).damage_life == 8.0, "repainting starts a fresh eight-second damage window")
	State.tick_ground(run.paint_system, 3.0)
	var record: Dictionary = Run.SaveRepository.Codec.payload(run.data, {}, run.profile, run.settings)
	check(run._prepare_saved_payload(record), "independent remaining damage lifetime passes guarded load")
	check(record.run.ground["16,16"].damage_life == 5.0, "loading does not restart an existing damage timer")
	run.data = record.run.duplicate(true)
	State.tick_ground(run.paint_system, 5.0)
	check(run.paint_system.damaging_cells.is_empty() and run.data.ground["16,16"].damage == 0.0,
		"reattached damage clock expires and leaves the active set")
	State.ground(run.paint_system, point, payload)
	State.ground(run.paint_system, point, {"color": 2, "damage": 0.0, "source": 1, "round": 0})
	check(run.paint_system.damaging_cells.is_empty(), "harmless overpaint cancels the old clock")
	var old: Dictionary = record.duplicate(true)
	old.run.ground["16,16"].erase("damage_life")
	old.run.ground["16,16"].wet_at = -3.0
	check(run._prepare_saved_payload(old) and old.run.ground["16,16"].damage_life == 5.0,
		"older zero-life ground infers damage remainder from saved wet timestamp")
	old = record.duplicate(true)
	old.run.ground["16,16"].erase("damage_life")
	old.run.ground["16,16"].erase("wet_at")
	check(run._prepare_saved_payload(old) and old.run.ground["16,16"].damage_life == 8.0,
		"legacy record without any timing metadata gets explicit eight-second fallback")
	for invalid in [-1.0, 8.01, NAN]:
		var malformed: Dictionary = record.duplicate(true)
		malformed.run.ground["16,16"].damage_life = invalid
		check(not run._prepare_saved_payload(malformed), "invalid damage remainder is rejected before normalization")


func corpse_limit() -> void:
	var run := fresh()
	var ids: Array = []
	for i in 15:
		var enemy: Dictionary = run.characters.create_enemy({"archetype": "scraper",
			"pos": Vector2(40, 40), "health": 24.0, "boss": false, "elite": false})
		ids.append(int(enemy.id))
		run.defeat_enemy(enemy, 0)
	check(Death.MAX_CORPSES == 10 and run.data.corpses.size() == 10, "corpse count is bounded at ten")
	check(int(run.data.corpses[0].id) == ids[5] and int(run.data.corpses[-1].id) == ids[-1],
		"oldest remains leave first while latest ten stay")
	check(run.data.kills == 15 and run.data.fragments.size() == 15,
		"remains limit does not cancel kill or fragment rewards")
	var last: Dictionary = run.data.corpses.back()
	run.data.elapsed += 1.0
	check(is_equal_approx(Death.opacity(last, run.data.elapsed), 0.5), "half opacity after one second")
	run.data.elapsed += 1.0
	check(Death.opacity(last, run.data.elapsed) == 0.0 and run.collision_snapshot().corpses.is_empty(),
		"expired remains no longer intercept paint while retaining their ecology records")
	var payload: Dictionary = Run.SaveRepository.Codec.payload(run.data, {}, run.profile, run.settings)
	for i in 5:
		var corpse: Dictionary = payload.run.corpses.back().duplicate(true)
		payload.run.next_id = int(payload.run.next_id) + 1
		corpse.id = int(payload.run.next_id)
		payload.run.corpses.append(corpse)
	payload.checkpoint = payload.run.duplicate(true)
	var newest: int = payload.run.corpses[-1].id
	payload.checkpoint.corpses[-1].erase("died_at")
	check(run.valid_save(payload), "historical fifteen-corpse save remains accepted before migration")
	check(run._prepare_saved_payload(payload), "historical remains migrate through guarded load path")
	for state in [payload.run, payload.checkpoint]:
		check(state.corpses.size() == 10 and int(state.corpses[-1].id) == newest,
			"old run/checkpoint keep latest ten remains")
		check(state.kills == 15 and state.fragments.size() == 15,
			"old remains trimming leaves settled kills and drops intact")
	check(Death.opacity(payload.run.corpses[-1], payload.run.elapsed) == 0.0
		and Death.opacity(payload.checkpoint.corpses[-1], payload.checkpoint.elapsed) == 1.0,
		"load preserves an expired corpse and starts one fade for legacy remains")


func final_alpha(effect: Dictionary, point: Vector2) -> float:
	var id := Frames.asset(effect)
	var entry: Dictionary = Frames.config.assets[id]
	if not atlas_images.has(id):
		var texture: Texture2D = load(entry.atlas)
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		atlas_images[id] = image
	var uv := Frames.uv(effect, point, id)
	if uv.x < 0 or uv.y < 0 or uv.x >= 1 or uv.y >= 1:
		return 0.0
	var frame := int(entry.end_frame)
	var cell := Vector2(frame % int(entry.columns), frame / int(entry.columns))
	var pixel := Vector2i((cell + uv) * Vector2(entry.frame_size[0], entry.frame_size[1]))
	var image: Image = atlas_images[id]
	return image.get_pixelv(pixel.clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)).a


func has_transparent_overlap(old: Dictionary, later: Dictionary) -> bool:
	for cell in old.cells:
		if not later.cells.has(cell):
			continue
		for y in [-0.2, -0.1, 0.0, 0.1, 0.2]:
			for x in [-0.2, -0.1, 0.0, 0.1, 0.2]:
				var point: Vector2 = cell + Vector2(x, y)
				if final_alpha(old, point) > 0.25 and final_alpha(later, point) < 0.025:
					return true
	return false


func stamp_ownership() -> void:
	var run := fresh()
	var empty := stroke(run)
	empty.cells.clear()
	settle(run)
	check(not run.data.paint.stamps.has(empty.stamp_id), "completed empty stroke releases its stamp")
	for i in 30:
		stroke(run, false, Vector2(60, 60), i % 6)
		settle(run)
		check(run.data.paint.stamps.size() == mini(2, i + 1), "only newest two same-position layers stay after cast " + str(i))
		check(exact_layer_references(run.data), "incremental stamp cells match two-layer authority after cast " + str(i))
	check(run.data.ground.values().all(func(tile): return int(tile.color) == 29 % 6),
		"newest colour remains authoritative after repeated same-position casts")
	run = fresh()
	var first := stroke(run, false, Vector2(60, 60), 0)
	settle(run)
	var second := stroke(run, false, Vector2(60.5, 60), 2)
	settle(run)
	Stamps.prune(run.data)
	check(run.data.paint.stamps.size() == 2, "partly uncovered older colour keeps its referenced stamp")
	var renderer := Splash.new()
	var deposits: Array = renderer._deposits(run.data)
	var merged := {}
	for deposit in deposits:
		var id: String = deposit.stamp_id
		if not merged.has(id):
			merged[id] = deposit.duplicate()
			merged[id].cells = []
		for point in deposit.cells:
			if not merged[id].cells.has(point):
				merged[id].cells.append(point)
	check(merged.size() == 2 and merged.has(first.stamp_id) and merged.has(second.stamp_id),
		"both authoritative stamps remain drawable across their bottom/top batches")
	check(deposits_match_layers(run.data, deposits), "render batches exactly match every local layer with at most two per cell")
	if merged.has(first.stamp_id) and merged.has(second.stamp_id):
		check(has_transparent_overlap(merged[first.stamp_id], merged[second.stamp_id]),
			"real later atlas has transparent holes above still-referenced older pigment")
	check(run.data.ground.values().any(func(tile): return tile.stamp_id == first.stamp_id),
		"older visible layer retains actual ground ownership")
	check(run.data.ground.values().any(func(tile): return tile.stamp_id == second.stamp_id),
		"newer visible layer retains actual ground ownership")
	State.clear_ground(run.paint_system, Vector2(60, 60), 20.0)
	Stamps.prune(run.data)
	check(run.data.ground.is_empty() and run.data.paint.stamps.is_empty(),
		"explicit clearing releases both referenced layers and never leaves stale snapshots")


func deposits_match_layers(data: Dictionary, deposits: Array) -> bool:
	var expected := {}
	for key in data.ground:
		var layers: Array = data.ground[key].layers
		for i in layers.size():
			if layers[i].has("stamp_id"):
				expected[key + ":" + str(i)] = layers[i].stamp_id
	var found := {}
	var counts := {}
	for deposit in deposits:
		for point in deposit.cells:
			var key := "%d,%d" % [floori(point.x * 2.0), floori(point.y * 2.0)]
			var index := key + ":" + str(deposit.layer)
			if found.has(index) or expected.get(index, "") != deposit.stamp_id:
				return false
			found[index] = true
			counts[key] = int(counts.get(key, 0)) + 1
			if counts[key] > 2:
				return false
	return found.size() == expected.size()


func exact_layer_references(data: Dictionary) -> bool:
	var actual := {}
	for id in data.paint.get("stamps", {}):
		for point in data.paint.stamps[id].cells:
			var key := "%d,%d" % [floori(point.x * 2.0), floori(point.y * 2.0)]
			if not actual.has(key):
				actual[key] = []
			if id in actual[key]:
				return false
			actual[key].append(id)
	for key in data.ground:
		var tile: Dictionary = data.ground[key]
		if tile.layers.is_empty() or tile.layers.size() > 2:
			return false
		var expected: Array = []
		for layer in tile.layers:
			if layer.has("stamp_id"):
				expected.append(layer.stamp_id)
		var found: Array = actual.get(key, [])
		if expected.size() != found.size() or not expected.all(func(id): return id in found):
			return false
		actual.erase(key)
	return actual.is_empty()


func layer_save_and_migration() -> void:
	var run := fresh()
	var first := stroke(run, false, Vector2(60, 60), 0)
	settle(run)
	var first_snapshot: Dictionary = run.data.paint.stamps[first.stamp_id].duplicate(true)
	var second := stroke(run, false, Vector2(60, 60), 2)
	settle(run)
	var third := stroke(run, false, Vector2(60, 60), 4)
	settle(run)
	Stamps.prune(run.data)
	check(not run.data.paint.stamps.has(first.stamp_id), "third same-cell layer removes the oldest snapshot")
	var ordered: bool = run.data.ground.values().all(func(tile):
		return (tile.layers.size() == 2 and tile.layers[0].stamp_id == second.stamp_id
			and tile.layers[1].stamp_id == third.stamp_id))
	check(ordered, "third coat retains second then third at every covered cell")
	State.tick_ground(run.paint_system, 3.0)
	var saved: Dictionary = Run.SaveRepository.Codec.payload(run.data, {}, run.profile, run.settings)
	var cells := {}
	for id in saved.run.paint.stamps:
		cells[id] = saved.run.paint.stamps[id].cells.duplicate()
	var revision: int = saved.run.paint.stamp_revision
	check(run._prepare_saved_payload(saved), "canonical two-layer save passes guarded read")
	check(saved.run.paint.stamp_revision == revision, "canonical read does not change stamp revision")
	check(saved.run.paint.stamps.keys().all(func(id): return cells[id] == saved.run.paint.stamps[id].cells),
		"canonical read preserves stamp cell order")
	check(saved.run.ground.values().all(func(tile): return tile.damage_life == 5.0),
		"layer save/load does not refresh five-second damage remainder")
	var old: Dictionary = saved.duplicate(true)
	old.run.paint.erase("layers_version")
	old.run.paint.stamps[first.stamp_id] = first_snapshot
	for tile in old.run.ground.values():
		tile.erase("layers")
	check(run.valid_save(old), "unbounded historical visual layers remain accepted before migration")
	check(run._prepare_saved_payload(old), "old visual layers migrate into bounded per-cell references")
	check(old.run.paint.stamps.size() == 2 and not old.run.paint.stamps.has(first.stamp_id),
		"legacy migration keeps latest two referenced coats and prunes oldest")
	check(exact_layer_references(old.run) and old.run.ground.values().all(func(tile): return tile.damage_life == 5.0),
		"legacy layer migration preserves exact clipping and damage remainder")
	var malformed: Dictionary = saved.duplicate(true)
	var key: String = malformed.run.ground.keys()[0]
	malformed.run.ground[key].layers.append(malformed.run.ground[key].layers[0].duplicate())
	check(not run._prepare_saved_payload(malformed), "third persisted cell layer rejected before normalization")
	malformed = saved.duplicate(true)
	malformed.run.paint.stamps[second.stamp_id].cells.append(Vector2(-99.75, -99.75))
	check(not run._prepare_saved_payload(malformed), "canonical orphan stamp cell rejected rather than silently rebuilt")
	stroke(run, false, Vector2(-60, -60), 1)
	settle(run)
	Stamps.prune(run.data)
	check(run.data.paint.stamps.size() >= 3 and exact_layer_references(run.data),
		"two layers are limited per position without deleting distant ground coats")


func plain_layer_boundaries() -> void:
	var run := fresh()
	var point := Vector2(8.25, 8.25)
	var payload := {"color": 0, "life": 0.0, "damage": 4.0,
		"source": int(run.data.slots[0].id), "round": 0}
	for color in [0, 2, 4]:
		payload.color = color
		State.ground(run.paint_system, point, payload)
	var tile: Dictionary = run.paint_system.sample(point)
	check(tile.layers.size() == 2 and tile.layers[0].color == 2 and tile.layers[1].color == 4,
		"unframed pigment also retains only newest two colours")
	check(tile.layers.all(func(layer): return not layer.has("stamp_id")),
		"unframed layer colours do not invent missing atlas references")
	check(Stamps.valid(run.data.paint, run.data.ground), "two unframed coats pass the same save contract")
	State.ground(run.paint_system, point, payload)
	check(run.paint_system.sample(point).layers.size() == 2, "same plain colour does not consume an extra layer")
	State.clear_ground(run.paint_system, point, 1.0)
	check(run.data.ground.is_empty(), "explicit clear removes both plain layers")


func legacy_no_paint() -> void:
	var run := fresh()
	State.ground(run.paint_system, Vector2(8.25, 8.25), {"color": 2, "life": 8.0,
		"damage": 4.0, "source": int(run.data.slots[0].id), "round": 0})
	var payload: Dictionary = Run.SaveRepository.Codec.payload(run.data, run.data, run.profile, run.settings)
	for state in [payload.run, payload.checkpoint]:
		state.erase("paint")
		state.ground["16,16"].erase("layers")
		state.ground["16,16"].erase("damage_life")
		state.ground["16,16"].life = 3.25
	check(run.valid_save(payload), "legacy nonempty ground without any paint block is valid before migration")
	DirAccess.make_dir_recursive_absolute("user://tests")
	var repository := Run.SaveRepository.new()
	repository.path = "user://tests/paint-retention-no-paint.json"
	check(repository.write(payload), "write real legacy no-paint payload for isolated load")
	var loaded := Run.new()
	loaded.save_path = repository.path
	check(loaded.load_game(), "actual repository loads no-paint run and checkpoint with existing ground")
	if loaded.data.is_empty():
		return
	for state in [loaded.data, loaded.checkpoint]:
		var tile: Dictionary = state.ground["16,16"]
		check(state.paint.layers_version == 1 and tile.layers.size() == 1,
			"legacy no-paint ground receives canonical one-layer metadata")
		check(int(tile.layers[0].color) == 2 and tile.life == 0.0 and tile.damage_life == 3.25,
			"no-paint migration preserves original colour and damage remainder")
	var revision: int = loaded.data.paint.stamp_revision
	check(loaded.save_game() and loaded.load_game(), "migrated no-paint payload saves and reloads normally")
	check(loaded.data.paint.stamp_revision == revision and loaded.data.ground["16,16"].damage_life == 3.25,
		"second no-paint read does not rebuild layers or refresh damage")
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = repository.path + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func plane(parent: Node3D, z: float, texture: Texture2D) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.pixel_size = 1.0
	sprite.position.z = z
	parent.add_child(sprite)
	return sprite


func friendly_trace() -> void:
	var fixture := BridgeWorld.new()
	root.add_child(fixture)
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var texture := ImageTexture.create_from_image(image)
	var hero := plane(fixture, 1.0, texture)
	var friend := Node3D.new()
	fixture.add_child(friend)
	friend.set_meta("sprite", plane(friend, 0.5, texture))
	var enemy := Node3D.new()
	fixture.add_child(enemy)
	enemy.set_meta("sprite", plane(enemy, -1.0, texture))
	fixture.game = {"hero": {"sprite": hero}}
	fixture.actors = {"friend_101_1": friend, "enemy_201": enemy}
	var data := {"enemies": [{"id": 201, "hp": 10.0}], "corpses": [],
		"slots": [{"id": 101, "stage": 1, "species": "fox"}], "node": {"id": 0}}
	fixture.read_model = {"data": data, "collision_stamp": func(): return 1,
		"collision_provider": func(): return data}
	await process_frame
	var bridge := Bridge.new(fixture)
	var candidates: Array = bridge.actors(data)
	check(candidates.size() == 1 and candidates[0].id == 201,
		"player and starlings are absent from pigment collision candidates")
	var hit: Dictionary = bridge.trace(Vector3(0, 0, 2), Vector3(0, 0, -2), 999)
	check(not hit.is_empty() and hit.actor == 201, "paint passes through two friends to the enemy behind")
	fixture.queue_free()
	await process_frame


func incremental_decor() -> void:
	var fixture := DecorWorld.new()
	fixture.add_child(fixture.static_root)
	var spring := Node3D.new()
	spring.name = "SpringDecor"
	fixture.static_root.add_child(spring)
	var mesh := MeshInstance3D.new()
	mesh.name = "SpringDecorMesh"
	var material := ShaderMaterial.new()
	material.shader = preload("res://full_game/spring_decor.gdshader")
	mesh.material_override = material
	spring.add_child(mesh)
	fixture.game.planet_material.shader = preload("res://full_game/ground.gdshader")
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	var pages := Texture2DArray.new()
	pages.create_from_images([image])
	fixture.paint_pages.texture = pages
	fixture.game.planet_material.set_shader_parameter("ground_pages", pages)
	var projection := preload("res://full_game/decor_dye_view.gd").new()
	projection.update(fixture)
	check(material.get_shader_parameter("ground_pages") == pages,
		"decor reads canonical ground pages")
	fixture.read_model.data.elapsed = 2.0
	projection.update(fixture)
	check(material.get_shader_parameter("ground_pages") == pages
		and is_equal_approx(float(material.get_shader_parameter("paint_clock")), 2.0),
		"unchanged binding reuses pages and tracks the paint clock")
	fixture.free()


func execute() -> void:
	incremental_decor()
	friendly_writes()
	permanent_strokes()
	clearing_and_overwrite()
	saved_legacy_pigment()
	damage_duration()
	corpse_limit()
	stamp_ownership()
	layer_save_and_migration()
	plain_layer_boundaries()
	legacy_no_paint()
	await friendly_trace()
	print("Paint retention: ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
