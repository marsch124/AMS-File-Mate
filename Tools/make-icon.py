#!/usr/bin/env python3
"""Draws the AMS File Mate app icon: flat calm blue squircle, a white hand-drawn folder with a tag on it.
24-point grid, one thin 0.55 stroke with round ends (1.2 for the small sizes); the tag filled bright blue (0.4.1)."""
import math, os, shutil, subprocess, tempfile, random
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 4
S = 1024 * SS
BLUE = (0x2F, 0x5D, 0x9E, 255)
WHITE = (255, 255, 255, 255)
# 0.4.1: the tag in a brighter blue, so it pops (his ask). STYLE: "lines" = the tag drawn in bright blue,
# "filled" = the tag filled bright blue with its white line.
BRIGHT = (0x5C, 0xB8, 0xFF, 255)
STYLE = os.environ.get("ICON_STYLE", "filled")

def render(stroke):
    random.seed(7)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    n_exp, a_rad, N = 4.5, 412 * SS, 1440
    pts = []
    for i in range(N):
        t = 2 * math.pi * i / N
        c, sn = math.cos(t), math.sin(t)
        pts.append((S / 2 + a_rad * math.copysign(abs(c) ** (2 / n_exp), c),
                    S / 2 + a_rad * math.copysign(abs(sn) ** (2 / n_exp), sn)))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    img.paste(Image.new("RGBA", (S, S), BLUE), (0, 0), mask)

    scale = 760 * SS / 24   # larger inside since 0.4.1 (was 620)
    ox, oy = S / 2 - 12.0 * scale, S / 2 - 12.6 * scale
    P = lambda x, y: (ox + x * scale, oy + y * scale)
    r = stroke * scale / 2
    step = 1.5 * SS

    ink = [WHITE]
    def dab(pt):
        d.ellipse([pt[0] - r, pt[1] - r, pt[0] + r, pt[1] + r], fill=ink[0])

    def line(a, b):
        (ax, ay), (bx, by) = P(*a), P(*b)
        n = max(1, int(math.hypot(bx - ax, by - ay) / step))
        # a slight hand wobble across the line
        nx, ny = -(by - ay), (bx - ax)
        ln = math.hypot(nx, ny) or 1
        amp = 0.05 * scale * random.choice((-1, 1))
        for i in range(n + 1):
            t = i / n
            w = amp * math.sin(math.pi * t)
            dab((ax + (bx - ax) * t + nx / ln * w, ay + (by - ay) * t + ny / ln * w))

    def arc(cx_, cy_, rad, a0, a1):
        c = P(cx_, cy_)
        R = rad * scale
        n = max(1, int(abs(a1 - a0) * math.pi / 180 * R / step))
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            dab((c[0] + R * math.cos(a), c[1] + R * math.sin(a)))

    def rrect(x0, y0, x1, y1, rad):
        arc(x1 - rad, y0 + rad, rad, -90, 0); line((x1, y0 + rad), (x1, y1 - rad))
        arc(x1 - rad, y1 - rad, rad, 0, 90); line((x1 - rad, y1), (x0 + rad, y1))
        arc(x0 + rad, y1 - rad, rad, 90, 180); line((x0, y1 - rad), (x0, y0 + rad))
        arc(x0 + rad, y0 + rad, rad, 180, 270); line((x0 + rad, y0), (x1 - rad, y0))

    # the folder: a tab on the left, the body below
    line((3.0, 7.5), (3.0, 17.5)); arc(4.5, 17.5, 1.5, 180, 90)
    line((4.5, 19.0), (19.5, 19.0)); arc(19.5, 17.5, 1.5, 90, 0)
    line((21.0, 17.5), (21.0, 10.0)); arc(19.5, 10.0, 1.5, 0, -90)
    line((19.5, 8.5), (12.0, 8.5)); line((12.0, 8.5), (10.0, 6.0))
    line((10.0, 6.0), (4.5, 6.0)); arc(4.5, 7.5, 1.5, 270, 180)
    # the tag on it
    tag = [(8.0, 11.6), (13.4, 11.6), (16.2, 13.9), (13.4, 16.2), (8.0, 16.2)]
    if STYLE == "filled":
        d.polygon([P(*q) for q in tag], fill=BRIGHT)
    else:
        ink[0] = BRIGHT
    line((8.0, 11.6), (13.4, 11.6)); line((13.4, 11.6), (16.2, 13.9))
    line((16.2, 13.9), (13.4, 16.2)); line((13.4, 16.2), (8.0, 16.2)); line((8.0, 16.2), (8.0, 11.6))
    if STYLE == "filled":
        ink[0] = BLUE
        d.ellipse([P(12.9 - 0.45, 13.9 - 0.45)[0], P(12.9 - 0.45, 13.9 - 0.45)[1], P(12.9 + 0.45, 13.9 + 0.45)[0], P(12.9 + 0.45, 13.9 + 0.45)[1]], fill=WHITE)
    else:
        arc(12.9, 13.9, 0.35, 0, 360)
    ink[0] = WHITE
    return img.resize((1024, 1024), Image.LANCZOS)

img = render(0.55)    # thinner since 0.4.1 (was 1.2)
heavy = render(1.2)   # the small sizes (was 1.9)
if os.environ.get("ICON_PREVIEW"):
    img.save(os.environ["ICON_PREVIEW"]); raise SystemExit
os.makedirs(os.path.join(ROOT, "Docs"), exist_ok=True)
os.makedirs(os.path.join(ROOT, "App", "Resources"), exist_ok=True)
img.save(os.path.join(ROOT, "Docs", "icon-1024.png"))
tmp = tempfile.mkdtemp()
iconset = os.path.join(tmp, "AppIcon.iconset")
os.makedirs(iconset)
for base in (16, 32, 128, 256, 512):
    for mult, suffix in ((1, ""), (2, "@2x")):
        px = base * mult
        (heavy if px <= 64 else img).resize((px, px), Image.LANCZOS).save(os.path.join(iconset, f"icon_{base}x{base}{suffix}.png"))
subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(ROOT, "App", "Resources", "AppIcon.icns")], check=True)
shutil.rmtree(tmp)
print("ok")
