extends RefCounted
## Actual billboard planes and source alpha determine body contacts; no opaque rectangle hits.
const Protection = preload("res://full_game/paint_protection.gd")
var world: Node3D
var images: Dictionary = {}
var cached_clock: Variant = -1.0
var cached_actors: Array = []


func _init(owner_world: Node3D) -> void:
	world = owner_world


func actors(state: Dictionary = {}, include_culled: bool = false) -> Array:
	if state.is_empty():
		state = world.read_model.data
	# Friendly actors neither receive colour nor intercept paint intended for the ground.
	var result: Array = []
	for list in [state.enemies, state.corpses]:
		for entry in list:
			var key := "enemy_%d" % entry.id
			if not entry.has("hp"):
				key = "corpse_%d" % entry.id
			if not world.actors.has(key):
				continue
			var actor: Node3D = world.actors[key]
			if not actor.has_meta("sprite"):
				continue
			var item := {"id": int(entry.id), "sprite": actor.get_meta("sprite"), "immune": Protection.immune(entry)}
			if actor.get_meta("culled", false):
				if not include_culled:
					continue
				item.body = actor
				item.record = entry
				# Includes the largest boss frame, foot offset and portal jump before precise sampling.
				item.center = world.position_on(entry.pos, 1.5)
				item.radius = 6.0
			result.append(item)
	for group in ["full_decoration"]:
		for sprite in world.get_tree().get_nodes_in_group(group):
			if world.is_ancestor_of(sprite) and sprite.has_meta("paint_actor_id"):
				if include_culled or sprite.is_visible_in_tree():
					result.append({"id": int(sprite.get_meta("paint_actor_id")), "sprite": sprite,
						"immune": false, "contactable": sprite.get_parent().is_visible_in_tree()})
	return result


func trace(start: Vector3, end: Vector3, ignored: int) -> Dictionary:
	var stamp: Variant = world.read_model.collision_stamp.call()
	if typeof(cached_clock) != typeof(stamp) or cached_clock != stamp:
		cached_clock = stamp
		cached_actors = actors(world.read_model.collision_provider.call(), true)
		for entry in cached_actors:
			if not entry.has("body"):
				_cache_plane(entry)
	var best: Dictionary = {}
	var distance := INF
	for entry in cached_actors:
		if int(entry.id) == ignored:
			continue
		if Geometry3D.get_closest_point_to_segment(entry.center, start, end).distance_to(entry.center) > entry.radius:
			continue
		if entry.has("body") and not entry.has("inverse"):
			entry.contactable = world.sample_culled_body(entry.body, entry.record)
			_cache_plane(entry)
		var hit := _sprite_hit(entry.sprite, start, end, entry)
		if hit.is_empty() or start.distance_squared_to(hit.position) >= distance:
			continue
		distance = start.distance_squared_to(hit.position)
		hit.actor = entry.id
		hit.immune = entry.immune
		hit.surface = "body:" + str(entry.id)
		best = hit
	return best


func _cache_plane(entry: Dictionary) -> void:
	var sprite: Sprite3D = entry.sprite
	entry.inverse = sprite.global_transform.affine_inverse()
	entry.size = Vector2(sprite.texture.get_size()) / Vector2(sprite.hframes, sprite.vframes)
	entry.center = sprite.global_transform * (Vector3(sprite.offset.x, sprite.offset.y, 0) * sprite.pixel_size)
	var scale_length := sprite.global_basis.get_scale().length()
	entry.radius = Vector2(entry.size).length() * sprite.pixel_size * scale_length * 0.5


func _sprite_hit(sprite: Sprite3D, start: Vector3, end: Vector3, proxy: Dictionary = {}) -> Dictionary:
	if not is_instance_valid(sprite) or sprite.texture == null:
		return {}
	if not proxy.get("contactable", sprite.is_visible_in_tree()):
		return {}
	var inverse: Transform3D = proxy.inverse if proxy.has("inverse") else sprite.global_transform.affine_inverse()
	var a := inverse * start
	var b := inverse * end
	if absf(a.z - b.z) < 0.000001:
		return {}
	var fraction := a.z / (a.z - b.z)
	if fraction < 0 or fraction > 1:
		return {}
	var local := a.lerp(b, fraction) / sprite.pixel_size
	var size: Vector2 = proxy.get("size", Vector2(sprite.texture.get_size()) / Vector2(sprite.hframes, sprite.vframes))
	var bottom := sprite.offset - size * 0.5 if sprite.centered else sprite.offset
	var uv := (Vector2(local.x, local.y) - bottom) / size
	uv.y = 1.0 - uv.y
	if uv.x < 0 or uv.y < 0 or uv.x >= 1 or uv.y >= 1:
		return {}
	if sprite.flip_h:
		uv.x = 1.0 - uv.x
	if sprite.flip_v:
		uv.y = 1.0 - uv.y
	var key := sprite.texture.get_instance_id()
	if not images.has(key):
		var image := sprite.texture.get_image()
		if image.is_compressed():
			image.decompress()
		images[key] = image
	var image: Image = images[key]
	var pixel := Vector2i((Vector2(sprite.frame_coords) + uv) * size)
	pixel = pixel.clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)
	if image.get_pixelv(pixel).a < 0.3:
		return {}
	var normal := sprite.global_basis.z.normalized()
	if normal.dot(end - start) > 0:
		normal = -normal
	return {"position": start.lerp(end, fraction), "normal": normal, "uv": uv,
		"height": size.y * sprite.pixel_size * sprite.global_basis.y.length()}
