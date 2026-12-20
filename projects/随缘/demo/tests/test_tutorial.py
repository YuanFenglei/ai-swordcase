"""Verification suite for 《随缘》 T1–T8 tutorial & progressive skill gating."""
from __future__ import annotations

import copy
import os
from pathlib import Path
import subprocess
import sys
import unittest

os.environ["SDL_VIDEODRIVER"] = "dummy"
os.environ["SDL_AUDIODRIVER"] = "dummy"
os.environ["PYGAME_HIDE_SUPPORT_PROMPT"] = "1"

DEMO_ROOT = Path(__file__).resolve().parents[1]
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from data_classes import ALL_SKILL_IDS, CLASSES, compute_advantage
from data_levels import TUTORIAL_LEVELS, validate_level
from engine import Battle


class TutorialTests(unittest.TestCase):
    def test_all_8_tutorial_levels_valid_and_monotonic_unlocks(self):
        self.assertEqual(len(TUTORIAL_LEVELS), 8)
        prev_unlocks: dict[str, set[str]] = {}
        for idx, lvl in enumerate(TUTORIAL_LEVELS, start=1):
            self.assertEqual(lvl["id"], idx)
            self.assertEqual(lvl["code"], f"T{idx}")
            self.assertTrue(validate_level(lvl))

            self.assertFalse(lvl["allow_levelup"], f"T{idx} allow_levelup must be False")
            self.assertEqual(lvl["allow_pp"], idx >= 4, f"T{idx} allow_pp mismatch")
            self.assertEqual(lvl["allow_alt_skills"], idx >= 7, f"T{idx} allow_alt_skills mismatch")
            self.assertEqual(lvl["allow_ult"], idx == 8, f"T{idx} allow_ult mismatch")

            unlocked = lvl["unlocked_skills"]
            cur_sets: dict[str, set[str]] = {}
            all_unlocked_flat: set[str] = set()
            for job, sids in unlocked.items():
                self.assertIn(job, CLASSES)
                valid_sids = set(CLASSES[job]["skill_ids"])
                sid_set = set(sids)
                self.assertTrue(
                    sid_set.issubset(valid_sids),
                    f"T{idx} {job} has unknown skill IDs: {sid_set - valid_sids}",
                )
                cur_sets[job] = sid_set
                all_unlocked_flat.update(sid_set)

            # Strictly monotonically non-decreasing T1 -> T8 per job
            for job, prev_sids in prev_unlocks.items():
                self.assertTrue(
                    prev_sids.issubset(cur_sets.get(job, set())),
                    f"T{idx} dropped skills for {job}: {prev_sids - cur_sets.get(job, set())}",
                )

            # Verify new_skills entries exist in current unlocked_skills and were not unlocked earlier
            prev_flat = set().union(*prev_unlocks.values()) if prev_unlocks else set()
            for sid in lvl.get("new_skills", []):
                self.assertIn(
                    sid,
                    all_unlocked_flat,
                    f"T{idx} new_skills entry {sid} missing from unlocked_skills",
                )
                self.assertNotIn(
                    sid,
                    prev_flat,
                    f"T{idx} new_skills entry {sid} was already unlocked before T{idx}",
                )

            prev_unlocks = cur_sets

        # T8 must include every skill in ALL_SKILL_IDS
        t8_unlocked = TUTORIAL_LEVELS[-1]["unlocked_skills"]
        for job, sids in ALL_SKILL_IDS.items():
            self.assertEqual(
                set(t8_unlocked.get(job, [])),
                set(sids),
                f"T8 missing skills for {job}: {set(sids) - set(t8_unlocked.get(job, []))}",
            )

    def test_tutorial_default_loses_and_solution_wins_20_seeds(self):
        seeds = range(2026, 2046)
        for lvl in TUTORIAL_LEVELS:
            def_wins = 0
            sol_wins = 0
            def_rounds = 0
            sol_rounds = 0
            for s in seeds:
                b_def = Battle(lvl, placements=lvl["default_starts"], alt_skills={}, seed=s)
                if b_def.run_to_end() == "victory":
                    def_wins += 1
                def_rounds += b_def.round

                b_sol = Battle(
                    lvl,
                    placements=lvl["solution_starts"],
                    alt_skills=lvl.get("solution_alt_skills", {}),
                    seed=s,
                )
                if b_sol.run_to_end() == "victory":
                    sol_wins += 1
                sol_rounds += b_sol.round

            self.assertLessEqual(
                def_wins,
                2,
                f"{lvl['code']} default won {def_wins}/20 (expected <= 2/20)",
            )
            self.assertGreaterEqual(
                sol_wins,
                18,
                f"{lvl['code']} solution won {sol_wins}/20 (expected >= 18/20)",
            )

    def test_locked_skills_never_trigger(self):
        # T1: whiteboard — no ZOC, no reaction/swap/skill/exp_gain/level_up, no armor break / anti-cav, no bloodlust
        t1 = TUTORIAL_LEVELS[0]
        for label, placements in (("default", t1["default_starts"]), ("solution", t1["solution_starts"])):
            b = Battle(t1, placements=placements, alt_skills={}, seed=2026)
            self.assertEqual(b.zoc_cells("enemy"), set(), f"T1 {label} enemy ZOC must be empty")

            # Verify no 破甲碎骨 / 拒马重铠 labels in compute_advantage for any pair of units
            for a in b.units:
                for d in b.units:
                    if a.team != d.team:
                        adv = compute_advantage(a, d)
                        self.assertNotIn("破甲碎骨", adv["labels"], f"T1 {a.uid}->{d.uid} triggered 破甲碎骨")
                        self.assertNotIn("拒马重铠", adv["labels"], f"T1 {a.uid}->{d.uid} triggered 拒马重铠")
                        self.assertNotIn("拒马克骑", adv["labels"], f"T1 {a.uid}->{d.uid} triggered 拒马克骑")

            # Verify berserker HP <= 50% does NOT get bloodlust double or Atk+3
            p_berk = next(u for u in b.units if u.team == "player" and u.job == "berserker")
            target = next(u for u in b.units if u.team == "enemy" and u.job == "berserker")
            orig_spd = p_berk.spd
            p_berk.spd = target.spd  # remove natural speed double so bloodlust double would stand out
            fc_full = b.forecast(p_berk, target)
            self.assertEqual(fc_full["strikes"], 1)
            p_berk.hp = max(1, p_berk.max_hp // 2)
            fc_low = b.forecast(p_berk, target)
            self.assertEqual(fc_low["damage"], fc_full["damage"], "T1 berserker HP<=50% must not gain bloodlust Atk+3")
            self.assertEqual(fc_low["strikes"], fc_full["strikes"], "T1 berserker HP<=50% must not gain bloodlust double")
            p_berk.hp = p_berk.max_hp
            p_berk.spd = orig_spd

            b.run_to_end()
            kinds = {ev["kind"] for ev in b.events}
            for forbidden in ("reaction", "swap", "skill", "exp_gain", "level_up"):
                self.assertNotIn(forbidden, kinds, f"T1 {label} emitted forbidden event {forbidden}")

        # T2: enemy ZOC empty, zero reaction/swap/skill/exp_gain/level_up
        t2 = TUTORIAL_LEVELS[1]
        for label, placements in (("default", t2["default_starts"]), ("solution", t2["solution_starts"])):
            b = Battle(t2, placements=placements, alt_skills={}, seed=2026)
            self.assertEqual(b.zoc_cells("enemy"), set(), f"T2 {label} enemy ZOC must be empty")
            b.run_to_end()
            kinds = {ev["kind"] for ev in b.events}
            for forbidden in ("reaction", "swap", "skill", "exp_gain", "level_up"):
                self.assertNotIn(forbidden, kinds, f"T2 {label} emitted forbidden event {forbidden}")

        # T3: enemy ZOC non-empty, zero reaction/swap/skill/exp_gain/level_up
        t3 = TUTORIAL_LEVELS[2]
        for label, placements in (("default", t3["default_starts"]), ("solution", t3["solution_starts"])):
            b = Battle(t3, placements=placements, alt_skills={}, seed=2026)
            self.assertTrue(b.zoc_cells("enemy"), f"T3 {label} enemy ZOC must be non-empty")
            b.run_to_end()
            kinds = {ev["kind"] for ev in b.events}
            for forbidden in ("reaction", "swap", "skill", "exp_gain", "level_up"):
                self.assertNotIn(forbidden, kinds, f"T3 {label} emitted forbidden event {forbidden}")

        # T4–T7: zero skill (ult) events and zero exp_gain/level_up
        for lvl in TUTORIAL_LEVELS[3:7]:
            for label, placements, alt in (
                ("default", lvl["default_starts"], {}),
                ("solution", lvl["solution_starts"], lvl.get("solution_alt_skills", {})),
            ):
                for s in range(2026, 2031):
                    b = Battle(lvl, placements=placements, alt_skills=alt, seed=s)
                    b.run_to_end()
                    kinds = {ev["kind"] for ev in b.events}
                    for forbidden in ("skill", "exp_gain", "level_up"):
                        self.assertNotIn(forbidden, kinds, f"{lvl['code']} {label} seed {s} emitted {forbidden}")

        # T8: zero exp_gain/level_up, and ult_enabled is True on all units
        t8 = TUTORIAL_LEVELS[7]
        b8 = Battle(t8, placements=t8["solution_starts"], alt_skills=t8.get("solution_alt_skills", {}), seed=2026)
        self.assertTrue(all(u.ult_enabled for u in b8.units), "T8 must have ult_enabled=True on all units")
        b8.run_to_end()
        kinds8 = {ev["kind"] for ev in b8.events}
        for forbidden in ("exp_gain", "level_up"):
            self.assertNotIn(forbidden, kinds8, f"T8 emitted forbidden event {forbidden}")

    def test_tutorial_progress_isolated_from_campaign(self):
        import pygame as pg
        from main import Game

        game = Game(headless=True)
        try:
            orig_progress = copy.deepcopy(game.roster_progress)
            orig_cleared_stages = set(game.cleared_stages)
            orig_campaign_alt = copy.deepcopy(game.alt_skills)

            # T1: toggle_alt_skill is a no-op
            game.load_tutorial(0)
            game.selected_uid = "p0"
            game.toggle_alt_skill()
            self.assertFalse(game.tutorial_alt_skills["berserker"])
            self.assertEqual(game.alt_skills, orig_campaign_alt)

            # Winning T1 updates cleared_tutorials and does NOT mutate campaign state
            game.start_auto()
            game.animations = [{"kind": "battle_end", "result": "victory"}]
            game.current_anim = None
            game.update(0.01)  # starts battle_end anim
            game.update(1.0)   # finishes battle_end anim -> commits tutorial clear
            self.assertIn(1, game.cleared_tutorials)
            self.assertEqual(game.roster_progress, orig_progress)
            self.assertEqual(game.cleared_stages, orig_cleared_stages)
            self.assertEqual(game.alt_skills, orig_campaign_alt)

            # T7: toggle_alt_skill works in tutorial without mutating campaign alt_skills
            game.load_tutorial(6)
            game.selected_uid = "p0"  # berserker
            self.assertFalse(game.tutorial_alt_skills["berserker"])
            game.toggle_alt_skill()
            self.assertTrue(game.tutorial_alt_skills["berserker"])
            self.assertEqual(game.alt_skills, orig_campaign_alt)
        finally:
            pg.quit()

    def test_t1_solution_matchups_have_no_speed_follow_up(self):
        t1 = TUTORIAL_LEVELS[0]
        b = Battle(t1, placements=t1["solution_starts"], alt_skills={}, seed=2026)
        p_berk = next(u for u in b.units if u.team == "player" and u.job == "berserker")
        p_mage = next(u for u in b.units if u.team == "player" and u.job == "mage")
        e_arm = next(u for u in b.units if u.team == "enemy" and u.job == "armored")
        e_berk = next(u for u in b.units if u.team == "enemy" and u.job == "berserker")
        self.assertEqual(b.forecast(p_mage, e_arm)["strikes"], 1)
        self.assertEqual(b.forecast(e_arm, p_mage)["strikes"], 1)
        self.assertEqual(b.forecast(p_berk, e_berk)["strikes"], 1)
        self.assertEqual(b.forecast(e_berk, p_berk)["strikes"], 1)

    def test_set_alt_skill_direct_equip_and_unequip(self):
        import pygame as pg
        from main import Game

        game = Game(headless=True)
        try:
            orig_campaign_alt = copy.deepcopy(game.alt_skills)

            # T1–T6: no-op
            for idx in range(6):
                game.load_tutorial(idx)
                game.set_alt_skill("berserker", True)
                self.assertFalse(game.tutorial_alt_skills["berserker"], f"T{idx + 1} must ignore set_alt_skill")
                self.assertEqual(game.alt_skills, orig_campaign_alt)

            # T7 & T8: direct equip and unequip isolated from campaign
            for idx in (6, 7):
                game.load_tutorial(idx)
                self.assertFalse(game.tutorial_alt_skills["berserker"])
                game.set_alt_skill("berserker", True)
                self.assertTrue(game.tutorial_alt_skills["berserker"])
                game.set_alt_skill("berserker", True)  # idempotent
                self.assertTrue(game.tutorial_alt_skills["berserker"])
                game.set_alt_skill("berserker", False)
                self.assertFalse(game.tutorial_alt_skills["berserker"])
                self.assertEqual(game.alt_skills, orig_campaign_alt)
        finally:
            pg.quit()

    def test_headless_tutorial_ui_smoke_and_previews(self):
        out_dir = DEMO_ROOT / "tests" / "_previews"
        out_dir.mkdir(parents=True, exist_ok=True)
        for idx in range(1, 9):
            name = f"t{idx}_prep.png"
            out_path = out_dir / name
            cmd = [
                sys.executable,
                str(DEMO_ROOT / "main.py"),
                "--headless",
                "--frames",
                "12",
                "--screenshot",
                str(out_path),
                "--tutorial",
                str(idx),
            ]
            res = subprocess.run(cmd, capture_output=True, text=True, check=False)
            self.assertEqual(res.returncode, 0, f"{name} failed: {res.stderr}")
            self.assertTrue(out_path.exists(), f"{name} was not created")


if __name__ == "__main__":
    unittest.main()
