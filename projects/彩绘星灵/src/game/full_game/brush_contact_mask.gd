extends RefCounted
## Choose a contact inside the displayed stamp, in the coordinates of the painted cell.
const Frames = preload("res://full_game/splash_frames.gd")
const Motion = preload("res://full_game/brush_motion.gd")
static var masks: Image
static var assets: Array = []
var parts: Array[Dictionary] = []


func _init(effect: Dictionary) -> void:
	if masks == null:
		masks = preload("res://full_game/art/颜料攻击/ground_masks.png").get_image()
		assets = Frames.config.assets.keys()
		assets.sort()
	for i in (3 if effect.brush == "triple" else 1):
		var id := Frames.asset(effect, i)
		var entry: Dictionary = Frames.config.assets[id]
		var index := assets.find(id)
		parts.append({"projection": Frames.projection(effect, id, i),
			"center": Motion.world_point(effect, Frames.local_center(effect, i)),
			"size": Vector2i(entry.frame_size[0], entry.frame_size[1]), "last": int(entry.end_frame),
			"sheet": Vector2i(index % 2 * 1024, floori(index / 2.0) * 512),
			"start": Frames.contact_start(effect, i), "span": Frames.frame_span(effect)})


## Every effect field _init() reads, directly or through Frames and Motion. A cached mask is
## reusable only while these compare equal, so the result never depends on call order.
static func inputs(effect: Dictionary) -> Array:
	return [effect.brush, effect.get("visual_variant", effect.get("round", 0)), effect.active, effect.pos,
		effect.direction, effect.mods, effect.get("visual_radius"), effect.get("spray"), effect.get("landed")]


func part_for(effect: Dictionary, cell: Vector2) -> int:
	if parts.size() == 1:
		return 0
	# Overlapping triple lobes arrive in attack order, as in Motion.arrival().
	return clampi(roundi((Motion.arrival(effect, cell) - 0.10) / 0.26), 0, 2)


func sample(cell: Vector2, part: int, age: float) -> Dictionary:
	var shape: Dictionary = parts[part]
	var first := clampi(floori((age - shape.start) * (shape.last + 1) / shape.span), 0, shape.last)
	var best := {}
	var earliest := int(shape.last) + 1
	# Try the centre first, then the interiors of sixteen subcells. Only solid ink produces a splash.
	for i in range(-1, 16):
		var p := cell
		if i >= 0:
			p += (Vector2(i % 4, floori(i / 4.0)) - Vector2.ONE * 1.5) * 0.125
		var uv: Vector2 = shape.projection * p
		if not Rect2(0, 0, 1, 1).has_point(uv):
			continue
		var pixel := (uv * Vector2(shape.size) - Vector2.ONE * 0.5).clamp(
			Vector2.ZERO, Vector2(shape.size) - Vector2.ONE)
		if alpha(shape, pixel, shape.last) < 0.18:
			continue
		for frame in range(first, earliest):
			if alpha(shape, pixel, frame) < 0.18:
				continue
			earliest = frame
			best = {"point": p, "visible_at": maxf(age, shape.start + frame * shape.span / (shape.last + 1))}
			break
		if earliest == first:
			break
	return best


func alpha(shape: Dictionary, pixel: Vector2, frame: int) -> float:
	var tile := Vector2i(frame % 4, floori(frame / 4.0))
	var base: Vector2i = shape.sheet + tile * shape.size
	var lo := Vector2i(pixel)
	var hi := (lo + Vector2i.ONE).min(Vector2i(shape.size) - Vector2i.ONE)
	var f := pixel - Vector2(lo)
	var top := lerpf(masks.get_pixelv(base + lo).r, masks.get_pixelv(base + Vector2i(hi.x, lo.y)).r, f.x)
	var bottom := lerpf(masks.get_pixelv(base + Vector2i(lo.x, hi.y)).r, masks.get_pixelv(base + hi).r, f.x)
	return lerpf(top, bottom, f.y)
