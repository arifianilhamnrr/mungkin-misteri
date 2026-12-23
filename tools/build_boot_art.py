"""Draws the loading-screen art (no engine logo). Run: python tools/build_boot_art.py"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = Path('assets/ui/boot')
FONTS = Path('assets/ui/fonts')
BG = (6, 6, 8)


def font(name, size):
    return ImageFont.truetype(str(FONTS / name), size)


def flame(size):
    """Candle flame: soft glow, amber body, pale core."""
    s = size * 4
    glow = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((s * .2, s * .22, s * .8, s * .88), fill=(255, 130, 40, 90))
    glow = glow.filter(ImageFilter.GaussianBlur(s * .11))

    def drop(draw, cx, base, w, h, colour):
        points = []
        for i in range(61):
            t = i / 60
            half = w * (1 - (2 * t - 1) ** 2) ** .5 if t < .5 else w * (1 - (2 * t - 1) ** 2) ** .9
            points.append((cx + half, base - h * t))
        points += [(2 * cx - x, y) for x, y in reversed(points)]
        draw.polygon(points, fill=colour)

    d = ImageDraw.Draw(glow)
    drop(d, s * .5, s * .78, s * .15, s * .62, (226, 126, 45, 255))
    drop(d, s * .5, s * .76, s * .085, s * .36, (252, 221, 150, 255))
    return glow.resize((size, size), Image.LANCZOS)


def centred(draw, width, y, text, face, colour, spacing=0):
    total = sum(draw.textlength(c, font=face) + spacing for c in text) - spacing
    x = (width - total) / 2
    for c in text:
        draw.text((x, y), c, font=face, fill=colour)
        x += draw.textlength(c, font=face) + spacing


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    boot = Image.new('RGBA', (1280, 720), BG + (255,))
    boot.alpha_composite(flame(300), (490, 90))
    d = ImageDraw.Draw(boot)
    centred(d, 1280, 410, 'RUMAH SINGGAH', font('LiberationSerif-Bold.ttf', 76), (222, 212, 188, 255), 6)
    d.line((470, 515, 810, 515), fill=(120, 34, 30, 255), width=3)
    centred(d, 1280, 535, 'Catatan yang Hilang', font('LiberationSerif-Regular.ttf', 32), (150, 138, 118, 255), 2)
    boot.convert('RGB').save(OUT / 'splash.png', optimize=True)

    icon = Image.new('RGBA', (432, 432), (0, 0, 0, 0))
    icon.alpha_composite(flame(300), (66, 56))
    icon.save(OUT / 'splash_icon.png', optimize=True)

    brand = Image.new('RGBA', (600, 240), (0, 0, 0, 0))
    centred(ImageDraw.Draw(brand), 600, 84, 'RUMAH SINGGAH', font('LiberationSerif-Bold.ttf', 56), (222, 212, 188, 255), 3)
    brand.save(OUT / 'splash_branding.png', optimize=True)


if __name__ == '__main__':
    main()
