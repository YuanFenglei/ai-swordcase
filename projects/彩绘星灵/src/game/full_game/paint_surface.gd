extends RefCounted
## GPU coverage map is a view of authoritative cells; it never writes simulation data.
var texture: ImageTexture
var identity_texture: ImageTexture
var wet_texture: ImageTexture
var coverage_image: Image
var material := ShaderMaterial.new()


func _init() -> void:
	material.shader = preload("res://full_game/paint.gdshader")
	material.render_priority = -1


func rebuild(world: Node3D, cells: Dictionary, colors: Array, settings: Dictionary) -> void:
	var flat_tiles: Array = []
	var flat_colors: Array[int] = []
	for tile in cells.values():
		var flat: Dictionary = {}
		if tile.has("layers"):
			for layer in tile.layers:
				if not layer.has("stamp_id"):
					flat = layer
		elif not tile.has("stamp_id"):
			flat = tile
		if not flat.is_empty():
			flat_tiles.append(tile)
			flat_colors.append(int(flat.color))
	if flat_tiles.is_empty():
		world.ground_mesh.visible = false
		world.ground_mesh.mesh = null
		coverage_image = null
		return
	var mesh := ImmediateMesh.new()
	world.ground_mesh.mesh = mesh
	world.ground_mesh.visible = true
	var first: Vector2 = flat_tiles[0].pos
	var minimum := Vector2i(floor(first.x * 2.0), floor(first.y * 2.0))
	var maximum := minimum
	for tile in flat_tiles:
		var cell := Vector2i(floor(tile.pos.x * 2.0), floor(tile.pos.y * 2.0))
		minimum = minimum.min(cell)
		maximum = maximum.max(cell)
	minimum -= Vector2i.ONE * 2
	maximum += Vector2i.ONE * 3
	var size := maximum - minimum
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var identities := Image.create(size.x, size.y, false, Image.FORMAT_R8)
	identities.fill(Color.BLACK)
	var wet := Image.create(size.x, size.y, false, Image.FORMAT_RF)
	wet.fill(Color.BLACK)
	for i in flat_tiles.size():
		var tile: Dictionary = flat_tiles[i]
		var cell := Vector2i(floor(tile.pos.x * 2.0), floor(tile.pos.y * 2.0)) - minimum
		var fade := 0.0 if float(tile.life) == 0.0 else 0.7 * (1.0 - clampf(float(tile.life) / 3.0, 0.0, 1.0))
		var colour: Color = colors[flat_colors[i]].lerp(Color("707d7d"), fade)
		image.set_pixelv(cell, colour)
		wet.set_pixelv(cell, Color(float(tile.get("wet_at", -10.0)), 0, 0))
		identities.set_pixelv(cell, Color(float(flat_colors[i]) / 5.0, 0, 0))
	coverage_image = image
	if texture != null and texture.get_size() == Vector2(size):
		texture.update(image)
		identity_texture.update(identities)
		wet_texture.update(wet)
	else:
		texture = ImageTexture.create_from_image(image)
		identity_texture = ImageTexture.create_from_image(identities)
		wet_texture = ImageTexture.create_from_image(wet)
	material.set_shader_parameter("wet_map", wet_texture)
	material.set_shader_parameter("paint_clock", float(world.read_model.data.elapsed))
	material.set_shader_parameter("paint_map", texture)
	material.set_shader_parameter("identity_map", identity_texture)
	material.set_shader_parameter("map_origin", Vector2(minimum) * 0.5)
	material.set_shader_parameter("map_size", Vector2(size) * 0.5)
	material.set_shader_parameter("color_assist", settings.color_assist)
	material.set_shader_parameter("low_fx", settings.low_fx)
	material.set_shader_parameter("reduce_flash", settings.reduce_flash)
	world.ground_mesh.material_override = material
	world.ground_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tessellation follows the sphere, including paint accumulated across node boundaries.
	for y in range(0, size.y, 4):
		for x in range(0, size.x, 4):
			var a := Vector2(x, y)
			var b := Vector2(mini(x + 4, size.x), mini(y + 4, size.y))
			for point in [a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)]:
				mesh.surface_set_uv(point / Vector2(size))
				mesh.surface_set_normal(world.normal((Vector2(minimum) + point) * 0.5))
				mesh.surface_add_vertex(world.position_on((Vector2(minimum) + point) * 0.5, 0.065))
	mesh.surface_end()
