"""Class templates, weapons, counter rules, and skill pools for 《随缘》 5-stage demo."""
from __future__ import annotations

import math

WEAPONS = {
    "sword": {"name": "铁剑", "hit": 90, "crit": 10, "range": (1, 1), "dmg_type": "phys"},
    "axe": {"name": "铁斧", "hit": 78, "crit": 8, "range": (1, 1), "dmg_type": "phys"},
    "lance": {"name": "铁枪", "hit": 88, "crit": 5, "range": (1, 1), "dmg_type": "phys"},
    "bow": {"name": "长弓", "hit": 92, "crit": 12, "range": (2, 3), "dmg_type": "phys"},
    "magic": {"name": "元素法典", "hit": 92, "crit": 5, "range": (1, 2), "dmg_type": "mag"},
    "staff": {"name": "圣光权杖", "hit": 95, "crit": 0, "range": (1, 2), "dmg_type": "mag"},
    "dagger": {"name": "影刃", "hit": 92, "crit": 18, "range": (1, 1), "dmg_type": "phys"},
}

TRIANGLE = {
    ("sword", "axe"): 1,
    ("axe", "lance"): 1,
    ("lance", "sword"): 1,
    ("axe", "sword"): -1,
    ("lance", "axe"): -1,
    ("sword", "lance"): -1,
}

CLASSES = {
    "berserker": {
        "name": "狂战先锋",
        "short": "战",
        "hp": 26,
        "atk": 16,
        "spd": 14,
        "def": 5,
        "res": 3,
        "mov": 2,
        "skl": 10,
        "lck": 6,
        "growth": {"hp": 80, "atk": 65, "spd": 55, "def": 35, "res": 20, "skl": 45, "lck": 35},
        "pp": 1,
        "ult_cd": 3,
        "weapon_ally": "sword",
        "weapon_enemy": "axe",
        "tags": ["melee"],
        "sprite_ally": "ally_berserker",
        "sprite_enemy": "enemy_berserker",
        "ult_name": "怒气狂澜",
        "alt_skill": {
            "id": "wind_cleave",
            "name": "破风斩",
            "desc": "【备选】攻击命中+20%，且无视草原(+30%)回避加成。",
        },
        "skill_ids": ["berserker_slash", "berserker_leap", "berserker_bloodlust", "berserker_armor_break", "berserker_ult", "berserker_counter"],
        "skills": [
            ("斜切劈砍", "姿态：可斜角切入近战，自身先手追击"),
            ("暗影跃击", "主动：跨越1格河流/城墙/ZOC，跃至敌侧空地"),
            ("血性死斗", "被动：HP≤50%时 Atk+3 且必定二连击"),
            ("破甲碎骨", "克制：对高防目标追加 50% 防御差值真伤"),
            ("怒气狂澜", "奥义(CD3)：消耗至多半血对十字4格造成1.3×必中横扫并吸血50%"),
            ("狂战反掠", "PP反应：首次受近战打击时耗1 PP先手反砍60%伤害"),
        ],
    },
    "mage": {
        "name": "元素法师",
        "short": "法",
        "hp": 18,
        "atk": 15,
        "spd": 6,
        "def": 2,
        "res": 10,
        "mov": 1,
        "skl": 10,
        "lck": 6,
        "growth": {"hp": 50, "atk": 65, "spd": 45, "def": 20, "res": 60, "skl": 55, "lck": 40},
        "pp": 1,
        "ult_cd": 3,
        "weapon_ally": "magic",
        "weapon_enemy": "magic",
        "tags": ["cloth", "ranged"],
        "sprite_ally": "ally_mage",
        "sprite_enemy": "enemy_mage",
        "ult_name": "连锁闪电",
        "alt_skill": {
            "id": "frost_lance",
            "name": "极寒冰锥",
            "desc": "【备选】普攻冻结目标脚下水域为冰面，并附加1回合速度-3。",
        },
        "skill_ids": ["mage_fireball", "mage_swap", "mage_freeze", "mage_shield", "mage_ult"],
        "skills": [
            ("烈火法球", "普攻：射程1~2格纯魔法伤害（结算魔防）"),
            ("移形换位", "PP反应：被近战贴脸时耗1 PP与相邻高血近战友军互换"),
            ("冻土成冰", "地形：施法路径或目标穿过河流时将其冻结为冰面(2回合)"),
            ("法力护盾", "被动：每回合首次受物理伤害抵消等同自身Res的伤害"),
            ("连锁闪电", "奥义(CD3)：必中雷击，沿相邻敌军弹跳最多3次(-20%递增)"),
        ],
    },
    "cleric": {
        "name": "战地牧师",
        "short": "牧",
        "hp": 22,
        "atk": 8,
        "spd": 8,
        "def": 6,
        "res": 11,
        "mov": 1,
        "skl": 9,
        "lck": 10,
        "growth": {"hp": 60, "atk": 35, "spd": 45, "def": 30, "res": 65, "skl": 45, "lck": 60},
        "pp": 1,
        "ult_cd": 4,
        "weapon_ally": "staff",
        "weapon_enemy": "staff",
        "tags": ["cloth", "healer"],
        "sprite_ally": "ally_cleric",
        "sprite_enemy": "ally_cleric",
        "ult_name": "绝境回生",
        "alt_skill": {
            "id": "holy_blessing",
            "name": "圣光祝福",
            "desc": "【备选】治疗或待机时使相邻友军下回合命中+20%、攻击+2。",
        },
        "skill_ids": ["cleric_heal", "cleric_pull", "cleric_aura", "cleric_retribution", "cleric_ult"],
        "skills": [
            ("圣光抚育", "姿态：为1~2格内伤势最重友军恢复7 HP（全满则惩击敌军）"),
            ("信仰牵引", "主动：将3格内HP≤40%的友军拉回身侧安全格"),
            ("庇护光环", "被动：相邻友军受到的克制额外伤害减半"),
            ("神圣惩戒", "PP反应：自身或相邻友军受击时耗1 PP反弹Res差值真伤"),
            ("绝境回生", "奥义(CD4)：全体友军清除眩晕/定身/减速并恢复10 HP"),
        ],
    },
    "cavalry": {
        "name": "突击骑兵",
        "short": "骑",
        "hp": 28,
        "atk": 13,
        "spd": 12,
        "def": 8,
        "res": 2,
        "mov": 3,
        "skl": 9,
        "lck": 6,
        "growth": {"hp": 75, "atk": 55, "spd": 50, "def": 45, "res": 20, "skl": 45, "lck": 35},
        "pp": 1,
        "ult_cd": 2,
        "weapon_ally": "lance",
        "weapon_enemy": "lance",
        "tags": ["mobile", "melee"],
        "sprite_ally": "ally_cavalry",
        "sprite_enemy": "ally_cavalry",
        "ult_name": "长驱践踏",
        "alt_skill": {
            "id": "armor_pierce",
            "name": "破阵突刺",
            "desc": "【备选】对重甲单位攻击时无视其【拒马重铠】(+5 Def)防御加成。",
        },
        "skill_ids": ["cavalry_pierce", "cavalry_flank", "cavalry_charge", "cavalry_hunt", "cavalry_ult", "cavalry_block"],
        "skills": [
            ("骑枪贯通", "姿态：直线冲刺≥2格攻击后，对目标身后1格造成70%贯通伤"),
            ("侧翼迂回", "主动：正前方受阻时斜向突进2格绕开正面重甲"),
            ("冲力动能", "被动：本回合每移动1格 Atk+1（上限+3，河流/ZOC清零）"),
            ("猎杀后排", "克制：打布衣(法/牧/弓/刺)命中+30%、无视50%防且禁反击"),
            ("长驱践踏", "奥义(CD2)：击杀后向前再突2格并对沿途敌军造成8点撞击伤"),
            ("策马格挡", "PP反应：受远程攻击时耗1 PP减伤3点并前推1格"),
        ],
    },
    "sniper": {
        "name": "神射手",
        "short": "弓",
        "hp": 20,
        "atk": 12,
        "spd": 10,
        "def": 4,
        "res": 4,
        "mov": 1,
        "skl": 13,
        "lck": 7,
        "growth": {"hp": 55, "atk": 55, "spd": 60, "def": 25, "res": 30, "skl": 70, "lck": 45},
        "pp": 1,
        "ult_cd": 3,
        "weapon_ally": "bow",
        "weapon_enemy": "bow",
        "tags": ["cloth", "ranged"],
        "sprite_ally": "ally_sniper",
        "sprite_enemy": "enemy_sniper",
        "ult_name": "落日箭雨",
        "alt_skill": {
            "id": "hawkeye",
            "name": "鹰眼狙杀",
            "desc": "【备选】攻击草原格上的敌军时必杀+20%且命中+20%。",
        },
        "skill_ids": ["sniper_snipe", "sniper_retreat", "sniper_arc", "sniper_pin", "sniper_ult"],
        "skills": [
            ("精准狙击", "姿态：射程2~3格物理点杀（近身1格为无法直攻盲区）"),
            ("急促后撤步", "PP反应：近战贴身受击前耗1 PP向后撤1格脱离并规避该击"),
            ("曲射抛物线", "被动：无视城墙与前排阻挡，直接点射射程内后排"),
            ("贯甲坠击", "克制：打高机动(骑/刺)命中+30%并附加1回合【定身】"),
            ("落日箭雨", "奥义(CD3)：对敌方密集2×2区域造成0.85×必中齐射并封锁移动"),
        ],
    },
    "armored": {
        "name": "重甲步兵",
        "short": "甲",
        "hp": 34,
        "atk": 11,
        "spd": 2,
        "def": 14,
        "res": 1,
        "mov": 1,
        "skl": 8,
        "lck": 5,
        "growth": {"hp": 85, "atk": 50, "spd": 20, "def": 70, "res": 15, "skl": 40, "lck": 30},
        "pp": 2,
        "ult_cd": 3,
        "weapon_ally": "lance",
        "weapon_enemy": "lance",
        "tags": ["armored", "melee"],
        "sprite_ally": "enemy_armored",
        "sprite_enemy": "enemy_armored",
        "ult_name": "钢铁城垒",
        "alt_skill": None,
        "skill_ids": ["armored_brace", "armored_bash", "armored_zoc", "armored_anti_cav", "armored_ult"],
        "skills": [
            ("稳固推进", "姿态：本回合未移动则受击时 Def+2"),
            ("盾牌冲撞", "主动：击退邻近敌人1格并跟进；撞墙触发1回合【眩晕】+3真伤"),
            ("阵线锁死", "被动：身周十字强ZOC，敌踏入即停且横移触发迎头痛击"),
            ("拒马重铠", "克制：受骑兵攻击 Def+5、反击命中+30%，免疫一切击退"),
            ("钢铁城垒", "奥义(CD3)：1回合免疫物理伤害并强拉2格内敌方仇恨"),
        ],
    },
    "assassin": {
        "name": "暗影刺客",
        "short": "刺",
        "hp": 19,
        "atk": 14,
        "spd": 16,
        "def": 4,
        "res": 4,
        "mov": 2,
        "skl": 14,
        "lck": 8,
        "growth": {"hp": 55, "atk": 50, "spd": 75, "def": 25, "res": 25, "skl": 65, "lck": 50},
        "pp": 2,
        "ult_cd": 3,
        "weapon_ally": "dagger",
        "weapon_enemy": "dagger",
        "tags": ["mobile", "cloth", "melee"],
        "sprite_ally": "enemy_assassin",
        "sprite_enemy": "enemy_assassin",
        "ult_name": "瞬狱连斩",
        "alt_skill": None,
        "skill_ids": ["assassin_backstab", "assassin_shadowstep", "assassin_grass", "assassin_smoke", "assassin_ult"],
        "skills": [
            ("影刃背刺", "姿态：优先切法/牧命中+30%；目标孤立无邻友时伤害+3"),
            ("踏影无踪", "被动：无视重甲ZOC拦截与沼泽额外移动消耗"),
            ("草影身法", "地形：身处草原回避额外+15%(共+45%)，闪避后耗1 PP反击70%"),
            ("烟幕脱身", "PP反应：承受≥6点非致命伤害后耗1 PP向草原或后方退1格"),
            ("瞬狱连斩", "奥义(CD3)：闪现至3格内最低血目标旁发动无视50%防二连斩"),
        ],
    },
}

ALL_SKILL_IDS: dict[str, list[str]] = {job: list(tpl["skill_ids"]) for job, tpl in CLASSES.items()}

ALLY_ROSTER_ORDER = ["berserker", "mage", "cleric", "cavalry", "sniper"]

ALLY_NAMES = {
    "berserker": "苍刃·凌羽",
    "mage": "星澜·青岚",
    "cleric": "素心·知夏",
    "cavalry": "破阵·玄策",
    "sniper": "逐风·流萤",
}


def compute_advantage(attacker, defender, ignore_armor_wall: bool = False):
    """Return counter/weapon-triangle modifiers for combat & UI forecasts."""
    def _has(u, sid: str) -> bool:
        fn = getattr(u, "has_skill", None)
        return True if fn is None else bool(fn(sid))

    hit_mod = 0
    dmg_mod = 0
    true_dmg = 0
    ignore_def_ratio = 0.0
    def_bonus = 0
    no_counter = False
    labels = []

    tri = TRIANGLE.get((attacker.weapon, defender.weapon), 0)
    if tri > 0:
        hit_mod += 30
        dmg_mod += 2
        labels.append("武器克制")
    elif tri < 0:
        hit_mod -= 15
        dmg_mod -= 1
        labels.append("武器被克")

    if attacker.job == "mage" and "armored" in defender.tags:
        hit_mod += 30
        labels.append("法克重甲")

    if attacker.job == "cavalry" and "cloth" in defender.tags and _has(attacker, "cavalry_hunt"):
        hit_mod += 30
        ignore_def_ratio = max(ignore_def_ratio, 0.5)
        no_counter = True
        labels.append("猎杀后排")

    if defender.job == "armored" and attacker.job == "cavalry" and not ignore_armor_wall and _has(defender, "armored_anti_cav"):
        def_bonus += 5
        labels.append("拒马重铠")
    if attacker.job == "armored" and defender.job == "cavalry" and _has(attacker, "armored_anti_cav"):
        hit_mod += 30
        labels.append("拒马克骑")

    if attacker.job == "sniper" and "mobile" in defender.tags and _has(attacker, "sniper_pin"):
        hit_mod += 30
        labels.append("贯甲坠击")

    if attacker.job == "assassin" and defender.job in ("mage", "cleric") and _has(attacker, "assassin_backstab"):
        hit_mod += 30
        labels.append("影刃背刺")

    if attacker.job == "berserker" and defender.def_stat > attacker.def_stat and _has(attacker, "berserker_armor_break"):
        true_dmg += math.floor((defender.def_stat - attacker.def_stat) * 0.5)
        labels.append("破甲碎骨")

    return {
        "hit_mod": hit_mod,
        "dmg_mod": dmg_mod,
        "true_dmg": true_dmg,
        "ignore_def_ratio": ignore_def_ratio,
        "def_bonus": def_bonus,
        "no_counter": no_counter,
        "labels": labels,
        "triangle": tri,
    }
