extends RefCounted
## Explicit developer requests; reuse roster admission and encounter entrance transactions.
const C = preload("res://full_game/catalog.gd")
const Enemies = preload("res://full_game/enemy_config.gd")


static func execute(run: RefCounted, command: String) -> String:
	var args := command.strip_edges().split(" ", false)
	if args.is_empty() or args[0] == "help":
		return ("pet <species|random> [1..6]\nenemy [1..60]\n"
			+ "protect <0..3600 seconds>\nstats / help\n星灵ID: " + ", ".join(C.pet_candidates()))
	if args[0] == "stats" and args.size() == 1:
		return JSON.stringify(metrics(run))
	if run.data.is_empty() or run.data.phase == "summary":
		return "请先开始或继续一局游戏"
	match args[0]:
		"pet":
			return _pets(run, args)
		"enemy":
			return _enemies(run, args)
		"capacity":
			return "队伍已不限人数，capacity 指令不再需要；可直接用 pet 添加星灵"
		"protect":
			if args.size() != 2 or not _integer(args[1], 0, 3600):
				return "用法: protect <0..3600 seconds>"
			run.data.invulnerable = float(args[1])
		_:
			return "未知指令，输入 help 查看用法"
	run.commit()
	return "已执行 " + command


static func _integer(value: String, lower: int, upper: int) -> bool:
	return value.is_valid_int() and int(value) >= lower and int(value) <= upper


static func _pets(run: RefCounted, args: PackedStringArray) -> String:
	if args.size() < 2 or args.size() > 3 or (args.size() == 3 and not _integer(args[2], 1, 6)):
		return "用法: pet <species|random> [1..6]"
	var species: String = args[1]
	var candidates: Array = C.pet_candidates()
	if species != "random" and species not in candidates:
		return "该星灵不存在或资源不完整"
	var count := int(args[2]) if args.size() == 3 else 1
	if candidates.is_empty():
		return "没有资源完整的候选"
	for index in count:
		var chosen: String = species
		if species == "random":
			chosen = candidates[run.rng.randi_range(0, candidates.size() - 1)]
		var actor: Dictionary = run.characters.create_starling(chosen)
		run.characters.join(actor)
		run.progression.discover(chosen)
	run.progression.auto_grow()
	run.level.match_colors()
	run.commit()
	return "已添加%d只星灵，队伍%d只" % [count, run.data.slots.size()]


static func _enemies(run: RefCounted, args: PackedStringArray) -> String:
	if args.size() > 2 or (args.size() == 2 and not _integer(args[1], 1, 60)):
		return "用法: enemy [1..60]"
	var count := int(args[1]) if args.size() == 2 else 1
	var accepted := 0
	for index in count:
		var offset: Vector2 = Vector2.from_angle(run.rng.randf() * TAU) * run.rng.randf_range(8, 11)
		var point: Vector2 = run.characters.player_position() + offset
		var archetype: String = Enemies.NORMAL[run.rng.randi_range(0, Enemies.NORMAL.size() - 1)]
		if run.encounters.queue(archetype, point):
			accepted += 1
	run.commit()
	return "已排入%d/%d只敌人；沿用预警、合法落点及人口预算" % [accepted, count]


static func metrics(run: RefCounted) -> Dictionary:
	var state: Dictionary = run.data
	return {"fps": Engine.get_frames_per_second(),
		"static_memory_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphan_nodes": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"video_memory_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"pets": state.get("slots", []).size(), "enemies": state.get("enemies", []).size(),
		"queued": state.get("waves", []).size(), "ground_cells": state.get("ground", {}).size(),
		"stamps": state.get("paint", {}).get("stamps", {}).size()}
