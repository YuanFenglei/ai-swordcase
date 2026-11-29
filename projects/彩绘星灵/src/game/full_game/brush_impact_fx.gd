extends MultiMeshInstance3D
## Surface-rooted beads share one draw batch. Detached drops use the contact-time normal.
const C = preload("res://full_game/catalog.gd")
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const LIFETIME := 0.28
var used := 0


func _init() -> void:
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 8
	bead.rings = 4
	var material := ShaderMaterial.new()
	material.shader = preload("res://full_game/brush_bead.gdshader")
	bead.material = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = bead


func update(world: Node3D, effects: Array, settings: Dictionary) -> void:
	used = 0
	var drops := 2 if settings.low_fx else 4
	var live: Array = []
	for effect in effects:
		for hit in effect.get("impacts", []):
			var age := float(effect.age) - float(hit.at)
			if age < 0.0 or age >= LIFETIME:
				continue
			var root: Variant = _root(world, hit, effect)
			if root is Vector3:
				live.append([hit, root, age / LIFETIME, C.COLORS[int(effect.color)]])
	var count := live.size() * (drops + 1)
	if multimesh.instance_count < count:
		multimesh.instance_count = maxi(16, count * 2)
	for entry in live:
		_splash(entry[0], entry[1], entry[2], entry[3], drops)
	multimesh.visible_instance_count = used
	visible = used > 0


func _root(world: Node3D, hit: Dictionary, effect: Dictionary) -> Variant:
	var position_at_hit: Vector3 = hit.position
	var actor := int(hit.actor)
	if actor != 0:
		if not world.read_model.data.paint.bodies.has(str(actor)):
			return null
		var found := false
		for entry in world.paint_view.actor_bridge.actors():
			if int(entry.id) == actor:
				var sprite: Sprite3D = entry.sprite
				var size := Vector2(sprite.texture.get_size()) / Vector2(sprite.hframes, sprite.vframes)
				var uv: Vector2 = hit.uv
				uv.x = 1.0 - uv.x if sprite.flip_h else uv.x
				uv.y = uv.y if sprite.flip_v else 1.0 - uv.y
				var local := sprite.offset + uv * size
				if sprite.centered:
					local -= size * 0.5
				position_at_hit = sprite.global_transform * (Vector3(local.x, local.y, 0) * sprite.pixel_size)
				found = true
				break
		if not found:
			return null
	var p := Coordinates.planar(position_at_hit, world.game.radius)
	if world.is_restored(p):
		return null
	if hit.surface == "ground":
		var key := "%d,%d" % [floori(hit.cell.x * 2), floori(hit.cell.y * 2)]
		var tile: Dictionary = world.read_model.data.ground.get(key, {})
		var id: String = effect.get("stamp_id", "")
		if not tile.get("layers", []).any(func(layer):
			return layer.get("stamp_id", "") == id and int(layer.color) == int(effect.color)):
			return null
	return position_at_hit


func _splash(hit: Dictionary, anchor: Vector3, phase: float, color: Color, drops: int) -> void:
	var normal: Vector3 = hit.normal
	var basis := Basis(Quaternion(Vector3.UP, normal))
	var size := 1.0 - phase
	_bead(anchor, basis, Vector3(0.095, 0.052, 0.095) * size, color)
	var spread := 1.0 - size * size
	for i in drops:
		var angle := (float(i) / drops + float(hit.part) * 0.12) * TAU + 0.34
		var side := basis * Vector3(cos(angle), 0, sin(angle))
		var outward := spread * (0.50 + 0.12 * cos(angle))
		var lift := phase * (1.15 + 0.18 * sin(angle) - phase * 0.82)
		var origin: Vector3 = hit.position + normal * lift + side * outward
		var tilt := Basis(Quaternion(Vector3.UP, (normal + side * 0.8).normalized()))
		_bead(origin, tilt, Vector3(0.05, 0.10, 0.05) * size, color)


func _bead(point: Vector3, basis: Basis, size: Vector3, color: Color) -> void:
	multimesh.set_instance_transform(used, Transform3D(basis.scaled_local(size), point))
	multimesh.set_instance_color(used, color)
	used += 1
