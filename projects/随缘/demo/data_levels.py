"""Five handcrafted 10x4 tactical puzzle stages + validation + test formations."""
from __future__ import annotations

from data_classes import ALL_SKILL_IDS, CLASSES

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


def _build_cumulative_unlocks(stage_additions: list[dict[str, list[str]]]) -> list[dict[str, list[str]]]:
    current: dict[str, list[str]] = {}
    snapshots: list[dict[str, list[str]]] = []
    for add in stage_additions:
        for job, sids in add.items():
            lst = list(current.get(job, []))
            for sid in sids:
                if sid not in lst:
                    lst.append(sid)
            current[job] = lst
        snapshots.append({job: list(sids) for job, sids in current.items()})
    return snapshots


_TUTORIAL_SKILL_ADDS: list[dict[str, list[str]]] = [
    # T1: pure whiteboard (weapon triangle & 法克重甲 always active)
    {},
    # T2: speed follow-up & bloodlust + heal
    {"cleric": ["cleric_heal"], "berserker": ["berserker_bloodlust"]},
    # T3: charge momentum & armored ZOC / anti-cav
    {"armored": ["armored_zoc", "armored_anti_cav"], "cavalry": ["cavalry_charge", "cavalry_hunt"]},
    # T4: PP reactions
    {"sniper": ["sniper_retreat"], "mage": ["mage_shield", "mage_swap"]},
    # T5: river freeze & cavalry pierce
    {"mage": ["mage_freeze"], "cavalry": ["cavalry_pierce"]},
    # T6: swamp speed control + pull & pin
    {"cleric": ["cleric_pull"], "sniper": ["sniper_pin"]},
    # T7: grassland dodge + alt skills
    {"assassin": ["assassin_backstab", "assassin_grass", "assassin_shadowstep"]},
    # T8: unlock all remaining skills including leaps, arcs, bash, and ultimates
    {job: list(sids) for job, sids in ALL_SKILL_IDS.items()},
]

_TUTORIAL_UNLOCKS = _build_cumulative_unlocks(_TUTORIAL_SKILL_ADDS)


TUTORIAL_LEVELS = [
    {
        "id": 1,
        "code": "T1",
        "name": "T1 · 对位与破甲",
        "terrain_tag": "平原",
        "subtitle": "纯粹白板局：只讲武器克制（剑克斧、枪克剑）与法师破重甲。",
        "hint": "提示：把法师换到上路熔化重甲，把剑士换到下路克制敌方斧狂战。",
        "lesson_badge": "T1 · 对位与破甲",
        "lesson_goal": "法术克重甲、铁剑克铁斧，交换上下路即可反败为胜。",
        "ally_roster": ["berserker", "mage"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[0],
        "new_skills": [],
        "allow_pp": False,
        "allow_ult": False,
        "allow_alt_skills": False,
        "allow_levelup": False,
        "terrain": [
            "..........",
            "....##....",
            "....##....",
            "..........",
        ],
        "default_starts": [[3, 0], [3, 3]],
        "solution_starts": [[3, 3], [3, 0]],
        "solution_alt_skills": {},
        "enemies": [
            {"job": "armored", "x": 4, "y": 0, "hp": 28, "atk": 18, "spd": 4, "def": 14, "res": 1},
            {"job": "berserker", "x": 5, "y": 3, "hp": 25, "atk": 17, "spd": 12, "def": 5, "res": 3},
        ],
    },
    {
        "id": 2,
        "code": "T2",
        "name": "T2 · 速度与追击",
        "terrain_tag": "平原",
        "subtitle": "解锁【圣光抚育】与【血性死斗】：高速狂战顶前追击，牧师在后持续抬血。",
        "hint": "提示：牧师不能反击且站前排会被集火；把狂战先锋换到前排吃伤害触发追击与死斗。",
        "lesson_badge": "T2 · 速度与追击",
        "lesson_goal": "狂战前置靠高速度二连击与血性死斗收割，牧师退居后方安心治疗。",
        "ally_roster": ["berserker", "cleric"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[1],
        "new_skills": ["cleric_heal", "berserker_bloodlust"],
        "allow_pp": False,
        "allow_ult": False,
        "allow_alt_skills": False,
        "allow_levelup": False,
        "terrain": [
            "..........",
            "..........",
            "..........",
            "..........",
        ],
        "default_starts": [[1, 1], [3, 1]],
        "solution_starts": [[3, 1], [2, 1]],
        "solution_alt_skills": {},
        "enemies": [
            {"job": "sniper", "x": 4, "y": 1, "hp": 18, "atk": 13, "spd": 9, "def": 2, "res": 2},
            {"job": "sniper", "x": 5, "y": 1, "hp": 18, "atk": 13, "spd": 9, "def": 2, "res": 2},
        ],
    },
    {
        "id": 3,
        "code": "T3",
        "name": "T3 · 冲锋与 ZOC",
        "terrain_tag": "平原",
        "subtitle": "解锁重甲【阵线锁死/拒马重铠】与骑兵【冲力动能/猎杀后排】。",
        "hint": "提示：骑兵直冲上路会撞进重甲十字 ZOC 断掉冲锋并吃拒马反击；改走下路侧翼直切弓法。",
        "lesson_badge": "T3 · 冲锋与 ZOC",
        "lesson_goal": "避开重甲十字 ZOC，让骑兵满冲锋从下路猎杀布衣后排，法师留上路破甲。",
        "ally_roster": ["cavalry", "mage"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[2],
        "new_skills": ["armored_zoc", "armored_anti_cav", "cavalry_charge", "cavalry_hunt"],
        "allow_pp": False,
        "allow_ult": False,
        "allow_alt_skills": False,
        "allow_levelup": False,
        "terrain": [
            "..........",
            "....##....",
            "..........",
            "..........",
        ],
        "default_starts": [[2, 0], [0, 3]],
        "solution_starts": [[2, 3], [3, 0]],
        "solution_alt_skills": {},
        "enemies": [
            {"job": "armored", "x": 5, "y": 0, "hp": 26, "atk": 14, "spd": 2, "def": 13, "res": 1},
            {"job": "mage", "x": 6, "y": 2, "hp": 15, "atk": 14, "spd": 6, "def": 2, "res": 8},
            {"job": "sniper", "x": 6, "y": 3, "hp": 15, "atk": 12, "spd": 8, "def": 3, "res": 3},
        ],
    },
    {
        "id": 4,
        "code": "T4",
        "name": "T4 · 盲区与 PP 反应",
        "terrain_tag": "平原",
        "subtitle": "开启 PP 反应系统，解锁【急促后撤步】【法力护盾】【移形换位】。",
        "hint": "提示：神射手身后必须留出空格才能触发急促后撤步；法师贴近狂战先锋才能移形换位保命。",
        "lesson_badge": "T4 · 盲区与 PP 反应",
        "lesson_goal": "给弓手留后撤格、让法师紧贴近战友军，最大化 PP 防御反应。",
        "ally_roster": ["sniper", "mage", "berserker"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[3],
        "new_skills": ["sniper_retreat", "mage_shield", "mage_swap"],
        "allow_pp": True,
        "allow_ult": False,
        "allow_alt_skills": False,
        "allow_levelup": False,
        "terrain": [
            "..........",
            "..........",
            "..........",
            "..........",
        ],
        "default_starts": [[0, 2], [3, 0], [0, 3]],
        "solution_starts": [[2, 1], [3, 2], [2, 2]],
        "solution_alt_skills": {},
        "enemies": [
            {"job": "cavalry", "x": 4, "y": 1, "hp": 20, "atk": 16, "spd": 10, "def": 3, "res": 2},
            {"job": "cavalry", "x": 4, "y": 2, "hp": 20, "atk": 16, "spd": 10, "def": 3, "res": 2},
            {"job": "berserker", "x": 5, "y": 2, "hp": 19, "atk": 17, "spd": 10, "def": 2, "res": 2},
        ],
    },
    {
        "id": 5,
        "code": "T5",
        "name": "T5 · 河流与冰桥",
        "terrain_tag": "河流",
        "subtitle": "解锁【冻土成冰】与【骑枪贯通】：法师隔河冻结水面，骑兵借冰面全速冲锋贯通敌阵。",
        "hint": "提示：让法师先在河岸对齐重甲施法冻出冰桥，骑兵排在同线后方，即可踏冰贯通后排弓手。",
        "lesson_badge": "T5 · 河流与冰桥",
        "lesson_goal": "法师先手【冻土成冰】铺桥，骑兵再满动能冲锋触发【骑枪贯通】。",
        "ally_roster": ["mage", "cavalry"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[4],
        "new_skills": ["mage_freeze", "cavalry_pierce"],
        "allow_pp": True,
        "allow_ult": False,
        "allow_alt_skills": False,
        "allow_levelup": False,
        "terrain": [
            "....~.....",
            "....~.....",
            "....~.....",
            "....~.....",
        ],
        "default_starts": [[0, 0], [3, 2]],
        "solution_starts": [[3, 1], [0, 1]],
        "solution_alt_skills": {},
        "enemies": [
            {"job": "armored", "x": 5, "y": 1, "hp": 26, "atk": 15, "spd": 2, "def": 10, "res": 1},
            {"job": "sniper", "x": 6, "y": 1, "hp": 14, "atk": 13, "spd": 8, "def": 3, "res": 3},
            {"job": "mage", "x": 7, "y": 1, "hp": 13, "atk": 14, "spd": 6, "def": 2, "res": 5},
        ],
    },
    {
        "id": 6,
        "code": "T6",
        "name": "T6 · 沼泽与控速",
        "terrain_tag": "沼泽",
        "subtitle": "解锁【信仰牵引】与【贯甲坠击】：沼泽令踏入者 Spd-4 失去追击权。",
        "hint": "提示：全队改走上方平原保持速度优势，引敌踩沼泽后用弓手定身控速、牧师牵引救援。",
        "lesson_badge": "T6 · 沼泽与控速",
        "lesson_goal": "我方避开沼泽保留 Spd 追击，配合弓手定身与牧师牵引稳吃减速敌军。",
        "ally_roster": ["berserker", "cleric", "sniper"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[5],
        "new_skills": ["cleric_pull", "sniper_pin"],
        "allow_pp": True,
        "allow_ult": False,
        "allow_alt_skills": False,
        "allow_levelup": False,
        "terrain": [
            "..........",
            "...MMMM...",
            "...MMMM...",
            "..........",
        ],
        "default_starts": [[3, 1], [0, 3], [0, 2]],
        "solution_starts": [[3, 0], [2, 0], [0, 0]],
        "solution_alt_skills": {},
        "enemies": [
            {"job": "cavalry", "x": 5, "y": 1, "hp": 22, "atk": 16, "spd": 12, "def": 5, "res": 2},
            {"job": "berserker", "x": 5, "y": 2, "hp": 22, "atk": 16, "spd": 12, "def": 5, "res": 2},
            {"job": "sniper", "x": 7, "y": 1, "hp": 14, "atk": 11, "spd": 8, "def": 3, "res": 3},
        ],
    },
    {
        "id": 7,
        "code": "T7",
        "name": "T7 · 草原与备选技",
        "terrain_tag": "草原",
        "subtitle": "开启战前备选技，解锁刺客【影刃背刺】【草影身法】【踏影无踪】。",
        "hint": "提示：草原刺客高达+45%回避且闪避反击！战前为狂战装上【破风斩】、为弓手装上【鹰眼狙杀】。",
        "lesson_badge": "T7 · 草原与备选技",
        "lesson_goal": "面对高回避草影刺客，装上【破风斩】与【鹰眼狙杀】即可精准反制。",
        "ally_roster": ["berserker", "sniper", "cleric"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[6],
        "new_skills": ["assassin_backstab", "assassin_grass", "assassin_shadowstep"],
        "allow_pp": True,
        "allow_ult": False,
        "allow_alt_skills": True,
        "allow_levelup": False,
        "terrain": [
            "....GGGG..",
            "....GGGG..",
            "....GGGG..",
            "....GGGG..",
        ],
        "default_starts": [[3, 1], [1, 1], [0, 1]],
        "solution_starts": [[3, 1], [1, 0], [2, 1]],
        "solution_alt_skills": {"berserker": True, "sniper": True},
        "enemies": [
            {"job": "assassin", "x": 4, "y": 1, "hp": 18, "atk": 13, "spd": 16, "def": 4, "res": 4},
            {"job": "assassin", "x": 6, "y": 2, "hp": 18, "atk": 13, "spd": 16, "def": 4, "res": 4},
            {"job": "sniper", "x": 7, "y": 1, "hp": 16, "atk": 10, "spd": 9, "def": 3, "res": 3},
        ],
    },
    {
        "id": 8,
        "code": "T8",
        "name": "T8 · 城墙与奥义毕业",
        "terrain_tag": "城墙",
        "subtitle": "全技能与奥义解锁毕业考！规避盾牌撞墙眩晕，用跃击、曲射与奥义破局。",
        "hint": "提示：别把脆皮挤在城墙前吃【盾牌冲撞】眩晕；改走上下开放通道并装上所需特技配合全员奥义。",
        "lesson_badge": "T8 · 城墙与奥义毕业",
        "lesson_goal": "避开靠墙受撞眩晕站位，借【曲射】【跃击】与全员奥义完成综合毕业战。",
        "ally_roster": ["berserker", "mage", "sniper", "cleric"],
        "unlocked_skills": _TUTORIAL_UNLOCKS[7],
        "new_skills": [
            "berserker_leap",
            "sniper_arc",
            "armored_bash",
            "berserker_ult",
            "mage_ult",
            "sniper_ult",
            "cleric_ult",
            "armored_ult",
        ],
        "allow_pp": True,
        "allow_ult": True,
        "allow_alt_skills": True,
        "allow_levelup": False,
        "terrain": [
            "..........",
            ".#........",
            ".#........",
            "..........",
        ],
        "default_starts": [[2, 1], [2, 2], [3, 1], [3, 2]],
        "solution_starts": [[3, 0], [1, 0], [0, 3], [2, 3]],
        "solution_alt_skills": {"berserker": True, "mage": True, "sniper": True, "cleric": True},
        "enemies": [
            {"job": "armored", "x": 4, "y": 1, "hp": 32, "atk": 16, "spd": 2, "def": 14, "res": 1},
            {"job": "armored", "x": 4, "y": 2, "hp": 32, "atk": 16, "spd": 2, "def": 14, "res": 1},
            {"job": "berserker", "x": 5, "y": 0, "hp": 22, "atk": 19, "spd": 14, "def": 5, "res": 2},
            {"job": "sniper", "x": 6, "y": 2, "hp": 18, "atk": 16, "spd": 10, "def": 4, "res": 4},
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

    if "ally_roster" in level:
        roster = level["ally_roster"]
        if not roster:
            raise ValueError("ally_roster must not be empty")
        for job in roster:
            if job not in CLASSES:
                raise ValueError(f"Unknown ally job: {job}")
        expected_starts = len(roster)
    else:
        expected_starts = 5

    starts = level.get("default_starts", [])
    if len(starts) != expected_starts:
        raise ValueError(f"Must have {expected_starts} player start positions")
    seen = set()
    for sx, sy in starts:
        if not (0 <= sx < 4 and 0 <= sy < MAP_H):
            raise ValueError(f"Player start ({sx},{sy}) outside 4x4 zone")
        if rows[sy][sx] == "#":
            raise ValueError(f"Player start ({sx},{sy}) is on a wall")
        if (sx, sy) in seen:
            raise ValueError(f"Duplicate player start ({sx},{sy})")
        seen.add((sx, sy))

    if "solution_starts" in level:
        sol_starts = level["solution_starts"]
        if len(sol_starts) != expected_starts:
            raise ValueError(f"Must have {expected_starts} solution start positions")
        sol_seen = set()
        for sx, sy in sol_starts:
            if not (0 <= sx < 4 and 0 <= sy < MAP_H):
                raise ValueError(f"Solution start ({sx},{sy}) outside 4x4 zone")
            if rows[sy][sx] == "#":
                raise ValueError(f"Solution start ({sx},{sy}) is on a wall")
            if (sx, sy) in sol_seen:
                raise ValueError(f"Duplicate solution start ({sx},{sy})")
            sol_seen.add((sx, sy))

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
