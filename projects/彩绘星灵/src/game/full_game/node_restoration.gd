extends RefCounted
## Shared presentation timing and detached visual regions; level owns stage transitions.
const Coordinates = preload("res://full_game/paint_coordinates.gd")
const REVEAL_SECONDS := 1.5
const HOLD_SECONDS := 0.3
const DURATION := REVEAL_SECONDS + HOLD_SECONDS
const VISUAL_RADIUS := 34.0
const Protection = preload("res://full_game/paint_protection.gd")


static func battle_rim(state: Dictionary, radius: float) -> Vector4:
	if state.get("phase") != "battle":
		return Vector4.ZERO
	var center := Protection.Coordinates.position(state.node.pos, radius)
	var chord := 2.0 * radius * sin(Protection.node_radius(state.node) / (2.0 * radius))
	return Vector4(center.x, center.y, center.z, chord)


static func regions(state: Dictionary) -> Array:
	var visible: Array = state.get("restored", []).duplicate(true)
	var presentation: Dictionary = state.get("restoration", {})
	var node_id := int(presentation.get("node_id", -1)) if state.get("phase") == "restoring" else -1
	var progress := reveal_progress(presentation)
	for region in visible:
		var scale := progress if node_id >= 0 and int(region.get("id", -1)) == node_id else 1.0
		region.visual_radius = VISUAL_RADIUS * scale
		region.radius = float(region.radius) * scale
	return visible


# Unit sphere direction (xyz) and visual progress (w). A won planet stays
# coloured until the next planet resets planet_won, including on a saved run.
static func planet_reveal(state: Dictionary, radius: float) -> Vector4:
	if not state.get("planet_won", false):
		return Vector4(0.0, 0.0, 0.0, -1.0)
	var node: Dictionary = state.get("node", {})
	if state.get("phase", "") != "restoring" or node.get("type", "") != "boss":
		return Vector4(0.0, 0.0, 0.0, 1.0)
	var point: Vector2 = node.get("pos", Vector2.ZERO)
	var direction := Coordinates.normal(point, radius)
	return Vector4(direction.x, direction.y, direction.z, reveal_progress(state.get("restoration", {})))


static func reveal_progress(presentation: Dictionary) -> float:
	return smoothstep(0.0, 1.0, clampf(float(presentation.get("elapsed", 0.0)) / REVEAL_SECONDS, 0.0, 1.0))


static func valid(state: Dictionary) -> bool:
	if state.get("phase", "") != "restoring":
		return not state.has("restoration")
	if not state.get("restoration") is Dictionary:
		return false
	var value: Dictionary = state.restoration
	var elapsed: Variant = value.get("elapsed")
	if not (elapsed is float or elapsed is int):
		return false
	if not is_finite(float(elapsed)) or elapsed < 0.0 or elapsed > DURATION:
		return false
	if not value.get("node_id") is int and not value.get("node_id") is float:
		return false
	if not is_finite(float(value.node_id)) or value.node_id != int(value.node_id):
		return false
	if value.node_id != state.node.id:
		return false
	if not state.node.cleared or state.panel != "" or not state.pending_reward.is_empty():
		return false
	if state.node.type != "boss" and state.get("reward_choices", []).is_empty():
		return false
	return state.restored.any(func(region: Dictionary) -> bool:
		return region.id == value.node_id)
