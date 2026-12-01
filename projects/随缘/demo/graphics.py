"""Pixel tiles, normalized 4-frame sprite loader, GBA/dark UI panels, and synth SFX."""
from __future__ import annotations

from array import array
import math
from pathlib import Path
import random
import pygame as pg

DEMO_ROOT = Path(__file__).resolve().parent

BG = (16, 24, 35)
PANEL = (25, 37, 51)
INK = (235, 228, 205)
MUTED = (145, 163, 172)
GOLD = (230, 188, 112)
BLUE = (95, 196, 229)
RED = (231, 113, 125)
GREEN = (124, 208, 162)
PURPLE = (182, 132, 232)
CREAM = (248, 240, 216)
CREAM_DARK = (232, 218, 182)
BROWN = (122, 84, 48)
BROWN_DARK = (82, 56, 32)
WOOD = (150, 108, 64)
INK_DARK = (64, 50, 40)

WIDTH, HEIGHT = 1280, 820
CELL = 72
MAP_X, MAP_Y = 40, 178


def cell_center(pos: tuple[int, int]) -> tuple[int, int]:
    return MAP_X + pos[0] * CELL + CELL // 2, MAP_Y + pos[1] * CELL + CELL // 2


def cell_rect(pos: tuple[int, int]) -> pg.Rect:
    return pg.Rect(MAP_X + pos[0] * CELL, MAP_Y + pos[1] * CELL, CELL, CELL)


class Art:
    def __init__(self):
        candidates = [
            Path("C:/Windows/Fonts/msyh.ttc"),
            Path("C:/Windows/Fonts/simhei.ttf"),
            Path("/usr/share/fonts/truetype/wqy/wqy-microhei.ttc"),
        ]
        self.font_path = next((str(p) for p in candidates if p.exists()), None)
        if self.font_path is None:
            self.font_path = pg.font.match_font("notosanscjk,wenquanyimicrohei,microsoftyahei,arialunicode")
        self.fonts: dict[int, pg.font.Font] = {}
        self.tiles: dict[tuple, pg.Surface] = {}
        self.sprites: dict[tuple, pg.Surface] = {}
        self.sprite_masks: dict[tuple, pg.mask.Mask] = {}
        self.atlases: dict[str, pg.Surface] = {}
        self.sounds: dict[str, pg.mixer.Sound] = {}
        self.muted = False

        sprites_dir = DEMO_ROOT / "assets" / "sprites"
        if sprites_dir.exists():
            for p in sprites_dir.glob("*.png"):
                self.atlases[p.stem] = pg.image.load(str(p)).convert_alpha()

        try:
            pg.mixer.init(frequency=22050, size=-16, channels=1)
            sfx_specs = (
                ("click", 660, 0.05),
                ("hit", 140, 0.14),
                ("crit", 280, 0.22),
                ("dodge", 520, 0.10),
                ("heal", 880, 0.20),
                ("freeze", 1040, 0.22),
                ("stun", 110, 0.25),
                ("phase", 440, 0.12),
                ("levelup", 740, 0.28),
                ("victory", 980, 0.35),
                ("defeat", 160, 0.35),
            )
            for name, freq, dur in sfx_specs:
                n = int(22050 * dur)
                samples = array("h", (int(1800 * math.sin(2 * math.pi * freq * i / 22050) * (1 - i / n)) for i in range(n)))
                self.sounds[name] = pg.mixer.Sound(buffer=samples)
        except pg.error:
            pass

    def sound(self, kind: str) -> None:
        if not self.muted and kind in self.sounds:
            self.sounds[kind].play()

    def font(self, size: int) -> pg.font.Font:
        if size not in self.fonts:
            self.fonts[size] = pg.font.Font(self.font_path, size)
        return self.fonts[size]

    def text(self, screen: pg.Surface, text: str, pos: tuple[int, int], size: int = 18, color=INK, center: bool = False) -> pg.Rect:
        img = self.font(size).render(str(text), True, color)
        r = img.get_rect(center=pos) if center else img.get_rect(topleft=pos)
        screen.blit(img, r)
        return r

    def text_outlined(self, screen: pg.Surface, text: str, pos: tuple[int, int], size: int = 18, color=INK, outline=(24, 30, 44), center: bool = False) -> pg.Rect:
        font = self.font(size)
        img = font.render(str(text), True, color)
        base = img.get_rect(center=pos) if center else img.get_rect(topleft=pos)
        rim = font.render(str(text), True, outline)
        for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, 1), (-1, 1), (1, -1)):
            screen.blit(rim, base.move(dx, dy))
        screen.blit(img, base)
        return base

    def wrap(self, screen: pg.Surface, text: str, pos: tuple[int, int], width: int, size: int = 16, color=MUTED, line_height: int = 24) -> int:
        x, y = pos
        line = ""
        f = self.font(size)
        for ch in str(text):
            if ch == "\n" or f.size(line + ch)[0] > width:
                self.text(screen, line, (x, y), size, color)
                y += line_height
                line = "" if ch == "\n" else ch
            else:
                line += ch
        if line:
            self.text(screen, line, (x, y), size, color)
            y += line_height
        return y

    def panel(self, screen: pg.Surface, rect, color=PANEL, border=(58, 74, 88)) -> pg.Rect:
        rect = pg.Rect(rect)
        pg.draw.rect(screen, color, rect, border_radius=8)
        pg.draw.rect(screen, border, rect, 1, border_radius=8)
        if rect.width > 26 and rect.height > 26:
            light = tuple(min(255, c + 18) for c in border)
            pg.draw.rect(screen, light, rect.inflate(-6, -6), 1, border_radius=5)
        return rect

    def gba_panel(self, screen: pg.Surface, rect, color=CREAM) -> pg.Rect:
        rect = pg.Rect(rect)
        pg.draw.rect(screen, color, rect, border_radius=6)
        pg.draw.rect(screen, BROWN_DARK, rect, 2, border_radius=6)
        pg.draw.rect(screen, BROWN, rect.inflate(-6, -6), 1, border_radius=4)
        return rect

    def cursor(self, screen: pg.Surface, rect, tick: float = 0, color=(250, 236, 170)) -> None:
        rect = pg.Rect(rect).inflate(-4, -4)
        gap = 1 + int(1.5 + 1.5 * math.sin(tick * 5))
        rect = rect.inflate(-gap * 2, -gap * 2)
        length, width = 16, 3
        corners = (
            (rect.left, rect.top, 1, 1),
            (rect.right, rect.top, -1, 1),
            (rect.left, rect.bottom, 1, -1),
            (rect.right, rect.bottom, -1, -1),
        )
        for x, y, sx, sy in corners:
            for tint, w in (((24, 30, 40), width + 2), (color, width)):
                pg.draw.line(screen, tint, (x, y), (x + sx * length, y), w)
                pg.draw.line(screen, tint, (x, y), (x, y + sy * length), w)

    def bar(
        self,
        screen: pg.Surface,
        rect,
        current: float,
        maximum: float,
        color=GREEN,
        trail: float | None = None,
        trail_color=(250, 224, 128),
    ) -> None:
        rect = pg.Rect(rect)
        pg.draw.rect(screen, (10, 18, 25), rect, border_radius=3)
        denom = max(1.0, float(maximum))
        cur_ratio = max(0.0, min(1.0, float(current) / denom))
        if trail is not None and trail > current:
            trail_ratio = max(cur_ratio, min(1.0, float(trail) / denom))
            trail_fill = pg.Rect(rect)
            trail_fill.width = max(0, int(round(rect.width * trail_ratio)))
            if trail_fill.width:
                pg.draw.rect(screen, trail_color, trail_fill, border_radius=3)
        fill = pg.Rect(rect)
        fill.width = max(0, int(round(rect.width * cur_ratio)))
        if fill.width:
            pg.draw.rect(screen, color, fill, border_radius=3)
        if rect.width >= 30:
            step = max(6, rect.width // 10)
            for x in range(rect.left + step, rect.right - 1, step):
                pg.draw.line(screen, (10, 18, 25), (x, rect.top), (x, rect.bottom - 1))
        pg.draw.rect(screen, (8, 12, 16), rect, 1, border_radius=3)

    def sprite(self, sprite_key: str, frame: int = 0, size: int = 64, dim: bool = False, flip: bool = False) -> pg.Surface:
        frame %= 4
        key = (sprite_key, frame, size, dim, flip)
        if key not in self.sprites:
            atlas = self.atlases.get(sprite_key)
            if atlas is None:
                surf = pg.Surface((size, size), pg.SRCALPHA)
                pg.draw.circle(surf, GOLD, (size // 2, size // 2), size // 3)
                return surf
            tw, th = atlas.get_width() // 4, atlas.get_height()
            img = atlas.subsurface((frame * tw, 0, tw, th)).copy()
            if size != tw:
                img = pg.transform.scale(img, (size, size))
            if dim:
                img.fill((120, 130, 140, 255), special_flags=pg.BLEND_RGBA_MULT)
            if flip:
                img = pg.transform.flip(img, True, False)
            self.sprites[key] = img
        return self.sprites[key]

    def sprite_flash(
        self,
        sprite_key: str,
        frame: int = 0,
        size: int = 64,
        flip: bool = False,
        color: tuple[int, int, int] = (255, 255, 255),
        intensity: float = 0.0,
        alpha_scale: float = 1.0,
    ) -> pg.Surface:
        """Return sprite with pixel-masked silhouette flash (strictly zero bleed into transparent pixels)."""
        base = self.sprite(sprite_key, frame, size, flip=flip)
        if intensity <= 0.01 and alpha_scale >= 0.99:
            return base
        img = base.copy()
        if intensity > 0.01:
            mask_key = (sprite_key, frame % 4, size, flip)
            mask = self.sprite_masks.get(mask_key)
            if mask is None:
                mask = pg.mask.from_surface(base, threshold=127)
                self.sprite_masks[mask_key] = mask
            flash_alpha = max(0, min(255, int(round(240 * min(1.0, intensity)))))
            overlay = mask.to_surface(setcolor=(color[0], color[1], color[2], flash_alpha), unsetcolor=(0, 0, 0, 0))
            img.blit(overlay, (0, 0))
        if alpha_scale < 0.99:
            img.set_alpha(max(0, min(255, int(round(255 * max(0.0, alpha_scale))))))
        return img

    def tile(self, code: str, x: int, y: int, tick: int = 0, is_frozen: bool = False) -> pg.Surface:
        wave = tick % 4 if code in ("~", "M", "G") else 0
        key = (code, (x * 13 + y * 7) % 6, wave, is_frozen)
        if key in self.tiles:
            return self.tiles[key]

        s = pg.Surface((24, 24))
        rng = random.Random(x * 97 + y * 23)
        base_colors = {
            ".": (76, 114, 80),
            "~": (44, 92, 134),
            "=": (132, 198, 224) if is_frozen else (126, 94, 58),
            "M": (82, 74, 58),
            "G": (52, 128, 72),
            "#": (76, 86, 100),
        }
        base = base_colors.get(code, (76, 114, 80))
        s.fill(base)

        if code == ".":
            for _ in range(9):
                a, b = rng.randrange(22), rng.randrange(22)
                pg.draw.line(s, (92, 132, 90), (a, b), (a + 1, b))
        elif code == "~":
            for b in range(3, 24, 6):
                a = (b * 3 + wave * 2) % 18
                pg.draw.line(s, (88, 152, 182), (a, b), (a + 5, b))
                pg.draw.line(s, (32, 72, 110), (a, b + 2), (a + 4, b + 2))
        elif code == "=":
            if is_frozen:
                pg.draw.rect(s, (165, 226, 245), (1, 1, 22, 22), 1)
                for cx, cy in ((5, 6), (15, 10), (9, 17)):
                    pg.draw.line(s, (220, 246, 255), (cx, cy), (cx + 4, cy - 3))
            else:
                pg.draw.rect(s, (78, 60, 44), (0, 2, 24, 20))
                for a in range(0, 24, 4):
                    pg.draw.rect(s, (164, 132, 88), (a, 4, 3, 16))
                pg.draw.line(s, (206, 174, 118), (0, 2), (24, 2), 2)
                pg.draw.line(s, (206, 174, 118), (0, 21), (24, 21), 2)
        elif code == "M":
            for _ in range(10):
                a, b = rng.randrange(21), rng.randrange(21)
                pg.draw.rect(s, (62, 54, 42), (a, b, 3, 2))
            bx = (x * 5 + wave * 3) % 16 + 3
            by = (y * 7 + wave) % 16 + 3
            pg.draw.circle(s, (124, 140, 86), (bx, by), 2, 1)
            pg.draw.circle(s, (108, 92, 132), ((bx + 9) % 18 + 3, (by + 7) % 18 + 3), 2)
        elif code == "G":
            sway = 1 if wave in (1, 2) else 0
            for gx in range(3, 22, 5):
                for gy in range(6, 23, 6):
                    pg.draw.line(s, (36, 98, 52), (gx, gy), (gx + sway, gy - 4))
                    pg.draw.line(s, (104, 184, 96), (gx + 1, gy), (gx + 1 + sway, gy - 3))
        elif code == "#":
            for b in range(0, 24, 6):
                for a in range(-3 if b % 12 else 0, 24, 8):
                    pg.draw.rect(s, (96, 106, 120), (a, b, 7, 5))
            pg.draw.rect(s, (52, 58, 68), (0, 0, 24, 24), 1)

        pg.draw.line(s, tuple(max(0, c - 12) for c in base), (0, 23), (23, 23))
        pg.draw.line(s, tuple(max(0, c - 12) for c in base), (23, 0), (23, 23))
        self.tiles[key] = pg.transform.scale(s, (CELL, CELL))
        return self.tiles[key]
