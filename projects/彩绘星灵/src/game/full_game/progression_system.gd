extends RefCounted
## Inventory/experience and existing starling progression transactions.
## No scene generation, attacks, rendering, file IO or access to the world object.
signal changed
signal message_changed(value: String)
const C = preload("res://full_game/catalog.gd")
const ColorUltimates = preload("res://full_game/color_ultimate_rules.gd")
const StarlingRules = preload("res://full_game/starling_rules.gd")
const Characters = preload("res://full_game/character_system.gd")
const FragmentPickups = preload("res://full_game/fragment_pickups.gd")
var _pickups := FragmentPickups.new()
var rng: RandomNumberGenerator
var _state: Dictionary = {}
var _profile: Dictionary = {}
var _characters: Characters
var message: String:
	set(value):
		message_changed.emit(value)


func bind(state: Dictionary, profile: Dictionary, characters: Characters, random: RandomNumberGenerator) -> void:
	_state = state
	_profile = profile
	_characters = characters
	_pickups.bind(state, characters)
	rng = random


func find_slot(id: int) -> Dictionary:
	return _characters.find_slot(id)


func commit() -> void:
	changed.emit()


func initial_partner(species: String) -> void:
	_state.starter_choices = []
	_state.panel = ""
	var initial_color := int(C.SPECIES[species].color)
	_state.hero = {
		"id": -1, "species": species, "stage": 1, "attack_cooldown": 0.0,
		"color": initial_color if initial_color in [0, 1, 2] else 0
	}
	_characters.join(_characters.create_starling(species))
	discover(species)
	message = "已结交" + C.SPECIES[species].name + "，开始探索"


func choose_starter(_index: int) -> bool:
	# Retired UI requests and old callers cannot issue another initial companion.
	return false


func tick_partner(dt: float) -> void:
	if _state.partner.is_empty():
		return
	_state.partner.age += dt
	if _state.partner.age >= 0.5 and _state.player.distance_to(_state.partner.pos) <= 2.0:
		claim_partner()


func tick_fragments() -> void:
	if _state.phase == "restoring" or not str(_state.panel).is_empty():
		return
	if _pickups.collect():
		commit()
	auto_grow()


func collect_restored_fragments() -> void:
	_pickups.collect_restored()
	commit()


func auto_grow() -> void:
	if (not safe() or _state.phase == "reward" or _state.panel in ["pet_reward", "reward"]
		or not _state.partner.is_empty()):
		return
	if not _state.slots.any(func(slot): return StarlingRules.can_evolve(slot, _state.color_fragments, true)):
		return
	var ordered: Array = _state.slots.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("join_order", a.id)) < int(b.get("join_order", b.id)))
	for slot in ordered:
		var before := int(slot.stage)
		while StarlingRules.can_evolve(find_slot(int(slot.id)), _state.color_fragments, safe()):
			if not _evolve(int(slot.id), int(slot.stage)):
				break
		if int(slot.stage) != before:
			slot.growth_from = before
			slot.growth_started = float(_state.elapsed)
			commit()


func fragment_pickup_radius() -> float:
	return _pickups.pickup_radius()


func discover(species: String) -> void:
	if not species in _profile.discoveries:
		_profile.discoveries.append(species)
	if (
		"fox" in _profile.discoveries
		and "bird" in _profile.discoveries
		and not "fusion" in _profile.recipes
	):
		_profile.recipes.append("fusion")


func safe() -> bool:
	return not _state.is_empty() and _state.phase not in ["summary", "restoring"]


func evolution_offer(id: int) -> Dictionary:
	if _state.is_empty():
		return {}
	return StarlingRules.evolution(find_slot(id), _state.color_fragments, _state.upgrades, safe())


func _evolve(keep_id: int, expected_stage: int) -> bool:
	var offer := evolution_offer(keep_id)
	if offer.is_empty() or not offer.available:
		message = "未能进化：请检查伙伴、形态和对应色碎片"
		return false
	if expected_stage != -1 and expected_stage != int(offer.stage):
		message = "伙伴形态已变化，请重新查看进化收益"
		return false
	var slot := find_slot(keep_id)
	if not _characters.apply_growth(keep_id, int(offer.stage), int(offer.next_stage)):
		return false
	_state.color_fragments[int(offer.color)] -= int(offer.cost)
	message = (
		"%s已进化至%d阶 · 消耗%s碎片%d；经验保留"
		% [C.SPECIES[slot.species].name, slot.stage, C.COLOR_NAMES[int(offer.color)], offer.cost]
	)
	commit()
	return true


func harmonize(first_id: int, second_id: int) -> bool:
	if not can_harmonize() or first_id == second_id:
		return false
	var a = find_slot(first_id)
	var b = find_slot(second_id)
	var plan := StarlingRules.harmonization(a, b, _state.upgrades)
	if plan.is_empty():
		return false
	var product := _characters.fuse(plan)
	if product.is_empty():
		return false
	discover("fusion")
	message = "两只化作色线，霞冠狐诞生"
	commit()
	return true


func can_harmonize() -> bool:
	return (safe() and _state.panel not in ["starter", "pet_reward", "reward"]
		and (_state.phase in ["reward", "camp"] or _state.node.get("type", "") == "boss"))


## An unchanged open page needs neither new plans nor new controls.
func harmonization_view(previous_inputs: Dictionary = {}) -> Dictionary:
	var allowed := can_harmonize()
	var inputs := {"allowed": allowed, "materials": [], "upgrades": {}}
	if allowed:
		inputs.upgrades = _state.upgrades.duplicate(true)
		for slot in _characters.roster():
			inputs.materials.append({
				"id": slot.id, "species": slot.species, "stage": slot.stage, "used": slot.used,
				"behavior_override": slot.get("behavior_override", {}).duplicate(true)
			})
	if inputs == previous_inputs:
		return {}
	var offers := StarlingRules.harmonizations(inputs.materials, inputs.upgrades) if allowed else []
	return {"inputs": inputs, "offers": offers}


func upgrade_choices() -> Array:
	var choices: Array = _state.get("upgrade_choices", []).duplicate(true)
	for i in choices.size():
		if choices[i] is Dictionary:
			# Saved cards may retain retired names, player-attack text or core-charging rules.
			var current := C.upgrade_entry(str(choices[i].get("id", "")))
			if not current.is_empty():
				choices[i] = current
	return choices

func open_pending_upgrade() -> void:
	if not str(_state.panel).is_empty() or _state.phase in ["summary", "restoring"]:
		return
	if _state.pending_levels > 0:
		_state.pending_levels -= 1
		_state.upgrade_origin = "xp"
		make_upgrades()

func choose_reward(index: int, expected: int) -> bool:
	var choices: Array = _state.get("reward_choices", [])
	if (_state.get("panel", "") != "pet_reward" or expected != int(_state.get("decision_id", 0))
		or index < -1 or index >= choices.size() or choices.is_empty()):
		return false
	if index >= 0 and not C.pet_resources_ready(choices[index]):
		return false
	_state.reward_choices = []
	_state.node.reward_claimed = true
	if index == -1:
		message = "已跳过本次伙伴奖励"
	else:
		var species: String = choices[index]
		discover(species)
		_characters.join(_characters.create_starling(species))
		message = "%s已加入队伍" % C.SPECIES[species].name
	after_reward()
	commit()
	return true


func claim_partner() -> void:
	# Already-spawned v3 partners keep their species, but now allow explicit skip.
	if _state.partner.is_empty() or _state.node.reward_claimed:
		return
	_state.reward_choices = [str(_state.partner.species)]
	_state.partner = {}
	_state.panel = "pet_reward"
	_state.decision_id = int(_state.get("decision_id", 0)) + 1
	commit()


func reward(mode: String, _target_id: int = -1, expected_id: int = -1) -> bool:
	if (_state.get("panel", "") != "reward" or _state.pending_reward.is_empty()
		or (expected_id != -1 and int(_state.pending_reward.id) != expected_id)):
		return false
	var pending: Dictionary = _state.pending_reward
	if mode == "join" and not C.pet_resources_ready(pending.species):
		return false
	if mode == "join":
		_characters.join(pending)
	elif mode != "discard":
		return false
	_state.pending_reward = {}
	after_reward()
	commit()
	return true

func after_reward() -> void:
	_state.phase = "explore"
	_state.panel = ""
	auto_grow()
	open_pending_upgrade()

func _roster_tags() -> Array:
	var tags: Array = []
	for slot in _state.slots:
		tags.append(C.SPECIES[slot.species].brush)
	return tags


func _has_color(color: int) -> bool:
	for slot in _state.slots:
		if int(C.SPECIES[slot.species].color) == color:
			return true
	return false


func _upgrade_available(entry: Dictionary, tags: Array) -> bool:
	if entry.is_empty() or entry.id in C.RETIRED_UPGRADES:
		return false
	if int(_state.upgrades.get(entry.id, 0)) >= int(entry.max):
		return false
	if entry.id == "heal" and _state.health >= _state.max_health:
		return false
	var color := ColorUltimates.IDS.find(entry.id)
	if color != -1:
		return _state.get("upgrade_origin", "") == "xp" and _has_color(color)
	if entry.tag == "line" and not "horizontal" in tags and not "vertical" in tags:
		return false
	if entry.tag == "directed" and tags.all(func(t): return t == "ring"):
		return false
	if entry.tag == "directed_line" and not "bucket" in tags and not "vertical" in tags:
		return false
	if entry.tag == "sweep" and not "horizontal" in tags and not "ring" in tags:
		return false
	return (entry.tag in ["", "line", "directed", "directed_line", "sweep"]
		or entry.tag in tags)


func make_upgrades() -> void:
	var pool: Array = []
	var tags := _roster_tags()
	for entry in C.UPGRADES:
		if _upgrade_available(entry, tags):
			pool.append(entry.duplicate(true))
	_state.upgrade_choices = []
	while _state.upgrade_choices.size() < 3 and not pool.is_empty():
		var index = rng.randi_range(0, pool.size() - 1)
		_state.upgrade_choices.append(pool.pop_at(index))
	_state.panel = "upgrades"
	_state.decision_id = int(_state.get("decision_id", 0)) + 1
	commit()

func skip_upgrade(expected: int) -> bool:
	if _state.get("panel", "") != "upgrades" or expected != int(_state.get("decision_id", 0)):
		return false
	_state.upgrade_choices = []
	_state.upgrade_origin = ""
	_state.panel = ""
	open_pending_upgrade()
	commit()
	return true


func upgrade(index: int, expected: int = -1) -> bool:
	if expected != -1 and expected != int(_state.get("decision_id", 0)):
		return false
	if _state.panel != "upgrades" or index < 0 or index >= _state.upgrade_choices.size():
		return false
	var id = str(_state.upgrade_choices[index].id)
	var entry := C.upgrade_entry(id)
	if not _upgrade_available(entry, _roster_tags()):
		# Refresh this same decision, without consuming another queued level.
		make_upgrades()
		message = "该强化当前不可选择，已刷新候选"
		return false
	_state.upgrades[id] = int(_state.upgrades.get(id, 0)) + 1
	if id == "heal":
		_state.health = minf(_state.max_health, _state.health + 2)
	if id == "heart":
		_state.max_health += 1
		_state.health = minf(_state.max_health, _state.health + 1)
	_state.upgrade_choices = []
	_state.upgrade_origin = ""
	_state.panel = ""
	open_pending_upgrade()
	commit()
	return true
