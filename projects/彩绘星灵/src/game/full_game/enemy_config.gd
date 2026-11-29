extends RefCounted
## Encounter-owned enemy configuration; factories consume these values without choosing balance.
const Balance = preload("res://full_game/enemy_balance.gd")
const NORMAL := ["scraper", "charger", "hollow"]
const ELITES := ["shell", "crusher", "nest"]
const BOSSES := ["devourer", "crown", "erosion"]
const THEMES := {"devourer": "草原溪流", "crown": "秋季林地", "erosion": "雨林湖泊"}
const NAMES := {
	"scraper": "擦痕团", "charger": "裂行块", "hollow": "空腔浮块",
	"shell": "层壳重卫", "crusher": "裂纹碾行者", "nest": "缺色巢块",
	"devourer": "吞色巨构", "crown": "枯冠抹影", "erosion": "空环蚀核"
}


static func spawn(wave: Dictionary, planet: int, boss_type: String) -> Dictionary:
	var result := wave.duplicate(true)
	var kind := int(wave.get("kind", 0))
	var fallback: String = boss_type if wave.boss else (ELITES[kind % 3] if wave.elite else NORMAL[kind % 3])
	result.archetype = wave.get("archetype", fallback)
	result.health = Balance.spawn_health(planet, wave.elite, wave.boss)
	result.boss_health_version = Balance.BOSS_HEALTH_VERSION
	return result


static func damage_factor(enemy: Dictionary, origin: Variant) -> float:
	if (
		enemy.get("archetype", "") != "shell"
		or enemy.get("ai_state", "") == "recover"
		or not origin is Vector2
	):
		return 1.0
	var incoming: Vector2 = Vector2(enemy.pos).direction_to(origin)
	return 0.5 if incoming.dot(enemy.get("facing", Vector2.UP)) >= 0.5 else 1.0
