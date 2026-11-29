extends RefCounted
## Rules receive detached snapshots and return an ID, never writable simulation state.
const TIE_BREAKS := ["lowest_id", "highest_id", "lowest_hp"]


class NearestRule:
	extends RefCounted

	func validate_options(options: Dictionary) -> bool:
		return options.is_empty()

	func select(context: Dictionary) -> int:
		return nearest(context, context.candidates)

	func nearest(context: Dictionary, candidates: Array) -> int:
		if candidates.is_empty():
			return -1
		var distance := INF
		for candidate in candidates:
			distance = minf(distance, float(candidate.distance))
		var best: Dictionary = {}
		for candidate in candidates:
			if float(candidate.distance) > distance + float(context.distance_epsilon):
				continue
			if best.is_empty() or breaks_tie(context.tie_break, candidate, best):
				best = candidate
		return int(best.id)

	func breaks_tie(mode: String, candidate: Dictionary, best: Dictionary) -> bool:
		if mode == "lowest_hp" and candidate.hp != best.hp:
			return candidate.hp < best.hp
		if mode == "highest_id":
			return int(candidate.id) > int(best.id)
		return int(candidate.id) < int(best.id)


class HybridRule:
	extends NearestRule

	func select(context: Dictionary) -> int:
		if context.phase == "chase":
			var current: Dictionary = {}
			var in_range: Array = []
			for candidate in context.candidates:
				if int(candidate.id) == int(context.current_target):
					current = candidate
				if candidate.in_range:
					in_range.append(candidate)
			if not current.is_empty() and (current.in_range or in_range.is_empty()):
				return int(current.id)
			if not in_range.is_empty():
				return nearest(context, in_range)
		return nearest(context, context.candidates)


class BossFirstRule:
	extends NearestRule

	func select(context: Dictionary) -> int:
		var bosses: Array = context.candidates.filter(func(c): return c.boss)
		return nearest(context, context.candidates if bosses.is_empty() else bosses)


class LowestHealthRule:
	extends NearestRule

	func select(context: Dictionary) -> int:
		var ratio := INF
		for candidate in context.candidates:
			ratio = minf(ratio, float(candidate.hp) / maxf(0.001, float(candidate.max_hp)))
		var weakest: Array = context.candidates.filter(
			func(c): return is_equal_approx(float(c.hp) / maxf(0.001, float(c.max_hp)), ratio)
		)
		return nearest(context, weakest)


static var rules: Dictionary = {
	"hybrid": HybridRule.new(),
	"nearest": NearestRule.new(),
	"boss_first": BossFirstRule.new(),
	"lowest_health": LowestHealthRule.new()
}
static var templates: Dictionary = load_templates("res://full_game/pet_targeting.json")


static func register_rule(id: String, rule: RefCounted) -> bool:
	if id.is_empty() or rules.has(id) or rule == null:
		return false
	if not rule.has_method("select") or not rule.has_method("validate_options"):
		return false
	rules[id] = rule
	return true


static func valid_template(value: Variant) -> bool:
	if not value is Dictionary or not value.get("rule") is String:
		return false
	if not rules.has(value.rule) or not value.get("options") is Dictionary:
		return false
	return rules[value.rule].validate_options(value.options.duplicate(true)) == true


static func register_template(id: String, value: Dictionary) -> bool:
	if id.is_empty() or templates.has(id) or not valid_template(value):
		return false
	templates[id] = value.duplicate(true)
	return true


static func load_templates(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("templates") is Dictionary:
		push_error("Invalid targeting templates: " + path)
		return {}
	for id in parsed.templates:
		if not id is String or id.is_empty() or not valid_template(parsed.templates[id]):
			push_error("Invalid targeting template: " + str(id))
			return {}
	return parsed.templates


static func select(template_id: String, context: Dictionary) -> int:
	if not templates.has(template_id):
		return -1
	var template: Dictionary = templates[template_id]
	var snapshot: Dictionary = context.duplicate(true)
	snapshot.options = template.options.duplicate(true)
	var selected = rules[template.rule].select(snapshot)
	if not (selected is int or selected is float) or not is_finite(float(selected)):
		return -1
	if float(selected) != floor(float(selected)):
		return -1
	# Even a custom rule cannot manufacture an ineligible target or mutate the input.
	for candidate in context.candidates:
		if int(candidate.id) == int(selected):
			return int(selected)
	return -1
