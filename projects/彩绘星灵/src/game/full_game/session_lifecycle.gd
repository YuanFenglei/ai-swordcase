extends RefCounted
## Session record lifecycle. No engine objects, tick scheduling or file access.
const PaintState = preload("res://full_game/paint_state.gd")


static func create(rng: RandomNumberGenerator) -> Dictionary:
	var data := {
		"seed": rng.seed,
		"rng": rng.state,
		"phase": "explore",
		"panel": "",
		"health": 5.0,
		"max_health": 5.0,
		"ink": [60.0, 60.0, 60.0, 60.0, 60.0, 60.0],
		"color": 0,
		"firing": true,
		"cooldown": 0.0,
		"recovery": 0.0,
		"slots": [],
		"selected_slot_id": 0,
		"capacity": 0, # Legacy v3 field; zero means no gameplay capacity limit.
		"next_id": 0,
		"join_sequence": 0,
		"decision_id": 0,
		"reward_choices": [],
		"step": 0,
		"normal_clears": 0,
		"elite_clears": 0,
		"cycle": 0,
		"player": Vector2.ZERO,
		"facing": Vector2.UP,
		"nodes": [],
		"node": {},
		"enemies": [],
		"corpses": [],
		"ecology": [],
		"ground": {},
		"gardens": [],
		"waves": [],
		"battle_time": 0.0,
		"pending_reward": {},
		"partner": {},
		"upgrade_choices": [],
		"upgrades": {},
		"route_options": [],
		"invulnerable": 0.0,
		"result": "",
		"kills": 0,
		"color_score": 0,
		"color_score_cells": {},
		"elapsed": 0.0,
		"round": 0,
		"target_id": -1,
		"next_species": "",
		"scouted": false,
		"restored": [],
		"effects": []
	}
	data.merge(
		{
			"planet": 1,
			"planet_clears": 0,
			"planet_won": false,
			"slot_chosen": false,
			"map_nodes": [],
			"fragments": [],
			"color_fragments": [0, 0, 0, 0, 0, 0],
			"fragment_received": [0, 0, 0, 0, 0, 0],
			"xp": 0,
			"level": 1,
			"xp_required": 12,
			"pending_levels": 0,
			"boss_reward_pending": false,
			"spawn_clock": 0.0,
			"ink_cap": 100.0,
			"starter_choices": [],
			"upgrade_origin": ""
		}
	)
	return data


static func finish(data: Dictionary, profile: Dictionary, reason: String) -> bool:
	if data.is_empty() or data.phase == "summary":
		return false
	data.result = reason
	data.erase("restoration")
	data.phase = "summary"
	data.panel = "summary"
	var album = {
		"seed": data.seed,
		"result": reason,
		"cleared": int(data.normal_clears) + int(data.elite_clears),
		"ecology": data.ecology.duplicate(true),
		"regions": data.restored.duplicate(true),
		"kills": data.kills,
		"color_score": data.color_score,
		"elapsed": data.elapsed
	}
	profile.albums.append(album)
	if profile.albums.size() > 20:
		profile.albums.pop_front()
	if reason == "星核恢复" and not "花卷星" in profile.milestones:
		profile.milestones.append("花卷星")
	data.slots = []
	data.ink = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	data.upgrades = {}
	data.enemies = []
	data.hazards = []
	data.corpses = []
	data.ground = {}
	data.color_score_cells = {}
	PaintState.initialize(data)
	data.gardens = []
	data.pending_reward = {}
	data.reward_choices = []
	data.starter_choices = []
	data.partner = {}
	data.firing = false
	data.effects = []
	data.waves = []
	data.upgrade_choices = []
	data.route_options = []
	data.fragments = []
	data.color_fragments = [0, 0, 0, 0, 0, 0]
	data.pending_levels = 0
	data.xp = 0
	data.boss_reward_pending = false
	return true
