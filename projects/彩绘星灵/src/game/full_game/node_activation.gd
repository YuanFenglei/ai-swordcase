extends RefCounted
## Shared proximity hold clock. The level owns eligibility and the action after activation.
const DURATION := 2.0
const RANGE := 3.0


static func available(node: Dictionary, planet_clears: int) -> bool:
	return not node.get("cleared", true) and (node.get("type", "") != "boss" or planet_clears >= 3)


static func progress(node: Dictionary) -> float:
	return clampf(float(node.get("activation_elapsed", 0.0)) / DURATION, 0.0, 1.0)


static func tick(nodes: Array, current: Dictionary, delta: float, eligible: bool) -> Dictionary:
	var changed := false
	for node in nodes:
		if int(node.id) != int(current.id) and not node.cleared and node.locked.is_empty():
			changed = _reset(node) or changed
	var result := tick_hold(current, delta, eligible)
	result.changed = result.changed or changed
	return result


static func tick_hold(record: Dictionary, delta: float, eligible: bool) -> Dictionary:
	if not eligible:
		return {"changed": _reset(record), "ready": false}
	var elapsed := minf(DURATION, float(record.get("activation_elapsed", 0.0)) + delta)
	if elapsed >= DURATION - 0.000001:
		elapsed = DURATION
	record.activation_elapsed = elapsed
	return {"changed": true, "ready": elapsed >= DURATION}


static func _reset(node: Dictionary) -> bool:
	if float(node.get("activation_elapsed", 0.0)) > 0.0:
		node.activation_elapsed = 0.0
		return true
	return false


static func valid(state: Dictionary) -> bool:
	if state.is_empty():
		return true
	var nodes: Variant = state.get("map_nodes", [])
	if not nodes is Array or not state.get("node", {}) is Dictionary:
		return false
	var all_nodes: Array = nodes.duplicate()
	all_nodes.append(state.get("node", {}))
	for node in all_nodes:
		if not node is Dictionary:
			return false
		var elapsed: Variant = node.get("activation_elapsed", 0.0)
		if not (elapsed is int or elapsed is float):
			return false
		if not is_finite(float(elapsed)) or elapsed < 0.0 or elapsed > DURATION:
			return false
	return true
