extends RefCounted
## Project the planet's two layers and animated masks onto grass and small props.
const PARAMETERS := [&"spray_masks", &"spray_stamps", &"ground_pages", &"stroke_records", &"stroke_masks",
	&"pigment_palette",
	&"paint_grid_half", &"paint_fold", &"paint_assist", &"reduce_paint_flash"]
var bound_material: ShaderMaterial
var bound_pages: Texture2DArray
var bound_records: ImageTexture
var bound_spray: Texture2D
var flags := -1


func update(world: Node3D) -> void:
	var decor := world.static_root.get_node_or_null("SpringDecor/SpringDecorMesh") as MeshInstance3D
	if decor == null:
		bound_material = null
		bound_pages = null
		bound_records = null
		return
	var material: ShaderMaterial = decor.material_override
	var pages: RefCounted = world.paint_pages
	var current_flags := int(world.last_paint_settings) | (int(pages.folds_at_antipode) << 2)
	var spray: Texture2D = world.game.planet_material.get_shader_parameter("spray_stamps")
	if (spray != bound_spray or bound_material != material or bound_pages != pages.texture
		or bound_records != pages.strokes.texture or flags != current_flags):
		bound_spray = spray
		bound_material = material
		bound_pages = pages.texture
		bound_records = pages.strokes.texture
		flags = current_flags
		for parameter in PARAMETERS:
			material.set_shader_parameter(parameter, world.game.planet_material.get_shader_parameter(parameter))
		material.set_shader_parameter("ground_dye_radius", world.game.radius)
	material.set_shader_parameter("paint_clock", float(world.read_model.data.elapsed))
