extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Per-frame radial CDF over actual paintable artwork, cached once per archetype.
## An empty part of an atlas cell never consumes a damage colour's area share.
const BINS := 1024
const FRAME_SIZE := 128
static var cache: Dictionary = {}
static var coordinates := PackedInt32Array()


static func texture_for(archetype: String, art: Texture2D) -> ImageTexture:
	var _startup_span := StartupTrace.scope("body_dye_rank.gd:texture_for")
	if cache.has(archetype):
		return cache[archetype]
	var image := art.get_image()
	var frame_count := (art.get_width() / FRAME_SIZE) * (art.get_height() / FRAME_SIZE)
	var values := PackedFloat32Array()
	values.resize(BINS * frame_count)
	if coordinates.is_empty():
		for y in FRAME_SIZE:
			for x in FRAME_SIZE:
				var local := Vector2((x + 0.5) / FRAME_SIZE - 0.5, (y + 0.5) / FRAME_SIZE - 0.48)
				var angle := local.angle()
				var lobes := sin(angle * 7.0 + 0.8) * 0.085 + sin(angle * 11.0 - 0.4) * 0.035
				var grain := sin(local.x * 43.0 + sin(local.y * 23.0)) * 0.025
				var area := clampf(
					local.length_squared() / 0.49 * (1.0 + lobes + grain), 0.0, 0.9999
				)
				coordinates.append(mini(BINS - 1, int(area * BINS)))
	for frame in frame_count:
		var histogram := PackedInt32Array()
		histogram.resize(BINS)
		var count := 0
		var origin := Vector2i(frame % 16, frame / 16) * FRAME_SIZE
		# Native alpha bounds skip the transparent margins around each pose.
		var cell := image.get_region(Rect2i(origin, Vector2i.ONE * FRAME_SIZE))
		var bounds := cell.get_used_rect()
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				if paintable(cell.get_pixel(x, y)):
					histogram[coordinates[y * FRAME_SIZE + x]] += 1
					count += 1
		var cumulative := 0
		for bin in BINS:
			var midpoint := (float(cumulative) + histogram[bin] * 0.5) / maxf(1.0, count)
			values[frame * BINS + bin] = midpoint
			cumulative += histogram[bin]
	var ranks := Image.create_from_data(BINS, frame_count, false, Image.FORMAT_RF, values.to_byte_array())
	var texture := ImageTexture.create_from_image(ranks)
	cache[archetype] = texture
	return texture


static func paintable(pixel: Color) -> bool:
	var linear := pixel.srgb_to_linear()
	return pixel.a >= 0.3 and (linear.r + linear.g + linear.b) / 3.0 >= 0.07
