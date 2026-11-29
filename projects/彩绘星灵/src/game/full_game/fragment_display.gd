extends Node3D
## Read-only pickup rendering and inventory-gain feedback, owned by this world.
const C = preload("res://full_game/catalog.gd")
const Restoration = preload("res://full_game/node_restoration.gd")
const Style = preload("res://full_game/render_style.gd")
const TARGET_PIXELS := 24.0
const FEEDBACK_LIFE := 1.0
var markers: Dictionary = {}
var feedback: Dictionary = {}
var _points: Dictionary = {}
var _meshes: Dictionary = {}
var _material: StandardMaterial3D
var _canvas: CanvasLayer
var _font: Font
var _inventory_generation := -1
var _inventory_counts: Array = []
var _last_elapsed := -1.0
var _planet := -1


func setup(font: Font) -> void:
	_font = font
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_material.render_priority = Style.ACTOR_PRIORITY + 1
	_canvas = CanvasLayer.new()
	_canvas.layer = 15
	add_child(_canvas)


func sync(world: Node3D) -> void:
	var data: Dictionary = world.read_model.data
	_observe_inventory(data, int(world.read_model.surfaces.generation))
	var wanted: Dictionary = {}
	for drop in data.fragments:
		var id := int(drop.id)
		var color := clampi(int(drop.color), 0, C.COLORS.size() - 1)
		wanted[id] = true
		_points[id] = Vector2(drop.pos)
		if not markers.has(id):
			var marker := MeshInstance3D.new()
			marker.material_override = _material
			marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			markers[id] = marker
			add_child(marker)
		if int(markers[id].get_meta("color", -1)) != color:
			markers[id].mesh = _mesh(color)
			markers[id].set_meta("color", color)
	for id in markers.keys():
		if not wanted.has(id):
			markers[id].queue_free()
			markers.erase(id)
			_points.erase(id)
	align(world)


func align(world: Node3D) -> void:
	var data: Dictionary = world.read_model.data
	if data.is_empty():
		return
	var camera: Camera3D = world.game.camera
	var moving: bool = not world.read_model.settings.low_fx and not world.read_model.settings.reduce_flash
	var progress := Restoration.reveal_progress(data.restoration) if data.phase == "restoring" else 0.0
	var target: Vector3 = world.normal(data.player) if progress > 0.0 else Vector3.ZERO
	var lift := sin(PI * progress) * 0.6
	var shrink := 1.0 - 0.75 * smoothstep(0.8, 1.0, progress)
	for id in markers:
		var marker: MeshInstance3D = markers[id]
		var point: Vector2 = _points[id]
		var ground: Vector3 = world.position_on(point)
		if progress > 0.0:
			var flight_up := _flight_normal(ground.normalized(), target, progress)
			ground = world.read_model.surfaces.terrain.lift_point(flight_up * world.game.radius)
		var up := ground.normalized()
		var center := ground + up * 0.8
		marker.visible = world.model_range.contains(center, 1.2)
		if not marker.visible:
			continue
		var bob := sin(float(data.elapsed) * 2.5 + float(id)) * 0.06 if moving else 0.0
		marker.position = center + up * (bob + lift)
		marker.visible = world.game.world_point_visible(ground + up * 0.05)
		var pixels := camera.unproject_position(marker.position).distance_to(
			camera.unproject_position(marker.position + camera.global_basis.y)
		)
		var scale_factor := clampf(TARGET_PIXELS / maxf(0.01, pixels * 1.2), 0.3, 1.8)
		marker.scale = Vector3.ONE * scale_factor * shrink
	_align_feedback(world, moving)


func _flight_normal(origin: Vector3, target: Vector3, progress: float) -> Vector3:
	if origin.dot(target) < 0.0 and origin.cross(target).is_zero_approx():
		var axis := origin.cross(Vector3.RIGHT if absf(origin.x) < 0.8 else Vector3.UP).normalized()
		return origin.rotated(axis, PI * progress)
	return origin.slerp(target, progress)


func _triangle(mesh: ImmediateMesh, a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	for point in [a, b, c]:
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(Vector3(point.x, point.y, 0))


func _diamond(mesh: ImmediateMesh, width: float, height: float, color: Color) -> void:
	var corners := [Vector2(0, height), Vector2(width, 0), Vector2(0, -height), Vector2(-width, 0)]
	for index in 4:
		_triangle(mesh, Vector2.ZERO, corners[index], corners[(index + 1) % 4], color)


func _mesh(color_index: int) -> ImmediateMesh:
	if _meshes.has(color_index):
		return _meshes[color_index]
	var color: Color = C.COLORS[color_index]
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 24:
		_triangle(mesh, Vector2.ZERO, Vector2.from_angle(index * TAU / 24.0) * 0.6,
			Vector2.from_angle((index + 1) * TAU / 24.0) * 0.6, Color(color, 0.18))
	_diamond(mesh, 0.45, 0.55, Color("fff9e9"))
	_diamond(mesh, 0.39, 0.49, Color("292333"))
	_triangle(mesh, Vector2(0, 0.42), Vector2(-0.32, 0), Vector2(0, -0.42), color.lightened(0.12))
	_triangle(mesh, Vector2(0, 0.42), Vector2(0.32, 0), Vector2(0, -0.42), color.darkened(0.07))
	_triangle(mesh, Vector2(-0.04, 0.31), Vector2(-0.21, 0.04), Vector2(-0.04, 0.13), Color("fff9e9"))
	mesh.surface_end()
	_meshes[color_index] = mesh
	return mesh


func _clear_feedback() -> void:
	for entry in feedback.values():
		entry.label.queue_free()
	feedback.clear()


func _observe_inventory(data: Dictionary, generation: int) -> void:
	var counts: Array = data.get("fragment_received", data.color_fragments)
	var elapsed := float(data.elapsed)
	var planet := int(data.planet)
	if _inventory_generation != generation or elapsed < _last_elapsed or planet != _planet:
		_inventory_generation = generation
		_inventory_counts = counts.duplicate()
		_last_elapsed = elapsed
		_planet = planet
		_clear_feedback()
		return
	for color in mini(counts.size(), _inventory_counts.size()):
		var gained := int(counts[color]) - int(_inventory_counts[color])
		if gained > 0:
			_gain(color, gained, elapsed)
	_inventory_counts = counts.duplicate()
	_last_elapsed = elapsed


func _gain(color: int, amount: int, elapsed: float) -> void:
	if not feedback.has(color):
		var label := Label.new()
		label.add_theme_font_override("font", _font)
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", C.COLORS[color].lightened(0.1))
		label.add_theme_color_override("font_outline_color", Color("292333"))
		label.add_theme_constant_override("outline_size", 5)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(label)
		feedback[color] = {"label": label, "amount": 0, "started": elapsed}
	var entry: Dictionary = feedback[color]
	entry.amount = int(entry.amount) + amount if elapsed - float(entry.started) < FEEDBACK_LIFE else amount
	entry.started = elapsed
	entry.label.text = "%s碎片 +%d" % [C.COLOR_NAMES[color], int(entry.amount)]


func _align_feedback(world: Node3D, moving: bool) -> void:
	var elapsed := float(world.read_model.data.elapsed)
	var anchor: Vector3 = world.position_on(world.read_model.data.player, 1.9)
	var screen: Vector2 = world.game.camera.unproject_position(anchor)
	var rect: Rect2 = world.game.hud.playfield_rect()
	var colors: Array = feedback.keys()
	colors.sort()
	var row := 0
	for color in colors:
		var entry: Dictionary = feedback[color]
		var age := elapsed - float(entry.started)
		if age >= FEEDBACK_LIFE:
			entry.label.queue_free()
			feedback.erase(color)
			continue
		var label: Label = entry.label
		label.visible = world.game.world_point_visible(anchor)
		var rise := age * 8.0 if moving else 0.0
		label.position = Vector2(
			clampf(screen.x + 22, rect.position.x, rect.end.x - label.get_minimum_size().x),
			clampf(screen.y - 20 - row * 22 - rise, rect.position.y, rect.end.y - 22)
		)
		label.modulate.a = clampf((FEEDBACK_LIFE - age) / 0.25, 0, 1)
		row += 1
