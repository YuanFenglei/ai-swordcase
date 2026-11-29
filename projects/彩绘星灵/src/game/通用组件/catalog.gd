class_name DemoCatalog
extends RefCounted
## Shared immutable definitions. Runtime state belongs to progression/combat.

const LANDING := Vector2(450, 1370)
const CORE := Vector2(570, 260)
const MIX := Vector2(600, 1220)
const NODE_ORDER := [
	"flower",
	"spring",
	"root",
	"landmark_03",
	"landmark_04",
	"landmark_05",
	"landmark_06",
	"landmark_07",
	"landmark_08",
	"landmark_09",
	"landmark_10",
	"landmark_11",
	"facility_01",
	"facility_02",
	"facility_03",
	"facility_04",
	"facility_05",
	"facility_06",
	"facility_07",
	"facility_08",
	"facility_09",
	"facility_10",
	"facility_11",
	"facility_12",
	"facility_13",
	"facility_14",
	"facility_15",
	"facility_16",
	"facility_17",
	"facility_18",
	"facility_19",
	"facility_20",
	"facility_21",
	"facility_22",
	"facility_23",
	"facility_24",
	"facility_25",
	"facility_26"
]
const NODES := {
	"flower": {"title": "折翼大市场", "options": {"red": "fox", "yellow": "bird"}},
	"spring": {"title": "深檐会馆", "options": {"blue": "ray", "yellow": "bird"}},
	"root": {"title": "东岸长廊", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"landmark_03": {"title": "绿荫高塔", "options": {"red": "fox", "yellow": "bird"}},
	"landmark_04": {"title": "双翼商厦", "options": {"blue": "ray", "yellow": "bird"}},
	"landmark_05": {"title": "层阶书院", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"landmark_06": {"title": "山麓车站", "options": {"red": "fox", "yellow": "bird"}},
	"landmark_07": {"title": "锯齿工坊", "options": {"blue": "ray", "yellow": "bird"}},
	"landmark_08": {"title": "彩绘仓库", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"landmark_09": {"title": "海岸码头", "options": {"red": "fox", "yellow": "bird"}},
	"landmark_10": {"title": "西岭茶亭", "options": {"blue": "ray", "yellow": "bird"}},
	"landmark_11": {"title": "星核信标", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_01": {"title": "绿荫高塔 · 分馆01", "options": {"red": "fox", "yellow": "bird"}},
	"facility_02": {"title": "西岭茶亭 · 分馆02", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_03":
	{"title": "层阶书院 · 分馆03", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_04": {"title": "深檐会馆 · 分馆04", "options": {"red": "fox", "yellow": "bird"}},
	"facility_05": {"title": "西岭茶亭 · 分馆05", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_06":
	{"title": "层阶书院 · 分馆06", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_07": {"title": "层阶书院 · 分馆07", "options": {"red": "fox", "yellow": "bird"}},
	"facility_08": {"title": "双翼商厦 · 分馆08", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_09":
	{"title": "东岸长廊 · 分馆09", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_10": {"title": "山麓车站 · 分馆10", "options": {"red": "fox", "yellow": "bird"}},
	"facility_11": {"title": "彩绘仓库 · 分馆11", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_12":
	{"title": "层阶书院 · 分馆12", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_13": {"title": "西岭茶亭 · 分馆13", "options": {"red": "fox", "yellow": "bird"}},
	"facility_14": {"title": "锯齿工坊 · 分馆14", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_15":
	{"title": "东岸长廊 · 分馆15", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_16": {"title": "东岸长廊 · 分馆16", "options": {"red": "fox", "yellow": "bird"}},
	"facility_17": {"title": "锯齿工坊 · 分馆17", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_18":
	{"title": "深檐会馆 · 分馆18", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_19": {"title": "双翼商厦 · 分馆19", "options": {"red": "fox", "yellow": "bird"}},
	"facility_20": {"title": "层阶书院 · 分馆20", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_21":
	{"title": "彩绘仓库 · 分馆21", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_22": {"title": "深檐会馆 · 分馆22", "options": {"red": "fox", "yellow": "bird"}},
	"facility_23": {"title": "彩绘仓库 · 分馆23", "options": {"blue": "ray", "yellow": "bird"}},
	"facility_24":
	{"title": "锯齿工坊 · 分馆24", "options": {"green": "bird", "red": "fox", "blue": "ray"}},
	"facility_25": {"title": "山麓车站 · 分馆25", "options": {"red": "fox", "yellow": "bird"}},
	"facility_26": {"title": "深檐会馆 · 分馆26", "options": {"blue": "ray", "yellow": "bird"}}
}
const COLORS := {
	"red": Color("#ec7c83"),
	"yellow": Color("#e7ce79"),
	"blue": Color("#78b7dd"),
	"orange": Color("#edaa71"),
	"green": Color("#91c69b"),
	"purple": Color("#b6a0d8")
}
const COLOR_NAMES := {
	"red": "红 △", "yellow": "黄 ◇", "blue": "蓝 ≈", "orange": "橙 ⬡", "green": "绿 ♧", "purple": "紫 ☆"
}
const SPECIES_NAMES := {"basic": "绘星笔", "fox": "赤绒狐", "bird": "金穗雀", "ray": "滴墨鳐", "fusion": "霞冠狐"}
const WEAPON_NAMES := {
	"basic": "基础单弹", "fox": "三向散射", "bird": "八向环形", "ray": "高速弹链", "fusion": "交错散射"
}

const SPECIES := ["fox", "bird", "ray", "fusion"]
const MAX_LEVEL := 3
const UPGRADE_COSTS := {1: 2, 2: 4}
const LEVEL_MULTIPLIERS := {1: 1.0, 2: 1.1, 3: 1.2}
const CORE_NODE_COUNT := 2
const COMBAT_COLORS := {
	"red": Color("ef6375"),
	"yellow": Color("f5cf69"),
	"blue": Color("6cbbe6"),
	"orange": Color("f39b65"),
	"green": Color("91c98a"),
	"purple": Color("ad8dd6")
}
const NATURAL := {"fox": "red", "bird": "yellow", "ray": "blue", "guardian": "red", "dummy": "red"}
const ENEMIES := {
	"fox": {"hp": 120.0, "radius": 19.0, "attacks": ["fan"], "interval": 2.6},
	"bird": {"hp": 120.0, "radius": 19.0, "attacks": ["ring"], "interval": 2.6},
	"ray": {"hp": 140.0, "radius": 23.0, "attacks": ["beam"], "interval": 2.6},
	"guardian": {"hp": 420.0, "radius": 30.0, "attacks": ["fan", "dash", "shift"], "interval": 2.2},
	"dummy": {"hp": 1000000.0, "radius": 19.0, "attacks": [], "interval": 2.6}
}
const WEAPONS := {
	"basic": {"kind": "volley", "angles": [0.0], "power": 8.0, "cooldown": 0.4},
	"fox": {"kind": "volley", "angles": [-0.24, 0.0, 0.24], "power": 3.2, "cooldown": 0.48},
	"fusion":
	{
		"kind": "volley",
		"angles": [-0.24, 0.0, 0.24],
		"power": 3.2,
		"cooldown": 0.48,
		"alternate": 0.10
	},
	"bird": {"kind": "ring", "count": 8, "power": 6.0, "cooldown": 0.8},
	"ray": {"kind": "laser", "power": 4.0, "warmup": 0.4, "pulse": 0.2, "turn_speed": 2.4}
}
const WEAPON_ALIASES := {
	"scatter": "fox",
	"ring": "bird",
	"laser": "ray",
	"dawn": "fusion",
	"crown_fox": "fusion",
	"aurora_fox": "fusion"
}
const FUSION := {"parents": ["fox", "bird"], "cost": 1, "product": "fusion"}
const WISHES := {
	"fox": {"conditions": [["root", "red"]], "description": "将东岸长廊染红并唤醒。"},
	"bird":
	{
		"conditions": [["flower", "yellow"], ["spring", "yellow"]],
		"description": "将折翼大市场和深檐会馆都染黄并唤醒。"
	},
	"ray": {"conditions": [["spring", "blue"]], "description": "将深檐会馆染蓝并唤醒。"}
}
const ART_KEYS := {"fusion": "dawn_fox"}


static func schemes() -> Dictionary:
	var result := {}
	for id in NODE_ORDER:
		result[id] = NODES[id].options.duplicate()
	return result


static func node_species(id: String, color: String) -> String:
	return str(NODES.get(id, {}).get("options", {}).get(color, ""))


static func upgrade_cost(level: int) -> int:
	return int(UPGRADE_COSTS.get(level, 0))


static func damage_multiplier(level: int) -> float:
	return float(LEVEL_MULTIPLIERS[clampi(level, 1, MAX_LEVEL)])


static func weapon_id(id: String) -> String:
	var canonical: String = WEAPON_ALIASES.get(id, id)
	return canonical if WEAPONS.has(canonical) else "basic"


static func enemy(id: String, boss: bool = false) -> Dictionary:
	return ENEMIES["guardian" if boss else (id if ENEMIES.has(id) else "fox")]


static func art_key(id: String) -> String:
	return str(ART_KEYS.get(id, id))


static func wish_description(id: String) -> String:
	return str(
		WISHES.get(id, {}).get("description", "通过再次共绘融合获得星彩" if id == "fusion" else "暂无同行心愿")
	)


static func fusion_parents_text() -> String:
	var names: Array[String] = []
	for id in FUSION.parents:
		names.append(SPECIES_NAMES[id])
	return " + ".join(names)


static func fusion_requirement() -> String:
	return "需要已结伴%s，以及各 %d 枚对应星彩。" % [fusion_parents_text(), FUSION.cost]
