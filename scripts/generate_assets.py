#!/usr/bin/env python3
"""Generate crisp 4x-supersampled macOS AppIcon assets and brand PNGs for Strata."""

import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
APPICON_DIR = ROOT / "Strata" / "Assets.xcassets" / "AppIcon.appiconset"
BRAND_DIR = ROOT / "assets" / "brand"

ICON_SPECS = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]


def squircle_polygon(cx: float, cy: float, half_size: float, n: float = 4.6, steps: int = 360):
    pts = []
    for i in range(steps):
        theta = (2.0 * math.pi * i) / steps
        ct = math.cos(theta)
        st = math.sin(theta)
        x = cx + half_size * math.copysign(abs(ct) ** (2.0 / n), ct)
        y = cy + half_size * math.copysign(abs(st) ** (2.0 / n), st)
        pts.append((x, y))
    return pts


def lerp_color(c1, c2, t: float):
    return tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(len(c1)))


def draw_rounded_bar_polygon(draw, cx, cy, width, height, skew_x, radius, fill_rgba, outline_rgba=None, outline_w=4):
    # Create an offscreen mask/patch for crisp rotated/perspective bar or rounded parallelogram
    pass


def render_master_icon(size: int = 1024) -> Image.Image:
    # 2x supersample (2048px) for ultra-clean anti-aliasing, fast enough in ~1s
    S = size * 2
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # macOS icon grid inset (~100/1024 padding each side)
    pad = S * (100.0 / 1024.0)
    cx, cy = S / 2.0, S / 2.0
    half = (S - 2 * pad) / 2.0

    # 1. Soft outer drop shadow under the squircle
    shadow_mask = Image.new("L", (S, S), 0)
    sd = ImageDraw.Draw(shadow_mask)
    sd.polygon(squircle_polygon(cx, cy + S * 0.018, half), fill=150)
    shadow_mask = shadow_mask.filter(ImageFilter.GaussianBlur(radius=S * 0.028))
    shadow_layer = Image.new("RGBA", (S, S), (4, 8, 22, 255))
    shadow_layer.putalpha(shadow_mask)
    img = Image.alpha_composite(img, shadow_layer)

    # 2. Squircle clipping mask
    clip_mask = Image.new("L", (S, S), 0)
    cd = ImageDraw.Draw(clip_mask)
    cd.polygon(squircle_polygon(cx, cy, half), fill=255)

    # 3. Deep Obsidian-Indigo Atmospheric Gradient Background
    bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    bg_draw = ImageDraw.Draw(bg)
    top_col = (13, 18, 38)
    mid_col = (19, 27, 56)
    bot_col = (11, 15, 32)
    y0 = int(cy - half)
    y1 = int(cy + half)
    for y in range(max(0, y0), min(S, y1 + 1)):
        t = (y - y0) / max(1, (y1 - y0))
        if t < 0.55:
            col = lerp_color(top_col, mid_col, t / 0.55)
        else:
            col = lerp_color(mid_col, bot_col, (t - 0.55) / 0.45)
        bg_draw.line([(0, y), (S, y)], fill=col + (255,))

    # Subtle ambient prism aura behind strata layers
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([S * 0.16, S * 0.18, S * 0.78, S * 0.80], fill=(56, 189, 248, 36))
    gd.ellipse([S * 0.28, S * 0.26, S * 0.86, S * 0.84], fill=(139, 92, 246, 32))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=S * 0.09))
    bg = Image.alpha_composite(bg, glow)

    # Subtle dot matrix / grid texture
    grid = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(grid)
    step = int(S * 0.045)
    for gx in range(int(pad + step), int(S - pad), step):
        for gy in range(int(pad + step), int(S - pad), step):
            gdraw.ellipse([gx - 2, gy - 2, gx + 2, gy + 2], fill=(255, 255, 255, 14))
    bg = Image.alpha_composite(bg, grid)

    # 4. Five Luminous Category Strata Layers (fanned diagonally / stacked in crisp depth)
    # Colors: Audio (Cyan), Video (Violet), Images (Coral-Amber), Documents (Emerald), Code (Electric Blue)
    strata_palette = [
        ((34, 211, 238), (6, 182, 212)),   # Audio - Cyan
        ((167, 139, 250), (124, 58, 237)), # Video - Violet
        ((251, 146, 60), (244, 63, 94)),   # Images - Amber/Coral
        ((52, 211, 153), (16, 185, 129)),  # Documents - Emerald
        ((96, 165, 250), (37, 99, 235)),   # Code - Electric Blue
    ]

    strata_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for idx, (c_left, c_right) in enumerate(strata_palette):
        # 5 stacked isometric-inspired sleek pill slabs descending neatly
        layer_y = S * (0.285 + idx * 0.098)
        layer_h = S * 0.068
        left_x = S * (0.21 + (4 - idx) * 0.010)
        right_x = S * (0.76 - (4 - idx) * 0.012)
        if idx == 4:
            left_x = S * 0.21
            right_x = S * 0.77

        # Drop shadow per slab
        slab_shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ssd = ImageDraw.Draw(slab_shadow)
        ssd.rounded_rectangle(
            [left_x, layer_y + S * 0.012, right_x, layer_y + layer_h + S * 0.012],
            radius=layer_h * 0.34,
            fill=(2, 6, 18, 125),
        )
        slab_shadow = slab_shadow.filter(ImageFilter.GaussianBlur(radius=S * 0.012))
        strata_layer = Image.alpha_composite(strata_layer, slab_shadow)

        # Gradient fill bar clipped to rounded rectangle
        bar = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        bdraw = ImageDraw.Draw(bar)
        x_start = int(left_x)
        x_end = int(right_x)
        y_top = int(layer_y)
        y_bot = int(layer_y + layer_h)
        for x in range(x_start, x_end + 1):
            t = (x - x_start) / max(1, (x_end - x_start))
            c = lerp_color(c_left, c_right, t)
            # Translucent glass sheen
            bdraw.line([(x, y_top), (x, y_bot)], fill=c + (235,))

        # Top specular highlight stripe inside the bar
        bdraw.line(
            [(x_start, y_top + 3), (x_end, y_top + 3)],
            fill=(255, 255, 255, 130),
            width=max(2, int(S * 0.003)),
        )

        bar_mask = Image.new("L", (S, S), 0)
        bm_draw = ImageDraw.Draw(bar_mask)
        bm_draw.rounded_rectangle([left_x, layer_y, right_x, layer_y + layer_h], radius=layer_h * 0.34, fill=255)
        bar.putalpha(Image.composite(bar.getchannel("A"), Image.new("L", (S, S), 0), bar_mask))
        strata_layer = Image.alpha_composite(strata_layer, bar)

        # Crisp subtle indicator dot / code glyph accent on left of slab
        dot_cx = left_x + layer_h * 0.50
        dot_cy = layer_y + layer_h * 0.50
        dot_r = layer_h * 0.16
        d_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        dd = ImageDraw.Draw(d_layer)
        dd.ellipse([dot_cx - dot_r, dot_cy - dot_r, dot_cx + dot_r, dot_cy + dot_r], fill=(255, 255, 255, 225))
        # Short line bar representing indexed file token
        line_x1 = dot_cx + dot_r * 2.2
        line_x2 = right_x - layer_h * (0.45 + (idx % 2) * 0.85)
        dd.rounded_rectangle(
            [line_x1, dot_cy - dot_r * 0.45, line_x2, dot_cy + dot_r * 0.45],
            radius=dot_r * 0.45,
            fill=(255, 255, 255, 135),
        )
        strata_layer = Image.alpha_composite(strata_layer, d_layer)

    bg = Image.alpha_composite(bg, strata_layer)

    # 5. Precision Fuzzy-Finder Prism / Magnifying Lens Overlay (Bottom-Right Quadrant)
    lens_cx = S * 0.640
    lens_cy = S * 0.620
    lens_r = S * 0.142

    # Lens shadow
    lens_shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    lsd = ImageDraw.Draw(lens_shadow)
    lsd.ellipse(
        [lens_cx - lens_r, lens_cy - lens_r + S * 0.016, lens_cx + lens_r, lens_cy + lens_r + S * 0.016],
        outline=(4, 8, 22, 175),
        width=int(S * 0.034),
    )
    handle_dx = math.cos(math.radians(45))
    handle_dy = math.sin(math.radians(45))
    hx1 = lens_cx + (lens_r * 0.90) * handle_dx
    hy1 = lens_cy + (lens_r * 0.90) * handle_dy + S * 0.016
    hx2 = lens_cx + (lens_r * 1.46) * handle_dx
    hy2 = lens_cy + (lens_r * 1.46) * handle_dy + S * 0.016
    lsd.line([(hx1, hy1), (hx2, hy2)], fill=(4, 8, 22, 175), width=int(S * 0.044))
    lens_shadow = lens_shadow.filter(ImageFilter.GaussianBlur(radius=S * 0.014))
    bg = Image.alpha_composite(bg, lens_shadow)

    # Lens translucent glass tint inside ring
    lens_glass = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    lgd = ImageDraw.Draw(lens_glass)
    lgd.ellipse(
        [lens_cx - lens_r, lens_cy - lens_r, lens_cx + lens_r, lens_cy + lens_r],
        fill=(224, 242, 254, 48),
    )
    # Specular arc inside lens
    lgd.arc(
        [lens_cx - lens_r * 0.72, lens_cy - lens_r * 0.72, lens_cx + lens_r * 0.72, lens_cy + lens_r * 0.72],
        start=205,
        end=265,
        fill=(255, 255, 255, 165),
        width=max(3, int(S * 0.010)),
    )
    bg = Image.alpha_composite(bg, lens_glass)

    # Lens handle + crisp silver-white bezel
    lens_ring = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    lrd = ImageDraw.Draw(lens_ring)
    hy1_main = lens_cy + (lens_r * 0.90) * handle_dy
    hy2_main = lens_cy + (lens_r * 1.46) * handle_dy
    hx1_main = lens_cx + (lens_r * 0.90) * handle_dx
    hx2_main = lens_cx + (lens_r * 1.46) * handle_dx
    lrd.line([(hx1_main, hy1_main), (hx2_main, hy2_main)], fill=(226, 232, 240, 255), width=int(S * 0.042))
    # Rounded endcap on handle
    cap_r = S * 0.021
    lrd.ellipse([hx2_main - cap_r, hy2_main - cap_r, hx2_main + cap_r, hy2_main + cap_r], fill=(248, 250, 252, 255))
    lrd.ellipse(
        [lens_cx - lens_r, lens_cy - lens_r, lens_cx + lens_r, lens_cy + lens_r],
        outline=(248, 250, 252, 255),
        width=int(S * 0.030),
    )
    bg = Image.alpha_composite(bg, lens_ring)

    # 6. Inner rim border on squircle for macOS glass precision
    rim = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rim)
    rd.polygon(squircle_polygon(cx, cy, half - 2), outline=(255, 255, 255, 42), width=max(2, int(S * 0.003)))
    bg = Image.alpha_composite(bg, rim)

    # Apply squircle clip mask to final interior
    clipped_bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    clipped_bg.paste(bg, (0, 0), clip_mask)
    final = Image.alpha_composite(img, clipped_bg)

    return final.resize((size, size), Image.Resampling.LANCZOS)


def main():
    APPICON_DIR.mkdir(parents=True, exist_ok=True)
    BRAND_DIR.mkdir(parents=True, exist_ok=True)

    master = render_master_icon(1024)
    master.save(BRAND_DIR / "strata-logo-1024.png", format="PNG")
    master.resize((512, 512), Image.Resampling.LANCZOS).save(BRAND_DIR / "strata-logo-512.png", format="PNG")

    for filename, px in ICON_SPECS:
        resized = master.resize((px, px), Image.Resampling.LANCZOS)
        resized.save(APPICON_DIR / filename, format="PNG")
        print(f"Generated {filename} ({px}x{px})")

    print("All Strata brand PNGs & AppIcon.appiconset generated successfully.")


if __name__ == "__main__":
    main()
