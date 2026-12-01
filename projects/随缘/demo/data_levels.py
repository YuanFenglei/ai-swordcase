"""Five handcrafted 10x4 tactical puzzle stages + validation + test formations."""
from __future__ import annotations

from data_classes import CLASSES

MAP_W = 10
MAP_H = 4
VALID_TERRAINS = {".", "~", "=", "M", "G", "#"}

DEFAULT_STARTS = [
    [2, 0],  # berserker
    [1, 1],  # mage
    [0, 1],  # cleric
    [2, 2],  # cavalry
    [0, 2],  # sniper
]

LEVELS = [
    {
        "id": 1,
        "name": "第一关 · 平原隘口",
        "terrain_tag": "平原",
        "subtitle": "重甲封锁中央窄道，法师破甲、骑兵侧翼迂回、战士切入清扫后排。",
        "hint": "提示：将元素法师前置在重甲攻击线后方破盾，突击骑兵可从下方或侧翼绕开重甲 ZOC 猎杀敌方弓法。",
        "terrain": [
            "....#.....",
            "..........",
            "..........",
            ".....#....",
        ],
        "default_starts": [
            [2, 1],  # berserker
            [1, 1],  # mage
            [0, 1],  # cleric
            [2, 2],  # cavalry
            [0, 2],  # sniper
        ],
        "recommended_starts": [
            [3, 1],  # berserker
            [2, 1],  # mage
            [1, 1],  # cleric
            [3, 2],  # cavalry
            [1, 2],  # sniper
        ],
        "enemies": [
            {"job": "armored", "x": 6, "y": 1, "hp": 30, "atk": 10},
            {"job": "berserker", "x": 6, "y": 2, "hp": 22, "atk": 13},
            {"job": "sniper", "x": 8, "y": 1, "hp": 18, "atk": 11},
            {"job": "mage", "x": 8, "y": 2, "hp": 17, "atk": 13},
        ],
    },
    {
        "id": 2,
        "name": "第二关 · 寒溪渡口",
        "terrain_tag": "河流",
        "subtitle": "纵贯河流阻断骑兵冲锋且减速，仅上方有1座木桥。用冻土成冰与跃击破局！",
        "hint": "提示：敌重甲堵在桥头。让法师对第2~3行河对岸施法冻结水面为【冰面】，为骑兵开辟第二条冲锋通道。",
        "terrain": [
            "....~~....",
            "....==....",
            "....~~....",
            "....~~....",
        ],
        "default_starts": [
            [2, 2],  # berserker
            [2, 1],  # mage
            [0, 1],  # cleric
            [1, 2],  # cavalry
            [0, 2],  # sniper
        ],
        "recommended_starts": [
            [3, 2],  # berserker leaps river
            [3, 1],  # mage freezes river or blasts armored
            [2, 1],  # cleric supports frontline
            [2, 2],  # cavalry rides over frozen tile
            [1, 1],  # sniper snipes across river
        ],
        "enemies": [
            {"job": "armored", "x": 6, "y": 1, "hp": 30, "atk": 10},
            {"job": "mage", "x": 7, "y": 0, "hp": 18, "atk": 13},
            {"job": "mage", "x": 7, "y": 3, "hp": 18, "atk": 13},
            {"job": "sniper", "x": 8, "y": 2, "hp": 19, "atk": 11},
        ],
    },
    {
        "id": 3,
        "name": "第三关 · 沉雾泥沼",
        "terrain_tag": "沼泽",
        "subtitle": "中央大面积沼泽令踏入者速度 Spd-4 并消耗双倍移动力，顺位与追击格局剧变！",
        "hint": "提示：避免高敏近战硬踩中央沼泽失去追击权；利用上下平原边路包抄，让弓法远程点杀陷入泥沼的敌军。",
        "terrain": [
            "..........",
            "....MMM...",
            "....MMM...",
            "..........",
        ],
        "default_starts": [
            [2, 0],  # berserker
            [1, 1],  # mage
            [0, 1],  # cleric
            [2, 3],  # cavalry
            [0, 2],  # sniper
        ],
        "recommended_starts": [
            [3, 0],  # berserker top plains flank
            [2, 1],  # mage safe behind
            [1, 1],  # cleric
            [3, 3],  # cavalry bottom plains flank
            [1, 2],  # sniper
        ],
        "enemies": [
            {"job": "armored", "x": 6, "y": 2, "hp": 31, "atk": 11},
            {"job": "berserker", "x": 6, "y": 0, "hp": 23, "atk": 14},
            {"job": "berserker", "x": 6, "y": 3, "hp": 23, "atk": 14},
            {"job": "assassin", "x": 7, "y": 1, "hp": 18, "atk": 13},
            {"job": "mage", "x": 8, "y": 2, "hp": 18, "atk": 13},
        ],
    },
    {
        "id": 4,
        "name": "第四关 · 风语荒原",
        "terrain_tag": "草原",
        "subtitle": "草原格赋予+30%回避，暗影刺客在草原更是高达+45%回避且闪避即反击！",
        "hint": "提示：刺客会无视重甲绕后切布衣。用神射手【贯甲坠击】(+30%命中+定身) 压制刺客，战士护住两翼，法师蓄力连锁闪电。",
        "terrain": [
            "....GGG...",
            ".....G.G..",
            "....G.....",
            "....GGG...",
        ],
        "default_starts": [
            [2, 0],  # berserker
            [1, 1],  # mage
            [0, 1],  # cleric
            [2, 3],  # cavalry
            [0, 2],  # sniper
        ],
        "recommended_starts": [
            [3, 0],  # berserker intercepts top assassin
            [2, 1],  # mage protected
            [1, 1],  # cleric protects mage/sniper
            [3, 3],  # cavalry intercepts bottom assassin
            [1, 2],  # sniper counters mobile assassins
        ],
        "enemies": [
            {"job": "assassin", "x": 6, "y": 0, "hp": 18, "atk": 13},
            {"job": "assassin", "x": 6, "y": 3, "hp": 18, "atk": 13},
            {"job": "armored", "x": 6, "y": 2, "hp": 30, "atk": 11},
            {"job": "sniper", "x": 8, "y": 1, "hp": 19, "atk": 11},
            {"job": "sniper", "x": 8, "y": 2, "hp": 19, "atk": 11},
        ],
    },
    {
        "id": 5,
        "name": "第五关 · 断壁关隘",
        "terrain_tag": "城墙",
        "subtitle": "交错城墙阻断常规直线弹道；重甲步兵伺机用盾牌冲撞将我方撞墙眩晕！",
        "hint": "提示：别把脆皮背靠城墙放置！神射手可【曲射抛物线】隔墙点杀后排，狂战先锋【暗影跃击】翻墙破阵。",
        "terrain": [
            "....#.....",
            ".....#....",
            ".....#....",
            "....#.....",
        ],
        "default_starts": [
            [2, 1],  # berserker
            [1, 1],  # mage
            [0, 1],  # cleric
            [2, 2],  # cavalry
            [0, 2],  # sniper
        ],
        "recommended_starts": [
            [3, 1],  # berserker leaps over wall
            [2, 2],  # mage blasts armored through gap
            [1, 2],  # cleric
            [3, 2],  # cavalry charges gap
            [1, 1],  # sniper arcs over wall
        ],
        "enemies": [
            {"job": "armored", "x": 6, "y": 1, "hp": 32, "atk": 11},
            {"job": "armored", "x": 6, "y": 2, "hp": 32, "atk": 11},
            {"job": "assassin", "x": 7, "y": 0, "hp": 18, "atk": 13},
            {"job": "sniper", "x": 8, "y": 1, "hp": 19, "atk": 11},
            {"job": "mage", "x": 8, "y": 3, "hp": 18, "atk": 13},
        ],
    },
]


def validate_level(level: dict) -> bool:
    """Validate 10x4 level layout, spawn zones, and enemy definitions."""
    rows = level.get("terrain", [])
    if len(rows) != MAP_H or any(len(r) != MAP_W for r in rows):
        raise ValueError(f"Level {level.get('id')} must be {MAP_W}x{MAP_H}")
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch not in VALID_TERRAINS:
                raise ValueError(f"Invalid terrain '{ch}' at ({x},{y})")

    starts = level.get("default_starts", [])
    if len(starts) != 5:
        raise ValueError("Must have 5 player start positions")
    seen = set()
    for sx, sy in starts:
        if not (0 <= sx < 4 and 0 <= sy < MAP_H):
            raise ValueError(f"Player start ({sx},{sy}) outside 4x4 zone")
        if rows[sy][sx] == "#":
            raise ValueError(f"Player start ({sx},{sy}) is on a wall")
        if (sx, sy) in seen:
            raise ValueError(f"Duplicate player start ({sx},{sy})")
        seen.add((sx, sy))

    enemies = level.get("enemies", [])
    if not enemies:
        raise ValueError("Level must have at least 1 enemy")
    for e in enemies:
        ex, ey = e["x"], e["y"]
        if not (4 <= ex < MAP_W and 0 <= ey < MAP_H):
            raise ValueError(f"Enemy ({ex},{ey}) outside valid spawn zone")
        if rows[ey][ex] == "#":
            raise ValueError(f"Enemy ({ex},{ey}) is on a wall")
        if e["job"] not in CLASSES:
            raise ValueError(f"Unknown enemy job: {e['job']}")
        if (ex, ey) in seen:
            raise ValueError(f"Overlapping unit at ({ex},{ey})")
        seen.add((ex, ey))
    return True
