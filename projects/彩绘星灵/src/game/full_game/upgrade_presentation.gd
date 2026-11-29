extends RefCounted
## Read-only choice copy. Preview dimensions and timing use the same functions as combat.
const C = preload("res://full_game/catalog.gd")
const ColorUltimates = preload("res://full_game/color_ultimate_rules.gd")
const Motion = preload("res://full_game/brush_motion.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const SCOPES := {
	"bucket": "油漆桶", "horizontal": "横笔刷", "ring": "环笔刷", "circle": "圆笔刷",
	"triple": "三点笔刷", "sweep": "横笔刷、环笔刷", "directed": "除环笔刷外的普通笔触",
	"line": "横笔刷、竖笔刷"
}
const DIMENSIONS := {
	"sweep_length": ["horizontal", "length", "横刷半长"],
	"ring_width": ["ring", "ring_width", "色环厚度"],
	"spacing": ["triple", "spacing", "星点间距"],
	"ring": ["ring", "ring_radius", "扩散半径"],
	"width": ["horizontal", "width", "笔刷半宽"],
	"triple": ["triple", "point_radius", "星点半径"],
	"circle": ["circle", "radius", "圆印半径"]
}


static func scope(choice: Dictionary) -> String:
	var id := str(choice.get("id", ""))
	var color := ColorUltimates.IDS.find(id)
	if color != -1:
		return "%s色星灵 · 同色共享%.0f秒冷却" % [C.COLOR_NAMES[color], ColorUltimates.INTERVAL]
	match id:
		"heal", "heart", "speed":
			return "主角"
		"ink_cap":
			return "探索拾取"
	return str(SCOPES.get(choice.get("tag", ""), "全队普通攻击"))


static func stacks(choice: Dictionary, state: Dictionary) -> String:
	var current := int(state.get("upgrades", {}).get(choice.get("id", ""), 0))
	var cap := int(choice.get("max", 1))
	if cap == 2147483647:
		return "等级 %d → %d · 无上限" % [current, current + 1]
	if current >= cap:
		return "已满级 %d / %d" % [cap, cap]
	return "等级 %d → %d / %d" % [current, current + 1, cap]


static func description(choice: Dictionary, state: Dictionary) -> String:
	var benefit := preview(choice, state)
	var result := str(choice.get("description", ""))
	if not benefit.is_empty():
		result += "\n" + benefit
	return result


static func preview(choice: Dictionary, state: Dictionary) -> String:
	var id := str(choice.get("id", ""))
	var mods: Dictionary = state.get("upgrades", {}).duplicate(true)
	var next := mods.duplicate(true)
	next[id] = int(mods.get(id, 0)) + 1
	return _preview(id, state, mods, next)


static func _preview(id: String, state: Dictionary, mods: Dictionary, next: Dictionary) -> String:
	if DIMENSIONS.has(id):
		return _dimension_preview(DIMENSIONS[id], state.get("slots", []), mods, next)
	match id:
		"fan_angle":
			return "扇面半角 %.0f° → %.0f°" % [rad_to_deg(C.geometry("bucket", mods).angle),
				rad_to_deg(C.geometry("bucket", next).angle)]
		"stamp_haste", "draw_speed":
			var brush := "circle" if id == "stamp_haste" else "horizontal"
			return "落笔完成 %.2f → %.2f 秒" % [
				Motion.draw_time({"brush": brush, "mods": mods}),
				Motion.draw_time({"brush": brush, "mods": next})]
		"ink_cap":
			return "拾取范围 %.1f → %.1f 米" % [_pickup(mods), _pickup(next)]
		"heal", "heart":
			var health := float(state.get("health", 5))
			var maximum := float(state.get("max_health", 5))
			var gain := 2.0 if id == "heal" else 1.0
			var limit := maximum + (1.0 if id == "heart" else 0.0)
			return "护心 %.0f/%.0f → %.0f/%.0f" % [health, maximum, minf(health + gain, limit), limit]
		"power", "haste":
			return _attack_preview(id, state.get("slots", []), mods, next)
		"near":
			for slot in state.get("slots", []):
				if C.SPECIES[slot.species].brush != "ring":
					var before := Attributes.ordinary(slot, mods)
					var after := Attributes.ordinary(slot, next)
					return "%s近距追加 %.2f → %.2f\n不受普通伤害强化层数放大" % [
						C.SPECIES[slot.species].name, before.near_bonus, after.near_bonus]
		"speed":
			return "移动速度：基础的 %.0f%% → %.0f%%" % [
				100 + 8 * int(mods.get(id, 0)), 100 + 8 * int(next[id])]
	return ""


static func _dimension_preview(spec: Array, slots: Array, mods: Dictionary, next: Dictionary) -> String:
	var lines: Array[String] = []
	var seen: Array[String] = []
	for slot in slots:
		var info: Dictionary = C.SPECIES[slot.species]
		if info.brush != spec[0] and not (spec[1] == "width" and info.brush == "vertical"):
			continue
		var before := C.geometry(info.brush, Attributes.modifiers(slot, mods))
		var after := C.geometry(info.brush, Attributes.modifiers(slot, next))
		var values := "%.2f → %.2f 米" % [before[spec[1]], after[spec[1]]]
		if values in seen:
			continue
		seen.append(values)
		lines.append("%s%s %s" % [info.name, spec[2], values])
	if lines.is_empty():
		return "标准%s %.2f → %.2f 米" % [spec[2],
			C.geometry(spec[0], mods)[spec[1]], C.geometry(spec[0], next)[spec[1]]]
	return "\n".join(lines)


static func _pickup(mods: Dictionary) -> float:
	return C.FRAGMENT_PICKUP_BASE + C.FRAGMENT_PICKUP_STEP * mini(
		int(mods.get("ink_cap", 0)), C.FRAGMENT_PICKUP_MAX_STACKS)


static func _attack_preview(id: String, slots: Array, mods: Dictionary, next: Dictionary) -> String:
	if slots.is_empty():
		return ""
	var slot: Dictionary = slots[0]
	var before := Attributes.ordinary(slot, mods)
	var after := Attributes.ordinary(slot, next)
	var name := str(C.SPECIES[slot.species].name)
	if id == "haste":
		return "%s普通攻击间隔 %.2f → %.2f 秒\n不加快每10秒的自动技能" % [
			name, before.interval, after.interval]
	return "%s单次普通命中 %.2f → %.2f；地色每秒 %.2f → %.2f\n不提高自动技能伤害" % [
		name, before.damage, after.damage, before.dot, after.dot]
