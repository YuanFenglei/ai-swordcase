extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Per-world material ownership; no simulation state or shared imported mesh mutation.
const Palette = preload("res://full_game/style_palette.gd")
const Surface = preload("res://full_game/comic_surface.gdshader")
const Outline = preload("res://full_game/comic_outline.gdshader")
const Sticker = preload("res://full_game/sticker.gdshader")
const ActorForeground = preload("res://full_game/actor_foreground.gdshader")
const GROUND_4K := "res://full_game/art/星球地表/春季草原溪流-4096.png"
const GROUND_8K := "res://full_game/art/星球地表/春季草原溪流-8192.png"
const GroundLayout = preload("res://full_game/art/星球地表/春季草原溪流.png")
const ACTOR_PRIORITY := 100
var palette: Palette = preload("res://full_game/paper_theme.tres")
var materials: Dictionary = {}
var environment_materials: Array[ShaderMaterial] = []
var restoration_stamp := 0
var _desktop_ground_8k := false
var _ground_quality := -1


func environment(color: Color, outlined: bool = true) -> ShaderMaterial:
	var key := "environment:" + str(color) + str(outlined)
	if materials.has(key):
		return materials[key]
	var mat := surface(color, outlined).duplicate() as ShaderMaterial
	register_environment(mat)
	materials[key] = mat
	return mat


func register_environment(mat: ShaderMaterial, owner: Node = null) -> void:
	mat.set_shader_parameter("environment_surface", true)
	if not environment_materials.has(mat):
		environment_materials.append(mat)
		restoration_stamp = 0
	if owner != null:
		var release := _unregister_environment.bind(mat)
		if not owner.tree_exiting.is_connected(release):
			owner.tree_exiting.connect(release, CONNECT_ONE_SHOT)


func _unregister_environment(mat: ShaderMaterial) -> void:
	environment_materials.erase(mat)
	restoration_stamp = 0


func sync_restoration(regions: Array, radius: float, reveal := Vector4(0.0, 0.0, 0.0, -1.0)) -> void:
	var stamp := hash([regions, radius, reveal, environment_materials.size()])
	if restoration_stamp == stamp:
		return
	restoration_stamp = stamp
	var packed := PackedVector4Array()
	var visual := PackedFloat32Array()
	visual.resize(12)
	for index in 12:
		var item := Vector4.ZERO
		if index < regions.size():
			var p: Vector2 = regions[index].pos
			var normal := Vector3.UP
			if p.length() > 0.00001:
				normal = (
					Basis(Vector3.UP.cross(Vector3(p.x, 0, p.y)).normalized(), p.length() / radius)
					* Vector3.UP
				)
			var center := normal * radius
			item = Vector4(center.x, center.y, center.z, float(regions[index].radius))
			visual[index] = float(regions[index].get("visual_radius", item.w))
		packed.append(item)
	for mat in environment_materials:
		mat.set_shader_parameter("planet_radius", radius)
		mat.set_shader_parameter("restored_count", mini(12, regions.size()))
		mat.set_shader_parameter("restored_regions", packed)
		mat.set_shader_parameter("restored_visual_radii", visual)
		mat.set_shader_parameter("planet_reveal", reveal)


func surface(color: Color, outlined: bool = true) -> ShaderMaterial:
	var key := str(color) + str(outlined)
	if materials.has(key):
		return materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = Surface
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("shadow_tint", palette.shade)
	mat.set_shader_parameter("texture_strength", palette.texture_strength)
	if outlined:
		var outline := ShaderMaterial.new()
		outline.shader = Outline
		outline.set_shader_parameter("ink", palette.ink)
		outline.set_shader_parameter("width_pixels", palette.outline_pixels)
		mat.next_pass = outline
	materials[key] = mat
	return mat


func sticker(sprite: Sprite3D, body: bool = false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://full_game/body.gdshader") if body else Sticker
	mat.set_shader_parameter("art", sprite.texture)
	mat.set_shader_parameter("atlas", Vector2(sprite.hframes, sprite.vframes))
	mat.set_shader_parameter("ink_color", palette.ink.darkened(0.5))
	sprite.material_override = mat
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func actor_foreground(
	sprite: Sprite3D, radius: float, body: bool = false, outline: bool = true
) -> void:
	var mat: ShaderMaterial = sprite.material_override
	mat.shader = ActorForeground
	mat.render_priority = ACTOR_PRIORITY
	mat.set_shader_parameter("planet_radius", radius)
	mat.set_shader_parameter("painted_body", body)
	mat.set_shader_parameter("occlusion_outline", outline)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func apply_model(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		# Preserve source material slots/textures. Overrides belong to this instance.
		for index in node.mesh.get_surface_count():
			var source: Material = node.get_active_material(index)
			if source is ShaderMaterial:
				continue
			var color := Color.WHITE
			if source is BaseMaterial3D:
				color = source.albedo_color
			var mat := surface(color).duplicate() as ShaderMaterial
			var inner := mat.next_pass.duplicate() as ShaderMaterial
			var outer := ShaderMaterial.new()
			outer.shader = Outline
			outer.set_shader_parameter("ink", Color.WHITE)
			outer.set_shader_parameter("width_pixels", palette.outline_pixels + 2.2)
			inner.next_pass = outer
			mat.next_pass = inner
			if source is BaseMaterial3D and source.albedo_texture != null:
				mat.set_shader_parameter("use_texture", true)
				mat.set_shader_parameter("albedo_texture", source.albedo_texture)
			node.set_surface_override_material(index, mat)
	for child in node.get_children():
		apply_model(child)


func ground_image() -> Image:
	# Decoration siting must not react to the finer visual brushwork.
	return GroundLayout.get_image()


static func supports_ground_8k() -> bool:
	# BPTC hardware keeps all 8K levels in roughly the space of one uncompressed 4K texture.
	return OS.has_feature("pc") and DisplayServer.get_name() != "headless" and OS.has_feature("bptc")


func sync_ground_quality(material: ShaderMaterial, low_effects: bool) -> void:
	var quality := int(_desktop_ground_8k and not low_effects)
	if quality == _ground_quality:
		return
	_ground_quality = quality
	var texture: Texture2D
	if quality == 1 and ResourceLoader.exists(GROUND_8K, "Texture2D"):
		texture = load(GROUND_8K) as Texture2D
	if texture == null or texture.get_size() != Vector2(8192, 4096):
		texture = load(GROUND_4K) as Texture2D
	material.set_shader_parameter("ground_texture", texture)


func configure(game: Node3D) -> void:
	var _startup_span := StartupTrace.scope("render_style.gd:configure")
	# Rendering style must not replace the user's spherical 3C configuration.
	game.planet_material.set_shader_parameter("stroke_masks",
		preload("res://full_game/art/颜料攻击/ground_masks.png"))
	game.planet_material.set_shader_parameter("pigment_palette",
		PackedColorArray(preload("res://full_game/catalog.gd").COLORS))
	game.planet_material.set_shader_parameter("paper", palette.paper)
	game.planet_material.set_shader_parameter("ground_color", palette.ground)
	game.planet_material.set_shader_parameter("pavement", palette.pavement)
	game.planet_material.set_shader_parameter("shadow_tint", palette.shade)
	game.planet_material.set_shader_parameter("texture_strength", palette.texture_strength)
	game.planet_material.set_shader_parameter("radius", game.radius)
	_desktop_ground_8k = supports_ground_8k()
	sync_ground_quality(game.planet_material, bool(game.run.settings.low_fx))
	game.planet_material.set_shader_parameter("use_ground_texture", true)
	game.planet_material.set_shader_parameter("environment_surface", true)
	for child in game.get_children():
		if child is WorldEnvironment:
			child.environment.ambient_light_energy = 0.0
		if child is DirectionalLight3D:
			child.rotation_degrees = Vector3(-35, -38, 0)
			child.light_color = Color.WHITE
			child.light_energy = 1.0
			child.shadow_enabled = true
			child.directional_shadow_max_distance = 65.0
			child.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			child.shadow_blur = 0.0
	sticker(game.hero.sprite)
	actor_foreground(game.hero.sprite, game.radius)
	game.hero.sprite.material_override.set_shader_parameter("original_art", true)
	game.hero.rotation.x = 0.0
	for child in game.player.get_children():
		if child is MeshInstance3D and child != game.facing_arrow:
			child.hide()
	var facing_material := surface(palette.accent, false).duplicate() as ShaderMaterial
	facing_material.shader = preload("res://full_game/surface_overlay.gdshader")
	game.facing_arrow.material_override = facing_material
