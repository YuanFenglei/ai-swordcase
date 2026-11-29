extends RefCounted
## Read-only surface FX. Nodes/materials are reused and removed with their events.
const Entry = preload("res://full_game/enemy_entry.gd")
const Warning = preload("res://full_game/art/telegraphs/warning.gdshader")
const Portal = preload("res://full_game/art/telegraphs/portal.gdshader")
const InkSplash = preload("res://full_game/art/telegraphs/ink_splash.gdshader")
const SplashMesh = preload("res://full_game/art/telegraphs/ink_splash.tres")
const Geometry = preload("res://full_game/spatial_geometry.gd")
const SURFACE_HEIGHT := 0.02
var nodes: Dictionary = {}
var wanted: Dictionary = {}


func update(world: Node3D) -> void:
	wanted.clear()
	var data: Dictionary = world.read_model.data
	for i in data.waves.size():
		var wave: Dictionary = data.waves[i]
		if not wave.spawned and data.battle_time >= wave.time:
			var age := clampf(Entry.OPEN_TIME - float(wave.warn), 0.0, Entry.OPEN_TIME)
			portal(
				world, "wave_" + str(i), wave.pos, smoothstep(0.0, Entry.OPEN_TIME, age), age, wave
			)
	for enemy in data.enemies:
		if Entry.emerging(enemy):
			portal(
				world,
				"birth_" + str(enemy.id),
				enemy.pos,
				Entry.aperture(enemy),
				Entry.OPEN_TIME + Entry.age(enemy),
				enemy
			)
		elif float(enemy.get("clean_warn", 0.0)) > 0:
			cleanup(world, enemy)
	for attack in data.get("hazards", []):
		warning(world, "attack_" + str(attack.id), attack, 1.0)
	for effect in data.effects:
		if effect.get("kind", "") == "enemy_trace":
			warning(
				world,
				"trace_" + str(effect.trace.id),
				effect.trace,
				clampf(float(effect.life) / 0.45, 0, 1)
			)
	for key in nodes.keys():
		if not wanted.has(key):
			nodes[key].queue_free()
			nodes.erase(key)


func surface(
	world: Node3D,
	key: String,
	shader: Shader,
	origin: Vector2,
	direction: Vector2,
	bounds: Rect2,
	clip_origin: Variant = null
) -> ShaderMaterial:
	wanted[key] = true
	if not nodes.has(key):
		var node := MeshInstance3D.new()
		node.name = "EnemyFX_" + key
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = 3
		node.material_override = mat
		world.add_child(node)
		nodes[key] = node
	var node: MeshInstance3D = nodes[key]
	var signature := str(
		[origin, direction, bounds, clip_origin, world.read_model.surfaces.generation,
		world.read_model.data.node.get("obstacles", [])]
	)
	if node.get_meta("geometry", "") != signature:
		node.mesh = mesh_on_sphere(world, origin, direction, bounds, clip_origin)
		node.set_meta("geometry", signature)
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("low_fx", world.read_model.settings.low_fx)
	return mat


func mesh_on_sphere(
	world: Node3D, origin: Vector2, direction: Vector2, bounds: Rect2, clip_origin: Variant
) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := Vector2(-direction.y, direction.x)
	var columns := maxi(1, int(ceil(bounds.size.x / 0.32)))
	var rows := maxi(1, int(ceil(bounds.size.y / 0.32)))
	var buildings: Array[Transform3D] = []
	if clip_origin is Vector2:
		# Only buildings within reach of this warning can cast a shadow on its mesh.
		var reach: float = origin.distance_to(clip_origin) + bounds.position.length() + bounds.size.length() + 4.0
		for inverse in world.read_model.surfaces.building_frames:
			if (inverse * world.position_on(clip_origin)).length() <= reach:
				buildings.append(inverse)
	for y in rows:
		for x in columns:
			var a := bounds.position + bounds.size * Vector2(float(x) / columns, float(y) / rows)
			var b := (
				bounds.position + bounds.size * Vector2(float(x + 1) / columns, float(y + 1) / rows)
			)
			var mid := (a + b) * 0.5
			if clip_origin is Vector2:
				var point := origin + side * mid.x + direction * mid.y
				if not world.read_model.line_clear(clip_origin, point) or not Geometry.buildings_clear(
					buildings, world.read_model.world_radius, clip_origin, point):
					continue
			for uv in [a, Vector2(a.x, b.y), b, a, b, Vector2(b.x, a.y)]:
				var point: Vector2 = origin + side * uv.x + direction * uv.y
				mesh.surface_set_uv(uv)
				mesh.surface_set_normal(world.normal(point))
				# Only lift enough to avoid the sphere. Larger lifts move the visible
				# origin up the billboard body in an oblique camera, away from its foot.
				mesh.surface_add_vertex(world.position_on(point, SURFACE_HEIGHT))
	# Valid empty geometry for completely occluded events.
	for i in 3:
		mesh.surface_add_vertex(Vector3.ZERO)
	mesh.surface_end()
	return mesh


func portal(
	world: Node3D, key: String, point: Vector2, aperture: float, clock: float, owner: Dictionary
) -> void:
	var scale := 1.65 if owner.get("boss", false) else (1.2 if owner.get("elite", false) else 1.0)
	var mat := surface(
		world,
		key,
		Portal,
		point,
		Vector2.UP,
		Rect2(Vector2.ONE * -1.8 * scale, Vector2.ONE * 3.6 * scale)
	)
	# Coordinates stay in metres so scale the portal radius, not its surface node.
	mat.set_shader_parameter("aperture", aperture)
	mat.set_shader_parameter("portal_scale", scale)
	var release := clampf((clock - Entry.OPEN_TIME) / Entry.LAND_TIME, 0.0, 1.0)
	var ink_angle := fposmod(point.dot(Vector2(1.7, 2.3)), TAU)
	mat.set_shader_parameter("ink_angle", ink_angle)
	mat.set_shader_parameter("release", release)
	mat.set_shader_parameter("reduce_flash", world.read_model.settings.reduce_flash)
	update_splash(world, nodes[key], point, scale, ink_angle, release)


func update_splash(
	world: Node3D, gate: MeshInstance3D, point: Vector2, scale: float, ink_angle: float, release: float
) -> void:
	var splash := gate.get_node_or_null("InkSplash") as MeshInstance3D
	var airborne := release > 0.0 and release < 1.0
	if airborne and splash == null:
		splash = MeshInstance3D.new()
		splash.name = "InkSplash"
		splash.mesh = SplashMesh
		splash.custom_aabb = AABB(Vector3(-1.8, 0.0, -1.8), Vector3(3.6, 3.1, 3.6))
		splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var splash_mat := ShaderMaterial.new()
		splash_mat.shader = InkSplash
		splash_mat.render_priority = 4
		splash.material_override = splash_mat
		gate.add_child(splash)
	if splash == null:
		return
	splash.visible = airborne
	if airborne:
		world.place(splash, point, SURFACE_HEIGHT)
		splash.scale = Vector3.ONE * scale
		var splash_mat: ShaderMaterial = splash.material_override
		splash_mat.set_shader_parameter("ink_angle", ink_angle)
		splash_mat.set_shader_parameter("release", release)
		splash_mat.set_shader_parameter("low_fx", world.read_model.settings.low_fx)
		splash_mat.set_shader_parameter("reduce_flash", world.read_model.settings.reduce_flash)


func warning(world: Node3D, key: String, attack: Dictionary, opacity: float) -> void:
	var kind: String = attack.kind
	var origin: Vector2 = attack.target if kind == "stamp" else attack.origin
	var direction: Vector2 = attack.direction
	var shape: int = (
		{"stamp": 0, "dash": 1, "shot": 1, "fan": 2, "heavy_fan": 2, "gap_ring": 3}.get(kind, 0)
	)
	var width: float = attack.radius if kind == "shot" else attack.width
	var reach: float = (
		Vector2(attack.origin).distance_to(attack.target) if kind == "dash" else attack.range
	)
	var extent: float = attack.radius + (width if kind == "gap_ring" else 0.0)
	var bounds := Rect2(Vector2.ONE * -extent, Vector2.ONE * extent * 2.0)
	if shape == 1:
		bounds = Rect2(-width, -width, width * 2.0, reach + width * 2.0)
	var mat := surface(world, key, Warning, origin, direction, bounds, attack.origin)
	for parameter in ["radius", "angle", "gap"]:
		mat.set_shader_parameter(parameter, float(attack[parameter]))
	mat.set_shader_parameter("shape", shape)
	mat.set_shader_parameter("width", width)
	mat.set_shader_parameter("reach", reach)
	mat.set_shader_parameter("progress", clampf(float(attack.age) / float(attack.delay), 0, 1))
	mat.set_shader_parameter("opacity", opacity)
	var travel := -1.0
	if attack.age >= attack.delay and not key.begins_with("trace_"):
		if kind == "shot":
			travel = (float(attack.age) - float(attack.delay)) * float(attack.speed)
		elif kind in ["dash", "gap_ring"]:
			travel = (
				clampf((float(attack.age) - float(attack.delay)) / float(attack.duration), 0, 1)
				* (reach if kind == "dash" else float(attack.radius))
			)
	if key.begins_with("trace_") and kind == "gap_ring":
		mat.set_shader_parameter("shape", 4)
	mat.set_shader_parameter("travel", travel)


func cleanup(world: Node3D, enemy: Dictionary) -> void:
	var mat := surface(
		world, "clean_" + str(enemy.id), Warning, enemy.pos, Vector2.UP, Rect2(-1.8, -1.8, 3.6, 3.6)
	)
	var progress := clampf(1.0 - float(enemy.clean_warn) / 0.5, 0, 1)
	mat.set_shader_parameter("shape", 0)
	mat.set_shader_parameter("radius", 1.8)
	mat.set_shader_parameter("progress", progress)
	mat.set_shader_parameter("cleanup_ring", true)
