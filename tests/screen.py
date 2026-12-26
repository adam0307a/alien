"""Draws the wheel and the settings as the mod asks for them: python tests/screen.py <folder> [names]

About what the game shows: the loader's own letters differ a little.
"""
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
W, H, SS = 1920, 1080, 2
FONTS = 'C:/Windows/Fonts/'


def draw(scene, out):
    img = Image.new('RGB', (W * SS, H * SS))
    d = ImageDraw.Draw(img, 'RGBA')
    for y in range(H * SS):  # an evening street, roughly
        t = y / (H * SS)
        d.line((0, y, W * SS, y), (int(70 + 60 * t), int(84 + 40 * t), int(112 - 20 * t)) if t < 0.55 else (62, 62, 66))
    rgba = lambda c: tuple(int(max(0, min(1, v)) * 255 + 0.5) for v in c)
    for kind, *a in scene['calls']:
        if kind == 'rect':
            x, y, w, h = [v * SS for v in a[:4]]
            r = min((a[8] if len(a) > 8 else 0) * SS, w / 2, h / 2)
            d.rounded_rectangle((x, y, x + w, y + h), r, rgba(a[4:8]))
        elif kind == 'line':
            d.line([v * SS for v in a[:4]], rgba(a[4:8]), max(1, round(a[8] * SS)))
        else:
            size, colour, bold, align = (a[3], a[4:8], a[8], a[9]) if kind == 'text_px' else (13, a[3:7], 0, 0)
            font = ImageFont.truetype(FONTS + ('segoeuib.ttf' if bold else 'segoeui.ttf'), round(size * SS))
            d.text((a[0] * SS, a[1] * SS), a[2], rgba(colour), font, 'lmr'[int(align)] + 'a')
    img.resize((W, H), Image.LANCZOS).save(os.path.join(out, scene['name'] + '.png'))


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, 'calls.json')
        subprocess.run(['nvim', '-l', 'tests/screen.lua', path], cwd=os.path.dirname(HERE), check=True)
        scenes = json.load(open(path))
    os.makedirs(sys.argv[1], exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(lambda s: draw(s, sys.argv[1]), [s for s in scenes if not sys.argv[2:] or s['name'] in sys.argv[2:]]))
