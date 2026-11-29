extends RefCounted
## The level owns this transient exit; positions are derived from the completed planet.
const Hold = preload("res://full_game/node_activation.gd")
const Protection = preload("res://full_game/paint_protection.gd")
const Spatial = preload("res://full_game/spatial_adapter.gd")
const TITLE := "星旅传送门"

var _exit: Dictionary = {}


func reset() -> void:
	_exit.clear()


func place(state: Dictionary, spatial: Spatial) -> void:
	if not _exit.is_empty() or not state.get("planet_won", false) or state.phase == "summary":
		return
	if state.phase == "restoring" and state.node.type == "boss":
		return
	for node in state.map_nodes:
		if node.type != "boss":
			continue
		# Stay outside the final battle's rim so stopping after victory cannot start a trip.
		var position = _find_position(node, spatial)
		if position is Vector2:
			_exit = {"pos": position, "activation_elapsed": 0.0}
		return


func _find_position(node: Dictionary, spatial: Spatial) -> Variant:
	var center: Vector2 = node.pos
	var first := (-center).angle()
	var inner := Protection.node_radius(node) + Hold.RANGE + 2.0
	for extra in [0.0, 4.0, 8.0, 12.0]:
		for index in 16:
			var offset := Vector2.from_angle(first + float(index) * TAU / 16.0) * (inner + float(extra))
			var point := center + offset
			if spatial.exit_site_clear(point, Hold.RANGE):
				return point
	return null


func _in_reach(player: Vector2, spatial: Spatial) -> bool:
	return (not _exit.is_empty() and player.distance_to(_exit.pos) <= Hold.RANGE
		and spatial.line_clear(player, _exit.pos))


func tick(delta: float, allowed: bool, player: Vector2, spatial: Spatial) -> bool:
	return not _exit.is_empty() and Hold.tick_hold(_exit, delta, allowed and _in_reach(player, spatial)).ready


func ready(player: Vector2, spatial: Spatial) -> bool:
	return Hold.progress(_exit) >= 1.0 and _in_reach(player, spatial)


func snapshot(allowed: bool, player: Vector2, spatial: Spatial) -> Dictionary:
	if _exit.is_empty():
		return {}
	var distance := player.distance_to(_exit.pos)
	var nearby := allowed and _in_reach(player, spatial)
	var progress := Hold.progress(_exit)
	var label := "%.1f秒后前往下一颗星球" % (Hold.DURATION * (1.0 - progress))
	if not nearby:
		label = "前方有遮挡" if distance <= Hold.RANGE and allowed else "3米内停留2秒前往下一颗星球"
	return {"pos": _exit.pos, "title": TITLE, "progress": progress, "nearby": nearby, "label": label}
