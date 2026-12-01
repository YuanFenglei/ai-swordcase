"""Extract reusable sprites from FE pixel edition and normalize generated sheets.

Output: 256x64 RGBA PNG strips (4 frames of 64x64), feet baseline y=60, binary alpha (0/255), <=32 colors.
Run: python projects/随缘/demo/tools/build_sprites.py
"""
from __future__ import annotations

from collections import deque
import json
from pathlib import Path
from PIL import Image, ImageDraw

DEMO_ROOT = Path(__file__).resolve().parents[1]
SPRITES_DIR = DEMO_ROOT / "assets" / "sprites"
SOURCE_DIR = DEMO_ROOT / "assets" / "source"
FE_ASSETS = Path(r"I:\怀旧服主干\Sword3-products\trunk\项目大脑\用户\luoyuan1\游戏\火焰纹章万紫千红像素版\assets")

REUSED_ROWS = [
    ("ally_berserker", FE_ASSETS / "units.png", 0, "Extracted from FE Pixel units.png row 0"),
    ("ally_sniper", FE_ASSETS / "units.png", 2, "Extracted from FE Pixel units.png row 2"),
    ("ally_mage", FE_ASSETS / "units.png", 3, "Extracted from FE Pixel units.png row 3"),
    ("enemy_berserker", FE_ASSETS / "enemies.png", 0, "Extracted from FE Pixel enemies.png row 0"),
    ("enemy_armored", FE_ASSETS / "enemies.png", 1, "Extracted from FE Pixel enemies.png row 1"),
    ("enemy_sniper", FE_ASSETS / "enemies.png", 2, "Extracted from FE Pixel enemies.png row 2"),
    ("enemy_mage", FE_ASSETS / "enemies.png", 3, "Extracted from FE Pixel enemies.png row 3"),
]

GENERATED_SHEETS = [
    ("ally_cavalry", SOURCE_DIR / "ally_cavalry_raw.png", 56, "Generated 16-bit 4-pose mounted lancer"),
    ("ally_cleric", SOURCE_DIR / "ally_cleric_raw.png", 54, "Generated 16-bit 4-pose battlefield cleric"),
    ("enemy_assassin", SOURCE_DIR / "enemy_assassin_raw.png", 54, "Generated 16-bit 4-pose shadow assassin"),
]


def remove_bg_floodfill(img: Image.Image) -> Image.Image:
    """Remove solid background (magenta/white/border color) via edge flood-fill."""
    img = img.convert("RGBA")
    w, h = img.size
    px = img.load()

    # Check if image already has substantial transparency
    alpha_vals = [px[x, y][3] for y in range(0, h, 4) for x in range(0, w, 4)]
    if sum(1 for a in alpha_vals if a < 20) > len(alpha_vals) * 0.25:
        img.putalpha(img.getchannel("A").point(lambda a: 255 if a >= 160 else 0))
        return img

    # Sample border pixels to find dominant background color
    corners = [px[0, 0][:3], px[w - 1, 0][:3], px[0, h - 1][:3], px[w - 1, h - 1][:3]]
    bg_r = sum(c[0] for c in corners) // 4
    bg_g = sum(c[1] for c in corners) // 4
    bg_b = sum(c[2] for c in corners) // 4

    def is_bg(r: int, g: int, b: int, a: int) -> bool:
        if a < 128:
            return True
        # Magenta chroma key check
        if r > 170 and b > 170 and g < 115:
            return True
        # Distance to border color
        if abs(r - bg_r) + abs(g - bg_g) + abs(b - bg_b) < 75:
            return True
        return False

    visited = bytearray(w * h)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        q.append((x, 0))
        q.append((x, h - 1))
    for y in range(h):
        q.append((0, y))
        q.append((w - 1, y))

    while q:
        cx, cy = q.popleft()
        idx = cy * w + cx
        if visited[idx]:
            continue
        visited[idx] = 1
        r, g, b, a = px[cx, cy]
        if is_bg(r, g, b, a):
            px[cx, cy] = (0, 0, 0, 0)
            if cx > 0:
                q.append((cx - 1, cy))
            if cx + 1 < w:
                q.append((cx + 1, cy))
            if cy > 0:
                q.append((cx, cy - 1))
            if cy + 1 < h:
                q.append((cx, cy + 1))

    # Also clean any isolated interior magenta fringe pixels
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a > 0 and r > 195 and b > 195 and g < 90:
                px[x, y] = (0, 0, 0, 0)

    img.putalpha(img.getchannel("A").point(lambda a: 255 if a >= 160 else 0))
    return img


def slice_4_frames(img: Image.Image) -> list[Image.Image]:
    """Slice a horizontal 4-pose strip into 4 frames using valley detection with equal-grid fallback."""
    w, h = img.size
    # Trim top/bottom empty space slightly? No, keep original cell height for baseline alignment
    col_counts = []
    px = img.load()
    for x in range(w):
        cnt = 0
        for y in range(h):
            if px[x, y][3] > 0:
                cnt += 1
        col_counts.append(cnt)

    # Try finding 3 split points near 0.25w, 0.50w, 0.75w where column density is minimal
    splits = [0]
    for k in (1, 2, 3):
        target = int(w * k / 4)
        lo = max(splits[-1] + w // 8, target - w // 10)
        hi = min(w - w // 8 * (4 - k), target + w // 10)
        best_x = min(range(lo, hi + 1), key=lambda x: col_counts[x])
        splits.append(best_x)
    splits.append(w)

    frames = []
    for i in range(4):
        f = img.crop((splits[i], 0, splits[i + 1], h))
        if f.getbbox() is None:
            # Fallback to exact quarters
            return [img.crop((j * w // 4, 0, (j + 1) * w // 4, h)) for j in range(4)]
        frames.append(f)
    return frames


def normalize_frames(frames: list[Image.Image], target_h: int = 54) -> Image.Image:
    """Scale 4 frames uniformly, anchor feet to y=60, quantize to <=32 colors with binary alpha."""
    boxes = [f.getbbox() for f in frames]
    assert all(b is not None for b in boxes), "Empty sprite frame detected"

    max_h = max(b[3] - b[1] for b in boxes)
    max_half_w = max(max(f.width / 2 - b[0], b[2] - f.width / 2) for f, b in zip(frames, boxes))
    scale = min(target_h / max_h, 29.0 / max(1.0, max_half_w))

    sheet = Image.new("RGBA", (256, 64), (0, 0, 0, 0))
    for i, (frame, box) in enumerate(zip(frames, boxes)):
        bw = max(1, round((box[2] - box[0]) * scale))
        bh = max(1, round((box[3] - box[1]) * scale))
        small = frame.crop(box).resize((bw, bh), Image.Resampling.NEAREST)
        x = round(32 + (box[0] - frame.width / 2) * scale)
        x = max(1, min(63 - bw, x))
        y = max(1, 60 - bh)
        sheet.paste(small, (i * 64 + x, y))

    # Quantize RGB across all 4 frames while preserving strict binary alpha
    alpha = sheet.getchannel("A").point(lambda a: 255 if a >= 128 else 0)
    quantized = sheet.quantize(colors=31, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).convert("RGBA")
    quantized.putalpha(alpha)
    return quantized


def build_all() -> dict:
    SPRITES_DIR.mkdir(parents=True, exist_ok=True)
    report = {}

    for class_id, atlas_path, row, note in REUSED_ROWS:
        src = Image.open(atlas_path).convert("RGBA")
        w, h = src.size
        cw, ch = w // 4, h // 4
        frames = []
        for col in range(4):
            f = src.crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))
            f.putalpha(f.getchannel("A").point(lambda a: 255 if a >= 160 else 0))
            # Strip stray top-border gridline specks from source atlases
            fpx = f.load()
            for yy in range(min(18, f.height)):
                for xx in range(f.width):
                    fpx[xx, yy] = (0, 0, 0, 0)
            frames.append(f)
        out = normalize_frames(frames, target_h=54)
        out_path = SPRITES_DIR / f"{class_id}.png"
        out.save(out_path)
        report[class_id] = {
            "source": str(atlas_path),
            "note": note,
            "size": list(out.size),
            "colors": len(out.getcolors(65536) or []),
            "alpha": sorted(a for _, a in (out.getchannel("A").getcolors() or [])),
        }

    for class_id, src_path, target_h, note in GENERATED_SHEETS:
        if not src_path.exists():
            raise FileNotFoundError(f"Missing generated sprite source: {src_path}")
        src = Image.open(src_path)
        clean = remove_bg_floodfill(src)
        frames = slice_4_frames(clean)
        out = normalize_frames(frames, target_h=target_h)
        out_path = SPRITES_DIR / f"{class_id}.png"
        out.save(out_path)
        report[class_id] = {
            "source": str(src_path.name),
            "note": note,
            "size": list(out.size),
            "colors": len(out.getcolors(65536) or []),
            "alpha": sorted(a for _, a in (out.getchannel("A").getcolors() or [])),
        }

    # Build 2x contact sheet over checkerboard for visual QA
    cols = 4
    rows = len(report)
    cell = 128
    label_w = 190
    board = Image.new("RGBA", (label_w + cols * cell, rows * cell), (32, 38, 48, 255))
    draw = ImageDraw.Draw(board)
    for r, class_id in enumerate(report):
        y0 = r * cell
        draw.text((12, y0 + 54), class_id, fill=(235, 228, 205, 255))
        sheet = Image.open(SPRITES_DIR / f"{class_id}.png").convert("RGBA")
        for c in range(4):
            x0 = label_w + c * cell
            # Checkerboard
            for cy in range(0, cell, 16):
                for cx in range(0, cell, 16):
                    col_fill = (52, 60, 72, 255) if ((cx // 16 + cy // 16) % 2 == 0) else (42, 49, 60, 255)
                    draw.rectangle((x0 + cx, y0 + cy, x0 + cx + 15, y0 + cy + 15), fill=col_fill)
            frame = sheet.crop((c * 64, 0, (c + 1) * 64, 64)).resize((cell, cell), Image.Resampling.NEAREST)
            board.alpha_composite(frame, (x0, y0))
        draw.line((0, y0 + cell - 1, board.width, y0 + cell - 1), fill=(70, 82, 98, 255))

    board.save(DEMO_ROOT / "assets" / "sprite_contact_sheet.png")
    (DEMO_ROOT / "assets" / "manifest.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Normalized {len(report)} sprite sheets -> {SPRITES_DIR}")
    return report


if __name__ == "__main__":
    build_all()
