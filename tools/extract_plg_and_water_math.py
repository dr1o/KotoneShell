"""
Extracts:
  1. Exact 2D vector polygons (vertices, indices, colors, bounds) from:
       - PLG_UI_Battle.uasset (Battle Persona / Skill UI shapes & rectangles)
       - PLG_UI_Camp.uasset   (Camp Pause Menu circle/arc masks, SYSTEM arc, boards, etc.)
     Saves clean JSON + individual SVGs for key shapes + visual PNG contact sheets.
  2. Battle Persona UI sprite textures (T_UI_Battle_00..07) + exact material parameters
     from MM_Btl_SideColor_00, MI_Btl_SideRed_00/01, MM_BtlSillhouette, MM_UI_Camp_Wave.
"""
import json
import re
import struct
from pathlib import Path
from PIL import Image, ImageDraw

CAMP_LEG = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\camp_water_leg\P3R\Content")
BTL_LEG = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\battle_ui_leg\P3R\Content")
OUT_VEC = Path(r"C:\P3R linux port\assets\kotone_3d\ui_vectors")
OUT_BTL = Path(r"C:\P3R linux port\assets\kotone_3d\battle_ui")
QA = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\ui_vec_qa")
for d in (OUT_VEC, OUT_VEC / "svg_battle", OUT_VEC / "svg_camp", OUT_BTL, QA):
    d.mkdir(parents=True, exist_ok=True)


def read_fnames(uasset_path: Path) -> list[str]:
    b = uasset_path.read_bytes()
    off = 20
    cv_cnt = struct.unpack_from("<i", b, off)[0]
    off += 4 + cv_cnt * 20
    off += 4
    slen = struct.unpack_from("<i", b, off)[0]; off += 4
    off += (-slen * 2) if slen < 0 else slen
    off += 4
    name_count, name_offset = struct.unpack_from("<ii", b, off)
    names = []
    p = name_offset
    for _ in range(name_count):
        nlen = struct.unpack_from("<i", b, p)[0]; p += 4
        if nlen < 0:
            s = b[p : p + (-nlen) * 2].decode("utf-16-le", "ignore").rstrip("\x00")
            p += (-nlen) * 2
        else:
            s = b[p : p + nlen].decode("ascii", "ignore").rstrip("\x00")
            p += nlen
        p += 4
        names.append(s)
    return names


def parse_plg_asset(uasset_path: Path):
    """
    Parses Atlus PlgAsset (.uasset + .uexp):
      PlgData -> PlgDatas (ArrayProperty of PlgPrimitiveData structs):
        Name (NameProperty)
        Vertices (ArrayProperty of FVector: 12B each -> x, y, z)
        Indices (ArrayProperty of uint16: 2B each)
        Colors (ArrayProperty of uint32: 4B BGRA/RGBA each)
        MinX, MinY, MaxX, MaxY (FloatProperty)
    """
    names = read_fnames(uasset_path)
    b = uasset_path.with_suffix(".uexp").read_bytes()

    def read_prop_header(p):
        nidx, nnum = struct.unpack_from("<ii", b, p)
        pname = names[nidx]
        if nnum > 0:
            pname = f"{pname}_{nnum - 1}"
        p += 8
        if pname == "None":
            return "None", None, 0, p
        tidx, _tnum, sz, _arr_idx = struct.unpack_from("<iiii", b, p)
        p += 16
        return pname, names[tidx], sz, p

    def parse_primitive(p, end):
        prim = {}
        while p + 8 <= end:
            pname, ptype, sz, p = read_prop_header(p)
            if pname == "None":
                return prim, p
            if ptype == "NameProperty":
                has_guid = b[p]; p += 1
                if has_guid: p += 16
                vidx, vnum = struct.unpack_from("<ii", b, p)
                v = names[vidx] if 0 <= vidx < len(names) else f"n_{vidx}"
                if vnum > 0: v = f"{v}_{vnum - 1}"
                prim[pname] = v
                p += sz
            elif ptype == "FloatProperty":
                has_guid = b[p]; p += 1
                if has_guid: p += 16
                prim[pname] = round(struct.unpack_from("<f", b, p)[0], 3)
                p += sz
            elif ptype == "ArrayProperty":
                inner_idx, _ = struct.unpack_from("<ii", b, p); p += 8
                inner_type = names[inner_idx]
                has_guid = b[p]; p += 1
                if has_guid: p += 16
                val_end = p + sz
                cnt = struct.unpack_from("<i", b, p)[0]; p += 4
                if inner_type == "StructProperty":
                    # Struct array header: PropName(8), StructProperty(8), DataSize(4), ArrIdx(4), StructType(8), Guid(16), HasGuid(1)
                    _sn, _st, _ssz, _sa, st_idx, _ = struct.unpack_from("<QQiiQi", b, p)
                    # Actually unpack cleanly:
                    p_s = p
                    p_s += 8 + 8 + 4 + 4
                    st_name_idx, _ = struct.unpack_from("<ii", b, p_s); p_s += 8
                    st_name = names[st_name_idx]
                    p_s += 16 + 1
                    if st_name == "Vector":
                        verts = []
                        for _ in range(cnt):
                            x, y, z = struct.unpack_from("<fff", b, p_s); p_s += 12
                            verts.append([round(x, 3), round(y, 3)])
                        prim[pname] = verts
                elif inner_type == "UInt16Property":
                    prim[pname] = list(struct.unpack_from(f"<{cnt}H", b, p))
                elif inner_type == "UInt32Property":
                    prim[pname] = [f"#{c:08x}" for c in struct.unpack_from(f"<{cnt}I", b, p)]
                p = val_end
            else:
                has_guid = b[p]; p += 1
                if has_guid: p += 16
                p += sz
        return prim, p

    # Locate PlgDatas ArrayProperty directly in .uexp
    plg_datas_idx = names.index("PlgDatas")
    needle = struct.pack("<ii", plg_datas_idx, 0)
    pos = b.find(needle)
    if pos < 0:
        raise RuntimeError(f"PlgDatas not found in {uasset_path.name}")
    pname, ptype, sz, p = read_prop_header(pos)
    inner_idx, _ = struct.unpack_from("<ii", b, p); p += 8
    has_guid = b[p]; p += 1
    if has_guid: p += 16
    end = p + sz
    cnt = struct.unpack_from("<i", b, p)[0]; p += 4
    # Skip FPropertyTag for StructProperty array header (PlgPrimitiveData)
    p += 8 + 8 + 4 + 4 + 8 + 16 + 1
    shapes = {}
    for _ in range(cnt):
        prim, p = parse_primitive(p, end)
        sname = prim.get("Name", f"shape_{len(shapes)}")
        shapes[sname] = prim
    return shapes


def write_svg(shape: dict, out_path: Path, fill="#E36BA2"):
    verts = shape.get("Vertices", [])
    idxs = shape.get("Indices", [])
    if not verts or not idxs:
        return
    xs = [v[0] for v in verts]
    ys = [v[1] for v in verts]
    mnx, mxx = min(xs), max(xs)
    mny, mxy = min(ys), max(ys)
    w = max(1.0, mxx - mnx)
    h = max(1.0, mxy - mny)
    tris = []
    for i in range(0, len(idxs) - 2, 3):
        a, b_i, c = idxs[i], idxs[i + 1], idxs[i + 2]
        if a < len(verts) and b_i < len(verts) and c < len(verts):
            p1, p2, p3 = verts[a], verts[b_i], verts[c]
            tris.append(f'<polygon points="{p1[0]-mnx:.2f},{p1[1]-mny:.2f} {p2[0]-mnx:.2f},{p2[1]-mny:.2f} {p3[0]-mnx:.2f},{p3[1]-mny:.2f}"/>')
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:.2f} {h:.2f}" width="{w:.0f}" height="{h:.0f}">\n'
        f'  <g fill="{fill}" stroke="none">\n    ' + "\n    ".join(tris) + "\n  </g>\n</svg>\n"
    )
    out_path.write_text(svg, encoding="utf-8")


def render_plg_sheet(shapes: dict, out_png: Path, filter_keys=None):
    keys = [k for k in shapes.keys() if (filter_keys is None or any(f in k.lower() for f in filter_keys))]
    keys = keys[:30]
    if not keys:
        return
    cols = 5
    cell = 230
    rows = (len(keys) + cols - 1) // cols
    im = Image.new("RGB", (cols * cell, rows * cell), (22, 10, 20))
    draw = ImageDraw.Draw(im)
    for idx, k in enumerate(keys):
        sh = shapes[k]
        verts = sh.get("Vertices", [])
        idxs = sh.get("Indices", [])
        r, c = divmod(idx, cols)
        ox, oy = c * cell + 8, r * cell + 28
        draw.text((ox, r * cell + 6), f"{k[:24]} ({len(verts)}v)", fill=(255, 240, 200))
        if not verts or not idxs:
            continue
        xs = [v[0] for v in verts]; ys = [v[1] for v in verts]
        mnx, mxx = min(xs), max(xs); mny, mxy = min(ys), max(ys)
        sc = min((cell - 20) / max(1.0, mxx - mnx), (cell - 40) / max(1.0, mxy - mny))
        for i in range(0, len(idxs) - 2, 3):
            a, b_i, ci = idxs[i], idxs[i + 1], idxs[i + 2]
            if a < len(verts) and b_i < len(verts) and ci < len(verts):
                pts = [
                    (ox + (verts[a][0] - mnx) * sc, oy + (verts[a][1] - mny) * sc),
                    (ox + (verts[b_i][0] - mnx) * sc, oy + (verts[b_i][1] - mny) * sc),
                    (ox + (verts[ci][0] - mnx) * sc, oy + (verts[ci][1] - mny) * sc),
                ]
                draw.polygon(pts, fill=(235, 92, 152))
    im.save(out_png)


# 1. Parse PLG_UI_Battle & PLG_UI_Camp
for label, uasset_p, svg_dir, sheet_flt in [
    ("battle", BTL_LEG / "Xrd777/Battle/UI/Polygon/PLG_UI_Battle.uasset", OUT_VEC / "svg_battle", None),
    ("camp",   CAMP_LEG / "Xrd777/UI/Camp/Root/Plg/PLG_UI_Camp.uasset",   OUT_VEC / "svg_camp",   ("mask", "wipe", "circle", "ripple", "board", "system", "persona", "scroll", "tri", "status")),
]:
    shapes = parse_plg_asset(uasset_p)
    print(f"\n=== PLG_{label.upper()} ({len(shapes)} vector shapes) ===")
    for k, sh in list(shapes.items())[:40]:
        print(f"  {k:30s}: {len(sh.get('Vertices',[])):4d} verts, {len(sh.get('Indices',[]))//3:4d} tris | bounds=({sh.get('MinX')},{sh.get('MinY')})..({sh.get('MaxX')},{sh.get('MaxY')})")
    (OUT_VEC / f"plg_{label}_vectors.json").write_text(json.dumps(shapes, indent=2), encoding="utf-8")
    for k, sh in shapes.items():
        safe = re.sub(r"[^A-Za-z0-9_-]+", "_", k)
        write_svg(sh, svg_dir / f"{safe}.svg")
    render_plg_sheet(shapes, QA / f"plg_{label}_sheet.png", sheet_flt)

# 2. Inspect Battle Persona UI materials (especially MM_Btl_SideColor_00, MI_Btl_SideRed_00/01, MM_BtlSillhouette)
print("\n=== BATTLE UI MATERIALS & SHADER REFERENCES ===")
mat_report = {}
for m in sorted((BTL_LEG / "Xrd777/Battle/UI/Material").glob("*.uasset")):
    names = read_fnames(m)
    key_n = [n for n in names if any(k in n.lower() for k in ("t_", "caustic", "water", "wave", "speed", "color", "alpha", "mask", "uv", "panner", "time", "scroll", "noise", "ripple", "scale", "side", "sill", "persona", "skill", "blend", "holdout", "refr"))]
    mat_report[m.stem] = key_n[:50]
    if any(x in m.stem for x in ("Side", "Sill", "Frame", "LoopLine", "Encount")):
        print(f"  {m.stem}: {key_n[:20]}")

# Also decode T_UI_Battle_00..07 (non-L10N)
FORMATS = (
    (b"PF_B8G8R8A8\x00", "PF_B8G8R8A8", 4.0),
    (b"PF_DXT5\x00", "PF_DXT5", 1.0),
    (b"PF_BC7\x00", "PF_BC7", 1.0),
    (b"PF_DXT1\x00", "PF_DXT1", 0.5),
    (b"PF_DXT3\x00", "PF_DXT3", 1.0),
    (b"PF_BC4\x00", "PF_BC4", 0.5),
    (b"PF_G8\x00", "PF_G8", 1.0),
)
def decode_tex(uasset: Path):
    src = uasset.with_suffix(".uexp") if uasset.with_suffix(".uexp").exists() else uasset
    b = src.read_bytes()
    for sig, name, bpp in FORMATS:
        idx = b.rfind(sig)
        if idx != -1:
            w, h, _, _ = struct.unpack_from("<iiii", b, idx - 16)
            after_pf = idx + len(name) + 1
            p = after_pf + 8
            _, flags, _, size_disk, _ = struct.unpack_from("<iIiiq", b, p)
            data_start = p + 24
            expected = int(w * h * bpp)
            ubulk = uasset.with_suffix(".ubulk")
            raw = ubulk.read_bytes()[:expected] if ((flags & 0x100) or data_start + expected > len(b)) and ubulk.exists() else b[data_start:data_start+expected]
            if name == "PF_B8G8R8A8": return Image.frombytes("RGBA", (w, h), raw, "raw", "BGRA")
            if name == "PF_DXT5": return Image.frombytes("RGBA", (w, h), raw, "bcn", 3)
            if name == "PF_DXT1": return Image.frombytes("RGBA", (w, h), raw, "bcn", 1)
            if name == "PF_BC7": return Image.frombytes("RGBA", (w, h), raw, "bcn", 7)
            if name == "PF_BC4": return Image.frombytes("L", (w, h), raw, "bcn", 4).convert("RGBA")
            if name == "PF_G8": return Image.frombytes("L", (w, h), raw).convert("RGBA")
    return None

btl_tex_dir = BTL_LEG / "Xrd777/Battle/UI/Sprite"
if btl_tex_dir.exists():
    for p in sorted(btl_tex_dir.glob("T_UI_Battle_*.uasset")):
        try:
            im = decode_tex(p)
            if im:
                im.save(OUT_BTL / f"{p.stem}.png")
                print(f"  [BTL TEX] {p.stem}.png {im.size}")
        except Exception as e:
            print(f"  [SKIP BTL TEX] {p.name}: {e}")

(OUT_VEC / "battle_materials_report.json").write_text(json.dumps(mat_report, indent=2), encoding="utf-8")
print("DONE!")
