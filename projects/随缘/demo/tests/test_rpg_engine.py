"""Regression tests for 《随缘》 low-number tactical RPG engine upgrades & R1-R5 tutorial stages."""
from __future__ import annotations

import copy
from pathlib import Path
import sys
import unittest

DEMO_ROOT = Path(__file__).resolve().parents[1]
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from data_rpg import (
    CHARACTERS,
    INITIAL_CLASSES,
    PLAYER_INITIAL_CLASS_IDS,
    RPG_TUTORIAL_LEVELS,
    project_character_panel,
    validate_rpg_level,
)
from engine import Battle, GROWTH_STATS, compute_total_growth, exp_multiplier, make_unit


class RPGLowNumberEngineTests(unittest.TestCase):
    def test_layered_stats_and_change_class_isolation(self):
        ch = CHARACTERS["lingyu"]
        warrior = INITIAL_CLASSES["warrior"]
        cavalry = INITIAL_CLASSES["cavalry"]
        u = make_unit("p0", "warrior", "player", 0, 0, rpg_char=ch, rpg_class=warrior)
        # Permanent layers
        u.perm_growths["def"] = 3
        u.perm_boosters["atk"] = 2
        u.recompute_stats()
        atk_w = u.atk
        def_w = u.def_stat
        hp_w = u.max_hp

        # Swap to cavalry: instant bonuses change immediately, permanent layers stay intact
        u.change_class(
            "cavalry",
            cavalry["instant_bonus"],
            cavalry["stat_caps"],
            cavalry["growth_mod"],
            mov=cavalry["mov"],
            weapon=cavalry["weapon"],
            tags=cavalry["tags"],
        )
        self.assertEqual(u.perm_growths["def"], 3)
        self.assertEqual(u.perm_boosters["atk"], 2)
        self.assertEqual(u.atk, atk_w - warrior["instant_bonus"]["atk"] + cavalry["instant_bonus"]["atk"])
        self.assertEqual(u.def_stat, def_w - warrior["instant_bonus"]["def"] + cavalry["instant_bonus"]["def"])
        self.assertEqual(u.max_hp, hp_w - warrior["instant_bonus"]["hp"] + cavalry["instant_bonus"]["hp"])

        # Swapping back to warrior removes cavalry's +2 Def instant bonus completely (no white-wash!)
        u.change_class(
            "warrior",
            warrior["instant_bonus"],
            warrior["stat_caps"],
            warrior["growth_mod"],
            mov=warrior["mov"],
            weapon=warrior["weapon"],
            tags=warrior["tags"],
        )
        self.assertEqual(u.atk, atk_w)
        self.assertEqual(u.def_stat, def_w)
        self.assertEqual(u.max_hp, hp_w)

        # Stat caps constrain permanent layer (base + perm_growths + perm_boosters)
        u.perm_boosters["atk"] = 99
        u.recompute_stats()
        self.assertEqual(u.atk, warrior["stat_caps"]["atk"] + warrior["instant_bonus"]["atk"])

    def test_accumulator_fixed_growth_deterministic_and_capped(self):
        clamped = compute_total_growth({"atk": 95, "def": 10}, {"atk": 25, "def": -20})
        self.assertEqual(clamped["atk"], 100)
        self.assertEqual(clamped["def"], 0)

        lvl = copy.deepcopy(RPG_TUTORIAL_LEVELS[0])
        lvl["benchmark_level"] = 5
        b1 = Battle(lvl, seed=1)
        b2 = Battle(lvl, seed=99999)
        u1 = b1.unit("p0")
        u2 = b2.unit("p0")
        for _ in range(5):
            b1._award_exp(u1, 100)
            b2._award_exp(u2, 100)
        self.assertEqual(u1.level, u2.level)
        self.assertEqual(u1.perm_growths, u2.perm_growths)
        self.assertEqual(u1.growth_acc, u2.growth_acc)
        # Verify exact accumulator carry-over math for lingyu's Atk (60 + 10 = 70%, init acc=50)
        # 5 levels: 50+70=120(+1,20) -> 90(0,90) -> 160(+1,60) -> 130(+1,30) -> 100(+1,0) => +4
        self.assertEqual(u1.perm_growths["atk"], 4)
        self.assertEqual(u1.growth_acc["atk"], 0)

    def test_exp_softcap_all_7_bands_and_floor(self):
        L = 20
        self.assertEqual(exp_multiplier(13, L), 2.50)  # delta = -7
        self.assertEqual(exp_multiplier(10, L), 2.50)  # delta = -10
        self.assertEqual(exp_multiplier(14, L), 2.00)  # delta = -6
        self.assertEqual(exp_multiplier(15, L), 1.60)  # delta = -5
        self.assertEqual(exp_multiplier(16, L), 1.00)  # delta = -4
        self.assertEqual(exp_multiplier(22, L), 1.00)  # delta = +2
        self.assertEqual(exp_multiplier(23, L), 0.55)  # delta = +3
        self.assertEqual(exp_multiplier(24, L), 0.20)  # delta = +4
        self.assertEqual(exp_multiplier(25, L), 0.05)  # delta = +5
        self.assertEqual(exp_multiplier(35, L), 0.05)  # delta = +15

        lvl = copy.deepcopy(RPG_TUTORIAL_LEVELS[0])
        lvl["benchmark_level"] = 2
        b = Battle(lvl, seed=42)
        u = b.unit("p0")
        u.level = 10  # delta = +8 -> 5% -> min 1 EXP floor
        b._award_exp(u, 10)
        self.assertEqual(u.exp, 1)

    def test_initial_class_growth_mod_cap_and_distinct_templates(self):
        for cid in PLAYER_INITIAL_CLASS_IDS:
            gmod = INITIAL_CLASSES[cid]["growth_mod"]
            for stat, val in gmod.items():
                self.assertLessEqual(val, 15, f"{cid}.growth_mod[{stat}]={val}% exceeds 15%")

        # Distinct graduation templates at Lv 60 with clear weak points
        p_war = project_character_panel("lingyu", 60, use_tier3_caps=True)
        p_mag = project_character_panel("qinglan", 60, use_tier3_caps=True)
        p_arc = project_character_panel("liuying", 60, use_tier3_caps=True)
        p_cav = project_character_panel("xuance", 60, use_tier3_caps=True)
        p_clr = project_character_panel("zhixia", 60, use_tier3_caps=True)

        # Warrior fastest, weak Res
        self.assertGreater(p_war["spd"], p_mag["spd"])
        self.assertGreater(p_war["spd"], p_cav["spd"])
        self.assertLess(p_war["res"], p_war["atk"] // 2)
        # Mage high Atk & Res, glass Def
        self.assertGreater(p_mag["res"], p_war["res"])
        self.assertLess(p_mag["def"], 10)
        # Archer highest Skl
        self.assertEqual(p_arc["skl"], max(p["skl"] for p in (p_war, p_mag, p_arc, p_cav, p_clr)))
        # Cavalry highest HP & Def, lowest Res
        self.assertGreater(p_cav["hp"], p_war["hp"])
        self.assertGreater(p_cav["def"], p_war["def"])
        self.assertLess(p_cav["res"], 10)
        # Cleric high Res & Lck, low Atk
        self.assertLess(p_clr["atk"], p_arc["atk"])
        self.assertGreaterEqual(p_clr["res"], 40)

    def test_maddening_affixes_poison_armor_break_hawkeye(self):
        lvl = {
            "id": 99,
            "terrain": ["...G...."] * 4,
            "ally_roster": ["cavalry"],
            "default_starts": [[2, 1]],
            "enemies": [{"job": "armored", "x": 3, "y": 1}],
            "allow_pp": False,
            "allow_ult": False,
            "allow_levelup": False,
        }
        b = Battle(lvl, seed=1)
        tank = make_unit("p0", "cavalry", "player", 3, 1, hp_override=10, atk_override=10, def_override=20, res_override=15, spd_override=8, skl_override=8, lck_override=5, rpg_class=INITIAL_CLASSES["cavalry"])
        foe = make_unit(
            "e0", "berserker", "enemy", 2, 1,
            hp_override=30, atk_override=12, def_override=5, res_override=3, spd_override=8, skl_override=8, lck_override=4,
            rpg_class=INITIAL_CLASSES["warrior"],
            affixes={"post_combat_poison", "armor_break", "hawkeye"},
            enabled_skills=set(),
        )
        b.units = [tank, foe]
        fc = b.forecast(foe, tank)
        self.assertEqual(fc["hit"], 100)  # hawkeye sure-hit even on Grassland

        b._resolve_single_strike(foe, tank)
        self.assertEqual(tank.statuses.get("armor_break"), 2)
        self.assertGreater(tank.hp, 0)  # poison is non-lethal
        # Armor break reduces effective Def by 2 on follow-up forecast
        tank2 = copy.deepcopy(tank)
        tank2.statuses.pop("armor_break", None)
        tank2.def_stat = 10
        tank.def_stat = 10
        foe.atk = 15
        self.assertEqual(b.forecast(foe, tank)["damage"] - b.forecast(foe, tank2)["damage"], 2)

        # Verify poison leaves target at 1 HP instead of killing (lck=99 prevents crit)
        tank.hp = 2
        tank.lck = 99
        foe.atk = 1
        b._resolve_single_strike(foe, tank)
        self.assertEqual(tank.hp, 1)
        self.assertTrue(tank.alive)

    def test_preview_outcome_matches_actual_run_and_drops(self):
        r5 = RPG_TUTORIAL_LEVELS[4]
        b = Battle(r5, placements=r5["recommended_starts"], stances=r5["recommended_stances"], seed=2026)
        preview = b.preview_outcome()
        # Non-mutating check
        self.assertIsNone(b.result)
        self.assertEqual(b.gold_earned, 0)
        self.assertEqual(b.drops_earned, [])

        actual_res = b.run_to_end()
        self.assertEqual(preview["result"], actual_res)
        self.assertEqual(preview["rounds"], b.round)
        self.assertEqual(preview["gold_earned"], b.gold_earned)
        self.assertEqual(preview["drops_earned"], b.drops_earned)
        self.assertEqual(preview["exp_earned_by_unit"], b.exp_earned_by_unit)
        # R5 drops: key enemy 200 + Boss 500 = 700 gold + 2 equipment + 1 skill book
        self.assertEqual(b.gold_earned, 700)
        drop_types = [d["type"] for d in b.drops_earned]
        self.assertEqual(drop_types.count("equipment"), 2)
        self.assertEqual(drop_types.count("skill_book"), 1)

    def test_all_5_rpg_stages_valid_no_skills_and_progression(self):
        for lvl in RPG_TUTORIAL_LEVELS:
            self.assertTrue(validate_rpg_level(lvl))
            self.assertFalse(lvl["allow_pp"])
            self.assertFalse(lvl["allow_ult"])
            self.assertFalse(lvl["allow_alt_skills"])
            self.assertEqual(lvl["unlocked_skills"], {})

        # Sequential campaign run across 5 seeds verifies winnability & level hierarchy
        for seed in (2026, 2027, 2028, 2029, 2030):
            prog: dict[str, dict] = {}
            total_gold = 0
            all_drops = []
            for idx, lvl in enumerate(RPG_TUTORIAL_LEVELS):
                b = Battle(
                    lvl,
                    placements=lvl["recommended_starts"],
                    stances=lvl["recommended_stances"],
                    seed=seed + idx * 17,
                    unit_progress=prog,
                )
                self.assertEqual(b.map_w, 8)
                self.assertEqual(b.map_h, 4)
                res = b.run_to_end()
                self.assertEqual(res, "victory", f"Seed {seed} failed {lvl['code']}")
                kinds = {ev["kind"] for ev in b.events}
                for forbidden in ("skill", "reaction", "swap"):
                    self.assertNotIn(forbidden, kinds, f"{lvl['code']} emitted {forbidden}")
                total_gold += b.gold_earned
                all_drops.extend(b.drops_earned)
                prog.update(b.export_player_progress())

            self.assertEqual(total_gold, 1540)
            self.assertEqual(len(all_drops), 3)
            # Carry leads, bench stays <= Lv.6
            self.assertGreaterEqual(prog["lingyu"]["level"], 9)
            self.assertLessEqual(prog["lingyu"]["level"], 11)
            self.assertLessEqual(prog["zhixia"]["level"], 6)
            self.assertGreater(prog["lingyu"]["level"], prog["qinglan"]["level"])


if __name__ == "__main__":
    unittest.main()
