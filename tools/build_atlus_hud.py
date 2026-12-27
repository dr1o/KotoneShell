"""
Slices the official ATLUS 2048x1024 Top-Right HUD sprite sheet:
  C:/P3R linux port/assets/atlus_rips/P3R/Content/Xrd777/UI/Field/Day/T_UI_Field_Day_00_texture.png

Outputs into C:/P3R linux port/assets/hud/:
  - moon_00.png .. moon_29.png (all 30 official glowing 3D moon phases, 152x152)
  - word_holiday.png, word_weekday.png, word_darkhour.png, word_weekend.png
  - triangle_pink.png, triangle_dh.png (official downward weekday triangle)
"""
from __future__ import annotations

from pathlib import Path
from PIL import Image

SRC = Path(
    r"C:\P3R linux port\assets\atlus_rips\P3R\Content\Xrd777\UI\Field\Day\T_UI_Field_Day_00_texture.png"
)
OUT = Path(r"C:\P3R linux port\assets\hud")


def find_x_spans(im: Image.Image, min_gap: int = 16) -> list[tuple[int, int]]:
    a = im.getchannel("A")
    px = a.load()
    w, h = im.size
    ne = [any(px[x, y] > 20 for y in range(h)) for x in range(w)]
    spans: list[tuple[int, int]] = []
    in_s = False
    start = 0
    gap = 0
    for x, v in enumerate(ne):
        if v:
            if not in_s:
                start = x
                in_s = True
            gap = 0
        else:
            if in_s:
                gap += 1
                if gap >= min_gap:
                    spans.append((start, x - gap))
                    in_s = False
    if in_s:
        spans.append((start, w))
    return spans


def tint_white(im: Image.Image, rgb: tuple[int, int, int]) -> Image.Image:
    out = Image.new("RGBA", im.size, (*rgb, 255))
    out.putalpha(im.getchannel("A"))
    return out


def build_all() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sheet = Image.open(SRC).convert("RGBA")

    # 1. Slice all 30 glowing 3D Moons using exact 12-column grid (3 rows: 12 + 12 + 6 moons!)
    # Inspecting T_UI_Field_Day_00 (2048x1024): moons sit on uniform 161.2px X grid, 162px Y grid
    row_ys = [(8, 164), (170, 326), (332, 488)]
    row_counts = [12, 12, 6]
    moon_idx = 0
    for (y0, y1), count in zip(row_ys, row_counts):
        for col in range(count):
            cx = int(round(80 + col * 161.3))
            x0 = max(0, cx - 78)
            x1 = min(sheet.width, cx + 78)
            cell = sheet.crop((x0, y0, x1, y1))
            bb = cell.getbbox()
            if bb:
                cell = cell.crop(bb)
            sq = Image.new("RGBA", (152, 152), (0, 0, 0, 0))
            if cell.width > 144 or cell.height > 144:
                cell.thumbnail((144, 144), Image.Resampling.LANCZOS)
            sq.alpha_composite(cell, ((152 - cell.width) // 2, (152 - cell.height) // 2))
            sq.save(OUT / f"moon_{moon_idx:02d}.png", optimize=True)
            moon_idx += 1

    print(f"Sliced {moon_idx} official ATLUS 3D moons!")

    # 2. Slice giant HOLIDAY / WEEKDAY (y=[460..620]) and DARKHOUR / WEEKEND (y=[700..860])
    top_words = sheet.crop((0, 465, 1140, 620))
    tw_spans = find_x_spans(top_words, min_gap=22)
    for name, sp in zip(["holiday", "weekday"], tw_spans[:2]):
        crop = top_words.crop((max(0, sp[0] - 4), 0, min(top_words.width, sp[1] + 4), top_words.height))
        bb = crop.getbbox()
        if bb:
            crop = crop.crop(bb)
        crop.save(OUT / f"word_{name}.png", optimize=True)
        print(f"  word_{name}.png: {crop.size}")

    bot_words = sheet.crop((0, 710, 1160, 865))
    bw_spans = find_x_spans(bot_words, min_gap=22)
    for name, sp in zip(["darkhour", "weekend"], bw_spans[:2]):
        crop = bot_words.crop((max(0, sp[0] - 4), 0, min(bot_words.width, sp[1] + 4), bot_words.height))
        bb = crop.getbbox()
        if bb:
            crop = crop.crop(bb)
        crop.save(OUT / f"word_{name}.png", optimize=True)
        print(f"  word_{name}.png: {crop.size}")

    # 3. Slice official downward weekday triangle (▼ sits right of "7/05" around x=[1455..1545], y=[445..525])
    # Keep ONLY the largest connected alpha component so adjacent atlas slivers are 100% stripped!
    tri_region = sheet.crop((1455, 445, 1545, 525))
    a_px = tri_region.getchannel("A").load()
    tw, th = tri_region.size
    visited = [[False] * th for _ in range(tw)]
    best_comp: list[tuple[int, int]] = []
    for sx in range(tw):
        for sy in range(th):
            if a_px[sx, sy] > 20 and not visited[sx][sy]:
                stack = [(sx, sy)]
                visited[sx][sy] = True
                comp: list[tuple[int, int]] = []
                while stack:
                    cx, cy = stack.pop()
                    comp.append((cx, cy))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < tw and 0 <= ny < th and not visited[nx][ny] and a_px[nx, ny] > 20:
                            visited[nx][ny] = True
                            stack.append((nx, ny))
                if len(comp) > len(best_comp):
                    best_comp = comp

    if best_comp:
        clean_a = Image.new("L", (tw, th), 0)
        ca_px = clean_a.load()
        for cx, cy in best_comp:
            ca_px[cx, cy] = a_px[cx, cy]
        tri_clean = tri_region.copy()
        tri_clean.putalpha(clean_a)
        bb = tri_clean.getbbox()
        if bb:
            tri = tri_clean.crop(bb)
            tint_white(tri, (36, 7, 9)).save(OUT / "triangle_pink.png", optimize=True)
            tint_white(tri, (8, 36, 12)).save(OUT / "triangle_dh.png", optimize=True)
            print(f"  triangle_pink/dh.png (clean): {tri.size}")


if __name__ == "__main__":
    build_all()
