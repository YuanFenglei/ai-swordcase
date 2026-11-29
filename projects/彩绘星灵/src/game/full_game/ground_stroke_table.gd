extends RefCounted
## Each descriptor holds three affine brush projections plus their animation clocks.
const Frames = preload("res://full_game/splash_frames.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const C = preload("res://full_game/catalog.gd")
const ROW_SLOTS := 32
const WIDTH := 16
const FIRST_STAMP := 7
var records := Image.create(ROW_SLOTS * WIDTH, 1, false, Image.FORMAT_RGBAF)
var texture: ImageTexture
var slots: Dictionary = {}
var owners: Dictionary = {}
var uses: Dictionary = {}
var free: Array[int] = []
var next := FIRST_STAMP
var assets: Array = Frames.config.assets.keys()
var cache := preload("res://full_game/spray_stamp_cache.gd").new()
var dirty := false


func _init() -> void:
	assets.sort()


func acquire(layer: Dictionary, stamps: Dictionary) -> int:
	var id: String = layer.get("stamp_id", "")
	if not stamps.has(id):
		return int(layer.color) + 1
	if not slots.has(id):
		var token: int = next if free.is_empty() else free.pop_back()
		next = maxi(next, token + 1)
		slots[id] = token
		owners[token] = id
		uses[token] = 0
		_write(token, stamps[id])
	var token: int = slots[id]
	uses[token] += 1
	return token


func release(token: int) -> void:
	if token < FIRST_STAMP:
		return
	uses[token] -= 1
	if uses[token] == 0:
		slots.erase(owners[token])
		owners.erase(token)
		uses.erase(token)
		free.append(token)


func _write(token: int, stamp: Dictionary) -> void:
	var row := floori(float(token) / ROW_SLOTS)
	var col := (token % ROW_SLOTS) * WIDTH
	if row >= records.get_height():
		var larger := Image.create(records.get_width(), records.get_height() * 2, false, records.get_format())
		larger.blit_rect(records, Rect2i(Vector2i.ZERO, records.get_size()), Vector2i.ZERO)
		records = larger
	if stamp.has("spray"):
		_write_spray(token, col, row, stamp)
		dirty = true
		return
	var parts := 3 if stamp.brush == "triple" else 1
	records.set_pixel(col, row, Color(parts, stamp.color, 0, 0))
	for part in parts:
		var asset := Frames.asset(stamp, part)
		var entry: Dictionary = Frames.config.assets[asset]
		var index := assets.find(asset)
		var projection := Frames.projection(stamp, asset, part)
		var span := Frames.frame_span(stamp)
		var center := Motion.world_point(stamp, Frames.local_center(stamp, part))
		var radius := -1.0
		if parts > 1:
			var g := C.geometry(stamp.brush, stamp.mods, stamp.active)
			radius = (float(g.point_radius) + 0.36) * float(g.scale)
		var offset := col + 1 + part * 4
		records.set_pixel(offset, row, Color(projection.origin.x, projection.origin.y, projection.x.x, projection.x.y))
		records.set_pixel(offset + 1, row, Color(projection.y.x, projection.y.y,
			float(stamp.started) + Frames.contact_start(stamp, part), (float(entry.end_frame) + 1.0) / span))
		records.set_pixel(offset + 2, row, Color(index % 2 * 1024, floori(index / 2.0) * 512,
			entry.frame_size[1], entry.end_frame))
		records.set_pixel(offset + 3, row, Color(center.x, center.y, radius, 0))
	dirty = true


func _write_spray(token: int, col: int, row: int, stamp: Dictionary) -> void:
	const Shape = preload("res://full_game/spray_shape.gd")
	var s: Dictionary = stamp.spray
	var k := int(s.kind)
	var variant := float(s.get("variant", -1))
	var slot := token - FIRST_STAMP
	var cached := cache.stamp(slot, s)
	records.set_pixel(col, row, Color(-1, stamp.color, k, slot if cached else -1))
	records.set_pixel(col + 1, row, Color(s.origin.x, s.origin.y, s.origin.z, s.length))
	records.set_pixel(col + 2, row, Color(s.axis.x, s.axis.y, s.axis.z, s.width))
	records.set_pixel(col + 3, row, Color(s.cross.x, s.cross.y, s.cross.z, Shape.root_of(s)))
	records.set_pixel(col + 4, row, Color(s.w0 / s.width, stamp.started, s.duration, variant))
	records.set_pixel(col + 5, row, Color(Shape.SIZES[k].x, Shape.SIZES[k].y, 0, 0))


func flush(material: ShaderMaterial) -> void:
	if not dirty:
		return
	if is_instance_valid(cache.viewport):
		material.set_shader_parameter("spray_stamps", cache.viewport.get_texture())
	if texture == null or texture.get_height() != records.get_height():
		texture = ImageTexture.create_from_image(records)
		material.set_shader_parameter("stroke_records", texture)
	else:
		texture.update(records)
	dirty = false
