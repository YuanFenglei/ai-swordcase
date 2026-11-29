extends RefCounted
## Metre-space projection shared by ground sampling and the GPU stamp descriptors.
const C = preload("res://full_game/catalog.gd")
const Coords = preload("res://full_game/paint_coordinates.gd")
const ATLAS = preload("res://full_game/art/颜料攻击/四星灵喷彩.png")
const SIZES := [Vector2i(124, 116), Vector2i(200, 116), Vector2i(147, 113), Vector2i(156, 113)]
const ROOTS := [107.0 / 116, 0.5, 25.0 / 113, 0.5]
const SWEEP := 1
const LOB := 3
const FLIGHT := 0.82
static var pixels: Image
# Ink extents per atlas row, built once per spray kind from the image's own alpha.
static var _rows: Dictionary = {}


static func root_of(s: Dictionary) -> float:
	return 0.5 if s.has("variant") else ROOTS[int(s.kind)]


static func create(effect: Dictionary, kind: int, radius: float) -> Dictionary:
	var foot := Coords.position(effect.pos, radius)
	var ahead := Coords.position(effect.pos + effect.direction * 0.05, radius)
	var axis := (ahead - foot).slide(foot.normalized()).normalized()
	if axis.is_zero_approx():
		axis = Coords.frame(effect.pos, radius).basis.x
	var across := axis.cross(foot.normalized()).normalized()
	var mods: Dictionary = effect.mods
	if bool(mods.get("hero_spray", false)):
		return {
			"kind": 0,
			"variant": posmod(int(effect.get("visual_variant", 0)), 3),
			"origin": foot,
			"axis": axis,
			"cross": across,
			"length": float(mods.get("spray_length", 14.0)),
			"w0": float(mods.get("spray_w0", 1.0)),
			"width": float(mods.get("spray_width", 4.0)),
			"duration": float(mods.get("spray_duration", 0.52)),
		}
	var scale := C.brush_scale(mods, bool(effect.active))
	var reach := 4.2 * scale
	var width := 2.1 * scale
	var start_width := 0.20 * scale
	var origin := foot
	if kind == SWEEP:
		reach = 3.5 * scale * (1.0 + 0.15 * float(mods.get("ring", 0)))
		width = 2.0 * scale * (1.0 + 0.25 * float(mods.get("ring_width", 0)))
		start_width = width
		origin += axis * (0.8 * scale + width * 0.5) - across * reach * 0.5
		var facing := axis
		axis = across
		across = -facing
	elif kind == LOB:
		reach = 3.2 * scale * (1.0 + 0.2 * float(mods.get("width", 0)))
		width = reach * 113.0 / 156.0
		start_width = width
	elif kind == 0:
		width *= 1.0 + 0.2 * float(mods.get("fan_angle", 0))
	else:
		reach *= 1.0 + 0.2 * float(mods.get("sweep_length", 0))
		width *= 1.0 + 0.2 * float(mods.get("width", 0))
	var duration := 0.52
	if kind in [SWEEP, 2]:
		duration /= 1.0 + 0.2 * float(mods.get("draw_speed", 0))
	return {"kind": kind, "origin": origin, "axis": axis, "cross": across,
		"length": reach, "w0": start_width, "width": width, "duration": duration}


static func uv_at(s: Dictionary, pos: Vector3) -> Vector2:
	var d: Vector3 = pos - s.origin
	var u := d.dot(s.axis) / float(s.length)
	return Vector2(u, root_of(s) + d.dot(s.cross) / lerpf(s.w0, s.width, clampf(u, 0, 1)))


static func point(s: Dictionary, u: float, v: float) -> Vector3:
	return s.origin + s.axis * (u * s.length) + s.cross * ((v - root_of(s)) * lerpf(s.w0, s.width, u))


static func hero_alpha(variant: int, uv: Vector2) -> float:
	if not Rect2(0, 0, 1, 1).has_point(uv):
		return 0.0
	var u := uv.x
	var v := uv.y - 0.5
	var phase := float(posmod(variant, 3)) * 2.0943951
	var wave := sin(u * 11.0 + phase) * 0.055 + cos(u * 21.0 - phase * 1.3) * 0.025
	var skew := (0.045 if variant == 0 else (-0.045 if variant == 1 else 0.0)) * sin(u * PI)
	var centered := v - skew
	var tip_lobe := 0.0
	if variant == 0:
		tip_lobe = 0.055 * cos(centered * 16.0)
	elif variant == 1:
		tip_lobe = 0.065 * sin(centered * 22.0 + 0.8)
	else:
		tip_lobe = 0.05 * cos(centered * 26.0)
	var max_u := clampf(0.992 - absf(centered) * 0.16 + tip_lobe * smoothstep(0.55, 1.0, u), 0.72, 1.0)
	if u > max_u:
		return 0.0
	var base_half := lerpf(0.42, 0.44, smoothstep(0.0, 0.25, u)) + wave * (1.0 if centered >= 0.0 else -0.6)
	var dist := absf(centered)
	if dist <= base_half:
		return 1.0 - smoothstep(max_u - 0.035, max_u, u) * 0.2
	return 1.0 - smoothstep(base_half, minf(0.5, base_half + 0.055), dist)


static func alpha_for(s: Dictionary, uv: Vector2) -> float:
	if s.has("variant"):
		return hero_alpha(int(s.variant), uv)
	return alpha(int(s.kind), uv)


static func alpha(kind: int, uv: Vector2) -> float:
	if not Rect2(0, 0, 1, 1).has_point(uv):
		return 0.0
	if kind == LOB:
		var offset := (uv - Vector2(77.5 / 156, 0.5)) * Vector2(1, 113.0 / 156)
		if offset.length_squared() > 0.25:
			return 0.0
	if pixels == null:
		pixels = ATLAS.get_image()
	var at := Vector2i(uv * Vector2(SIZES[kind])) + Vector2i(0, kind * 160)
	return pixels.get_pixelv(at).a


## Conservative: false only when no point within `reach` metres of the projection point at
## (along, side) can give alpha() > 0.025, so a caller may skip those samples exactly.
static func ink_possible(s: Dictionary, along: float, side: float, reach: float) -> bool:
	var kind := int(s.kind)
	var u_low := (along - reach) / float(s.length)
	var u_high := (along + reach) / float(s.length)
	# The width is monotonic in u, so corners of the (u, side) box bound v = root + side / width.
	var w_low := lerpf(s.w0, s.width, clampf(u_low, 0, 1))
	var w_high := lerpf(s.w0, s.width, clampf(u_high, 0, 1))
	var root := root_of(s)
	var v_low: float = root + minf((side - reach) / w_low, (side - reach) / w_high)
	var v_high: float = root + maxf((side + reach) / w_low, (side + reach) / w_high)
	if u_high < 0.0 or u_low >= 1.0 or v_high < 0.0 or v_low >= 1.0:
		return false
	if s.has("variant"):
		return true
	var size: Vector2i = SIZES[kind]
	var rows := _ink_rows(kind)
	var first := clampi(floori(v_low * size.y) - 1, 0, size.y - 1)
	for y in range(first, clampi(floori(v_high * size.y) + 1, 0, size.y - 1) + 1):
		if rows[y * 2] <= floori(u_high * size.x) + 1 and rows[y * 2 + 1] >= floori(u_low * size.x) - 1:
			return true
	return false


static func _ink_rows(kind: int) -> PackedInt32Array:
	# Per atlas row, the first and last pixel with any alpha; empty rows never match.
	if _rows.has(kind):
		return _rows[kind]
	if pixels == null:
		pixels = ATLAS.get_image()
	var size: Vector2i = SIZES[kind]
	var rows := PackedInt32Array()
	for y in size.y:
		var used := pixels.get_region(Rect2i(0, kind * 160 + y, size.x, 1)).get_used_rect()
		rows.append(used.position.x if used.has_area() else size.x)
		rows.append(used.end.x - 1 if used.has_area() else -1)
	_rows[kind] = rows
	return rows


static func arrival(effect: Dictionary, point_2d: Vector2, radius: float) -> float:
	var s: Dictionary = effect.spray
	if int(s.kind) == LOB:
		return effect.get("landed", FLIGHT)
	return clampf(uv_at(s, Coords.position(point_2d, radius)).x, 0, 1) * float(s.duration)


static func valid(s: Variant) -> bool:
	if not s is Dictionary or not (s.get("kind") is int or s.get("kind") is float):
		return false
	if s.kind != floorf(s.kind) or s.kind < 0 or s.kind > 3:
		return false
	for key in ["origin", "axis", "cross"]:
		if not s.get(key) is Vector3 or not s[key].is_finite():
			return false
	for key in ["length", "w0", "width", "duration"]:
		if not (s.get(key) is float or s.get(key) is int) or not (s[key] > 0 and s[key] <= 100):
			return false
	if s.has("variant"):
		if not (s.variant is int or s.variant is float) or float(s.variant) != floorf(float(s.variant)) or s.variant < 0 or s.variant > 2:
			return false
	return s.axis.is_normalized() and s.cross.is_normalized() and absf(s.axis.dot(s.cross)) < 0.001
