"""Comprehensive pytest suite for 《随缘》 5-stage micro-tactical pixel demo."""
from __future__ import annotations

import os
from pathlib import Path
import sys
import unittest

os.environ["SDL_VIDEODRIVER"] = "dummy"
os.environ["SDL_AUDIODRIVER"] = "dummy"
os.environ["PYGAME_HIDE_SUPPORT_PROMPT"] = "1"

DEMO_ROOT = Path(__file__).resolve().parents[1]
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from data_classes import CLASSES, compute_advantage
from data_levels import LEVELS, validate_level
from engine import Battle, TERRAIN, make_unit


def make_sandbox(terrain_rows: list[str], units: list, seed: int = 100) -> Battle:
    lvl = {
        "id": 99,
        "name": "沙盒",
        "terrain_tag": "沙盒",
        "subtitle": "",
        "hint": "",
        "terrain": terrain_rows,
        "default_starts": [[0, 0], [0, 1], [0, 2], [0, 3], [1, 0]],
        "enemies": [{"job": "armored", "x": 9, "y": 3}],
    }
    b = Battle(lvl, seed=seed)
    b.units = units
    return b


class DemoEngineTests(unittest.TestCase):
    def test_all_5_levels_valid(self):
        for lvl in LEVELS:
            self.assertTrue(validate_level(lvl))

    def test_determinism_identical_seed(self):
        b1 = Battle(LEVELS[0], seed=2026)
        b2 = Battle(LEVELS[0], seed=2026)
        r1 = b1.run_to_end()
        r2 = b2.run_to_end()
        self.assertEqual(r1, r2)
        self.assertEqual(b1.log, b2.log)

    def test_targeting_and_pathfinding_independent_of_rng_seed(self):
        b1 = Battle(LEVELS[0], seed=1)
        b2 = Battle(LEVELS[0], seed=9999)
        self.assertEqual(b1.preview_first_round(), b2.preview_first_round())

    def test_counter_chain_and_crit_math(self):
        sw = make_unit("p0", "berserker", "player", 0, 0)
        ax = make_unit("e0", "berserker", "enemy", 1, 0)
        adv = compute_advantage(sw, ax)
        self.assertEqual(adv["hit_mod"], 30)
        self.assertEqual(adv["dmg_mod"], 2)

        mage = make_unit("p1", "mage", "player", 0, 0)
        arm = make_unit("e1", "armored", "enemy", 1, 0)
        adv_m = compute_advantage(mage, arm)
        self.assertEqual(adv_m["hit_mod"], 30)
        self.assertIn("法克重甲", adv_m["labels"])

    def test_river_breaks_charge_and_mage_freezes(self):
        rows = ["....~....."] * 4
        mage = make_unit("p1", "mage", "player", 3, 1)
        arm = make_unit("e0", "armored", "enemy", 5, 1)
        b = make_sandbox(rows, [mage, arm])
        b._freeze_river_along_line(mage, arm.pos)
        self.assertEqual(b.tile(4, 1), "=")
        self.assertFalse(TERRAIN[b.tile(4, 1)]["breaks_charge"])

    def test_swamp_reduces_speed_and_changes_turn_order(self):
        rows = ["..M......."] + [".........."] * 3
        cav = make_unit("p3", "cavalry", "player", 2, 0)  # base spd 12 -> 8 on M
        sniper = make_unit("p4", "sniper", "player", 0, 1)  # base spd 10
        b = make_sandbox(rows, [cav, sniper])
        self.assertEqual(b.eff_spd(cav), 8)
        order = b.turn_order()
        self.assertEqual(order[0].uid, "p4")

    def test_grassland_avoid_and_assassin_bonus(self):
        rows = ["..G......."] + [".........."] * 3
        axe = make_unit("e0", "berserker", "enemy", 1, 0)
        asn = make_unit("e1", "assassin", "enemy", 2, 0)
        sniper = make_unit("p4", "sniper", "player", 0, 0)
        b = make_sandbox(rows, [axe, asn, sniper])
        fc_asn = b.forecast(axe, asn)
        self.assertEqual(fc_asn["terrain_avoid"], 45)  # 30% + 15%
        # Sniper gets +30% hit vs mobile offsetting grassland avoid
        fc_snp = b.forecast(sniper, asn)
        self.assertGreater(fc_snp["hit"], fc_asn["hit"])

    def test_castle_wall_los_and_sniper_parabolic(self):
        rows = ["....#....."] * 4
        mage = make_unit("p1", "mage", "player", 3, 1)
        sniper = make_unit("p4", "sniper", "player", 3, 2)
        arm = make_unit("e0", "armored", "enemy", 5, 1)
        b = make_sandbox(rows, [mage, sniper, arm])
        self.assertFalse(b.in_attack_range(mage, mage.x, mage.y, arm))
        self.assertTrue(b.in_attack_range(sniper, sniper.x, sniper.y, arm))

    def test_wall_slam_stun_and_negative_precedence(self):
        rows = ["..#......."] + [".........."] * 3
        arm_e = make_unit("e0", "armored", "enemy", 4, 0)
        ally = make_unit("p0", "berserker", "player", 3, 0)
        arm_p = make_unit("p1", "armored", "player", 3, 1)
        b = make_sandbox(rows, [arm_e, ally, arm_p])
        b._push_unit(ally, -1, 0, arm_e)
        self.assertEqual(ally.statuses.get("stun"), 1)
        self.assertEqual(ally.hp, ally.max_hp - 3)
        # Negative precedence: armored immune to knockback
        b._push_unit(arm_p, -1, 0, arm_e)
        self.assertEqual(arm_p.pos, (3, 1))

    def test_zoc_stops_cavalry_but_assassin_ignores_zoc(self):
        rows = [".........."] * 4
        arm = make_unit("e0", "armored", "enemy", 4, 1)
        cav = make_unit("p3", "cavalry", "player", 2, 1)
        asn = make_unit("e1", "assassin", "enemy", 6, 1)
        arm_p = make_unit("p1", "armored", "player", 5, 2)
        b = make_sandbox(rows, [arm, cav, asn, arm_p])
        paths_cav = b.reachable_paths(cav)
        # (3,1) is in enemy ZOC: cavalry stops at (3,1) and cannot continue through it to (3,0) via (3,1)
        self.assertIn((3, 1), paths_cav)
        self.assertEqual(paths_cav[(3, 0)], [(2, 1), (2, 0), (3, 0)])
        # Assassin ignores player ZOC at (6,2) and can pass through (6,2) to (6,3)
        self.assertIn((6, 2), b.zoc_cells("player"))
        paths_asn = b.reachable_paths(asn)
        self.assertIn((6, 3), paths_asn)

    def test_headless_ui_smoke_and_previews(self):
        import subprocess
        out_dir = DEMO_ROOT / "tests" / "_previews"
        out_dir.mkdir(parents=True, exist_ok=True)
        for name, extra in [
            ("title.png", []),
            ("stage1_prep.png", ["--stage", "1"]),
            ("stage2_river.png", ["--stage", "2"]),
            ("stage3_swamp.png", ["--stage", "3"]),
            ("stage4_grass.png", ["--stage", "4"]),
            ("stage5_wall.png", ["--stage", "5"]),
            ("stage1_auto.png", ["--stage", "1", "--auto"]),
        ]:
            cmd = [
                sys.executable,
                str(DEMO_ROOT / "main.py"),
                "--headless",
                "--frames",
                "12",
                "--screenshot",
                str(out_dir / name),
                *extra,
            ]
            res = subprocess.run(cmd, capture_output=True, text=True, check=False)
            self.assertEqual(res.returncode, 0, f"{name} failed: {res.stderr}")
            self.assertTrue((out_dir / name).exists())

    def test_all_5_stages_winnable_with_recommended_formations(self):
        growth = {"hp": 0, "atk": 0}
        for idx, lvl in enumerate(LEVELS):
            wins = 0
            for s in range(5):
                b = Battle(lvl, placements=lvl["recommended_starts"], growth_bonus=growth, seed=2026 + idx * 10 + s)
                if b.run_to_end() == "victory":
                    wins += 1
            self.assertGreaterEqual(wins, 4, f"Stage {lvl['id']} ({lvl['name']}) won only {wins}/5 seeds!")
            growth["hp"] += 2
            growth["atk"] += 1

    def test_prep_drag_drop_swap_keeps_selected_unit(self):
        import pygame as pg
        from graphics import CELL, MAP_X, MAP_Y
        from main import Game

        game = Game(headless=True)
        try:
            game.load_stage(0)
            game.draw()
            p0_pos = game.battle.unit("p0").pos
            p1_pos = game.battle.unit("p1").pos

            def tile_px(pos):
                return (MAP_X + pos[0] * CELL + CELL // 2, MAP_Y + pos[1] * CELL + CELL // 2)

            # 1) Clicking p1 selects p1 without swapping with p0
            pg.mouse.set_pos(tile_px(p1_pos))
            game.handle(pg.event.Event(pg.MOUSEBUTTONDOWN, button=1, pos=tile_px(p1_pos)))
            game.handle(pg.event.Event(pg.MOUSEBUTTONUP, button=1, pos=tile_px(p1_pos)))
            self.assertEqual(game.selected_uid, "p1")
            self.assertEqual(game.battle.unit("p0").pos, p0_pos)
            self.assertEqual(game.battle.unit("p1").pos, p1_pos)

            # 2) Clicking empty tile (3, 0) does NOT teleport p1
            empty_pos = (3, 0)
            pg.mouse.set_pos(tile_px(empty_pos))
            game.handle(pg.event.Event(pg.MOUSEBUTTONDOWN, button=1, pos=tile_px(empty_pos)))
            game.handle(pg.event.Event(pg.MOUSEBUTTONUP, button=1, pos=tile_px(empty_pos)))
            self.assertEqual(game.battle.unit("p1").pos, p1_pos)

            # 3) Hold-drag p1 to empty tile (3, 0) moves p1 and keeps selected_uid == "p1"
            pg.mouse.set_pos(tile_px(p1_pos))
            game.handle(pg.event.Event(pg.MOUSEBUTTONDOWN, button=1, pos=tile_px(p1_pos)))
            pg.mouse.set_pos(tile_px(empty_pos))
            game.handle(pg.event.Event(pg.MOUSEMOTION, pos=tile_px(empty_pos), rel=(10, 0), buttons=(1, 0, 0)))
            self.assertTrue(game.drag_active)
            game.handle(pg.event.Event(pg.MOUSEBUTTONUP, button=1, pos=tile_px(empty_pos)))
            self.assertEqual(game.battle.unit("p1").pos, empty_pos)
            self.assertEqual(game.selected_uid, "p1")

            # 4) Hold-drag p1 onto p0 swaps them and keeps selected_uid == "p1" (does NOT switch to p0)
            pg.mouse.set_pos(tile_px(empty_pos))
            game.handle(pg.event.Event(pg.MOUSEBUTTONDOWN, button=1, pos=tile_px(empty_pos)))
            pg.mouse.set_pos(tile_px(p0_pos))
            game.handle(pg.event.Event(pg.MOUSEMOTION, pos=tile_px(p0_pos), rel=(-10, 0), buttons=(1, 0, 0)))
            game.handle(pg.event.Event(pg.MOUSEBUTTONUP, button=1, pos=tile_px(p0_pos)))
            self.assertEqual(game.battle.unit("p1").pos, p0_pos)
            self.assertEqual(game.battle.unit("p0").pos, empty_pos)
            self.assertEqual(game.selected_uid, "p1")

            # 5) Dragging outside 4x4 deploy zone (e.g. x=6) cancels drop
            pg.mouse.set_pos(tile_px(p0_pos))
            game.handle(pg.event.Event(pg.MOUSEBUTTONDOWN, button=1, pos=tile_px(p0_pos)))
            pg.mouse.set_pos(tile_px((6, 0)))
            game.handle(pg.event.Event(pg.MOUSEMOTION, pos=tile_px((6, 0)), rel=(10, 0), buttons=(1, 0, 0)))
            game.handle(pg.event.Event(pg.MOUSEBUTTONUP, button=1, pos=tile_px((6, 0))))
            self.assertEqual(game.battle.unit("p1").pos, p0_pos)
        finally:
            pg.quit()

    def test_idle_units_static_and_active_moves_before_action(self):
        import pygame as pg
        from main import Game

        game = Game(headless=True)
        try:
            game.load_stage(0)
            # In prep mode, even after elapsed time advances, all units stay on frame 0
            game.update(1.5)
            for u in game.battle.units:
                _, _, frame, _ = game.unit_render_state(u)
                self.assertEqual(frame, 0)

            # Set up controlled auto turn: p0 moves 2 tiles then attacks e0
            game.start_auto()
            game.animations = [
                {"kind": "unit_activate", "uid": "p0"},
                {"kind": "move", "uid": "p0", "path": [(2, 1), (3, 1), (4, 1)], "zoc_stopped": False},
                {"kind": "attack", "uid": "p0", "target": "e0", "damage": 8, "crit": False, "hit_chance": 90, "hp": 22, "dmg_type": "phys"},
            ]
            # Step into move animation
            game.update(0.05)
            self.assertIsNotNone(game.current_anim)
            self.assertEqual(game.current_anim["kind"], "move")
            # During move: p0 uses walk frames (never attack frame 2), all other units stay frame 0
            move_frames = set()
            for _ in range(5):
                _, _, f0, _ = game.unit_render_state(game.battle.unit("p0"))
                move_frames.add(f0)
                for other in game.battle.units:
                    if other.uid != "p0":
                        _, _, fo, _ = game.unit_render_state(other)
                        self.assertEqual(fo, 0)
                game.update(0.05)
            self.assertNotIn(2, move_frames)

            # Finish move (total 0.36s), then enter attack animation
            game.update(0.20)
            self.assertEqual(game.visual_pos["p0"], (4.0, 1.0))
            game.update(0.01)
            self.assertIsNotNone(game.current_anim)
            self.assertEqual(game.current_anim["kind"], "attack")
            game.update(0.15)  # p ~ 0.34 -> attack frame 2
            _, _, f_atk, _ = game.unit_render_state(game.battle.unit("p0"))
            self.assertEqual(f_atk, 2)
        finally:
            pg.quit()

    def test_in_battle_level_up_fe_auto_growth_and_no_clear_bonus(self):
        import pygame as pg
        from main import Game

        game = Game(headless=True)
        try:
            game.load_stage(0)
            game.start_auto()
            p0 = game.battle.unit("p0")
            self.assertFalse(hasattr(p0, "unspent_points"))
            self.assertFalse(hasattr(game.battle, "apply_level_allocation"))
            p0.exp = 90
            base_stats = {
                "hp": p0.max_hp,
                "atk": p0.atk,
                "spd": p0.spd,
                "def": p0.def_stat,
                "res": p0.res,
                "skl": p0.skl,
                "lck": p0.lck,
            }

            # Earning EXP -> 100+ triggers automatic Fire Emblem growth-rate roll
            game.battle._award_exp(p0, 35)
            game._collect_events()
            self.assertEqual(p0.level, 2)
            self.assertEqual(p0.exp, 25)

            # Update processes exp_gain then opens levelup_modal on level_up
            game.update(0.01)
            self.assertIsNotNone(game.levelup_modal)
            self.assertEqual(game.levelup_modal["uid"], "p0")
            self.assertEqual(game.levelup_modal["old_level"], 1)
            self.assertEqual(game.levelup_modal["new_level"], 2)
            self.assertEqual(game.levelup_modal["before"], base_stats)
            gains = game.levelup_modal["gains"]
            self.assertEqual(p0.max_hp, base_stats["hp"] + gains.get("hp", 0))
            self.assertEqual(p0.atk, base_stats["atk"] + gains.get("atk", 0))
            self.assertEqual(p0.spd, base_stats["spd"] + gains.get("spd", 0))
            self.assertEqual(p0.def_stat, base_stats["def"] + gains.get("def", 0))
            self.assertEqual(p0.res, base_stats["res"] + gains.get("res", 0))
            self.assertEqual(p0.skl, base_stats["skl"] + gains.get("skl", 0))
            self.assertEqual(p0.lck, base_stats["lck"] + gains.get("lck", 0))

            # While modal is open, update does not advance battle
            pre_round = game.battle.round
            pre_acted = set(game.battle.acted_this_round)
            game.update(0.5)
            self.assertEqual(game.battle.round, pre_round)
            self.assertEqual(game.battle.acted_this_round, pre_acted)

            # Dismiss modal with SPACE (no manual stat allocation)
            game.handle(pg.event.Event(pg.KEYDOWN, key=pg.K_SPACE))
            self.assertIsNone(game.levelup_modal)

            # Pressing R reverts uncommitted mid-battle growth
            game.back_to_prep()
            self.assertEqual(game.battle.unit("p0").level, 1)
            self.assertEqual(game.battle.unit("p0").max_hp, base_stats["hp"])

            # Stage clear does NOT award any extra bonus EXP or attribute points
            game.start_auto()
            p1 = game.battle.unit("p1")
            p1_exp_before = p1.exp
            p1_hp_before = p1.max_hp
            p1_atk_before = p1.atk
            for e in game.battle.living("enemy"):
                e.hp = 0
            game.battle._check_result()
            self.assertEqual(game.battle.result, "victory")
            self.assertEqual(p1.exp, p1_exp_before)
            self.assertEqual(p1.max_hp, p1_hp_before)
            self.assertEqual(p1.atk, p1_atk_before)

            # Victory commits in-battle automatic growths to next stage
            p0_v = game.battle.unit("p0")
            p0_v.exp = 90
            game.battle._award_exp(p0_v, 35)
            saved_hp, saved_atk = p0_v.max_hp, p0_v.atk
            game._commit_battle_progress()
            game.load_stage(1)
            self.assertEqual(game.battle.unit("p0").level, 2)
            self.assertEqual(game.battle.unit("p0").max_hp, saved_hp)
            self.assertEqual(game.battle.unit("p0").atk, saved_atk)
        finally:
            pg.quit()

    def test_attack_impact_sync_hit_react_hp_trail_and_hitstop(self):
        import pygame as pg
        from main import Game

        game = Game(headless=True)
        try:
            game.load_stage(0)
            game.start_auto()
            p0 = game.battle.unit("p0")
            e0 = game.battle.unit("e0")
            start_hp = e0.hp
            dmg = 9
            after_hp = max(0, start_hp - dmg)
            # Simulate engine already having resolved logic HP while animation plays
            e0.hp = after_hp
            game.visual_pos["p0"] = (float(e0.x - 1), float(e0.y))
            game.visual_pos["e0"] = (float(e0.x), float(e0.y))
            game.selected_uid = "e0"
            game.animations = [
                {"kind": "unit_activate", "uid": "p0"},
                {
                    "kind": "attack",
                    "uid": "p0",
                    "target": "e0",
                    "damage": dmg,
                    "crit": False,
                    "hit_chance": 95,
                    "hp": after_hp,
                    "dmg_type": "phys",
                },
            ]

            # 1) Windup phase (before impact): no early HP drop, no hit react, no callout, no hitstop
            game.update(0.08)
            self.assertEqual(game.current_anim["kind"], "attack")
            self.assertFalse(game.anim_impacted)
            self.assertEqual(game.visual_hp["e0"], start_hp)
            self.assertEqual(game.hp_trails["e0"], float(start_hp))
            self.assertNotIn("e0", game.hit_reacts)
            self.assertEqual(len(game.callouts), 0)
            self.assertEqual(game.hitstop_timer, 0.0)

            # 2) Reach impact moment: HP drop + trail + hit react + callout + hitstop + VFX trigger in sync
            game.update(0.07)  # 0.08 + 0.07 = 0.15 >= ATTACK_HIT_TIME (0.14)
            self.assertTrue(game.anim_impacted)
            self.assertEqual(game.visual_hp["e0"], after_hp)
            self.assertEqual(game.hp_trails["e0"], float(start_hp))
            self.assertIn("e0", game.hit_reacts)
            self.assertGreater(game.hitstop_timer, 0.0)
            self.assertTrue(any(f"-{dmg}" in c["text"] for c in game.callouts))
            self.assertGreater(len(game.hit_vfx), 0)

            off_x, off_y, flash_int, _, _ = game.unit_hit_feedback("e0")
            self.assertGreater(abs(off_x) + abs(off_y), 0.5)
            self.assertGreater(flash_int, 0.5)

            # Silhouette flash must NOT bleed into transparent corners (no white rectangle)
            base_spr = game.art.sprite(e0.sprite_key, 0, 64, flip=True)
            flash_spr = game.art.sprite_flash(e0.sprite_key, 0, 64, flip=True, color=(255, 255, 255), intensity=1.0)
            self.assertEqual(base_spr.get_at((0, 0)).a, 0)
            self.assertEqual(flash_spr.get_at((0, 0)).a, 0)

            # Hitstop freezes anim_time progression while active
            frozen_t = game.anim_time
            game.update(0.02)
            self.assertEqual(game.anim_time, frozen_t)

            # 3) Advance through animation and trail convergence -> visual HP and trail match logic HP
            for _ in range(45):
                game.update(0.04)
            self.assertIsNone(game.current_anim)
            self.assertEqual(game.visual_hp["e0"], e0.hp)
            self.assertAlmostEqual(game.hp_trails["e0"], float(e0.hp), places=2)
            self.assertNotIn("e0", game.hit_reacts)
        finally:
            pg.quit()

    def test_dodge_miss_and_crit_hitstop_speed_scaling(self):
        import pygame as pg
        from main import Game

        game = Game(headless=True)
        try:
            game.load_stage(0)
            game.start_auto()
            e0 = game.battle.unit("e0")
            hp_before = e0.hp
            game.animations = [
                {"kind": "dodge", "uid": "e0", "attacker": "p0", "hit_chance": 60},
            ]
            # Before trigger
            game.update(0.05)
            self.assertEqual(len(game.callouts), 0)
            self.assertNotIn("e0", game.hit_reacts)

            # At dodge trigger: sidestep + MISS callout, no HP drop, no flash, no heavy hitstop
            game.update(0.09)
            self.assertEqual(game.visual_hp["e0"], hp_before)
            self.assertEqual(game.hitstop_timer, 0.0)
            self.assertTrue(any("MISS" in c["text"] for c in game.callouts))
            self.assertIn("e0", game.hit_reacts)
            self.assertEqual(game.hit_reacts["e0"]["kind"], "dodge")
            _, _, flash_int, _, _ = game.unit_hit_feedback("e0")
            self.assertEqual(flash_int, 0.0)

            # Crit hitstop > normal hitstop, and higher game speed shortens real-time hitstop
            game.speed = 1
            hs_norm_1x = game._hitstop_duration(False)
            hs_crit_1x = game._hitstop_duration(True)
            self.assertGreater(hs_crit_1x, hs_norm_1x)
            self.assertGreaterEqual(hs_norm_1x, 0.05)
            self.assertLessEqual(hs_norm_1x, 0.07)
            self.assertGreaterEqual(hs_crit_1x, 0.09)
            self.assertLessEqual(hs_crit_1x, 0.12)
            game.speed = 4
            self.assertLess(game._hitstop_duration(True), hs_crit_1x)
        finally:
            pg.quit()


if __name__ == "__main__":
    unittest.main()
