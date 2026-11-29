extends Node3D
## Read-only blast rendering. Density never changes simulated droplets or surface coverage.
const C = preload("res://full_game/catalog.gd")
const ASSET_ROOT := "res://full_game/art/三维颜料爆裂/"
const DURATION := 0.55
const WetPaint = preload("res://full_game/art/三维颜料爆裂/wet_paint.gdshader")
var style: RefCounted
var assets: Dictionary = {}
var bursts: Dictionary = {}
var paint_materials: Dictionary = {}


func setup(render_style: RefCounted) -> void:
	style = render_style
	for key in ["颜料弹体", "爆裂核心", "喷溅瓣", "液滴"]:
		assets[key] = load(ASSET_ROOT + key + ".tres")


func projectile_mesh() -> Mesh:
	return assets.get("颜料弹体")


func droplet_mesh() -> Mesh:
	return assets.get("液滴")


func material(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	if not paint_materials.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = WetPaint
		paint.set_shader_parameter("base_color", color)
		var outline: ShaderMaterial = style.surface(color).next_pass.duplicate()
		outline.set_shader_parameter("width_pixels", style.palette.outline_pixels * 0.7)
		paint.next_pass = outline
		paint_materials[key] = paint
	return paint_materials[key]


func update_bursts(events: Array, clock: float, low_fx: bool = false) -> void:
	var active := {}
	for event in events:
		var age := clock - float(event.started)
		if age < 0.0 or age >= DURATION:
			continue
		var id: String = str(event.id)
		active[id] = true
		if bursts.has(id) and bursts[id].color != int(event.color):
			bursts[id].root.queue_free()
			bursts.erase(id)
		if not bursts.has(id):
			bursts[id] = create_burst(event)
		pose_burst(bursts[id], event, age, low_fx)
	for id in bursts.keys():
		if not active.has(id):
			bursts[id].root.queue_free()
			bursts.erase(id)


func create_burst(event: Dictionary) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var paint := material(C.COLORS[int(event.color) % C.COLORS.size()])
	var core := MeshInstance3D.new()
	core.mesh = assets["爆裂核心"]
	core.material_override = paint
	root.add_child(core)
	var petals := create_batch(root, assets["喷溅瓣"], paint, 24)
	var fragments := create_batch(root, assets["液滴"], paint, 24)
	return {"root": root, "core": core, "petals": petals,
		"fragments": fragments, "color": int(event.color)}


func create_batch(parent: Node3D, mesh: Mesh, material: Material, count: int) -> MultiMesh:
	var instance := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	instance.multimesh = batch
	instance.material_override = material
	parent.add_child(instance)
	return batch


func pose_burst(visual: Dictionary, event: Dictionary, age: float, low_fx: bool) -> void:
	var progress := age / DURATION
	var normal: Vector3 = event.get("normal", Vector3.UP)
	visual.root.position = event.position + normal * 0.025
	var expansion := 1.0 - exp(-age * 32.0)
	var decay := pow(1.0 - progress, 0.7)
	var core_size := maxf(0.001, (0.12 + expansion * 0.46) * decay)
	visual.core.scale = Vector3(core_size, core_size * 0.92, core_size * 1.06)
	visual.core.rotation = Vector3(progress * 0.7, progress * 1.2, 0.2)
	var count := 12 if low_fx else 24
	visual.petals.visible_instance_count = count
	visual.fragments.visible_instance_count = count
	var directions: Array = event.get("directions", [])
	for index in count:
		var direction := sample_direction(directions, index, count)
		var basis := Basis(Quaternion(Vector3.UP, direction))
		var variation := 0.64 + 0.36 * sin(float(index) * 2.39996 + 0.4)
		var reach := expansion * (0.72 + progress * 1.1) * variation
		var width := maxf(0.001, decay * (0.7 + variation * 0.55))
		var length := maxf(0.001, expansion * decay * (0.22 + variation * 0.75))
		var petal_basis := basis.scaled_local(Vector3(width, length, width))
		visual.petals.set_instance_transform(index, Transform3D(petal_basis, direction * reach * 0.34))
		var drop_scale := maxf(0.001, decay * (0.8 + variation))
		var fragment_basis := basis.scaled_local(Vector3.ONE * drop_scale)
		visual.fragments.set_instance_transform(index, Transform3D(fragment_basis, direction * reach))


func sample_direction(directions: Array, index: int, count: int) -> Vector3:
	if not directions.is_empty():
		var direction: Vector3 = directions[index * directions.size() / count]
		return direction.normalized() if direction.length_squared() > 0.0001 else Vector3.UP
	var height := 1.0 - 2.0 * (float(index) + 0.5) / count
	var radius := sqrt(1.0 - height * height)
	return Vector3(cos(index * 2.39996) * radius, height, sin(index * 2.39996) * radius)
