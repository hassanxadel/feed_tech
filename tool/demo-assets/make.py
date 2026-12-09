"""Draws the demo logos and the pictures of meals that have no good free photo (SOURCES.md). Needs Pillow and numpy.
    python tool/demo-assets/make.py
    python tool/demo-assets/make.py <picture> <name>     compresses a downloaded photo into photos/<name>.jpg
Same output every time. Sizes are the app's own: logos 256x256 PNG, photos 1000 px JPEG quality 70, at most 220 KB
(lib/core/widgets/photos.dart)."""
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).parent
S = 1024  # drawn large, saved at 256


def logo(name, bg, draw):
    im = Image.new('RGB', (S, S), bg)
    draw(ImageDraw.Draw(im), im)
    im.resize((256, 256), Image.LANCZOS).save(HERE / 'logos' / f'{name}.png', optimize=True)


def poly(cx, cy, pts, k=1.0, turn=0.0):
    c, s = math.cos(turn), math.sin(turn)
    return [(cx + k * (x * c - y * s), cy + k * (x * s + y * c)) for x, y in pts]


def lantern(d, _):
    d.arc((432, 150, 592, 310), 180, 360, fill='#F6D77A', width=26)
    d.polygon([(372, 330), (652, 330), (600, 270), (424, 270)], fill='#F6D77A')
    d.polygon([(390, 350), (634, 350), (690, 560), (620, 740), (404, 740), (334, 560)], fill='#FFF6DC')
    d.ellipse((440, 440, 584, 680), fill='#F2A33A')
    d.ellipse((478, 540, 546, 670), fill='#FFE9A8')
    d.rectangle((384, 752, 640, 800), fill='#F6D77A')


def sun(d, _):
    for i in range(12):
        d.polygon(poly(512, 500, [(-26, -250), (26, -250), (0, -350)], turn=i * math.pi / 6), fill='#FFD25A')
    d.ellipse((312, 300, 712, 700), fill='#FFC22E')
    d.rectangle((0, 560, S, S), fill='#7A4A2B')
    for k, y in enumerate((610, 700, 790)):
        d.line([(x, y + 22 * math.sin(x / 70 + k)) for x in range(0, S + 1, 8)], fill='#B98559', width=24, joint='curve')


def feather(d, _):
    d.polygon(poly(512, 520, [(0, -340), (120, -210), (150, -30), (90, 170), (0, 250), (-90, 170), (-150, -30), (-120, -210)],
                   turn=math.pi / 5), fill='#FFFFFF')
    for i in range(6):
        y = -190 + i * 70
        for side in (-1, 1):
            d.line(poly(512, 520, [(0, y + 40), (side * 135, y - 40)], turn=math.pi / 5), fill='#C8452F', width=10)
    d.line(poly(512, 520, [(0, -320), (0, 370)], turn=math.pi / 5), fill='#F3B23C', width=26)


def egg(d, _):
    d.ellipse((172, 420, 852, 1100), fill='#FFB84D')
    d.ellipse((262, 510, 762, 1010), fill='#FFD58A')
    d.polygon([(512 + 170 * math.sin(t) * (1 - 0.16 * math.cos(t)), 500 - 235 * math.cos(t))
               for t in (i * math.pi / 60 for i in range(120))], fill='#FFFDF6')
    d.rectangle((0, 770, S, S), fill='#2F6B57')


def anchor(d, _):
    d.ellipse((442, 190, 582, 330), outline='#FFFFFF', width=40)
    d.rectangle((488, 320, 536, 800), fill='#FFFFFF')
    d.rectangle((372, 390, 652, 436), fill='#FFFFFF')
    d.arc((262, 330, 762, 830), 20, 160, fill='#FFFFFF', width=50)
    for x, side in ((282, 1), (742, -1)):
        d.polygon([(x - side * 50, 700), (x + side * 70, 660), (x - side * 10, 560)], fill='#FFFFFF')
    for i in range(3):  # an ear of wheat on the shank
        for side in (-1, 1):
            d.ellipse((512 + side * 46 - 26, 500 + i * 74, 512 + side * 46 + 26, 566 + i * 74), fill='#F2C14E')


def mill(d, _):
    d.polygon([(412, 470), (612, 470), (680, 830), (344, 830)], fill='#FFFFFF')
    d.polygon([(392, 474), (632, 474), (512, 350)], fill='#D9ECF7')
    d.rectangle((470, 700, 554, 830), fill='#1F6FA8')
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d.polygon(poly(512, 440, [(-14, 0), (14, 0), (70, -290), (-14, -290)], turn=a), fill='#BFE0F2', outline='#0F4C78')
    d.ellipse((470, 398, 554, 482), fill='#F2C14E')


def drop(d, _):
    pts = [(512 + 230 * math.sin(t) * (math.sin(t / 2) ** 1.3), 540 - 310 * math.cos(t)) for t in
           (i * math.pi / 60 for i in range(121))]
    d.polygon(pts, fill='#F5A623')
    d.ellipse((400, 560, 500, 740), fill='#FFD98A')


def scale(d, _):
    d.rectangle((492, 250, 532, 770), fill='#FFF3D6')
    d.polygon([(392, 800), (632, 800), (580, 740), (444, 740)], fill='#FFF3D6')
    d.line([(262, 350), (762, 350)], fill='#FFF3D6', width=34)
    d.ellipse((472, 220, 552, 300), fill='#F2C14E')
    for x in (272, 752):
        d.line([(x, 350), (x - 100, 570)], fill='#FFF3D6', width=12)
        d.line([(x, 350), (x + 100, 570)], fill='#FFF3D6', width=12)
        d.pieslice((x - 120, 460, x + 120, 680), 0, 180, fill='#F2C14E')


def sack(d, _):
    d.polygon([(402, 380), (622, 380), (760, 620), (720, 830), (304, 830), (264, 620)], fill='#E3C08D')
    d.polygon([(382, 230), (642, 230), (600, 350), (424, 350)], fill='#E3C08D')
    d.rectangle((400, 340, 624, 390), fill='#8A5A2C')
    for i in range(4):
        for side in (-1, 1):
            y = 480 + i * 70
            d.ellipse((512 + side * 44 - 30, y, 512 + side * 44 + 30, y + 62), fill='#A86B1F')
    d.line([(512, 480), (512, 790)], fill='#A86B1F', width=14)


def palm(d, _):
    d.polygon([(478, 420), (546, 420), (590, 850), (470, 850)], fill='#C98F4E')
    for i in range(5):
        d.line([(476, 500 + i * 74), (566 + i * 6, 490 + i * 74)], fill='#8F5F2C', width=12)
    for a in (-1.45, -0.95, -0.4, 0.4, 0.95, 1.45):
        d.polygon(poly(512, 420, [(0, 0), (70, -130), (40, -290), (-30, -330), (-40, -140)], turn=a), fill='#E7F3C9')
    for x in (462, 512, 562):
        d.ellipse((x - 34, 410, x + 34, 490), fill='#F0A63B')


LOGOS = [('demo01', '#14532D', lantern), ('demo02', '#9BD3E6', sun), ('demo03', '#E4572E', feather), ('demo04', '#F6E3C5', egg),
         ('demo05', '#173F5F', anchor), ('demo06', '#1F6FA8', mill), ('demo07', '#4A2C14', drop), ('demo08', '#7B2D26', scale),
         ('demo09', '#3B5D3A', sack), ('demo10', '#2E7D6B', palm)]


def meal(name, colours, size, flat=0.6, n=None, seed=1):
    """A close-up of a heap of meal: thousands of small pieces, each with its own shade, light and shadow."""
    rng = random.Random(seed)
    w, h = 1000, 750
    im = Image.new('RGB', (w * 2, h * 2), colours[0])
    d = ImageDraw.Draw(im)
    count = n or int(w * h * 4 * 5 / (size * size * flat))
    for i in range(count):
        x, y = rng.uniform(-10, w * 2 + 10), rng.uniform(-10, h * 2 + 10)
        r = size * rng.lognormvariate(0, 0.35) / 2
        a = rng.uniform(0, math.pi)
        hue = rng.choice(colours)
        c = np.array([int(hue[k:k + 2], 16) for k in (1, 3, 5)], float)
        c = c * rng.uniform(0.82, 1.1) * (0.6 + 0.4 * i / count)  # pieces underneath are darker
        pts = [(r * rng.uniform(0.75, 1.1) * math.cos(t), r * flat * rng.uniform(0.75, 1.1) * math.sin(t))
               for t in (k * math.tau / 7 for k in range(7))]
        px = poly(x, y, pts, turn=a)
        d.polygon([(u + r * 0.28, v + r * 0.32) for u, v in px], fill=tuple(int(v * 0.45) for v in c))
        d.polygon(px, fill=tuple(int(min(255, v)) for v in c))
        d.polygon(poly(x - r * 0.12, y - r * 0.14, pts, k=0.55, turn=a), fill=tuple(int(min(255, v * 1.12)) for v in c))
    im = im.resize((w, h), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.5))
    yy, xx = np.mgrid[0:h, 0:w]
    light = 1.08 - 0.34 * (((xx - w * 0.42) / w) ** 2 + ((yy - h * 0.4) / h) ** 2) * 1.6
    noise = np.random.default_rng(seed).normal(0, 3, (h, w, 1))
    im = Image.fromarray(np.clip(np.asarray(im, float) * light[..., None] + noise, 0, 255).astype('uint8'))
    save_photo(im, name)


def save_photo(im, name):
    """As the app: longest side 1000, quality 70; still over 220 KB: quality 60, smaller and smaller."""
    out = HERE / 'photos' / f'{name}.jpg'
    im = im.convert('RGB')
    im.thumbnail((1000, 1000), Image.LANCZOS)
    im.save(out, quality=70)
    k = 1.0
    while out.stat().st_size > 220_000:
        im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS).save(out, quality=60)
        k *= 0.8


if __name__ == '__main__' and len(sys.argv) == 3:
    save_photo(Image.open(sys.argv[1]), sys.argv[2])
elif __name__ == '__main__':
    for n, bg, f in LOGOS:
        logo(n, bg, f)
    meal('soy-meal', ['#C9A15F', '#D9B878', '#B98C4A', '#E2C78F', '#A67B3C'], 17, 0.62, seed=11)
    meal('high-fat-soy', ['#D8B566', '#E3C67E', '#C9A24F', '#EBD59A'], 11, 0.7, seed=12)
    meal('sunflower-meal', ['#7C6A55', '#94806A', '#5F5041', '#A8977F', '#3F352B'], 18, 0.5, seed=13)
    meal('ddgs', ['#B9812F', '#C99444', '#A36D22', '#D6A95C', '#8C5A1B'], 12, 0.6, seed=14)
    meal('bran', ['#B98A5E', '#CFA67B', '#A37348', '#DDBD97', '#8F6038'], 26, 0.42, seed=15)
    meal('gluten', ['#E0A11F', '#EBB236', '#D08F12', '#F2C45A'], 9, 0.8, seed=16)
    meal('glutofeed', ['#A77A45', '#BC9058', '#8E6434', '#CDA56D'], 15, 0.65, seed=17)
    meal('corn-flakes', ['#E9B949', '#F2CB68', '#D9A133', '#F7DD93'], 64, 0.72, seed=18)
