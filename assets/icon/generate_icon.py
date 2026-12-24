#!/usr/bin/env python3
"""Render Sarfti launcher icons from the same geometry as the SVG sources.

Mark: a geometric Arabic saad (ص) whose baseline sweeps left and curls up
into a pocket holding an amber coin. Original to Sarfti.
Outputs legacy PNGs, round PNGs, adaptive foreground PNGs per density,
and a preview sheet. Vector drawables for adaptive/monochrome live in
android/app/src/main/res/drawable/.
"""
from PIL import Image, ImageDraw
import math
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
SS = 4  # supersampling factor
SIZE = 1024

CREAM = (255, 246, 229, 255)
AMBER = (242, 179, 61, 255)
DEEP = (11, 79, 58, 255)
GREEN = (14, 124, 91, 255)
MINT = (63, 205, 188, 255)
BLACK = (0, 0, 0, 255)


def quad(p0, p1, p2, steps=40):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1]
        pts.append((x, y))
    return pts


def stroke(draw, points, width, fill):
    w = width * SS
    pts = [(x * SS, y * SS) for x, y in points]
    # Dense filled circles along the path: PIL line joints spike on curves.
    r = w / 2
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        dist = math.hypot(x1 - x0, y1 - y0)
        steps = max(1, int(dist / (r * 0.35)))
        for i in range(steps + 1):
            x = x0 + (x1 - x0) * i / steps
            y = y0 + (y1 - y0) * i / steps
            draw.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def draw_mark(draw, mono=False):
    ink = BLACK if mono else CREAM
    # saad loop
    cx, cy, r, w = 660, 360, 118, 66
    draw.ellipse(
        [(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
        outline=ink, width=int(w * SS),
    )
    # connector loop -> baseline
    stroke(draw, [(660, 455), (660, 600)], 76, ink)
    # baseline sweeping left into a pocket curl
    pts = quad((660, 600), (660, 655), (600, 655))
    pts += [(600 - i * 11.5, 655) for i in range(1, 21)]  # to x=370
    pts += quad((370, 655), (278, 655), (270, 555))
    pts += quad((270, 555), (266, 492), (305, 455))
    stroke(draw, pts, 92, ink)
    # coin
    cx, cy = 300, 335
    if mono:
        r = 78
        draw.ellipse(
            [(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
            outline=BLACK, width=int(36 * SS),
        )
        r = 17
        draw.ellipse(
            [(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
            fill=BLACK,
        )
    else:
        r = 95
        draw.ellipse(
            [(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
            fill=AMBER,
        )
        r = 58
        draw.ellipse(
            [(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
            outline=DEEP, width=int(15 * SS),
        )
        r = 14
        draw.ellipse(
            [(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS],
            fill=DEEP,
        )


def background(size):
    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * size)
            px[x, y] = tuple(
                int(DEEP[i] + (GREEN[i] - DEEP[i]) * t) for i in range(3)
            ) + (255,)
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    scale = size / SIZE
    gd.ellipse(
        [(180 - 340) * scale, (140 - 340) * scale,
         (180 + 340) * scale, (140 + 340) * scale],
        fill=MINT[:3] + (36,),
    )
    return Image.alpha_composite(img, glow)


def render_full():
    big = SIZE * SS
    img = background(big)
    draw_mark(ImageDraw.Draw(img))
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def render_foreground(mono=False):
    big = SIZE * SS
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw_mark(ImageDraw.Draw(img), mono=mono)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def rounded(img, radius_ratio=0.22):
    size = img.width
    mask = Image.new("L", (size * SS, size * SS), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle(
        [0, 0, size * SS, size * SS], radius=int(size * SS * radius_ratio),
        fill=255,
    )
    mask = mask.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def circled(img):
    size = img.width
    mask = Image.new("L", (size * SS, size * SS), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, size * SS, size * SS], fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def main():
    full = render_full()
    foreground = render_foreground()
    densities = {
        "mdpi": (48, 108),
        "hdpi": (72, 162),
        "xhdpi": (96, 216),
        "xxhdpi": (144, 324),
        "xxxhdpi": (192, 432),
    }
    for name, (legacy, adaptive) in densities.items():
        folder = os.path.join(RES, f"mipmap-{name}")
        os.makedirs(folder, exist_ok=True)
        full.resize((legacy, legacy), Image.LANCZOS).save(
            os.path.join(folder, "ic_launcher.png"))
        circled(full).resize((legacy, legacy), Image.LANCZOS).save(
            os.path.join(folder, "ic_launcher_round.png"))
        foreground.resize((adaptive, adaptive), Image.LANCZOS).save(
            os.path.join(folder, "ic_launcher_foreground.png"))
    # Preview sheet: squircle, circle, monochrome on tint, small sizes.
    sheet = Image.new("RGBA", (1700, 1250), (245, 242, 235, 255))
    sheet.paste(rounded(full.resize((512, 512), Image.LANCZOS)), (60, 60),
                rounded(full.resize((512, 512), Image.LANCZOS)))
    c = circled(full.resize((512, 512), Image.LANCZOS))
    sheet.paste(c, (640, 60), c)
    mono_bg = Image.new("RGBA", (512, 512), (210, 232, 222, 255))
    mono = render_foreground(mono=True).resize((512, 512), Image.LANCZOS)
    mono_bg.alpha_composite(mono)
    sheet.paste(rounded(mono_bg), (60, 640), rounded(mono_bg))
    x = 640
    for s in (192, 96, 48):
        icon = rounded(full.resize((s, s), Image.LANCZOS))
        sheet.paste(icon, (x, 700), icon)
        x += s + 40
    sheet.convert("RGB").save(
        os.path.join(os.path.dirname(__file__), "preview.png"))
    full.save(os.path.join(os.path.dirname(__file__), "sarfti_icon_1024.png"))
    print("icons written to", RES)


if __name__ == "__main__":
    main()
