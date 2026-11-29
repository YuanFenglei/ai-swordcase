extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Design v0.1 candidate values. Distances convert 40 logical units to one metre.
const PetBehavior = preload("res://full_game/pet_behavior.gd")
const PetResources = preload("res://full_game/pet_resources.gd")
const ColorUltimates = preload("res://full_game/color_ultimate_rules.gd")
const COLORS = [
	Color("ef696f"),
	Color("f4cf67"),
	Color("69bde7"),
	Color("f4a069"),
	Color("87c993"),
	Color("b49ade")
]
# Only species with artwork for every playable stage enter new random encounters.
const RANDOM_PET_SPECIES = [
	"fox", "bird", "squirrel", "ray", "lion", "boar", "kangaroo", "raccoon", "crab", "crocodile",
	"pangolin", "sheep", "rabbit", "hedgehog", "honey_squirrel", "horse", "bison", "bee",
	"wolf", "penguin", "bear", "bat", "shark", "seahorse"
]
const STARTER_ORB_SPECIES := ["fox", "pangolin", "ray"]
# Direct simulation starts and legacy save migration still use the original pool.
const STARTER_PET_SPECIES = ["fox", "ray"]
const ATTACK_RANGE := PetBehavior.ATTACK_RANGE
const AUTO_SKILL_INTERVAL := 10.0
const ACTIVE_GEOMETRY_SCALE := 1.7
const ACTIVE_AREA_STEP := 0.10
const GROUND_DAMAGE_LIFE := 8.0
const RETIRED_UPGRADES := ["life", "reach", "slot"]
const GEOMETRY_CACHE_LIMIT := 512
static var _geometry_cache: Dictionary = {}
const COLOR_NAMES = ["红", "黄", "蓝", "橙", "绿", "紫"]
# Stable IDs preserve existing saves, rewards and fusion recipes.
static var SPECIES: Dictionary = load_species("res://full_game/pets.json")
const STAGE_POWER = [1.0, 1.6, 2.4]
const ACTIVE_DAMAGE = 12.0
const ACTIVE_DOT = 4.0
const ACTIVE_PAINT_LIFE = 0.0
const FRAGMENT_PICKUP_BASE = 2.0
const FRAGMENT_PICKUP_STEP = 0.5
const FRAGMENT_PICKUP_MAX_STACKS = 4
const BRUSH_NAMES = {
	"bucket": "油漆桶",
	"horizontal": "横笔刷",
	"vertical": "竖笔刷",
	"ring": "环笔刷",
	"circle": "圆笔刷",
	"triple": "三点笔刷"
}
const UPGRADES = [
	{"id": "fan_angle", "name": "广角泼彩", "description": "扇面半角 +7°", "max": 3, "tag": "bucket"},
	{
		"id": "sweep_length",
		"name": "长幅横扫",
		"description": "横刷长度增加基础值的20%（加算）；不提高单次伤害",
		"max": 3,
		"tag": "horizontal"
	},
	{"id": "ring_width", "name": "厚涂色环", "description": "扩散波前厚度 +25%", "max": 2, "tag": "ring"},
	{"id": "stamp_haste", "name": "轻落圆印", "description": "圆印落下延迟减少基础值的15%（加算）；不缩短攻击间隔", "max": 3, "tag": "circle"},
	{"id": "spacing", "name": "星点错落", "description": "两侧星点间距 +20%", "max": 2, "tag": "triple"},
	{"id": "draw_speed", "name": "流畅运笔", "description": "横刷与色环展开速度，增加基础值的20%（加算）", "max": 3, "tag": "sweep"},
	{
		"id": "power",
		"name": "明亮颜料",
		"description": "全队普通攻击命中与地色伤害，各增加基础值的20%（加算）",
		"max": 2147483647,
		"tag": ""
	},
	{"id": "life", "name": "持色笔触", "description": "旧强化已停用；地色不再自然消退", "max": 1, "tag": ""},
	{
		"id": "reach",
		"name": "长尾笔尖",
		"description": "旧强化已停用；星灵射程统一10米",
		"max": 2,
		"tag": "directed_line"
	},
	{"id": "heal", "name": "回心颜料", "description": "立即回复 2 格护心", "max": 99, "tag": ""},
	{"id": "heart", "name": "厚涂护心", "description": "护心上限 +1 并回复 1 格", "max": 2147483647, "tag": ""},
	{"id": "speed", "name": "轻盈步伐", "description": "移动速度 +8%", "max": 2, "tag": ""},
	{"id": "near", "name": "近距聚彩", "description": "定向笔触2米内追加基础伤害20%", "max": 1, "tag": "directed"},
	{"id": "ring", "name": "环刷外沿", "description": "扩散终点半径 +15%，厚度不变", "max": 2, "tag": "ring"},
	{"id": "width", "name": "宽幅刷头", "description": "横竖笔刷宽度 +20%", "max": 1, "tag": "line"},
	{"id": "triple", "name": "三点铺展", "description": "三点半径 +20%，不重复计伤", "max": 1, "tag": "triple"},
	{"id": "circle", "name": "圆面铺色", "description": "锁定落点圆印半径 +15%", "max": 1, "tag": "circle"},
	{"id": "haste", "name": "轻快笔触", "description": "全队普通攻击频率，增加基础值的10%（加算）", "max": 10, "tag": ""},
	{
		# Retain the v3 ID so existing stacks also gain the replacement effect.
		"id": "ink_cap",
		"name": "拾彩牵引",
		"description": "碎片拾取范围 +0.5 米",
		"max": FRAGMENT_PICKUP_MAX_STACKS,
		"tag": ""
	},
	ColorUltimates.UPGRADES[0], ColorUltimates.UPGRADES[1], ColorUltimates.UPGRADES[2],
]


static func upgrade_entry(id: String) -> Dictionary:
	for entry in UPGRADES:
		if entry.id == id:
			return entry.duplicate(true)
	return {}


static func brush_scale(mods: Dictionary, active: bool) -> float:
	if not active:
		return 1.0
	# Saved in-flight four-stage casts retain their authored coverage.
	return ACTIVE_GEOMETRY_SCALE * clampf(float(mods.get("active_area_scale", 1.0)), 1.0, 1.30)


static func geometry(brush: String, mods: Dictionary = {}, active: bool = false) -> Dictionary:
	# Pure shape parameters. Contact clocks, warnings and previews query the same released mods
	# every step, so results are shared read-only; callers copy them before any local edit.
	var cached: Variant = _geometry_cache.get([brush, active, mods])
	if cached != null:
		return cached
	var scale := brush_scale(mods, active)
	var reach := 1.0 + 0.15 * float(mods.get("reach", 0))
	var result := {
		"distance": float(mods.get("target_distance", 4.5)) / scale,
		"scale": scale,
		"reach": float(mods.get("base_reach", ATTACK_RANGE)) * reach,
		"angle": deg_to_rad(35.0 + 7.0 * float(mods.get("fan_angle", 0))),
		"length":
		(
			3.0
			* float(mods.get("horizontal_length", 1.0))
			* (1.0 + 0.2 * float(mods.get("sweep_length", 0)))
		),
		"width": 0.5 * (1.0 + 0.2 * float(mods.get("width", 0))),
		"ring_radius": 3.5 * (1.0 + 0.15 * float(mods.get("ring", 0))),
		"ring_width": 0.5 * (1.0 + 0.25 * float(mods.get("ring_width", 0))),
		"radius": 2.25 * (1.0 + 0.15 * float(mods.get("circle", 0))),
		"point_radius": 0.875 * (1.0 + 0.2 * float(mods.get("triple", 0))),
		"spacing": 1.5 * (1.0 + 0.2 * float(mods.get("spacing", 0)))
	}
	result.make_read_only()
	if _geometry_cache.size() >= GEOMETRY_CACHE_LIMIT:
		_geometry_cache.clear()
	# The key owns a copy: later edits to the caller's mods must not alias a cached entry.
	_geometry_cache[[brush, active, mods.duplicate(true)]] = result
	return result


static func local_point(p: Vector2, origin: Vector2, direction: Vector2, scale: float) -> Vector2:
	var d := direction.normalized()
	var q := (p - origin) / scale
	return Vector2(q.dot(Vector2(-d.y, d.x)), q.dot(d))


static func centers(brush: String, mods: Dictionary = {}, active: bool = false) -> Array[Vector2]:
	var g := geometry(brush, mods, active)
	var center := Vector2(0, g.distance)
	if brush == "triple":
		return [
			center,
			center + Vector2(-g.spacing, -g.spacing * 0.58),
			center + Vector2(g.spacing, g.spacing * 0.58)
		]
	return [center]


static func inside(
	brush: String,
	p: Vector2,
	origin: Vector2,
	direction: Vector2,
	mods: Dictionary = {},
	active: bool = false
) -> bool:
	var g := geometry(brush, mods, active)
	var q := local_point(p, origin, direction, g.scale)
	match brush:
		"bucket":
			return q.length() <= g.reach and q.y >= 0 and absf(atan2(q.x, q.y)) <= g.angle
		"horizontal":
			return absf(q.x) <= g.length and absf(q.y - g.distance) <= g.width
		"vertical":
			return absf(q.x) <= g.width and q.y >= 0 and q.y <= g.reach
		"ring":
			return q.distance_to(Vector2(0, g.distance)) <= g.ring_radius + g.ring_width
		"circle":
			return q.distance_to(Vector2(0, g.distance)) <= g.radius
		"triple":
			for center in centers(brush, mods, active):
				if q.distance_to(center) <= g.point_radius:
					return true
	return false


static func ground_inside(
	brush: String, p: Vector2, origin: Vector2, direction: Vector2, mods: Dictionary, active: bool
) -> bool:
	if brush != "ring":
		return inside(brush, p, origin, direction, mods, active)
	var g := geometry(brush, mods, active)
	var q := local_point(p, origin, direction, g.scale)
	return absf(q.distance_to(Vector2(0, g.distance)) - g.ring_radius) <= g.ring_width


static func target_reach(_brush: String, _mods: Dictionary, _configured: float) -> float:
	return ATTACK_RANGE


static func load_species(path: String) -> Dictionary:
	var _startup_span := StartupTrace.scope("catalog.gd:load_species")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("species") is Dictionary:
		push_error("Invalid pet configuration: " + path)
		return {}
	var entries: Dictionary = parsed.species
	var error = validate_species(entries)
	if not error.is_empty():
		push_error("Invalid pet configuration: " + error)
		return {}
	for item in entries.values():
		item.color = int(item.color)
	return entries


static func validate_species(entries: Dictionary) -> String:
	for id in ["fox", "bird", "ray", "squirrel", "turtle", "moth", "fusion"]:
		if not entries.get(id) is Dictionary:
			return "Missing species " + id
	for id in entries:
		if not id is String or not entries[id] is Dictionary:
			return "Species IDs must identify configuration dictionaries"
		var item: Dictionary = entries[id]
		if not item.get("name") is String or not item.get("portrait") is String:
			return id + ": name and portrait must be strings"
		if (
			not (item.get("color") is float or item.get("color") is int)
			or float(item.color) != floor(float(item.color))
			or int(item.color) not in [0, 1, 2, 3, 4, 5]
			or not BRUSH_NAMES.has(item.get("brush", ""))
		):
			return id + ": invalid color or brush"
		if not item.get("attack") is Dictionary:
			return id + ": missing attack"
		var attack: Dictionary = item.attack
		var attack_error := _validate_attack(id, attack)
		if not attack_error.is_empty():
			return attack_error
		var behavior_error := PetBehavior.validate(item, STAGE_POWER.size())
		if not behavior_error.is_empty():
			return id + ": " + behavior_error
		if item.has("stage_portraits"):
			if (
				not item.stage_portraits is Array
				or item.stage_portraits.size() != STAGE_POWER.size()
			):
				return id + ": invalid stage portraits"
			for portrait in item.stage_portraits:
				if not portrait is String or portrait.is_empty():
					return id + ": invalid stage portrait path"
		if item.has("asset_id"):
			if (
				not item.asset_id is String
				or not item.get("body_height") is float
				or item.body_height <= 0
			):
				return id + ": invalid animation metadata"
		if attack.range > 13:
			return id + ": range must be <=13"
		if (
			not (attack.get("ink_cost") is int or attack.get("ink_cost") is float)
			or float(attack.ink_cost) != 0.0
		):
			return id + ": attacks are free; ink_cost must be 0"
	return ""


static func _validate_attack(id: String, attack: Dictionary) -> String:
	if attack.get("spray", "") not in ["", "fan", "sweep", "stream", "lob"]:
		return id + ": invalid spray delivery"
	if not attack.get("enabled") is bool or not attack.get("mods") is Dictionary:
		return id + ": invalid enabled/mods"
	for key in ["interval", "range", "damage", "dot"]:
		var value = attack.get(key)
		if not (value is float or value is int) or not is_finite(float(value)) or value <= 0:
			return id + ": invalid " + key
	if not PetBehavior.number(attack.get("life"), 0, 9007199254740991):
		return id + ": invalid life"
	for key in attack.mods:
		var value = attack.mods[key]
		if (
			key != "horizontal_length"
			or not (value is int or value is float)
			or not is_finite(float(value))
			or value <= 0
			or value > 2
		):
			return id + ": invalid geometry modifier"
	return ""


static func portrait_path(species: String, stage: int = 1) -> String:
	var path := configured_portrait_path(species, stage)
	if species in RANDOM_PET_SPECIES:
		var expected := "%s_阶段%02d_立绘.png" % [species, PetResources.art_stage(stage)]
		if path != PetResources.ROOT + expected:
			return ""
	return path


static func pet_resources_ready(species: String) -> bool:
	if SPECIES[species].name != PetResources.NAMES.get(species, ""):
		return false
	for stage in range(1, STAGE_POWER.size() + 1):
		if not PetResources.available(species, stage):
			return false
		var path := portrait_path(species, stage)
		if path.is_empty() or not ResourceLoader.exists(path):
			return false
	return true


static func pet_candidates() -> Array:
	return RANDOM_PET_SPECIES.filter(pet_resources_ready)


static func partner_label(species: String) -> String:
	var info: Dictionary = SPECIES[species]
	var label := str(info.get("partner_label", COLOR_NAMES[int(info.color)]))
	return label if label in ["红", "黄", "蓝"] else ""


static func starter_candidates() -> Array:
	for species in STARTER_ORB_SPECIES:
		if not SPECIES.has(species) or not pet_resources_ready(species):
			push_error("开场星灵 %s 缺少配置、立绘或动作" % species)
			return []
	return STARTER_ORB_SPECIES.duplicate()


static func configured_portrait_path(species: String, stage: int = 1) -> String:
	if SPECIES[species].has("stage_portraits"):
		return SPECIES[species].stage_portraits[clampi(stage, 1, STAGE_POWER.size()) - 1]
	var path: String = SPECIES[species].portrait
	return path % clampi(stage, 1, STAGE_POWER.size()) if SPECIES[species].has("asset_id") else path
