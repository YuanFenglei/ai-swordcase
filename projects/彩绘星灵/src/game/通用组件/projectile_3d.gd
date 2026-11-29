extends Node3D
## Visible moving projectiles with continuous sphere collision. No hitscan damage.
var shots: Array[Dictionary] = []
var enable_visuals := true
var next_id := 0


func spawn(
	origin: Vector3,
	velocity: Vector3,
	faction: String,
	power: float,
	color: Color,
	life: float = 2.0,
	radius: float = 0.13,
	color_id: String = "red"
) -> int:
	next_id += 1
	var visual: MeshInstance3D = null
	if enable_visuals:
		visual = MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 8
		mesh.rings = 4
		visual.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		visual.material_override = material
		add_child(visual)
		visual.global_position = origin
		if velocity.length_squared() > 0.001:
			var up := (
				Vector3.FORWARD
				if absf(velocity.normalized().dot(Vector3.UP)) > 0.99
				else Vector3.UP
			)
			visual.look_at(origin + velocity, up)
		if faction == "player":
			var tail := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = radius * 0.85
			cone.height = radius * 3.0
			cone.radial_segments = 8
			tail.mesh = cone
			tail.material_override = material
			tail.rotation.x = PI / 2.0
			tail.position.z = radius * 1.5
			visual.add_child(tail)
	shots.append(
		{
			"id": next_id,
			"pos": origin,
			"velocity": velocity,
			"faction": faction,
			"power": power,
			"color": color_id,
			"life": life,
			"radius": radius,
			"visual": visual
		}
	)
	return next_id


func tick(delta: float, targets: Array, blocked: Callable = Callable()) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	for i in range(shots.size() - 1, -1, -1):
		var shot: Dictionary = shots[i]
		var start: Vector3 = shot.pos
		var dt := minf(delta, float(shot.life))
		var end: Vector3 = start + shot.velocity * dt
		var nearest := 2.0
		var target_id := ""
		for target in targets:
			if str(target.faction) == str(shot.faction):
				continue
			var t := sphere_sweep(start, end, target.pos, float(target.radius) + float(shot.radius))
			if t >= 0.0 and t < nearest:
				nearest = t
				target_id = str(target.id)
		var impact := start.lerp(end, minf(nearest, 1.0))
		var wall: bool = blocked.is_valid() and bool(blocked.call(start, impact))
		shot.life = float(shot.life) - delta
		if wall or not target_id.is_empty() or float(shot.life) <= 0.0:
			if not wall and not target_id.is_empty():
				hits.append(
					{
						"target": target_id,
						"power": shot.power,
						"color": shot.color,
						"projectile_id": shot.id,
						"position": impact
					}
				)
			_remove_at(i)
		else:
			shot.pos = end
			if is_instance_valid(shot.visual):
				shot.visual.global_position = end
	return hits


static func sphere_sweep(a: Vector3, b: Vector3, center: Vector3, radius: float) -> float:
	var offset := a - center
	var movement := b - a
	var c := offset.length_squared() - radius * radius
	if c <= 0.0:
		return 0.0
	var length_sq := movement.length_squared()
	if length_sq < 0.0000001:
		return -1.0
	var projection := offset.dot(movement)
	var discriminant := projection * projection - length_sq * c
	if discriminant < 0.0:
		return -1.0
	var t := (-projection - sqrt(discriminant)) / length_sq
	return t if t >= 0.0 and t <= 1.0 else -1.0


func _remove_at(index: int) -> void:
	var visual: Variant = shots[index].visual
	if is_instance_valid(visual):
		visual.queue_free()
	shots.remove_at(index)


func clear() -> void:
	for i in range(shots.size() - 1, -1, -1):
		_remove_at(i)
