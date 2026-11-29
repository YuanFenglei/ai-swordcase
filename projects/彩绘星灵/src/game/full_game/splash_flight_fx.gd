extends RefCounted
## Simple arcing paint globules for delayed circular contacts; no simulation writes.
const Frames = preload("res://full_game/splash_frames.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")
const Drop = preload("res://full_game/art/paint-splash.png")
var sprites: Array[Sprite3D] = []


func update(world: Node3D, effects: Array) -> void:
	var count := 0
	for effect in effects:
		if effect.has("spray"):
			continue
		if effect.get("kind") != "brush" or effect.get("brush") not in ["circle", "triple"]:
			continue
		if not effect.has("age"):
			continue
		for part in (3 if effect.brush == "triple" else 1):
			var contact := Frames.contact_start(effect, part)
			var start := maxf(0.0, contact - Motion.FLIGHT_TIME)
			if effect.age < start or effect.age >= contact:
				continue
			var progress := clampf((effect.age - start) / (contact - start), 0, 1)
			var plan: Dictionary = effect.get("flights", {}).get(str(part), {})
			var end: Vector2 = plan.get("point", Motion.world_point(effect, Frames.local_center(effect, part)))
			if plan.is_empty() and (effect.has("flights") or not world.read_model.line_clear(effect.pos, end)):
				continue
			var travel := float(plan.get("travel", 1.0))
			# Use the same piecewise arc that the rule side intersects, including a clipped final segment.
			var step := mini(Motion.FLIGHT_STEPS - 1, floori(progress * travel * Motion.FLIGHT_STEPS))
			var first := float(step) / Motion.FLIGHT_STEPS
			var last := minf(float(step + 1) / Motion.FLIGHT_STEPS, travel)
			var terrain: RefCounted = world.read_model.surfaces.terrain
			var a := Motion.flight_point(effect.pos, end, world.game.radius, first, terrain)
			var b := Motion.flight_point(effect.pos, end, world.game.radius, last, terrain)
			if last == travel:
				b = plan.get("end", b)
			var sprite := _sprite(world, count)
			sprite.position = a.lerp(b, clampf((progress * travel - first) / maxf(0.000001, last - first), 0, 1))
			sprite.modulate = C.COLORS[int(effect.color)]
			sprite.pixel_size = (0.016 if effect.active else 0.012) * (1.0 - progress * 0.25)
			sprite.visible = true
			count += 1
	for i in range(count, sprites.size()):
		sprites[i].hide()


func _sprite(world: Node3D, index: int) -> Sprite3D:
	if sprites.size() <= index:
		var sprite := Sprite3D.new()
		sprite.texture = Drop
		sprite.hframes = 4
		sprite.vframes = 2
		sprite.frame = 0
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.shaded = false
		sprite.no_depth_test = false
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(sprite)
		sprites.append(sprite)
	return sprites[index]
