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
from data_levels import LEVELS, MAP_H, MAP_W, validate_level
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
    def __init__(self, headless: bool = False):
        pg.display.init()
        pg.font.init()
        self.window = pg.display.set_mode((WIDTH, HEIGHT), pg.RESIZABLE)
        pg.display.set_caption("随缘 · 微战棋像素 Demo (5关)")
        self.screen = pg.Surface((WIDTH, HEIGHT))
        self.art = Art()
        self.clock = pg.time.Clock()
        self.running = True
        self.scene = "title"  # "title" | "select" | "battle"
        self.submode = "prep"  # "prep" | "auto"
        self.stage_idx = 0
        self.cleared_stages: set[int] = set()
        self.roster_progress: dict[str, dict] = {
            job: {"level": 1, "exp": 0, "growths": {}}
            for job in ALLY_ROSTER_ORDER
        }
        self.formations: dict[int, list[list[int]]] = {
            lvl["id"]: copy.deepcopy(lvl["default_starts"]) for lvl in LEVELS
        }
        self.alt_skills: dict[str, bool] = {job: False for job in ALLY_ROSTER_ORDER}
        self.battle: Battle | None = None
        self.preview_data: dict | None = None
        self.show_preview = True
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
        self.elapsed = 0.0
        self.visual_hp: dict[str, int] = {}
        self.visual_pos: dict[str, tuple[float, float]] = {}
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

    def button(self, text: str, rect, action, enabled: bool = True, accent: bool = False, style: str = "dark") -> None:
        rect = pg.Rect(rect)
        hover = rect.collidepoint(self.mouse())
        if style == "gba":
            fill = WOOD if accent and enabled else (232, 218, 182) if hover and enabled else CREAM
            pg.draw.rect(self.screen, fill, rect, border_radius=4)
            pg.draw.rect(self.screen, (82, 56, 32) if (accent or hover) and enabled else BROWN, rect, 1, border_radius=4)
            color = (255, 248, 225) if accent and enabled else INK_DARK if enabled else (170, 156, 132)
            self.art.text(self.screen, text, rect.center, 16, color, True)
        else:
            color = (53, 74, 86) if hover and enabled else (35, 48, 63) if enabled else (24, 33, 44)
            pg.draw.rect(self.screen, color, rect, border_radius=5)
            border_col = GOLD if accent and enabled else (81, 106, 119) if hover and enabled else (54, 68, 83)
            pg.draw.rect(self.screen, border_col, rect, 1, border_radius=5)
            txt_col = GOLD if accent and enabled else INK if enabled else (93, 108, 120)
            self.art.text(self.screen, text, rect.center, 17, txt_col, True)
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

    def _open_levelup_modal(self, ev: dict) -> None:
        if not self.battle:
            return
        uid = ev["uid"]
        self.visual_hp[uid] = ev.get("hp", self.battle.unit(uid).hp)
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

    def load_stage(self, idx: int, auto_start: bool = False) -> None:
        self.stage_idx = max(0, min(len(LEVELS) - 1, idx))
        lvl = LEVELS[self.stage_idx]
        validate_level(lvl)
        self.scene = "battle"
        self.submode = "prep"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
        self.callouts.clear()
        self.active_uid = None
        self.selected_uid = "p0"
        self.rebuild_battle()
        self.msg("战前布阵：左键点击选中，按住拖拽到空地或友军处互换，SPACE 开始推演")
        if auto_start:
            self.start_auto()

    def rebuild_battle(self) -> None:
        lvl = LEVELS[self.stage_idx]
        self.battle = Battle(
            lvl,
            placements=self.formations[lvl["id"]],
            alt_skills=self.alt_skills,
            seed=2026 + lvl["id"],
            unit_progress=self.roster_progress,
        )
        self.visual_hp = {u.uid: u.hp for u in self.battle.units}
        self.visual_pos = {u.uid: (float(u.x), float(u.y)) for u in self.battle.units}
        self.preview_data = self.battle.preview_first_round()

    def reset_formation(self) -> None:
        lvl = LEVELS[self.stage_idx]
        self.formations[lvl["id"]] = copy.deepcopy(lvl["default_starts"])
        self.submode = "prep"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
        self.active_uid = None
        self.rebuild_battle()
        self.msg("已重置为初始阵型")

    def back_to_prep(self) -> None:
        self.submode = "prep"
        self.paused = False
        self._cancel_drag()
        self.levelup_modal = None
        self.animations.clear()
        self.current_anim = None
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
        self.paused = False
        self.step_wait = 0.1
        self.art.sound("phase")
        self.msg("推演开始！SPACE 暂停 · F 切换倍速 · R 回到战前")

    def toggle_alt_skill(self) -> None:
        if not self.battle or self.submode != "prep" or not self.selected_uid:
            return
        u = self.battle.unit(self.selected_uid)
        if u.team != "player" or not CLASSES[u.job].get("alt_skill"):
            return
        self.alt_skills[u.job] = not self.alt_skills.get(u.job, False)
        self.rebuild_battle()
        self.art.sound("click")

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
        lvl_id = LEVELS[self.stage_idx]["id"]
        starts = self.formations[lvl_id]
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
        for c in list(self.callouts):
            c["ttl"] -= dt
            if c["ttl"] <= 0:
                self.callouts.remove(c)

        if self.scene != "battle" or not self.battle:
            return

        if self.submode == "prep":
            if self.drag_uid and not self.drag_active and pg.mouse.get_pressed()[0]:
                self.drag_hold_time += dt
                if self.drag_hold_time >= 0.14:
                    self.drag_active = True
            return

        if self.levelup_modal is not None:
            return

        while self.current_anim is None and self.animations:
            ev = self.animations.pop(0)
            k = ev["kind"]
            if k == "unit_activate":
                self.active_uid = ev["uid"]
                continue
            if k == "callout":
                self.callouts.append({"x": ev["x"], "y": ev["y"], "text": ev["text"], "color": ev["color"], "ttl": 1.3})
                continue
            if k == "hp_sync":
                self.visual_hp[ev["uid"]] = ev["hp"]
                continue
            if k == "exp_gain":
                u = self.battle.unit(ev["uid"])
                vx, vy = self.visual_pos.get(ev["uid"], (u.x, u.y))
                self.callouts.append({"x": vx, "y": vy, "text": f"EXP+{ev['amount']}", "color": "blue", "ttl": 0.9})
                continue
            if k in ("terrain_change", "ko"):
                continue
            if k == "level_up":
                self.art.sound("levelup")
                u = self.battle.unit(ev["uid"])
                vx, vy = self.visual_pos.get(ev["uid"], (u.x, u.y))
                self.callouts.append({"x": vx, "y": vy, "text": "LEVEL UP!", "color": "gold", "ttl": 1.4})
                self._open_levelup_modal(ev)
                return

            self.current_anim = ev
            self.anim_time = 0.0
            if k == "attack":
                self.art.sound("crit" if ev.get("crit") else "hit")
                t_u = self.battle.unit(ev["target"])
                tx, ty = self.visual_pos.get(t_u.uid, (t_u.x, t_u.y))
                txt = ("必杀!" if ev.get("crit") else "") + f"-{ev['damage']}"
                self.callouts.append({"x": tx, "y": ty, "text": txt, "color": "gold" if ev.get("crit") else "red", "ttl": 1.1})
            elif k == "dodge":
                self.art.sound("dodge")
                t_u = self.battle.unit(ev["uid"])
                tx, ty = self.visual_pos.get(t_u.uid, (t_u.x, t_u.y))
                self.callouts.append({"x": tx, "y": ty, "text": "闪避!", "color": "blue", "ttl": 1.1})
            elif k == "heal":
                self.art.sound("heal")
                t_u = self.battle.unit(ev["target"])
                tx, ty = self.visual_pos.get(t_u.uid, (t_u.x, t_u.y))
                self.callouts.append({"x": tx, "y": ty, "text": f"+{ev['amount']}", "color": "green", "ttl": 1.1})
            elif k == "stun":
                self.art.sound("stun")
                t_u = self.battle.unit(ev["uid"])
                tx, ty = self.visual_pos.get(t_u.uid, (t_u.x, t_u.y))
                self.callouts.append({"x": tx, "y": ty, "text": f"撞墙眩晕! -{ev['damage']}", "color": "gold", "ttl": 1.4})
            elif k == "skill":
                self.art.sound("freeze")
            elif k == "battle_end":
                if ev["result"] == "victory":
                    self.art.sound("victory")
                else:
                    self.art.sound("defeat")
            break

        if self.current_anim:
            self.anim_time += dt * self.speed
            ev = self.current_anim
            durs = {
                "move": max(0.18, (len(ev.get("path", [])) - 1) * 0.18),
                "attack": 0.44,
                "heal": 0.40,
                "dodge": 0.35,
                "skill": 0.52,
                "stun": 0.48,
                "knockback": 0.25,
                "reaction": 0.35,
                "swap": 0.35,
                "round_start": 0.45,
                "battle_end": 0.30,
            }
            dur = durs.get(ev["kind"], 0.3)
            if self.anim_time >= dur:
                k = ev["kind"]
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
                    self.visual_hp[tid] = ev["hp"]
                elif k == "battle_end" and ev["result"] == "victory":
                    self._commit_battle_progress()
                    self.cleared_stages.add(LEVELS[self.stage_idx]["id"])
                self.current_anim = None
            return

        self.visual_hp = {u.uid: u.hp for u in self.battle.units}
        self.visual_pos = {u.uid: (float(u.x), float(u.y)) for u in self.battle.units}
        if not self.paused and not self.battle.result:
            self.step_wait -= dt * self.speed
            if self.step_wait <= 0:
                self.step_once()
                self.step_wait = 0.08

    def draw_title(self) -> None:
        self.art.panel(self.screen, (48, 44, 1184, 732), (20, 30, 44), GOLD)
        self.art.text(self.screen, "S U I Y U A N   ·   M I C R O - T A C T I C S", (90, 86), 16, GOLD)
        self.art.text_outlined(self.screen, "随缘 · 五关微战棋像素 Demo", (88, 122), 46, INK, (14, 20, 30))
        self.art.wrap(
            self.screen,
            "战前明牌推演 · 确定性状态机索敌与 ZOC · 火焰纹章克制与命中必杀\n我方：狂战先锋 / 元素法师 / 战地牧师 / 突击骑兵 / 神射手   |   敌方新增：重甲步兵 / 暗影刺客",
            (90, 196),
            760,
            18,
            MUTED,
            28,
        )

        # Static 5-hero showcase
        for i, job in enumerate(ALLY_ROSTER_ORDER):
            sk = CLASSES[job]["sprite_ally"]
            x = 100 + i * 145
            self.art.panel(self.screen, (x, 286, 126, 168), (28, 42, 58), (64, 86, 108))
            self.screen.blit(self.art.sprite(sk, 0, 84), (x + 21, 296))
            self.art.text(self.screen, CLASSES[job]["name"], (x + 63, 396), 16, GOLD, True)
            self.art.text(self.screen, WEAPONS[CLASSES[job]["weapon_ally"]]["name"], (x + 63, 424), 14, MUTED, True)

        # 5-stage roadmap preview
        self.art.text(self.screen, "五关地形试炼", (90, 488), 22, GOLD)
        for i, lvl in enumerate(LEVELS):
            bx = 90 + i * 222
            cleared = lvl["id"] in self.cleared_stages
            self.art.panel(self.screen, (bx, 526, 206, 118), (26, 38, 52), GREEN if cleared else (58, 74, 88))
            self.art.text(self.screen, f"第 {lvl['id']} 关 · {lvl['terrain_tag']}", (bx + 14, 540), 18, GOLD)
            self.art.wrap(self.screen, lvl["name"].split("·")[-1].strip(), (bx + 14, 574), 178, 16, INK, 22)
            self.art.text(self.screen, "已通关 ✓" if cleared else "未挑战", (bx + 14, 610), 14, GREEN if cleared else MUTED)

        self.button("开始战役（第 1 关）", (90, 678, 300, 56), lambda: self.load_stage(0), True, True)
        self.button("自由选关（1 - 5 关）", (420, 678, 300, 56), lambda: setattr(self, "scene", "select"), True)
        self.button("操作与规则说明 (F1)", (750, 678, 280, 56), lambda: setattr(self, "help", True), True)
        self.art.text(self.screen, "PYTHON 3.12 + PYGAME 2.6 · 100% 离线可玩", (90, 748), 14, MUTED)

    def draw_select(self) -> None:
        self.art.panel(self.screen, (60, 52, 1160, 716), (20, 30, 44), GOLD)
        self.art.text(self.screen, "选择关卡（可直接体验任意地形谜题）", (100, 88), 32, GOLD)
        for i, lvl in enumerate(LEVELS):
            y = 156 + i * 106
            cleared = lvl["id"] in self.cleared_stages
            self.art.panel(self.screen, (100, y, 1080, 90), (28, 42, 58), GREEN if cleared else (64, 84, 102))
            self.art.text(self.screen, f"{lvl['name']}  [{lvl['terrain_tag']}]", (124, y + 14), 22, GOLD)
            self.art.text(self.screen, lvl["subtitle"], (124, y + 50), 15, INK)
            self.button("进入关卡", (990, y + 20, 160, 48), lambda idx=i: self.load_stage(idx), True, True)
        self.button("返回标题 (ESC)", (100, 696, 220, 46), lambda: setattr(self, "scene", "title"))

    def unit_render_state(self, u) -> tuple[float, float, int, bool]:
        """Return (px, py, frame, flip) using visual_pos and strictly staged Move -> Action frames."""
        assert self.battle is not None
        vx, vy = self.visual_pos.get(u.uid, (float(u.x), float(u.y)))
        px = MAP_X + vx * CELL + CELL / 2
        py = MAP_Y + vy * CELL + CELL / 2
        frame = 0
        flip = u.team == "enemy"
        ev = self.current_anim
        if not ev:
            return px, py, frame, flip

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
            p = min(1.0, self.anim_time / 0.44)
            frame = 1 if p < 0.20 else (2 if p < 0.78 else 3)
            tx, ty = self.visual_pos.get(ev["target"], (float(self.battle.unit(ev["target"]).x), float(self.battle.unit(ev["target"]).y)))
            if tx != vx:
                flip = tx < vx
                px += (-12 if flip else 12) * math.sin(p * math.pi)
        elif k == "heal" and ev["uid"] == u.uid:
            p = min(1.0, self.anim_time / 0.40)
            frame = 1 if p < 0.20 else (2 if p < 0.78 else 3)
            tx, _ = self.visual_pos.get(ev["target"], (float(self.battle.unit(ev["target"]).x), float(self.battle.unit(ev["target"]).y)))
            if tx != vx:
                flip = tx < vx
        elif k == "skill" and ev["uid"] == u.uid:
            p = min(1.0, self.anim_time / 0.52)
            frame = 1 if p < 0.20 else (2 if p < 0.78 else 3)
        elif k == "dodge" and ev["uid"] == u.uid:
            p = min(1.0, self.anim_time / 0.35)
            frame = 1
            px += (10 if u.team == "enemy" else -10) * math.sin(p * math.pi)

        return px, py, frame, flip

    def draw_battle(self) -> None:
        b = self.battle
        assert b is not None
        lvl = LEVELS[self.stage_idx]

        # Header
        self.art.text(self.screen, f"随缘 · 微战棋   |   第 {lvl['id']}/5 关", (40, 14), 15, GOLD)
        self.art.text(self.screen, lvl["name"], (40, 36), 28, INK)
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

        # Map (40, 178, 720, 288)
        pg.draw.rect(self.screen, (58, 78, 92), (MAP_X - 3, MAP_Y - 3, MAP_W * CELL + 6, MAP_H * CELL + 6), 2)
        tick = int(self.elapsed * 3)
        for y in range(MAP_H):
            for x in range(MAP_W):
                code = b.tile(x, y)
                self.screen.blit(self.art.tile(code, x, y, tick, is_frozen=((x, y) in b.frozen_timers)), cell_rect((x, y)))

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

        # Draw units (static frame 0 when idle; only active unit animates)
        ev = self.current_anim
        dragged_unit = None
        for u in sorted(b.units, key=lambda unit: (self.visual_pos.get(unit.uid, (unit.x, unit.y))[1], self.visual_pos.get(unit.uid, (unit.x, unit.y))[0])):
            hp = self.visual_hp.get(u.uid, u.hp)
            if hp <= 0:
                continue
            if self.drag_active and self.drag_uid == u.uid:
                dragged_unit = u
                continue
            px, py, frame, flip = self.unit_render_state(u)

            if self.submode == "auto" and u.uid == self.active_uid:
                pg.draw.ellipse(self.screen, GOLD, (int(px) - 26, int(py) + 11, 52, 19), 2)
            pg.draw.ellipse(self.screen, (22, 34, 42), (int(px) - 22, int(py) + 14, 44, 14))
            pg.draw.ellipse(self.screen, BLUE if u.team == "player" else RED, (int(px) - 23, int(py) + 13, 46, 15), 2)
            self.screen.blit(self.art.sprite(u.sprite_key, frame, 64, flip=flip), (int(px) - 32, int(py) - 36))
            self.art.bar(self.screen, (int(px) - 22, int(py) + 27, 44, 5), hp, u.max_hp, GREEN if u.team == "player" else RED)
            self.art.text(self.screen, u.short, (int(px) - 28, int(py) - 33), 12, BLUE if u.team == "player" else RED)

            # Status badges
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
                self.art.text(self.screen, "".join(badges), (int(px) + 12, int(py) - 33), 12, GOLD)

            if u.uid == self.selected_uid:
                vx, vy = self.visual_pos.get(u.uid, (float(u.x), float(u.y)))
                pg.draw.rect(self.screen, GOLD, cell_rect((int(round(vx)), int(round(vy)))).inflate(-4, -4), 2)

        if dragged_unit is not None:
            mx, my = self.mouse()
            d_hp = self.visual_hp.get(dragged_unit.uid, dragged_unit.hp)
            pg.draw.ellipse(self.screen, (16, 24, 32), (mx - 20, my + 12, 40, 12))
            pg.draw.ellipse(self.screen, GOLD, (mx - 22, my + 11, 44, 14), 2)
            self.screen.blit(self.art.sprite(dragged_unit.sprite_key, 0, 64, flip=False), (mx - 32, my - 46))
            self.art.bar(self.screen, (mx - 22, my + 24, 44, 5), d_hp, dragged_unit.max_hp, GREEN)

        # Attack slash/magic/heal/skill VFX on board
        if ev and ev["kind"] == "attack":
            t_u = b.unit(ev["target"])
            vx, vy = self.visual_pos.get(t_u.uid, (float(t_u.x), float(t_u.y)))
            tx, ty = int(MAP_X + vx * CELL + CELL / 2), int(MAP_Y + vy * CELL + CELL / 2)
            if ev.get("dmg_type") == "mag":
                rad = int(12 + 24 * (self.anim_time / 0.44))
                pg.draw.circle(self.screen, PURPLE, (tx, ty), rad, 3)
            else:
                pg.draw.line(self.screen, GOLD, (tx - 18, ty - 18), (tx + 18, ty + 18), 4)
        elif ev and ev["kind"] == "heal":
            t_u = b.unit(ev["target"])
            vx, vy = self.visual_pos.get(t_u.uid, (float(t_u.x), float(t_u.y)))
            tx, ty = int(MAP_X + vx * CELL + CELL / 2), int(MAP_Y + vy * CELL + CELL / 2)
            rad = int(14 + 18 * (self.anim_time / 0.40))
            pg.draw.circle(self.screen, GREEN, (tx, ty), rad, 2)
        elif ev and ev["kind"] == "skill":
            c_u = b.unit(ev["uid"])
            vx, vy = self.visual_pos.get(c_u.uid, (float(c_u.x), float(c_u.y)))
            cx, cy = int(MAP_X + vx * CELL + CELL / 2), int(MAP_Y + vy * CELL + CELL / 2)
            rad = int(16 + 22 * (self.anim_time / 0.52))
            pg.draw.circle(self.screen, GOLD, (cx, cy), rad, 3)

        # Floating callouts
        for c in self.callouts:
            cx = int(MAP_X + c["x"] * CELL + CELL / 2)
            cy = int(MAP_Y + c["y"] * CELL + CELL / 2)
            col = {"red": RED, "gold": GOLD, "green": GREEN, "blue": BLUE}.get(c["color"], INK)
            dy = int((1.3 - c["ttl"]) * 18)
            self.art.text_outlined(self.screen, c["text"], (cx, cy - 34 - dy), 16, col, (12, 16, 24), True)

        if self.hover and not self.levelup_modal:
            self.art.cursor(self.screen, cell_rect(self.hover), self.elapsed)

        # Bottom Log + Legend Panel (x=40..760, y=482..796)
        self.art.panel(self.screen, (40, 482, 720, 314))
        self.art.text(self.screen, "战报推演日志", (56, 494), 16, GOLD)
        for i, line in enumerate(b.log[-7:]):
            col = GOLD if "奥义" in line or "必杀" in line else RED if "退场" in line or "眩晕" in line else GREEN if "恢复" in line or "胜利" in line else INK
            self.art.text(self.screen, line, (56, 522 + i * 26), 15, col)
        pg.draw.line(self.screen, (58, 74, 88), (56, 710), (744, 710))
        self.art.wrap(
            self.screen,
            "克制链(+30%命中): 剑>斧>枪>剑 | 法克重甲 | 骑克布衣 | 弓克骑刺(定身) | 刺克法牧\n地形: 河流(耗2/断冲锋/Def-1) | 沼泽(耗2/Spd-4) | 草原(+30%回避) | 城墙(阻直线/撞墙眩晕)",
            (56, 720),
            688,
            13,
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
            lv_str = f"  ·  Lv.{inspect_u.level}" if inspect_u.team == "player" else ""
            self.art.text(self.screen, f"{CLASSES[inspect_u.job]['name']}  ·  {WEAPONS[inspect_u.weapon]['name']}{lv_str}", (898, 122), 15, GOLD)
            self.art.bar(self.screen, (898, 148, 220, 10), inspect_u.hp, inspect_u.max_hp, GREEN if inspect_u.team == "player" else RED)
            self.art.text(self.screen, f"HP {inspect_u.hp}/{inspect_u.max_hp}", (1128, 143), 14, INK)
            if inspect_u.team == "player":
                self.art.bar(self.screen, (898, 164, 150, 6), inspect_u.exp, 100, BLUE)
                self.art.text(self.screen, f"EXP {inspect_u.exp}/100", (1058, 159), 12, BLUE)
            eff_s = b.eff_spd(inspect_u)
            spd_str = f"{eff_s}({inspect_u.spd})" if eff_s != inspect_u.spd else f"{eff_s}"
            self.art.text(self.screen, f"攻 {inspect_u.atk}   速 {spd_str}   防 {inspect_u.def_stat}   抗 {inspect_u.res}", (816, 178), 16, INK)
            self.art.text(self.screen, f"移 {inspect_u.mov}   技 {inspect_u.skl}   PP {inspect_u.pp}/{inspect_u.max_pp}   奥义CD {inspect_u.ult_cd}", (816, 204), 15, MUTED)

            pg.draw.line(self.screen, (58, 74, 88), (816, 232), (1228, 232))
            self.art.text(self.screen, "职业技能组", (816, 240), 16, GOLD)
            sy = 268
            for sname, sdesc in CLASSES[inspect_u.job]["skills"][:5]:
                self.art.text(self.screen, f"【{sname}】", (816, sy), 14, GOLD)
                sy = self.art.wrap(self.screen, sdesc, (822, sy + 20), 406, 13, INK, 18) + 4

            alt = CLASSES[inspect_u.job].get("alt_skill")
            if alt and inspect_u.team == "player":
                on = self.alt_skills.get(inspect_u.job, False)
                self.art.panel(self.screen, (814, 544, 416, 78), (30, 44, 60), GOLD if on else (62, 82, 100))
                self.art.text(self.screen, f"备选技能：【{alt['name']}】({'已激活' if on else '未激活'})", (826, 552), 14, GOLD if on else MUTED)
                self.art.wrap(self.screen, alt["desc"], (826, 574), 390, 13, INK, 18)
                if self.submode == "prep":
                    self.button("切换备选技能", (1070, 548, 150, 26), self.toggle_alt_skill, True, on)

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
            self.art.panel(self.screen, (220, 6, 540, 32), (34, 48, 62), GOLD)
            self.art.text(self.screen, self.notice, (490, 22), 14, INK, True)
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
    parser = argparse.ArgumentParser(description="随缘 · 五关微战棋像素 Demo")
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--stage", type=int, choices=(1, 2, 3, 4, 5))
    parser.add_argument("--auto", action="store_true")
    parser.add_argument("--frames", type=int, default=0)
    parser.add_argument("--screenshot", type=Path)
    args = parser.parse_args()
    if args.headless:
        os.environ["SDL_VIDEODRIVER"] = "dummy"
        os.environ["SDL_AUDIODRIVER"] = "dummy"
    game = Game(args.headless)
    if args.stage:
        game.load_stage(args.stage - 1, auto_start=args.auto)
    game.run(args.frames, args.screenshot)


if __name__ == "__main__":
    main()
