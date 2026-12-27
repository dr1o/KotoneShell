"""
Decodes FeMC Reloaded's 6-frame walking Kotone Shop silhouette vector meshes:
  PLG_UI_SimpleShop_01.uasset .. PLG_UI_SimpleShop_06.uasset
and renders razor-sharp 2x supersampled transparent PNG frames into:
  C:/P3R linux port/assets/shop/kotone_walk_01..06_{pink|dh}.png
"""
from __future__ import annotations

import struct
from pathlib import Path
from PIL import Image, ImageDraw

SRC_DIR = Path(
    r"C:\Pirates Life For Me\Reloaded II\Mods\Femc_Project2.8.1\UnrealEssentials\P3R\Content\Xrd777\UI\Facility\SimpleShop"
)
OUT_DIR = Path(r"C:\P3R linux port\assets\shop")


def parse_plg_uasset(path: Path) -> list[dict]:
    d = path.read_bytes()
    pos = d.index(b"/Game/Xrd777") - 1
    names: list[str] = []
    while pos < len(d):
        ln = d[pos]
        if ln == 0 or pos + 1 + ln >= len(d):
            break
        s = d[pos + 1 : pos + 1 + ln]
        if not all(32 <= b < 127 for b in s):
            break
        names.append(s.decode("ascii"))
        pos += 1 + ln
        if pos < len(d) and d[pos] == 0:
            pos += 1

    v_idx = names.index("Vertices")
    i_idx = names.index("Indices")
    c_idx = names.index("Colors")
    a_idx = names.index("ArrayProperty")
    n_idx = names.index("Name")
    np_idx = names.index("NameProperty")

    def find_all(pat: bytes) -> list[int]:
        res: list[int] = []
        cur = 0
        while True:
            k = d.find(pat, cur)
            if k < 0:
                break
            res.append(k)
            cur = k + 1
        return res

    v_offs = find_all(struct.pack("<QQ", v_idx, a_idx))
    i_offs = find_all(struct.pack("<QQ", i_idx, a_idx))
    c_offs = find_all(struct.pack("<QQ", c_idx, a_idx))
    n_offs = find_all(struct.pack("<QQ", n_idx, np_idx))

    layers: list[dict] = []
    for k in range(len(v_offs)):
        # Vertices ArrayProperty: <Q name><Q type><Q size><Q innerType><B hasGuid>
        # For StructProperty array of Vector, inner FPropertyTag follows!
        vo = v_offs[k]
        v_size = struct.unpack_from("<Q", d, vo + 16)[0]
        # Skip outer tag (33 bytes) -> count (4 bytes) -> inner StructProperty FPropertyTag:
        # In UE4, Vector array payload starts after inner tag's 17-byte GUID+0; easiest exact calc:
        # Payload ends at vo + 33 + v_size, and the last (cnt * 12) bytes of payload are the Vectors!
        v_end = vo + 33 + v_size
        v_cnt = struct.unpack_from("<I", d, vo + 33)[0]
        v_start = v_end - v_cnt * 12
        verts = [
            struct.unpack_from("<fff", d, v_start + j * 12)[:2]
            for j in range(v_cnt)
        ]

        # Indices ArrayProperty (UInt16Property): outer tag 33 bytes + count (4 bytes) + cnt*2
        io = i_offs[k]
        i_size = struct.unpack_from("<Q", d, io + 16)[0]
        i_cnt = struct.unpack_from("<I", d, io + 33)[0]
        i_start = io + 33 + i_size - i_cnt * 2
        indices = list(struct.unpack_from(f"<{i_cnt}H", d, i_start))

        # Colors ArrayProperty (UInt32Property): outer tag 33 bytes + count (4 bytes) + cnt*4
        co = c_offs[k]
        c_size = struct.unpack_from("<Q", d, co + 16)[0]
        c_cnt = struct.unpack_from("<I", d, co + 33)[0]
        c_start = co + 33 + c_size - c_cnt * 4
        colors = list(struct.unpack_from(f"<{c_cnt}I", d, c_start))

        # NameProperty: <Q name><Q type><Q size=8><B hasGuid><Q fnameIdx>
        no = n_offs[k]
        fname_idx = struct.unpack_from("<I", d, no + 25)[0]
        layer_name = names[fname_idx] if fname_idx < len(names) else f"Layer{k}"

        layers.append(
            {
                "name": layer_name,
                "verts": verts,
                "indices": indices,
                "colors": colors,
            }
        )
    return layers


def render_frame(layers: list[dict], bbox: tuple[float, float, float, float], dark_hour: bool) -> Image.Image:
    min_x, min_y, max_x, max_y = bbox
    pad = 12.0
    bw = (max_x - min_x) + pad * 2
    bh = (max_y - min_y) + pad * 2

    # 2x supersampled render -> crisp 1x downscale (target height ~560px)
    out_h = 560
    out_w = max(1, int(round(out_h * (bw / bh))))
    ss = 2
    W, H = out_w * ss, out_h * ss
    scale = (H / bh)

    def to_px(vx: float, vy: float) -> tuple[float, float]:
        return ((vx - min_x + pad) * scale, (vy - min_y + pad) * scale)

    # Render combined silhouette alpha first for the iconic P3R Shop offset black drop-shadow!
    comb_mask = Image.new("L", (W, H), 0)
    cdraw = ImageDraw.Draw(comb_mask)
    layer_masks: list[tuple[str, Image.Image]] = []

    for layer in layers:
        verts = layer["verts"]
        indices = layer["indices"]
        colors = layer["colors"]
        lname = layer["name"].lower()

        mask = Image.new("L", (W, H), 0)
        mdraw = ImageDraw.Draw(mask)
        for t in range(0, len(indices) - 2, 3):
            i0, i1, i2 = indices[t], indices[t + 1], indices[t + 2]
            if i0 >= len(verts) or i1 >= len(verts) or i2 >= len(verts):
                continue
            if (
                (colors[i0] & 0xFF) == 0
                or (colors[i1] & 0xFF) == 0
                or (colors[i2] & 0xFF) == 0
            ):
                continue
            p0 = to_px(*verts[i0])
            p1 = to_px(*verts[i1])
            p2 = to_px(*verts[i2])
            mdraw.polygon([p0, p1, p2], fill=255)
            cdraw.polygon([p0, p1, p2], fill=255)
        layer_masks.append((lname, mask))

    # 1) Subtle crisp obsidian drop-silhouette offset (+14px right at 2x = +7px logical, exact Shop look!)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shadow_im = Image.new("RGBA", (W, H), (14, 4, 10, 235))
    img.paste(shadow_im, (14, -4), comb_mask)

    # 2) Paint White + FeMC Crimson-Rose Gradient layers cleanly on top
    for lname, mask in layer_masks:
        if "black" in lname:
            fill_im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            fpx = fill_im.load()
            for y in range(H):
                t = y / max(1, H - 1)
                if dark_hour:
                    r = int(16 + (6 - 16) * t)
                    g = int(185 + (95 - 185) * t)
                    b = int(129 + (70 - 129) * t)
                else:
                    r = int(235 + (142 - 235) * t)
                    g = int(22 + (14 - 22) * t)
                    b = int(88 + (66 - 88) * t)
                for x in range(W):
                    fpx[x, y] = (r, g, b, 255)
            img.paste(fill_im, (0, 0), mask)
        else:
            white_im = Image.new("RGBA", (W, H), (255, 255, 255, 255))
            img.paste(white_im, (0, 0), mask)

    return img.resize((out_w, out_h), Image.Resampling.LANCZOS)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    all_frames = []
    min_x = 1e9
    min_y = 1e9
    max_x = -1e9
    max_y = -1e9

    for idx in range(1, 7):
        p = SRC_DIR / f"PLG_UI_SimpleShop_0{idx}.uasset"
        layers = parse_plg_uasset(p)
        all_frames.append((idx, layers))
        for ly in layers:
            for vx, vy in ly["verts"]:
                if vx < min_x: min_x = vx
                if vy < min_y: min_y = vy
                if vx > max_x: max_x = vx
                if vy > max_y: max_y = vy
        print(f"Parsed Frame 0{idx}: {[(l['name'], len(l['verts']), len(l['indices'])//3) for l in layers]}")

    bbox = (min_x, min_y, max_x, max_y)
    print("Shared bbox:", bbox)
    for idx, layers in all_frames:
        im_pink = render_frame(layers, bbox, dark_hour=False)
        im_dh = render_frame(layers, bbox, dark_hour=True)
        im_pink.save(OUT_DIR / f"kotone_walk_0{idx}_pink.png", optimize=True)
        im_dh.save(OUT_DIR / f"kotone_walk_0{idx}_dh.png", optimize=True)
    print(f"Rendered 6x2 walking Kotone frames ({im_pink.size}) to {OUT_DIR}")


if __name__ == "__main__":
    main()
