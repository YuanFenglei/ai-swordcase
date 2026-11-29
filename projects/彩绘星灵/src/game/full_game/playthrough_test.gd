extends SceneTree
## Behavioural controller uses the same movement limit, actions and combat tick.
## No direct damage, forced clear, invulnerability or resource grants.
const Run = preload("res://full_game/run_state.gd")
var run = Run.new()
var steps = 0
var completed = 0
var previous = -1
var trace = []
var refill = false


func _initialize() -> void:
	run.save_path = "user://full_game_playthrough_test.json"
	run.new_run(8402)
	while steps < 48000 and run.data.phase != "summary":
		steps += 1
		var d = run.data
		var target: Vector2 = d.player
		if d.step != previous:
			previous = d.step
			var record = {
				"step": d.step,
				"health": d.health,
				"team": d.slots.size(),
				"ink": d.ink.duplicate(),
				"seconds": d.elapsed
			}
			trace.append(record)
			print("PLAYTHROUGH_NODE ", record)
		# Use the same legal growth actions a player can choose after a reward.
		if run.safe():
			for keep in d.slots.duplicate():
				for material in d.slots.duplicate():
					if (
						keep.id != material.id
						and keep.species == material.species
						and material.stage == 1
						and keep.stage < 3
					):
						run.evolve(keep.id, material.id)
			var strongest = run.current_source()
			for slot in d.slots:
				if slot.stage > strongest.stage:
					strongest = slot
			if strongest.id != run.current_source().id:
				run.select_starling(strongest.id)
		if d.panel == "route":
			run.route(int(d.step) % 2)
			continue
		if d.panel == "upgrades":
			var pick = 0
			for i in d.upgrade_choices.size():
				if d.upgrade_choices[i].id in ["power", "heal", "heart"]:
					pick = i
			run.upgrade(pick)
			continue
		if d.panel == "reward":
			run.reward("replace", int(d.slots[0].id))
			continue
		if d.phase == "camp":
			run.camp("heal" if d.health < d.max_health else "target", "fox")
			continue
		if not d.partner.is_empty():
			target = d.partner.pos
		elif d.phase == "explore":
			var color = int(d.node.schemes[0].color)
			if d.color != color:
				run.select_color(color)
			target = d.node.pos + Vector2(0, 2.6)
			if d.ink[color] < 24 and float(d.node.charge) == 0 and d.effects.is_empty():
				refill = true
			if refill:
				target = d.node.rest_pos
				if d.firing:
					run.set_firing()
				if d.ink[color] >= 39.9:
					refill = false
			elif d.player.distance_to(d.node.pos) > 2.9:
				# Do not spend red ink while travelling between separated districts.
				if d.firing:
					run.set_firing()
			elif not d.firing:
				run.set_firing()
		elif d.phase == "battle":
			var best = 0
			for i in 6:
				if d.ink[i] > d.ink[best]:
					best = i
			if d.ink[int(d.color)] < 8 and d.color != best:
				run.select_color(best)
			var nearest: Dictionary = {}
			var distance = 999.0
			for enemy in d.enemies:
				if d.player.distance_to(enemy.pos) < distance:
					nearest = enemy
					distance = d.player.distance_to(enemy.pos)
			if not nearest.is_empty():
				var away: Vector2 = (d.player - nearest.pos).normalized()
				if away.length() < 0.01:
					away = Vector2.RIGHT
				target = (
					nearest.pos
					+ away * (2.5 if run.current_source().species in ["base", "fox"] else 3.4)
				)
				# Side-step a locked telegraph rather than taking damage at its centre.
				for enemy in d.enemies:
					if enemy.attack > 0:
						var hazard: Vector2 = enemy.attack_pos
						var safe_radius = 4.5 if enemy.boss else 2.6
						if d.player.distance_to(hazard) < safe_radius:
							var escape: Vector2 = (d.player - hazard).normalized()
							if escape.length() < 0.1:
								escape = Vector2(-away.y, away.x)
							target = hazard + escape * safe_radius
				# A real active action only when its fixed-cost resource is available.
				if d.battle_time > 8 and int(d.battle_time * 10) % 60 == 0:
					for slot in d.slots:
						if not slot.used:
							run.active(int(slot.id))
							break
			else:
				target = d.node.pos + Vector2(0, 2.5)
		var movement = target - d.player
		if movement.length() > 0.05:
			for obstacle in d.node.get("obstacles", []):
				var radial: Vector2 = d.player - obstacle.pos
				var radius = float(obstacle.radius) + 0.6
				if (
					(
						(
							Geometry2D
							. get_closest_point_to_segment(obstacle.pos, d.player, target)
							. distance_to(obstacle.pos)
						)
						< radius
					)
					and radial.length() < radius + 1.0
				):
					var side = signf(radial.cross(target - obstacle.pos))
					if side == 0:
						side = 1
					movement = (
						(
							Vector2(-radial.y, radial.x).normalized() * side
							+ radial.normalized() * 0.4
						)
						. normalized()
					)
					target = d.player + movement
			d.facing = movement.normalized()
			var next: Vector2 = d.player.move_toward(
				target, 0.1 * 5.0 * (1.0 + 0.08 * float(d.upgrades.get("speed", 0)))
			)
			var constrained = run.constrain_motion(d.player, next)
			if constrained == d.player:
				var perpendicular = Vector2(-movement.y, movement.x).normalized()
				constrained = run.constrain_motion(d.player, d.player + perpendicular * 0.5)
			d.player = constrained
		run.tick(0.1)
	var success = (
		run.data.result == "星核恢复" and run.data.normal_clears == 8 and run.data.elite_clears == 2
	)
	print(
		"FULL_GAME_PLAYTHROUGH result=",
		run.data.result,
		" steps=",
		steps,
		" seconds=",
		run.data.elapsed,
		" clears=",
		run.data.normal_clears,
		"/",
		run.data.elite_clears,
		" health=",
		run.data.health,
		" kills=",
		run.data.kills
	)
	if not success:
		print(
			"PLAYTHROUGH_STUCK ",
			run.data.phase,
			" player=",
			run.data.player,
			" core=",
			run.data.node,
			" enemies=",
			run.data.enemies,
			" ink=",
			run.data.ink,
			" color=",
			run.data.color
		)
	var report = {
		"passed": success,
		"result": run.data.result,
		"ticks": steps,
		"seconds": run.data.elapsed,
		"ordinary": run.data.normal_clears,
		"elite": run.data.elite_clears,
		"kills": run.data.kills,
		"trace": trace,
		"method": "Behavioural movement/actions; no damage, health, ink or completion cheats"
	}
	report.run_state_sha256 = FileAccess.get_sha256("res://full_game/run_state.gd")
	report.catalog_sha256 = FileAccess.get_sha256("res://full_game/catalog.gd")
	var file = FileAccess.open("res://full_game/playthrough-verification.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	quit(0 if success else 1)
