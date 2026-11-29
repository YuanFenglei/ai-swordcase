extends RefCounted
## A point query uses retained layer order and the simulation clock, without GPU readback.
const Shape = preload("res://full_game/spray_shape.gd")
const Mask = preload("res://full_game/brush_contact_mask.gd")
const Stamps = preload("res://full_game/paint_stamps.gd")


static func top(paint: RefCounted, point: Vector2) -> int:
	var tile: Dictionary = paint.sample(point)
	if tile.is_empty():
		return -1
	var layers := Stamps.layers(tile)
	var stamps: Dictionary = paint.data.paint.get("stamps", {})
	for i in range(layers.size() - 1, -1, -1):
		var layer: Dictionary = layers[i]
		var stamp: Dictionary = stamps.get(layer.get("stamp_id", ""), {})
		if stamp.is_empty():
			return int(layer.color)
		var age: float = paint.data.elapsed - stamp.started
		if stamp.has("spray"):
			var s: Dictionary = stamp.spray
			var uv := Shape.uv_at(s, Shape.Coords.position(point, paint.world_radius))
			if int(s.kind) != Shape.LOB and uv.x * s.duration > age:
				continue
			if Shape.alpha_for(s, uv) > 0.025:
				return int(layer.color)
		elif legacy_alpha(stamp, point, tile.pos, age) > 0.025:
			return int(layer.color)
	return -1


static func legacy_alpha(stamp: Dictionary, point: Vector2, center: Vector2, age: float) -> float:
	var mask := Mask.new(stamp)
	var alpha := 0.0
	for part in mask.parts:
		var uv: Vector2 = part.projection * point
		if age < part.start or not Rect2(0, 0, 1, 1).has_point(uv):
			continue
		if mask.parts.size() > 1:
			var geometry := Mask.Motion.C.geometry(stamp.brush, stamp.mods, stamp.active)
			if center.distance_to(part.center) > (geometry.point_radius + 0.36) * geometry.scale:
				continue
		var frame := mini(int(part.last), floori((age - part.start) * (part.last + 1.0) / part.span))
		var pixel := (uv * Vector2(part.size) - Vector2.ONE * 0.5).clamp(Vector2.ZERO, Vector2(part.size) - Vector2.ONE)
		alpha = lerpf(alpha, 1.0, mask.alpha(part, pixel, frame))
	return alpha
