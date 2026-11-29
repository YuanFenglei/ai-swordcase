extends RefCounted
## Stable IDs, timing and ranges for the three shared experience unlocks.
const INTERVAL := 40.0
const EPSILON := 0.000001
const RED_RADIUS := 8.0
const RED_DAMAGE := 26.0
const YELLOW_RADIUS := 7.5
const YELLOW_DURATION := 4.0
const YELLOW_PULSE := 0.5
const YELLOW_PULSES := 8
const YELLOW_PULL := 1.25
const YELLOW_DAMAGE := 2.5
const BLUE_FIRST_RANGE := 10.0
const BLUE_JUMP_RANGE := 5.5
const BLUE_MAX_RANGE := 18.0
const BLUE_MAX_HITS := 6
const BLUE_DAMAGE := 20.0
const BLUE_FALLOFF := 0.88
const IDS := ["color_ultimate_red", "color_ultimate_yellow", "color_ultimate_blue"]
const UPGRADES := [
	{"id": IDS[0], "name": "绯星天降", "description": "红星灵召来落星，瞬间打击落点周围8米内的敌人。",
		"max": 1, "tag": "color_ultimate"},
	{"id": IDS[1], "name": "金穗引潮", "description": "黄星灵展开4秒引潮，在7.5米内持续引敌并造成伤害。首领不会被拉动。",
		"max": 1, "tag": "color_ultimate"},
	{"id": IDS[2], "name": "澄星连闪", "description": "蓝星灵从10米内的首个目标出发，连闪最多6名邻近敌人。",
		"max": 1, "tag": "color_ultimate"},
]
