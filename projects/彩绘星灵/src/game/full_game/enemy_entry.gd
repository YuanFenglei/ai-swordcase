extends RefCounted
## Simulation-owned birth clock. The renderer only samples these values.
const OPEN_TIME := 0.8
const EXIT_TIME := 1.0
const LAND_TIME := 0.62


static func locked(enemy: Dictionary) -> bool:
	return enemy.get("dormant", false) or float(enemy.get("grace", 0.0)) > 0.0


static func emerging(enemy: Dictionary) -> bool:
	return enemy.get("entering", false) and locked(enemy)


static func age(enemy: Dictionary) -> float:
	return clampf(EXIT_TIME - float(enemy.get("grace", 0.0)), 0.0, EXIT_TIME)


static func revealed(enemy: Dictionary) -> bool:
	return not emerging(enemy) or age(enemy) > 0.02


static func aperture(enemy: Dictionary) -> float:
	return 1.0 - smoothstep(LAND_TIME, EXIT_TIME, age(enemy))


static func lift(enemy: Dictionary) -> float:
	if not emerging(enemy):
		return 0.0
	return sin(clampf(age(enemy) / LAND_TIME, 0.0, 1.0) * PI) * 1.15


static func stretch(enemy: Dictionary) -> Vector3:
	if not emerging(enemy):
		return Vector3.ONE
	var t := age(enemy)
	var reveal := smoothstep(0.0, 0.18, t)
	var landing := sin(clampf((t - LAND_TIME) / 0.20, 0.0, 1.0) * PI)
	return Vector3((1.0 + landing * 0.20) * reveal, (1.0 - landing * 0.22) * reveal, 1.0)
