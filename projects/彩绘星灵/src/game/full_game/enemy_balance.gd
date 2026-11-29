extends RefCounted
## Shared spawn values and the one-time v3 Boss health conversion.
const CLEAN_COOLDOWN := 4.0
const CLEAN_INITIAL_COOLDOWN := 3.5
const CLEAN_WARNING := 0.5
const CLEAN_STAGGER := 0.2
const BOSS_HEALTH_MULTIPLIER := 5.0
const BOSS_HEALTH_VERSION := 1


static func spawn_health(planet: int, elite: bool, boss: bool) -> float:
	var health := 40.0 + float(planet - 1) * 12.0
	if elite:
		health *= 2.0
	if boss:
		health *= 6.0 * BOSS_HEALTH_MULTIPLIER
	return health


static func first_cleanup(enemy_id: int) -> float:
	return CLEAN_INITIAL_COOLDOWN + float(enemy_id % 4) * CLEAN_STAGGER


static func migrate_boss_health(state: Dictionary) -> bool:
	var changed := false
	for enemy in state.get("enemies", []):
		if not enemy is Dictionary or not enemy.get("boss", false):
			continue
		if int(enemy.get("boss_health_version", 0)) >= BOSS_HEALTH_VERSION:
			continue
		# Dye amounts and body-band endpoints are already normalized fractions.
		# Scale both health values without changing those fractions or reviving a corpse.
		enemy.hp = float(enemy.hp) * BOSS_HEALTH_MULTIPLIER
		enemy.max_hp = float(enemy.max_hp) * BOSS_HEALTH_MULTIPLIER
		enemy.boss_health_version = BOSS_HEALTH_VERSION
		changed = true
	return changed
