"""Floor plans for the minimap, drawn from the places the player can stand.

    godot --headless --path . --script tools/record_floor.gd -- main main.json
    godot --headless --path . --script tools/record_floor.gd -- chapter2 chapter2.json
    python tools/build_maps.py main.json chapter2.json

Red = floor, green = outline, blue = how low the floor lies. scripts/minimap.gd colours it.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import binary_closing, binary_dilation, distance_transform_edt, gaussian_filter, zoom

OUT = Path(__file__).resolve().parents[1] / 'assets/ui/map'
GRID = .25
SCALE = 8  # pixels per metre
MARGIN = 3  # metres of empty space around the plan


def build(points, name):
    points = [p for p in points if p[1] < 1.0]  # not the gallery above the rooms
    xs, zs = [p[0] for p in points], [p[2] for p in points]
    x0, z0 = min(xs) - MARGIN, min(zs) - MARGIN
    w, h = int((max(xs) + MARGIN - x0) / GRID) + 1, int((max(zs) + MARGIN - z0) / GRID) + 1
    floor, height = np.zeros((h, w)), np.full((h, w), -9.0)
    for x, y, z in points:
        i, j = round((z - z0) / GRID), round((x - x0) / GRID)
        floor[i, j] = 1
        height[i, j] = max(height[i, j], y)
    # the walls start a body's radius beyond the outermost standing point
    solid = binary_closing(np.pad(floor, 4) > 0, iterations=1)[4:-4, 4:-4] | (floor > 0)
    grown = binary_dilation(solid, iterations=1)
    near = distance_transform_edt(height <= -8, return_distances=False, return_indices=True)
    height = height[near[0], near[1]]
    k = int(GRID * SCALE * 4)
    big = gaussian_filter(np.kron(grown.astype(float), np.ones((k, k))), k * .32)
    inside = distance_transform_edt(big > .5)
    outside = distance_transform_edt(big <= .5)
    signed = np.where(big > .5, inside, -outside)
    paint = np.clip(signed / 2 + .5, 0, 1)
    line = np.clip(1.9 - np.abs(signed - 1.0) / 2.2, 0, 1)
    low = np.kron(np.clip(-height / 2.6, 0, 1), np.ones((k, k)))
    image = np.stack([paint, line, gaussian_filter(low, 2)], -1)
    image = image.reshape(h * k // 4, 4, w * k // 4, 4, 3).mean((1, 3))
    Image.fromarray((image * 255).astype(np.uint8)).save(OUT / f'{name}.png', optimize=True)
    print(f'{name}: origin ({x0}, {z0}) size {image.shape[1]}x{image.shape[0]} px, {image.shape[1] / SCALE} x {image.shape[0] / SCALE} m')
    return {'origin': [x0, z0], 'size': [image.shape[1] / SCALE, image.shape[0] / SCALE]}


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    places = {name: build(json.loads(Path(file).read_text())[0], name) for name, file in zip(('chapter1', 'chapter2'), sys.argv[1:3])}
    (OUT / 'plans.json').write_text(json.dumps(places, indent=1) + '\n')
