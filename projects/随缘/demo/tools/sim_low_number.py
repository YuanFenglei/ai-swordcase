"""Offline calibration, resource-budget statistics, and health-check script for 《随缘》 low-number RPG."""
from __future__ import annotations

import argparse
import copy
from pathlib import Path
import sys
from statistics import mean

DEMO_ROOT = Path(__file__).resolve().parents[1]
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from data_rpg import (
    CHARACTERS,
    INITIAL_CLASSES,
    PLAYER_INITIAL_CLASS_IDS,
    RPG_PARTY_ORDER,
    RPG_TUTORIAL_LEVELS,
    project_character_panel,
    validate_rpg_level,
)
from engine import Battle, GROWTH_STATS, make_unit


def _collect_damage_ratios(b: Battle) -> list[float]:
    ratios: list[float] = []
    max_hp_map = {u.uid: u.max_hp for u in b.units}
    for ev in b.events:
        if ev.get("kind") == "attack" and not ev.get("crit"):
            tid = ev.get("target")
            mhp = max_hp_map.get(tid, 1)
            if mhp > 0:
                ratios.append(ev.get("damage", 0) / mhp * 100.0)
    return ratios


def _avg_stats_of_units(units: list) -> dict[str, float]:
    if not units:
        return {s: 0.0 for s in GROWTH_STATS}
    return {
        "hp": round(mean(u.max_hp for u in units), 1),
        "atk": round(mean(u.atk for u in units), 1),
        "spd": round(mean(u.spd for u in units), 1),
        "def": round(mean(u.def_stat for u in units), 1),
        "res": round(mean(u.res for u in units), 1),
        "skl": round(mean(u.skl for u in units), 1),
        "lck": round(mean(u.lck for u in units), 1),
    }


def _avg_projected_pp(units: list) -> float:
    if not units:
        return 0.0
    vals = []
    for u in units:
        cls = INITIAL_CLASSES.get(u.job, {})
        vals.append(int(cls.get("pp", 1)))
    return round(mean(vals), 2)


def run_campaign_stats(seeds: list[int]) -> dict:
    """Run R1 -> R5 sequentially across multiple seeds and aggregate stage + resource stats."""
    for lvl in RPG_TUTORIAL_LEVELS:
        validate_rpg_level(lvl)

    stage_records = []
    final_levels_by_char: dict[str, list[int]] = {cid: [] for cid in RPG_PARTY_ORDER}
    r5_pre_snapshots = []
    r5_post_snapshots = []
    r5_pre_by_char: dict[str, list[dict[str, int]]] = {cid: [] for cid in RPG_PARTY_ORDER}
    r5_post_by_char: dict[str, list[dict[str, int]]] = {cid: [] for cid in RPG_PARTY_ORDER}
    r5_pre_levels: dict[str, list[int]] = {cid: [] for cid in RPG_PARTY_ORDER}
    r5_post_levels: dict[str, list[int]] = {cid: [] for cid in RPG_PARTY_ORDER}

    per_stage_runs: list[list[dict]] = [[] for _ in RPG_TUTORIAL_LEVELS]

    for seed in seeds:
        progress: dict[str, dict] = {}
        for idx, lvl in enumerate(RPG_TUTORIAL_LEVELS):
            b = Battle(
                lvl,
                placements=lvl["recommended_starts"],
                stances=lvl["recommended_stances"],
                seed=seed + idx * 17,
                unit_progress=progress,
            )
            if lvl["code"] == "R5":
                p_units = [u for u in b.units if u.team == "player"]
                r5_pre_snapshots.append((
                    round(mean(u.level for u in p_units), 2),
                    _avg_stats_of_units(p_units),
                    round(mean(u.max_pp for u in p_units), 2),
                    _avg_projected_pp(p_units),
                ))
                for u in p_units:
                    cid = u.char_id or u.job
                    r5_pre_levels[cid].append(u.level)
                    r5_pre_by_char[cid].append({
                        "hp": u.max_hp, "atk": u.atk, "spd": u.spd,
                        "def": u.def_stat, "res": u.res, "skl": u.skl, "lck": u.lck,
                    })

            res = b.run_to_end()
            ratios = _collect_damage_ratios(b)
            p_after = [u for u in b.units if u.team == "player"]
            per_stage_runs[idx].append({
                "won": res == "victory",
                "rounds": b.round,
                "dmg_ratios": ratios,
                "gold": b.gold_earned,
                "drops": copy.deepcopy(b.drops_earned),
                "exp_by_unit": dict(b.exp_earned_by_unit),
                "exp_total": sum(b.exp_earned_by_unit.values()),
                "surviving": sum(1 for u in p_after if u.alive),
                "total_allies": len(p_after),
                "levels_after": {(u.char_id or u.job): u.level for u in p_after},
            })

            if lvl["code"] == "R5":
                r5_post_snapshots.append((
                    round(mean(u.level for u in p_after), 2),
                    _avg_stats_of_units(p_after),
                    round(mean(u.max_pp for u in p_after), 2),
                    _avg_projected_pp(p_after),
                ))
                for u in p_after:
                    cid = u.char_id or u.job
                    r5_post_levels[cid].append(u.level)
                    r5_post_by_char[cid].append({
                        "hp": u.max_hp, "atk": u.atk, "spd": u.spd,
                        "def": u.def_stat, "res": u.res, "skl": u.skl, "lck": u.lck,
                    })
                    final_levels_by_char[cid].append(u.level)

            # Carry forward progress cleanly across stages
            if res == "victory":
                exported = b.export_player_progress()
                progress.update(exported)

    cum_gold = 0
    for idx, lvl in enumerate(RPG_TUTORIAL_LEVELS):
        runs = per_stage_runs[idx]
        all_ratios = [r for run in runs for r in run["dmg_ratios"]]
        key_enemy_gold = sum(e.get("gold_drop", 0) for e in lvl["enemies"] if not e.get("is_boss"))
        boss_gold = sum(e.get("gold_drop", 0) for e in lvl["enemies"] if e.get("is_boss"))
        kill_exp_pool = sum(e.get("exp_reward", 65) for e in lvl["enemies"])
        boss_drops = [d for e in lvl["enemies"] if e.get("is_boss") for d in e.get("item_drops", [])]
        avg_gold = round(mean(run["gold"] for run in runs), 1)
        cum_gold += key_enemy_gold + boss_gold

        exp_per_char: dict[str, float] = {}
        lv_per_char: dict[str, float] = {}
        for a in lvl["rpg_allies"]:
            cid = a["char_id"]
            exp_per_char[cid] = round(mean(run["exp_by_unit"].get(cid, 0) for run in runs), 1)
            lv_per_char[cid] = round(mean(run["levels_after"].get(cid, 1) for run in runs), 2)

        stage_records.append({
            "code": lvl["code"],
            "name": lvl["name"],
            "map_size": f"{len(lvl['terrain'][0])}×{len(lvl['terrain'])}",
            "terrain_tag": lvl["terrain_tag"],
            "benchmark_level": lvl["benchmark_level"],
            "ally_count": len(lvl["rpg_allies"]),
            "ally_ids": [a["char_id"] for a in lvl["rpg_allies"]],
            "enemy_count": len(lvl["enemies"]),
            "key_enemies": [e["name"] for e in lvl["enemies"] if e.get("gold_drop", 0) > 0 and not e.get("is_boss")],
            "has_boss": any(e.get("is_boss") for e in lvl["enemies"]),
            "kill_exp_pool": kill_exp_pool,
            "avg_exp_earned": round(mean(run["exp_total"] for run in runs), 1),
            "exp_per_char": exp_per_char,
            "lv_per_char": lv_per_char,
            "key_enemy_gold": key_enemy_gold,
            "boss_gold": boss_gold,
            "total_gold_pool": key_enemy_gold + boss_gold,
            "avg_gold_earned": avg_gold,
            "cum_gold_pool": cum_gold,
            "boss_drops": boss_drops,
            "win_rate": round(sum(1 for r in runs if r["won"]) / len(runs) * 100.0, 1),
            "avg_rounds": round(mean(r["rounds"] for r in runs), 2),
            "avg_surviving": round(mean(r["surviving"] for r in runs), 2),
            "avg_hit_pct": round(mean(all_ratios), 1) if all_ratios else 0.0,
        })

    def _summarize_r5(snaps, char_levels, char_stats):
        avg_lv = round(mean(s[0] for s in snaps), 2)
        avg_st = {k: round(mean(s[1][k] for s in snaps), 1) for k in GROWTH_STATS}
        avg_pp_now = round(mean(s[2] for s in snaps), 2)
        avg_pp_proj = round(mean(s[3] for s in snaps), 2)
        per_char = {}
        for cid in RPG_PARTY_ORDER:
            per_char[cid] = {
                "avg_lv": round(mean(char_levels[cid]), 2),
                "avg_stats": {k: round(mean(st[k] for st in char_stats[cid]), 1) for k in GROWTH_STATS},
                "base_pp_r6": INITIAL_CLASSES[CHARACTERS[cid]["initial_class"]]["pp"],
            }
        return {"avg_lv": avg_lv, "avg_stats": avg_st, "avg_pp_now": avg_pp_now, "avg_pp_proj": avg_pp_proj, "per_char": per_char}

    return {
        "seeds": len(seeds),
        "stages": stage_records,
        "final_levels": {cid: round(mean(vals), 2) for cid, vals in final_levels_by_char.items()},
        "final_levels_minmax": {cid: (min(vals), max(vals)) for cid, vals in final_levels_by_char.items()},
        "r5_pre": _summarize_r5(r5_pre_snapshots, r5_pre_levels, r5_pre_by_char),
        "r5_post": _summarize_r5(r5_post_snapshots, r5_post_levels, r5_post_by_char),
    }


def run_followup_threshold_comparison() -> list[dict]:
    """Compare follow-up trigger rate across Lv 1 / 20 / 40 / 60 for Spd diff >= 4, 5, 6."""
    levels = (1, 20, 40, 60)
    rows = []
    for lv in levels:
        panels = {
            cid: project_character_panel(cid, lv, use_tier3_caps=(lv >= 40))
            for cid in RPG_PARTY_ORDER
        }
        spds = [panels[cid]["spd"] for cid in RPG_PARTY_ORDER]
        # Pairwise ordered comparisons (attacker vs defender) across distinct characters
        pairs = [(a, d) for i, a in enumerate(spds) for j, d in enumerate(spds) if i != j]
        rates = {}
        for th in (4, 5, 6):
            cnt = sum(1 for a, d in pairs if (a - d) >= th)
            rates[th] = round(cnt / len(pairs) * 100.0, 1)
        rows.append({
            "level": lv,
            "min_spd": min(spds),
            "max_spd": max(spds),
            "spread": max(spds) - min(spds),
            "rates": rates,
        })
    return rows


def run_ai_survival_comparison(seeds: list[int]) -> list[dict]:
    """Compare legacy AI (use_threat_ai=False) vs threat-aware AI + stances on R2 / R4 / R5."""
    rows = []
    for code in ("R2", "R4", "R5"):
        lvl = next(l for l in RPG_TUTORIAL_LEVELS if l["code"] == code)
        for label, use_threat in (("旧AI（盲冲）", False), ("新AI（威胁评估+方针）", True)):
            test_lvl = copy.deepcopy(lvl)
            test_lvl["use_threat_ai"] = use_threat
            wins = 0
            squishy_r1_deaths = 0
            squishy_total = 0
            for seed in seeds:
                b = Battle(
                    test_lvl,
                    placements=test_lvl["default_starts"],
                    stances=(test_lvl["recommended_stances"] if use_threat else None),
                    seed=seed,
                )
                squishy_uids = {u.uid for u in b.units if u.team == "player" and ("cloth" in u.tags or "ranged" in u.tags)}
                # Run round 1 only to check R1 squishy death rate
                while b.round == 1 and b.result is None:
                    b.step_next()
                for uid in squishy_uids:
                    squishy_total += 1
                    if not b.unit(uid).alive:
                        squishy_r1_deaths += 1
                res = b.run_to_end()
                if res == "victory":
                    wins += 1
            rows.append({
                "code": code,
                "mode": label,
                "win_rate": round(wins / len(seeds) * 100.0, 1),
                "squishy_r1_death_rate": round(squishy_r1_deaths / max(1, squishy_total) * 100.0, 1),
            })
    return rows


def run_maddening_affix_smoke() -> dict:
    """Verify Maddening anti-juggernaut affixes against a high-Def tank."""
    lvl = {
        "id": 99,
        "terrain": ["........"] * 4,
        "ally_roster": ["cavalry"],
        "default_starts": [[2, 1]],
        "enemies": [{"job": "armored", "x": 3, "y": 1}],
        "allow_pp": False,
        "allow_ult": False,
        "allow_levelup": False,
    }
    tank = make_unit("p0", "cavalry", "player", 2, 1, hp_override=35, atk_override=12, def_override=20, res_override=15, spd_override=8, skl_override=8, lck_override=5, rpg_class=INITIAL_CLASSES["cavalry"])
    enemy_normal = make_unit("e0", "berserker", "enemy", 3, 1, hp_override=40, atk_override=12, def_override=6, res_override=4, spd_override=8, skl_override=8, lck_override=4, rpg_class=INITIAL_CLASSES["warrior"])
    enemy_maddening = make_unit(
        "e0", "berserker", "enemy", 3, 1,
        hp_override=40, atk_override=12, def_override=6, res_override=4, spd_override=8, skl_override=8, lck_override=4,
        rpg_class=INITIAL_CLASSES["warrior"],
        affixes={"post_combat_poison", "armor_break", "hawkeye"},
    )
    b_norm = Battle(lvl, seed=42)
    t_norm = copy.deepcopy(tank)
    e_norm = copy.deepcopy(enemy_normal)
    b_norm.units = [t_norm, e_norm]
    fc_norm = b_norm.forecast(e_norm, t_norm)
    b_norm._resolve_single_strike(e_norm, t_norm, sure_hit=True)
    norm_loss = tank.max_hp - t_norm.hp

    b_mad = Battle(lvl, seed=42)
    t_mad = copy.deepcopy(tank)
    e_mad = copy.deepcopy(enemy_maddening)
    b_mad.units = [t_mad, e_mad]
    fc_mad = b_mad.forecast(e_mad, t_mad)
    b_mad._resolve_single_strike(e_mad, t_mad)
    mad_loss = tank.max_hp - t_mad.hp
    return {
        "normal_hit": fc_norm["hit"],
        "normal_dmg_loss": norm_loss,
        "maddening_dmg_loss": mad_loss,
        "hawkeye_hit": fc_mad["hit"],
        "armor_break_turns": t_mad.statuses.get("armor_break", 0),
        "tank_alive": t_mad.alive,
    }


def format_report(stats: dict, followup_rows: list[dict], ai_rows: list[dict], mad: dict) -> str:
    lines: list[str] = []
    lines.append("# 《随缘》低数值 RPG 底层引擎与前五关数值 / 资源统计报告")
    lines.append("")
    lines.append(f"> 仿真样本：{stats['seeds']} 个固定递增种子（R1 → R5 连续通关累计成长）；地图尺寸：`8×4`；成长模式：累计固定成长（初始累加器 `50`，总成长率封顶 `100%`）；经验模式：分段软上限。")
    lines.append("")

    # 1. Per-stage config & resource table
    lines.append("## 1. 前五关配置与资源量统计表")
    lines.append("")
    lines.append("| 关卡 | 尺寸/地形 | 基准 $L$ | 我方人数 | 敌方数 | 击杀经验池 | 实得总经验(均值) | 关键怪金币 | Boss金币 | 本关金币池 | 累计金币 | Boss掉落(衔接R6) | 胜率 | 均回合 | 普攻占血比 |")
    lines.append("| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- | :---: | :---: | :---: |")
    for st in stats["stages"]:
        drop_txt = "、".join(d["name"] for d in st["boss_drops"]) if st["boss_drops"] else "—"
        lines.append(
            f"| **{st['code']}** {st['name'].split('·')[-1].strip()} | `{st['map_size']}` {st['terrain_tag']} | {st['benchmark_level']} | "
            f"{st['ally_count']} | {st['enemy_count']} | {st['kill_exp_pool']} | {st['avg_exp_earned']} | "
            f"{st['key_enemy_gold']} | {st['boss_gold']} | {st['total_gold_pool']} | {st['cum_gold_pool']} | "
            f"{drop_txt} | {st['win_rate']}% | {st['avg_rounds']} | {st['avg_hit_pct']}% |"
        )
    lines.append("")

    # 2. Per-stage EXP & Level progression per character
    lines.append("## 2. 各关实得经验与等级推进（主力领先 / 梯队分化）")
    lines.append("")
    header_chars = " | ".join(CHARACTERS[c]["name"].split("·")[-1] for c in RPG_PARTY_ORDER)
    sep_chars = " | ".join([":---:"] * len(RPG_PARTY_ORDER))
    lines.append(f"| 关卡 | {header_chars} |")
    lines.append(f"| :--- | {sep_chars} |")
    for st in stats["stages"]:
        cells = []
        for cid in RPG_PARTY_ORDER:
            if cid in st["exp_per_char"]:
                cells.append(f"EXP {st['exp_per_char'][cid]} → Lv.{st['lv_per_char'][cid]}")
            else:
                cells.append("未入队")
        lines.append(f"| **{st['code']}** (L={st['benchmark_level']}) | " + " | ".join(cells) + " |")
    lines.append("")
    lines.append("**R5 通关后最终等级汇总**：")
    for cid in RPG_PARTY_ORDER:
        lo, hi = stats["final_levels_minmax"][cid]
        lines.append(f"- {CHARACTERS[cid]['name']}（{CHARACTERS[cid]['role']}）：平均 **Lv.{stats['final_levels'][cid]}**（区间 `Lv.{lo} ~ {hi}`）")
    lines.append("")

    # 3. Consolidated resource acquisition channels
    total_gold_key = sum(s["key_enemy_gold"] for s in stats["stages"])
    total_gold_boss = sum(s["boss_gold"] for s in stats["stages"])
    total_exp_pool = sum(s["kill_exp_pool"] for s in stats["stages"])
    total_exp_actual = round(sum(s["avg_exp_earned"] for s in stats["stages"]), 1)
    r5_drops = stats["stages"][-1]["boss_drops"]
    lines.append("## 3. 整体资源获取途径汇总（R1–R5 统筹基线）")
    lines.append("")
    lines.append("| 资源类型 | 获取途径 | 前五关总额 / 产出 | 用途与后续控盘建议 |")
    lines.append("| :--- | :--- | :---: | :--- |")
    lines.append(f"| **经验 (EXP)** | 普攻/反击命中 + 击杀奖励（受软上限调控） | 击杀池 `{total_exp_pool}` / 实得均值 `{total_exp_actual}` | 决定梯队分化：主力 Lv.9~10、常规 Lv.7~8、板凳 ≤Lv.6 |")
    lines.append(f"| **金币 · 模式A** | 关键敌人击杀掉落（每关 1 名精英/队长） | `{total_gold_key}` | 未来商店日常消耗（补给/基础武器/锻造材）基准 |")
    lines.append(f"| **金币 · 模式B** | Boss 击杀掉落（R5 守关都尉） | `{total_gold_boss}` | 阶段性大额奖金（合计总金币 **`{total_gold_key + total_gold_boss}`**） |")
    lines.append(f"| **装备掉落** | Boss 关专属掉落（R5） | " + "、".join(f"{d['name']}({d.get('stats', {})})" for d in r5_drops if d["type"] == "equipment") + " | 第 6 关【装备替换教学】直接可用的首发样板 |")
    lines.append(f"| **技能书掉落** | Boss 关专属掉落（R5） | " + "、".join(d["name"] for d in r5_drops if d["type"] == "skill_book") + " | 第 6 关【技能装配教学】前置解锁凭证 |")
    lines.append("")

    # 4. Boss Stage (R5) party averages & PP stats
    lines.append("## 4. Boss 关（R5）战前 / 战后队伍平均数值与 PP 统计")
    lines.append("")
    lines.append("| 阶段 | 平均等级 | HP | 攻 | 速 | 防 | 抗 | 技 | 运 | 教学期 PP | R6解锁后基础PP均值 |")
    lines.append("| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |")
    for label, snap in (("R5 战前", stats["r5_pre"]), ("R5 战后", stats["r5_post"])):
        s = snap["avg_stats"]
        lines.append(
            f"| **{label}** | {snap['avg_lv']} | {s['hp']} | {s['atk']} | {s['spd']} | {s['def']} | {s['res']} | {s['skl']} | {s['lck']} | "
            f"{snap['avg_pp_now']} | {snap['avg_pp_proj']} |"
        )
    lines.append("")
    lines.append("**R5 战前各角色面板与 PP 明细**：")
    lines.append("")
    lines.append("| 角色 | 职业 | 均级 | HP | 攻 | 速 | 防 | 抗 | 技 | 运 | R6基础PP |")
    lines.append("| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |")
    for cid in RPG_PARTY_ORDER:
        ch = CHARACTERS[cid]
        pc = stats["r5_pre"]["per_char"][cid]
        s = pc["avg_stats"]
        lines.append(
            f"| {ch['name']} | {INITIAL_CLASSES[ch['initial_class']]['name']} | {pc['avg_lv']} | "
            f"{s['hp']} | {s['atk']} | {s['spd']} | {s['def']} | {s['res']} | {s['skl']} | {s['lck']} | {pc['base_pp_r6']} |"
        )
    lines.append("")

    # 5. Initial class growth mod check & graduation templates (Lv 1 / 20 / 40 / 60)
    lines.append("## 5. 初始职业成长补正（≤15%）与角色毕业面板推演")
    lines.append("")
    lines.append("| 初始职业 | HP | 攻 | 速 | 防 | 抗 | 技 | 运 | 正向最高项 |")
    lines.append("| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |")
    for cid in PLAYER_INITIAL_CLASS_IDS:
        cls = INITIAL_CLASSES[cid]
        gm = cls["growth_mod"]
        mx = max(gm.values())
        lines.append(
            f"| {cls['name']} | {gm['hp']:+}% | {gm['atk']:+}% | {gm['spd']:+}% | {gm['def']:+}% | {gm['res']:+}% | {gm['skl']:+}% | {gm['lck']:+}% | **{mx}%** |"
        )
    lines.append("")
    lines.append("| 角色 | 主基调定位 | Lv.1 (HP/攻/速/防/抗) | Lv.20 | Lv.40 | Lv.60 (毕业参考) |")
    lines.append("| :--- | :--- | :---: | :---: | :---: | :---: |")
    for cid in RPG_PARTY_ORDER:
        ch = CHARACTERS[cid]
        ps = []
        for lv in (1, 20, 40, 60):
            p = project_character_panel(cid, lv, use_tier3_caps=(lv >= 40))
            ps.append(f"{p['hp']}/{p['atk']}/{p['spd']}/{p['def']}/{p['res']}")
        lines.append(f"| {ch['name']} | {ch['archetype']} | {ps[0]} | {ps[1]} | {ps[2]} | {ps[3]} |")
    lines.append("")

    # 6. Spec Section 7 checks
    lines.append("## 6. 规范第 7 节仿真体检结果")
    lines.append("")
    lines.append("### 6.1 追击速度差阈值横向对比")
    lines.append("")
    lines.append("| 等级 | 队内速度区间 (min~max) | 差值跨度 | `Spd差 ≥ 4` 触发率 | `Spd差 ≥ 5` 触发率 | `Spd差 ≥ 6` 触发率 |")
    lines.append("| :---: | :---: | :---: | :---: | :---: | :---: |")
    for row in followup_rows:
        lines.append(
            f"| Lv.{row['level']} | {row['min_spd']} ~ {row['max_spd']} | {row['spread']} | "
            f"{row['rates'][4]}% | {row['rates'][5]}% | {row['rates'][6]}% |"
        )
    lines.append("")

    lines.append("### 6.2 旧 AI vs 新 AI（威胁评估 + 行动方针）对比（默认劣势站位）")
    lines.append("")
    lines.append("| 关卡 | AI 模式 | 胜率 | 脆皮首回合阵亡率 |")
    lines.append("| :---: | :--- | :---: | :---: |")
    for r in ai_rows:
        lines.append(f"| {r['code']} | {r['mode']} | {r['win_rate']}% | {r['squishy_r1_death_rate']}% |")
    lines.append("")

    lines.append("### 6.3 地狱反无双词条冒烟验证（高防盾骑被攻击单次）")
    lines.append("")
    lines.append(
        f"- 普通敌人伤害损失：`{mad['normal_dmg_loss']}` HP；"
        f"地狱词条敌人（蛇毒+破甲+鹰眼）损失：`{mad['maddening_dmg_loss']}` HP（必中率 `{mad['hawkeye_hit']}%`、破甲持续 `{mad['armor_break_turns']}` 回合、蛇毒不致死存活 `{mad['tank_alive']}`）。"
    )
    lines.append("")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description="Simulate and calibrate 《随缘》 low-number RPG stages.")
    parser.add_argument("--seeds", type=int, default=20, help="Number of sequential campaign seeds.")
    parser.add_argument("--write-report", type=str, default="", help="Optional markdown report output path.")
    args = parser.parse_args()

    seeds = [2026 + i for i in range(args.seeds)]
    stats = run_campaign_stats(seeds)
    followup_rows = run_followup_threshold_comparison()
    ai_rows = run_ai_survival_comparison(seeds[:10])
    mad = run_maddening_affix_smoke()
    report = format_report(stats, followup_rows, ai_rows, mad)

    if args.write_report:
        out_path = Path(args.write_report)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(report, encoding="utf-8")
        print(f"Report written to: {out_path}")
    print(report)


if __name__ == "__main__":
    main()
