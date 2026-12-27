"""Draws scenes of placed model parts to a picture, with sun, shadows and sky light.

    python preview.py scene.json out.png        (a list of scenes, see `draw`)
"""
import json
import os
import sys

import numpy as np
from numba import njit, prange
from PIL import Image, ImageDraw

import build
import rage
import shapes

HERE = os.path.dirname(os.path.abspath(__file__))
STREAM = os.path.join(HERE, '..', 'stream')
# Light of its own: what the files say; 12 was measured to be a tenth of white.
GLOWS = {k: b / 100 * np.array(c) for _, glows in build.BODIES.values() for k, (b, c) in glows.items()}
FOG = float(os.environ.get('FOG', 0))  # 0.4 a metre was measured on a foggy evening
SUN = np.array([-0.45, -0.55, 0.75])
SUN /= np.linalg.norm(SUN)


def turn(x, y, z):
    """The rotation the game makes of three angles in order 2: first y, then x, then z."""
    cx, sx, cy, sy, cz, sz = np.cos(x), np.sin(x), np.cos(y), np.sin(y), np.cos(z), np.sin(z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return rz @ rx @ ry


@njit(cache=True)
def raster(sx, sy, d, tri, W, H, depth, ident):
    """Fills the nearest triangle of every pixel. `d` is a depth that is straight on the screen."""
    for t in range(len(tri)):
        a, b, c = tri[t]
        if not (d[a] > 0 and d[b] > 0 and d[c] > 0):
            continue
        area = (sx[b] - sx[a]) * (sy[c] - sy[a]) - (sx[c] - sx[a]) * (sy[b] - sy[a])
        if area == 0:
            continue
        x0, x1 = max(0, int(min(sx[a], sx[b], sx[c]))), min(W - 1, int(max(sx[a], sx[b], sx[c])) + 1)
        y0, y1 = max(0, int(min(sy[a], sy[b], sy[c]))), min(H - 1, int(max(sy[a], sy[b], sy[c])) + 1)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px, py = x + 0.5, y + 0.5
                u = ((sx[b] - px) * (sy[c] - py) - (sx[c] - px) * (sy[b] - py)) / area
                v = ((sx[c] - px) * (sy[a] - py) - (sx[a] - px) * (sy[c] - py)) / area
                w = 1 - u - v
                if u >= 0 and v >= 0 and w >= 0:
                    z = u * d[a] + v * d[b] + w * d[c]
                    if z > depth[y, x]:
                        depth[y, x], ident[y, x] = z, t


@njit(cache=True, parallel=True)
def light(P, S, shadow, scale, half):
    """Share of the sun that reaches each point, from the picture the sun sees."""
    n, size = len(P), shadow.shape[0]
    out = np.ones(n)
    for i in prange(n):
        x, y, z = (S[i, 0] + half) * scale, (S[i, 1] + half) * scale, S[i, 2]
        lit = 0
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                u, v = int(x) + dx, int(y) + dy
                if not (0 <= u < size and 0 <= v < size) or shadow[v, u] < z + 0.035 + 1000:
                    lit += 1
        out[i] = lit / 25
    return out


def load(names):
    """The models with these names."""
    return {f[:-4]: rage.read_mesh(open(os.path.join(folder, f), 'rb').read()) for folder, _, files in os.walk(STREAM) for f in files if f.endswith('.zdr') and f[:-4] in names}


def person(number):
    """A dummy for somebody of the game: only where they stand and which way they look is true."""
    skin, shirt, legs = [np.array(c) for c in ((0.42, 0.26, 0.19), [(0.42, 0.10, 0.08), (0.10, 0.20, 0.42), (0.40, 0.36, 0.28), (0.09, 0.30, 0.20), (0.45, 0.30, 0.06)][number % 5], (0.06, 0.07, 0.11))]
    def limb(line, r, colour):
        c = shapes.curve(line, 9)
        r = np.interp(np.linspace(0, 1, 9), np.linspace(0, 1, len(r)), r)
        return (*shapes.tube(c, r, r, 12, up=(0.05, 1, 0.02)), colour)
    out = [limb([(0, 0, -0.05), (0, 0.01, 0.2), (0, -0.01, 0.44), (0, 0, 0.52)], [0.15, 0.13, 0.17, 0.07], shirt), limb([(0, 0, 0.48), (0, 0.02, 0.58)], [0.055, 0.05], skin),
           (*shapes.ball((0, 0.045, 0.70), (0.078, 0.082, 0.115), 14, 18), skin), (*shapes.ball((0, 0.022, 0.735), (0.086, 0.100, 0.105), 12, 16), np.array((0.05, 0.03, 0.02)) * (1 + number % 3))]
    for s in (-1, 1):
        out += [limb([(s * 0.17, 0, 0.44), (s * 0.22, -0.02, 0.16), (s * 0.23, 0.04, -0.08)], [0.055, 0.045, 0.035], shirt), limb([(s * 0.23, 0.04, -0.08), (s * 0.23, 0.07, -0.20)], [0.035, 0.03], skin),
                limb([(s * 0.09, 0, -0.03), (s * 0.10, 0.01, -0.5), (s * 0.10, -0.01, -0.92)], [0.085, 0.06, 0.045], legs), limb([(s * 0.10, -0.05, -0.96), (s * 0.11, 0.17, -0.97)], [0.045, 0.035], legs * 0.5)]
    return out


def vehicle(number):
    """A dummy for a car: 4.6 m long, its middle 0.65 over the wheels' lowest point."""
    paint = np.array([(0.42, 0.05, 0.04), (0.05, 0.16, 0.36), (0.42, 0.42, 0.44)][number % 3])
    glass, rubber = np.array((0.03, 0.04, 0.05)), np.array((0.02, 0.02, 0.02))
    def box(rows, colour, sides=20):  # rows: (y, half width, half height, middle height)
        r = shapes.curve(rows, 24)
        p, t = shapes.tube(np.stack([0 * r[:, 0], r[:, 0], r[:, 3]], 1), np.maximum(r[:, 1], 0.02), np.maximum(r[:, 2], 0.02), sides, square=0.45)
        return p, t, colour
    out = [box([(-2.3, 0.70, 0.18, 0.0), (-2.2, 0.88, 0.28, 0.0), (-1.0, 0.94, 0.32, 0.0), (1.0, 0.94, 0.31, -0.02), (2.1, 0.86, 0.24, -0.06), (2.3, 0.66, 0.15, -0.08)], paint),
           box([(-1.75, 0.60, 0.05, 0.30), (-1.1, 0.68, 0.26, 0.50), (0.2, 0.68, 0.28, 0.52), (1.0, 0.62, 0.05, 0.28)], glass), box([(-0.95, 0.60, 0.03, 0.80), (-0.3, 0.62, 0.035, 0.82), (0.15, 0.58, 0.03, 0.80)], paint)]
    for x in (-0.84, 0.84):
        for y in (-1.4, 1.45):
            out.append((*shapes.tube([(x - 0.11, y, -0.33), (x + 0.11, y, -0.33)], [0.32, 0.32], [0.32, 0.32], 20, up=(0, 0, 1)), rubber))
    return out


def posed(b):
    """The same dummy with its bones where the scene says: {bone: place}."""
    skin, shirt, legs = [np.array(c) for c in ((0.42, 0.26, 0.19), (0.10, 0.20, 0.42), (0.06, 0.07, 0.11))]
    b = {k[5:]: np.array(v) for k, v in b.items()}
    def limb(line, r, colour):
        c = shapes.curve(line, 9)
        return (*shapes.tube(c, *[np.interp(np.linspace(0, 1, 9), np.linspace(0, 1, len(r)), r)] * 2, 12, up=(0.05, 1, 0.02)), colour)
    side = np.linalg.norm(b['R_UpperArm'] - b['L_UpperArm'])
    middle, right = (b['Pelvis'] + b['Neck1']) / 2, (b['R_UpperArm'] - b['L_UpperArm']) / side
    out = [limb([b['Pelvis'] - (0, 0, 0.06), middle, b['Neck1'] - (0, 0, 0.05), b['Neck1']], [0.15, 0.135, 0.17, 0.07], shirt), limb([b['Neck1'], b['Head']], [0.055, 0.05], skin)]
    up = np.array(b['Head'] - b['Neck1'])
    out.append((*shapes.ball(b['Head'] + up / np.linalg.norm(up) * 0.09, (0.085, 0.10, 0.12), 14, 18), skin))
    for s, way in (('L', -1), ('R', 1)):
        out += [limb([b['Neck1'] + right * way * 0.05 - (0, 0, 0.05), b[s + '_UpperArm']], [0.07, 0.06], shirt), limb([b[s + '_UpperArm'], b[s + '_Forearm']], [0.058, 0.045], shirt),
                limb([b[s + '_Forearm'], b[s + '_Hand']], [0.045, 0.032], shirt), limb([b[s + '_Hand'], (b[s + '_Finger11'] + b[s + '_Finger41']) / 2], [0.034, 0.028], skin),
                limb([b[s + '_Thigh'], b[s + '_Calf']], [0.088, 0.06], legs), limb([b[s + '_Calf'], b[s + '_Foot']], [0.06, 0.042], legs), limb([b[s + '_Foot'] - (0, 0, 0.03), b[s + '_Toe0']], [0.045, 0.035], legs * 0.5)]
    return out


def painted(img, calls):
    """Lines and rectangles of the mod's own screen drawing over the picture."""
    big = img.resize((img.width * 2, img.height * 2)).convert('RGBA')
    for kind, *a in calls:
        layer = Image.new('RGBA', big.size)
        d = ImageDraw.Draw(layer)
        c = tuple(int(max(0, min(1, v)) * 255 + 0.5) for v in a[4:8])
        if kind == 'rect':
            d.rectangle([a[0] * 2, a[1] * 2, (a[0] + a[2]) * 2, (a[1] + a[3]) * 2], c)
        elif kind == 'line':
            d.line([v * 2 for v in a[:4]], c, max(1, round(a[8] * 2)))
        big = Image.alpha_composite(big, layer)
    return big.convert('RGB').resize(img.size, Image.LANCZOS)


def lamps(p, n, scene):
    """What the lamps give in the dark, as in the game: measured in a picture taken in a dark room of
    the spider mod. It fades with the square of the way."""
    out = np.full((len(p), 3), 0.002)
    for l in scene['lamps']:
        d = np.array(l['at']) - p
        far = np.linalg.norm(d, axis=1)
        out += (0.16 * np.maximum((d * n).sum(1) / np.maximum(far, 1e-6), 0) * np.maximum(1 - (far / l['range']) ** 4, 0) ** 2 / np.maximum(far, 0.1) ** 2 * l['power'])[:, None] * (np.array(l['colour']) / 255) ** 2.2
    return out


def draw(models, scene, W=1280, H=800, ss=int(os.environ.get('FINE', 2))):  # FINE=1: without smooth edges, but fast
    pos, nor, col, tri, glow, n = [], [], [], [], [], 0
    for part in scene['parts']:
        m, R = models[part['model']], turn(*part['rot'])
        pos.append(m['pos'] @ R.T + part['at'])
        nor.append(m['normals'] @ R.T)
        colours = np.frombuffer(m['palette'], np.uint8).reshape(-1, 4)[:, :3] / 255
        col.append(colours[m['colour'] >> 16 & 255] ** 2.2)
        glow.append(np.tile(GLOWS.get(part['model'], (0, 0, 0)), (len(m['pos']), 1)))
        tri.append(m['tri'].astype(np.int64) + n)
        n += len(m['pos'])
    for one, dummy in [(o, person) for o in scene.get('people', ())] + [(o, vehicle) for o in scene.get('cars', ())]:
        R = turn(*one['rot'])
        for q, t, colour in dummy(one['number']):
            pos.append(q @ R.T + one['at'])
            nor.append(shapes.smooth(q, t) @ R.T)
            col.append(np.tile(colour, (len(q), 1)))
            glow.append(np.zeros((len(q), 3)))
            tri.append(t + n)
            n += len(q)
    for q, t, colour in posed(scene['bones']) if scene.get('bones') else ():
        pos.append(q)
        nor.append(shapes.smooth(q, t))
        col.append(np.tile(colour, (len(q), 1)))
        glow.append(np.zeros((len(q), 3)))
        tri.append(t + n)
        n += len(q)
    for a, b, c, d in scene['walls']:  # flat grey walls and floors: four corners
        q = np.array([a, b, c, d], float)
        k = np.cross(q[1] - q[0], q[3] - q[0])
        pos.append(q)
        nor.append(np.tile(k / np.linalg.norm(k), (4, 1)))
        col.append(np.full((4, 3), 0.33))
        glow.append(np.zeros((4, 3)))
        tri.append(np.array([[0, 1, 2], [0, 2, 3]]) + n)
        n += 4
    pos, nor, col, glow, tri = map(np.concatenate, (pos, nor, col, glow, tri))
    # What the sun sees.
    s = np.cross(SUN, (0, 0, 1))
    s /= np.linalg.norm(s)
    basis = np.stack([s, np.cross(SUN, s), SUN])
    middle = np.array(scene['look'], float)
    q = (pos - middle) @ basis.T
    half, size = scene.get('half', 9.0), 3072
    shadow, ids = np.full((size, size), -1.0), np.zeros((size, size), np.int64)
    if not scene.get('lamps'):
        raster((q[:, 0] + half) * size / 2 / half, (q[:, 1] + half) * size / 2 / half, q[:, 2] + 1000, tri, size, size, shadow, ids)
    # What the camera sees.
    eye = np.array(scene['eye'], float)
    f = middle - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, (0, 0, 1))
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    w, h = W * ss, H * ss
    k = h / 2 / np.tan(np.radians(scene.get('fov', 50)) / 2)
    d = pos - eye
    z = d @ f
    inv = np.where(z > 0.1, 1 / np.maximum(z, 0.1), -1)
    # Big walls would reach behind the camera: cut into small pieces by the caller.
    depth, ident = np.zeros((h, w)), np.full((h, w), -1, np.int64)
    raster(w / 2 + d @ r * inv * k, h / 2 - d @ u * inv * k, inv, tri, w, h, depth, ident)
    yy, xx = np.nonzero(ident >= 0)
    t = tri[ident[yy, xx]]
    ray = f + ((xx + 0.5 - w / 2) / k)[:, None] * r - ((yy + 0.5 - h / 2) / k)[:, None] * u
    p = eye + ray / depth[yy, xx][:, None]
    a, b, c = pos[t[:, 0]], pos[t[:, 1]], pos[t[:, 2]]
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11, d20, d21 = [(x * y).sum(1) for x, y in ((v0, v0), (v0, v1), (v1, v1), (v2, v0), (v2, v1))]
    den = np.maximum(d00 * d11 - d01 * d01, 1e-18)
    v, ww = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
    bary = np.stack([1 - v - ww, v, ww], 1)
    mix = lambda q: (q[t] * (bary[..., None] if q.ndim == 2 else bary)).sum(1)
    N, C, G = mix(nor), mix(col), mix(glow)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    side = (N * ray).sum(1) > 0
    N[side] *= -1
    sun = np.zeros(len(p)) if scene.get('lamps') else light(p, (p - middle) @ basis.T, shadow, size / 2 / half, half) * np.maximum(N @ SUN, 0)
    sky = 0.5 + 0.5 * N[:, 2]
    to = -ray / np.linalg.norm(ray, axis=1, keepdims=True)
    hv = to + SUN
    hv /= np.linalg.norm(hv, axis=1, keepdims=True)
    shine = np.maximum((N * hv).sum(1), 0) ** 28 * (C.max(1) < 0.3) * 0.12
    lit = C * (sun[:, None] * (2.6, 2.4, 2.1) + sky[:, None] * (0.50, 0.60, 0.78) + 0.12) + (shine * (sun > 0))[:, None]
    if scene.get('lamps'):  # no sun down there
        lit = C * lamps(p, N, scene)
        lit *= np.exp(-FOG * np.linalg.norm(p - eye, axis=1))[:, None]
        G *= np.exp(-FOG * np.linalg.norm(p - eye, axis=1))[:, None]
        # The game's eye: opens in the dark, up to a point.
        open_ = np.clip(0.10 / np.exp(np.log((lit + G).mean(1) + 1e-3).mean()), 0.8, float(os.environ.get('EYE', 14)))
        print('%s: exposure %.2f' % (scene['name'], open_), flush=True)
        lit, G = lit * open_, G * open_
    lit += G
    img = np.empty((h, w, 3))
    img[:] = np.linspace((0.32, 0.48, 0.72), (0.72, 0.78, 0.82), h)[:, None]
    img[yy, xx] = lit
    img = img.reshape(H, ss, W, ss, 3).mean((1, 3))
    if scene.get('lamps'):
        img = img ** 2.2 / (img ** 2.2 + 0.35 ** 2.2)  # the game's picture swallows what is dark: measured too
    else:
        img = img * (1 + img / 4) / (1 + img)  # soft shoulder
    return Image.fromarray((np.clip(img, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8))


if __name__ == '__main__':
    scenes = json.load(open(sys.argv[1]))
    if len(sys.argv) > 3:
        scenes = [s for s in scenes if s['name'] in sys.argv[3:]]
    models = load({part['model'] for s in scenes for part in s['parts']})
    # One after the other: numba spreads each of them over the processor already, and falls over when it is asked by
    # several threads at once. More at a time: more of this program, each with some of the scenes.
    for s in scenes:
        img = draw(models, s)
        (painted(img, s['hud']) if s.get('hud') else img).save(os.path.join(sys.argv[2], s['name'] + '.png'))
