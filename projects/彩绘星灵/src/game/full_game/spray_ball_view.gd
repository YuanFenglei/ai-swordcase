extends RefCounted
## The ball and landed atlas consume the same trajectory and contact time as combat.
const Shape = preload("res://full_game/spray_shape.gd")
const C = preload("res://full_game/catalog.gd")
const BURST = preload("res://full_game/art/颜料攻击/落球爆裂.png")
var nodes: Dictionary = {}


func update(world: Node3D, effects: Array) -> void:
	var wanted := {}
	for e in effects:
		if int(e.get("spray", {}).get("kind", -1)) != Shape.LOB:
			continue
		var landed: bool = e.has("landed")
		var key := str(e.stamp_id) + ("-burst" if landed else "-ball")
		wanted[key] = true
		if not nodes.has(key):
			nodes[key] = burst(e) if landed else ball(e)
			world.add_child(nodes[key])
		var node: Node3D = nodes[key]
		node.position = e.ball
		if landed:
			node.position += e.normal * 0.035
			node.basis = Basis(e.spray.axis, -e.spray.cross, e.normal)
			node.frame = clampi(floori((e.age - e.landed) * 30.0), 0, 11)
	for key in nodes.keys():
		if not wanted.has(key):
			nodes[key].queue_free()
			nodes.erase(key)


func ball(e: Dictionary) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.14
	mesh.height = 0.28
	mesh.radial_segments = 16
	mesh.rings = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = C.COLORS[int(e.color)]
	mat.roughness = 0.24
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


func burst(e: Dictionary) -> Sprite3D:
	var node := Sprite3D.new()
	node.texture = BURST
	node.hframes = 4
	node.vframes = 3
	node.modulate = C.COLORS[int(e.color)]
	node.pixel_size = float(e.spray.length) / 256.0
	node.double_sided = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
