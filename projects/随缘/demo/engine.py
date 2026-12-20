"""Headless deterministic state-machine + FE hit/crit battle engine for 《随缘》 Demo."""
from __future__ import annotations

import copy
from dataclasses import dataclass, field
import heapq
import math
import random

from data_classes import ALLY_NAMES, ALLY_ROSTER_ORDER, CLASSES, WEAPONS, compute_advantage
from data_levels import MAP_H, MAP_W

TERRAIN = {
    ".": {"name": "平原", "cost": 1, "spd_mod": 0, "avoid": 0, "def_mod": 0, "passable": True, "blocks_los": False, "breaks_charge": False, "desc": "标准地形，无额外修正"},
    "~": {"name": "河流", "cost": 2, "spd_mod": 0, "avoid": 0, "def_mod": -1, "passable": True, "blocks_los": False, "breaks_charge": True, "desc": "耗2移动(保底1格)，断骑兵冲锋，Def-1"},
    "=": {"name": "冰面/木桥", "cost": 1, "spd_mod": 0, "avoid": 0, "def_mod": 0, "passable": True, "blocks_los": False, "breaks_charge": False, "desc": "无损通行并保留骑兵冲锋动能"},
    "M": {"name": "沼泽", "cost": 2, "spd_mod": -4, "avoid": 0, "def_mod": 0, "passable": True, "blocks_los": False, "breaks_charge": True, "desc": "耗2移动(保底1格)，踏入者 Spd-4"},
    "G": {"name": "草原", "cost": 1, "spd_mod": 0, "avoid": 30, "def_mod": 0, "passable": True, "blocks_los": False, "breaks_charge": False, "desc": "回避+30%（刺客额外+15%且闪避反击）"},
    "#": {"name": "城墙", "cost": 99, "spd_mod": 0, "avoid": 0, "def_mod": 0, "passable": False, "blocks_los": True, "breaks_charge": True, "desc": "不可通行，阻挡直线弹道；撞墙眩晕+3真伤"},
}

EXP_PER_LEVEL = 100
MAX_LEVEL = 10
GROWTH_STATS = ("hp", "atk", "spd", "def", "res", "skl", "lck")


def exp_multiplier(unit_level: int, benchmark_level: int) -> float:
    """Spec 4.1 EXP soft-cap & catch-up multiplier anchored at chapter benchmark level L."""
    delta = unit_level - benchmark_level
    if delta <= -7:
        return 2.50
    if delta == -6:
        return 2.00
    if delta == -5:
        return 1.60
    if -4 <= delta <= 2:
        return 1.00
    if delta == 3:
        return 0.55
    if delta == 4:
        return 0.20
    return 0.05


def compute_total_growth(
    personal: dict[str, int],
    class_mod: dict[str, int],
    external: dict[str, int] | None = None,
) -> dict[str, int]:
    """Spec 3.3 clamped total growth rate in [0, 100] per stat."""
    ext = external or {}
    return {
        s: clamp(0, 100, int(personal.get(s, 0)) + int(class_mod.get(s, 0)) + int(ext.get(s, 0)))
        for s in GROWTH_STATS
    }


def dist(a: tuple[int, int], b: tuple[int, int]) -> int:
    return abs(a[0] - b[0]) + abs(a[1] - b[1])


def clamp(lo: int, hi: int, val: int) -> int:
    return max(lo, min(hi, val))


@dataclass
class Unit:
    uid: str
    name: str
    job: str
    team: str
    x: int
    y: int
    max_hp: int
    hp: int
    atk: int
    spd: int
    def_stat: int
    res: int
    mov: int
    skl: int
    lck: int
    weapon: str
    tags: list[str]
    sprite_key: str
    ult_name: str
    ult_max_cd: int
    ult_cd: int
    pp: int
    max_pp: int
    alt_skill_enabled: bool = False
    statuses: dict = field(default_factory=dict)
    level: int = 1
    exp: int = 0
    stat_growths: dict[str, int] = field(default_factory=dict)
    enabled_skills: set[str] | None = None
    pp_enabled: bool = True
    ult_enabled: bool = True
    char_id: str | None = None
    short_label: str | None = None
    layered_stats: bool = False
    base_stats: dict[str, int] = field(default_factory=dict)
    perm_growths: dict[str, int] = field(default_factory=dict)
    perm_boosters: dict[str, int] = field(default_factory=dict)
    class_bonuses: dict[str, int] = field(default_factory=dict)
    stat_caps: dict[str, int] = field(default_factory=dict)
    external_bonuses: dict[str, int] = field(default_factory=dict)
    personal_growth: dict[str, int] = field(default_factory=dict)
    class_growth_mod: dict[str, int] = field(default_factory=dict)
    growth_acc: dict[str, int] = field(default_factory=dict)
    stance: str = "aggressive"
    affixes: set[str] = field(default_factory=set)
    exp_reward: int | None = None
    gold_drop: int = 0
    item_drops: list[dict] = field(default_factory=list)
    is_boss: bool = False

    def has_skill(self, skill_id: str) -> bool:
        return True if self.enabled_skills is None else (skill_id in self.enabled_skills)

    def recompute_stats(self, preserve_full_hp: bool = False) -> None:
        """Recompute final panel from isolated layers: min(cap, base + perm) + class + external."""
        if not self.layered_stats:
            return
        old_max_hp = self.max_hp
        computed: dict[str, int] = {}
        for s in GROWTH_STATS:
            perm = self.base_stats.get(s, 0) + self.perm_growths.get(s, 0) + self.perm_boosters.get(s, 0)
            if s in self.stat_caps:
                perm = min(self.stat_caps[s], perm)
            floor = 1 if s in ("hp", "spd") else 0
            computed[s] = max(floor, perm + self.class_bonuses.get(s, 0) + self.external_bonuses.get(s, 0))
        self.max_hp = computed["hp"]
        self.atk = computed["atk"]
        self.spd = computed["spd"]
        self.def_stat = computed["def"]
        self.res = computed["res"]
        self.skl = computed["skl"]
        self.lck = computed["lck"]
        if preserve_full_hp:
            self.hp = self.max_hp
        elif self.alive:
            if self.max_hp > old_max_hp:
                self.hp += self.max_hp - old_max_hp
            self.hp = min(self.hp, self.max_hp)
        else:
            self.hp = 0

    def change_class(
        self,
        new_job: str,
        class_bonuses: dict[str, int],
        stat_caps: dict[str, int],
        class_growth_mod: dict[str, int],
        mov: int | None = None,
        weapon: str | None = None,
        tags: list[str] | None = None,
        short_label: str | None = None,
    ) -> None:
        """Swap class instant bonuses, caps, and growth modifiers without mutating permanent layers."""
        self.job = new_job
        self.class_bonuses = dict(class_bonuses)
        self.stat_caps = dict(stat_caps)
        self.class_growth_mod = dict(class_growth_mod)
        if mov is not None:
            self.mov = int(mov)
        if weapon is not None:
            self.weapon = weapon
        if tags is not None:
            self.tags = list(tags)
        if short_label is not None:
            self.short_label = short_label
        if self.layered_stats:
            self.recompute_stats()

    @property
    def pos(self) -> tuple[int, int]:
        return (self.x, self.y)

    @property
    def alive(self) -> bool:
        return self.hp > 0

    @property
    def range_bounds(self) -> tuple[int, int]:
        return WEAPONS[self.weapon]["range"]

    @property
    def short(self) -> str:
        if self.short_label:
            return self.short_label
        return CLASSES[self.job]["short"] if self.job in CLASSES else self.job[:1]


def make_unit(
    uid: str,
    job: str,
    team: str,
    x: int,
    y: int,
    name: str | None = None,
    hp_override: int | None = None,
    atk_override: int | None = None,
    growth_bonus: dict | None = None,
    alt_skill_enabled: bool = False,
    unit_state: dict | None = None,
    spd_override: int | None = None,
    def_override: int | None = None,
    res_override: int | None = None,
    enabled_skills: set[str] | None = None,
    pp_enabled: bool = True,
    ult_enabled: bool = True,
    rpg_char: dict | None = None,
    rpg_class: dict | None = None,
    stance: str = "aggressive",
    affixes: set[str] | list[str] | None = None,
    exp_reward: int | None = None,
    gold_drop: int = 0,
    item_drops: list[dict] | None = None,
    is_boss: bool = False,
    weapon_override: str | None = None,
    mov_override: int | None = None,
    skl_override: int | None = None,
    lck_override: int | None = None,
) -> Unit:
    if rpg_char is not None and rpg_class is not None:
        state = unit_state or {}
        base_stats = dict(rpg_char["base_stats"])
        perm_growths = dict(state.get("perm_growths", state.get("growths", {})))
        perm_boosters = dict(state.get("perm_boosters", {}))
        class_bonuses = dict(rpg_class.get("instant_bonus", {}))
        stat_caps = dict(rpg_class.get("stat_caps", {}))
        personal_growth = dict(rpg_char.get("personal_growth", {}))
        class_growth_mod = dict(rpg_class.get("growth_mod", {}))
        growth_acc = {
            s: int(state.get("growth_acc", {}).get(s, 50))
            for s in GROWTH_STATS
        }
        weapon = weapon_override or rpg_class.get("weapon", "sword")
        mov = int(mov_override if mov_override is not None else rpg_class.get("mov", 2))
        pp = int(rpg_class.get("pp", 1)) if pp_enabled else 0
        u = Unit(
            uid=uid,
            char_id=rpg_char.get("id"),
            name=name or rpg_char.get("name", rpg_class.get("name", job)),
            job=job,
            short_label=rpg_class.get("short"),
            team=team,
            x=x,
            y=y,
            max_hp=1,
            hp=1,
            atk=0,
            spd=1,
            def_stat=0,
            res=0,
            mov=mov,
            skl=0,
            lck=0,
            weapon=weapon,
            tags=list(rpg_class.get("tags", [])),
            sprite_key=rpg_char.get("sprite", rpg_class.get("sprite", "ally_berserker")),
            ult_name=rpg_class.get("ult_name", ""),
            ult_max_cd=int(rpg_class.get("ult_cd", 3)),
            ult_cd=int(rpg_class.get("ult_cd", 3)),
            pp=pp,
            max_pp=pp,
            alt_skill_enabled=alt_skill_enabled,
            level=int(state.get("level", 1)),
            exp=int(state.get("exp", 0)),
            stat_growths=dict(perm_growths),
            enabled_skills=(set(enabled_skills) if enabled_skills is not None else None),
            pp_enabled=pp_enabled,
            ult_enabled=ult_enabled,
            layered_stats=True,
            base_stats=base_stats,
            perm_growths=perm_growths,
            perm_boosters=perm_boosters,
            class_bonuses=class_bonuses,
            stat_caps=stat_caps,
            personal_growth=personal_growth,
            class_growth_mod=class_growth_mod,
            growth_acc=growth_acc,
            stance=stance or rpg_char.get("default_stance", "aggressive"),
            affixes=set(affixes or ()),
            exp_reward=exp_reward,
            gold_drop=int(gold_drop),
            item_drops=[copy.deepcopy(d) for d in (item_drops or [])],
            is_boss=is_boss,
        )
        u.recompute_stats(preserve_full_hp=True)
        return u

    tpl = rpg_class if rpg_class is not None else CLASSES[job]
    gb = growth_bonus or {}
    growths = dict((unit_state or {}).get("growths", {})) if team == "player" else {}
    hp = (hp_override if hp_override is not None else tpl["hp"]) + (
        gb.get("hp", 0) + growths.get("hp", 0) if team == "player" else 0
    )
    atk = (atk_override if atk_override is not None else tpl["atk"]) + (
        gb.get("atk", 0) + growths.get("atk", 0) if team == "player" else 0
    )
    spd = (spd_override if spd_override is not None else tpl["spd"]) + (growths.get("spd", 0) if team == "player" else 0)
    def_stat = (def_override if def_override is not None else tpl["def"]) + (growths.get("def", 0) if team == "player" else 0)
    res = (res_override if res_override is not None else tpl["res"]) + (growths.get("res", 0) if team == "player" else 0)
    skl = (skl_override if skl_override is not None else tpl["skl"]) + (growths.get("skl", 0) if team == "player" else 0)
    lck = (lck_override if lck_override is not None else tpl["lck"]) + (growths.get("lck", 0) if team == "player" else 0)
    weapon = weapon_override or (
        tpl.get("weapon_ally", tpl.get("weapon", "sword")) if team == "player" else tpl.get("weapon_enemy", tpl.get("weapon", "axe"))
    )
    sprite_key = (
        tpl.get("sprite_ally", tpl.get("sprite", "ally_berserker"))
        if team == "player"
        else tpl.get("sprite_enemy", tpl.get("sprite", "enemy_berserker"))
    )
    pp = int(tpl.get("pp", 1)) if pp_enabled else 0
    return Unit(
        uid=uid,
        name=name or (ALLY_NAMES.get(job, tpl["name"]) if team == "player" else f"敌·{tpl['name']}"),
        job=job,
        short_label=tpl.get("short"),
        team=team,
        x=x,
        y=y,
        max_hp=hp,
        hp=hp,
        atk=atk,
        spd=spd,
        def_stat=def_stat,
        res=res,
        mov=int(mov_override if mov_override is not None else tpl["mov"]),
        skl=skl,
        lck=lck,
        weapon=weapon,
        tags=list(tpl.get("tags", [])),
        sprite_key=sprite_key,
        ult_name=tpl.get("ult_name", ""),
        ult_max_cd=int(tpl.get("ult_cd", 3)),
        ult_cd=int(tpl.get("ult_cd", 3)),
        pp=pp,
        max_pp=pp,
        alt_skill_enabled=alt_skill_enabled,
        level=int((unit_state or {}).get("level", 1)) if team == "player" else 1,
        exp=int((unit_state or {}).get("exp", 0)) if team == "player" else 0,
        stat_growths=growths,
        enabled_skills=(set(enabled_skills) if enabled_skills is not None else None),
        pp_enabled=pp_enabled,
        ult_enabled=ult_enabled,
        stance=stance,
        affixes=set(affixes or ()),
        exp_reward=exp_reward,
        gold_drop=int(gold_drop),
        item_drops=[copy.deepcopy(d) for d in (item_drops or [])],
        is_boss=is_boss,
    )


class Battle:
    """Deterministic state-machine + FE Hit/Crit combat engine."""

    def __init__(
        self,
        level: dict,
        placements: list[list[int]] | None = None,
        growth_bonus: dict | None = None,
        alt_skills: dict[str, bool] | None = None,
        seed: int = 2026,
        unit_progress: dict[str, dict] | None = None,
        stances: dict[str, str] | None = None,
        followup_spd_diff: int | None = None,
    ):
        self.level = copy.deepcopy(level)
        self.grid: list[list[str]] = [list(row) for row in self.level["terrain"]]
        self.map_h: int = len(self.grid)
        self.map_w: int = len(self.grid[0]) if self.grid else MAP_W
        self.frozen_timers: dict[tuple[int, int], int] = {}
        self.seed = seed
        self.rng = random.Random(seed)
        self.level_rng = random.Random(seed ^ 0x5A5A)
        self.round = 1
        self.max_rounds = int(self.level.get("max_rounds", 15))
        self.result: str | None = None  # "victory" | "defeat" | None
        self.events: list[dict] = []
        self.log: list[str] = []
        self.acted_this_round: set[str] = set()
        self._pending_exp: dict[str, int] = {}
        self._action_exp_awarded: set[str] = set()

        self.growth_mode: str = str(self.level.get("growth_mode", "random"))
        self.exp_curve: str = str(self.level.get("exp_curve", "flat"))
        self.benchmark_level: int = int(self.level.get("benchmark_level", self.level.get("id", 1)))
        self.max_level: int = int(self.level.get("max_level", MAX_LEVEL))
        self.followup_spd_diff: int = int(
            followup_spd_diff if followup_spd_diff is not None else self.level.get("followup_spd_diff", 4)
        )
        self.use_threat_ai: bool = bool(self.level.get("use_threat_ai", False) or stances is not None)
        self.gold_earned: int = 0
        self.drops_earned: list[dict] = []
        self.exp_earned_by_unit: dict[str, int] = {}

        self.ally_roster: list[str] = list(self.level.get("ally_roster", ALLY_ROSTER_ORDER))
        self.allow_pp: bool = bool(self.level.get("allow_pp", True))
        self.allow_ult: bool = bool(self.level.get("allow_ult", True))
        self.allow_alt_skills: bool = bool(self.level.get("allow_alt_skills", True))
        self.allow_levelup: bool = bool(self.level.get("allow_levelup", True))
        unlocked_map = self.level.get("unlocked_skills")

        def _skills_for(job: str) -> set[str] | None:
            if unlocked_map is None:
                return None
            return set(unlocked_map.get(job, ()))

        starts = placements if placements is not None else self.level["default_starts"]
        alt_map = alt_skills or {}
        prog_map = unit_progress or {}
        stance_map = stances or self.level.get("recommended_stances") or {}
        self.units: list[Unit] = []
        rpg_allies = self.level.get("rpg_allies")
        if rpg_allies is not None:
            self.ally_roster = [a["job"] for a in rpg_allies]
            for idx, ally_spec in enumerate(rpg_allies):
                sx, sy = starts[idx]
                cid = ally_spec.get("char_id")
                job = ally_spec["job"]
                u_state = prog_map.get(cid) if (cid and cid in prog_map) else prog_map.get(job)
                u_stance = (
                    stance_map.get(cid)
                    or stance_map.get(job)
                    or ally_spec.get("stance")
                    or ally_spec.get("char_def", {}).get("default_stance", "aggressive")
                )
                self.units.append(
                    make_unit(
                        uid=f"p{idx}",
                        job=job,
                        team="player",
                        x=sx,
                        y=sy,
                        alt_skill_enabled=(bool(alt_map.get(cid or job, False)) if self.allow_alt_skills else False),
                        unit_state=(u_state if self.allow_levelup else None),
                        enabled_skills=_skills_for(job),
                        pp_enabled=self.allow_pp,
                        ult_enabled=self.allow_ult,
                        rpg_char=ally_spec.get("char_def"),
                        rpg_class=ally_spec.get("class_def"),
                        stance=u_stance,
                    )
                )
        else:
            for idx, job in enumerate(self.ally_roster):
                sx, sy = starts[idx]
                self.units.append(
                    make_unit(
                        uid=f"p{idx}",
                        job=job,
                        team="player",
                        x=sx,
                        y=sy,
                        growth_bonus=(growth_bonus if self.allow_levelup else None),
                        alt_skill_enabled=(bool(alt_map.get(job, False)) if self.allow_alt_skills else False),
                        unit_state=(prog_map.get(job) if self.allow_levelup else None),
                        enabled_skills=_skills_for(job),
                        pp_enabled=self.allow_pp,
                        ult_enabled=self.allow_ult,
                        stance=stance_map.get(job, "aggressive"),
                    )
                )
        for idx, e in enumerate(self.level["enemies"]):
            e_job = e["job"]
            e_cls = e.get("rpg_class")
            e_tpl_name = e_cls["name"] if e_cls is not None else CLASSES[e_job]["name"]
            self.units.append(
                make_unit(
                    uid=f"e{idx}",
                    job=e_job,
                    team="enemy",
                    x=e["x"],
                    y=e["y"],
                    name=e.get("name") or f"敌·{e_tpl_name}{idx + 1}",
                    hp_override=e.get("hp"),
                    atk_override=e.get("atk"),
                    spd_override=e.get("spd"),
                    def_override=e.get("def"),
                    res_override=e.get("res"),
                    skl_override=e.get("skl"),
                    lck_override=e.get("lck"),
                    weapon_override=e.get("weapon"),
                    mov_override=e.get("mov"),
                    enabled_skills=_skills_for(e_job),
                    pp_enabled=self.allow_pp,
                    ult_enabled=self.allow_ult,
                    rpg_class=e_cls,
                    stance=e.get("stance", "aggressive"),
                    affixes=e.get("affixes"),
                    exp_reward=e.get("exp_reward"),
                    gold_drop=int(e.get("gold_drop", 0)),
                    item_drops=e.get("item_drops"),
                    is_boss=bool(e.get("is_boss", False)),
                )
            )

    def tile(self, x: int, y: int) -> str:
        if 0 <= x < self.map_w and 0 <= y < self.map_h:
            return self.grid[y][x]
        return "#"

    def set_tile(self, x: int, y: int, code: str) -> None:
        if 0 <= x < self.map_w and 0 <= y < self.map_h:
            self.grid[y][x] = code

    def unit(self, uid: str) -> Unit:
        return next(u for u in self.units if u.uid == uid)

    def at(self, x: int, y: int) -> Unit | None:
        for u in self.units:
            if u.alive and u.x == x and u.y == y:
                return u
        return None

    def living(self, team: str | None = None) -> list[Unit]:
        return [u for u in self.units if u.alive and (team is None or u.team == team)]

    def eff_spd(self, u: Unit) -> int:
        terr = TERRAIN[self.tile(u.x, u.y)]
        debuff = 3 if u.statuses.get("spd_debuff", 0) > 0 else 0
        return max(1, u.spd + terr["spd_mod"] - debuff)

    def turn_order(self) -> list[Unit]:
        return sorted(
            self.living(),
            key=lambda u: (-self.eff_spd(u), 0 if u.team == "player" else 1, u.y, u.x),
        )

    def next_actor(self) -> Unit | None:
        for u in self.turn_order():
            if u.uid not in self.acted_this_round:
                return u
        return None

    def zoc_cells(self, team: str) -> set[tuple[int, int]]:
        cells: set[tuple[int, int]] = set()
        for u in self.living(team):
            if u.job == "armored" and u.has_skill("armored_zoc"):
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = u.x + dx, u.y + dy
                    if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#":
                        cells.add((nx, ny))
        return cells

    def has_los(self, ax: int, ay: int, bx: int, by: int, ignore_wall: bool = False) -> bool:
        if ignore_wall:
            return True
        steps = max(abs(bx - ax), abs(by - ay)) * 4
        if steps == 0:
            return True
        for i in range(1, steps):
            t = i / steps
            cx = round(ax + (bx - ax) * t)
            cy = round(ay + (by - ay) * t)
            if (cx, cy) != (ax, ay) and (cx, cy) != (bx, by):
                if self.tile(cx, cy) == "#":
                    return False
        return True

    def in_attack_range(self, attacker: Unit, ax: int, ay: int, target: Unit) -> bool:
        d = dist((ax, ay), target.pos)
        lo, hi = attacker.range_bounds
        if not (lo <= d <= hi):
            return False
        ignore_wall = attacker.job == "sniper" and attacker.has_skill("sniper_arc")
        return self.has_los(ax, ay, target.x, target.y, ignore_wall=ignore_wall)

    def _adjacent_allies_count(self, u: Unit) -> int:
        cnt = 0
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            other = self.at(u.x + dx, u.y + dy)
            if other and other.team == u.team and other.uid != u.uid:
                cnt += 1
        return cnt

    def forecast(self, attacker: Unit, defender: Unit, is_counter: bool = False, dmg_scale: float = 1.0, sure_hit: bool = False) -> dict:
        adv = compute_advantage(
            attacker,
            defender,
            ignore_armor_wall=(attacker.job == "cavalry" and attacker.alt_skill_enabled),
        )
        wpn = WEAPONS[attacker.weapon]
        dmg_type = wpn["dmg_type"]

        eff_atk = attacker.atk + adv["dmg_mod"]
        eff_atk += attacker.statuses.get("charge_bonus", 0)
        if attacker.job == "berserker" and attacker.has_skill("berserker_bloodlust") and attacker.hp <= attacker.max_hp // 2:
            eff_atk += 3
        if attacker.statuses.get("blessed", 0) > 0:
            eff_atk += 2
        if attacker.job == "assassin" and attacker.has_skill("assassin_backstab") and self._adjacent_allies_count(defender) == 0:
            eff_atk += 3

        if dmg_type == "mag":
            raw_def = defender.res
            if defender.statuses.get("armor_break", 0) > 0:
                raw_def = max(0, raw_def - 2)
        else:
            raw_def = defender.def_stat + TERRAIN[self.tile(defender.x, defender.y)]["def_mod"]
            if defender.statuses.get("unmoved_def"):
                raw_def += 2
            if defender.statuses.get("armor_break", 0) > 0:
                raw_def -= 2
            raw_def += adv["def_bonus"]
            raw_def = max(0, raw_def)

        eff_def = math.floor(raw_def * (1.0 - adv["ignore_def_ratio"]))
        base_dmg = max(1, eff_atk - eff_def)
        if dmg_scale != 1.0:
            base_dmg = max(1, round(base_dmg * dmg_scale))
        base_dmg += adv["true_dmg"]

        if dmg_type == "phys" and defender.statuses.get("phys_immune", 0) > 0:
            base_dmg = 0

        # Cleric protective aura halves extra counter bonus damage if adjacent to cleric
        has_aura = any(
            ally.job == "cleric"
            and ally.has_skill("cleric_aura")
            and ally.uid != defender.uid
            and dist(ally.pos, defender.pos) == 1
            for ally in self.living(defender.team)
        )
        if has_aura and adv["dmg_mod"] > 0:
            base_dmg = max(1 if base_dmg > 0 else 0, base_dmg - 1)

        terr_avoid = TERRAIN[self.tile(defender.x, defender.y)]["avoid"]
        if defender.job == "assassin" and defender.has_skill("assassin_grass") and self.tile(defender.x, defender.y) == "G":
            terr_avoid += 15
        if attacker.job == "berserker" and attacker.alt_skill_enabled:
            terr_avoid = 0

        hit_bonus = 20 if attacker.statuses.get("blessed", 0) > 0 else 0
        if attacker.job == "sniper" and attacker.alt_skill_enabled and self.tile(defender.x, defender.y) == "G":
            hit_bonus += 20

        eff_sure_hit = sure_hit or ("hawkeye" in attacker.affixes)
        hit = 100 if eff_sure_hit else clamp(5, 100, wpn["hit"] + attacker.skl // 2 + adv["hit_mod"] + hit_bonus - terr_avoid)
        crit_bonus = 20 if (attacker.job == "sniper" and attacker.alt_skill_enabled and self.tile(defender.x, defender.y) == "G") else 0
        crit = clamp(0, 100, wpn["crit"] + attacker.skl // 2 + crit_bonus - defender.lck)

        spd_diff = self.eff_spd(attacker) - self.eff_spd(defender)
        forced_double = (
            attacker.job == "berserker"
            and attacker.has_skill("berserker_bloodlust")
            and attacker.hp <= attacker.max_hp // 2
        )
        strikes = 2 if (spd_diff >= self.followup_spd_diff or forced_double) else 1

        d_lo, d_hi = defender.range_bounds
        d_dist = dist(attacker.pos, defender.pos)
        can_counter = (
            not is_counter
            and not adv["no_counter"]
            and defender.job != "cleric"
            and defender.statuses.get("stun", 0) == 0
            and d_lo <= d_dist <= d_hi
            and self.has_los(
                defender.x,
                defender.y,
                attacker.x,
                attacker.y,
                ignore_wall=(defender.job == "sniper" and defender.has_skill("sniper_arc")),
            )
        )

        return {
            "damage": base_dmg,
            "hit": hit,
            "crit": crit,
            "strikes": strikes,
            "counter": can_counter,
            "labels": adv["labels"],
            "terrain_avoid": terr_avoid,
            "dmg_type": dmg_type,
        }

    def _move_cost(self, u: Unit, x: int, y: int) -> int:
        code = self.tile(x, y)
        if code == "#":
            return 99
        if u.job == "assassin" and u.has_skill("assassin_shadowstep") and code == "M":
            return 1
        return TERRAIN[code]["cost"]

    def reachable_paths(self, u: Unit) -> dict[tuple[int, int], list[tuple[int, int]]]:
        """Deterministic Dijkstra/A* move map respecting allies passable, enemies impassable, min-1-step, and ZOC."""
        if u.statuses.get("immobilized", 0) > 0 or u.statuses.get("stun", 0) > 0:
            return {u.pos: [u.pos]}

        budget = u.mov
        enemy_team = "enemy" if u.team == "player" else "player"
        enemy_zoc = set() if (u.job == "assassin" and u.has_skill("assassin_shadowstep")) else self.zoc_cells(enemy_team)
        start = u.pos

        # Priority: (cost, steps, turn_penalty, y, x)
        pq: list[tuple[int, int, int, int, int, tuple[int, int], list[tuple[int, int]], tuple[int, int] | None, bool]] = [
            (0, 0, 0, start[1], start[0], start, [start], None, False)
        ]
        best: dict[tuple[int, int], tuple[int, int, int]] = {start: (0, 0, 0)}
        paths: dict[tuple[int, int], list[tuple[int, int]]] = {start: [start]}

        while pq:
            cost, steps, turns, _, _, pos, path, prev_dir, locked = heapq.heappop(pq)
            if locked:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = pos[0] + dx, pos[1] + dy
                if not (0 <= nx < self.map_w and 0 <= ny < self.map_h):
                    continue
                if self.tile(nx, ny) == "#":
                    continue
                occupant = self.at(nx, ny)
                if occupant and occupant.team != u.team:
                    continue

                step_cost = self._move_cost(u, nx, ny)
                # Min 1-step guarantee from start
                if steps == 0 and step_cost > budget:
                    new_cost = budget
                else:
                    new_cost = cost + step_cost
                if new_cost > budget:
                    continue

                # Check ZOC stop or sidestepping inside ZOC
                in_zoc = (nx, ny) in enemy_zoc
                new_turns = turns + (1 if prev_dir and prev_dir != (dx, dy) else 0)
                key = (new_cost, steps + 1, new_turns)
                if (nx, ny) not in best or key < best[(nx, ny)]:
                    best[(nx, ny)] = key
                    new_path = path + [(nx, ny)]
                    if occupant is None:
                        paths[(nx, ny)] = new_path
                    heapq.heappush(pq, (new_cost, steps + 1, new_turns, ny, nx, (nx, ny), new_path, (dx, dy), in_zoc))
        return paths

    def _leap_targets(self, u: Unit) -> list[tuple[int, int]]:
        """Berserker【暗影跃击】: leap 2 tiles straight/diagonal across river/wall/ZOC to empty land."""
        if u.job != "berserker" or not u.has_skill("berserker_leap"):
            return []
        res = []
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            nx, ny = u.x + dx, u.y + dy
            if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                res.append((nx, ny))
        return res

    def _sidestep_targets(self, u: Unit) -> list[tuple[int, int]]:
        """Cavalry【侧翼迂回】: diagonal 2-tile flank around frontal ZOC/enemy."""
        if u.job != "cavalry" or not u.has_skill("cavalry_flank"):
            return []
        res = []
        step_x = 1 if u.team == "player" else -1
        for dy in (-1, 1):
            nx, ny = u.x + step_x * 2, u.y + dy
            if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                res.append((nx, ny))
        return res

    def _estimate_tile_threat(
        self,
        u: Unit,
        pos: tuple[int, int],
        foes: list[Unit],
        foe_paths: dict[str, dict[tuple[int, int], list[tuple[int, int]]]],
        ignore_uid: str | None = None,
    ) -> tuple[float, int, bool]:
        """Estimate expected incoming damage, threat count, and lethality on tile pos from living foes."""
        ox, oy = u.x, u.y
        u.x, u.y = pos
        total_exp_dmg = 0.0
        threat_count = 0
        try:
            for foe in foes:
                if not foe.alive or foe.uid == ignore_uid:
                    continue
                f_lo, f_hi = foe.range_bounds
                if dist(foe.pos, pos) > foe.mov + f_hi:
                    continue
                f_paths = foe_paths.get(foe.uid, {foe.pos: [foe.pos]})
                best_fpos = None
                for fpos in f_paths:
                    if fpos == pos:
                        continue
                    if f_lo <= dist(fpos, pos) <= f_hi and self.in_attack_range(foe, fpos[0], fpos[1], u):
                        best_fpos = fpos
                        break
                if best_fpos is None:
                    continue
                fox, foy = foe.x, foe.y
                foe.x, foe.y = best_fpos
                try:
                    fc = self.forecast(foe, u)
                    exp_dmg = fc["damage"] * fc["strikes"] * (fc["hit"] / 100.0)
                    total_exp_dmg += exp_dmg
                    threat_count += 1
                finally:
                    foe.x, foe.y = fox, foy
        finally:
            u.x, u.y = ox, oy
        return total_exp_dmg, threat_count, total_exp_dmg >= u.hp * 0.95

    def _guard_anchor(self, u: Unit) -> Unit | None:
        allies = [a for a in self.living(u.team) if a.uid != u.uid]
        if not allies:
            return None
        is_squishy = ("cloth" in u.tags) or ("ranged" in u.tags)
        if is_squishy:
            frontline = [a for a in allies if "cloth" not in a.tags and "ranged" not in a.tags]
            pool = frontline if frontline else allies
            return max(pool, key=lambda a: (a.def_stat + a.hp, -dist(u.pos, a.pos)))
        backline = [a for a in allies if "cloth" in a.tags or "ranged" in a.tags]
        pool = backline if backline else allies
        return min(pool, key=lambda a: (dist(u.pos, a.pos), a.hp))

    def _bfs_tile_distances(self, goal: tuple[int, int]) -> dict[tuple[int, int], int]:
        """Compute terrain-only shortest walkable distances from goal (respects '#' walls)."""
        from collections import deque

        dists: dict[tuple[int, int], int] = {goal: 0}
        q: deque[tuple[int, int]] = deque([goal])
        while q:
            cx, cy = q.popleft()
            cd = dists[(cx, cy)]
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#":
                    if (nx, ny) not in dists:
                        dists[(nx, ny)] = cd + 1
                        q.append((nx, ny))
        return dists

    def _choose_target_and_move_threat(self, u: Unit) -> tuple[list[tuple[int, int]], Unit | None, str]:
        """Threat-aware deterministic targeting supporting hold_counter / aggressive / guard stances."""
        enemy_team = "enemy" if u.team == "player" else "player"
        foes = self.living(enemy_team)
        if not foes:
            return [u.pos], None, "idle"

        taunters = [f for f in foes if f.statuses.get("taunt", 0) > 0 and dist(u.pos, f.pos) <= 2]
        candidates = taunters if taunters else foes
        paths = self.reachable_paths(u)
        extra_moves: dict[tuple[int, int], list[tuple[int, int]]] = {}
        if u.job == "berserker" and u.statuses.get("immobilized", 0) == 0:
            for pos in self._leap_targets(u):
                if pos not in paths:
                    extra_moves[pos] = [u.pos, pos]
        if u.job == "cavalry" and u.statuses.get("immobilized", 0) == 0:
            for pos in self._sidestep_targets(u):
                if pos not in paths:
                    extra_moves[pos] = [u.pos, pos]
        all_positions = {**paths, **extra_moves}

        foe_paths = {f.uid: self.reachable_paths(f) for f in foes}
        threat_cache: dict[tuple[tuple[int, int], str | None], tuple[float, int, bool]] = {}

        def get_threat(pos: tuple[int, int], ignore_uid: str | None = None) -> tuple[float, int, bool]:
            key = (pos, ignore_uid)
            if key not in threat_cache:
                threat_cache[key] = self._estimate_tile_threat(u, pos, foes, foe_paths, ignore_uid=ignore_uid)
            return threat_cache[key]

        stance = u.stance or "aggressive"
        is_squishy = ("cloth" in u.tags) or ("ranged" in u.tags)
        anchor = self._guard_anchor(u) if stance == "guard" else None

        strike_options = []
        for pos, path in all_positions.items():
            for foe in candidates:
                if not self.in_attack_range(u, pos[0], pos[1], foe):
                    continue
                ox, oy = u.x, u.y
                u.x, u.y = pos
                try:
                    fc = self.forecast(u, foe)
                    exp_dmg = fc["damage"] * fc["strikes"] * (fc["hit"] / 100.0)
                    kill = (fc["damage"] * fc["strikes"] >= foe.hp) and fc["hit"] >= 65
                    counter_dmg = 0.0
                    if not kill and fc["counter"]:
                        rfc = self.forecast(foe, u, is_counter=True)
                        counter_dmg = rfc["damage"] * (rfc["hit"] / 100.0)
                finally:
                    u.x, u.y = ox, oy

                next_dmg, t_cnt, _ = get_threat(pos, ignore_uid=(foe.uid if kill else None))
                is_lethal = (counter_dmg + next_dmg) >= u.hp * 0.95
                class_bonus = 0.0
                if u.job == "mage" and "armored" in foe.tags:
                    class_bonus += 50.0
                if u.job == "cavalry" and u.has_skill("cavalry_hunt") and "cloth" in foe.tags:
                    class_bonus += 45.0
                if u.job == "assassin" and u.has_skill("assassin_backstab") and foe.job in ("mage", "cleric"):
                    class_bonus += 55.0
                if u.job == "sniper" and u.has_skill("sniper_pin") and "mobile" in foe.tags:
                    class_bonus += 40.0

                move_cost = (len(path) - 1) * 2.0
                melee_pen = 0.0
                if "ranged" in u.tags and any(dist(pos, f.pos) == 1 for f in foes if f.uid != (foe.uid if kill else None) and "melee" in f.tags):
                    melee_pen = 45.0

                if stance == "hold_counter":
                    kill_bonus = 220.0 if kill else 0.0
                    score = kill_bonus + class_bonus + exp_dmg * 3.5 - counter_dmg * 1.4 - next_dmg * 1.8 - move_cost - melee_pen
                    if is_lethal and not kill:
                        score -= 220.0
                    elif is_lethal:
                        score -= 90.0
                    if t_cnt <= 1 and not is_lethal:
                        score += 24.0
                    elif t_cnt >= 2:
                        score -= 30.0 * (t_cnt - 1)
                elif stance == "guard":
                    kill_bonus = 230.0 if kill else 0.0
                    score = kill_bonus + class_bonus + exp_dmg * 3.5 - counter_dmg * 1.6 - next_dmg * 2.3 - move_cost - melee_pen
                    if is_lethal:
                        score -= 260.0 if not kill else 120.0
                    if anchor is not None:
                        da = dist(pos, anchor.pos)
                        score += 22.0 if da <= 2 else -14.0 * (da - 2)
                        if dist(foe.pos, anchor.pos) <= 2:
                            score += 32.0
                else:  # "aggressive"
                    kill_bonus = 260.0 if kill else 0.0
                    score = kill_bonus + class_bonus + exp_dmg * 4.5 - counter_dmg * 0.8 - next_dmg * 0.85 - move_cost * 0.75 - melee_pen
                    if is_lethal and not kill:
                        score -= 180.0 if is_squishy else 110.0
                    elif is_lethal:
                        score -= 70.0 if is_squishy else 25.0

                same_col = 0 if pos[0] == foe.x else 1
                tie = (-score, same_col, foe.y, -self.eff_spd(foe), pos[1], pos[0])
                strike_options.append((tie, path, foe))

        if strike_options:
            strike_options.sort(key=lambda item: item[0])
            _, chosen_path, chosen_foe = strike_options[0]
            return chosen_path, chosen_foe, "attack"

        # Step 3: Pursuit / positioning without causing stalemates (wall-aware BFS distances)
        foes_sorted = sorted(
            candidates,
            key=lambda f: (dist(u.pos, f.pos), 0 if f.x == u.x else 1, f.y, -self.eff_spd(f), f.x),
        )
        pursuit_target = foes_sorted[0]
        t_dists = self._bfs_tile_distances(pursuit_target.pos)
        cur_d = t_dists.get(u.pos, dist(u.pos, pursuit_target.pos))
        best_pos = u.pos
        best_key: tuple | None = None
        # Check if any non-lethal advancing tile exists with <=1 threat
        has_safe_advance = any(
            t_dists.get(p, dist(p, pursuit_target.pos)) < cur_d
            and not get_threat(p)[2]
            and get_threat(p)[1] <= 1
            for p in paths
        )
        all_foes_ranged = all(f.range_bounds[1] >= 2 for f in foes)

        for pos, path in paths.items():
            d = t_dists.get(pos, dist(pos, pursuit_target.pos))
            t_dmg, t_cnt, is_lethal = get_threat(pos)
            if stance == "hold_counter":
                if has_safe_advance:
                    risk_tier = 2 if is_lethal else (1 if t_cnt >= 2 else 0)
                elif all_foes_ranged and not is_lethal:
                    # Don't freeze indefinitely waiting for ranged foes to walk into melee range
                    risk_tier = 0
                else:
                    risk_tier = 2 if is_lethal else (1 if t_cnt >= 2 and d >= cur_d else 0)
                key = (risk_tier, d, t_cnt, round(t_dmg, 1), len(path), pos[1], pos[0])
            elif stance == "guard":
                if anchor is None:
                    # Solo survivor: advance cautiously without soft-locking
                    risk_tier = 1 if (is_squishy and is_lethal and not all_foes_ranged) else 0
                    key = (risk_tier, d, round(t_dmg, 1), len(path), pos[1], pos[0])
                else:
                    risk_tier = 2 if is_lethal else (1 if (is_squishy and t_cnt >= 1 and d < cur_d and not all_foes_ranged) else 0)
                    da = dist(pos, anchor.pos)
                    anchor_pen = 0 if da <= 2 else da - 2
                    d_adj = max(d, cur_d) if (is_squishy and t_cnt >= 1 and not all_foes_ranged and anchor.alive) else d
                    key = (risk_tier, anchor_pen, d_adj, round(t_dmg, 1), len(path), pos[1], pos[0])
            else:  # "aggressive"
                risk_tier = 1 if (is_squishy and is_lethal) else 0
                key = (risk_tier, d, round(t_dmg * 0.5, 1), len(path), pos[1], pos[0])
            if best_key is None or key < best_key:
                best_key = key
                best_pos = pos
        return paths[best_pos], None, "wait"

    def _choose_target_and_move(self, u: Unit) -> tuple[list[tuple[int, int]], Unit | None, str]:
        """4-step deterministic targeting + move selection."""
        if self.use_threat_ai:
            return self._choose_target_and_move_threat(u)
        enemy_team = "enemy" if u.team == "player" else "player"
        foes = self.living(enemy_team)
        if not foes:
            return [u.pos], None, "idle"

        # Step 1: Taunt filter (Steel Fortress within 2 tiles)
        taunters = [f for f in foes if f.statuses.get("taunt", 0) > 0 and dist(u.pos, f.pos) <= 2]
        candidates = taunters if taunters else foes

        paths = self.reachable_paths(u)
        # Add skill-assisted positions for berserker/cavalry if needed
        extra_moves: dict[tuple[int, int], list[tuple[int, int]]] = {}
        if u.job == "berserker" and u.statuses.get("immobilized", 0) == 0:
            for pos in self._leap_targets(u):
                if pos not in paths:
                    extra_moves[pos] = [u.pos, pos]
        if u.job == "cavalry" and u.statuses.get("immobilized", 0) == 0:
            for pos in self._sidestep_targets(u):
                if pos not in paths:
                    extra_moves[pos] = [u.pos, pos]

        all_positions = {**paths, **extra_moves}

        # Cleric healing priority first if an injured ally needs heal
        if u.job == "cleric" and u.has_skill("cleric_heal"):
            injured = [a for a in self.living(u.team) if a.hp < a.max_hp]
            if injured:
                # Check if any ally <= 40% HP can be pulled via 信仰牵引
                if u.has_skill("cleric_pull"):
                    critical = [a for a in injured if a.hp <= a.max_hp * 0.4 and dist(u.pos, a.pos) <= 3 and dist(u.pos, a.pos) > 1]
                    if critical:
                        target_ally = min(critical, key=lambda a: (a.hp, a.y, a.x))
                        return [u.pos], target_ally, "pull_heal"
                # Otherwise move to heal most injured ally within 1-2 range
                best_heal = None
                for pos, path in paths.items():
                    for ally in injured:
                        if dist(pos, ally.pos) <= 2:
                            score = (ally.max_hp - ally.hp) * 10 - len(path)
                            key = (-score, ally.hp, ally.y, ally.x, len(path), pos[1], pos[0])
                            if best_heal is None or key < best_heal[0]:
                                best_heal = (key, path, ally)
                if best_heal:
                    return best_heal[1], best_heal[2], "heal"

        # Step 2: Reachable strike pool
        strike_options = []
        for pos, path in all_positions.items():
            for foe in candidates:
                if self.in_attack_range(u, pos[0], pos[1], foe):
                    fc = self.forecast(u, foe)
                    exp_dmg = fc["damage"] * fc["strikes"]
                    kill_bonus = 200 if exp_dmg >= foe.hp else 0
                    class_bonus = 0
                    if u.job == "cavalry" and u.has_skill("cavalry_hunt") and "cloth" in foe.tags:
                        class_bonus += 45
                    if u.job == "mage" and "armored" in foe.tags:
                        class_bonus += 50
                    if u.job == "assassin" and u.has_skill("assassin_backstab") and foe.job in ("mage", "cleric"):
                        class_bonus += 55
                    if u.job == "sniper" and u.has_skill("sniper_pin") and "mobile" in foe.tags:
                        class_bonus += 40
                    # Ranged prefers staying out of enemy melee threat and minimal movement
                    threat_penalty = 0
                    if "ranged" in u.tags:
                        if any(dist(pos, e.pos) == 1 for e in foes if "melee" in e.tags):
                            threat_penalty += 35
                    score = kill_bonus + class_bonus + exp_dmg * 3 - threat_penalty - (len(path) - 1) * 2
                    same_col = 0 if pos[0] == foe.x else 1
                    tie = (-score, same_col, foe.y, -self.eff_spd(foe), pos[1], pos[0])
                    strike_options.append((tie, path, foe))

        if strike_options:
            strike_options.sort(key=lambda item: item[0])
            _, chosen_path, chosen_foe = strike_options[0]
            return chosen_path, chosen_foe, "attack"

        # Step 3: Pursuit pool (advance as close as possible toward best target)
        foes_sorted = sorted(
            candidates,
            key=lambda f: (dist(u.pos, f.pos), 0 if f.x == u.x else 1, f.y, -self.eff_spd(f), f.x),
        )
        pursuit_target = foes_sorted[0]
        # Prefer positions in paths that minimize distance to pursuit_target (and stay outside blind spot if sniper)
        best_pos = u.pos
        best_key = (dist(u.pos, pursuit_target.pos), 0, u.pos[1], u.pos[0])
        for pos, path in paths.items():
            d = dist(pos, pursuit_target.pos)
            key = (d, len(path), pos[1], pos[0])
            if key < best_key:
                best_key = key
                best_pos = pos
        return paths[best_pos], None, "wait"

    def _emit(self, kind: str, **data) -> None:
        ev = {"kind": kind, **data}
        self.events.append(ev)

    def _add_log(self, text: str) -> None:
        self.log.append(text)
        if len(self.log) > 60:
            self.log = self.log[-60:]

    def _queue_exp(self, u: Unit, amount: int) -> None:
        if not self.allow_levelup:
            return
        if u.team != "player" or not u.alive or u.level >= self.max_level or amount <= 0:
            return
        self._pending_exp[u.uid] = self._pending_exp.get(u.uid, 0) + amount

    def _collect_enemy_drops(self, enemy: Unit) -> None:
        if enemy.team != "enemy" or enemy.alive or enemy.statuses.get("_drops_collected"):
            return
        enemy.statuses["_drops_collected"] = True
        if enemy.gold_drop > 0:
            self.gold_earned += enemy.gold_drop
            self._emit("drop", uid=enemy.uid, drop_type="gold", amount=enemy.gold_drop)
            self._add_log(f"击破 {enemy.name}，获得金币 +{enemy.gold_drop}！")
        for item in enemy.item_drops:
            item_copy = copy.deepcopy(item)
            self.drops_earned.append(item_copy)
            self._emit("drop", uid=enemy.uid, drop_type=item_copy.get("type", "item"), item=item_copy)
            self._add_log(f"击破 {enemy.name}，掉落【{item_copy.get('name', '战利品')}】！")

    def _award_exp(self, u: Unit, raw_amount: int) -> None:
        if not self.allow_levelup:
            return
        if not u.alive or u.team != "player" or u.level >= self.max_level or raw_amount <= 0:
            return
        if self.exp_curve == "softcap":
            mult = exp_multiplier(u.level, self.benchmark_level)
            amount = max(1, round(raw_amount * mult))
        else:
            stage_lv = int(self.level.get("id", 1))
            amount = max(10, raw_amount // 2) if u.level > stage_lv + 1 else raw_amount
        exp_key = u.char_id or u.job
        self.exp_earned_by_unit[exp_key] = self.exp_earned_by_unit.get(exp_key, 0) + amount
        u.exp += amount
        self._emit("exp_gain", uid=u.uid, amount=amount, exp=u.exp, level=u.level)
        labels = {"hp": "HP", "atk": "攻", "spd": "速", "def": "防", "res": "抗", "skl": "技", "lck": "运"}
        if self.growth_mode == "accumulator" and (u.personal_growth or u.class_growth_mod):
            rates = compute_total_growth(u.personal_growth, u.class_growth_mod)
        elif u.job in CLASSES:
            rates = CLASSES[u.job]["growth"]
        else:
            rates = compute_total_growth(u.personal_growth, u.class_growth_mod)
        while u.exp >= EXP_PER_LEVEL and u.level < self.max_level:
            u.exp -= EXP_PER_LEVEL
            old_lv = u.level
            u.level += 1
            before = {
                "hp": u.max_hp,
                "atk": u.atk,
                "spd": u.spd,
                "def": u.def_stat,
                "res": u.res,
                "skl": u.skl,
                "lck": u.lck,
            }
            gains: dict[str, int] = {}
            for key in GROWTH_STATS:
                rate = int(rates.get(key, 0))
                if self.growth_mode == "accumulator":
                    clamped_rate = clamp(0, 100, rate)
                    acc = u.growth_acc.get(key, 50) + clamped_rate
                    delta = acc // 100
                    u.growth_acc[key] = acc % 100
                else:
                    delta = rate // 100 + int(self.level_rng.randrange(100) < (rate % 100))
                if delta > 0:
                    gains[key] = delta
                    u.stat_growths[key] = u.stat_growths.get(key, 0) + delta
                    if u.layered_stats:
                        u.perm_growths[key] = u.perm_growths.get(key, 0) + delta
                    else:
                        if key == "hp":
                            u.max_hp += delta
                            if u.alive:
                                u.hp += delta
                        elif key == "atk":
                            u.atk += delta
                        elif key == "spd":
                            u.spd += delta
                        elif key == "def":
                            u.def_stat += delta
                        elif key == "res":
                            u.res += delta
                        elif key == "skl":
                            u.skl += delta
                        elif key == "lck":
                            u.lck += delta
            if u.layered_stats:
                u.recompute_stats()
            self._emit(
                "level_up",
                uid=u.uid,
                old_level=old_lv,
                level=u.level,
                before=before,
                gains=gains,
                hp=u.hp,
                exp=u.exp,
            )
            summary = "、".join(f"{labels[k]}+{v}" for k, v in gains.items()) if gains else "无属性成长"
            self._add_log(f"{u.name} 升至 Lv.{u.level}！（{summary}）")
        if u.level >= self.max_level:
            u.exp = 0

    def _flush_exp(self) -> None:
        if not self._pending_exp:
            self._action_exp_awarded.clear()
            return
        pending = dict(self._pending_exp)
        self._pending_exp.clear()
        self._action_exp_awarded.clear()
        for uid in sorted(pending.keys()):
            u = self.unit(uid)
            if u.alive:
                self._award_exp(u, pending[uid])

    def _execute_move(self, u: Unit, path: list[tuple[int, int]]) -> bool:
        """Execute Pre-Move -> On-Step -> move placement. Returns True if sidestep ZOC triggered."""
        if len(path) <= 1:
            if u.job == "armored" and u.has_skill("armored_brace"):
                u.statuses["unmoved_def"] = True
            u.statuses["moved_tiles"] = 0
            u.statuses["charge_bonus"] = 0
            return False

        u.statuses["unmoved_def"] = False
        enemy_team = "enemy" if u.team == "player" else "player"
        enemy_zoc = set() if (u.job == "assassin" and u.has_skill("assassin_shadowstep")) else self.zoc_cells(enemy_team)

        actual_path = [u.pos]
        charge = 0
        zoc_stopped = False

        for step_pos in path[1:]:
            nx, ny = step_pos
            actual_path.append((nx, ny))
            code = self.tile(nx, ny)
            if TERRAIN[code]["breaks_charge"]:
                charge = 0
            else:
                charge = min(3, charge + 1)
            if (nx, ny) in enemy_zoc and len(path) > 2:
                # ZOC interception: stop immediately and clear charge
                zoc_stopped = True
                charge = 0
                break

        u.x, u.y = actual_path[-1]
        u.statuses["moved_tiles"] = len(actual_path) - 1
        u.statuses["charge_bonus"] = charge if (u.job == "cavalry" and u.has_skill("cavalry_charge")) else 0
        self._emit("move", uid=u.uid, path=actual_path, zoc_stopped=zoc_stopped)
        if zoc_stopped:
            self._add_log(f"{u.name} 踏入重甲 ZOC 拦截区被迫停步！")
            self._emit("callout", x=u.x, y=u.y, text="ZOC拦截!", color="gold")
        return zoc_stopped

    def _freeze_river_along_line(self, caster: Unit, target_pos: tuple[int, int]) -> None:
        if not caster.has_skill("mage_freeze"):
            return
        ax, ay = caster.pos
        bx, by = target_pos
        steps = max(1, max(abs(bx - ax), abs(by - ay)) * 3)
        frozen_any = False
        for i in range(1, steps + 1):
            t = i / steps
            cx = round(ax + (bx - ax) * t)
            cy = round(ay + (by - ay) * t)
            if self.tile(cx, cy) == "~":
                self.set_tile(cx, cy, "=")
                self.frozen_timers[(cx, cy)] = 2
                self._emit("terrain_change", x=cx, y=cy, code="=")
                frozen_any = True
        if frozen_any:
            self._add_log(f"{caster.name}【冻土成冰】将河流冻结为冰面！")

    def _apply_damage(self, target: Unit, dmg: int) -> int:
        actual = min(target.hp, max(0, dmg))
        target.hp -= actual
        return actual

    def _push_unit(self, target: Unit, dx: int, dy: int, pusher: Unit) -> None:
        if target.job == "armored" and target.has_skill("armored_anti_cav"):
            # Negative precedence: 拒马重铠 immune to knockback
            self._emit("callout", x=target.x, y=target.y, text="免疫击退", color="gold")
            return
        nx, ny = target.x + dx, target.y + dy
        hit_wall = not (0 <= nx < self.map_w and 0 <= ny < self.map_h) or self.tile(nx, ny) == "#"
        if hit_wall:
            dmg = self._apply_damage(target, 3)
            target.statuses["stun"] = 1
            self._emit("stun", uid=target.uid, damage=dmg, hp=target.hp)
            self._add_log(f"{pusher.name}【盾牌冲撞】将 {target.name} 撞墙！眩晕1回合 + {dmg}真伤")
            if not target.alive:
                self._emit("ko", uid=target.uid)
                self._collect_enemy_drops(target)
        elif self.at(nx, ny) is None:
            ox, oy = target.pos
            target.x, target.y = nx, ny
            self._emit("knockback", uid=target.uid, from_pos=(ox, oy), to_pos=(nx, ny))
            self._add_log(f"{pusher.name}【盾牌冲撞】击退 {target.name} 1格")

    def _trigger_pre_attack_reactions(self, attacker: Unit, defender: Unit) -> tuple[Unit, bool]:
        """Handle PP reactions before a strike lands. Returns (actual_defender, strike_cancelled)."""
        # 1. Sniper【急促后撤步】when melee attacks at range 1
        if defender.job == "sniper" and defender.pp_enabled and defender.has_skill("sniper_retreat") and defender.pp > 0 and dist(attacker.pos, defender.pos) == 1:
            dx = 1 if defender.x > attacker.x else (-1 if defender.x < attacker.x else (-1 if defender.team == "player" else 1))
            nx, ny = defender.x + dx, defender.y
            if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                defender.pp -= 1
                ox, oy = defender.pos
                defender.x, defender.y = nx, ny
                self._emit("reaction", uid=defender.uid, name="急促后撤步", from_pos=(ox, oy), to_pos=(nx, ny))
                self._add_log(f"{defender.name} 触发【急促后撤步】后撤脱离，规避近战打击！")
                return defender, True

        # 2. Mage【移形换位】when melee attacks at range 1
        if defender.job == "mage" and defender.pp_enabled and defender.has_skill("mage_swap") and defender.pp > 0 and dist(attacker.pos, defender.pos) == 1:
            adj_allies = [
                a for a in self.living(defender.team)
                if a.uid != defender.uid and dist(a.pos, defender.pos) == 1
            ]
            if adj_allies:
                adj_allies.sort(key=lambda a: (0 if "melee" in a.tags else 1, -a.hp, a.y))
                guard = adj_allies[0]
                defender.pp -= 1
                mx, my = defender.pos
                gx, gy = guard.pos
                defender.x, defender.y = gx, gy
                guard.x, guard.y = mx, my
                self._emit("swap", uid_a=defender.uid, uid_b=guard.uid, pos_a=(gx, gy), pos_b=(mx, my))
                self._add_log(f"{defender.name} 触发【移形换位】与 {guard.name} 互换站位！")
                return guard, False

        return defender, False

    def _resolve_single_strike(self, attacker: Unit, defender: Unit, is_counter: bool = False, dmg_scale: float = 1.0, sure_hit: bool = False, strike_tag: str = "normal") -> bool:
        """Resolve one strike with Hit/Crit RNG + Mana Shield + Grass Dodge Counter. Returns True if hit."""
        if is_counter and strike_tag == "normal":
            strike_tag = "counter"
        tag_prefix = "[反击] " if strike_tag == "counter" else ("[追击] " if strike_tag == "followup" else "")
        fc = self.forecast(attacker, defender, is_counter=is_counter, dmg_scale=dmg_scale, sure_hit=sure_hit)
        roll_hit = self.rng.randint(1, 100)
        if roll_hit > fc["hit"]:
            self._emit("dodge", uid=defender.uid, attacker=attacker.uid, hit_chance=fc["hit"], strike_tag=strike_tag)
            self._add_log(f"{tag_prefix}{attacker.name} 攻击 {defender.name} 未命中！(命中率 {fc['hit']}%)")
            if attacker.team == "player" and not is_counter:
                miss_key = f"miss:{attacker.uid}"
                if miss_key not in self._action_exp_awarded:
                    self._action_exp_awarded.add(miss_key)
                    self._queue_exp(attacker, 12)
            # Assassin【草影身法】counter on dodge in Grassland
            if defender.job == "assassin" and defender.pp_enabled and defender.has_skill("assassin_grass") and self.tile(defender.x, defender.y) == "G" and defender.pp > 0 and dist(attacker.pos, defender.pos) == 1:
                defender.pp -= 1
                self._add_log(f"{defender.name} 触发【草影身法】闪避反击！")
                self._resolve_single_strike(defender, attacker, is_counter=True, dmg_scale=0.7)
            return False

        roll_crit = self.rng.randint(1, 100)
        is_crit = roll_crit <= fc["crit"]
        dmg = fc["damage"] * (3 if is_crit else 1)

        # Mage【法力护盾】: first physical damage reduced by Res
        if fc["dmg_type"] == "phys" and defender.job == "mage" and defender.has_skill("mage_shield") and not defender.statuses.get("shield_used"):
            defender.statuses["shield_used"] = True
            blocked = min(dmg, defender.res)
            dmg = max(0, dmg - blocked)
            if blocked > 0:
                self._emit("callout", x=defender.x, y=defender.y, text=f"法力盾-{blocked}", color="blue")

        # Cavalry【策马格挡】vs ranged
        if defender.job == "cavalry" and defender.pp_enabled and defender.has_skill("cavalry_block") and defender.pp > 0 and dist(attacker.pos, defender.pos) >= 2:
            defender.pp -= 1
            dmg = max(0, dmg - 3)
            self._emit("callout", x=defender.x, y=defender.y, text="策马格挡-3", color="blue")

        actual = self._apply_damage(defender, dmg)
        self._emit(
            "attack",
            uid=attacker.uid,
            target=defender.uid,
            damage=actual,
            crit=is_crit,
            hit_chance=fc["hit"],
            hp=defender.hp,
            dmg_type=fc["dmg_type"],
            strike_tag=strike_tag,
        )
        crit_txt = "【必杀！】" if is_crit else ""
        self._add_log(f"{tag_prefix}{attacker.name} {crit_txt}命中 {defender.name} 造成 {actual} 伤害 (HP {defender.hp}/{defender.max_hp})")
        if attacker.team == "player":
            hit_key = f"hit:{attacker.uid}:{'c' if is_counter else 'a'}"
            if hit_key not in self._action_exp_awarded:
                self._action_exp_awarded.add(hit_key)
                self._queue_exp(attacker, 25 if is_counter else 35)
            if not defender.alive:
                self._queue_exp(attacker, defender.exp_reward if defender.exp_reward is not None else 65)

        if not defender.alive:
            self._emit("ko", uid=defender.uid)
            self._add_log(f"{defender.name} 退场！")
            self._collect_enemy_drops(defender)
        else:
            if "post_combat_poison" in attacker.affixes and defender.hp > 1:
                poison_dmg = min(defender.hp - 1, max(1, round(defender.max_hp * 0.12)))
                if poison_dmg > 0:
                    defender.hp -= poison_dmg
                    self._emit("hp_sync", uid=defender.uid, hp=defender.hp)
                    self._emit("callout", x=defender.x, y=defender.y, text=f"蛇毒-{poison_dmg}", color="purple")
                    self._add_log(f"{attacker.name}【蛇毒】战后扣除 {defender.name} {poison_dmg} 固伤 (HP {defender.hp}/{defender.max_hp})")
            if "armor_break" in attacker.affixes:
                defender.statuses["armor_break"] = 2
                self._emit("callout", x=defender.x, y=defender.y, text="破甲-2", color="red")
                self._add_log(f"{attacker.name}【破甲】削弱 {defender.name} 双防 -2 (2回合)")
            # Cleric【神圣惩戒】when self or adjacent ally takes hit
            for cleric in self.living(defender.team):
                if cleric.job == "cleric" and cleric.pp_enabled and cleric.has_skill("cleric_retribution") and cleric.pp > 0 and dist(cleric.pos, defender.pos) <= 1:
                    cleric.pp -= 1
                    ref_dmg = max(2, cleric.res - attacker.res)
                    ref_actual = self._apply_damage(attacker, ref_dmg)
                    self._emit("hp_sync", uid=attacker.uid, hp=attacker.hp)
                    self._emit("callout", x=attacker.x, y=attacker.y, text=f"神圣惩戒-{ref_actual}", color="gold")
                    self._add_log(f"{cleric.name}【神圣惩戒】反弹 {attacker.name} {ref_actual} 真伤")
                    if cleric.team == "player":
                        kill_exp = (attacker.exp_reward if attacker.exp_reward is not None else 65) if not attacker.alive else 0
                        self._queue_exp(cleric, 20 + kill_exp)
                    if not attacker.alive:
                        self._emit("ko", uid=attacker.uid)
                        self._collect_enemy_drops(attacker)
                    break

            # Assassin【烟幕脱身】if surviving heavy hit >= 6
            if defender.job == "assassin" and defender.pp_enabled and defender.has_skill("assassin_smoke") and actual >= 6 and defender.pp > 0:
                step_x = 1 if defender.team == "enemy" else -1
                for dx, dy in ((step_x, 0), (0, -1), (0, 1)):
                    nx, ny = defender.x + dx, defender.y + dy
                    if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                        defender.pp -= 1
                        ox, oy = defender.pos
                        defender.x, defender.y = nx, ny
                        self._emit("reaction", uid=defender.uid, name="烟幕脱身", from_pos=(ox, oy), to_pos=(nx, ny))
                        self._add_log(f"{defender.name}【烟幕脱身】后撤1格")
                        break

        return True

    def _try_ultimate(self, u: Unit, target: Unit | None) -> bool:
        """Execute class Ultimate if ult_cd == 0 and valid situation."""
        if not u.ult_enabled or u.ult_cd > 0 or not u.has_skill(f"{u.job}_ult"):
            return False

        enemy_team = "enemy" if u.team == "player" else "player"
        foes = self.living(enemy_team)
        if not foes:
            return False

        if u.job == "cleric":
            injured = [a for a in self.living(u.team) if a.hp < a.max_hp or a.statuses.get("stun") or a.statuses.get("immobilized")]
            if not injured:
                return False
            u.ult_cd = u.ult_max_cd
            self._emit("skill", uid=u.uid, name=u.ult_name)
            for a in self.living(u.team):
                a.statuses.pop("stun", None)
                a.statuses.pop("immobilized", None)
                a.statuses.pop("spd_debuff", None)
                healed = min(a.max_hp - a.hp, 10)
                a.hp += healed
                self._emit("heal", uid=u.uid, target=a.uid, amount=healed, hp=a.hp)
            self._add_log(f"{u.name} 发动奥义【绝境回生】全员净化并回复 10 HP！")
            if u.team == "player":
                self._queue_exp(u, 55)
            return True

        if u.job == "armored":
            u.ult_cd = u.ult_max_cd
            u.statuses["phys_immune"] = 1
            u.statuses["taunt"] = 1
            self._emit("skill", uid=u.uid, name=u.ult_name)
            self._emit("callout", x=u.x, y=u.y, text="钢铁城垒!", color="gold")
            self._add_log(f"{u.name} 发动奥义【钢铁城垒】物理免疫并强嘲讽 2 格内敌人！")
            return True

        if u.job == "mage" and target is not None:
            u.ult_cd = u.ult_max_cd
            self._emit("skill", uid=u.uid, name=u.ult_name)
            self._freeze_river_along_line(u, target.pos)
            chain = [target]
            for _ in range(3):
                last = chain[-1]
                adj = [f for f in foes if f not in chain and dist(last.pos, f.pos) <= 2]
                if not adj:
                    break
                adj.sort(key=lambda f: (dist(last.pos, f.pos), f.y, f.x))
                chain.append(adj[0])
            self._add_log(f"{u.name} 发动奥义【连锁闪电】弹跳 {len(chain)} 名目标！")
            for idx, foe in enumerate(chain):
                if foe.alive:
                    self._resolve_single_strike(u, foe, is_counter=True, dmg_scale=max(0.4, 1.0 - idx * 0.2), sure_hit=True)
            return True

        if u.job == "sniper":
            # Densest 2x2 area within range 3
            best_area = None
            for ax in range(self.map_w - 1):
                for ay in range(self.map_h - 1):
                    hits = [f for f in foes if ax <= f.x <= ax + 1 and ay <= f.y <= ay + 1 and dist(u.pos, (ax, ay)) <= 4]
                    if hits:
                        key = (-len(hits), -sum(f.hp for f in hits))
                        if best_area is None or key < best_area[0]:
                            best_area = (key, ax, ay, hits)
            if best_area:
                u.ult_cd = u.ult_max_cd
                _, ax, ay, hits = best_area
                self._emit("skill", uid=u.uid, name=u.ult_name)
                self._add_log(f"{u.name} 发动奥义【落日箭雨】覆盖 ({ax},{ay}) 2×2 区域！")
                for foe in hits:
                    self._resolve_single_strike(u, foe, is_counter=True, dmg_scale=0.85, sure_hit=True)
                    if foe.alive:
                        foe.statuses["immobilized"] = 1
                return True

        if u.job == "berserker":
            adj_foes = [f for f in foes if dist(u.pos, f.pos) == 1]
            if adj_foes:
                u.ult_cd = u.ult_max_cd
                sac = min(u.hp - 1, max(1, u.hp // 2))
                u.hp -= sac
                self._emit("hp_sync", uid=u.uid, hp=u.hp)
                self._emit("skill", uid=u.uid, name=u.ult_name)
                self._add_log(f"{u.name} 发动奥义【怒气狂澜】献祭 {sac} HP 横扫十字！")
                total_dealt = 0
                for foe in adj_foes:
                    pre = foe.hp
                    self._resolve_single_strike(u, foe, is_counter=True, dmg_scale=1.3, sure_hit=True)
                    total_dealt += max(0, pre - foe.hp)
                lifesteal = min(u.max_hp - u.hp, total_dealt // 2)
                if lifesteal > 0:
                    u.hp += lifesteal
                    self._emit("heal", uid=u.uid, target=u.uid, amount=lifesteal, hp=u.hp)
                return True

        if u.job == "assassin":
            near_foes = [f for f in foes if dist(u.pos, f.pos) <= 3]
            if near_foes:
                near_foes.sort(key=lambda f: (f.hp, f.y, f.x))
                t = near_foes[0]
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = t.x + dx, t.y + dy
                    if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                        u.ult_cd = u.ult_max_cd
                        ox, oy = u.pos
                        u.x, u.y = nx, ny
                        self._emit("skill", uid=u.uid, name=u.ult_name)
                        self._emit("move", uid=u.uid, path=[(ox, oy), (nx, ny)], zoc_stopped=False)
                        self._add_log(f"{u.name} 发动奥义【瞬狱连斩】闪现切入 {t.name}！")
                        for _ in range(2):
                            if t.alive and u.alive:
                                self._resolve_single_strike(u, t, is_counter=True, dmg_scale=1.0, sure_hit=False)
                        return True

        return False

    def step_unit(self, u: Unit) -> None:
        """Execute a single unit's full Mov -> Action turn."""
        if not u.alive or self.result:
            return
        self._action_exp_awarded.clear()
        self.acted_this_round.add(u.uid)
        self._emit("unit_activate", uid=u.uid)
        team_lbl = "我方行动" if u.team == "player" else "敌方行动"
        self._add_log(f">> [{team_lbl}] {u.name} (速{self.eff_spd(u)})")

        if u.statuses.get("stun", 0) > 0:
            u.statuses["stun"] -= 1
            if u.statuses["stun"] <= 0:
                u.statuses.pop("stun", None)
            self._emit("callout", x=u.x, y=u.y, text="眩晕跳过", color="gold")
            self._add_log(f"{u.name} 处于眩晕状态，跳过本回合！")
            return

        path, target, mode = self._choose_target_and_move(u)
        self._execute_move(u, path)

        if mode == "pull_heal" and target and target.alive:
            # 信仰牵引: pull injured ally adjacent to cleric
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = u.x + dx, u.y + dy
                if 0 <= nx < self.map_w and 0 <= ny < self.map_h and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                    ox, oy = target.pos
                    target.x, target.y = nx, ny
                    self._emit("knockback", uid=target.uid, from_pos=(ox, oy), to_pos=(nx, ny))
                    healed = min(target.max_hp - target.hp, 7)
                    target.hp += healed
                    self._emit("heal", uid=u.uid, target=target.uid, amount=healed, hp=target.hp)
                    self._add_log(f"{u.name}【信仰牵引】将 {target.name} 拉回身侧并恢复 {healed} HP！")
                    if u.team == "player":
                        self._queue_exp(u, 45)
                    break
        elif mode == "heal" and target and target.alive:
            if not self._try_ultimate(u, None):
                healed = min(target.max_hp - target.hp, 7)
                target.hp += healed
                self._emit("heal", uid=u.uid, target=target.uid, amount=healed, hp=target.hp)
                self._add_log(f"{u.name}【圣光抚育】为 {target.name} 恢复 {healed} HP")
                if u.team == "player":
                    self._queue_exp(u, 45)
                if u.alt_skill_enabled:
                    target.statuses["blessed"] = 1
        elif mode == "attack" and target and target.alive and self.in_attack_range(u, u.x, u.y, target):
            # Try Ultimate first
            if not self._try_ultimate(u, target):
                if u.job == "mage":
                    self._freeze_river_along_line(u, target.pos)
                    if u.alt_skill_enabled and target.alive:
                        target.statuses["spd_debuff"] = 1
                        if self.tile(target.x, target.y) == "~":
                            self.set_tile(target.x, target.y, "=")
                            self.frozen_timers[target.pos] = 2
                            self._emit("terrain_change", x=target.x, y=target.y, code="=")

                actual_def, cancelled = self._trigger_pre_attack_reactions(u, target)
                if not cancelled:
                    # Berserker【狂战反掠】preemptive counter if defender is berserker
                    if (
                        actual_def.job == "berserker"
                        and actual_def.pp_enabled
                        and actual_def.has_skill("berserker_counter")
                        and actual_def.pp > 0
                        and not actual_def.statuses.get("berserk_counter_used")
                        and dist(u.pos, actual_def.pos) == 1
                    ):
                        actual_def.pp -= 1
                        actual_def.statuses["berserk_counter_used"] = True
                        self._add_log(f"{actual_def.name} 触发【狂战反掠】先手反砍！")
                        self._resolve_single_strike(actual_def, u, is_counter=True, dmg_scale=0.6)

                    if u.alive and actual_def.alive:
                        fc = self.forecast(u, actual_def)
                        # Strike 1
                        landed = self._resolve_single_strike(u, actual_def)
                        # Sniper【贯甲坠击】immobilize mobile
                        if landed and u.job == "sniper" and u.has_skill("sniper_pin") and actual_def.alive and "mobile" in actual_def.tags:
                            actual_def.statuses["immobilized"] = 1
                            self._emit("callout", x=actual_def.x, y=actual_def.y, text="定身!", color="gold")

                        # Cavalry【骑枪贯通】pierce behind target if moved >= 2
                        if landed and u.job == "cavalry" and u.has_skill("cavalry_pierce") and u.statuses.get("moved_tiles", 0) >= 2:
                            dx = actual_def.x - u.x
                            dy = actual_def.y - u.y
                            bx, by = actual_def.x + (1 if dx > 0 else -1 if dx < 0 else 0), actual_def.y + (1 if dy > 0 else -1 if dy < 0 else 0)
                            behind = self.at(bx, by)
                            if behind and behind.team != u.team:
                                self._add_log(f"{u.name}【骑枪贯通】穿透命中 {behind.name}！")
                                self._resolve_single_strike(u, behind, is_counter=True, dmg_scale=0.7)

                        # Counterattack
                        if u.alive and actual_def.alive and fc["counter"]:
                            self._resolve_single_strike(actual_def, u, is_counter=True, strike_tag="counter")

                        # Follow-up strike
                        if u.alive and actual_def.alive and fc["strikes"] >= 2:
                            self._resolve_single_strike(u, actual_def, strike_tag="followup")

                        # Armored【盾牌冲撞】knockback after melee exchange
                        if u.alive and actual_def.alive and u.job == "armored" and u.has_skill("armored_bash") and dist(u.pos, actual_def.pos) == 1:
                            dx = 1 if actual_def.x > u.x else (-1 if actual_def.x < u.x else 0)
                            dy = 1 if actual_def.y > u.y else (-1 if actual_def.y < u.y else 0)
                            self._push_unit(actual_def, dx, dy, u)

                        # Cavalry【长驱践踏】on kill when ult ready
                        if u.alive and not actual_def.alive and u.job == "cavalry" and u.ult_enabled and u.has_skill("cavalry_ult") and u.ult_cd == 0:
                            u.ult_cd = u.ult_max_cd
                            self._emit("skill", uid=u.uid, name=u.ult_name)
                            step_x = 1 if u.team == "player" else -1
                            for _ in range(2):
                                nx, ny = u.x + step_x, u.y
                                if 0 <= nx < self.map_w and self.tile(nx, ny) != "#" and self.at(nx, ny) is None:
                                    ox, oy = u.pos
                                    u.x, u.y = nx, ny
                                    self._emit("move", uid=u.uid, path=[(ox, oy), (nx, ny)], zoc_stopped=False)
                                elif 0 <= nx < self.map_w and self.at(nx, ny) and self.at(nx, ny).team != u.team:
                                    trampled = self.at(nx, ny)
                                    td = self._apply_damage(trampled, 8)
                                    self._emit("hp_sync", uid=trampled.uid, hp=trampled.hp)
                                    self._emit("callout", x=trampled.x, y=trampled.y, text=f"践踏-{td}", color="red")
                                    if u.team == "player":
                                        kill_exp = (trampled.exp_reward if trampled.exp_reward is not None else 65) if not trampled.alive else 0
                                        self._queue_exp(u, 20 + kill_exp)
                                    if not trampled.alive:
                                        self._emit("ko", uid=trampled.uid)
                                        self._collect_enemy_drops(trampled)
                                    break
        else:
            # Idle/wait: armored/cleric can still pop defensive ult if ready
            if u.job == "cleric":
                self._try_ultimate(u, None)

        # Ult CD ticks down on action
        if u.ult_enabled and u.ult_cd > 0:
            u.ult_cd = max(0, u.ult_cd - 1)

        self._flush_exp()
        self._check_result()

    def _check_result(self) -> None:
        if not self.living("enemy"):
            self.result = "victory"
            self._emit("battle_end", result="victory")
            self._add_log("胜利！全灭敌军！")
        elif not self.living("player"):
            self.result = "defeat"
            self._emit("battle_end", result="defeat")
            self._add_log("战败：我方全员退场。")

    def start_next_round(self) -> None:
        if self.result:
            return
        self.round += 1
        if self.round > self.max_rounds:
            self.result = "defeat"
            self._emit("battle_end", result="defeat")
            self._add_log("战败：超过 15 回合上限。")
            return

        self.acted_this_round.clear()
        for pos in list(self.frozen_timers):
            self.frozen_timers[pos] -= 1
            if self.frozen_timers[pos] <= 0:
                self.frozen_timers.pop(pos)
                self.set_tile(pos[0], pos[1], "~")
                self._emit("terrain_change", x=pos[0], y=pos[1], code="~")

        for u in self.living():
            u.pp = u.max_pp
            u.statuses.pop("shield_used", None)
            u.statuses.pop("berserk_counter_used", None)
            u.statuses.pop("unmoved_def", None)
            for key in ("immobilized", "phys_immune", "taunt", "spd_debuff", "blessed", "armor_break"):
                if u.statuses.get(key, 0) > 0:
                    u.statuses[key] -= 1
                    if u.statuses[key] <= 0:
                        u.statuses.pop(key, None)
            if u.ult_enabled and u.ult_cd > 0:
                u.ult_cd = max(0, u.ult_cd - 1)

        self._emit("round_start", round=self.round)
        self._add_log(f"--- 第 {self.round} 回合 ---")

    def step_next(self) -> bool:
        """Advance by exactly one unit activation (or start next round). Returns False if battle ended."""
        if self.result:
            return False
        actor = self.next_actor()
        if actor is None:
            self.start_next_round()
            if self.result:
                return False
            actor = self.next_actor()
        if actor:
            self.step_unit(actor)
        return self.result is None

    def run_to_end(self) -> str:
        while self.result is None:
            self.step_next()
        return self.result or "defeat"

    def preview_first_round(self) -> dict:
        """Non-mutating open-information Round 1 prediction for UI overlay."""
        sim = copy.deepcopy(self)
        links = []
        for u in sim.turn_order():
            path, target, mode = sim._choose_target_and_move(u)
            fc_summary = None
            if mode == "attack" and target is not None and path:
                ox, oy = u.x, u.y
                u.x, u.y = path[-1]
                try:
                    if sim.in_attack_range(u, u.x, u.y, target):
                        fc = sim.forecast(u, target)
                        fc_summary = {
                            "dmg": fc["damage"],
                            "hit": fc["hit"],
                            "strikes": fc["strikes"],
                            "labels": list(fc["labels"]),
                            "counter": bool(fc["counter"]),
                            "counter_dmg": 0,
                            "counter_hit": 0,
                        }
                        if fc["counter"]:
                            rfc = sim.forecast(target, u, is_counter=True)
                            fc_summary["counter_dmg"] = rfc["damage"]
                            fc_summary["counter_hit"] = rfc["hit"]
                finally:
                    u.x, u.y = ox, oy
            links.append({
                "uid": u.uid,
                "team": u.team,
                "from": u.pos,
                "path": path,
                "target_pos": target.pos if target else None,
                "target_uid": target.uid if target else None,
                "mode": mode,
                "forecast": fc_summary,
            })
        return {
            "links": links,
            "enemy_zoc": list(sim.zoc_cells("enemy")),
            "turn_order": [u.uid for u in sim.turn_order()],
        }

    def preview_outcome(self) -> dict:
        """Non-mutating deterministic full-battle outcome preview (Unicorn Overlord style)."""
        before_map = {u.uid: (u.level, u.hp) for u in self.units if u.team == "player"}
        sim = copy.deepcopy(self)
        result = sim.run_to_end()
        allies = []
        for u in sim.units:
            if u.team == "player":
                lv_before, hp_before = before_map.get(u.uid, (u.level, u.hp))
                allies.append({
                    "uid": u.uid,
                    "char_id": u.char_id,
                    "job": u.job,
                    "name": u.name,
                    "alive": u.alive,
                    "hp": u.hp,
                    "max_hp": u.max_hp,
                    "hp_lost": max(0, hp_before - u.hp),
                    "level_before": lv_before,
                    "level_after": u.level,
                    "exp_after": u.exp,
                })
        return {
            "result": result,
            "rounds": sim.round,
            "allies": allies,
            "enemies_alive": len(sim.living("enemy")),
            "gold_earned": sim.gold_earned,
            "drops_earned": copy.deepcopy(sim.drops_earned),
            "exp_earned_by_unit": dict(sim.exp_earned_by_unit),
        }

    def export_player_progress(self) -> dict[str, dict]:
        """Export persistent player progression keyed by char_id (or job for legacy units)."""
        exported: dict[str, dict] = {}
        for u in self.units:
            if u.team == "player":
                key = u.char_id or u.job
                exported[key] = {
                    "level": u.level,
                    "exp": u.exp,
                    "growths": dict(u.perm_growths if u.layered_stats else u.stat_growths),
                    "perm_growths": dict(u.perm_growths if u.layered_stats else u.stat_growths),
                    "perm_boosters": dict(u.perm_boosters),
                    "growth_acc": dict(u.growth_acc),
                }
        return exported
