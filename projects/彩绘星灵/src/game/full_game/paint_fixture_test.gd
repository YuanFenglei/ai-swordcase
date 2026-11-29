extends RefCounted
## Boundary/flow fixtures only. Actual walk-and-fire acceptance lives in paint_system_test.


static func open_node(run: RefCounted) -> bool:
	# Flow fixtures isolate survival; the real proximity timer still runs for two seconds.
	run.data.player = run.data.node.pos + Vector2(0.0, -2.8)
	for frame in 20:
		run.tick_node_activation(0.1)
	return run.data.phase == "battle"


static func enter_portal(run: RefCounted) -> bool:
	# Some boundary fixtures grant victory directly; only the real proximity hold may advance the planet.
	run.level.refresh_portal()
	var portal: Dictionary = run.portal_snapshot()
	if portal.is_empty():
		return false
	run.data.player = portal.pos
	for frame in 20:
		if run.level.tick_portal(0.1):
			return true
	return false


static func coat(run: RefCounted, fraction: float = 0.8) -> void:
	run.paint_system.attach(run.data, run.world_radius, run.characters)
	var node: Dictionary = run.data.node
	var area := 0.0
	for part in 4:
		area += run.paint_system.space.surfaces["node:%d:%d" % [node.id, part]].geometry.area
	var budget := area * fraction
	for part in 4:
		var surface: Dictionary = run.paint_system.space.surfaces["node:%d:%d" % [node.id, part]]
		var record: Dictionary = run.PaintSystem.State.surface_record(run.data, surface.id)
		record.colors.clear()
		for i in surface.geometry.positions.size():
			if budget <= 0:
				break
			record.colors[str(i)] = int(node.schemes[0].color)
			budget -= surface.geometry.weights[i]
		record.revision += 1
	node.paint_started = true
	node.charge = run.PaintSystem.Targets.coverage(run, run.paint_system.space, node)


static func finish_restoration(run: RefCounted) -> void:
	# Advance the actual presentation stage, never edit phase or open the reward directly.
	for frame in 20:
		if run.data.phase != "restoring":
			return
		run.advance(0.1)
