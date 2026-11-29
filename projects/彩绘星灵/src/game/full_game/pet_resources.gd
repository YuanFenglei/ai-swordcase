extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Exact species/stage/direction admission shared by rewards and animation loading.
const NAMES := {
	"fox": "焰尾狐", "bird": "丹羽啾", "squirrel": "蜜晶甲", "ray": "霜团獭",
	"lion": "绯焰狮", "boar": "焰鬃野猪", "kangaroo": "炽拳袋鼠", "raccoon": "枫绒貉",
	"crab": "熔珊蟹", "crocodile": "赤脊鳄", "pangolin": "金沙甲兽", "sheep": "暖霆羊",
	"rabbit": "柠月兔", "hedgehog": "金棘刺猬", "honey_squirrel": "蜜穗松鼠", "horse": "晴鬃马",
	"bison": "雷肩野牛", "bee": "蜜绒蜂", "wolf": "霜啸狼", "penguin": "汐羽企鹅",
	"bear": "霜岳熊", "bat": "月膜蝠", "shark": "澜刃鲨", "seahorse": "潮冠海马"
}
const ROOT := "res://full_game/art/星灵角色资源/"
const DIRECTIONS := ["right", "left"]
static var entries: Dictionary = {}


static func load_entries() -> void:
	var _startup_span := StartupTrace.scope("pet_resources.gd:load_entries")
	if not entries.is_empty():
		return
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "资源清单.json"))
	if not manifest is Dictionary or not manifest.get("items") is Array:
		push_error("Invalid character art manifest")
		return
	for item in manifest.items:
		entries["%s:%d" % [item.species, int(item.stage)]] = item


static func art_stage(stage: int) -> int:
	return clampi(stage, 1, 3)


static func entry(species: String, stage: int) -> Dictionary:
	load_entries()
	return entries.get("%s:%d" % [species, art_stage(stage)], {})


static func available(species: String, stage: int) -> bool:
	var item := entry(species, stage)
	if item.get("species", "") != species or int(item.get("stage", 0)) != art_stage(stage):
		return false
	var prefix := "%s_阶段%02d_" % [species, int(item.stage)]
	var actions := {"walk": "行走", "idle": "站立", "hurt": "受击"} if species == "hero" else {
		"walk": "行走", "attack": "攻击"}
	for action in actions:
		for side in DIRECTIONS:
			var animation: Dictionary = item.get("actions", {}).get(action, {}).get(side, {})
			var file := prefix + str(actions[action]) + ("_右.png" if side == "right" else "_左.png")
			if animation.get("file", "") != file or not ResourceLoader.exists(ROOT + file):
				return false
	return item.get("portrait", "") == prefix + "立绘.png" and ResourceLoader.exists(ROOT + str(item.portrait))
