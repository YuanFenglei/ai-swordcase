"""Low-number RPG character templates, initial classes (<=15% growth mods), and 5-stage 8x4 tutorial campaign."""
from __future__ import annotations

import copy
from typing import Any

from engine import GROWTH_STATS, clamp, compute_total_growth

RPG_MAP_W = 8
RPG_MAP_H = 4
RPG_VALID_TERRAINS = {".", "~", "=", "M", "G", "#"}

# Starter classes: every positive growth_mod entry MUST be <= 15 (%).
# Negative values are allowed to sharpen class identity and prevent all-rounder homogenization.
TIER1_CAPS = {"hp": 45, "atk": 25, "spd": 25, "def": 20, "res": 20, "skl": 25, "lck": 25}
TIER3_CAPS = {"hp": 110, "atk": 60, "spd": 55, "def": 45, "res": 45, "skl": 55, "lck": 50}

INITIAL_CLASSES: dict[str, dict[str, Any]] = {
    # --- 5 Player Initial Classes (positive growth_mod <= 15%) ---
    "warrior": {
        "id": "warrior",
        "name": "见习剑士",
        "short": "剑",
        "weapon": "sword",
        "mov": 2,
        "pp": 1,
        "ult_cd": 3,
        "tags": ["melee"],
        "sprite": "ally_berserker",
        "instant_bonus": {"hp": 2, "atk": 1, "spd": 1, "def": 0, "res": 0, "skl": 0, "lck": 0},
        "growth_mod": {"hp": 5, "atk": 10, "spd": 10, "def": 5, "res": -5, "skl": 5, "lck": 0},
        "stat_caps": dict(TIER1_CAPS),
        "tier3_caps": dict(TIER3_CAPS),
    },
    "mage": {
        "id": "mage",
        "name": "见习法师",
        "short": "法",
        "weapon": "magic",
        "mov": 1,
        "pp": 1,
        "ult_cd": 3,
        "tags": ["cloth", "ranged"],
        "sprite": "ally_mage",
        "instant_bonus": {"hp": 0, "atk": 2, "spd": 0, "def": -1, "res": 2, "skl": 0, "lck": 0},
        "growth_mod": {"hp": -5, "atk": 15, "spd": 0, "def": -10, "res": 10, "skl": 5, "lck": 0},
        "stat_caps": dict(TIER1_CAPS),
        "tier3_caps": dict(TIER3_CAPS),
    },
    "archer": {
        "id": "archer",
        "name": "见习弓手",
        "short": "弓",
        "weapon": "bow",
        "mov": 1,
        "pp": 1,
        "ult_cd": 3,
        "tags": ["cloth", "ranged"],
        "sprite": "ally_sniper",
        "instant_bonus": {"hp": 0, "atk": 0, "spd": 1, "def": 0, "res": 0, "skl": 2, "lck": 0},
        "growth_mod": {"hp": -5, "atk": 5, "spd": 10, "def": -5, "res": 0, "skl": 15, "lck": 5},
        "stat_caps": dict(TIER1_CAPS),
        "tier3_caps": dict(TIER3_CAPS),
    },
    "cavalry": {
        "id": "cavalry",
        "name": "见习盾骑",
        "short": "骑",
        "weapon": "lance",
        "mov": 3,
        "pp": 2,
        "ult_cd": 2,
        "tags": ["mobile", "melee"],
        "sprite": "ally_cavalry",
        "instant_bonus": {"hp": 3, "atk": 0, "spd": 0, "def": 2, "res": -1, "skl": 0, "lck": 0},
        "growth_mod": {"hp": 10, "atk": 5, "spd": -5, "def": 15, "res": -10, "skl": 0, "lck": 0},
        "stat_caps": dict(TIER1_CAPS),
        "tier3_caps": dict(TIER3_CAPS),
    },
    "cleric": {
        "id": "cleric",
        "name": "见习牧师",
        "short": "牧",
        "weapon": "staff",
        "mov": 1,
        "pp": 1,
        "ult_cd": 4,
        "tags": ["cloth", "healer"],
        "sprite": "ally_cleric",
        "instant_bonus": {"hp": 0, "atk": 0, "spd": 0, "def": 0, "res": 2, "skl": 0, "lck": 2},
        "growth_mod": {"hp": 0, "atk": -10, "spd": 0, "def": -5, "res": 15, "skl": 5, "lck": 10},
        "stat_caps": dict(TIER1_CAPS),
        "tier3_caps": dict(TIER3_CAPS),
    },
}

PLAYER_INITIAL_CLASS_IDS = ("warrior", "mage", "archer", "cavalry", "cleric")

ENEMY_CLASSES: dict[str, dict[str, Any]] = {
    "armored": {
        "id": "armored",
        "name": "重甲步兵",
        "short": "甲",
        "weapon": "lance",
        "mov": 1,
        "pp": 2,
        "ult_cd": 3,
        "tags": ["armored", "melee"],
        "sprite": "enemy_armored",
        "hp": 26,
        "atk": 11,
        "spd": 3,
        "def": 10,
        "res": 1,
        "skl": 7,
        "lck": 4,
    },
    "berserker": {
        "id": "berserker",
        "name": "斧兵",
        "short": "斧",
        "weapon": "axe",
        "mov": 2,
        "pp": 1,
        "ult_cd": 3,
        "tags": ["melee"],
        "sprite": "enemy_berserker",
        "hp": 22,
        "atk": 12,
        "spd": 8,
        "def": 4,
        "res": 2,
        "skl": 7,
        "lck": 4,
    },
    "archer": {
        "id": "archer",
        "name": "弓兵",
        "short": "弓",
        "weapon": "bow",
        "mov": 1,
        "pp": 1,
        "ult_cd": 3,
        "tags": ["cloth", "ranged"],
        "sprite": "enemy_sniper",
        "hp": 18,
        "atk": 11,
        "spd": 8,
        "def": 3,
        "res": 3,
        "skl": 9,
        "lck": 4,
    },
    "mage": {
        "id": "mage",
        "name": "术士",
        "short": "法",
        "weapon": "magic",
        "mov": 1,
        "pp": 1,
        "ult_cd": 3,
        "tags": ["cloth", "ranged"],
        "sprite": "enemy_mage",
        "hp": 18,
        "atk": 11,
        "spd": 6,
        "def": 2,
        "res": 7,
        "skl": 8,
        "lck": 4,
    },
    "assassin": {
        "id": "assassin",
        "name": "斥候",
        "short": "刺",
        "weapon": "dagger",
        "mov": 2,
        "pp": 2,
        "ult_cd": 3,
        "tags": ["mobile", "cloth", "melee"],
        "sprite": "enemy_assassin",
        "hp": 20,
        "atk": 12,
        "spd": 12,
        "def": 3,
        "res": 3,
        "skl": 10,
        "lck": 5,
    },
    "boss_warlord": {
        "id": "boss_warlord",
        "name": "守关都尉",
        "short": "帅",
        "weapon": "axe",
        "mov": 1,
        "pp": 2,
        "ult_cd": 3,
        "tags": ["armored", "melee", "boss"],
        "sprite": "enemy_armored",
        "hp": 42,
        "atk": 17,
        "spd": 9,
        "def": 10,
        "res": 5,
        "skl": 12,
        "lck": 8,
    },
}

# 5 distinct protagonist/companion templates with sharp strengths and deliberate weak points.
CHARACTERS: dict[str, dict[str, Any]] = {
    "lingyu": {
        "id": "lingyu",
        "name": "苍刃·凌羽",
        "initial_class": "warrior",
        "default_stance": "hold_counter",
        "role": "主力战士（主角）",
        "archetype": "高攻高速暴击剑豪（魔抗与血量偏脆）",
        "sprite": "ally_berserker",
        "base_stats": {"hp": 26, "atk": 13, "spd": 11, "def": 6, "res": 3, "skl": 10, "lck": 6},
        "personal_growth": {"hp": 35, "atk": 60, "spd": 60, "def": 30, "res": 20, "skl": 55, "lck": 40},
    },
    "qinglan": {
        "id": "qinglan",
        "name": "星澜·青岚",
        "initial_class": "mage",
        "default_stance": "guard",
        "role": "主力法师",
        "archetype": "高伤破甲高魔抗法炮（物理身板极脆）",
        "sprite": "ally_mage",
        "base_stats": {"hp": 20, "atk": 11, "spd": 7, "def": 3, "res": 8, "skl": 10, "lck": 6},
        "personal_growth": {"hp": 30, "atk": 60, "spd": 35, "def": 15, "res": 60, "skl": 50, "lck": 35},
    },
    "liuying": {
        "id": "liuying",
        "name": "逐风·流萤",
        "initial_class": "archer",
        "default_stance": "guard",
        "role": "主力弓手",
        "archetype": "远程精准暴击游侠（双防偏低怕贴脸）",
        "sprite": "ally_sniper",
        "base_stats": {"hp": 22, "atk": 10, "spd": 9, "def": 4, "res": 4, "skl": 11, "lck": 8},
        "personal_growth": {"hp": 40, "atk": 45, "spd": 55, "def": 25, "res": 25, "skl": 65, "lck": 55},
    },
    "xuance": {
        "id": "xuance",
        "name": "破阵·玄策",
        "initial_class": "cavalry",
        "default_stance": "hold_counter",
        "role": "前排盾骑",
        "archetype": "高血厚甲抗线铁骑（魔抗与速度短板）",
        "sprite": "ally_cavalry",
        "base_stats": {"hp": 26, "atk": 11, "spd": 8, "def": 7, "res": 2, "skl": 8, "lck": 5},
        "personal_growth": {"hp": 65, "atk": 45, "spd": 35, "def": 55, "res": 15, "skl": 40, "lck": 30},
    },
    "zhixia": {
        "id": "zhixia",
        "name": "素心·知夏",
        "initial_class": "cleric",
        "default_stance": "guard",
        "role": "替补牧师（前五关非刚需）",
        "archetype": "高抗高运后勤圣愈（低攻低防非前排）",
        "sprite": "ally_cleric",
        "base_stats": {"hp": 22, "atk": 7, "spd": 8, "def": 5, "res": 9, "skl": 9, "lck": 10},
        "personal_growth": {"hp": 50, "atk": 25, "spd": 40, "def": 20, "res": 65, "skl": 40, "lck": 60},
    },
}

RPG_PARTY_ORDER = ("lingyu", "qinglan", "liuying", "xuance", "zhixia")


def _ally_spec(char_id: str, stance: str | None = None) -> dict[str, Any]:
    ch = CHARACTERS[char_id]
    cls = INITIAL_CLASSES[ch["initial_class"]]
    return {
        "char_id": char_id,
        "job": cls["id"],
        "char_def": ch,
        "class_def": cls,
        "stance": stance or ch["default_stance"],
    }


def _enemy_spec(
    job: str,
    x: int,
    y: int,
    *,
    name: str | None = None,
    hp: int | None = None,
    atk: int | None = None,
    spd: int | None = None,
    defense: int | None = None,
    res: int | None = None,
    skl: int | None = None,
    lck: int | None = None,
    exp_reward: int = 65,
    gold_drop: int = 0,
    item_drops: list[dict[str, Any]] | None = None,
    affixes: list[str] | None = None,
    is_boss: bool = False,
    stance: str = "aggressive",
) -> dict[str, Any]:
    tpl = ENEMY_CLASSES[job]
    spec: dict[str, Any] = {
        "job": job,
        "rpg_class": tpl,
        "x": x,
        "y": y,
        "hp": hp if hp is not None else tpl["hp"],
        "atk": atk if atk is not None else tpl["atk"],
        "spd": spd if spd is not None else tpl["spd"],
        "def": defense if defense is not None else tpl["def"],
        "res": res if res is not None else tpl["res"],
        "skl": skl if skl is not None else tpl["skl"],
        "lck": lck if lck is not None else tpl["lck"],
        "exp_reward": exp_reward,
        "gold_drop": gold_drop,
        "item_drops": copy.deepcopy(item_drops or []),
        "affixes": list(affixes or []),
        "is_boss": is_boss,
        "stance": stance,
    }
    if name:
        spec["name"] = name
    return spec


def project_character_panel(
    char_id: str,
    level: int,
    class_id: str | None = None,
    use_tier3_caps: bool = False,
) -> dict[str, int]:
    """Deterministically project a character's panel under accumulator fixed growth (init acc=50)."""
    ch = CHARACTERS[char_id]
    cls = INITIAL_CLASSES[class_id or ch["initial_class"]]
    rates = compute_total_growth(ch["personal_growth"], cls["growth_mod"])
    acc = {s: 50 for s in GROWTH_STATS}
    perm_growth = {s: 0 for s in GROWTH_STATS}
    for _ in range(max(0, level - 1)):
        for s in GROWTH_STATS:
            acc[s] += rates[s]
            delta = acc[s] // 100
            acc[s] %= 100
            perm_growth[s] += delta
    caps = cls.get("tier3_caps", TIER3_CAPS) if use_tier3_caps else cls["stat_caps"]
    panel: dict[str, int] = {}
    for s in GROWTH_STATS:
        perm = ch["base_stats"][s] + perm_growth[s]
        if s in caps:
            perm = min(caps[s], perm)
        floor = 1 if s in ("hp", "spd") else 0
        panel[s] = max(floor, perm + cls["instant_bonus"].get(s, 0))
    return panel


# Stage 5 Boss drop pool to unlock Stage 6 equipment & skill teaching.
R5_BOSS_DROPS: list[dict[str, Any]] = [
    {"id": "eq_refined_iron_sword", "name": "精铁重剑", "type": "equipment", "slot": "weapon", "stats": {"atk": 2}},
    {"id": "eq_ward_talisman", "name": "护心法符", "type": "equipment", "slot": "accessory", "stats": {"def": 2, "pp": 1}},
    {"id": "sk_basic_combat_scroll", "name": "初阶战技残卷", "type": "skill_book", "unlocks": "tier1_combat_skill"},
]


def _make_rpg_base_level(
    level_id: int,
    code: str,
    name: str,
    terrain_tag: str,
    benchmark_level: int,
    lesson_goal: str,
    terrain: list[str],
    rpg_allies: list[dict[str, Any]],
    default_starts: list[list[int]],
    recommended_starts: list[list[int]],
    recommended_stances: dict[str, str],
    enemies: list[dict[str, Any]],
    is_boss_stage: bool = False,
) -> dict[str, Any]:
    return {
        "id": level_id,
        "code": code,
        "name": name,
        "terrain_tag": terrain_tag,
        "benchmark_level": benchmark_level,
        "lesson_goal": lesson_goal,
        "is_boss_stage": is_boss_stage,
        "terrain": terrain,
        "rpg_allies": rpg_allies,
        "default_starts": default_starts,
        "recommended_starts": recommended_starts,
        "recommended_stances": recommended_stances,
        "enemies": enemies,
        # Pure base leveling & positioning tutorial (no skills / PP / ult / gear yet)
        "allow_pp": False,
        "allow_ult": False,
        "allow_alt_skills": False,
        "unlocked_skills": {},
        "allow_levelup": True,
        "growth_mode": "accumulator",
        "exp_curve": "softcap",
        "max_level": 60,
        "followup_spd_diff": 4,
        "use_threat_ai": True,
        "max_rounds": 15,
    }


RPG_TUTORIAL_LEVELS: list[dict[str, Any]] = [
    # R1: Physical vs Magic & Infinite Counterattack (2 core units: warrior + mage)
    _make_rpg_base_level(
        level_id=1,
        code="R1",
        name="R1 · 破甲与反击",
        terrain_tag="平原",
        benchmark_level=1,
        lesson_goal="物法分流：战士顶前阵地反击斧兵，法师破重甲低魔抗；关键重甲队长掉落启动金币。",
        terrain=[
            "........",
            "........",
            "........",
            "........",
        ],
        rpg_allies=[_ally_spec("lingyu"), _ally_spec("qinglan")],
        default_starts=[[1, 1], [2, 2]],
        recommended_starts=[[2, 2], [2, 1]],
        recommended_stances={"lingyu": "hold_counter", "qinglan": "guard"},
        enemies=[
            _enemy_spec("armored", 4, 1, name="重甲队长", hp=24, atk=9, spd=3, defense=11, res=1, exp_reward=80, gold_drop=120),
            _enemy_spec("berserker", 4, 2, name="山贼斧兵甲", hp=21, atk=10, spd=7, defense=4, res=2, exp_reward=65),
            _enemy_spec("berserker", 5, 2, name="山贼斧兵乙", hp=21, atk=10, spd=7, defense=4, res=2, exp_reward=65),
        ],
    ),
    # R2: Bow Range 2-3, Melee Blind Spot & Guard Stance (add archer liuying)
    _make_rpg_base_level(
        level_id=2,
        code="R2",
        name="R2 · 射程与护卫",
        terrain_tag="平原",
        benchmark_level=2,
        lesson_goal="弓手加入！体验 2~3 格远程点杀与近战盲区，用【阵地反击】+【紧随护卫】保护后排。",
        terrain=[
            "........",
            "...#....",
            "........",
            "........",
        ],
        rpg_allies=[_ally_spec("lingyu"), _ally_spec("qinglan"), _ally_spec("liuying")],
        default_starts=[[1, 0], [2, 0], [2, 2]],
        recommended_starts=[[2, 2], [1, 2], [0, 3]],
        recommended_stances={"lingyu": "hold_counter", "qinglan": "guard", "liuying": "guard"},
        enemies=[
            _enemy_spec("armored", 4, 2, name="铁盾兵", hp=25, atk=10, spd=4, defense=10, res=2, exp_reward=75),
            _enemy_spec("berserker", 4, 3, name="斧卫", hp=22, atk=11, spd=7, defense=4, res=2, exp_reward=70),
            _enemy_spec("archer", 6, 3, name="神弓队长", hp=19, atk=11, spd=8, defense=3, res=3, exp_reward=80, gold_drop=180),
            _enemy_spec("mage", 6, 2, name="火术士", hp=18, atk=11, spd=6, defense=2, res=5, exp_reward=75),
        ],
    ),
    # R3: Speed Follow-up & River/Swamp Terrain (add frontline cavalry xuance)
    _make_rpg_base_level(
        level_id=3,
        code="R3",
        name="R3 · 追击与泥沼",
        terrain_tag="沼泽",
        benchmark_level=3,
        lesson_goal="盾骑入队！沼泽令 Spd-4 改变追击权，合理分配前排吃反击与主力斩杀。",
        terrain=[
            "........",
            "...MM...",
            "...~~...",
            "........",
        ],
        rpg_allies=[_ally_spec("lingyu"), _ally_spec("qinglan"), _ally_spec("liuying"), _ally_spec("xuance")],
        default_starts=[[1, 1], [2, 1], [1, 2], [2, 0]],
        recommended_starts=[[2, 3], [1, 3], [2, 0], [2, 2]],
        recommended_stances={"lingyu": "hold_counter", "qinglan": "guard", "liuying": "aggressive", "xuance": "aggressive"},
        enemies=[
            _enemy_spec("berserker", 5, 0, name="泥沼先锋", hp=26, atk=12, spd=8, defense=4, res=2, exp_reward=85, gold_drop=240),
            _enemy_spec("armored", 5, 3, name="渡口盾兵", hp=27, atk=11, spd=4, defense=11, res=1, exp_reward=95),
            _enemy_spec("assassin", 6, 1, name="沼影斥候", hp=20, atk=12, spd=11, defense=3, res=3, exp_reward=90),
            _enemy_spec("archer", 5, 0, name="岸边弓手", hp=19, atk=11, spd=8, defense=3, res=3, exp_reward=85) if False else
            _enemy_spec("archer", 6, 0, name="岸边弓手", hp=19, atk=11, spd=8, defense=3, res=3, exp_reward=90),
            _enemy_spec("mage", 6, 3, name="寒溪术士", hp=19, atk=10, spd=6, defense=3, res=5, exp_reward=95),
        ],
    ),
    # R4: Grassland Avoid & Castle Wall LOS
    _make_rpg_base_level(
        level_id=4,
        code="R4",
        name="R4 · 草原与城墙",
        terrain_tag="草原/城墙",
        benchmark_level=4,
        lesson_goal="草原提供 +30% 回避、城墙阻挡直线弹道；战前调整站位与方针确保稳胜零减员。",
        terrain=[
            "...GG...",
            "...#....",
            "...#....",
            "...GG...",
        ],
        rpg_allies=[_ally_spec("lingyu"), _ally_spec("qinglan"), _ally_spec("liuying"), _ally_spec("xuance")],
        default_starts=[[1, 0], [2, 1], [1, 3], [0, 2]],
        recommended_starts=[[2, 3], [1, 3], [2, 0], [1, 0]],
        recommended_stances={"lingyu": "hold_counter", "qinglan": "guard", "liuying": "aggressive", "xuance": "aggressive"},
        enemies=[
            _enemy_spec("assassin", 5, 0, name="风原斥候甲", hp=23, atk=13, spd=12, defense=3, res=3, exp_reward=95),
            _enemy_spec("armored", 5, 3, name="城门统领", hp=30, atk=12, spd=4, defense=12, res=1, exp_reward=100, gold_drop=300),
            _enemy_spec("berserker", 6, 0, name="关隘斧兵", hp=26, atk=13, spd=8, defense=4, res=2, exp_reward=95),
            _enemy_spec("archer", 7, 1, name="守墙弓兵", hp=21, atk=12, spd=8, defense=3, res=3, exp_reward=95),
            _enemy_spec("mage", 7, 3, name="守墙术士", hp=21, atk=12, spd=7, defense=3, res=5, exp_reward=95),
        ],
    ),
    # R5: Combined Boss Stage (terrain mix + Boss with equipment/skill drops for Stage 6)
    _make_rpg_base_level(
        level_id=5,
        code="R5",
        name="R5 · 断隘总考（Boss）",
        terrain_tag="综合/Boss",
        benchmark_level=6,
        lesson_goal="融合前四关全部要素的综合 Boss 战！击破守关都尉掉落金币、初阶装备与战技残卷（衔接第 6 关）。",
        terrain=[
            "...GG...",
            "...#....",
            "...MM...",
            "...==...",
        ],
        rpg_allies=[
            _ally_spec("lingyu"),
            _ally_spec("qinglan"),
            _ally_spec("liuying"),
            _ally_spec("xuance"),
            _ally_spec("zhixia"),
        ],
        default_starts=[[1, 0], [2, 0], [0, 3], [1, 3], [2, 2]],
        recommended_starts=[[2, 0], [1, 3], [2, 3], [1, 0], [0, 1]],
        recommended_stances={
            "lingyu": "hold_counter",
            "qinglan": "guard",
            "liuying": "aggressive",
            "xuance": "aggressive",
            "zhixia": "guard",
        },
        enemies=[
            _enemy_spec("berserker", 5, 0, name="亲卫斧兵", hp=28, atk=13, spd=9, defense=4, res=2, exp_reward=100),
            _enemy_spec("armored", 5, 3, name="亲卫重甲", hp=32, atk=12, spd=4, defense=12, res=2, exp_reward=100, gold_drop=200),
            _enemy_spec("archer", 6, 3, name="护卫长弓", hp=22, atk=12, spd=9, defense=3, res=3, exp_reward=100),
            _enemy_spec("mage", 6, 0, name="随军术士", hp=22, atk=13, spd=7, defense=3, res=6, exp_reward=100),
            _enemy_spec(
                "boss_warlord",
                7,
                2,
                name="守关都尉（Boss）",
                hp=42,
                atk=16,
                spd=9,
                defense=9,
                res=4,
                skl=11,
                lck=7,
                exp_reward=145,
                gold_drop=500,
                item_drops=R5_BOSS_DROPS,
                is_boss=True,
                stance="hold_counter",
            ),
        ],
        is_boss_stage=True,
    ),
]


def validate_rpg_level(level: dict[str, Any]) -> bool:
    """Validate 8x4 RPG level layout, spawn zones, class growth-mod cap (<=15%), and drops."""
    rows = level.get("terrain", [])
    if len(rows) != RPG_MAP_H or any(len(r) != RPG_MAP_W for r in rows):
        raise ValueError(f"RPG Level {level.get('code')} must be {RPG_MAP_W}x{RPG_MAP_H}")
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch not in RPG_VALID_TERRAINS:
                raise ValueError(f"Invalid terrain '{ch}' at ({x},{y})")

    for cid in PLAYER_INITIAL_CLASS_IDS:
        gmod = INITIAL_CLASSES[cid]["growth_mod"]
        for stat, val in gmod.items():
            if val > 15:
                raise ValueError(f"Initial class {cid} growth_mod[{stat}]={val}% exceeds 15% cap")

    allies = level.get("rpg_allies", [])
    if not allies:
        raise ValueError("rpg_allies must not be empty")
    expected_starts = len(allies)
    for a in allies:
        if a["char_id"] not in CHARACTERS:
            raise ValueError(f"Unknown char_id: {a['char_id']}")
        if a["job"] not in INITIAL_CLASSES:
            raise ValueError(f"Unknown initial class: {a['job']}")

    for key in ("default_starts", "recommended_starts"):
        starts = level.get(key, [])
        if len(starts) != expected_starts:
            raise ValueError(f"{level.get('code')} {key} length {len(starts)} != {expected_starts}")
        seen_p: set[tuple[int, int]] = set()
        for sx, sy in starts:
            if not (0 <= sx < 3 and 0 <= sy < RPG_MAP_H):
                raise ValueError(f"{level.get('code')} {key} ({sx},{sy}) outside 3x4 player deploy zone")
            if rows[sy][sx] == "#":
                raise ValueError(f"{level.get('code')} {key} ({sx},{sy}) is on a wall")
            if (sx, sy) in seen_p:
                raise ValueError(f"{level.get('code')} {key} duplicate ({sx},{sy})")
            seen_p.add((sx, sy))

    seen_e: set[tuple[int, int]] = set()
    enemies = level.get("enemies", [])
    if not enemies:
        raise ValueError(f"{level.get('code')} must have at least 1 enemy")
    for e in enemies:
        ex, ey = e["x"], e["y"]
        if not (3 <= ex < RPG_MAP_W and 0 <= ey < RPG_MAP_H):
            raise ValueError(f"{level.get('code')} enemy ({ex},{ey}) outside enemy spawn zone x>=3")
        if rows[ey][ex] == "#":
            raise ValueError(f"{level.get('code')} enemy ({ex},{ey}) is on a wall")
        if e["job"] not in ENEMY_CLASSES:
            raise ValueError(f"Unknown enemy class: {e['job']}")
        if (ex, ey) in seen_e:
            raise ValueError(f"{level.get('code')} duplicate enemy at ({ex},{ey})")
        seen_e.add((ex, ey))
    return True
