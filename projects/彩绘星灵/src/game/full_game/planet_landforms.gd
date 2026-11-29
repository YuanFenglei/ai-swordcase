extends MeshInstance3D
## Static meadow patches rooted on the same raised surface as the actors.
const Terrain = preload("res://full_game/planet_terrain.gd")
const MEADOW_COUNT := 108
const GOLDEN_ANGLE := 2.39996323

var _radius := 50.0
var _rng := RandomNumberGenerator.new()
var _terrain: Terrain
var _map: Image
var _clearings := PackedVector4Array()


func build(world: Node3D, meadow_material: Material) -> void:
	name = "PlanetLandforms"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain = world.read_model.surfaces.terrain
	_radius = world.game.radius
	var data: Dictionary = world.read_model.data
	_rng.seed = hash("%d:%d:landforms" % [int(data.seed), int(data.planet)])
	_map = world.style.ground_image()
	for region in world.district.templates(world):
		_add_clearing(world.position_on(region.pos), 11.0)
	for item in world.read_model.surfaces.surfaces.values():
		var bounds: AABB = item.geometry.bounds
		_add_clearing(item.transform * bounds.get_center(), bounds.size.length() * 0.5 + 0.8)
	mesh = ArrayMesh.new()
	var phase := _rng.randf_range(0.0, TAU)
	var grass := _surface(meadow_material)
	for index in MEADOW_COUNT:
		_meadow(grass, _frame(index, MEADOW_COUNT, phase + 1.8))
	if not grass.get_aabb().size.is_zero_approx():
		grass.index()
		grass.commit(mesh)
	_map = null
	_clearings.clear()


func _surface(material: Material) -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	return surface


func _add_clearing(point: Vector3, reach: float) -> void:
	var foot := point.normalized() * _radius
	_clearings.append(Vector4(foot.x, foot.y, foot.z, reach * reach))


func _land(up: Vector3) -> bool:
	var foot := up * _radius
	for area in _clearings:
		if foot.distance_squared_to(Vector3(area.x, area.y, area.z)) < area.w:
			return false
	# Sample the same equatorial image mapping as the ground shader.
	var uv := Vector2(atan2(-up.y, up.x) / TAU + 0.5, acos(clampf(up.z, -1.0, 1.0)) / PI)
	var size := _map.get_size()
	var pixel := _map.get_pixel(posmod(floori(uv.x * size.x), size.x), mini(floori(uv.y * size.y), size.y - 1))
	return pixel.g > pixel.r - 0.045 and pixel.r - pixel.b > 0.095


func _frame(index: int, count: int, phase: float) -> Basis:
	var y := 1.0 - 2.0 * (index + 0.5) / count
	var radial := sqrt(1.0 - y * y)
	var angle := index * GOLDEN_ANGLE + phase
	var up := Vector3(radial * cos(angle), y, radial * sin(angle))
	var side := up.cross(Vector3.UP).normalized()
	return Basis(side, up, side.cross(up)).rotated(up, _rng.randf_range(0.0, TAU))


func _meadow(surface: SurfaceTool, frame: Basis) -> void:
	for tuft in 56:
		var scatter := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * sqrt(_rng.randf())
		var drift := scatter.y * 2.3 + 0.75 * sin(scatter.x * 2.5)
		var up := (frame.y * _radius + frame.x * scatter.x * 5.3 + frame.z * drift).normalized()
		if not _land(up):
			continue
		var elevation := _terrain.height(up)
		surface.set_uv(Vector2(elevation, 0.0))
		var foot := up * (_radius + elevation + 0.012)
		var height := _rng.randf_range(0.30, 0.58) * (1.0 - 0.20 * scatter.length())
		var tint := Color("537945").lerp(Color("a4aa55"), _rng.randf())
		var side_axis := frame.x.slide(up).normalized()
		var lean := side_axis.cross(up) * 0.12
		surface.set_normal(up)
		for blade in 4:
			var side := side_axis.rotated(up, blade * GOLDEN_ANGLE + scatter.x) * 0.11
			var base := foot + side * 1.6
			var tip := base + up * height + side * 2.0 + lean
			for point in [base - side, base + side, tip, tip, base + side, base - side]:
				surface.set_color(tint.lightened(0.24) if point == tip else tint.darkened(0.12))
				surface.add_vertex(point)
