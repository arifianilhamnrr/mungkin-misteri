"""Paints the decoration textures used by props and horror details.
Run: python tools/build_textures.py  (needs Pillow and numpy; output is deterministic)
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

OUT = Path('assets/textures')
FONTS = Path('assets/ui/fonts')
rng = np.random.default_rng(1907)


def noise(w, h, cell, octaves=4):
    total, weight, norm = np.zeros((h, w)), 1.0, 0.0
    for o in range(octaves):
        c = max(2, cell >> o)
        small = rng.random((max(2, h // c), max(2, w // c)))
        img = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        total += np.asarray(img, float) / 255 * weight
        norm += weight
        weight *= 0.55
    return total / norm


def tint(value, dark, light):
    v = np.clip(value, 0, 1)[..., None]
    return np.array(dark) * (1 - v) + np.array(light) * v


def rgb(array):
    return Image.fromarray(np.clip(array, 0, 255).astype(np.uint8), 'RGB')


def save(image, name, quality=None):
    if quality:
        image.save(OUT / (name + '.jpg'), quality=quality, optimize=True)
    else:
        image.save(OUT / (name + '.png'), optimize=True)


def streaks(w, h, across, along):
    small = rng.random((max(2, h // along), max(2, w // across)))
    return np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float) / 255


def wood():
    w = h = 512
    y, x = np.mgrid[0:h, 0:w]
    plank = x // 128
    # Long grain: fine streaks plus gently wandering growth lines.
    wander = noise(w, h, 256, 2) * 26
    rings = np.sin((x + wander + plank * 37) / 7.5) * 0.5 + 0.5
    value = streaks(w, h, 3, 160) * 0.45 + streaks(w, h, 14, 256) * 0.3 + rings ** 3 * 0.18
    value += (rng.random(4)[plank] - 0.5) * 0.18
    a = tint(value, (34, 20, 11), (108, 72, 44))
    a[(x % 128) < 3] *= 0.4
    save(rgb(a), 'wood', 85)


def rust():
    w = h = 512
    base = tint(noise(w, h, 64), (34, 36, 38), (96, 98, 98))
    patch = np.clip((noise(w, h, 128, 5) - 0.48) * 6, 0, 1)[..., None]
    orange = tint(noise(w, h, 24), (58, 24, 10), (150, 74, 30))
    save(rgb(base * (1 - patch) + orange * patch), 'rust', 85)


def cloth():
    w = h = 512
    y, x = np.mgrid[0:h, 0:w]
    weave = ((x % 4 < 2) ^ (y % 4 < 2)) * 0.08
    fold = np.sin(x / 23.0 + noise(w, h, 128) * 5) * 0.18
    a = tint(noise(w, h, 64) * 0.7 + weave + fold, (70, 66, 57), (200, 192, 170))
    stain = np.clip((noise(w, h, 96, 5) - 0.6) * 5, 0, 1)[..., None]
    save(rgb(a * (1 - stain) + np.array((86, 56, 34)) * stain), 'cloth', 85)


def paper(name, w, h, lines=False, holes=False, stamp=''):
    value = noise(w, h, 128, 6)
    a = tint(value * 0.8 + noise(w, h, 6, 2) * 0.2, (168, 142, 100), (232, 214, 170))
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(x, w - x), np.minimum(y, h - y)) / (min(w, h) * 0.12)
    a *= (0.55 + 0.45 * np.clip(edge + noise(w, h, 40) * 0.6 - 0.25, 0, 1))[..., None]
    img = rgb(a).convert('RGBA')
    d = ImageDraw.Draw(img)
    if lines:
        for row in range(int(h * 0.17), h - 30, 34):
            d.line((24, row, w - 24, row), fill=(92, 112, 128, 70), width=1)
        d.line((int(w * 0.09), 0, int(w * 0.09), h), fill=(150, 62, 50, 90), width=2)
    if holes:
        for hy in (h * 0.2, h * 0.5, h * 0.8):
            d.ellipse((12, hy - 10, 32, hy + 10), fill=(36, 28, 20, 255))
    for _ in range(3):
        cx, cy, r = rng.integers(0, w), rng.integers(0, h), rng.integers(30, 90)
        ring = Image.new('RGBA', img.size, (0, 0, 0, 0))
        ImageDraw.Draw(ring).ellipse((cx - r, cy - r, cx + r, cy + r), outline=(112, 74, 38, 60), width=7)
        img.alpha_composite(ring.filter(ImageFilter.GaussianBlur(3)))
    if stamp:
        mark = Image.new('RGBA', (300, 100), (0, 0, 0, 0))
        md = ImageDraw.Draw(mark)
        md.rectangle((4, 4, 295, 95), outline=(132, 30, 24, 170), width=6)
        face = ImageFont.truetype(str(FONTS / 'LiberationSerif-Bold.ttf'), 44)
        md.text((150, 50), stamp, font=face, fill=(132, 30, 24, 170), anchor='mm')
        alpha = mark.getchannel('A').point(lambda v: v)
        worn = Image.fromarray((np.clip(noise(300, 100, 8) * 2.2 - 0.35, 0, 1) * 255).astype(np.uint8))
        mark.putalpha(ImageChops.multiply(alpha, worn))
        mark = mark.rotate(14, expand=True, resample=Image.BICUBIC)
        img.alpha_composite(mark, (w - mark.width - 70, int(h * 0.67)))
    save(img.convert('RGB'), name, 88)


def splat(draw, cx, cy, r, colour):
    pts = []
    for i in range(28):
        ang = i / 28 * 6.283
        rr = r * (0.65 + rng.random() * 0.6)
        pts.append((cx + np.cos(ang) * rr, cy + np.sin(ang) * rr))
    draw.polygon(pts, fill=colour)


def bloodify(mask, name):
    w, h = mask.size
    a = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.2)), float) / 255
    a *= np.clip(noise(w, h, 24) * 1.7 - 0.1, 0.25, 1)
    colour = tint(noise(w, h, 32), (30, 2, 2), (104, 10, 8))
    out = rgb(colour).convert('RGBA')
    out.putalpha(Image.fromarray((np.clip(a, 0, 1) * 240).astype(np.uint8)))
    save(out, name)


def handprint():
    m = Image.new('L', (256, 256))
    d = ImageDraw.Draw(m)
    d.ellipse((78, 112, 184, 222), fill=255)
    for (x0, y0, x1, y1) in [(84, 140, 66, 56), (108, 122, 100, 26), (138, 120, 142, 18), (168, 130, 186, 40), (178, 182, 226, 134)]:
        d.line((x0, y0, x1, y1), fill=255, width=25)
        d.ellipse((x1 - 13, y1 - 13, x1 + 13, y1 + 13), fill=255)
    for x in (104, 132, 158):
        length = int(rng.integers(20, 34))
        d.line((x, 214, x + int(rng.integers(-3, 4)), 214 + length), fill=190, width=int(rng.integers(4, 9)))
    bloodify(m, 'hand')


def smear():
    m = Image.new('L', (512, 256))
    d = ImageDraw.Draw(m)
    for i in range(5):
        y = 70 + i * 26
        pts = [(40 + t * 40, y + np.sin(t * 0.5 + i) * 8 + t * t * 0.55) for t in range(11)]
        for k in range(len(pts) - 1):
            d.line((*pts[k], *pts[k + 1]), fill=255 - k * 20, width=max(3, 20 - k * 2))
    splat(d, 60, 130, 46, 255)
    bloodify(m, 'smear')


def drips():
    m = Image.new('L', (256, 512))
    d = ImageDraw.Draw(m)
    for i in range(7):
        splat(d, 40 + i * 30, 40 + int(rng.integers(-14, 14)), 30, 255)
    for i in range(11):
        x = int(rng.integers(36, 220))
        end = int(rng.integers(120, 470))
        width = int(rng.integers(3, 10))
        d.line((x, 46, x + int(rng.integers(-6, 6)), end), fill=235, width=width)
        d.ellipse((x - width, end - width, x + width, end + width * 1.6), fill=235)
    bloodify(m, 'drips')


def scratches():
    img = Image.new('RGBA', (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for i in range(4):
        x, y = 50 + i * 42, 30 + int(rng.integers(0, 20))
        pts = [(x + t * 3 + int(rng.integers(-3, 4)), y + t * 19) for t in range(11)]
        d.line(pts, fill=(12, 6, 4, 235), width=7, joint='curve')
        d.line([(px + 4, py) for px, py in pts], fill=(176, 148, 116, 170), width=2)
    save(img, 'scratches')


def writing(name, lines, size):
    m = Image.new('L', (1024, 384))
    d = ImageDraw.Draw(m)
    face = ImageFont.truetype(str(FONTS / 'LiberationSerif-Bold.ttf'), size)
    y = 190 - len(lines) * size * 0.6
    for text in lines:
        x = (1024 - d.textlength(text, font=face)) / 2
        for c in text:
            glyph = Image.new('L', (size * 2, size * 2))
            ImageDraw.Draw(glyph).text((size, size), c, font=face, fill=255, anchor='mm', stroke_width=2)
            glyph = glyph.rotate(float(rng.uniform(-9, 9)), resample=Image.BICUBIC)
            m.paste(255, (int(x) - size + int(d.textlength(c, font=face) / 2), int(y) - size + size // 2 + int(rng.integers(-7, 8))), glyph)
            if c != ' ' and rng.random() < 0.18:
                dx = int(x + d.textlength(c, font=face) / 2)
                d.line((dx, y + size * 0.8, dx, y + size * 0.8 + int(rng.integers(20, 70))), fill=220, width=int(rng.integers(3, 7)))
            x += d.textlength(c, font=face) + 4
        y += size * 1.25
    bloodify(m, name)


def cobweb():
    img = Image.new('RGBA', (512, 512), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    spokes = np.linspace(0, 1.5708, 9)
    for a in spokes:
        d.line((0, 0, np.cos(a) * 520, np.sin(a) * 520), fill=(196, 198, 200, 120), width=2)
    for r in range(40, 500, 34):
        pts = []
        for i, a in enumerate(spokes):
            rr = r + rng.random() * 14
            pts.append((np.cos(a) * rr, np.sin(a) * rr))
            if i < len(spokes) - 1:
                mid = (a + spokes[i + 1]) / 2
                pts.append((np.cos(mid) * rr * 0.9, np.sin(mid) * rr * 0.9))
        d.line(pts, fill=(200, 202, 204, 90), width=1)
    save(img.resize((256, 256), Image.LANCZOS), 'cobweb')


def portrait(index):
    w, h = 256, 340
    a = tint(noise(w, h, 90, 5), (30, 24, 18), (96, 80, 58))
    img = rgb(a).convert('RGBA')
    fig = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(fig)
    offset = (index - 1) * 14
    d.ellipse((46 + offset, 214, 210 + offset, 420), fill=(22, 18, 15, 255))
    d.ellipse((88 + offset, 96, 170 + offset, 208), fill=(150, 126, 100, 255))
    d.pieslice((80 + offset, 80, 178 + offset, 190), 180, 360, fill=(26, 20, 16, 255))
    fig = fig.filter(ImageFilter.GaussianBlur(3))
    img.alpha_composite(fig)
    d = ImageDraw.Draw(img)
    # The faces were deliberately removed.
    for _ in range(46):
        x, y = 128 + offset + rng.integers(-30, 30), 148 + rng.integers(-34, 34)
        d.line((x - 18, y + rng.integers(-18, 18), x + 18, y + rng.integers(-18, 18)), fill=(8, 6, 5, 255), width=int(rng.integers(2, 5)))
    for _ in range(14):
        x = rng.integers(0, w)
        d.line((x, 0, x + rng.integers(-20, 20), h), fill=(170, 150, 120, 26), width=1)
    save(img.convert('RGB'), 'portrait_%d' % index, 85)


def night_window():
    w, h = 256, 320
    y, x = np.mgrid[0:h, 0:w]
    sky = tint(noise(w, h, 90) * 0.7 + (1 - y / h) * 0.5, (8, 14, 28), (110, 132, 170))
    img = rgb(sky)
    d = ImageDraw.Draw(img)
    d.ellipse((150, 46, 196, 92), fill=(226, 232, 240))
    for tx in (20, 70, 215):
        d.line((tx, h, tx + 6, 150), fill=(6, 8, 14), width=9)
        for k in range(6):
            by = 160 + k * 24
            d.line((tx + 5, by, tx + rng.integers(-46, 46), by - rng.integers(26, 60)), fill=(6, 8, 14), width=4)
    for gx in (0, w // 2 - 5, w - 11):
        d.rectangle((gx, 0, gx + 10, h), fill=(24, 16, 10))
    for gy in (0, h // 2 - 5, h - 11):
        d.rectangle((0, gy, w, gy + 10), fill=(24, 16, 10))
    d.line((24, 190, 100, 300), fill=(150, 165, 190), width=1)
    d.line((60, 240, 112, 228), fill=(150, 165, 190), width=1)
    save(img, 'window', 88)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    wood(); rust(); cloth()
    paper('paper', 512, 640)
    paper('paper_ledger', 640, 640, lines=True)
    paper('paper_file', 512, 640, holes=True, stamp='ARSIP')
    handprint(); smear(); drips(); scratches(); cobweb()
    writing('writing_knock', ['DUA KETUKAN', 'LALU TUNGGU'], 96)
    writing('writing_names', ['JANGAN HAPUS', 'NAMA KAMI'], 100)
    writing('writing_open', ['BUKA PINTUNYA'], 104)
    for i in range(3):
        portrait(i)
    night_window()
    print(sum(f.stat().st_size for f in OUT.glob('*.[pj]*g')) / 1e6, 'MB')


if __name__ == '__main__':
    main()
