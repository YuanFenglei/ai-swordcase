"""Pygame frontend for 《随缘》 5-stage micro-tactical pixel demo."""
from __future__ import annotations

import argparse
import copy
import math
import os
from pathlib import Path
import sys
import pygame as pg

from data_classes import ALLY_ROSTER_ORDER, CLASSES, WEAPONS
from data_levels import LEVELS, MAP_H, MAP_W, TUTORIAL_LEVELS, validate_level
from engine import Battle, TERRAIN, dist
from graphics import (
    Art,
    BG,
    BLUE,
    BROWN,
    CELL,
    CREAM,
    GOLD,
    GREEN,
    HEIGHT,
    INK,
    INK_DARK,
    MAP_X,
    MAP_Y,
    MUTED,
    PANEL,
    PURPLE,
    RED,
    WIDTH,
    WOOD,
    cell_center,
    cell_rect,
)


class Game:
    ATTACK_DUR = 0.44
    ATTACK_HIT_TIME = 0.14
    DODGE_DUR = 0.38
    DODGE_TRIGGER_TIME = 0.12
    HEAL_DUR = 0.40
    HEAL_TRIGGER_TIME = 0.14
    STUN_DUR = 0.48
    STUN_TRIGGER_TIME = 0.10
    HITSTOP_NORMAL = 0.06
    HITSTOP_CRIT = 0.105
    HP_TRAIL_HOLD = 0.24

    def __init__(self, headless: bool = False):
        pg.display.init()
        pg.font.init()
        self.window = pg.display.set_mode((WIDTH, HEIGHT), pg.RESIZABLE)
        pg.display.set_caption("随缘 · 微战棋像素 Demo (教学8关 + 实战5关)")
        self.screen = pg.Surface((WIDTH, HEIGHT))
        self.art = Art()
        self.clock = pg.time.Clock()
        self.running = True
        self.scene = "title"  # "title" | "select" | "battle"
        self.submode = "prep"  # "prep" | "auto"
        self.mode = "campaign"  # "campaign" | "tutorial"
        self.stage_idx = 0
        self.cleared_stages: set[int] = set()
        self.tutorial_idx = 0
        self.cleared_tutorials: set[int] = set()
        self.roster_progress: dict[str, dict] = {
            job: {"level": 1, "exp": 0, "growths": {}}
            for job in ALLY_ROSTER_ORDER
        }
        self.formations: dict[int, list[list[int]]] = {
            lvl["id"]: copy.deepcopy(lvl["default_starts"]) for lvl in LEVELS
        }
        self.tutorial_formations: dict[int, list[list[int]]] = {
            lvl["id"]: copy.deepcopy(lvl["default_starts"]) for lvl in TUTORIAL_LEVELS
        }
        self.alt_skills: dict[str, bool] = {job: False for job in ALLY_ROSTER_ORDER}
        self.tutorial_alt_skills: dict[str, bool] = {job: False for job in ALLY_ROSTER_ORDER}
        self.battle: Battle | None = None
        self.preview_data: dict | None = None
        self.show_preview = True
        self.bottom_tab = "overview"  # "overview" | "log"
        self.selected_uid: str | None = None
        self.hover: tuple[int, int] | None = None
        self.drag_uid: str | None = None
        self.drag_origin: tuple[int, int] | None = None
        self.drag_start_px: tuple[int, int] | None = None
        self.drag_hold_time: float = 0.0
        self.drag_active: bool = False
        self.levelup_modal: dict | None = None
        self.buttons: list[tuple[pg.Rect, callable, bool]] = []
        self.animations: list[dict] = []
        self.current_anim: dict | None = None
        self.anim_time = 0.0
        self.anim_impacted = False
        self.elapsed = 0.0
        self.visual_hp: dict[str, int] = {}
        self.hp_trails: dict[str, float] = {}
        self.hp_trail_hold: dict[str, float] = {}
        self.visual_pos: dict[str, tuple[float, float]] = {}
        self.hit_reacts: dict[str, dict] = {}
        self.hit_vfx: list[dict] = []
        self.hitstop_timer = 0.0
        self.shake_timer = 0.0
        self.shake_duration = 0.0
        self.shake_amp = 0.0
        self.callouts: list[dict] = []
        self.paused = False
        self.speed = 1
        self.step_wait = 0.0
        self.help = False
        self.notice = ""
        self.notice_time = 0.0
        self.active_uid: str | None = None

    def msg(self, text: str) -> None:
        self.notice, self.notice_time = text, 3.5

    def mouse(self, raw_pos: tuple[int, int] | None = None) -> tuple[int, int]:
        w, h = self.window.get_size()
        scale = min(w / WIDTH, h / HEIGHT)
        ox, oy = (w - WIDTH * scale) / 2, (h - HEIGHT * scale) / 2
        x, y = raw_pos if raw_pos is not None else pg.mouse.get_pos()
        return int((x - ox) / scale), int((y - oy) / scale)

    def grid_mouse(self, raw_pos: tuple[int, int] | None = None) -> tuple[int, int] | None:
        x, y = self.mouse(raw_pos)
        gx, gy = (x - MAP_X) // CELL, (y - MAP_Y) // CELL
        return (gx, gy) if 0 <= gx < MAP_W and 0 <= gy < MAP_H else None

    def _draw_check(self, x: int, y: int, size: int = 11, color=GREEN) -> None:
        pts = [
            (x, y + size * 0.52),
            (x + size * 0.36, y + size * 0.88),
            (x + size, y + size * 0.14),
        ]
        pg.draw.lines(self.screen, color, False, pts, 2)

    def button(self, text: str, rect, action, enabled: bool = True, accent: bool = False, style: str = "dark", font_size: int | None = None) -> None:
        rect = pg.Rect(rect)
        hover = rect.collidepoint(self.mouse())
        if style == "gba":
            fill = WOOD if accent and enabled else (232, 218, 182) if hover and enabled else CREAM
            pg.draw.rect(self.screen, fill, rect, border_radius=4)
            pg.draw.rect(self.screen, (82, 56, 32) if (accent or hover) and enabled else BROWN, rect, 1, border_radius=4)
            color = (255, 248, 225) if accent and enabled else INK_DARK if enabled else (170, 156, 132)
            self.art.text(self.screen, text, rect.center, font_size or 16, color, True)
        elif style == "danger":
            color = (96, 42, 48) if hover and enabled else (68, 32, 38) if enabled else (24, 33, 44)
            pg.draw.rect(self.screen, color, rect, border_radius=5)
            border_col = RED if hover and enabled else (168, 82, 92) if enabled else (54, 68, 83)
            pg.draw.rect(self.screen, border_col, rect, 1, border_radius=5)
            txt_col = (255, 200, 205) if hover and enabled else RED if enabled else (93, 108, 120)
            self.art.text(self.screen, text, rect.center, font_size or 15, txt_col, True)
        elif style == "equip":
            color = (42, 86, 68) if hover and enabled else (30, 62, 50) if enabled else (24, 33, 44)
            pg.draw.rect(self.screen, color, rect, border_radius=5)
            border_col = GREEN if hover and enabled else (92, 168, 130) if enabled else (54, 68, 83)
            pg.draw.rect(self.screen, border_col, rect, 1, border_radius=5)
            txt_col = (220, 255, 232) if hover and enabled else GREEN if enabled else (93, 108, 120)
            self.art.text(self.screen, text, rect.center, font_size or 15, txt_col, True)
        else:
            color = (53, 74, 86) if hover and enabled else (35, 48, 63) if enabled else (24, 33, 44)
            pg.draw.rect(self.screen, color, rect, border_radius=5)
            border_col = GOLD if accent and enabled else (81, 106, 119) if hover and enabled else (54, 68, 83)
            pg.draw.rect(self.screen, border_col, rect, 1, border_radius=5)
            txt_col = GOLD if accent and enabled else INK if enabled else (93, 108, 120)
            self.art.text(self.screen, text, rect.center, font_size or 17, txt_col, True)
        self.buttons.append((rect, action, enabled))

    def _cancel_drag(self) -> None:
        self.drag_uid = None
        self.drag_origin = None
        self.drag_start_px = None
        self.drag_hold_time = 0.0
        self.drag_active = False

    def _commit_battle_progress(self) -> None:
        if not self.battle:
            return
        for u in self.battle.units:
            if u.team == "player":
                self.roster_progress[u.job] = {
                    "level": u.level,
                    "exp": u.exp,
                    "growths": dict(u.stat_growths),
                }

    def _clear_combat_fx(self) -> None:
        self.anim_impacted = False
        self.hit_reacts.clear()
        self.hit_vfx.clear()
        self.hitstop_timer = 0.0
        self.shake_timer = 0.0
        self.shake_duration = 0.0
        self.shake_amp = 0.0

    def _set_visual_hp_immediate(self, uid: str, hp: int) -> None:
        self.visual_hp[uid] = hp
        self.hp_trails[uid] = float(hp)
        self.hp_trail_hold[uid] = 0.0

    def _apply_visual_hp(self, uid: str, new_hp: int) -> None:
        old_hp = self.visual_hp.get(uid, new_hp)
        self.visual_hp[uid] = new_hp
        if new_hp < old_hp:
            self.hp_trails[uid] = max(self.hp_trails.get(uid, float(old_hp)), float(old_hp))
            self.hp_trail_hold[uid] = self.HP_TRAIL_HOLD
        else:
            self.hp_trails[uid] = float(new_hp)
            self.hp_trail_hold[uid] = 0.0

    def _hitstop_duration(self, crit: bool) -> float:
        base = self.HITSTOP_CRIT if crit else self.HITSTOP_NORMAL
        return base / (float(max(1, self.speed)) ** 0.65)

    def _trigger_shake(self, amp: float, duration: float) -> None:
        if amp >= self.shake_amp or self.shake_timer <= 0.0:
            self.shake_amp = amp
        self.shake_duration = max(self.shake_duration, duration)
        self.shake_timer = max(self.shake_timer, duration)

    def _attack_direction(self, attacker_uid: str | None, target_uid: str) -> tuple[float, float]:
        assert self.battle is not None
        t_u = self.battle.unit(target_uid)
        tx, ty = self.visual_pos.get(target_uid, (float(t_u.x), float(t_u.y)))
        if attacker_uid:
            a_u = self.battle.unit(attacker_uid)
            ax, ay = self.visual_pos.get(attacker_uid, (float(a_u.x), float(a_u.y)))
            dx, dy = tx - ax, ty - ay
            norm = math.hypot(dx, dy)
            if norm > 1e-5:
                return dx / norm, dy / norm
        return (1.0 if t_u.team == "enemy" else -1.0), 0.0

    def _trigger_hit_react(self, target_uid: str, attacker_uid: str | None, crit: bool = False, kind: str = "hit") -> None:
        dx, dy = self._attack_direction(attacker_uid, target_uid)
        if kind == "dodge":
            # Light sidestep perpendicular/back from the strike without flash or heavy knockback
            side_x, side_y = (-dy * 0.75 + dx * 0.45), (dx * 0.75 + dy * 0.45)
            norm = math.hypot(side_x, side_y) or 1.0
            self.hit_reacts[target_uid] = {
                "kind": "dodge",
                "elapsed": 0.0,
                "duration": 0.24,
                "flash_dur": 0.0,
                "dir_x": side_x / norm,
                "dir_y": side_y / norm,
                "knock_px": 11.0,
                "shake_px": 0.0,
                "crit": False,
            }
            return

        self.hit_reacts[target_uid] = {
            "kind": "hit",
            "elapsed": 0.0,
            "duration": 0.34 if crit else 0.26,
            "flash_dur": 0.19 if crit else 0.13,
            "dir_x": dx,
            "dir_y": dy,
            "knock_px": 15.0 if crit else 10.0,
            "shake_px": 5.5 if crit else 3.2,
            "crit": crit,
        }

    def _spawn_hit_vfx(self, gx: float, gy: float, dx: float, dy: float, dmg_type: str = "phys", crit: bool = False, kind: str = "hit") -> None:
        base_ang = math.atan2(dy, dx)
        sparks = []
        if kind == "hit":
            count = 14 if crit else 8
            for i in range(count):
                spread = ((i / max(1, count - 1)) - 0.5) * (2.6 if crit else 2.0)
                ang = base_ang + spread + (0.18 if i % 2 else -0.14)
                spd = (135.0 if crit else 92.0) * (0.68 + 0.48 * ((i * 7) % 5) / 4.0)
                if dmg_type == "mag":
                    col = (245, 225, 255) if i % 2 == 0 else PURPLE
                elif crit:
                    col = (255, 248, 210) if i % 3 == 0 else ((255, 195, 95) if i % 3 == 1 else (255, 115, 105))
                else:
                    col = (255, 248, 220) if i % 2 == 0 else GOLD
                sparks.append({"ang": ang, "spd": spd, "len": 9 if crit else 6, "color": col})
        elif kind == "heal":
            for i in range(8):
                ang = -math.pi / 2 + ((i / 7.0) - 0.5) * 1.6
                sparks.append({"ang": ang, "spd": 48.0 + (i % 3) * 16.0, "len": 4, "color": GREEN})

        self.hit_vfx.append(
            {
                "kind": kind,
                "dmg_type": dmg_type,
                "crit": crit,
                "x": gx,
                "y": gy,
                "dx": dx,
                "dy": dy,
                "elapsed": 0.0,
                "duration": 0.32 if crit else 0.24,
                "sparks": sparks,
            }
        )

    def _trigger_anim_impact(self, ev: dict) -> None:
        assert self.battle is not None
        k = ev["kind"]
        if k == "attack":
            crit = bool(ev.get("crit"))
            tag = ev.get("strike_tag", "normal")
            tag_pfx = "反击 " if tag == "counter" else ("追击 " if tag == "followup" else "")
            t_u = self.battle.unit(ev["target"])
            tx, ty = self.visual_pos.get(t_u.uid, (float(t_u.x), float(t_u.y)))
            dx, dy = self._attack_direction(ev.get("uid"), t_u.uid)
            self.art.sound("crit" if crit else "hit")
            txt = tag_pfx + ("必杀! " if crit else "") + f"-{ev['damage']}"
            self.callouts.append(
                {
                    "x": tx,
                    "y": ty,
                    "text": txt,
                    "color": "gold" if crit else ("blue" if tag == "followup" else "red"),
                    "ttl": 1.25 if crit else 1.1,
                    "max_ttl": 1.25 if crit else 1.1,
                    "size": 19 if crit else 15,
                }
            )
            self._apply_visual_hp(t_u.uid, ev["hp"])
            self._trigger_hit_react(t_u.uid, ev.get("uid"), crit=crit, kind="hit")
            self._spawn_hit_vfx(tx, ty, dx, dy, dmg_type=ev.get("dmg_type", "phys"), crit=crit, kind="hit")
            self.hitstop_timer = max(self.hitstop_timer, self._hitstop_duration(crit))
            self._trigger_shake(6.5 if crit else 3.2, 0.18 if crit else 0.12)
        elif k == "dodge":
            t_u = self.battle.unit(ev["uid"])
            tag = ev.get("strike_tag", "normal")
            tag_pfx = "反击 " if tag == "counter" else ("追击 " if tag == "followup" else "")
            tx, ty = self.visual_pos.get(t_u.uid, (float(t_u.x), float(t_u.y)))
            self.art.sound("dodge")
            self.callouts.append(
                {
                    "x": tx,
                    "y": ty,
                    "text": f"{tag_pfx}MISS",
                    "color": "blue",
                    "ttl": 1.05,
                    "max_ttl": 1.05,
                    "size": 15,
                }
            )
            self._trigger_hit_react(t_u.uid, ev.get("attacker"), crit=False, kind="dodge")
        elif k == "heal":
            t_u = self.battle.unit(ev["target"])
            tx, ty = self.visual_pos.get(t_u.uid, (float(t_u.x), float(t_u.y)))
            self.art.sound("heal")
            self.callouts.append(
                {
                    "x": tx,
                    "y": ty,
                    "text": f"+{ev['amount']}",
                    "color": "green",
                    "ttl": 1.1,
                    "max_ttl": 1.1,
                    "size": 16,
                }
            )
            self._apply_visual_hp(t_u.uid, ev["hp"])
            self._spawn_hit_vfx(tx, ty, 0.0, -1.0, dmg_type="heal", crit=False, kind="heal")
        elif k == "stun":
            t_u = self.battle.unit(ev["uid"])
            tx, ty = self.visual_pos.get(t_u.uid, (float(t_u.x), float(t_u.y)))
            self.art.sound("stun")
            self.callouts.append(
                {
                    "x": tx,
                    "y": ty,
                    "text": f"撞墙眩晕! -{ev['damage']}",
                    "color": "gold",
                    "ttl": 1.4,
                    "max_ttl": 1.4,
                    "size": 17,
                }
            )
            self._apply_visual_hp(t_u.uid, ev["hp"])
            self._trigger_hit_react(t_u.uid, None, crit=False, kind="hit")
            self._trigger_shake(4.2, 0.14)

    def _advance_combat_fx(self, dt: float) -> None:
        if dt <= 0.0:
            return
        for c in list(self.callouts):
            c["ttl"] -= dt
            if c["ttl"] <= 0:
                self.callouts.remove(c)

        for uid in list(self.hit_reacts):
            hr = self.hit_reacts[uid]
            hr["elapsed"] += dt
            if hr["elapsed"] >= hr["duration"]:
                del self.hit_reacts[uid]

        for fx in list(self.hit_vfx):
            fx["elapsed"] += dt
            if fx["elapsed"] >= fx["duration"]:
                self.hit_vfx.remove(fx)

        if self.battle:
            trail_dt = dt * max(1.0, self.speed * 0.75)
            for u in self.battle.units:
                uid = u.uid
                cur_hp = float(self.visual_hp.get(uid, u.hp))
                trail_hp = self.hp_trails.get(uid, cur_hp)
                if trail_hp <= cur_hp:
                    self.hp_trails[uid] = cur_hp
                    self.hp_trail_hold[uid] = 0.0
                    continue
                hold = self.hp_trail_hold.get(uid, 0.0)
                if hold > 0.0:
                    self.hp_trail_hold[uid] = max(0.0, hold - trail_dt)
                else:
                    drain_rate = max(u.max_hp * 0.85, 14.0)
                    self.hp_trails[uid] = max(cur_hp, trail_hp - drain_rate * trail_dt)

    def unit_hit_feedback(self, uid: str) -> tuple[float, float, float, tuple[int, int, int], float]:
        """Return (off_x, off_y, flash_intensity, flash_color, alpha_scale) for procedural hit/dodge reaction."""
        hr = self.hit_reacts.get(uid)
        if not hr:
            return 0.0, 0.0, 0.0, (255, 255, 255), 1.0
        elapsed = hr["elapsed"]
        dur = max(1e-4, hr["duration"])
        u = min(1.0, elapsed / dur)
        dx, dy = hr["dir_x"], hr["dir_y"]

        if hr["kind"] == "dodge":
            slide = math.sin(u * math.pi) * hr["knock_px"]
            alpha = 0.74 + 0.26 * abs(1.0 - 2.0 * u)
            return dx * slide, dy * slide, 0.0, (255, 255, 255), alpha

        # Hit knockback + elastic return (immediate impulse at elapsed == 0 for crisp hitstop freeze)
        if u < 0.22:
            t = u / 0.22
            knock = hr["knock_px"] * (0.68 + 0.32 * (1.0 - (1.0 - t) ** 2))
        else:
            t = (u - 0.22) / 0.78
            knock = hr["knock_px"] * ((1.0 - t) ** 2) * math.cos(t * math.pi * 0.65)

        shake_x = 0.0
        shake_y = 0.0
        if u < 0.72:
            decay = 1.0 - u / 0.72
            osc = math.cos(elapsed * 115.0) * hr["shake_px"] * decay
            # Orthogonal jitter + slight horizontal rattle
            shake_x = (-dy * 0.7 + 0.45) * osc
            shake_y = (dx * 0.7) * osc

        flash_dur = hr["flash_dur"]
        flash_int = 0.0
        flash_col = (255, 255, 255)
        if flash_dur > 0.0 and elapsed < flash_dur:
            fu = elapsed / flash_dur
            flash_int = max(0.0, 1.0 - fu * fu)
            if hr["crit"]:
                flash_col = (255, 246, 206) if fu < 0.42 else (255, 136, 108)

        return dx * knock + shake_x, dy * knock + shake_y, flash_int, flash_col, 1.0

    def board_shake_offset(self) -> tuple[int, int]:
        if self.shake_timer <= 0.0 or self.shake_duration <= 0.0:
            return 0, 0
        ratio = max(0.0, min(1.0, self.shake_timer / self.shake_duration))
        amp = self.shake_amp * ratio
        sx = int(round(math.cos(self.elapsed * 92.0) * amp))
        sy = int(round(math.sin(self.elapsed * 118.0) * amp * 0.7))
        return sx, sy

    def _open_levelup_modal(self, ev: dict) -> None:
        if not self.battle:
            return
        uid = ev["uid"]
        self._set_visual_hp_immediate(uid, ev.get("hp", self.battle.unit(uid).hp))
        self.levelup_modal = {
            "uid": uid,
            "old_level": ev.get("old_level", max(1, ev.get("level", 2) - 1)),
            "new_level": ev.get("level", self.battle.unit(uid).level),
            "before": dict(ev.get("before", {})),
            "gains": dict(ev.get("gains", {})),
        }

    def _close_levelup_modal(self) -> None:
        if self.levelup_modal is not None:
            self.levelup_modal = None
            self.art.sound("click")

    def current_level(self) -> dict:
        return TUTORIAL_LEVELS[self.tutorial_idx] if self.mode == "tutorial" else LEVELS[self.stage_idx]

    def current_formations(self) -> dict[int, list[list[int]]]:
        return self.tutorial_formations if self.mode == "tutorial" else self.formations

    def current_alt_skills(self) -> dict[str, bool]:
        return self.tutorial_alt_skills if self.mode == "tutorial" else self.alt_skills

    def load_stage(self, idx: int, auto_start: bool = False) -> None:
        self.mode = "campaign"
        self.stage_idx = max(0, min(len(LEVELS) - 1, idx))
        lvl = LEVELS[self.stage_idx]
        validate_level(lvl)
        self.scene = "battle"
        self.submode = "prep"
        self.bottom_tab = "overview"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
        self._clear_combat_fx()
        self.callouts.clear()
        self.active_uid = None
        self.selected_uid = "p0"
        self.rebuild_battle()
        self.msg("战前布阵：左键点击选中，按住拖拽到空地或友军处互换，SPACE 开始推演")
        if auto_start:
            self.start_auto()

    def load_tutorial(self, idx: int, auto_start: bool = False) -> None:
        self.mode = "tutorial"
        self.tutorial_idx = max(0, min(len(TUTORIAL_LEVELS) - 1, idx))
        lvl = TUTORIAL_LEVELS[self.tutorial_idx]
        validate_level(lvl)
        self.tutorial_alt_skills = {job: False for job in ALLY_ROSTER_ORDER}
        self.scene = "battle"
        self.submode = "prep"
        self.bottom_tab = "overview"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
        self._clear_combat_fx()
        self.callouts.clear()
        self.active_uid = None
        self.selected_uid = "p0"
        self.rebuild_battle()
        code = lvl.get("code", f"T{lvl['id']}")
        self.msg(f"教学关 {code}：拖拽调整站位，SPACE 开始推演")
        if auto_start:
            self.start_auto()

    def rebuild_battle(self) -> None:
        lvl = self.current_level()
        self.battle = Battle(
            lvl,
            placements=self.current_formations()[lvl["id"]],
            alt_skills=self.current_alt_skills(),
            seed=2026 + lvl["id"],
            unit_progress=(self.roster_progress if self.mode == "campaign" else None),
        )
        self.visual_hp = {u.uid: u.hp for u in self.battle.units}
        self.hp_trails = {u.uid: float(u.hp) for u in self.battle.units}
        self.hp_trail_hold = {u.uid: 0.0 for u in self.battle.units}
        self.visual_pos = {u.uid: (float(u.x), float(u.y)) for u in self.battle.units}
        self._clear_combat_fx()
        self.preview_data = self.battle.preview_first_round()

    def reset_formation(self) -> None:
        lvl = self.current_level()
        self.current_formations()[lvl["id"]] = copy.deepcopy(lvl["default_starts"])
        self.submode = "prep"
        self.bottom_tab = "overview"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
        self._clear_combat_fx()
        self.active_uid = None
        self.rebuild_battle()
        self.msg("已重置为初始阵型")

    def back_to_prep(self) -> None:
        self.submode = "prep"
        self.bottom_tab = "overview"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
        self._clear_combat_fx()
        self.callouts.clear()
        self.active_uid = None
        self.rebuild_battle()
        self.msg("已回到战前重排（保留当前阵型）")

    def start_auto(self) -> None:
        if not self.battle:
            return
        self._cancel_drag()
        self.levelup_modal = None
        self.rebuild_battle()
        self.submode = "auto"
        self.bottom_tab = "log"
        self.paused = False
        self.step_wait = 0.1
        self.art.sound("phase")
        self.msg("推演开始！SPACE 暂停 · F 切换倍速 · R 回到战前")

    def set_alt_skill(self, job: str, enabled: bool) -> None:
        if not self.battle or not self.battle.allow_alt_skills or self.submode != "prep":
            return
        alt = CLASSES.get(job, {}).get("alt_skill")
        if not alt:
            return
        alt_map = self.current_alt_skills()
        new_val = bool(enabled)
        if alt_map.get(job, False) == new_val:
            return
        alt_map[job] = new_val
        self.rebuild_battle()
        self.art.sound("click")
        unit_name = next((u.name for u in self.battle.units if u.team == "player" and u.job == job), CLASSES[job]["name"])
        action_txt = "装上" if new_val else "卸下"
        self.msg(f"已为 {unit_name} {action_txt}【{alt['name']}】")

    def toggle_alt_skill(self) -> None:
        if not self.battle or not self.battle.allow_alt_skills or self.submode != "prep" or not self.selected_uid:
            return
        u = self.battle.unit(self.selected_uid)
        if u.team != "player" or not CLASSES[u.job].get("alt_skill"):
            return
        alt_map = self.current_alt_skills()
        self.set_alt_skill(u.job, not alt_map.get(u.job, False))

    def step_once(self) -> None:
        if not self.battle or self.battle.result or self.animations or self.current_anim:
            return
        self.battle.step_next()
        self._collect_events()

    def _collect_events(self) -> None:
        if not self.battle:
            return
        self.animations.extend(self.battle.events)
        self.battle.events.clear()

    def handle(self, event: pg.event.Event) -> None:
        if event.type == pg.QUIT:
            self.running = False
            return

        if self.levelup_modal is not None:
            if event.type == pg.KEYDOWN and event.key in (pg.K_SPACE, pg.K_RETURN, pg.K_ESCAPE):
                self._close_levelup_modal()
            elif event.type == pg.MOUSEBUTTONDOWN and event.button == 1:
                self._close_levelup_modal()
            return

        if event.type == pg.KEYDOWN:
            if event.key == pg.K_F1:
                self.help = not self.help
                return
            if self.help:
                self.help = False
                return
            if event.key == pg.K_m:
                self.art.muted = not self.art.muted
            elif event.key == pg.K_ESCAPE:
                self._cancel_drag()
                if self.scene == "battle":
                    self.scene = "title"
                elif self.scene == "select":
                    self.scene = "title"
            elif self.scene == "battle":
                if event.key == pg.K_SPACE:
                    if self.submode == "prep":
                        self.start_auto()
                    elif not self.battle.result:
                        self.paused = not self.paused
                elif event.key == pg.K_v and self.submode == "prep":
                    self.show_preview = not self.show_preview
                elif event.key == pg.K_r:
                    if self.submode == "auto":
                        self.back_to_prep()
                    else:
                        self.reset_formation()
                elif event.key == pg.K_f and self.submode == "auto":
                    self.speed = {1: 2, 2: 4, 4: 1}[self.speed]
                elif event.key == pg.K_n and self.submode == "auto":
                    self.paused = True
                    self.step_once()

        if event.type == pg.MOUSEBUTTONDOWN and event.button == 1:
            if self.help:
                self.help = False
                return
            ev_pos = getattr(event, "pos", None)
            for rect, action, enabled in reversed(self.buttons):
                if rect.collidepoint(self.mouse(ev_pos)):
                    if enabled:
                        self.art.sound("click")
                        action()
                    return
            pos = self.grid_mouse(ev_pos)
            if self.scene == "battle" and pos and self.battle:
                self._map_mouse_down(pos, ev_pos)

        if event.type == pg.MOUSEBUTTONDOWN and event.button == 3:
            if self.drag_uid:
                self._cancel_drag()

        if event.type == pg.MOUSEMOTION and self.scene == "battle":
            ev_pos = getattr(event, "pos", None)
            self.hover = self.grid_mouse(ev_pos)
            if self.drag_uid and not self.drag_active and self.drag_start_px:
                mx, my = self.mouse(ev_pos)
                sx, sy = self.drag_start_px
                if math.hypot(mx - sx, my - sy) >= 6:
                    self.drag_active = True

        if event.type == pg.MOUSEBUTTONUP and event.button == 1:
            if self.drag_uid:
                self._map_mouse_up(getattr(event, "pos", None))

    def _map_mouse_down(self, pos: tuple[int, int], raw_pos: tuple[int, int] | None = None) -> None:
        assert self.battle is not None
        clicked = self.battle.at(pos[0], pos[1])
        if self.submode == "prep":
            if clicked:
                self.selected_uid = clicked.uid
                self.art.sound("click")
                if clicked.team == "player":
                    self.drag_uid = clicked.uid
                    self.drag_origin = pos
                    self.drag_start_px = self.mouse(raw_pos)
                    self.drag_hold_time = 0.0
                    self.drag_active = False
        else:
            if clicked:
                self.selected_uid = clicked.uid

    def _map_mouse_up(self, raw_pos: tuple[int, int] | None = None) -> None:
        uid = self.drag_uid
        origin = self.drag_origin
        was_active = self.drag_active
        self._cancel_drag()
        if not uid or not was_active or not self.battle or self.submode != "prep":
            return
        drop_pos = self.grid_mouse(raw_pos)
        if (
            drop_pos is None
            or drop_pos == origin
            or not (0 <= drop_pos[0] < 4 and 0 <= drop_pos[1] < MAP_H)
            or self.battle.tile(drop_pos[0], drop_pos[1]) == "#"
        ):
            return
        lvl_id = self.current_level()["id"]
        starts = self.current_formations()[lvl_id]
        idx_a = int(uid[1:])
        occupant = self.battle.at(drop_pos[0], drop_pos[1])
        if occupant and occupant.team == "player" and occupant.uid != uid:
            idx_b = int(occupant.uid[1:])
            starts[idx_a], starts[idx_b] = starts[idx_b], starts[idx_a]
        else:
            starts[idx_a] = [drop_pos[0], drop_pos[1]]
        self.rebuild_battle()
        self.selected_uid = uid
        self.art.sound("click")

    def update(self, dt: float) -> None:
        self.elapsed += dt
        self.notice_time = max(0.0, self.notice_time - dt)

        if self.scene != "battle" or not self.battle:
            self._advance_combat_fx(dt)
            return

        if self.submode == "prep":
            self._advance_combat_fx(dt)
            if self.drag_uid and not self.drag_active and pg.mouse.get_pressed()[0]:
                self.drag_hold_time += dt
                if self.drag_hold_time >= 0.14:
                    self.drag_active = True
            return

        if self.levelup_modal is not None:
            return

        if self.shake_timer > 0.0:
            self.shake_timer = max(0.0, self.shake_timer - dt)

        # Hitstop freezes combat animation & trail/reaction playback at the impact frame
        if self.hitstop_timer > 0.0:
            if dt < self.hitstop_timer:
                self.hitstop_timer -= dt
                return
            dt -= self.hitstop_timer
            self.hitstop_timer = 0.0

        self._advance_combat_fx(dt)

        while self.current_anim is None and self.animations:
            ev = self.animations.pop(0)
            k = ev["kind"]
            if k == "unit_activate":
                self.active_uid = ev["uid"]
                continue
            if k == "callout":
                self.callouts.append({"x": ev["x"], "y": ev["y"], "text": ev["text"], "color": ev["color"], "ttl": 1.3, "max_ttl": 1.3, "size": 16})
                continue
            if k == "hp_sync":
                old_hp = self.visual_hp.get(ev["uid"], ev["hp"])
                self._apply_visual_hp(ev["uid"], ev["hp"])
                if ev["hp"] < old_hp:
                    self._trigger_hit_react(ev["uid"], None, crit=False, kind="hit")
                continue
            if k == "exp_gain":
                u = self.battle.unit(ev["uid"])
                vx, vy = self.visual_pos.get(ev["uid"], (u.x, u.y))
                self.callouts.append({"x": vx, "y": vy, "text": f"EXP+{ev['amount']}", "color": "blue", "ttl": 0.9, "max_ttl": 0.9, "size": 15})
                continue
            if k in ("terrain_change", "ko"):
                continue
            if k == "level_up":
                self.art.sound("levelup")
                u = self.battle.unit(ev["uid"])
                vx, vy = self.visual_pos.get(ev["uid"], (u.x, u.y))
                self.callouts.append({"x": vx, "y": vy, "text": "LEVEL UP!", "color": "gold", "ttl": 1.4, "max_ttl": 1.4, "size": 17})
                self._open_levelup_modal(ev)
                return

            self.current_anim = ev
            self.anim_time = 0.0
            self.anim_impacted = False
            if k == "skill":
                self.art.sound("freeze")
            elif k == "battle_end":
                if ev["result"] == "victory":
                    self.art.sound("victory")
                else:
                    self.art.sound("defeat")
            break

        if self.current_anim:
            ev = self.current_anim
            k = ev["kind"]
            durs = {
                "move": max(0.18, (len(ev.get("path", [])) - 1) * 0.18),
                "attack": self.ATTACK_DUR,
                "heal": self.HEAL_DUR,
                "dodge": self.DODGE_DUR,
                "skill": 0.52,
                "stun": self.STUN_DUR,
                "knockback": 0.25,
                "reaction": 0.35,
                "swap": 0.35,
                "round_start": 0.45,
                "battle_end": 0.30,
            }
            triggers = {
                "attack": self.ATTACK_HIT_TIME,
                "dodge": self.DODGE_TRIGGER_TIME,
                "heal": self.HEAL_TRIGGER_TIME,
                "stun": self.STUN_TRIGGER_TIME,
            }
            dur = durs.get(k, 0.3)
            trigger_t = triggers.get(k)
            next_time = self.anim_time + dt * self.speed

            if trigger_t is not None and not self.anim_impacted and next_time >= trigger_t:
                self.anim_time = trigger_t
                self.anim_impacted = True
                self._trigger_anim_impact(ev)
                if self.hitstop_timer > 0.0:
                    rem_dt = max(0.0, (next_time - trigger_t) / max(1, self.speed))
                    if rem_dt < self.hitstop_timer:
                        self.hitstop_timer -= rem_dt
                        return
                    rem_dt -= self.hitstop_timer
                    self.hitstop_timer = 0.0
                    self._advance_combat_fx(rem_dt)
                    next_time = trigger_t + rem_dt * self.speed
                self.anim_time = next_time
            else:
                self.anim_time = next_time

            if self.anim_time >= dur:
                if trigger_t is not None and not self.anim_impacted:
                    self.anim_impacted = True
                    self._trigger_anim_impact(ev)
                if k == "move":
                    end_p = ev["path"][-1]
                    self.visual_pos[ev["uid"]] = (float(end_p[0]), float(end_p[1]))
                elif k in ("knockback", "reaction"):
                    end_p = ev["to_pos"]
                    self.visual_pos[ev["uid"]] = (float(end_p[0]), float(end_p[1]))
                elif k == "swap":
                    self.visual_pos[ev["uid_a"]] = (float(ev["pos_a"][0]), float(ev["pos_a"][1]))
                    self.visual_pos[ev["uid_b"]] = (float(ev["pos_b"][0]), float(ev["pos_b"][1]))
                elif k in ("attack", "stun", "heal"):
                    tid = ev.get("target") or ev.get("uid")
                    if self.visual_hp.get(tid) != ev["hp"]:
                        self._apply_visual_hp(tid, ev["hp"])
                elif k == "battle_end" and ev["result"] == "victory":
                    lvl_id = self.current_level()["id"]
                    if self.mode == "campaign":
                        self._commit_battle_progress()
                        self.cleared_stages.add(lvl_id)
                    else:
                        self.cleared_tutorials.add(lvl_id)
                self.current_anim = None
                self.anim_impacted = False
            return

        for u in self.battle.units:
            if self.visual_hp.get(u.uid) != u.hp:
                self._apply_visual_hp(u.uid, u.hp)
        self.visual_pos = {u.uid: (float(u.x), float(u.y)) for u in self.battle.units}
        if not self.paused and not self.battle.result:
            self.step_wait -= dt * self.speed
            if self.step_wait <= 0:
                self.step_once()
                self.step_wait = 0.08

    def draw_title(self) -> None:
        self.art.panel(self.screen, (48, 44, 1184, 732), (20, 30, 44), GOLD)
        self.art.text(self.screen, "S U I Y U A N   ·   M I C R O - T A C T I C S", (90, 76), 15, GOLD)
        self.art.text_outlined(self.screen, "随缘 · 微战棋像素 Demo", (88, 106), 44, INK, (14, 20, 30))
        self.art.wrap(
            self.screen,
            "8 关新手教学（机制渐进解锁） + 5 关后期实战（全技能 5v5 明牌推演）\n我方：狂战先锋 / 元素法师 / 战地牧师 / 突击骑兵 / 神射手   |   敌方新增：重甲步兵 / 暗影刺客",
            (90, 168),
            920,
            17,
            MUTED,
            26,
        )

        # Static 5-hero showcase
        for i, job in enumerate(ALLY_ROSTER_ORDER):
            sk = CLASSES[job]["sprite_ally"]
            x = 100 + i * 228
            self.art.panel(self.screen, (x, 240, 168, 148), (28, 42, 58), (64, 86, 108))
            self.screen.blit(self.art.sprite(sk, 0, 84), (x + 42, 246))
            self.art.text(self.screen, CLASSES[job]["name"], (x + 84, 342), 16, GOLD, True)
            self.art.text(self.screen, WEAPONS[CLASSES[job]["weapon_ally"]]["name"], (x + 84, 368), 13, MUTED, True)

        # Tutorial roadmap (T1-T8)
        self.art.text(self.screen, "新手教学篇（T1–T8 · 机制渐进解锁）", (90, 408), 19, GOLD)
        for i, lvl in enumerate(TUTORIAL_LEVELS):
            bx = 90 + i * 136
            cleared = lvl["id"] in self.cleared_tutorials
            self.art.panel(self.screen, (bx, 438, 126, 62), (26, 38, 52), GREEN if cleared else (58, 74, 88))
            code = lvl.get("code", f"T{lvl['id']}")
            self.art.text(self.screen, f"{code} · {lvl['terrain_tag']}", (bx + 10, 446), 14, GOLD)
            if cleared:
                self._draw_check(bx + 104, 449, 11, GREEN)
            short_name = lvl["name"].split("·")[-1].strip()
            self.art.text(self.screen, short_name, (bx + 10, 472), 13, INK)

        # Campaign roadmap (1-5)
        self.art.text(self.screen, "后期实战篇（原 1–5 关 · 全技能 5v5）", (90, 518), 19, GOLD)
        for i, lvl in enumerate(LEVELS):
            bx = 90 + i * 218
            cleared = lvl["id"] in self.cleared_stages
            self.art.panel(self.screen, (bx, 548, 206, 74), (26, 38, 52), GREEN if cleared else (58, 74, 88))
            self.art.text(self.screen, f"第 {lvl['id']} 关 · {lvl['terrain_tag']}", (bx + 12, 558), 16, GOLD)
            short_name = lvl["name"].split("·")[-1].strip()
            self.art.text(self.screen, short_name, (bx + 12, 588), 14, INK)
            if cleared:
                r_clr = self.art.text(self.screen, "已通关", (bx + 132, 588), 13, GREEN)
                self._draw_check(r_clr.right + 4, 591, 10, GREEN)

        self.button("开始新手教学（T1–T8）", (90, 656, 300, 56), lambda: self.load_tutorial(0), True, True)
        self.button("后期实战（原 5 关）", (410, 656, 280, 56), lambda: self.load_stage(0), True)
        self.button("自由选关", (710, 656, 220, 56), lambda: setattr(self, "scene", "select"), True)
        self.button("规则说明 (F1)", (950, 656, 240, 56), lambda: setattr(self, "help", True), True)
        self.art.text(self.screen, "PYTHON 3.12 + PYGAME 2.6 · 100% 离线可玩", (90, 736), 14, MUTED)

    def draw_select(self) -> None:
        self.art.panel(self.screen, (56, 36, 1168, 748), (20, 30, 44), GOLD)
        self.art.text(self.screen, "自由选关（新手教学 T1–T8  ·  后期实战 1–5 关）", (96, 62), 28, GOLD)

        # Top section: Tutorial T1-T8 (2x4 grid)
        self.art.text(self.screen, "新手教学篇（T1–T8 · 机制渐进解锁）", (96, 110), 20, GOLD)
        cw, ch, gx, gy = 260, 116, 16, 14
        for i, lvl in enumerate(TUTORIAL_LEVELS):
            col = i % 4
            row = i // 4
            cx = 96 + col * (cw + gx)
            cy = 142 + row * (ch + gy)
            rect = pg.Rect(cx, cy, cw, ch)
            hover = rect.collidepoint(self.mouse())
            cleared = lvl["id"] in self.cleared_tutorials
            border = GOLD if hover else (GREEN if cleared else (64, 84, 102))
            self.art.panel(self.screen, rect, (34, 50, 68) if hover else (28, 42, 58), border)
            code = lvl.get("code", f"T{lvl['id']}")
            self.art.text(self.screen, f"{code} · {lvl['terrain_tag']}", (cx + 14, cy + 10), 17, GOLD)
            if cleared:
                r_clr = self.art.text(self.screen, "已通关", (cx + cw - 70, cy + 13), 13, GREEN)
                self._draw_check(r_clr.right + 4, cy + 16, 10, GREEN)
            short_name = lvl["name"].split("·")[-1].strip()
            self.art.text(self.screen, short_name, (cx + 14, cy + 40), 18, INK)
            tags = [f"{len(lvl.get('ally_roster', ALLY_ROSTER_ORDER))}v{len(lvl['enemies'])}"]
            if not lvl.get("unlocked_skills"):
                tags.append("白板")
            if lvl.get("allow_pp"):
                tags.append("PP")
            if lvl.get("allow_alt_skills"):
                tags.append("备选")
            if lvl.get("allow_ult"):
                tags.append("奥义")
            self.art.text(self.screen, " · ".join(tags), (cx + 14, cy + 82), 13, MUTED)
            action = lambda idx=i: self.load_tutorial(idx)
            self.buttons.append((rect, action, True))
            self.button("进入", (cx + cw - 82, cy + 76, 68, 28), action, True, hover, font_size=14)

        # Bottom section: Campaign 1-5 (5 compact rows)
        self.art.text(self.screen, "后期实战篇（原 1–5 关 · 全技能 5v5）", (96, 412), 20, GOLD)
        rh, rgap = 46, 7
        for i, lvl in enumerate(LEVELS):
            ry = 444 + i * (rh + rgap)
            cleared = lvl["id"] in self.cleared_stages
            self.art.panel(self.screen, (96, ry, 1088, rh), (28, 42, 58), GREEN if cleared else (64, 84, 102))
            self.art.text(self.screen, f"{lvl['name']}  [{lvl['terrain_tag']}]", (116, ry + 11), 18, GOLD)
            sub_font = self.art.font(13)
            sub_max_w = 450
            sub_txt = lvl["subtitle"]
            while sub_txt and sub_font.size(sub_txt)[0] > sub_max_w:
                sub_txt = sub_txt[:-1]
            if sub_txt != lvl["subtitle"]:
                sub_txt = sub_txt[:-1] + "…"
            self.art.text(self.screen, sub_txt, (478, ry + 14), 13, MUTED)
            if cleared:
                r_clr = self.art.text(self.screen, "已通关", (960, ry + 14), 13, GREEN)
                self._draw_check(r_clr.right + 4, ry + 17, 10, GREEN)
            self.button("进入关卡", (1046, ry + 6, 126, 34), lambda idx=i: self.load_stage(idx), True, True, font_size=15)

        self.button("返回标题 (ESC)", (96, 720, 220, 44), lambda: setattr(self, "scene", "title"))

    def unit_render_state(self, u) -> tuple[float, float, int, bool]:
        """Return (px, py, frame, flip) using visual_pos, staged Move -> Action frames, and hit/dodge offsets."""
        assert self.battle is not None
        vx, vy = self.visual_pos.get(u.uid, (float(u.x), float(u.y)))
        px = MAP_X + vx * CELL + CELL / 2
        py = MAP_Y + vy * CELL + CELL / 2
        frame = 0
        flip = u.team == "enemy"
        ev = self.current_anim
        if ev:
            k = ev["kind"]
            if k == "move" and ev["uid"] == u.uid:
                path = ev["path"]
                prog = min(len(path) - 1, self.anim_time / 0.18)
                i = min(int(prog), len(path) - 1)
                j = min(i + 1, len(path) - 1)
                a, c = cell_center(path[i]), cell_center(path[j])
                t = prog - i
                px, py = a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t
                frame = (1, 0, 3, 0)[int(self.anim_time * 10) % 4]
                if a[0] != c[0]:
                    flip = c[0] < a[0]
            elif k in ("knockback", "reaction") and ev["uid"] == u.uid:
                dur = 0.25 if k == "knockback" else 0.35
                t = min(1.0, self.anim_time / dur)
                a, c = cell_center(ev["from_pos"]), cell_center(ev["to_pos"])
                px, py = a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t
                frame = 1
            elif k == "swap" and u.uid in (ev["uid_a"], ev["uid_b"]):
                t = min(1.0, self.anim_time / 0.35)
                src, dst = (ev["pos_b"], ev["pos_a"]) if u.uid == ev["uid_a"] else (ev["pos_a"], ev["pos_b"])
                a, c = cell_center(src), cell_center(dst)
                px, py = a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t
                frame = 1
            elif k == "attack" and ev["uid"] == u.uid:
                p = min(1.0, self.anim_time / self.ATTACK_DUR)
                frame = 1 if p < 0.20 else (2 if p < 0.78 else 3)
                t_u = self.battle.unit(ev["target"])
                tx, ty = self.visual_pos.get(ev["target"], (float(t_u.x), float(t_u.y)))
                if tx != vx:
                    flip = tx < vx
                dx, dy = tx - vx, ty - vy
                norm = math.hypot(dx, dy)
                if norm > 1e-5:
                    dx, dy = dx / norm, dy / norm
                    t_cur = min(self.anim_time, self.ATTACK_DUR)
                    if t_cur < 0.06:
                        lunge = -4.0 * (t_cur / 0.06)
                    elif t_cur <= self.ATTACK_HIT_TIME:
                        u_l = (t_cur - 0.06) / max(1e-4, self.ATTACK_HIT_TIME - 0.06)
                        lunge = -4.0 + 19.0 * (1.0 - (1.0 - u_l) ** 2)
                    else:
                        u_r = (t_cur - self.ATTACK_HIT_TIME) / max(1e-4, self.ATTACK_DUR - self.ATTACK_HIT_TIME)
                        lunge = 15.0 * ((1.0 - u_r) ** 2)
                    px += dx * lunge
                    py += dy * lunge
            elif k == "dodge" and ev.get("attacker") == u.uid:
                p = min(1.0, self.anim_time / self.DODGE_DUR)
                frame = 1 if p < 0.20 else (2 if p < 0.75 else 3)
                t_u = self.battle.unit(ev["uid"])
                tx, ty = self.visual_pos.get(ev["uid"], (float(t_u.x), float(t_u.y)))
                if tx != vx:
                    flip = tx < vx
                dx, dy = tx - vx, ty - vy
                norm = math.hypot(dx, dy)
                if norm > 1e-5:
                    dx, dy = dx / norm, dy / norm
                    t_cur = min(self.anim_time, self.DODGE_DUR)
                    if t_cur <= self.DODGE_TRIGGER_TIME:
                        u_l = t_cur / max(1e-4, self.DODGE_TRIGGER_TIME)
                        lunge = 12.0 * (1.0 - (1.0 - u_l) ** 2)
                    else:
                        u_r = (t_cur - self.DODGE_TRIGGER_TIME) / max(1e-4, self.DODGE_DUR - self.DODGE_TRIGGER_TIME)
                        lunge = 12.0 * ((1.0 - u_r) ** 2)
                    px += dx * lunge
                    py += dy * lunge
            elif k == "heal" and ev["uid"] == u.uid:
                p = min(1.0, self.anim_time / self.HEAL_DUR)
                frame = 1 if p < 0.20 else (2 if p < 0.78 else 3)
                tx, _ = self.visual_pos.get(ev["target"], (float(self.battle.unit(ev["target"]).x), float(self.battle.unit(ev["target"]).y)))
                if tx != vx:
                    flip = tx < vx
            elif k == "skill" and ev["uid"] == u.uid:
                p = min(1.0, self.anim_time / 0.52)
                frame = 1 if p < 0.20 else (2 if p < 0.78 else 3)

        off_x, off_y, _, _, _ = self.unit_hit_feedback(u.uid)
        px += off_x
        py += off_y
        return px, py, frame, flip

    def _unit_tag(self, u) -> str:
        if u.weapon in ("sword", "axe", "lance"):
            return f"{u.short}·{WEAPONS[u.weapon]['name'][-1]}"
        return u.short

    def _short_name(self, u) -> str:
        if u.team == "player":
            return u.name.split("·")[-1]
        raw = u.name.replace("敌·", "")
        digits = "".join(ch for ch in raw if ch.isdigit())
        base = "".join(ch for ch in raw if not ch.isdigit())
        short_map = {
            "重甲步兵": "重甲",
            "狂战先锋": "狂战",
            "突击骑兵": "骑兵",
            "神射手": "射手",
            "元素法师": "法师",
            "战地牧师": "牧师",
            "暗影刺客": "刺客",
        }
        return f"{short_map.get(base, base[:2])}{digits}"

    def _draw_pill(self, text: str, x: int, y: int, fg=INK, bg=(12, 18, 28, 210), border=None, font_size: int = 10, pad_x: int = 4, height: int = 15, right_align: bool = False) -> pg.Rect:
        f = self.art.font(font_size)
        tw = f.size(text)[0]
        w = tw + pad_x * 2
        rx = x - w if right_align else x
        surf = pg.Surface((w, height), pg.SRCALPHA)
        surf.fill(bg)
        if border is not None:
            pg.draw.rect(surf, border, (0, 0, w, height), 1, border_radius=3)
        self.screen.blit(surf, (rx, y))
        img = f.render(text, True, fg)
        self.screen.blit(img, img.get_rect(center=(rx + w // 2, y + height // 2)))
        return pg.Rect(rx, y, w, height)

    def draw_battle(self) -> None:
        b = self.battle
        assert b is not None
        lvl = self.current_level()
        is_tut = self.mode == "tutorial"
        lvl_code = lvl.get("code", f"T{lvl['id']}")

        # Header
        hdr_tag = f"随缘 · 微战棋   |   新手教学 · {lvl_code}/8" if is_tut else f"随缘 · 微战棋   |   第 {lvl['id']}/5 关"
        self.art.text(self.screen, hdr_tag, (40, 14), 15, GOLD)
        self.art.text(self.screen, lvl["name"], (40, 36), 27, INK)
        if self.submode == "auto" and self.active_uid:
            act_u = b.unit(self.active_uid)
            act_col = BLUE if act_u.team == "player" else RED
            act_bg = (22, 42, 58) if act_u.team == "player" else (52, 26, 34)
            team_lbl = "我方行动" if act_u.team == "player" else "敌方行动"
            self.art.panel(self.screen, (40, 69, 720, 28), act_bg, act_col)
            tri_pts = [(54, 77), (54, 89), (63, 83)]
            pg.draw.polygon(self.screen, act_col, tri_pts)
            self.art.text(
                self.screen,
                f"{team_lbl}：{act_u.name}（{self._unit_tag(act_u)} · 攻{act_u.atk} · 速{b.eff_spd(act_u)}）",
                (70, 73),
                15,
                act_col,
            )
        elif is_tut and self.submode == "prep" and lvl.get("lesson_goal"):
            self.art.panel(self.screen, (40, 69, 720, 28), (34, 42, 54), GOLD)
            badge = lvl.get("lesson_badge", lvl_code)
            banner_txt = f"【本关要点】{badge}：{lvl['lesson_goal']}"
            fs = 14
            while fs > 11 and self.art.font(fs).size(banner_txt)[0] > 700:
                fs -= 1
            self.art.text(self.screen, banner_txt, (52, 83 - fs // 2 - 1), fs, GOLD)
        else:
            self.art.text(self.screen, lvl["subtitle"], (40, 72), 15, MUTED)
        status_txt = "战前布阵期" if self.submode == "prep" else ("已暂停" if self.paused else f"自动推演中 ({self.speed}×)")
        self.art.text(self.screen, f"第 {b.round}/{b.max_rounds} 回合  ·  {status_txt}", (796, 22), 22, GOLD if self.submode == "prep" else BLUE)
        self.button("?", (1208, 18, 40, 36), lambda: setattr(self, "help", True))

        # Top Spd Turn-Order Strip (y=104..166)
        self.art.panel(self.screen, (40, 104, 720, 62), (20, 30, 44))
        self.art.text(self.screen, "行动顺位 (Spd)", (52, 124), 14, MUTED)
        order = b.turn_order()[:10]
        for i, u in enumerate(order):
            bx = 166 + i * 58
            is_act = u.uid == self.active_uid and self.submode == "auto"
            border = GOLD if is_act else BLUE if u.team == "player" else RED
            pg.draw.rect(self.screen, (32, 46, 62), (bx, 111, 52, 48), border_radius=5)
            pg.draw.rect(self.screen, border, (bx, 111, 52, 48), 2 if is_act else 1, border_radius=5)
            self.screen.blit(self.art.sprite(u.sprite_key, 0, 34, flip=(u.team == "enemy")), (bx + 9, 112))
            spd_val = b.eff_spd(u)
            spd_col = GOLD if b.tile(u.x, u.y) == "M" else INK
            self.art.text(self.screen, f"{spd_val}", (bx + 26, 146), 12, spd_col, True)

        # Map (40, 178, 720, 288) with subtle board-only hit shake
        sx, sy = self.board_shake_offset()
        pg.draw.rect(self.screen, (58, 78, 92), (MAP_X - 3 + sx, MAP_Y - 3 + sy, MAP_W * CELL + 6, MAP_H * CELL + 6), 2)
        tick = int(self.elapsed * 3)
        for y in range(MAP_H):
            for x in range(MAP_W):
                code = b.tile(x, y)
                self.screen.blit(self.art.tile(code, x, y, tick, is_frozen=((x, y) in b.frozen_timers)), cell_rect((x, y)).move(sx, sy))

        # Prep deploy zone highlight
        if self.submode == "prep":
            for y in range(MAP_H):
                for x in range(4):
                    if b.tile(x, y) != "#":
                        r = cell_rect((x, y))
                        tile_ov = pg.Surface((CELL, CELL), pg.SRCALPHA)
                        tile_ov.fill((70, 155, 220, 42))
                        pg.draw.rect(tile_ov, (95, 196, 229, 110), (1, 1, CELL - 2, CELL - 2), 1)
                        self.screen.blit(tile_ov, r)

        # Open-information prediction overlay
        if self.submode == "prep" and self.show_preview and self.preview_data:
            for zx, zy in self.preview_data["enemy_zoc"]:
                r = cell_rect((zx, zy)).inflate(-6, -6)
                ov = pg.Surface((r.w, r.h), pg.SRCALPHA)
                ov.fill((220, 70, 80, 45))
                self.screen.blit(ov, r)
                pg.draw.rect(self.screen, RED, r, 1)
                self.art.text(self.screen, "ZOC", (r.x + 4, r.y + 3), 11, RED)
            for link in self.preview_data["links"]:
                col = (95, 220, 255) if link["team"] == "player" else (245, 110, 120)
                if len(link["path"]) > 1:
                    pts = [cell_center(p) for p in link["path"]]
                    pg.draw.lines(self.screen, col, False, pts, 3)
                if link["target_pos"]:
                    end_pos = cell_center(link["path"][-1])
                    tgt_pos = cell_center(link["target_pos"])
                    pg.draw.line(self.screen, GOLD if link["mode"] == "attack" else GREEN, end_pos, tgt_pos, 2)
                    pg.draw.circle(self.screen, GOLD if link["mode"] == "attack" else GREEN, tgt_pos, 5)

        # Drag-and-drop origin & target tile highlights
        if self.submode == "prep" and self.drag_active and self.drag_uid and self.drag_origin:
            orig_r = cell_rect(self.drag_origin).inflate(-4, -4)
            orig_ov = pg.Surface((orig_r.w, orig_r.h), pg.SRCALPHA)
            orig_ov.fill((230, 188, 112, 40))
            self.screen.blit(orig_ov, orig_r)
            pg.draw.rect(self.screen, GOLD, orig_r, 1)
            if self.hover and self.hover != self.drag_origin:
                hx, hy = self.hover
                hr = cell_rect(self.hover).inflate(-4, -4)
                valid_drop = 0 <= hx < 4 and 0 <= hy < MAP_H and b.tile(hx, hy) != "#"
                if valid_drop:
                    occ = b.at(hx, hy)
                    if occ and occ.team == "player" and occ.uid != self.drag_uid:
                        pg.draw.rect(self.screen, GOLD, hr, 3)
                        self.art.text_outlined(self.screen, "互换", (hr.centerx, hr.top + 10), 13, GOLD, (12, 16, 24), True)
                    else:
                        pg.draw.rect(self.screen, GREEN, hr, 3)
                else:
                    pg.draw.rect(self.screen, RED, hr, 2)

        # Draw units (static frame 0 when idle; only active unit animates; procedural hit/dodge feedback)
        ev = self.current_anim
        dragged_unit = None
        for u in sorted(b.units, key=lambda unit: (self.visual_pos.get(unit.uid, (unit.x, unit.y))[1], self.visual_pos.get(unit.uid, (unit.x, unit.y))[0])):
            hp = self.visual_hp.get(u.uid, u.hp)
            trail_hp = self.hp_trails.get(u.uid, float(hp))
            keep_for_fx = (
                u.uid in self.hit_reacts
                or trail_hp > 0.05
                or (ev is not None and ev.get("target") == u.uid)
            )
            if hp <= 0 and not keep_for_fx:
                continue
            if self.drag_active and self.drag_uid == u.uid:
                dragged_unit = u
                continue
            px, py, frame, flip = self.unit_render_state(u)
            px += sx
            py += sy
            _, _, flash_int, flash_col, alpha_scale = self.unit_hit_feedback(u.uid)
            if hp <= 0 and u.uid not in self.hit_reacts:
                alpha_scale *= max(0.25, min(1.0, trail_hp / max(1.0, float(u.max_hp)) * 2.5))

            if self.submode == "auto" and u.uid == self.active_uid:
                pg.draw.ellipse(self.screen, GOLD, (int(px) - 26, int(py) + 11, 52, 19), 2)
            pg.draw.ellipse(self.screen, (22, 34, 42), (int(px) - 22, int(py) + 14, 44, 14))
            pg.draw.ellipse(self.screen, BLUE if u.team == "player" else RED, (int(px) - 23, int(py) + 13, 46, 15), 2)
            spr = self.art.sprite_flash(
                u.sprite_key,
                frame,
                64,
                flip=flip,
                color=flash_col,
                intensity=flash_int,
                alpha_scale=alpha_scale,
            )
            self.screen.blit(spr, (int(px) - 32, int(py) - 36))
            team_col = BLUE if u.team == "player" else RED
            # Compact HP bar + crisp numeric HP readout
            self.art.bar(
                self.screen,
                (int(px) - 31, int(py) + 27, 40, 6),
                hp,
                u.max_hp,
                GREEN if u.team == "player" else RED,
                trail=trail_hp,
            )
            self.art.text_outlined(
                self.screen,
                f"{max(0, int(hp))}",
                (int(px) + 21, int(py) + 29),
                11,
                GREEN if u.team == "player" else (255, 170, 176),
                (10, 14, 22),
                True,
            )
            # Top-left class/weapon pill & top-right Atk pill
            self._draw_pill(
                self._unit_tag(u),
                int(px) - 34,
                int(py) - 34,
                fg=team_col,
                bg=(12, 18, 28, 215),
                border=team_col,
                font_size=10,
                pad_x=3,
                height=14,
            )
            self._draw_pill(
                f"攻{u.atk}",
                int(px) + 34,
                int(py) - 34,
                fg=GOLD if u.team == "player" else (255, 198, 175),
                bg=(12, 18, 28, 215),
                border=(96, 108, 122),
                font_size=10,
                pad_x=3,
                height=14,
                right_align=True,
            )

            # Status badges (mid-right so they do not collide with top pills)
            badges = []
            if u.statuses.get("stun"):
                badges.append("晕")
            if u.statuses.get("immobilized"):
                badges.append("定")
            if u.statuses.get("phys_immune"):
                badges.append("免")
            if b.tile(u.x, u.y) == "M":
                badges.append("慢")
            if badges:
                self._draw_pill("".join(badges), int(px) + 34, int(py) - 18, fg=GOLD, bg=(38, 28, 12, 220), border=GOLD, font_size=10, pad_x=2, height=13, right_align=True)

            if u.uid == self.selected_uid:
                vx, vy = self.visual_pos.get(u.uid, (float(u.x), float(u.y)))
                pg.draw.rect(self.screen, GOLD, cell_rect((int(round(vx)), int(round(vy)))).move(sx, sy).inflate(-4, -4), 2)

        if dragged_unit is not None:
            mx, my = self.mouse()
            d_hp = self.visual_hp.get(dragged_unit.uid, dragged_unit.hp)
            pg.draw.ellipse(self.screen, (16, 24, 32), (mx - 20, my + 12, 40, 12))
            pg.draw.ellipse(self.screen, GOLD, (mx - 22, my + 11, 44, 14), 2)
            self.screen.blit(self.art.sprite(dragged_unit.sprite_key, 0, 64, flip=False), (mx - 32, my - 46))
            self.art.bar(self.screen, (mx - 22, my + 24, 44, 6), d_hp, dragged_unit.max_hp, GREEN)

        # Impact-synced slash / spark / magic / heal VFX on board
        for fx in self.hit_vfx:
            u_fx = min(1.0, fx["elapsed"] / max(1e-4, fx["duration"]))
            tx = int(MAP_X + fx["x"] * CELL + CELL / 2) + sx
            ty = int(MAP_Y + fx["y"] * CELL + CELL / 2) + sy
            if fx["kind"] == "hit":
                crit = fx["crit"]
                if fx["dmg_type"] == "mag":
                    rad = int(10 + (34 if crit else 26) * u_fx)
                    pg.draw.circle(self.screen, PURPLE, (tx, ty), rad, max(1, int(4 * (1.0 - u_fx)) + 1))
                    if u_fx < 0.65:
                        pg.draw.circle(self.screen, (248, 232, 255), (tx, ty), max(4, rad - 5), 2)
                else:
                    # Directional slash arc + white-hot core + impact ring
                    if u_fx < 0.72:
                        s_scale = (26 if crit else 20) * (0.65 + 0.45 * min(1.0, u_fx / 0.25))
                        dir_sign = 1 if fx["dx"] >= 0 else -1
                        p1 = (int(tx - dir_sign * s_scale), int(ty - s_scale * 0.85))
                        p2 = (int(tx + dir_sign * s_scale), int(ty + s_scale * 0.85))
                        outer_col = (255, 132, 92) if crit else GOLD
                        w_outer = max(2, int((9 if crit else 6) * (1.0 - u_fx * 0.7)))
                        w_inner = max(1, int((4 if crit else 3) * (1.0 - u_fx * 0.8)))
                        pg.draw.line(self.screen, outer_col, p1, p2, w_outer)
                        pg.draw.line(self.screen, (255, 252, 240), p1, p2, w_inner)
                        if crit:
                            # Cross starburst on crit
                            q1 = (int(tx - s_scale * 0.75), int(ty + s_scale * 0.65))
                            q2 = (int(tx + s_scale * 0.75), int(ty - s_scale * 0.65))
                            pg.draw.line(self.screen, GOLD, q1, q2, max(1, w_outer - 2))
                            pg.draw.line(self.screen, (255, 255, 245), q1, q2, max(1, w_inner - 1))
                    if u_fx < 0.55:
                        ring_r = int(8 + (28 if crit else 18) * (u_fx / 0.55))
                        pg.draw.circle(self.screen, (255, 230, 150) if crit else (255, 244, 210), (tx, ty), ring_r, 2)
                # Radial sparks
                for sp in fx["sparks"]:
                    dist_px = 4.0 + sp["spd"] * fx["elapsed"] * (1.0 - 0.35 * u_fx)
                    ex = tx + math.cos(sp["ang"]) * dist_px
                    ey = ty + math.sin(sp["ang"]) * dist_px
                    tail = max(2.0, sp["len"] * (1.0 - u_fx))
                    bx = ex - math.cos(sp["ang"]) * tail
                    by = ey - math.sin(sp["ang"]) * tail
                    pg.draw.line(self.screen, sp["color"], (int(bx), int(by)), (int(ex), int(ey)), 2)
            elif fx["kind"] == "heal":
                rad = int(12 + 20 * u_fx)
                pg.draw.circle(self.screen, GREEN, (tx, ty), rad, 2)
                for sp in fx["sparks"]:
                    dist_px = 6.0 + sp["spd"] * fx["elapsed"]
                    ex = int(tx + math.cos(sp["ang"]) * dist_px)
                    ey = int(ty + math.sin(sp["ang"]) * dist_px)
                    pg.draw.circle(self.screen, sp["color"], (ex, ey), 2)

        if ev and ev["kind"] == "skill":
            c_u = b.unit(ev["uid"])
            vx, vy = self.visual_pos.get(c_u.uid, (float(c_u.x), float(c_u.y)))
            cx, cy = int(MAP_X + vx * CELL + CELL / 2) + sx, int(MAP_Y + vy * CELL + CELL / 2) + sy
            rad = int(16 + 22 * (self.anim_time / 0.52))
            pg.draw.circle(self.screen, GOLD, (cx, cy), rad, 3)

        # Floating callouts
        for c in self.callouts:
            cx = int(MAP_X + c["x"] * CELL + CELL / 2) + sx
            cy = int(MAP_Y + c["y"] * CELL + CELL / 2) + sy
            col = {"red": RED, "gold": GOLD, "green": GREEN, "blue": BLUE}.get(c["color"], INK)
            max_ttl = c.get("max_ttl", 1.3)
            dy = int((max_ttl - c["ttl"]) * 20)
            self.art.text_outlined(self.screen, c["text"], (cx, cy - 34 - dy), c.get("size", 16), col, (12, 16, 24), True)

        if self.hover and not self.levelup_modal:
            self.art.cursor(self.screen, cell_rect(self.hover), self.elapsed)

        # Bottom Tabbed Panel: 战局总览 / 推演日志 (x=40..760, y=482..796)
        self.art.panel(self.screen, (40, 482, 720, 314))
        self.button("战局总览", (52, 489, 108, 26), lambda: setattr(self, "bottom_tab", "overview"), True, self.bottom_tab == "overview", font_size=14)
        self.button("推演日志", (168, 489, 108, 26), lambda: setattr(self, "bottom_tab", "log"), True, self.bottom_tab == "log", font_size=14)
        if self.bottom_tab == "overview":
            hint_txt = "点击单位行可查看详情 · 可直接装卸特技" if b.allow_alt_skills else "点击单位行可查看详情"
            hint_x = 508 if b.allow_alt_skills else 622
            self.art.text(self.screen, hint_txt, (hint_x, 495), 12, MUTED)
        else:
            self.art.text(self.screen, f"共 {len(b.log)} 条战报记录", (630, 495), 12, MUTED)
        pg.draw.line(self.screen, (58, 74, 88), (52, 520), (748, 520))

        if self.bottom_tab == "overview":
            alt_map = self.current_alt_skills()
            allies = [u for u in b.units if u.team == "player"]
            enemies = [u for u in b.units if u.team == "enemy"]

            # Side-by-side compact unit tables
            self.art.text(self.screen, f"我方全员 ({sum(u.alive for u in allies)}/{len(allies)})", (54, 525), 13, BLUE)
            for lbl, lx in (("HP", 162), ("攻", 214), ("速", 244), ("防/抗", 274)):
                self.art.text(self.screen, lbl, (lx, 526), 11, MUTED)
            self.art.text(self.screen, f"敌方全员 ({sum(u.alive for u in enemies)}/{len(enemies)})", (410, 525), 13, RED)
            for lbl, lx in (("HP", 522), ("攻", 576), ("速", 612), ("防/抗", 648)):
                self.art.text(self.screen, lbl, (lx, 526), 11, MUTED)
            pg.draw.line(self.screen, (50, 64, 78), (400, 524), (400, 676))

            def _draw_overview_row(u, rx: int, ry: int, rw: int, is_ally: bool) -> None:
                is_sel = u.uid == self.selected_uid
                hp_val = max(0, int(self.visual_hp.get(u.uid, u.hp)))
                dead = hp_val <= 0
                bg = (42, 58, 76) if is_sel else ((26, 36, 48) if dead else (30, 43, 58))
                bd = GOLD if is_sel else (46, 62, 78)
                row_rect = pg.Rect(rx, ry, rw, 23)
                pg.draw.rect(self.screen, bg, row_rect, border_radius=4)
                pg.draw.rect(self.screen, bd, row_rect, 1, border_radius=4)
                show_row_equip = is_ally and b.allow_alt_skills and self.submode == "prep" and CLASSES[u.job].get("alt_skill")
                click_w = rw - 54 if show_row_equip else rw
                self.buttons.append((pg.Rect(rx, ry, click_w, 23), lambda uid=u.uid: setattr(self, "selected_uid", uid), True))

                tc = MUTED if dead else (BLUE if is_ally else RED)
                nc = MUTED if dead else INK
                self.art.text(self.screen, self._unit_tag(u), (rx + 5, ry + 5), 11, tc)
                self.art.text(self.screen, self._short_name(u), (rx + 46, ry + 4), 12, nc)
                hp_col = MUTED if dead else (GREEN if is_ally else (255, 152, 160))
                hp_x = rx + (108 if is_ally else 112)
                atk_x = rx + (160 if is_ally else 166)
                spd_x = rx + (190 if is_ally else 202)
                def_x = rx + (220 if is_ally else 238)
                self.art.text(self.screen, f"{hp_val}/{u.max_hp}", (hp_x, ry + 5), 11, hp_col)
                self.art.text(self.screen, f"{u.atk}", (atk_x, ry + 5), 11, nc)
                espd = b.eff_spd(u)
                sc = GOLD if (not dead and b.tile(u.x, u.y) == "M") else nc
                self.art.text(self.screen, f"{espd}", (spd_x, ry + 5), 11, sc)
                self.art.text(self.screen, f"{u.def_stat}/{u.res}", (def_x, ry + 5), 11, MUTED if dead else (188, 200, 208))

                if show_row_equip:
                    on = alt_map.get(u.job, False)
                    self.button(
                        "卸下" if on else "装上",
                        (rx + rw - 50, ry + 2, 46, 19),
                        lambda job=u.job, target_state=(not on): self.set_alt_skill(job, target_state),
                        True,
                        style="danger" if on else "equip",
                        font_size=11,
                    )

            for idx, u in enumerate(allies[:5]):
                _draw_overview_row(u, 52, 545 + idx * 26, 342, True)
            for idx, u in enumerate(enemies[:5]):
                _draw_overview_row(u, 408, 545 + idx * 26, 340, False)

            pg.draw.line(self.screen, (58, 74, 88), (52, 678), (748, 678))
            if self.submode == "prep" and self.preview_data:
                self.art.text(self.screen, "首回合交战预测", (54, 682), 13, GOLD)
                engagements = [lnk for lnk in self.preview_data.get("links", []) if lnk.get("forecast")]
                engagements.sort(key=lambda l: 0 if l["team"] == "player" else 1)
                if not engagements:
                    self.art.text(self.screen, "当前布阵首回合暂无直接交战（单位将先向前推进）", (54, 706), 13, MUTED)
                else:
                    for i, lnk in enumerate(engagements[:4]):
                        att = b.unit(lnk["uid"])
                        dfd = b.unit(lnk["target_uid"])
                        fc = lnk["forecast"]
                        fy = 702 + i * 18
                        side_txt = "[我]" if att.team == "player" else "[敌]"
                        side_col = BLUE if att.team == "player" else RED
                        self.art.text(self.screen, side_txt, (54, fy), 12, side_col)
                        strike_str = f"×{fc['strikes']}" + ("追击" if fc["strikes"] >= 2 else "")
                        cnt_str = f"反击 {fc['counter_dmg']}×1" if fc["counter"] else "无反击"
                        line_txt = f"{self._short_name(att)} → {self._short_name(dfd)}：伤 {fc['dmg']}{strike_str} (命中{fc['hit']}%)  |  {cnt_str}"
                        self.art.text(self.screen, line_txt, (80, fy), 12, INK)
                        labels = fc.get("labels", [])
                        tag_txt = ""
                        tag_col = MUTED
                        if any("被克" in lb for lb in labels):
                            tag_txt, tag_col = "被克!", RED
                        elif labels:
                            tag_txt, tag_col = "优势·" + labels[0], GREEN
                        elif fc["strikes"] >= 2:
                            tag_txt, tag_col = "追击", GOLD
                        if tag_txt:
                            self.art.text(self.screen, tag_txt, (570, fy), 12, tag_col)
            else:
                self.art.text(self.screen, "最新战报摘要", (54, 682), 13, GOLD)
                for i, line in enumerate(b.log[-4:]):
                    col = GOLD if "奥义" in line or "必杀" in line or "追击" in line else RED if "退场" in line or "眩晕" in line else GREEN if "恢复" in line or "胜利" in line else INK
                    self.art.text(self.screen, line, (54, 702 + i * 18), 12, col)

            self.art.text(
                self.screen,
                "克制: 剑>斧>枪>剑 | 法克重甲 | 骑克布衣 | 弓克骑刺 | 刺克法牧  ·  河(断冲/防-1) 沼(速-4) 草(闪+30%) 墙(阻弹/撞晕)",
                (54, 775),
                11,
                MUTED,
            )
        else:
            for i, line in enumerate(b.log[-8:]):
                col = (
                    BLUE if ">> [我方行动]" in line
                    else RED if (">> [敌方行动]" in line or "退场" in line or "眩晕" in line)
                    else GOLD if ("奥义" in line or "必杀" in line or "[追击]" in line)
                    else GREEN if ("恢复" in line or "胜利" in line)
                    else (185, 205, 220) if "[反击]" in line
                    else INK
                )
                self.art.text(self.screen, line, (54, 528 + i * 24), 14, col)
            pg.draw.line(self.screen, (58, 74, 88), (52, 728), (748, 728))
            self.art.wrap(
                self.screen,
                "克制链(+30%命中): 剑>斧>枪>剑 | 法克重甲 | 骑克布衣 | 弓克骑刺(定身) | 刺克法牧\n地形: 河流(耗2/断冲锋/Def-1) | 沼泽(耗2/Spd-4) | 草原(+30%回避) | 城墙(阻直线/撞墙眩晕)",
                (54, 736),
                692,
                12,
                MUTED,
                22,
            )

        # Right Inspector & Controls Panel (x=796..1248, y=76..796)
        self.art.panel(self.screen, (796, 76, 452, 720))
        if self.drag_uid:
            inspect_u = b.unit(self.drag_uid)
        else:
            inspect_u = b.at(*self.hover) if (self.hover and b.at(*self.hover)) else (b.unit(self.selected_uid) if self.selected_uid else None)
        if inspect_u:
            self.screen.blit(self.art.sprite(inspect_u.sprite_key, 0, 72, flip=(inspect_u.team == "enemy")), (814, 90))
            self.art.text(self.screen, inspect_u.name, (898, 92), 22, BLUE if inspect_u.team == "player" else RED)
            lv_str = f"  ·  Lv.{inspect_u.level}" if (inspect_u.team == "player" and b.allow_levelup) else ""
            self.art.text(self.screen, f"{CLASSES[inspect_u.job]['name']}  ·  {WEAPONS[inspect_u.weapon]['name']}{lv_str}", (898, 122), 15, GOLD)
            disp_hp = self.visual_hp.get(inspect_u.uid, inspect_u.hp)
            disp_trail = self.hp_trails.get(inspect_u.uid, float(disp_hp))
            self.art.bar(
                self.screen,
                (898, 148, 220, 10),
                disp_hp,
                inspect_u.max_hp,
                GREEN if inspect_u.team == "player" else RED,
                trail=disp_trail,
            )
            self.art.text(self.screen, f"HP {disp_hp}/{inspect_u.max_hp}", (1128, 143), 14, INK)
            if inspect_u.team == "player" and b.allow_levelup:
                self.art.bar(self.screen, (898, 164, 150, 6), inspect_u.exp, 100, BLUE)
                self.art.text(self.screen, f"EXP {inspect_u.exp}/100", (1058, 159), 12, BLUE)
            eff_s = b.eff_spd(inspect_u)
            spd_mod = eff_s != inspect_u.spd
            spd_str = f"{eff_s}({inspect_u.spd})" if spd_mod else f"{eff_s}"

            # 2-row stat chip grid
            def _stat_chip(label: str, val: str, cx: int, cy: int, cw: int, ch: int, val_col=INK, border_col=(58, 76, 94)) -> None:
                r = pg.Rect(cx, cy, cw, ch)
                pg.draw.rect(self.screen, (20, 30, 42), r, border_radius=4)
                pg.draw.rect(self.screen, border_col, r, 1, border_radius=4)
                self.art.text(self.screen, label, (cx + 7, cy + (ch - 14) // 2), 12, MUTED)
                f_val = self.art.font(14)
                tw = f_val.size(val)[0]
                self.screen.blit(f_val.render(val, True, val_col), (cx + cw - tw - 7, cy + (ch - 16) // 2))

            row1 = [
                ("攻", f"{inspect_u.atk}", GOLD if inspect_u.team == "player" else (255, 178, 180), (66, 84, 102)),
                ("速", spd_str, GOLD if spd_mod else INK, GOLD if spd_mod else (58, 76, 94)),
                ("防", f"{inspect_u.def_stat}", INK, (58, 76, 94)),
                ("抗", f"{inspect_u.res}", INK, (58, 76, 94)),
            ]
            for i, (lbl, val, vc, bc) in enumerate(row1):
                _stat_chip(lbl, val, 814 + i * 105, 175, 100, 27, vc, bc)

            r_lo, r_hi = inspect_u.range_bounds
            rng_txt = f"{r_lo}" if r_lo == r_hi else f"{r_lo}~{r_hi}"
            row2 = [
                ("移", f"{inspect_u.mov}", INK),
                ("技", f"{inspect_u.skl}", INK),
                ("射程", rng_txt, BLUE),
            ]
            if b.allow_pp:
                row2.append(("PP", f"{inspect_u.pp}/{inspect_u.max_pp}", GREEN))
            if b.allow_ult:
                row2.append(("奥义", f"{inspect_u.ult_cd}CD" if inspect_u.ult_cd > 0 else "就绪", PURPLE if inspect_u.ult_cd > 0 else GOLD))
            chip_gap = 5
            chip_w = (416 - chip_gap * (len(row2) - 1)) // len(row2)
            for i, (lbl, val, vc) in enumerate(row2):
                _stat_chip(lbl, val, 814 + i * (chip_w + chip_gap), 208, chip_w, 25, vc)

            pg.draw.line(self.screen, (58, 74, 88), (814, 240), (1230, 240))
            self.art.text(self.screen, "职业固有技能", (814, 246), 15, GOLD)
            alt = CLASSES[inspect_u.job].get("alt_skill")
            show_alt = bool(b.allow_alt_skills and alt and inspect_u.team == "player")
            safe_y_end = 526 if show_alt else 622
            new_skill_ids = set(lvl.get("new_skills", ()))
            unlocked_pairs = [
                (sid, sname, sdesc)
                for sid, (sname, sdesc) in zip(CLASSES[inspect_u.job]["skill_ids"], CLASSES[inspect_u.job]["skills"])
                if inspect_u.has_skill(sid)
            ]
            cat_colors = {
                "姿态": (86, 148, 210),
                "主动": (222, 152, 74),
                "被动": (118, 186, 146),
                "克制": (224, 108, 114),
                "奥义": (192, 134, 238),
                "PP反应": (96, 192, 216),
                "地形": (126, 200, 158),
                "普攻": (160, 174, 190),
            }
            if not unlocked_pairs:
                self.art.panel(self.screen, (814, 274, 416, 68), (28, 40, 54), (58, 76, 94))
                self.art.text(
                    self.screen,
                    "本关为纯基础白板实战（聚焦武器克制与对位）",
                    (1022, 308),
                    14,
                    MUTED,
                    True,
                )
            else:
                sy = 270
                n_skills = len(unlocked_pairs)
                if show_alt and n_skills >= 6:
                    t_sz, d_sz, lh, d_dy, gap = 12, 11, 14, 15, 2
                elif n_skills >= 5:
                    t_sz, d_sz, lh, d_dy, gap = 13, 12, 15, 17, 3
                else:
                    t_sz, d_sz, lh, d_dy, gap = 14, 13, 18, 20, 6
                for sid, sname, sdesc in unlocked_pairs:
                    if sy > safe_y_end - 26:
                        break
                    if "：" in sdesc:
                        cat, body = sdesc.split("：", 1)
                    else:
                        cat, body = "", sdesc
                    tx = 816
                    if cat:
                        ccol = cat_colors.get(cat, MUTED)
                        pr = self._draw_pill(cat, tx, sy + 1, fg=ccol, bg=(18, 26, 38, 230), border=ccol, font_size=max(10, t_sz - 2), pad_x=4, height=t_sz + 3)
                        tx = pr.right + 5
                    tr = self.art.text(self.screen, f"【{sname}】", (tx, sy), t_sz, GOLD)
                    if sid in new_skill_ids:
                        self.art.text(self.screen, "[新]", (tr.right + 5, sy), t_sz, (255, 224, 102))
                    sy = self.art.wrap(self.screen, body, (822, sy + d_dy), 404, d_sz, INK, lh) + gap

            if show_alt:
                alt_map = self.current_alt_skills()
                on = alt_map.get(inspect_u.job, False)
                self.art.panel(self.screen, (814, 534, 416, 92), (24, 44, 38) if on else (28, 38, 50), GREEN if on else (68, 86, 104))
                self._draw_pill(
                    "已装上" if on else "空槽·未装",
                    824,
                    543,
                    fg=GREEN if on else MUTED,
                    bg=(20, 56, 44, 240) if on else (24, 32, 42, 230),
                    border=GREEN if on else (72, 88, 104),
                    font_size=11,
                    pad_x=5,
                    height=18,
                )
                name_r = self.art.text(self.screen, f"【{alt['name']}】", (898, 543), 14, GREEN if on else INK)
                if is_tut and lvl_code == "T7":
                    self.art.text(self.screen, "[新]", (name_r.right + 4, 544), 12, (255, 224, 102))
                self.art.wrap(self.screen, alt["desc"].replace("【备选】", ""), (824, 568), 394, 13, INK, 17)
                if self.submode == "prep":
                    self.button(
                        "卸下" if on else "装上",
                        (1140, 539, 80, 26),
                        lambda job=inspect_u.job, target_state=(not on): self.set_alt_skill(job, target_state),
                        True,
                        style="danger" if on else "equip",
                        font_size=14,
                    )
                else:
                    self.art.text(self.screen, "特技装配槽", (1152, 545), 11, MUTED)

        # Control buttons
        if self.submode == "prep":
            self.button("开始推演 (SPACE)", (816, 636, 412, 46), self.start_auto, True, True)
            self.button(f"明牌预测: {'开' if self.show_preview else '关'} (V)", (816, 692, 200, 40), lambda: setattr(self, "show_preview", not self.show_preview), True, self.show_preview)
            self.button("重置站位 (R)", (1028, 692, 200, 40), self.reset_formation)
            self.button("切换关卡", (816, 742, 200, 40), lambda: setattr(self, "scene", "select"))
            self.button("返回标题", (1028, 742, 200, 40), lambda: setattr(self, "scene", "title"))
        else:
            self.button("继续 (SPACE)" if self.paused else "暂停 (SPACE)", (816, 636, 200, 46), lambda: setattr(self, "paused", not self.paused), not b.result, self.paused)
            self.button("单步推进 (N)", (1028, 636, 200, 46), lambda: (setattr(self, "paused", True), self.step_once()), not b.result)
            self.button(f"倍速: {self.speed}× (F)", (816, 692, 200, 40), lambda: setattr(self, "speed", {1: 2, 2: 4, 4: 1}[self.speed]))
            self.button("回到战前重排 (R)", (1028, 692, 200, 40), self.back_to_prep, True, True)
            self.button("切换关卡", (816, 742, 200, 40), lambda: setattr(self, "scene", "select"))
            self.button("返回标题", (1028, 742, 200, 40), lambda: setattr(self, "scene", "title"))

        # Hover GBA terrain tooltip
        if self.hover:
            tx, ty = self.hover
            tinfo = TERRAIN[b.tile(tx, ty)]
            rect = self.art.gba_panel(self.screen, (512, 110, 248, 60))
            self.art.text(self.screen, f"{tinfo['name']} ({tx},{ty})", (rect.x + 12, rect.y + 7), 15, INK_DARK)
            self.art.text(self.screen, tinfo["desc"][:24], (rect.x + 12, rect.y + 31), 12, (94, 74, 54))

        # Result modal
        if b.result and not self.current_anim and not self.animations and self.levelup_modal is None:
            shade = pg.Surface((WIDTH, HEIGHT), pg.SRCALPHA)
            shade.fill((0, 0, 0, 170))
            self.screen.blit(shade, (0, 0))
            won = b.result == "victory"
            self.art.panel(self.screen, (340, 250, 600, 290), (22, 34, 48), GREEN if won else RED)
            if is_tut:
                self.art.text_outlined(
                    self.screen,
                    "教学通关 · 目标达成！" if won else "推演失利 · 请调整布阵",
                    (640, 300),
                    34,
                    GOLD if won else RED,
                    (12, 16, 24),
                    True,
                )
                sub = (
                    "本关教学目标已达成！"
                    if won
                    else f"点击「回到战前重排」保留当前站位微调。\n提示：{lvl['hint']}"
                    if lvl.get("hint")
                    else "点击「回到战前重排」保留当前站位微调，寻找更优克制解。"
                )
                self.art.wrap(self.screen, sub, (380, 354), 520, 18, INK, 26)
                if won and self.tutorial_idx + 1 < len(TUTORIAL_LEVELS):
                    self.button(
                        f"下一教学关 (T{self.tutorial_idx + 2})",
                        (390, 456, 240, 48),
                        lambda: self.load_tutorial(self.tutorial_idx + 1),
                        True,
                        True,
                    )
                elif won:
                    self.button(
                        "进入后期实战 第 1 关",
                        (390, 456, 240, 48),
                        lambda: self.load_stage(0),
                        True,
                        True,
                    )
                else:
                    self.button("返回选关", (390, 456, 220, 48), lambda: setattr(self, "scene", "select"), True, False)
                self.button("回到战前重排", (670, 456, 220, 48), self.back_to_prep, True, not won)
            else:
                self.art.text_outlined(self.screen, "关卡突破 · 推演胜利！" if won else "推演失利 · 请调整布阵", (640, 300), 34, GOLD if won else RED, (12, 16, 24), True)
                sub = f"第 {b.round} 回合清场！队伍战中升级成长已保留，过关无额外属性奖励。" if won else "点击「回到战前重排」保留当前站位微调，寻找更优克制解。"
                self.art.wrap(self.screen, sub, (380, 354), 520, 18, INK, 26)
                if won and self.stage_idx + 1 < len(LEVELS):
                    self.button("挑战下一关", (390, 456, 220, 48), lambda: self.load_stage(self.stage_idx + 1), True, True)
                else:
                    self.button("返回选关", (390, 456, 220, 48), lambda: setattr(self, "scene", "select"), True, won)
                self.button("回到战前重排", (670, 456, 220, 48), self.back_to_prep, True, not won)

        if self.levelup_modal is not None:
            self.draw_levelup_modal()

    def draw_levelup_modal(self) -> None:
        assert self.battle is not None and self.levelup_modal is not None
        modal = self.levelup_modal
        u = self.battle.unit(modal["uid"])
        before = modal["before"]
        gains = modal["gains"]
        rates = CLASSES[u.job]["growth"]
        proc_count = sum(1 for v in gains.values() if v > 0)

        shade = pg.Surface((WIDTH, HEIGHT), pg.SRCALPHA)
        shade.fill((0, 0, 0, 185))
        self.screen.blit(shade, (0, 0))
        self.art.panel(self.screen, (300, 124, 680, 560), (22, 34, 48), GOLD)

        self.art.text_outlined(self.screen, "【 LEVEL UP! · 自动成长 】", (640, 158), 28, GOLD, (12, 16, 24), True)

        # Character header
        self.art.panel(self.screen, (330, 188, 86, 86), (30, 44, 62), BLUE)
        self.screen.blit(self.art.sprite(u.sprite_key, 0, 72, flip=False), (337, 195))
        self.art.text(self.screen, u.name, (434, 194), 22, INK)
        self.art.text(self.screen, f"{CLASSES[u.job]['name']}  ·  {WEAPONS[u.weapon]['name']}", (434, 224), 15, MUTED)
        self.art.text(self.screen, f"Lv.{modal['old_level']}  →  Lv.{modal['new_level']}", (434, 248), 18, GOLD)

        self.art.panel(self.screen, (756, 196, 194, 68), (30, 44, 62), GOLD if proc_count > 0 else (58, 74, 88))
        self.art.text(self.screen, "本次随机成长", (853, 212), 14, MUTED, True)
        self.art.text(self.screen, f"+{proc_count} 项属性" if proc_count > 0 else "无属性跳点", (853, 240), 21, GOLD if proc_count > 0 else MUTED, True)

        stat_specs = [
            ("hp", "生命 HP", 60),
            ("atk", "攻击 Atk", 35),
            ("spd", "速度 Spd", 30),
            ("def", "物防 Def", 30),
            ("res", "魔抗 Res", 30),
            ("skl", "技巧 Skl", 35),
            ("lck", "幸运 Lck", 30),
        ]
        for idx, (key, label, cap) in enumerate(stat_specs):
            col = idx % 2
            row = idx // 2
            rx = 330 + col * 316
            ry = 294 + row * 72
            w = 620 if idx == 6 else 304
            base_val = before.get(key, 0)
            gain = gains.get(key, 0)
            after_val = base_val + gain
            rate = int(rates.get(key, 0))
            self.art.panel(self.screen, (rx, ry, w, 60), (28, 42, 58), GOLD if gain > 0 else (58, 74, 88))
            self.art.text(self.screen, label, (rx + 14, ry + 10), 16, GOLD if gain > 0 else INK)
            self.art.text(self.screen, f"成长率 {rate}%", (rx + 14, ry + 34), 12, MUTED)
            bar_w = 180 if idx == 6 else 86
            self.art.bar(self.screen, (rx + 108, ry + 36, bar_w, 8), after_val, cap, GOLD if gain > 0 else BLUE)
            if gain > 0:
                self.art.text(self.screen, f"{base_val} → {after_val}", (rx + w - 126, ry + 11), 16, GOLD)
                self.art.text_outlined(self.screen, f"+{gain}", (rx + w - 34, ry + 21), 18, GREEN, (12, 16, 24), True)
            else:
                self.art.text(self.screen, f"{base_val}", (rx + w - 42, ry + 18), 16, MUTED)

        self.button("继续战斗 (SPACE / 点击任意处)", (450, 610, 380, 48), self._close_levelup_modal, True, True)

    def draw_help(self) -> None:
        shade = pg.Surface((WIDTH, HEIGHT), pg.SRCALPHA)
        shade.fill((0, 0, 0, 200))
        self.screen.blit(shade, (0, 0))
        self.art.panel(self.screen, (180, 100, 920, 620), (22, 34, 48), GOLD)
        self.art.text(self.screen, "随缘 · 微战棋 Demo 操作与规则说明", (220, 132), 28, GOLD)
        lines = [
            "1. 【战前布阵】左键第一下点击选中我方单位，按住抓取后移动拖拽，松开左键落位或与目标友军互换（选中不切换）。",
            "2. 【明牌预测 (V)】开启后显示首回合各单位移动路线、索敌连线以及敌方重甲 ZOC 封锁格。",
            "3. 【备选技能】在战前选中我方角色，可点击右侧面板「切换备选技能」调整克制策略。",
            "4. 【自动推演 (SPACE)】开战后全自动按有效速度 Spd 降序结算；支持暂停、单步(N)、1×/2×/4×倍速(F)。",
            "5. 【瞬时重排 (R)】任何时刻按 R 可立即回到战前状态（保留当前站位），零成本试错复盘。",
            "6. 【五大地形】平原(标准)、河流(耗2/断冲锋/Def-1，可被法师冻成冰面)、沼泽(Spd-4)、草原(+30%回避)、城墙(阻直线/撞墙眩晕)。",
            "7. 【克制链与命中】武器三角(剑>斧>枪>剑)与职业克制提供 +30% 命中，抵消草原高回避并触发破甲/定身等特效。",
        ]
        y = 196
        for ln in lines:
            y = self.art.wrap(self.screen, ln, (220, y), 840, 16, INK, 24) + 14
        self.art.text(self.screen, "点击任意位置或按任意键关闭", (640, 676), 16, MUTED, True)

    def draw(self) -> None:
        self.screen.fill(BG)
        self.buttons = []
        if self.scene == "title":
            self.draw_title()
        elif self.scene == "select":
            self.draw_select()
        elif self.scene == "battle":
            self.draw_battle()
        if self.notice_time > 0:
            self.art.panel(self.screen, (310, 6, 470, 30), (34, 48, 62), GOLD)
            self.art.text(self.screen, self.notice, (545, 21), 13, INK, True)
        if self.help:
            self.draw_help()

        w, h = self.window.get_size()
        scale = min(w / WIDTH, h / HEIGHT)
        image = pg.transform.scale(self.screen, (int(WIDTH * scale), int(HEIGHT * scale)))
        self.window.fill((8, 12, 18))
        self.window.blit(image, ((w - image.get_width()) // 2, (h - image.get_height()) // 2))
        pg.display.flip()

    def run(self, frames: int = 0, screenshot: Path | None = None) -> None:
        count = 0
        self.draw()
        while self.running:
            dt = min(0.1, self.clock.tick(60) / 1000.0)
            for event in pg.event.get():
                self.handle(event)
            self.update(dt)
            self.draw()
            count += 1
            if frames and count >= frames:
                break
        if screenshot:
            Path(screenshot).parent.mkdir(parents=True, exist_ok=True)
            pg.image.save(self.screen, str(screenshot))
        pg.quit()


def main() -> None:
    parser = argparse.ArgumentParser(description="随缘 · 微战棋像素 Demo (教学8关 + 实战5关)")
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--stage", type=int, choices=(1, 2, 3, 4, 5))
    parser.add_argument("--tutorial", type=int, choices=range(1, 9))
    parser.add_argument("--auto", action="store_true")
    parser.add_argument("--frames", type=int, default=0)
    parser.add_argument("--screenshot", type=Path)
    args = parser.parse_args()
    if args.headless:
        os.environ["SDL_VIDEODRIVER"] = "dummy"
        os.environ["SDL_AUDIODRIVER"] = "dummy"
    game = Game(args.headless)
    if args.tutorial:
        game.load_tutorial(args.tutorial - 1, auto_start=args.auto)
    elif args.stage:
        game.load_stage(args.stage - 1, auto_start=args.auto)
    game.run(args.frames, args.screenshot)


if __name__ == "__main__":
    main()
