"""App icon, splash and the layers of the opening animation.

The house is the face: windows for eyes, somebody standing in the left one, and a door
full of the ghost's own teeth. tools/art/ghost_mouth_*.png are renders of the game's
ghost model, one light at a time, so the light can be mixed here.

    python tools/build_boot_art.py        (needs pillow, numpy, scipy)
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import gaussian_filter, map_coordinates

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/ui/boot'
ART = ROOT / 'tools/art'
FONTS = ROOT / 'assets/ui/fonts'
N = 1024
BG = (6, 3, 4)
WARM = (1, .52, .22)
rng = np.random.default_rng(3)
yy, xx = np.mgrid[0:N, 0:N] / N


def lin(a):
    return np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4)


def tone(x, exposure=1.25, grain=0.0, contrast=1.14):
    """Linear light to 8 bit, with a soft shoulder and a little film grain."""
    x = np.clip(x, 0, None) * exposure
    x = x * (1 + x / 6) / (1 + x)
    s = np.where(x <= .0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - .055)
    s = np.clip((s - .5) * contrast + .48, 0, 1)
    if grain:
        s += rng.normal(0, grain, s.shape[:2])[..., None] * (.3 + s.mean(-1, keepdims=True))
    return (np.clip(s, 0, 1) * 255).astype(np.uint8)


def polygon(points, blur=0.0):
    image = Image.new('L', (N * 2, N * 2), 0)
    ImageDraw.Draw(image).polygon([(x * N * 2, y * N * 2) for x, y in points], fill=255)
    mask = np.asarray(image.resize((N, N), Image.LANCZOS)).astype(float) / 255
    return gaussian_filter(mask, blur) if blur else mask


def worn(points, amount, step, seed):
    """Nothing in this house is straight any more."""
    r = np.random.default_rng(seed)
    out = []
    for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
        count = max(1, int(np.hypot(x1 - x0, y1 - y0) / step))
        for k in range(count):
            f = k / count
            dx, dy = r.normal(0, amount, 2) if k else (0, 0)
            out.append((x0 + (x1 - x0) * f + dx, y0 + (y1 - y0) * f + dy))
    return out


def noise(size, shape=(N, N)):
    n = gaussian_filter(rng.random(shape), size)
    return (n - n.min()) / np.ptp(n)


def spot(x, y, r):
    return np.exp(-(((xx - x) / r) ** 2 + ((yy - y) / r) ** 2))


def mouth_light():
    total = 0
    for name, colour, gain in (('under', WARM, 1.0), ('left', (1, .5, .25), .25), ('front', (1, .55, .3), .25)):
        image = lin(np.asarray(Image.open(ART / f'ghost_mouth_{name}.png').convert('RGB')).astype(float) / 255)
        grey = image @ np.array([.3, .59, .11])
        total = total + (image * .4 + grey[..., None] * .6) * np.array(colour) * gain
    total = gaussian_filter(total, (1.2, 1.2, 0))
    size = total.shape[0]
    # source crop starts at 0.36/0.38 of the render and spans 0.48 of it
    sx = ((.597 + (xx - .5) * .385) - .36) / .48 * size
    sy = ((.632 + (yy - .825) * .385) - .38) / .48 * size
    return np.stack([map_coordinates(total[..., k], [sy, sx], order=1, cval=0) for k in range(3)], -1)


def build_layers():
    fine, broad = noise(18), noise(60)
    ground = np.clip((yy - .955 + .012 * np.sin(xx * 31) + .02 * (fine - .5)) / .004, 0, 1)
    body = [(.175, 1.0), (.185, .47), (.065, .505), (.055, .475), (.475, .085), (.505, .10), (.945, .46), (.93, .495), (.82, .462), (.828, 1.0)]
    chimney = [(.665, .33), (.655, .125), (.640, .12), (.640, .095), (.765, .085), (.767, .112), (.752, .117), (.765, .40)]
    walls = np.clip(polygon(worn(body, .0035, .035, 2)) + polygon(worn(chimney, .003, .03, 4)), 0, 1)
    wood = lin(np.asarray(Image.open(ROOT / 'assets/textures/wood.jpg').convert('RGB').resize((N, N))).astype(float) / 255).mean(-1)
    wood /= wood.mean()
    row = yy * 21 + .05 * np.sin(xx * 9)
    boards = (np.abs((row % 1) - .5) < .462) & (np.abs(((xx * 3.1 + np.floor(row) * .37) % 1) - .5) < .4955)
    grain = wood * (.35 + .65 * boards) * (.55 + .9 * fine)
    colour = np.array([.009, .004, .0048]) + grain[..., None] * (
        np.exp(-((yy - .98) / .35) ** 2)[..., None] * np.array([.018, .005, .003]) + np.array([.0078, .0030, .0034]))
    rim = np.clip(gaussian_filter(1 - walls, 3) * walls * 2, 0, 1) * np.clip(1 - yy * 1.1, 0, 1)
    colour = colour + rim[..., None] * np.array([.24, .014, .008])
    left = polygon(worn([(.245, .475), (.255, .625), (.425, .618), (.412, .555)], .002, .05, 5), .8)
    right = polygon(worn([(.755, .472), (.752, .622), (.583, .612), (.594, .552)], .002, .05, 6), .8)
    figure = Image.new('L', (N * 2, N * 2), 0)
    draw = ImageDraw.Draw(figure)
    fx = .337
    draw.ellipse([(fx - .0095) * 2 * N, .533 * 2 * N, (fx + .0175) * 2 * N, .569 * 2 * N], fill=255)
    draw.polygon([(x * 2 * N, y * 2 * N) for x, y in [(fx - .005, .560), (fx + .008, .560), (fx + .008, .577), (fx + .026, .584),
        (fx + .029, .64), (fx - .029, .64), (fx - .027, .586), (fx - .006, .577)]], fill=255)
    figure = gaussian_filter(np.asarray(figure.resize((N, N), Image.LANCZOS)) / 255., .8)
    crack = np.ones((N, N))
    for line in ([(.66, .47), (.675, .56), (.64, .63)], [(.675, .56), (.77, .585)], [(.668, .535), (.57, .56)]):
        image = Image.new('L', (N, N), 255)
        ImageDraw.Draw(image).line([(x * N, y * N) for x, y in line], fill=0, width=6)
        crack *= np.asarray(image.filter(ImageFilter.GaussianBlur(1))) / 255.
    door = polygon(worn([(.325, 1.0), (.318, .80), (.355, .712), (.5, .672), (.645, .708), (.684, .80), (.678, 1.0)], .0025, .04, 8), 1.0)
    inner = np.exp(-((np.abs(xx - .5) / .182) ** 4 + (np.abs(yy - .822) / .118) ** 4))
    teeth = mouth_light() * (.02 + 1.75 * inner)[..., None] + np.array([.004, .001, .001])
    teeth += (np.exp(-((yy - 1.0) / .10) ** 2) * np.exp(-((xx - .5) / .14) ** 2))[..., None] * np.array([.05, .004, .002])
    leaf = np.array([.007, .003, .0034]) + (wood * (np.abs(((xx * 22) % 1) - .5) < .45) * (.5 + .8 * fine))[..., None] * np.array([.0135, .0058, .0052])
    return dict(walls=walls, ground=ground, colour=colour, grain=grain, left=left, right=right, figure=figure, door=door, teeth=teeth, leaf=leaf,
        glow_left=(left * (.62 + .75 * spot(.35, .60, .085)))[..., None] * np.array([2.0, .56, .075]),
        glow_right=(right * crack * (.36 + .5 * spot(.66, .61, .08)))[..., None] * np.array([1.9, .40, .05]),
        halo_left=gaussian_filter(left, 30)[..., None] * np.array([.34, .060, .008]),
        halo_right=gaussian_filter(right, 30)[..., None] * np.array([.17, .024, .004]), fine=fine, broad=broad)


def sky_square(q):
    sky = np.array([.008, .0025, .0035]) + np.exp(-(np.hypot(xx - .5, yy - .42) / .37) ** 2)[..., None] * (.30 + .95 * (.45 * q['fine'] + .55 * q['broad']))[..., None] * np.array([.40, .017, .010])
    moon = np.clip((.235 - np.hypot(xx - .645, yy - .275)) / .006, 0, 1)
    return sky + (moon * (.40 + .85 * q['fine']))[..., None] * np.array([.42, .040, .018])


def house_light(q):
    """The finished face without the sky: colour and coverage."""
    halo = q['halo_left'] + q['halo_right']
    x = q['colour'] + halo * (.65 * q['grain'][..., None] + .40)
    d = q['door'][..., None]
    x = x * (1 - d) + d * q['teeth']
    x += np.clip(gaussian_filter(q['door'], 2.2) * (1 - q['door']) * 2.2, 0, 1)[..., None] * np.array([.10, .015, .007])
    x = x * (1 - q['left'][..., None]) + q['glow_left'] * (1 - q['figure'][..., None])
    return x * (1 - q['right'][..., None]) + q['glow_right'], halo * .40


def rgba(colour, alpha):
    return Image.fromarray(np.dstack([tone(colour), (np.clip(alpha, 0, 1) * 255).astype(np.uint8)]), 'RGBA')


def save_icons(q):
    face, halo = house_light(q)
    cover = np.clip(q['walls'] + q['ground'], 0, 1)[..., None]
    full = Image.fromarray(tone(sky_square(q) * (1 - cover) + face * cover + halo * (1 - cover), grain=.018))
    full.resize((512, 512), Image.LANCZOS).save(OUT / 'app_icon.png', optimize=True)
    # Adaptive icon: launchers cut any shape out of the middle two thirds and may slide
    # the layers against each other, so the sky fills everything and the house sits inside.
    size, inside = 432, 270
    Image.fromarray(tone(sky_square(q), grain=.018)).resize((size, size), Image.LANCZOS).save(OUT / 'icon_background.png', optimize=True)
    front = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    left, top = (size - inside) // 2, 84
    soil = int(top + inside * .957)
    ImageDraw.Draw(front).rectangle((0, soil, size, size), fill=tuple(tone(np.full((1, 1, 3), [.010, .0045, .0052]))[0, 0]) + (255,))
    small = rgba(face, cover[..., 0]).resize((inside, inside), Image.LANCZOS)
    front.alpha_composite(small, (left, top))
    front.save(OUT / 'icon_foreground.png', optimize=True)
    jaws = np.clip(tone(q['teeth']).mean(-1) / 255. * 2.4 - .35, 0, 1)
    shape = np.clip(q['walls'], 0, 1) * (1 - np.clip(q['left'] * (1 - q['figure']) + q['right'], 0, 1)) * (1 - q['door']) + q['door'] * jaws
    mono = Image.new('L', (size, size), 0)
    mono.paste(Image.fromarray((np.clip(shape, 0, 1) * 255).astype(np.uint8)).resize((inside, inside), Image.LANCZOS), (left, top))
    Image.merge('RGBA', [Image.new('L', (size, size), 255)] * 3 + [mono]).save(OUT / 'icon_monochrome.png', optimize=True)
    return front


def branch(draw, x, y, angle, length, width, r):
    if length < 5 or width < .8:
        return
    x2, y2 = x + np.cos(angle) * length, y + np.sin(angle) * length
    draw.line((x, y, x2, y2), fill=255, width=max(1, int(width)))
    for _ in range(2 if r.random() < .85 else 3):
        branch(draw, x2, y2, angle + r.normal(0, .48), length * r.uniform(.62, .86), width * .68, r)


def save_layers(q):
    """Everything the opening moves on its own. House layers share the 1024 square."""
    w, h, unit, line = 1920, 1080, 900, 985
    Y, X = np.mgrid[0:h, 0:w].astype(float)
    cx, cy = w / 2, line - unit * .955 + unit * .42
    mist = .30 + .95 * (.4 * noise(20, (h, w)) + .6 * noise(75, (h, w)))
    sky = np.array([.008, .0025, .0035]) + (np.exp(-((X - cx) / (unit * .72)) ** 2 - ((Y - cy) / (unit * .46)) ** 2) * mist)[..., None] * np.array([.40, .017, .010])
    moon = np.clip((unit * .235 - np.hypot(X - (cx + unit * .145), Y - (line - unit * .955 + unit * .275))) / 5, 0, 1)
    sky += (moon * (.40 + .85 * noise(16, (h, w))))[..., None] * np.array([.42, .040, .018])
    trees = Image.new('L', (w * 2, h * 2), 0)
    draw = ImageDraw.Draw(trees)
    r = np.random.default_rng(21)
    for x, size, thick in [(150, 150, 30), (330, 96, 18), (1700, 160, 32), (1540, 92, 17), (1880, 110, 22), (20, 110, 22)]:
        branch(draw, x * 2, (line + 12) * 2, -np.pi / 2 + r.normal(0, .08), size * 2, thick * 2, r)
    trees = np.asarray(trees.resize((w, h), Image.LANCZOS)) / 255.
    hill = np.clip((Y - line - 9 * np.sin(X / 130) - 5 * np.sin(X / 47) - 26 * ((X - cx) / cx) ** 2 * -1) / 2.5, 0, 1)
    dark = np.clip(trees + hill, 0, 1)[..., None]
    Image.fromarray(tone(sky * (1 - dark) + dark * np.array([.0085, .0036, .0042]), grain=.012)).save(OUT / 'intro_sky.jpg', quality=88)
    closed = q['colour'] * (1 - np.clip(q['left'] + q['right'], 0, 1)[..., None]) + np.clip(q['left'] + q['right'], 0, 1)[..., None] * np.array([.0035, .002, .0028])
    rgba(closed, q['walls']).save(OUT / 'intro_house.png', optimize=True)

    def cut(image, box, name):
        image.crop([int(v * N) for v in box]).save(OUT / name, optimize=True)
    # light is added on top, so black means nothing
    cut(Image.fromarray(tone(q['glow_left'] + q['halo_left'] * (.4 + .65 * q['grain'][..., None]))), (.125, .375, .5, .75), 'intro_window_left.png')
    cut(Image.fromarray(tone(q['glow_right'] + q['halo_right'] * (.4 + .65 * q['grain'][..., None]))), (.5, .375, .875, .75), 'intro_window_right.png')
    shade = np.zeros((N, N, 3)) + .002
    cut(rgba(shade, q['figure'] * q['left']), (.25, .5, .4375, .6875), 'intro_figure.png')
    cut(rgba(q['teeth'], q['door']), (.3125, .65625, .6875, 1.0), 'intro_mouth.png')
    cut(rgba(q['leaf'], q['door'] * (xx < .4985)), (.3125, .65625, .5, 1.0), 'intro_door_left.png')
    cut(rgba(q['leaf'], q['door'] * (xx >= .5015)), (.5, .65625, .6875, 1.0), 'intro_door_right.png')


def text_line(draw, width, y, text, face, colour, spacing=0):
    total = sum(draw.textlength(c, font=face) + spacing for c in text) - spacing
    x = (width - total) / 2
    for c in text:
        draw.text((x, y), c, font=face, fill=colour)
        x += draw.textlength(c, font=face) + spacing


def save_splash(front):
    """What the system shows before the game can draw: the same house, in the dark."""
    front = front.copy()
    fade = Image.new('L', front.size, 0)
    ImageDraw.Draw(fade).ellipse((36, 36, 396, 396), fill=255)
    fade = fade.filter(ImageFilter.GaussianBlur(12))
    sky = Image.open(OUT / 'icon_background.png').convert('RGBA')
    sky.alpha_composite(front)
    sky.putalpha(fade)
    sky.save(OUT / 'splash_icon.png', optimize=True)
    bold = lambda size: ImageFont.truetype(str(FONTS / 'LiberationSerif-Bold.ttf'), size)
    boot = Image.new('RGBA', (1280, 720), BG + (255,))
    boot.alpha_composite(sky.resize((400, 400), Image.LANCZOS), (440, 110))
    text_line(ImageDraw.Draw(boot), 1280, 540, 'RUMAH SINGGAH', bold(44), (206, 192, 166, 255), 8)
    boot.convert('RGB').save(OUT / 'splash.png', optimize=True)
    brand = Image.new('RGBA', (600, 240), (0, 0, 0, 0))
    text_line(ImageDraw.Draw(brand), 600, 84, 'RUMAH SINGGAH', bold(48), (206, 192, 166, 255), 5)
    brand.save(OUT / 'splash_branding.png', optimize=True)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    parts = build_layers()
    save_splash(save_icons(parts))
    save_layers(parts)
    for file in sorted(OUT.iterdir()):
        if file.suffix != '.import':
            print(file.name, file.stat().st_size // 1024, 'KB')
