"""
Extracts all Kotone Shiomi 2D texture variants directly from Femc_Project2.8.1
(.uasset / .ubulk UE4 textures: PF_B8G8R8A8, PF_DXT1, PF_DXT5, PF_BC7) into
C:\P3R linux port\assets\femc_catalog\ and builds labeled side-by-side contact sheets.
"""
from __future__ import annotations

import math
import struct
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

MOD_ROOT = Path(r"C:\Pirates Life For Me\Reloaded II\Mods\Femc_Project2.8.1")
OUT_ROOT = Path(r"C:\P3R linux port\assets\femc_catalog")

FORMATS = (
    (b"PF_B8G8R8A8\x00", "PF_B8G8R8A8", 4.0),
    (b"PF_DXT5\x00", "PF_DXT5", 1.0),
    (b"PF_BC7\x00", "PF_BC7", 1.0),
    (b"PF_DXT1\x00", "PF_DXT1", 0.5),
    (b"PF_DXT3\x00", "PF_DXT3", 1.0),
)


def decode_ue4_uasset(uasset: Path) -> Image.Image:
    """Decode Mip 0 of a UE4.27 P3R Texture2D .uasset (+ optional .ubulk) into RGBA Image."""
    b = uasset.read_bytes()
    fmt = None
    pf_pos = -1
    bpp = 1.0
    for sig, name, bpp_val in FORMATS:
        idx = b.rfind(sig)
        if idx != -1:
            fmt = name
            pf_pos = idx
            bpp = bpp_val
            break
    if fmt is None:
        raise ValueError(f"Unsupported pixel format in {uasset.name}")

    w, h, _packed, _slen = struct.unpack_from("<iiii", b, pf_pos - 16)
    if not (16 <= w <= 8192 and 16 <= h <= 8192):
        raise ValueError(f"Invalid dimensions {w}x{h} in {uasset.name}")

    after_pf = pf_pos + len(fmt) + 1
    _first_mip, _mip_count = struct.unpack_from("<ii", b, after_pf)
    p = after_pf + 8
    _cooked, flags, _elem_cnt, size_disk, _offset = struct.unpack_from("<iIiiq", b, p)
    data_start = p + 24

    expected = int(w * h * bpp)
    ubulk = uasset.with_suffix(".ubulk")
    if (flags & 0x100) and ubulk.exists() and ubulk.stat().st_size >= expected:
        raw = ubulk.read_bytes()[:expected]
    elif ubulk.exists() and (data_start + expected > len(b)) and ubulk.stat().st_size >= expected:
        raw = ubulk.read_bytes()[:expected]
    else:
        raw = b[data_start : data_start + max(size_disk, expected)]
        if len(raw) < expected:
            raise ValueError(f"Truncated payload ({len(raw)} < {expected}) in {uasset.name}")
        raw = raw[:expected]

    if fmt == "PF_B8G8R8A8":
        return Image.frombytes("RGBA", (w, h), raw, "raw", "BGRA")
    if fmt == "PF_DXT5":
        return Image.frombytes("RGBA", (w, h), raw, "bcn", 3)
    if fmt == "PF_DXT1":
        return Image.frombytes("RGBA", (w, h), raw, "bcn", 1)
    if fmt == "PF_DXT3":
        return Image.frombytes("RGBA", (w, h), raw, "bcn", 2)
    if fmt == "PF_BC7":
        return Image.frombytes("RGBA", (w, h), raw, "bcn", 7)
    raise ValueError(f"Unhandled format {fmt}")


def trim_transparent(img: Image.Image, pad: int = 8) -> Image.Image:
    bbox = img.getbbox()
    if not bbox:
        return img
    x0, y0, x1, y1 = bbox
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(img.width, x1 + pad)
    y1 = min(img.height, y1 + pad)
    return img.crop((x0, y0, x1, y1))


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for path in (
        r"C:\Windows\Fonts\bahnschrift.ttf",
        r"C:\Windows\Fonts\segoeuib.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
    ):
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                pass
    return ImageFont.load_default()


def build_contact_sheet(
    title: str,
    items: list[tuple[str, Path]],
    out_path: Path,
    cols: int = 3,
    thumb_w: int = 480,
    thumb_h: int = 320,
    trim: bool = True,
    cell_bg: tuple[int, int, int, int] = (32, 28, 40, 255),
) -> None:
    if not items:
        return
    rows = math.ceil(len(items) / cols)
    pad = 20
    header_h = 68
    label_h = 36
    cell_w = thumb_w + 16
    cell_h = thumb_h + label_h + 16

    sheet_w = pad + cols * (cell_w + pad)
    sheet_h = header_h + pad + rows * (cell_h + pad)

    canvas = Image.new("RGBA", (sheet_w, sheet_h), (13, 13, 17, 255))
    draw = ImageDraw.Draw(canvas)
    f_title = load_font(34)
    f_label = load_font(22)

    # P3R Kotone Pink header bar
    draw.rectangle([0, 0, sheet_w, header_h], fill=(20, 18, 27, 255))
    draw.rectangle([0, header_h - 4, sheet_w, header_h], fill=(255, 77, 136, 255))
    draw.polygon([(0, 0), (36, 0), (18, header_h - 4), (0, header_h - 4)], fill=(255, 77, 136, 255))
    draw.text((50, 14), title, fill=(255, 255, 255, 255), font=f_title)

    for idx, (label, img_path) in enumerate(items):
        r = idx // cols
        c = idx % cols
        cx = pad + c * (cell_w + pad)
        cy = header_h + pad + r * (cell_h + pad)

        # Crisp dark card with subtle border
        draw.rectangle([cx, cy, cx + cell_w, cy + cell_h], fill=(24, 21, 32, 255), outline=(255, 77, 136, 180), width=2)
        # Card backing for transparent PNGs
        draw.rectangle([cx + 8, cy + 8, cx + 8 + thumb_w, cy + 8 + thumb_h], fill=cell_bg)

        try:
            im = Image.open(img_path).convert("RGBA")
            if trim:
                im = trim_transparent(im, pad=4)
            im.thumbnail((thumb_w, thumb_h), Image.Resampling.LANCZOS)
            ox = cx + 8 + (thumb_w - im.width) // 2
            oy = cy + 8 + (thumb_h - im.height) // 2
            canvas.alpha_composite(im, (ox, oy))
        except Exception as e:
            draw.text((cx + 20, cy + 40), f"ERR: {e}", fill=(255, 100, 100, 255), font=f_label)

        # Label bar
        ly = cy + 8 + thumb_h + 4
        draw.rectangle([cx + 2, ly, cx + cell_w - 2, cy + cell_h - 2], fill=(255, 77, 136, 255))
        draw.text((cx + 12, ly + 4), label, fill=(255, 255, 255, 255), font=f_label)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out_path, "PNG", optimize=True)
    print(f"  [SHEET] {out_path.name} ({len(items)} items, {sheet_w}x{sheet_h})")


def extract_category(
    cat_name: str,
    glob_patterns: list[str],
    out_subdir: str,
    prefix_artist: bool = True,
) -> list[tuple[str, Path]]:
    cat_dir = MOD_ROOT / "2d" / cat_name
    out_dir = OUT_ROOT / out_subdir
    out_dir.mkdir(parents=True, exist_ok=True)
    results: list[tuple[str, Path]] = []

    if not cat_dir.exists():
        return results

    for artist_dir in sorted(cat_dir.iterdir()):
        if not artist_dir.is_dir():
            continue
        artist = artist_dir.name
        matched = None
        for pat in glob_patterns:
            hits = [
                h for h in sorted(artist_dir.rglob(pat))
                if "L10N" not in h.parts or "en" in h.parts
            ]
            # Prefer non-L10N if available
            non_l10n = [h for h in hits if "L10N" not in h.parts]
            if non_l10n:
                matched = non_l10n[0]
                break
            if hits:
                matched = hits[0]
                break
        if not matched:
            continue
        out_name = f"{artist}_{matched.stem}.png" if prefix_artist else f"{matched.stem}.png"
        out_png = out_dir / out_name
        try:
            img = decode_ue4_uasset(matched)
            img.save(out_png, "PNG")
            results.append((artist, out_png))
            print(f"  [{cat_name}] {artist} -> {out_png.name} ({img.width}x{img.height})")
        except Exception as e:
            print(f"  [SKIP {cat_name}/{artist}] {matched.name}: {e}")

    return results


def main() -> None:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)

    # 1. PartyPanel (Esa & Kris — Camp_06 black bars, Camp_07 pink bars, PartyPanel_00 badges)
    print("=== 1. Extracting PartyPanel (Esa & Kris) ===")
    pp_items: list[tuple[str, Path]] = []
    pp_out = OUT_ROOT / "1_PartyPanels"
    pp_out.mkdir(parents=True, exist_ok=True)
    for artist in ("Esa", "Kris"):
        ad = MOD_ROOT / "2d" / "PartyPanel" / artist
        if not ad.exists():
            continue
        for tex_name, label_suffix in [
            ("T_UI_Camp_06_texture.uasset", "Bars (Dark)"),
            ("T_UI_Camp_07_texture.uasset", "Bars (Alpha)"),
            ("T_UI_Camp_PartyPanel_00_texture.uasset", "Badges"),
            ("T_UI_Battle_PartyPanel_01_texture.uasset", "Battle Panel"),
        ]:
            hits = [h for h in sorted(ad.rglob(tex_name)) if "L10N" not in h.parts]
            if not hits:
                hits = [h for h in sorted(ad.rglob(tex_name)) if "en" in h.parts]
            if hits:
                out_png = pp_out / f"{artist}_{hits[0].stem}.png"
                try:
                    img = decode_ue4_uasset(hits[0])
                    img.save(out_png, "PNG")
                    pp_items.append((f"{artist} — {label_suffix}", out_png))
                    print(f"  [PartyPanel] {artist} {tex_name} ({img.width}x{img.height})")
                except Exception as e:
                    print(f"  [SKIP PartyPanel/{artist}] {tex_name}: {e}")
    build_contact_sheet(
        "1. PARTY PANELS & BARS (Esa vs Kris)",
        pp_items,
        OUT_ROOT / "_SHEET_1_PartyPanels.png",
        cols=2,
        thumb_w=640,
        thumb_h=480,
        trim=True,
    )

    # 2. Shard — Kotone Status Character Portraits (11 artists)
    print("=== 2. Extracting Shard / Status Portraits (11 artists) ===")
    shard_items = extract_category(
        "Shard",
        ["T_UI_Camp_Status_Character_0001.uasset", "*Status_Character*.uasset"],
        "2_StatusPortraits_Shard",
    )
    build_contact_sheet(
        "2. KOTONE STATUS / SHARD PORTRAITS (11 Artists)",
        shard_items,
        OUT_ROOT / "_SHEET_2_StatusPortraits_Shard.png",
        cols=4,
        thumb_w=380,
        thumb_h=380,
        trim=True,
    )

    # 3. LevelUp — Kotone Duotone Battle Result Portraits (9 artists)
    print("=== 3. Extracting LevelUp / Result Portraits (9 artists) ===")
    lvl_items = extract_category(
        "LevelUp",
        ["T_UI_Battle_Result_01_texture.uasset"],
        "3_LevelUpPortraits",
    )
    build_contact_sheet(
        "3. KOTONE LEVEL-UP DUOTONE PORTRAITS (9 Artists)",
        lvl_items,
        OUT_ROOT / "_SHEET_3_LevelUpPortraits.png",
        cols=3,
        thumb_w=540,
        thumb_h=280,
        trim=False,
        cell_bg=(255, 255, 255, 255),
    )

    # 4. Cutin — Kotone Battle Cut-in Banners (4 artists)
    print("=== 4. Extracting Battle Cut-ins (4 artists) ===")
    cutin_items = extract_category(
        "Cutin",
        ["T_Btl_Catin_PC0001.uasset", "*.uasset"],
        "4_Cutins",
    )
    build_contact_sheet(
        "4. KOTONE BATTLE CUT-INS (4 Artists)",
        cutin_items,
        OUT_ROOT / "_SHEET_4_Cutins.png",
        cols=2,
        thumb_w=640,
        thumb_h=260,
        trim=True,
    )

    # 5. AOA — All-Out Attack Finish Art (14 artists, School A1 + SEES B1)
    print("=== 5. Extracting AOA Portraits (14 artists) ===")
    aoa_a1 = extract_category("AOA", ["*A1.uasset"], "5_AOA_School")
    build_contact_sheet(
        "5. KOTONE ALL-OUT ATTACK — SCHOOL (14 Artists)",
        aoa_a1,
        OUT_ROOT / "_SHEET_5_AOA_School.png",
        cols=4,
        thumb_w=420,
        thumb_h=260,
        trim=True,
    )

    # 6. UnrealEssentials Commu / Social Link Bustups (sample SEES + Kotone UI sheets)
    print("=== 6. Extracting Social Link / Commu Bustups ===")
    commu_dir = MOD_ROOT / r"UnrealEssentials\P3R\Content\Xrd777\UI\Camp\Commu\Textures"
    commu_out = OUT_ROOT / "6_Commu_SocialLink"
    commu_out.mkdir(parents=True, exist_ok=True)
    commu_items: list[tuple[str, Path]] = []
    if commu_dir.exists():
        for u in sorted(commu_dir.glob("*.uasset"))[:12]:
            out_png = commu_out / f"{u.stem}.png"
            try:
                img = decode_ue4_uasset(u)
                img.save(out_png, "PNG")
                commu_items.append((u.stem.replace("T_UI_Camp_Commu_Bustup_", "Commu "), out_png))
            except Exception as e:
                print(f"  [SKIP Commu] {u.name}: {e}")
    build_contact_sheet(
        "6. SOCIAL LINK / COMMU PINK BUSTUPS",
        commu_items,
        OUT_ROOT / "_SHEET_6_Commu_Bustups.png",
        cols=4,
        thumb_w=340,
        thumb_h=340,
        trim=True,
    )

    print("=== CATALOG EXTRACTION COMPLETE ===")


if __name__ == "__main__":
    main()
