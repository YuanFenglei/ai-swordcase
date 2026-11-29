extends SceneTree
## Real formal-scene frame feedback, with isolated saves and actual brush contacts.
const Frames = preload("res://full_game/splash_frames.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")
const Run = preload("res://full_game/game_world.gd")
const SaveEffects = preload("res://full_game/save_effects.gd")
const Stamps = preload("res://full_game/paint_stamps.gd")
const AUTONOMOUS_SPECIES := ["fox", "bird", "squirrel", "ray"]
var game
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var atlas_images: Dictionary = {}
var layer_pixel_probe: Dictionary = {}
var two_layer_save_probe: Dictionary = {}
var folder := "res://full_game/art/颜料攻击/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	if OS.get_cmdline_user_args().has("--isolated-report"):
		folder = "user://tests/splash_frames/"
		DirAccess.make_dir_recursive_absolute(folder)
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fixture(species: String = "fox") -> Dictionary:
	game.ui_action("new_run", {"seed": 111052})
	game.run.choose_starter(0)
	game.hud._resume()
	game.run.data.elapsed = 10.0
	game.run.data.spawn_clock = 10000.0
	game.run.data.node.obstacles = []
	game.run.data.enemies = []
	game.run.data.slots = [game.run.instance(species)]
	game.run.data.slots[0].ai.pos = Vector2(-0.6, -0.5)
	game.run.data.slots[0].ai.state = "attack"
	game.run.data.facing = Vector2.UP
	game._restore_position()
	game.update_camera(0, true)
	game.world.tick()
	game.refresh_ui()
	return game.run.data.slots[0]


func release(brush: String, variant: int = 0, active: bool = false) -> Dictionary:
	var slot: Dictionary = game.run.data.slots[0]
	game.run.paint(brush, slot.ai.pos, Vector2.UP, int(C.SPECIES[slot.species].color),
		24, 4, 8, int(slot.id), active, {"base_reach": 3.0, "target_distance": 2.6})
	var effect: Dictionary = game.run.data.effects.back()
	effect.visual_variant = variant
	game.run.data.paint.stamps[effect.stamp_id].visual_variant = variant
	return effect


func advance(seconds: float) -> void:
	var steps := maxi(1, ceili(seconds * 120.0))
	for i in steps:
		game.run.data.elapsed += seconds / steps
		game.run._tick_paint(seconds / steps)
		Stamps.prune(game.run.data)
	game.world.tick()
	game.refresh_ui()


func assets() -> void:
	var masks := preload("res://full_game/art/颜料攻击/ground_masks.png").get_image()
	masks.convert(Image.FORMAT_L8)
	var ids: Array = Frames.config.assets.keys()
	ids.sort()
	for id in ids:
		var entry: Dictionary = Frames.config.assets[id]
		var texture: Texture2D = load(entry.atlas)
		check(texture != null, id + " loads from formal resources")
		check(FileAccess.get_sha256(entry.atlas) == entry.sha256, id + " source bytes preserved")
		check(texture.get_size() == Vector2(entry.columns * entry.frame_size[0],
			entry.rows * entry.frame_size[1]), id + " atlas grid matches pixels")
		check(entry.end_frame < entry.frame_count, id + " cutoff inside atlas")
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var index := ids.find(id)
		var origin := Vector2i(index % 2 * 1024, floori(index / 2.0) * 512)
		var mask := masks.get_region(Rect2i(origin, image.get_size())).get_data()
		var rgba := image.get_data()
		var identical := true
		for pixel in mask.size():
			if mask[pixel] != rgba[pixel * 4 + 3]:
				identical = false
				break
		check(identical, id + " all ground mask pixels match original atlas alpha")
		for f in entry.source_frame_rgba_sha256.size():
			var rect := Rect2i((f % int(entry.columns)) * int(entry.frame_size[0]),
				(f / int(entry.columns)) * int(entry.frame_size[1]), entry.frame_size[0], entry.frame_size[1])
			var context := HashingContext.new()
			context.start(HashingContext.HASH_SHA256)
			context.update(image.get_region(rect).get_data())
			check(context.finish().hex_encode() == entry.source_frame_rgba_sha256[f],
				id + " packed frame pixels unchanged " + str(f))
	for brush in Frames.config.pools:
		fixture()
		var effect := release(brush)
		for variant in Frames.config.pools[brush].size():
			effect.visual_variant = variant
			var id := Frames.asset(effect)
			for age in [0.0, 0.10, 0.25, 0.62, 0.90, 1.049]:
				effect.age = age
				check(Frames.frame(effect, id) >= 0 and Frames.frame(effect, id) <=
					int(Frames.config.assets[id].end_frame), brush + " frame is bounded " + str(age))
		check(Frames.asset(effect) == Frames.asset(effect.duplicate(true)), brush + " stable snapshot selection")


func release_and_save() -> void:
	# Lion still ships the rotating legacy fan pool. Starter spray snapshots have their own regression.
	var slot := fixture("lion")
	var variants: Array[String] = []
	var rng_state: int = game.run.rng.state
	for i in 4:
		game.run.combat.release_brush(slot, Vector2.UP, slot.ai.pos + Vector2.UP * 2)
		variants.append(Frames.asset(game.run.data.effects.back()))
	check(variants[0] != variants[1] and variants[0] == variants[3], "fan cycles three distinct atlases")
	check(game.run.rng.state == rng_state, "visual variation consumes no gameplay RNG")
	game.run.data.effects = [game.run.data.effects.back()]
	advance(0.28)
	var expected: Dictionary = game.run.data.effects[0].duplicate(true)
	check(game.run.save_game(), "save actual in-flight brush")
	var resumed := Run.new()
	resumed.save_path = game.run.save_path
	check(resumed.load_game(), "load actual in-flight brush")
	check(resumed.data.effects[0].visual_variant == expected.visual_variant, "load retains selected variant")
	check(Frames.frame(resumed.data.effects[0], Frames.asset(expected)) ==
		Frames.frame(expected, Frames.asset(expected)), "load retains frame clock")
	var old := expected.duplicate(true)
	old.erase("visual_variant")
	check(SaveEffects.brush(old), "old saves without cosmetic field remain valid")
	old.visual_variant = -1
	check(not SaveEffects.brush(old), "negative cosmetic field rejected")
	old.visual_variant = "bad"
	check(not SaveEffects.brush(old), "non-numeric cosmetic field rejected")
	var frozen: Dictionary = game.run.data.duplicate(true)
	game.run.data.panel = "pause"
	game.run.tick(1.0)
	game.run.data.panel = ""
	check(frozen == game.run.data, "pause freezes the shared frame/contact clock")
	advance(0.85)
	check(game.run.data.effects.is_empty(), "completed attack is absent from active effects")
	check(game.run.save_game() and resumed.load_game(), "save/load after attack preserves retained dye")
	for id in game.run.data.paint.stamps:
		var a: Dictionary = resumed.data.paint.stamps[id]
		var b: Dictionary = game.run.data.paint.stamps[id]
		check(Frames.asset(a) == Frames.asset(b) and a.pos == b.pos and a.direction == b.direction
			and is_equal_approx(a.started, b.started) and a.mods == b.mods,
			"retained frame snapshot survives after attack expires")
	var invalid: Dictionary = game.run.data.duplicate(true)
	invalid.ground.values()[0].stamp_id = "unknown"
	check(not game.run.PaintSave.valid(invalid), "orphan paint-stamp references rejected")


func contacts() -> void:
	for brush in Frames.config.pools:
		fixture()
		var effect := release(brush)
		var target: Vector2 = effect.cells[effect.cells.size() / 2]
		var enemy := Run.ActorFactory.enemy(99101, {"archetype": "scraper", "pos": target,
			"health": 1000.0, "boss": false, "elite": false}, Vector2.ZERO)
		enemy.grace = 0.0
		enemy.entering = false
		enemy.ai_state = "approach"
		game.run.data.enemies = [enemy]
		advance(0.08)
		check(game.run.data.ground.is_empty(), brush + " no paint before release")
		check(enemy.hp == 1000.0, brush + " no premature damage")
		advance(0.62)
		check(enemy.hp == 976.0, brush + " one actual damage transaction")
		check(not game.run.data.ground.is_empty(), brush + " retained colour reaches actual scene")
		var state: Dictionary = game.run.data.duplicate(true)
		var rng_state: int = game.run.rng.state
		game.world.tick()
		game.run.settings.low_fx = true
		game.run.settings.reduce_flash = true
		game.world.tick()
		check(game.run.data == state and game.run.rng.state == rng_state,
			brush + " rendering and low FX never alter authoritative state")
		var pages = game.world.paint_pages
		check(pages.strokes.slots.has(effect.stamp_id), brush + " has an atlas descriptor")
		var count: int = pages.uploads
		game.world.tick()
		check(count == pages.uploads, brush + " pause reuses control pages")
		advance(0.40)
		check(game.run.data.effects.is_empty(), brush + " attack finishes without retaining an action")
		check(pages.strokes.slots.has(effect.stamp_id), brush + " deposited frame remains visible")
		check(not game.run.data.ground.is_empty(), brush + " deposited colour outlives flying effect")
	fixture()
	game.world.tick()
	check(game.world.brush_fx.frames.flight.sprites.all(func(sprite): return not sprite.visible),
		"new run clears flying paint")
	check(game.run.data.paint.get("stamps", {}).is_empty(), "new run clears retained frame snapshots")
	var effect := release("bucket")
	game.run.data.effects.clear()
	Stamps.prune(game.run.data)
	check(game.run.data.paint.stamps.is_empty(), "unused snapshots are reclaimed")
	check(effect.has("stamp_id"), "released stroke is linked to its cosmetic snapshot")


func pixels(brush: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	var shown := root.get_texture().get_image()
	var waves: Array = game.world.brush_fx.frames.nodes.values().filter(func(node): return node.visible)
	for node in waves:
		node.hide()
	game.planet_material.set_shader_parameter("paint_grid_half", 0)
	await process_frame
	RenderingServer.force_draw(false)
	var hidden := root.get_texture().get_image()
	var changed := 0
	for y in range(200, root.size.y - 150):
		for x in range(20, root.size.x - 100):
			var a := shown.get_pixel(x, y)
			var b := hidden.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.05:
				changed += 1
	check(changed > 20 and changed < 25000, brush + " GPU frame changes bounded scene pixels: " + str(changed))
	game.planet_material.set_shader_parameter("paint_grid_half", game.world.paint_pages.half_grid)
	for node in waves:
		node.show()


func autonomous() -> void:
	fixture()
	game.run.data.capacity = AUTONOMOUS_SPECIES.size()
	game.run.data.slots = []
	# Visual combat fixtures cover the four fully supplied core pets, independently of reward pools.
	for species in AUTONOMOUS_SPECIES:
		game.run.data.slots.append(game.run.instance(species))
	check(game.run.data.slots.size() == game.run.data.capacity, "automatic combat fixture fills its declared four-pet capacity")
	var enemy := Run.ActorFactory.enemy(99101, {"archetype": "scraper", "pos": Vector2(0, -3),
		"health": 10000.0, "boss": false, "elite": false}, Vector2.ZERO)
	enemy.grace = 0.0
	enemy.entering = false
	enemy.ai_state = "approach"
	enemy.cooldown = 100.0
	enemy.clean = 100.0
	game.run.data.enemies = [enemy]
	game.run.data.next_id = 99102
	game.run.data.invulnerable = 100.0
	var releases := {}
	for i in 360:
		game.run.tick(1.0 / 60.0)
		for effect in game.run.data.effects:
			if effect.get("kind") == "brush":
				releases[int(effect.source)] = true
		if i % 10 == 0:
			game.world.tick()
	for slot in game.run.data.slots:
		check(releases.has(int(slot.id)), slot.species + " autonomously targets and releases actual paint")
	check(enemy.hp < 10000.0, "automatic battle really damages its moving enemy")
	check(not game.run.data.ground.is_empty(), "automatic battle deposits scene paint")
	check(not game.run.data.paint.get("stamps", {}).is_empty(), "automatic battle records frame silhouettes")
	check(game.run.save_game(), "automatic battle can save its active and retained paint")
	if OS.get_cmdline_user_args().has("--record"):
		await record_preview()


func record_preview() -> void:
	var path := ProjectSettings.globalize_path("res://../../_local/攻击反馈/动画帧")
	DirAccess.make_dir_recursive_absolute(path)
	for slot in game.run.data.slots:
		slot.attack_cooldown = 0.0
	for frame in 48:
		for i in 5:
			game.run.tick(1.0 / 60.0)
		game.world.tick()
		game.refresh_ui()
		await process_frame
		if game.paused:
			game.hud._resume()
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		check(image.save_png(path.path_join("%03d.png" % frame)) == OK, "preview frame " + str(frame))


func boundaries() -> void:
	var slot := fixture()
	game.run.data.node.obstacles = [{"pos": slot.ai.pos + Vector2.UP * 1.2, "radius": 0.6}]
	var effect := release("bucket")
	check(not effect.cells.is_empty() and effect.cells.all(func(point):
		return game.run.spatial.line_clear(effect.pos, point)), "released splash excludes obstacle shadows")
	advance(0.70)
	check(game.run.data.ground.values().all(func(tile): return effect.cells.has(tile.pos)),
		"visible deposited cells remain inside the released obstacle mask")
	fixture()
	var first := release("bucket")
	advance(0.70)
	game.run.paint("bucket", first.pos, first.direction, 2, 24, 7, 8, first.source, false, first.mods)
	var second: Dictionary = game.run.data.effects.back()
	check(second.stamp_id != first.stamp_id, "overlapping releases have distinct stable snapshots")
	advance(0.70)
	check(game.run.data.ground.values().all(func(tile): return tile.color == 2 and tile.stamp_id == second.stamp_id),
		"later colour owns overlapping cells and their frame silhouette")
	check(game.run.data.ground.values().all(func(tile):
		return (tile.layers.size() == 2 and tile.layers[0].stamp_id == first.stamp_id
			and tile.layers[1].stamp_id == second.stamp_id and tile.layers[1].color == 2)),
		"second release preserves exactly the older bottom and latest top layer")
	check(game.run.data.paint.stamps.has(first.stamp_id)
		and game.run.data.paint.stamps.has(second.stamp_id), "both retained layers keep their frame snapshots")
	check(game.run.data.ground.values().all(func(tile): return float(tile.damage) == 7.0),
		"latest ground damage replaces earlier damage without stacking")
	check(_stamp_footprints_match() and _visible_layers_bounded(),
		"two-layer references, incremental stamp footprints and visible deposits agree")
	check(game.run.save_game(), "save actual two-layer paint")
	var resumed := Run.new()
	resumed.save_path = game.run.save_path
	check(resumed.load_game(), "load actual two-layer paint")
	check(game.run.data.ground.size() == resumed.data.ground.size()
		and game.run.data.ground.keys().all(func(key): return resumed.data.ground.has(key)),
		"two-layer save/load preserves the exact ground footprint")
	var layer_differences: Array[String] = []
	var payload_differences: Array[String] = []
	var maximum_clock_delta := 0.0
	for key in game.run.data.ground:
		var before: Dictionary = game.run.data.ground[key]
		var after: Dictionary = resumed.data.ground.get(key, {})
		if not _ordered_layers_match(before.layers, after.get("layers", [])):
			layer_differences.append(key)
		if before.size() != after.size():
			payload_differences.append(key + ":fields")
		for field in before:
			if field == "layers":
				continue
			var equal: bool = after.has(field) and before[field] == after[field]
			if field in ["life", "damage_life", "wet_at"] and after.has(field):
				var delta := absf(float(before[field]) - float(after[field]))
				maximum_clock_delta = maxf(maximum_clock_delta, delta)
				equal = delta <= 0.000000001
			if not equal:
				payload_differences.append(key + ":" + field)
	check(layer_differences.is_empty(), "save/load preserves ordered layer IDs and integer-valued colours")
	check(payload_differences.is_empty(), "save/load preserves every top field including latest damage and its remaining time")
	check(absf(float(game.run.data.elapsed) - float(resumed.data.elapsed)) <= 0.000000001
		and game.run.data.paint.layers_version == resumed.data.paint.layers_version
		and game.run.data.paint.stamp_revision == resumed.data.paint.stamp_revision,
		"canonical two-layer load preserves simulation clock, format marker and stamp revision")
	two_layer_save_probe = {"ground_before": game.run.data.ground.size(),
		"ground_after": resumed.data.ground.size(), "layer_differences": layer_differences,
		"payload_differences": payload_differences, "maximum_clock_delta": maximum_clock_delta,
		"clock_tolerance": 0.000000001, "elapsed_before": game.run.data.elapsed,
		"elapsed_after": resumed.data.elapsed, "layers_version_before": game.run.data.paint.layers_version,
		"layers_version_after": resumed.data.paint.layers_version,
		"stamp_revision_before": game.run.data.paint.stamp_revision,
		"stamp_revision_after": resumed.data.paint.stamp_revision}
	var invalid: Dictionary = game.run.data.duplicate(true)
	invalid.ground.values()[0].layers.append(invalid.ground.values()[0].layers[0].duplicate())
	check(not game.run.PaintSave.valid(invalid), "save validation rejects more than two retained layers")
	game.run.paint("bucket", first.pos, first.direction, 1, 24, 2, 8, first.source, false, first.mods)
	var third: Dictionary = game.run.data.effects.back()
	advance(0.70)
	check(game.run.data.ground.values().all(func(tile):
		return (tile.layers.size() == 2 and tile.layers[0].stamp_id == second.stamp_id
			and tile.layers[1].stamp_id == third.stamp_id and tile.color == 1
			and tile.stamp_id == third.stamp_id and float(tile.damage) == 2.0)),
		"third release drops the oldest layer while latest colour and damage remain authoritative")
	check(not game.run.data.paint.stamps.has(first.stamp_id)
		and game.run.data.paint.stamps.has(second.stamp_id) and game.run.data.paint.stamps.has(third.stamp_id),
		"third complete overlap reclaims the first snapshot and keeps the latest two")
	check(_stamp_footprints_match() and _visible_layers_bounded(),
		"third overlap cannot retain or draw a hidden third layer")
	var old_ground: Dictionary = game.run.data.ground.duplicate(true)
	game.run.data.restored = [{"pos": first.pos + Vector2.UP, "radius": 0.8}]
	game.run.paint_system.restore()
	game.world.tick()
	check(game.run.data.ground.size() < old_ground.size(), "restoration removes covered paint cells")
	check(game.run.data.ground.values().all(func(tile):
		return not game.world.is_restored(tile.pos)), "restored area cannot retain frame deposits")
	game.run.data.effects.clear()
	var retained_cells: Array = game.run.data.ground.keys()
	game.run.PaintSystem.State.tick_ground(game.run.paint_system, 20.0)
	game.run.paint_system.tick(0.0)
	game.world.tick()
	check(not retained_cells.is_empty() and game.run.data.ground.keys() == retained_cells,
		"colour survives natural time while restoration still trims its footprint")
	check(game.run.data.ground.values().all(func(tile):
		return float(tile.life) == 0.0 and float(tile.damage) == 0.0 and float(tile.damage_life) == 0.0),
		"colour remains after its independent eight-second ground damage expires")
	check(not game.run.data.paint.stamps.is_empty()
		and not game.world.paint_pages.strokes.slots.is_empty(),
		"permanent dye retains its referenced frame metadata and visible batches")
	game.run.PaintSystem.State.clear_ground(game.run.paint_system, second.pos, 50.0)
	game.run.paint_system.tick(0.0)
	game.world.tick()
	check(game.run.data.ground.is_empty() and game.run.data.paint.stamps.is_empty(),
		"explicit clearing reclaims all unused ground and stamp metadata")
	check(game.world.brush_fx.frames.nodes.is_empty(), "explicit clearing releases visible frame batches")
	partial_layer_holes()


func _ordered_layers_match(before: Array, after: Array) -> bool:
	if before.size() != after.size():
		return false
	for index in before.size():
		var expected: Dictionary = before[index]
		var actual: Dictionary = after[index]
		if expected.size() != actual.size() or not expected.keys().all(func(key): return actual.has(key)):
			return false
		# JSON restores numbers as floats; test their integer values without losing order or IDs.
		if not (actual.color is int or actual.color is float):
			return false
		if floor(float(actual.color)) != float(actual.color) or float(expected.color) != float(actual.color):
			return false
		if expected.get("stamp_id", "") != actual.get("stamp_id", ""):
			return false
	return true


func _deposit_cells(deposits: Array, stamp_id: String) -> Array:
	var result: Array = []
	for effect in deposits:
		if effect.get("stamp_id", "") != stamp_id:
			continue
		for point in effect.cells:
			if not result.has(point):
				result.append(point)
	return result


func _stamp_footprints_match() -> bool:
	var expected := {}
	for tile in game.run.data.ground.values():
		for layer in tile.get("layers", []):
			var id: String = layer.get("stamp_id", "")
			if id == "":
				continue
			if not expected.has(id):
				expected[id] = []
			expected[id].append(tile.pos)
	for id in game.run.data.paint.stamps:
		var cells: Array = game.run.data.paint.stamps[id].cells
		var references: Array = expected.get(id, [])
		if cells.size() != references.size() or not cells.all(func(point): return references.has(point)):
			return false
	return expected.keys().all(func(id): return game.run.data.paint.stamps.has(id))


func _visible_layers_bounded() -> bool:
	var pages = game.world.paint_pages
	for tile in game.run.data.ground.values():
		var cell := Vector2i((Vector2(tile.pos) * 2.0).floor())
		var block := Vector2i((Vector2(cell) / 64.0).floor()) + Vector2i.ONE * int(pages.half_grid)
		var page: Image = pages.pages.get(block.y * 2 * pages.half_grid + block.x)
		if page == null:
			return false
		var control := page.get_pixel(posmod(cell.x, 64), posmod(cell.y, 64))
		var tokens := [int(control.r), int(control.g)]
		var layers := Stamps.layers(tile)
		for i in 2:
			var expected := 0
			if i < layers.size():
				expected = pages.strokes.slots.get(layers[i].get("stamp_id", ""), int(layers[i].color) + 1)
			if tokens[i] != expected:
				return false
	return true


func partial_layer_holes() -> void:
	fixture()
	var first := release("bucket")
	advance(0.70)
	game.run.paint("bucket", first.pos + Vector2(0.75, 0), first.direction, 2, 24, 4, 0,
		first.source, false, first.mods)
	var second: Dictionary = game.run.data.effects.back()
	second.visual_variant = 1
	game.run.data.paint.stamps[second.stamp_id].visual_variant = 1
	advance(0.70)
	check(game.run.data.paint.stamps.has(first.stamp_id)
		and game.run.data.paint.stamps.has(second.stamp_id), "partial overlap retains both referenced colour layers")
	var deposits: Array = game.world.brush_fx.frames._deposits(game.run.data)
	# A stamp can have separate bottom/top batches; assertions use their combined actual footprint.
	var underneath := _deposit_cells(deposits, first.stamp_id)
	var overlap: Array = first.cells.filter(func(point):
		var tile: Dictionary = game.run.sample(point)
		return tile.get("stamp_id", "") == second.stamp_id)
	check(not overlap.is_empty() and not underneath.is_empty()
		and overlap.all(func(point): return underneath.has(point)),
		"retained earlier pigment remains available below later transparent gaps")
	check(_stamp_footprints_match() and _visible_layers_bounded(),
		"partial overlap renders only layers still referenced by each ground cell")
	var hole_found := false
	for point in overlap:
		for offset in [Vector2.ZERO, Vector2(0.125, 0.125), Vector2(-0.125, 0.125),
			Vector2(0.125, -0.125), Vector2(-0.125, -0.125)]:
			var sample: Vector2 = point + offset
			if _last_frame_alpha(first, sample) > 0.5 and _last_frame_alpha(second, sample) < 0.005:
				hole_found = true
				break
		if hole_found:
			break
	check(hole_found, "actual last-frame alpha exposes older retained colour through a newer transparent gap")


func _last_frame_alpha(effect: Dictionary, point: Vector2) -> float:
	var id := Frames.asset(effect)
	var uv := Frames.uv(effect, point, id)
	if uv.x < 0 or uv.y < 0 or uv.x >= 1 or uv.y >= 1:
		return 0.0
	var entry: Dictionary = Frames.config.assets[id]
	if not atlas_images.has(id):
		var texture: Texture2D = load(entry.atlas)
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		atlas_images[id] = image
	var size := Vector2i(entry.frame_size[0], entry.frame_size[1])
	var frame := int(entry.end_frame)
	var origin := Vector2i(frame % int(entry.columns), frame / int(entry.columns)) * size
	var pixel := Vector2i(uv * Vector2(size)).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	return atlas_images[id].get_pixelv(origin + pixel).a


func _double_hole_samples(first: Dictionary, second: Dictionary, third: Dictionary, cells: Array) -> Array:
	var result: Array = []
	# A margin around each probe excludes filtering edges and subpixel projection differences.
	var margin := [Vector2.ZERO, Vector2(0.04, 0), Vector2(-0.04, 0), Vector2(0, 0.04),
		Vector2(0, -0.04), Vector2(0.04, 0.04), Vector2(-0.04, 0.04),
		Vector2(0.04, -0.04), Vector2(-0.04, -0.04)]
	for cell in cells:
		for x in range(-3, 4):
			for y in range(-3, 4):
				var point: Vector2 = cell + Vector2(x, y) * 0.0625
				var clear := true
				for offset in margin:
					if (_last_frame_alpha(first, point + offset) < 0.6
						or _last_frame_alpha(second, point + offset) >= 0.005
						or _last_frame_alpha(third, point + offset) >= 0.005):
						clear = false
						break
				if clear:
					result.append(point)
	return result


func discarded_layer_holes() -> void:
	fixture()
	var first := release("bucket")
	advance(1.20)
	var renderer = game.world.brush_fx.frames
	var first_state: Dictionary = game.run.data.duplicate(true)
	check(game.world.paint_pages.strokes.slots.size() == 1, "old pigment has one descriptor")
	var position: Vector2 = first.pos + Vector2(0.75, 0)
	var newer: Array[Dictionary] = []
	for color in [2, 1]:
		game.run.paint("bucket", position, first.direction, color, 24, 4, 0,
			first.source, false, first.mods)
		var effect: Dictionary = game.run.data.effects.back()
		effect.visual_variant = 1
		game.run.data.paint.stamps[effect.stamp_id].visual_variant = 1
		newer.append(effect)
		advance(1.20)
	var second: Dictionary = newer[0]
	var third: Dictionary = newer[1]
	var retired: Array = first.cells.filter(func(point):
		var tile: Dictionary = game.run.sample(point)
		var layers: Array = tile.get("layers", [])
		return (layers.size() == 2 and layers[0].get("stamp_id", "") == second.stamp_id
			and layers[1].get("stamp_id", "") == third.stamp_id))
	var retained := _deposit_cells(renderer._deposits(game.run.data), first.stamp_id)
	check(not retired.is_empty() and not retained.is_empty()
		and retired.all(func(point): return not retained.has(point)),
		"partially retained old stamp draws none of the cells evicted by two newer layers")
	check(_stamp_footprints_match() and _visible_layers_bounded(), "double-gap fixture keeps exact two-layer footprints")
	var samples := _double_hole_samples(first, second, third, retired)
	check(not samples.is_empty(), "both latest atlas frames have a shared transparent hole over opaque evicted pigment")
	layer_pixel_probe = {"candidate_points": samples.size(), "retired_cells": retired.size()}
	if DisplayServer.get_name() == "headless" or samples.is_empty():
		return
	var hidden_actors: Array[Node3D] = []
	for actor in [game.hero] + game.world.actors.values():
		if actor.visible:
			hidden_actors.append(actor)
			actor.hide()
	var all_state: Dictionary = game.run.data
	var shown: Image = await _probe_image("三层_仅保留最新两层")
	game.planet_material.set_shader_parameter("paint_grid_half", 0)
	var bare: Image = await _probe_image("三层_裸地对照")
	_show_ground(first_state)
	var old_visible: Image = await _probe_image("三层_旧色可见对照")
	var latest_state := all_state.duplicate(true)
	for key in latest_state.ground.keys():
		var tile: Dictionary = latest_state.ground[key]
		tile.layers = tile.layers.filter(func(layer): return layer.stamp_id != first.stamp_id)
		if tile.layers.is_empty():
			latest_state.ground.erase(key)
	_show_ground(latest_state)
	var newest_only: Image = await _probe_image("三层_仅最新两层对照")
	_show_ground(all_state)
	var pixels := _retired_raster_pixels(retired, shown.get_size())
	var positives := 0
	var old_colour_pixels := 0
	var newest_colour_pixels := 0
	var ghosts := 0
	var largest_difference := 0.0
	for pixel in pixels:
		var old_difference := _pixel_difference(old_visible.get_pixelv(pixel), bare.get_pixelv(pixel))
		var new_difference := _pixel_difference(newest_only.get_pixelv(pixel), bare.get_pixelv(pixel))
		if old_difference >= 0.10:
			old_colour_pixels += 1
		if new_difference >= 0.10:
			newest_colour_pixels += 1
		# Positive controls use actual rendered old pigment and actual shared gaps in both newer layers.
		if old_difference < 0.10 or new_difference > 0.02:
			continue
		positives += 1
		var difference := _pixel_difference(shown.get_pixelv(pixel), bare.get_pixelv(pixel))
		largest_difference = maxf(largest_difference, difference)
		if difference > 0.04:
			ghosts += 1
	layer_pixel_probe.merge({"visible_old_pigment_controls": positives,
		"evicted_colour_pixels": ghosts, "maximum_scene_difference": largest_difference,
		"retired_raster_pixels": pixels.size(), "old_only_colour_pixels": old_colour_pixels,
		"newest_only_colour_pixels": newest_colour_pixels, "image_size": shown.get_size(),
		"logical_viewport": game.get_viewport().get_visible_rect().size})
	check(old_colour_pixels >= 3 and newest_colour_pixels >= 3,
		"both GPU controls render real pigment within the evicted cells")
	check(positives >= 3, "GPU double-gap probe has at least three visible old-pigment control pixels")
	check(ghosts == 0, "two transparent retained layers reveal bare planet, never evicted older pigment")
	for actor in hidden_actors:
		actor.show()
	await process_frame


func _show_ground(state: Dictionary) -> void:
	game.run.data = state
	game.world.read_model.capture()
	game.world._build_ground()


func _probe_image(label: String) -> Image:
	# A new or newly visible control must pass through completed render frames before readback.
	for frame in 3:
		await process_frame
		if game.paused:
			game.hud._resume()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := folder + label + ".png"
	check(image.save_png(ProjectSettings.globalize_path(path)) == OK, "GPU pixel control " + label)
	captures.append(path)
	return image


func _retired_raster_pixels(cells: Array, image_size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var visited := {}
	var scale: Vector2 = Vector2(image_size) / game.get_viewport().get_visible_rect().size
	for cell in cells:
		var polygon := PackedVector2Array()
		for corner in [Vector2(-0.25, -0.25), Vector2(0.25, -0.25), Vector2(0.25, 0.25), Vector2(-0.25, 0.25)]:
			polygon.append(game.camera.unproject_position(game.world.position_on(cell + corner)) * scale)
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for corner in polygon:
			bounds = bounds.expand(corner)
		var minimum := Vector2i(bounds.position.floor()).max(Vector2i.ZERO)
		var maximum := Vector2i(bounds.end.ceil()).min(image_size)
		for y in range(minimum.y, maximum.y):
			for x in range(minimum.x, maximum.x):
				var pixel := Vector2i(x, y)
				var center := Vector2(pixel) + Vector2.ONE * 0.5
				if visited.has(pixel) or not Geometry2D.is_point_in_polygon(center, polygon):
					continue
				if not [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].all(func(edge):
					return Geometry2D.is_point_in_polygon(center + edge, polygon)):
					continue
				visited[pixel] = true
				result.append(pixel)
	return result


func _pixel_difference(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
		if game.paused:
			game.hud._resume()
	RenderingServer.force_draw(false)
	var path := folder + label + ".png"
	check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path)) == OK,
		"GPU capture " + label)
	captures.append(path)


func pictures() -> void:
	for brush in Frames.config.pools:
		fixture("fox" if brush == "bucket" else ("bird" if brush == "ring" else "ray"))
		release(brush)
		advance(0.46 if brush == "ring" else 0.76)
		await capture("正式场景_" + brush)
		await pixels(brush)
	fixture()
	release("bucket")
	advance(0.16)
	await capture("扇面_起泼")
	advance(0.25)
	await capture("扇面_飞溅")
	advance(0.70)
	await capture("扇面_留色")
	fixture("squirrel")
	release("circle")
	advance(0.42)
	check(game.world.brush_fx.frames.flight.sprites.any(func(sprite): return sprite.visible),
		"delayed contact has visible flying globule")
	await capture("圆形_飞行")
	root.size = Vector2i(360, 800)
	fixture()
	release("bucket", 1, true)
	advance(0.48)
	game.run.settings.low_fx = true
	game.run.settings.reduce_flash = true
	game.world.tick()
	await capture("窄屏_主动_低特效")


func execute() -> void:
	root.size = Vector2i(540, 960)
	game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/splash_frames.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	assets()
	release_and_save()
	contacts()
	await autonomous()
	boundaries()
	await discarded_layer_holes()
	await pictures()
	var report := {"checks": checks, "failures": failures, "captures": captures,
		"discarded_layer_pixels": layer_pixel_probe,
		"two_layer_save": two_layer_save_probe,
		"autonomous_species": AUTONOMOUS_SPECIES,
		"display": DisplayServer.get_name(), "passed": failures.is_empty(),
		"scope": "Four fully supplied core pets only; reward-pool expansion and other pet assets are outside this fixture. Real formal paint/damage/save clocks and GPU layer controls. Human and mobile acceptance not performed."}
	FileAccess.open(folder + "verification-" + DisplayServer.get_name() + ".json",
		FileAccess.WRITE).store_string(JSON.stringify(report, "\t") + "\n")
	game.queue_free()
	await process_frame
	print("SPLASH_FRAMES ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)
