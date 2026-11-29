extends Node3D
const StartupTrace = preload("res://full_game/startup_trace.gd")
const C = preload("res://full_game/catalog.gd")
const ActorBridge = preload("res://full_game/paint_actor_bridge.gd")
const State = preload("res://full_game/paint_state.gd")
const BurstVisual = preload("res://full_game/paint_burst_visual.gd")
const DecorDyeView = preload("res://full_game/decor_dye_view.gd")
const Stele = preload("res://full_game/stele.gd")
const Seasons = preload("res://full_game/planet_seasons.gd")
var world: Node3D
var identity := ""
var generation := -1
var instances: Dictionary = {}
var textures: Dictionary = {}
var particles: Array[MeshInstance3D] = []
signal actor_query_detached(provider: Callable)
var actor_bridge: RefCounted
var burst_visual := BurstVisual.new()
var decor_dye := DecorDyeView.new()


func setup(owner_world: Node3D) -> void:
	var _startup_span := StartupTrace.scope("paint_view.gd:setup")
	world = owner_world
	actor_bridge = ActorBridge.new(world)
	add_child(burst_visual)
	burst_visual.setup(world.style)


func update() -> void:
	var _startup_span := StartupTrace.scope("paint_view.gd:update")
	var run: RefCounted = world.read_model
	if run.data.is_empty():
		return
	if identity != run.surfaces.identity or generation != int(run.surfaces.generation):
		_rebuild(run.surfaces)
	_update_surfaces(run)
	var active_bodies: Dictionary = {}
	_clear_friendly_dye(run.data)
	for actor in actor_bridge.actors():
		var id := str(int(actor.id))
		active_bodies[id] = true
		var record: Dictionary = run.data.paint.bodies.get(id, {"colors": {}, "revision": -1})
		var texture := _texture("body:" + id, record, Vector2i(State.BODY_SIZE, State.BODY_SIZE))
		var material: ShaderMaterial = actor.sprite.material_override
		material.set_shader_parameter("local_dye", texture)
		material.set_shader_parameter("use_local_dye", true)
		var point: Vector2 = State.Coordinates.planar(actor.sprite.global_position, run.world_radius)
		material.set_shader_parameter("dye_protected", world.is_restored(point))
	_update_particles(run.data.paint)
	burst_visual.update_bursts(run.data.paint.get("bursts", []), run.data.elapsed, run.settings.low_fx)
	_prune_body_textures(active_bodies)


func _update_surfaces(run: RefCounted) -> void:
	var focus: Vector3 = world.game.player.position
	focus += focus.normalized() * 0.65
	var centre := Vector4(focus.x, focus.y, focus.z, 1.0)
	var activation := _activation_progress(run)
	for id in instances:
		var instance: MeshInstance3D = instances[id]
		instance.visible = world.model_range.contains(
			instance.get_meta("bounds_center"), instance.get_meta("bounds_radius"))
		if not instance.visible:
			continue
		var surface: Dictionary = run.surfaces.surfaces[id]
		var material: ShaderMaterial = instance.material_override
		if surface.kind in ["stele", "rock"]:
			material.set_shader_parameter("stele_focus", centre)
			material.next_pass.set_shader_parameter("stele_focus", centre)
		var record: Dictionary = run.data.paint.surfaces.get(id, {"colors": {}, "revision": -1})
		var size := Vector2i(256, maxi(1, ceili(float(surface.geometry.positions.size()) / 256.0)))
		var texture := _texture(id, record, size)
		material.set_shader_parameter("surface_paint", texture)
		_update_wet(material, id, record, size, run)
		if _is_node_stele(surface):
			material.set_shader_parameter("node_fill_progress", activation.get(int(surface.node), 0.0))


func _clear_friendly_dye(data: Dictionary) -> void:
	var sprites: Array = [world.game.hero.sprite]
	for slot in data.slots:
		var key := "friend_%s_%s" % [slot.id, slot.stage]
		if world.actors.has(key) and world.actors[key].visible:
			sprites.append(world.actors[key].get_meta("sprite"))
	for sprite in sprites:
		var material: ShaderMaterial = sprite.material_override
		if material == null:
			continue
		material.set_shader_parameter("use_local_dye", false)
		material.set_shader_parameter("local_dye", null)


func _is_node_stele(surface: Dictionary) -> bool:
	return surface.kind == "stele" and int(surface.node) >= 0


func _activation_progress(run: RefCounted) -> Dictionary:
	var by_node := {}
	for node in run.data.map_nodes:
		# Older completed or opened runs may not have an activation timer in their save.
		var opened: bool = node.cleared or not node.get("locked", {}).is_empty()
		by_node[int(node.id)] = 1.0 if opened else run.NodeActivation.progress(node)
	return by_node


func _rebuild(space: RefCounted) -> void:
	var _startup_span := StartupTrace.scope("paint_view.gd:_rebuild")
	burst_visual.update_bursts([], 0.0)
	actor_bridge.cached_clock = -1.0
	actor_bridge.cached_actors.clear()
	actor_bridge.images.clear()
	for instance in instances.values():
		instance.queue_free()
	instances.clear()
	textures.clear()
	identity = space.identity
	generation = int(space.generation)
	var tint: Vector3 = Seasons.palette_for(world.read_model.data).meadow_tint
	for id in space.surfaces:
		var surface: Dictionary = space.surfaces[id]
		var instance := MeshInstance3D.new()
		instance.name = id.replace(":", "_")
		instance.mesh = surface.geometry.render_mesh()
		instance.transform = surface.transform
		var bounds: AABB = surface.world_bounds
		instance.set_meta("bounds_center", bounds.get_center())
		instance.set_meta("bounds_radius", bounds.size.length() * 0.5)
		var color: Color = surface.color
		if surface.kind == "tree":
			color *= Color(tint.x, tint.y, tint.z)
		var material: ShaderMaterial = world.style.environment(color).duplicate()
		if surface.kind in ["stele", "rock"]:
			material.shader = preload("res://full_game/stele_surface.gdshader")
			material.next_pass = material.next_pass.duplicate()
			material.set_shader_parameter("node_fill_progress", 0.0 if _is_node_stele(surface) else -1.0)
			material.set_shader_parameter("node_fill_half_size", Vector2(Stele.HALF_WIDTH, Stele.HEIGHT * 0.5))
		material.set_shader_parameter("use_vertex_color", true)
		material.set_shader_parameter("use_surface_paint", true)
		world.style.register_environment(material, instance)
		instance.material_override = material
		add_child(instance)
		instances[id] = instance
	world.sync_environment_restoration()


func _texture(id: String, record: Dictionary, size: Vector2i) -> ImageTexture:
	var known: Dictionary = textures.get(id, {})
	# The snapshot keeps one read-only copy per record until its revision moves.
	if not known.is_empty() and is_same(known.get("record"), record):
		return known.texture
	# Hash also detects loading a different save with the same revision/planet identity.
	var signature := hash(record.colors)
	if not known.is_empty() and known.signature == signature:
		known.record = record
		return known.texture
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for key in record.colors:
		var index := int(key)
		if index < size.x * size.y:
			image.set_pixel(index % size.x, index / size.x, C.COLORS[int(record.colors[key])])
	var texture: ImageTexture
	if known.is_empty():
		texture = ImageTexture.create_from_image(image)
	else:
		texture = known.texture
		texture.update(image)
	textures[id] = {"texture": texture, "signature": signature, "record": record}
	return texture


func _update_wet(mat: ShaderMaterial, id: String, record: Dictionary, size: Vector2i, run: RefCounted) -> void:
	var wet: Dictionary = record.get("wet", {})
	var key := "wet:" + id
	if wet.is_empty():
		if textures.erase(key):
			mat.set_shader_parameter("has_surface_wet", false)
			mat.set_shader_parameter("surface_wet", null)
		return
	var cached: Dictionary = textures.get(key, {})
	var signature: int = cached.get("signature", -1)
	if not is_same(cached.get("source"), wet):
		signature = hash(wet)
	if signature != cached.get("signature", -1):
		var image := Image.create(size.x, size.y, false, Image.FORMAT_RF)
		image.fill(Color(-10, 0, 0))
		for index in wet:
			image.set_pixel(int(index) % size.x, floori(float(index) / size.x), Color(wet[index], 0, 0))
		var map: ImageTexture = cached.get("texture")
		if map == null:
			map = ImageTexture.create_from_image(image)
		else:
			map.update(image)
		textures[key] = {"signature": signature, "texture": map, "source": wet}
		mat.set_shader_parameter("surface_wet", map)
	else:
		cached.source = wet
	mat.set_shader_parameter("has_surface_wet", not run.settings.reduce_flash)
	mat.set_shader_parameter("surface_clock", run.data.elapsed)


func _update_particles(paint: Dictionary) -> void:
	var visible: Array = paint.projectiles.duplicate()
	var stride := 4 if world.read_model.settings.low_fx else 1
	for i in range(0, paint.droplets.size(), stride):
		visible.append(paint.droplets[i])
	while particles.size() < visible.size():
		var instance := MeshInstance3D.new()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		particles.append(instance)
	for i in particles.size():
		particles[i].visible = i < visible.size()
		if i >= visible.size():
			continue
		particles[i].position = visible[i].pos
		var mesh: Mesh = burst_visual.projectile_mesh() if visible[i].has("target") else burst_visual.droplet_mesh()
		particles[i].mesh = mesh
		var velocity: Vector3 = visible[i].velocity
		if velocity.length_squared() > 0.0001:
			particles[i].basis = Basis(Quaternion(Vector3.UP, velocity.normalized()))
		particles[i].material_override = burst_visual.material(C.COLORS[int(visible[i].color)])


func _prune_body_textures(bodies: Dictionary) -> void:
	for id in textures.keys():
		if str(id).begins_with("body:") and not bodies.has(str(id).trim_prefix("body:")):
			textures.erase(id)


func _exit_tree() -> void:
	if is_instance_valid(world):
		actor_query_detached.emit(actor_bridge.trace)
	if actor_bridge != null:
		actor_bridge.cached_actors.clear()
		actor_bridge.images.clear()
		actor_bridge.world = null
