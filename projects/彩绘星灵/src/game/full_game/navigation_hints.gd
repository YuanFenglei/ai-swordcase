extends RefCounted
## Screen-edge hints and world labels share one visibility test.
const Config = preload("res://full_game/enemy_config.gd")


static func visible(game: Node3D, point: Vector2) -> bool:
	var position: Vector3 = game.world.position_on(point, 1.0)
	return game.world_point_visible(position) and game.hud.playfield_rect().has_point(
		game.camera.unproject_position(position)
	)


static func append_hint(game: Node3D, output: Array, point: Vector2, title: String, kind: String) -> void:
	if visible(game, point):
		return
	var position: Vector3 = game.world.position_on(point, 1.0)
	var rect: Rect2 = game.hud.playfield_rect()
	var center := rect.get_center()
	var direction: Vector2 = game.camera.unproject_position(position) - center
	if game.camera.is_position_behind(position):
		direction = -direction
	if direction.length_squared() < 0.0001:
		direction = Vector2.DOWN
	var half := rect.size * 0.5
	var factor := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	var edge := center + direction * factor
	var viewport: Vector2 = game.get_viewport().get_visible_rect().size
	var arrow := "◀ " if direction.x < 0 else "▶ "
	if absf(direction.y) * half.x > absf(direction.x) * half.y:
		arrow = "▲ " if direction.y < 0 else "▼ "
	output.append({"x": edge.x / viewport.x, "y": edge.y / viewport.y, "text": title, "kind": kind, "arrow": arrow})


static func target_node(run: RefCounted) -> Dictionary:
	var d: Dictionary = run.data
	if d.is_empty() or d.phase in ["menu", "summary"]:
		return {}
	if d.phase in ["battle", "restoring", "reward"]:
		return d.node
	for node in d.map_nodes:
		if int(node.id) == int(d.get("nav_node", -1)) and run.available_node(node):
			return node
	if d.phase == "explore" and not _portal(run).is_empty():
		return {}
	if int(d.planet_clears) >= 3 and not d.planet_won:
		return d.map_nodes[6]
	for node in d.map_nodes:
		if run.available_node(node):
			return node
	return {}


static func boss_guided(run: RefCounted) -> bool:
	var target := target_node(run)
	return target.get("type", "") == "boss" and run.available_node(target)


static func stele_text(value: Variant) -> String:
	return str(value).replace("回彩碑", "彩碑").replace("小节点", "彩碑").replace("节点", "彩碑")


static func display_title(node: Dictionary) -> String:
	return stele_text(node.get("title", "安全起点"))


static func _portal(view: RefCounted) -> Dictionary:
	var portal: Variant = view.get("portal")
	return portal if portal is Dictionary else {}


static func objective(view: RefCounted) -> Dictionary:
	var target := target_node(view)
	if target.is_empty():
		if view.data.get("phase") == "explore":
			var portal := _portal(view)
			if not portal.is_empty():
				return {"title": portal.title, "pos": portal.pos, "kind": "portal"}
		return {}
	if target.cleared:
		return {}
	var goal := {"title": display_title(target), "pos": target.pos, "id": target.id,
		"kind": "boss" if target.type == "boss" else "node"}
	if target.type == "boss" and view.data.phase == "battle":
		for enemy in view.data.enemies:
			if enemy.boss and enemy.hp > 0 and not enemy.get("dormant", false):
				goal.title = Config.NAMES.get(enemy.get("archetype", ""), "Boss")
				goal.pos = enemy.pos
				break
	return goal


static func collect(game: Node3D, goal: Dictionary) -> Array:
	var output: Array = []
	if not goal.is_empty():
		append_hint(game, output, goal.pos, goal.title, goal.kind)
	return output
