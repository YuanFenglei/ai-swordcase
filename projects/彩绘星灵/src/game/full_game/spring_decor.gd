extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
const SteleFlora = preload("res://full_game/stele_flora.gd")
const Seasons = preload("res://full_game/planet_seasons.gd")
## 春日草原微缩星球的程序化地表装饰。
##
## 基底和可换种植层各用一个索引网格，顶点色经
## spring_decor.gdshader 的 environment_colour() 走置灰管道：
## 节点未恢复时是灰的，恢复后回到这里的颜色。

const TUFT_COUNT := 320
const FLOWER_COUNT := 180
const SHRUB_COUNT := 70
const ROCK_COUNT := 40
const TREE_COUNT := 20
const SHEEP_COUNT := 8
const FENCE_COUNT := 12
const LOG_COUNT := 6
const SCATTER_RADIUS := 20.0
const ROAD_CLEAR := 0.0022
const TAU_F := 6.2831853

var world: Node3D
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colours := PackedColorArray()
var ground_offsets := PackedVector2Array()
var indices := PackedInt32Array()
var ball_vertices := PackedVector3Array()
var ball_indices := PackedInt32Array()
var rng := RandomNumberGenerator.new()
var radius := 1200.0
var origin := Vector2.ZERO
var region_centres: Array[Vector2] = []
var blocked: Array = []
var shrub_points: Array[Vector2] = []
var flower_clearance := PackedVector3Array()
var seed_key: String
var palette: Dictionary
var templates: Array
var trees: Array[Dictionary] = []
var base_footprints: PackedVector3Array
var plant_stamp: Array = []


static func build(owner_world: Node3D) -> Node3D:
	var decor = new()
	decor.world = owner_world
	return decor.run()


func run() -> Node3D:
	var _startup_span := StartupTrace.scope("spring_decor.gd:run")
	var data: Dictionary = world.read_model.data
	if data.is_empty():
		return null
	radius = world.game.radius
	palette = Seasons.palette_for(data)
	seed_key = "%d:%d" % [int(data.seed), int(data.planet)]
	rng.seed = hash(seed_key + ":spring")
	templates = world.district.templates(world)
	for region in templates:
		region_centres.append(region.pos)
		blocked.append(Vector2(region.pos))
		for obstacle in region.get("obstacles", []):
			blocked.append(Vector2(obstacle.pos if obstacle is Dictionary else obstacle))
	if region_centres.is_empty():
		return null
	origin = region_centres.front()
	_prepare_ball()
	_tufts()
	_flowers()
	_shrubs()
	_rocks()
	_trees()
	_sheep()
	_fences()
	_logs()
	_landmarks()
	base_footprints = flower_clearance.duplicate()
	return _install(_mesh_from_buffers())


func _install(base_mesh: ArrayMesh) -> Node3D:
	var container := Node3D.new()
	container.name = "SpringDecor"
	var instance := MeshInstance3D.new()
	instance.name = "SpringDecorMesh"
	var material = world.style.environment(Color.WHITE, false).duplicate()
	material.shader = preload("res://full_game/spring_decor.gdshader")
	world.style.register_environment(material, instance)
	material.set_shader_parameter("use_vertex_color", true)
	material.set_shader_parameter("meadow_tint", palette.meadow_tint)
	# 草叶随风：让 comic_surface 的 vertex() 里那段风摆生效（材质默认 0，不影响其他物件）。
	material.set_shader_parameter("wind_strength", 0.030)
	material.set_shader_parameter("wind_radius", float(world.game.radius))
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.mesh = base_mesh
	container.add_child(instance)
	var plants := MeshInstance3D.new()
	plants.name = "SpringCanopy"
	plants.material_override = material
	plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	container.add_child(plants)
	container.set_meta("plant_builder", self)
	refresh_plants(container)
	container.add_child(_petals())
	return container


func refresh_plants(container: Node3D) -> bool:
	var settings: Dictionary = world.read_model.settings
	var stamp := [world.read_model.data.get("restored", []), settings.low_fx]
	if stamp == plant_stamp:
		return false
	plant_stamp = stamp
	var flora := SteleFlora.new(world, templates)
	var kept: Array[Vector2] = []
	flower_clearance = base_footprints.duplicate()
	for index in trees.size():
		var tree: Dictionary = trees[index]
		if not flora.replace_tree(index, tree.point):
			kept.append(tree.point)
			_draw_tree(tree)
	var added := flora.shrub_sites(seed_key, flower_clearance, shrub_points, settings.low_fx)
	for point in added:
		rng.seed = hash([seed_key, point, "restored-shrub-shape"])
		_shrub(point, rng.randf_range(0.72, 0.95))
	container.get_node("SpringCanopy").mesh = _mesh_from_buffers()
	var base := container.get_node("SpringDecorMesh")
	base.set_meta("shrub_points", shrub_points + added)
	base.set_meta("tree_points", kept)
	base.set_meta("restored_shrub_points", added)
	base.set_meta("flower_clearance", flower_clearance)
	return true


func _mesh_from_buffers() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not indices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = ground_offsets
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	vertices.clear()
	normals.clear()
	ground_offsets.clear()
	colours.clear()
	indices.clear()
	return mesh


## 持续飘落的樱花瓣：绕球面缓慢下沉 + 侧向漂移，让静止的微缩模型有呼吸感。
func _petals() -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = "Petals"
	particles.amount = 180
	particles.lifetime = 14.0
	particles.preprocess = 10.0
	particles.fixed_fps = 30
	particles.local_coords = false
	particles.position = world.position_on(origin, 1.1)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(9.0, 1.6, 9.0)
	process.direction = Vector3(0.35, -1.0, 0.12)
	process.spread = 32.0
	process.initial_velocity_min = 0.18
	process.initial_velocity_max = 0.46
	process.gravity = Vector3(0.05, -0.09, 0.03)
	process.scale_min = 0.55
	process.scale_max = 1.5
	process.angle_min = 0.0
	process.angle_max = 360.0
	process.angular_velocity_min = -40.0
	process.angular_velocity_max = 40.0
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var petal := StandardMaterial3D.new()
	petal.albedo_color = Color(0.87, 0.87, 0.87, 0.85)
	petal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	petal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	petal.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	petal.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = petal
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


# ---------------------------------------------------------------- 几何原语

func _vert(colour: Color, point: Vector2, height: float) -> void:
	var up: Vector3 = world.normal(point)
	var ground: float = world.read_model.surfaces.terrain.height(up)
	ground_offsets.append(Vector2(ground, 0.0))
	vertices.append(up * (radius + ground + height))
	normals.append(up)
	colours.append(colour)


func _tri(colour: Color, a: Vector2, ha: float, b: Vector2, hb: float, c: Vector2, hc: float) -> void:
	var start := vertices.size()
	indices.append_array([start, start + 1, start + 2])
	_vert(colour, a, ha)
	_vert(colour, b, hb)
	_vert(colour, c, hc)


## 双面三角形：草叶和花瓣都是薄片，背面也要看得见。
func _leaf(colour: Color, a: Vector2, ha: float, b: Vector2, hb: float, c: Vector2, hc: float) -> void:
	var start := vertices.size()
	_tri(colour, a, ha, b, hb, c, hc)
	indices.append_array([start, start + 2, start + 1])


## 八面体：8 个三角的蓬松团块，用来堆灌木、树冠、岩石、羊身。
func _octa(centre: Vector2, span: float, tall: float, colour: Color) -> void:
	var ring := [
		Vector2(span, 0.0), Vector2(0.0, span), Vector2(-span, 0.0), Vector2(0.0, -span)
	]
	for i in 4:
		var a: Vector2 = centre + ring[i]
		var b: Vector2 = centre + ring[(i + 1) % 4]
		_tri(colour, centre, tall, a, 0.0, b, 0.0)
		_tri(colour, centre, -tall, b, 0.0, a, 0.0)


## 8x6 球共用球圈顶点，正反两面的索引保留原草团的光照和剔除方式。
func _prepare_ball() -> void:
	for r in 7:
		var phi := PI * float(r) / 6.0
		for s in 8:
			var radial := Vector2.from_angle(TAU_F * float(s) / 8.0) * sin(phi)
			ball_vertices.append(Vector3(radial.x, cos(phi), radial.y))
	for r in 6:
		for s in 8:
			var a := r * 8 + s
			var b := r * 8 + (s + 1) % 8
			if r > 0:
				ball_indices.append_array([a, b, b + 8, a, b + 8, b])
			if r < 5:
				ball_indices.append_array([a, b + 8, a + 8, a, a + 8, b + 8])


func _ball(centre: Vector2, centre_height: float, ball_radius: float, colour: Color, squash := 0.82) -> void:
	flower_clearance.append(Vector3(centre.x, centre.y, ball_radius))
	var start := vertices.size()
	for unit in ball_vertices:
		_vert(colour, centre + Vector2(unit.x, unit.z) * ball_radius, centre_height + unit.y * ball_radius * squash)
	for index in ball_indices:
		indices.append(start + index)


## 树干、栅栏柱与井圈共用的竖直棱柱。
func _prism(
	centre: Vector2, span: float, height: float, sides: int, colour: Color, twist := 0.0
) -> void:
	flower_clearance.append(Vector3(centre.x, centre.y, span))
	var ring: Array = []
	for i in sides:
		ring.append(centre + Vector2.from_angle(twist + TAU_F * float(i) / float(sides)) * span)
	for i in sides:
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % sides]
		_tri(colour, a, 0.0, b, 0.0, b, height)
		_tri(colour, a, 0.0, b, height, a, height)
		_tri(colour, centre, height, a, height, b, height)


func _quad(colour: Color, a: Vector2, ha: float, b: Vector2, hb: float, c: Vector2, hc: float, d: Vector2, hd: float) -> void:
	_leaf(colour, a, ha, b, hb, c, hc)
	_leaf(colour, a, ha, c, hc, d, hd)


# ---------------------------------------------------------------- 散布

func _scatter(index: int, clear: float) -> Vector2:
	# Share each species' existing budget across the permanent map locations.
	var centre := region_centres[index % region_centres.size()]
	for _attempt in 28:
		var angle := rng.randf() * TAU_F
		var distance := sqrt(rng.randf()) * SCATTER_RADIUS
		var point := centre + Vector2.from_angle(angle) * distance
		if absf(world.normal(point).x) < ROAD_CLEAR:
			continue
		var free := true
		for spot in blocked:
			if point.distance_to(spot) < clear:
				free = false
				break
		if free:
			return point
	return centre


func _tint(base: Color, spread: float) -> Color:
	return Color(
		clampf(base.r + rng.randf_range(-spread, spread), 0.0, 1.0),
		clampf(base.g + rng.randf_range(-spread, spread), 0.0, 1.0),
		clampf(base.b + rng.randf_range(-spread, spread), 0.0, 1.0),
		base.a
	)


# ---------------------------------------------------------------- 植被

## 一丛草团：3~5 个高面数球体堆成，替代原来的单片细叶。
## 草团比单片叶子饱满、抗背面剔除，轮廓也更接近牧草/羊茅。球心压到地面附近，
## 下半埋进土里，看起来是从草皮里长出来的一团，而不是插在地上的薄片。
func _tufts() -> void:
	for i in TUFT_COUNT:
		var centre := _scatter(i, 1.4)
		var scale := 0.85 + rng.randf() * 0.70
		var base := _tint(Color(0.34, 0.52, 0.22), 0.06)
		var blobs := 3 + rng.randi() % 3
		for _b in blobs:
			var offset := Vector2.from_angle(rng.randf() * TAU_F) * rng.randf_range(0.0, 0.42) * scale
			var ball := rng.randf_range(0.34, 0.56) * scale
			_ball(centre + offset, rng.randf_range(0.55, 0.85) * ball, ball, _tint(base, 0.07), 0.78)


## 野花：一簇 3~6 朵小球花，花头用 _ball 堆成饱满的花苞，比薄片花头耐看。
func _flowers() -> void:
	var palette := [
		Color(0.98, 0.97, 0.92),
		Color(0.99, 0.88, 0.42),
		Color(0.97, 0.74, 0.82),
		Color(0.82, 0.76, 0.97),
		Color(0.96, 0.62, 0.56),
	]
	for i in FLOWER_COUNT:
		var centre := _scatter(i, 1.1)
		var scale := 0.85 + rng.randf() * 0.6
		var colour: Color = palette[rng.randi() % palette.size()]
		var stem := _tint(Color(0.36, 0.52, 0.26), 0.04)
		var blossoms := 3 + rng.randi() % 4
		for _f in blossoms:
			var offset := Vector2.from_angle(rng.randf() * TAU_F) * rng.randf_range(0.0, 0.34) * scale
			var height := rng.randf_range(0.22, 0.40) * scale
			var side := Vector2.from_angle(rng.randf() * TAU_F) * 0.014
			_leaf(stem, centre + offset - side, 0.0, centre + offset + side, 0.0, centre + offset, height)
			_ball(centre + offset, height, rng.randf_range(0.055, 0.085) * scale, _tint(colour, 0.03), 0.92)


## 灌木：3~5 个球堆成，球心压到地面，形成贴地的圆丘。
func _shrubs() -> void:
	for i in SHRUB_COUNT:
		var centre := _scatter(i, 2.0)
		shrub_points.append(centre)
		_shrub(centre, 0.7 + rng.randf() * 0.75)


func _shrub(centre: Vector2, scale: float) -> void:
	var base := _tint(Color(0.29, 0.45, 0.20), 0.05)
	var blobs := 3 + rng.randi() % 3
	for _b in blobs:
		var offset := Vector2.from_angle(rng.randf() * TAU_F) * rng.randf_range(0.10, 0.38) * scale
		var ball := rng.randf_range(0.38, 0.62) * scale
		_ball(centre + offset, rng.randf_range(0.35, 0.62) * ball, ball, _tint(base, 0.06), 0.78)


## 岩石：压扁的球体，压得比灌木更扁（squash 0.55），像半埋在地上的石头。
func _rocks() -> void:
	for i in ROCK_COUNT:
		var centre := _scatter(i, 1.8)
		var scale := 0.6 + rng.randf() * 1.0
		var ball := rng.randf_range(0.22, 0.46) * scale
		_ball(centre, ball * 0.55, ball, _tint(Color(0.52, 0.53, 0.50), 0.05), 0.55)


## 樱树：树干用棱柱，树冠用 4 个球堆成蓬松的花冠。
func _trees() -> void:
	# Sample in the original order. Only this small mesh is rebuilt at settlement.
	for i in TREE_COUNT:
		var point := _scatter(i, 4.5)
		var scale := 0.85 + rng.randf() * 0.5
		var bark := _tint(Color(0.42, 0.32, 0.26), 0.04)
		var bloom := _tint(palette.canopy, 0.03)
		var trunk := rng.randf_range(0.75, 1.15) * scale
		var crowns := []
		for _c in 3:
			var offset := Vector2.from_angle(rng.randf() * TAU_F) * rng.randf_range(0.08, 0.30) * scale
			var ball := rng.randf_range(0.40, 0.58) * scale
			var height := trunk + rng.randf_range(0.04, 0.30) * scale
			crowns.append([point + offset, height, ball])
		crowns.append([point, trunk + 0.42 * scale, 0.50 * scale])
		trees.append({"point": point, "scale": scale, "trunk": trunk,
			"bark": bark, "bloom": bloom, "crowns": crowns})


func _draw_tree(tree: Dictionary) -> void:
	_prism(tree.point, 0.095 * tree.scale, tree.trunk, 5, tree.bark)
	for crown in tree.crowns:
		_ball(crown[0], crown[1], crown[2], tree.bloom, 0.78)


func _sheep() -> void:
	for i in SHEEP_COUNT:
		var centre := _scatter(i, 3.4)
		var scale := 0.85 + rng.randf() * 0.35
		var wool := _tint(Color(0.95, 0.95, 0.92), 0.02)
		var face := _tint(Color(0.86, 0.84, 0.80), 0.03)
		var heading := Vector2.from_angle(rng.randf() * TAU_F) * 0.20 * scale
		var body := 0.26 * scale
		_ball(centre, body * 0.85, body, wool, 0.82)
		_ball(centre + heading, body * 1.10, 0.13 * scale, face, 0.90)
		# 四条腿
		var legs := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
		for leg in legs:
			_prism(centre + Vector2(leg) * 0.15 * scale, 0.035 * scale, 0.24 * scale, 4, face)


func _fences() -> void:
	for i in FENCE_COUNT:
		var centre := _scatter(i, 7.0)
		var scale := 0.9 + rng.randf() * 0.35
		var wood := _tint(Color(0.55, 0.42, 0.30), 0.04)
		var angle := rng.randf() * TAU_F
		var step := Vector2.from_angle(angle) * 1.00 * scale
		for side in [-0.5, 0.5]:
			_prism(centre + step * side, 0.070 * scale, 1.00 * scale, 4, wood)
		for rail in [0.38, 0.74]:
			_quad(
				wood,
				centre - step * 0.5,
				rail * scale,
				centre + step * 0.5,
				rail * scale,
				centre + step * 0.5,
				(rail + 0.10) * scale,
				centre - step * 0.5,
				(rail + 0.06) * scale
			)


func _logs() -> void:
	for i in LOG_COUNT:
		var centre := _scatter(i, 3.0)
		var scale := 0.9 + rng.randf() * 0.5
		var angle := rng.randf() * TAU_F
		var direction := Vector2.from_angle(angle)
		var bark := _tint(Color(0.46, 0.36, 0.28), 0.04)
		var length := 1.6 * scale
		var start := centre - direction * length * 0.5
		var finish := centre + direction * length * 0.5
		_prism(start, 0.18 * scale, 0.22 * scale, 6, bark)
		_prism(finish, 0.18 * scale, 0.22 * scale, 6, bark)
		_quad(
			bark,
			start + Vector2(-0.18, 0.0),
			0.22 * scale,
			finish + Vector2(-0.18, 0.0),
			0.22 * scale,
			finish + Vector2(0.18, 0.0),
			0.22 * scale,
			start + Vector2(0.11, 0.0),
			0.14 * scale
		)


# ---------------------------------------------------------------- 地标

func _landmarks() -> void:
	_well(origin + Vector2(8.0, 6.0))
	_mailbox(origin + Vector2(-7.0, 10.0))


func _well(base: Vector2) -> void:
	var stone := _tint(Color(0.56, 0.55, 0.52), 0.03)
	var wood := _tint(Color(0.55, 0.42, 0.30), 0.04)
	_prism(base, 0.46, 0.34, 8, stone)
	_prism(base, 0.08, 0.9, 4, wood)
	_prism(base + Vector2(0.62, 0.0), 0.08, 0.9, 4, wood)
	_quad(
		wood,
		base + Vector2(-0.08, -0.05),
		0.92,
		base + Vector2(0.7, -0.05),
		0.92,
		base + Vector2(0.7, 0.05),
		0.92,
		base + Vector2(-0.08, 0.05),
		0.92
	)


func _mailbox(base: Vector2) -> void:
	var post := _tint(Color(0.50, 0.40, 0.32), 0.03)
	var box := _tint(Color(0.34, 0.46, 0.58), 0.04)
	_prism(base, 0.06, 0.78, 4, post)
	_prism(base, 0.2, 0.46, 4, box)
	_octa(base, 0.2, 0.12, box)
