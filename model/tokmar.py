"""TOKMAR, the strong alien, as triangle meshes. Metres, as large as he is: 2.9 m to the top of the shell.

A domed shell of stone on his back, scutes with growth rings and pale seams between them; a small blunt head
sunk between the shoulders; two huge forearms down to the ground with fists like mallets; short thick legs
and a heavy tail.

Axes as for KORZAN: head, chest, hips and feet have +x right, +y ahead, +z up; limbs go along +y from their
upper joint, arms with +x ahead, legs with +z ahead. One arm and one leg serve both sides. What is larger
than a metre has its origin in the middle; scripts/lib/aliens/tokmar.luau says where that is.
"""
import numpy as np

import shapes
from shapes import Mesh, ball, curve, noise, shade, tube
from tiles import Hull, clip, facing, outline, plates, resample, ribbon, ring_faces, under

SKIN, SHELL, CREAM, DARK, TAR, BLACK = range(0, 96, 16)
HIDE, SCUTE = (SKIN, SKIN, DARK), (SHELL, SHELL, DARK)


def palette():
    return shapes.palette(((6, 24, 24), (66, 158, 150)), ((58, 32, 8), (236, 178, 84)), ((132, 112, 78), (252, 242, 216)),
                          ((10, 9, 8), (74, 58, 40)), ((22, 22, 25), (128, 126, 124)), ((0, 0, 0), (0, 0, 0)))


# --- scutes: plates of stone that have grown ring by ring ---

def voronoi(seeds, bound):
    """For each seed the part of `bound` that is nearest to it, as a function of how much it is made smaller."""
    def cell(i):
        def shape(less):
            p = np.asarray(bound, float)
            for j, q in enumerate(seeds):
                if j != i:
                    d = q - seeds[i]
                    far = np.linalg.norm(d)
                    p = clip(p, d / far, d @ (q + seeds[i]) / 2 / far - less)
                    if len(p) < 3:
                        return None
            return p
        return shape
    return [cell(i) for i in range(len(seeds))]


def scute(m, cell, surface, scale, gap=0.016, step=0.085, rings=3, high=0.030, rise=0.014, peak=0.0, tone=0.42, deep=0.030, ramp=SHELL):
    """One scute. `cell(less)`: its outline on a flat map; `surface(points, lift)`: from the map to the body;
    `scale`: metres to one on the map. `high`: how far it stands out; `peak`: how much more in its middle."""
    big = cell(gap / 2 / scale)
    if big is None:
        return
    q = outline(big, step / scale)
    k, c = len(q), big.mean(0)
    size = np.linalg.norm(q - c, axis=1).mean() * scale
    shrink = lambda less: c + (q - c) * max(0.02, 1 - less / size)
    light = tone + m.rng.uniform(-0.09, 0.11)
    rows, tones = [surface(q, -deep), surface(q, high * 0.45)], [np.full(k, 0.10), np.full(k, light * 0.55)]
    lift = high
    rows.append(surface(shrink(0.014), lift))
    tones.append(np.full(k, light + 0.24))
    for r in range(1, rings + 1):
        far = 0.014 + (size - 0.03) * r / (rings + 0.9)
        rows.append(surface(shrink(far), lift + peak * (r / (rings + 1)) ** 1.4 - 0.004))
        tones.append(np.full(k, light - 0.20))
        lift += rise * (0.8 ** r)
        rows.append(surface(shrink(far + 0.012), lift + peak * (r / (rings + 1)) ** 1.4))
        tones.append(np.full(k, light + 0.13 - 0.05 * r))
    rows.append(surface(c[None], lift + peak))
    tones.append(np.array([light - 0.02]))
    n = len(rows) - 1
    pos = np.concatenate(rows)
    spoke = np.stack([(n - 1) * k + np.arange(k), (n - 1) * k + (np.arange(k) + 1) % k, np.full(k, n * k)], 1)
    tri = np.concatenate([ring_faces(k, n - 1), spoke])
    out = surface(c[None], 1.0)[0] - surface(c[None], 0.0)[0]
    top = facing(pos, tri[2 * k:], out)
    same = (top == tri[2 * k:]).all()
    tri = tri if same else tri[:, ::-1]
    value = np.concatenate(tones)
    value = value + 0.13 * noise(pos, 3.5, 21) + 0.07 * noise(pos, 13, 22)
    # The side walls are hard edged against the face.
    m.add(pos[:2 * k], tri[:2 * k], np.concatenate([shade(DARK, tones[0]), shade(ramp, tones[1])]))
    m.add(pos[k:], tri[2 * k:] - k, shade(ramp, value)[k:])


# --- the shell on his back. Its middle is the middle of the opening; it bulges to -y ---

WIDE, LONG, DEEP = 0.93, 0.97, 0.80  # half its width and length, and its depth
OPEN = 1.80  # radians from the crown to the rim
ROUND = 1.62  # metres one stands for on the flat map


def dome(q, lift=0.0):
    """From the map (a disc: right, up) to the surface."""
    q = np.asarray(q, float)
    r = np.linalg.norm(q, axis=1)
    f = np.minimum(r, 1.05) * OPEN
    s = np.where(r > 1e-9, np.sin(f) / np.maximum(r, 1e-9), OPEN)
    x, z, y = q[:, 0] * s, q[:, 1] * s, -np.cos(f)
    n = np.stack([x / WIDE, y / DEEP, z / LONG], 1)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    # The rim turns up a little.
    flare = 0.05 * np.clip((r - 0.80) / 0.2, 0, 1) ** 2
    return np.stack([x * WIDE * (1 + flare), y * DEEP, z * LONG * (1 + flare)], 1) + n * np.reshape(lift, (-1, 1))


SPINE = [(0, z) for z in (-0.66, -0.33, 0.0, 0.33, 0.66)]
RIBS = [(s * x, z) for s in (-1, 1) for x, z in ((0.40, -0.50), (0.46, -0.165), (0.46, 0.165), (0.40, 0.50))]
RIM = [(0.935 * np.sin(a), 0.935 * np.cos(a)) for a in (np.arange(22) + 0.5) / 22 * 2 * np.pi]
DISC = np.array([(np.sin(a), np.cos(a)) for a in np.arange(44) / 44 * 2 * np.pi])


def shell():
    m = Mesh(601)
    seeds = np.array(SPINE + RIBS + RIM)
    cells = voronoi(seeds, DISC)
    for i, cell in enumerate(cells):
        rim = i >= len(SPINE) + len(RIBS)
        scute(m, cell, dome, ROUND, gap=0.026, step=0.10 if rim else 0.115, rings=1 if rim else 4, high=0.034 if rim else 0.040, rise=0.018,
              peak=0.0 if rim else (0.070 if i < len(SPINE) else 0.050), tone=0.36 if rim else 0.45, deep=0.034)
    return m


def shell_seams():
    """The pale lines between the scutes, and what closes the shell in front."""
    m = Mesh(602)
    n, rows = 30, 9
    a = np.arange(n) / n * 2 * np.pi
    r = np.linspace(0.03, 1.0, rows)
    q = np.stack([np.outer(r, np.sin(a)).ravel(), np.outer(r, np.cos(a)).ravel()], 1)
    pos = dome(q, 0.004)
    tri = ring_faces(n, rows - 1)
    p = pos[tri]
    if (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * p.mean(1)).sum() < 0:
        tri = tri[:, ::-1]
    m.add(pos, tri, shade(CREAM, 0.55 + 0.25 * noise(pos, 5, 23)))
    # In front the hide swells out of the opening, up to the neck and the shoulders.
    rows = 19
    r = np.concatenate([[1.0, 0.955], np.linspace(0.93, 0.0, rows - 2)])
    edge = dome(q[-n:], 0.0)
    y = np.concatenate([[edge[:, 1].mean(), 0.02], 0.05 + 0.24 * np.sqrt(np.clip(1 - (r[2:] / 0.93) ** 2, 0, 1)) + 0.022 * np.cos(r[2:] * 40) * (r[2:] < 0.88)])
    pos = np.concatenate([edge * (k, 0, k) + (0, h, 0) for k, h in zip(np.maximum(r, 0.02), y)])
    colour = shade(SKIN, 0.34 + 0.16 * noise(pos, 4, 39) + 0.13 * np.repeat(np.cos(r * 40), n) + 0.08 * noise(pos, 17, 41))
    colour[:2 * n] = shade(DARK, 0.35)
    tri = ring_faces(n, rows - 1)
    m.add(pos, facing(pos, tri, np.array((0, 1.0, 0))), colour)
    return m


# --- hide: thick skin with folds, pale lines on it ---

def hide(m, hull, n, seed, tone=0.42, stretch=1.3, only=None, step=0.075, gap=0.012, span=(0.0, 1.0)):
    under(m, hull, 11, 22, shade(SKIN, 0.20), sink=0.003)
    plates(m, hull, n, HIDE, gap=gap, bevel=0.011, rise=0.008, deep=0.010, flat=0.10, stretch=stretch, step=step, tone=tone, span=span, only=only, calm=3)


def stripe(m, hull, a, u, wide, tone=0.62, lift=0.022, n=14):
    """A pale line on a hull through the given angles and places."""
    t = curve(np.stack([np.asarray(a, float), np.asarray(u, float)], 1), n)
    line = hull.at(t[:, 0], t[:, 1])
    out = hull.out(t[:, 0], t[:, 1])
    along = np.gradient(line, axis=0)
    side = np.cross(along, out)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    w = (wide * np.sin(np.pi * np.linspace(0.10, 0.90, n)) ** 0.5)[:, None]
    pos = np.concatenate([line - side * w + out * lift * 0.55, line + out * lift, line + side * w + out * lift * 0.55])
    i = np.arange(n - 1)
    tri = np.concatenate([np.concatenate([np.stack([r * n + i, r * n + i + 1, r * n + i + n + 1], 1), np.stack([r * n + i, r * n + i + n + 1, r * n + i + n], 1)]) for r in (0, 1)])
    p = pos[tri]
    flip = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * np.concatenate([out[i]] * 4)).sum(1) < 0
    tri[flip] = tri[flip][:, ::-1]
    m.add(pos, tri, shade(CREAM, tone + 0.15 * noise(pos, 9, 24)))


# --- the trunk: origin in its middle, 0.52 under the neck ---

TRUNK = Hull([(0.64, 0.12, 0.10, 0.10), (0.56, 0.34, 0.24, 0.06), (0.38, 0.52, 0.34, 0.03), (0.12, 0.56, 0.40, 0.04), (-0.16, 0.51, 0.42, 0.06), (-0.40, 0.43, 0.37, 0.04), (-0.58, 0.32, 0.28, 0.0), (-0.66, 0.12, 0.12, 0.0)], 'z', 0.86)


def trunk():
    m = Mesh(611)
    hide(m, TRUNK, 40, 611, tone=0.40, stretch=0.9, only=lambda a, u: 0.80 < abs(a) < 2.5, step=0.10)
    # The belly: pairs of broad plates, one under the other, with pale seams.
    a = np.linspace(-0.92, 0.92, 15)
    u = np.linspace(0.10, 0.93, 16)
    aa, uu = np.tile(a, 16), np.repeat(u, 15)
    pos = TRUNK.at(aa, uu) + TRUNK.out(aa, uu) * 0.006
    i, j = [q.ravel() for q in np.meshgrid(np.arange(15), np.arange(14), indexing='ij')]
    k = i * 15 + j
    tri = np.concatenate([np.stack([k, k + 1, k + 16], 1), np.stack([k, k + 16, k + 15], 1)])
    m.add(pos, facing(pos, tri, np.array((0, 1.0, 0))), shade(CREAM, 0.50 + 0.2 * noise(pos, 6, 25)))
    seeds = np.array([(s * 0.23, z) for z in (0.09, 0.27, 0.45, 0.63, 0.81) for s in (-1, 1)])
    bound = [(-0.47, 0.0), (0.47, 0.0), (0.47, 0.90), (-0.47, 0.90)]
    flat = lambda q, lift: TRUNK.at(q[:, 0] * 1.9, 0.09 + q[:, 1] * 0.93) + TRUNK.out(q[:, 0] * 1.9, 0.09 + q[:, 1] * 0.93) * lift
    for cell in voronoi(seeds, bound):
        scute(m, cell, flat, 1.05, gap=0.024, step=0.09, rings=2, high=0.026, rise=0.012, peak=0.012, tone=0.52, deep=0.016)
    for s in (-1, 1):
        line = curve([(s * 0.04, 0.06, 0.62), (s * 0.30, 0.04, 0.62), (s * 0.56, 0.00, 0.50)], 8)
        pos, tri = tube(line, np.linspace(0.20, 0.17, 8), np.linspace(0.17, 0.16, 8), 12)
        m.add(pos, tri, shade(SKIN, 0.40 + 0.18 * noise(pos, 5, 40)))
    # Folds of the neck over the chest.
    for z, w in ((0.50, 0.30), (0.44, 0.36)):
        t = np.linspace(-1.25, 1.25, 15)
        c = np.stack([np.sin(t) * w, 0.10 + np.cos(t) * 0.24, np.full(15, z) - 0.05 * np.cos(t)], 1)
        pos, tri = tube(c, np.full(15, 0.055), np.full(15, 0.045), 7)
        m.add(pos, tri, shade(SKIN, 0.42 + 0.18 * noise(pos, 5, 26)))
    return m


# --- the hips: origin at the pelvis ---

HIPS = Hull([(0.28, 0.24, 0.22, 0.0), (0.18, 0.40, 0.34, 0.01), (0.02, 0.45, 0.38, -0.01), (-0.14, 0.42, 0.35, -0.03), (-0.26, 0.28, 0.25, -0.03), (-0.32, 0.08, 0.08, -0.03)], 'z', 0.88)


def hips():
    m = Mesh(621)
    hide(m, HIPS, 34, 621, tone=0.38, stretch=0.9, step=0.09)
    for s in (-1, 1):
        stripe(m, HIPS, (s * 0.35, s * 0.9, s * 1.7), (0.52, 0.42, 0.40), 0.026)
    return m


# --- limbs, along +y ---

UPPER = Hull([(-0.20, 0.06, 0.06, 0), (-0.15, 0.18, 0.17, 0), (-0.03, 0.255, 0.24, 0), (0.12, 0.25, 0.23, 0), (0.34, 0.20, 0.19, 0), (0.58, 0.165, 0.16, 0), (0.78, 0.17, 0.165, 0), (0.88, 0.14, 0.14, 0), (0.92, 0.05, 0.05, 0)], 'y')
FORE = Hull([(-0.13, 0.05, 0.05, 0), (-0.09, 0.14, 0.14, 0), (0.02, 0.19, 0.18, 0), (0.20, 0.22, 0.205, 0), (0.42, 0.265, 0.24, 0), (0.60, 0.29, 0.262, 0), (0.72, 0.265, 0.24, 0), (0.80, 0.19, 0.17, 0), (0.83, 0.06, 0.06, 0)], 'y', 0.94)
THIGH = Hull([(-0.17, 0.068, 0.068, 0), (-0.12, 0.194, 0.194, 0), (0.0, 0.279, 0.285, 0), (0.16, 0.285, 0.296, 0.01), (0.34, 0.245, 0.257, 0.01), (0.48, 0.222, 0.234, 0), (0.57, 0.160, 0.160, 0), (0.60, 0.057, 0.057, 0)], 'y')
CALF = Hull([(-0.12, 0.058, 0.058, 0), (-0.07, 0.174, 0.174, 0), (0.03, 0.226, 0.238, 0), (0.18, 0.232, 0.244, -0.005), (0.32, 0.220, 0.226, 0), (0.44, 0.238, 0.244, 0), (0.50, 0.220, 0.232, 0), (0.53, 0.070, 0.070, 0)], 'y')


def rings(m, hull, places, wide, sides=2):
    """Pale lines half round a limb, on the front and on the back."""
    for k, u in enumerate(places):
        for s in range(sides):
            a = np.pi / 2 + s * np.pi + (0.25 if k % 2 else -0.15)
            stripe(m, hull, (a - 0.95, a, a + 0.95), (u + 0.030, u - 0.012, u + 0.030), wide)


def upper():
    m = Mesh(631)
    hide(m, UPPER, 34, 631)
    rings(m, UPPER, (0.44, 0.56, 0.68), 0.026)
    return m


def fore():
    """Hide at the elbow, then a sleeve of stone scutes that gets wider to the fist."""
    m = Mesh(632)
    under(m, FORE, 12, 22, shade(CREAM, 0.50 + 0 * np.arange(12 * 22)), sink=0.002, span=(0.26, 1.0))
    under(m, FORE, 5, 20, shade(SKIN, 0.20), sink=0.0, span=(0.0, 0.32))
    plates(m, FORE, 34, HIDE, gap=0.012, bevel=0.010, rise=0.008, deep=0.010, flat=0.1, stretch=1.2, step=0.10, tone=0.42, only=lambda a, u: u < 0.30, calm=3)
    # Three rows of seven, each row turned against the next.
    n = 7
    long = 0.62
    seeds, bound = [], [(-0.5, 0), (0.5, 0), (0.5, 1), (-0.5, 1)]
    flat = lambda q, lift: FORE.at(q[:, 0] * 2 * np.pi, 0.28 + q[:, 1] * long) + FORE.out(q[:, 0] * 2 * np.pi, 0.28 + q[:, 1] * long) * lift
    for r in range(3):
        for k in range(-1, n + 1):
            seeds.append(((k + 0.5 + 0.5 * (r % 2)) / n - 0.5, (r + 0.5) / 3))
    seeds = np.array(seeds)
    wide = np.array((1.55, 0.62))
    cells = voronoi(seeds * wide, np.array([(-0.75, 0), (0.75, 0), (0.75, 1), (-0.75, 1)]) * wide)
    for (x, _), cell in zip(seeds, cells):
        if -0.5 <= x < 0.5 - 1e-6:
            scute(m, lambda less, cell=cell: None if cell(less) is None else cell(less), lambda q, lift: flat(q / wide, lift), 1.0, gap=0.022, step=0.098, rings=2, high=0.030, rise=0.014, peak=0.022, tone=0.44, deep=0.018)
    return m


def thigh():
    m = Mesh(633)
    hide(m, THIGH, 20, 633, step=0.11)
    rings(m, THIGH, (0.46, 0.60), 0.025)
    return m


def calf():
    m = Mesh(634)
    hide(m, CALF, 18, 634, stretch=1.0, step=0.10)
    # A shield on the shin and the knee: +z is ahead.
    flat = lambda q, lift: CALF.at(q[:, 0] / 0.2, 0.18 + q[:, 1] / 0.62) + CALF.out(q[:, 0] / 0.2, 0.18 + q[:, 1] / 0.62) * lift
    bound = [(-0.13, 0.0), (0.13, 0.0), (0.15, 0.20), (0.10, 0.42), (-0.10, 0.42), (-0.15, 0.20)]
    for cell in voronoi(np.array([(0, 0.08), (0, 0.24), (0, 0.37)]), bound):
        scute(m, cell, flat, 1.0, gap=0.018, step=0.06, rings=2, high=0.030, rise=0.012, peak=0.018, tone=0.44, deep=0.012)
    return m


def block(m, a, b, wide, thick, up, tone, ramp=SHELL, sides=8):
    """A stone with round edges from `a` to `b`."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    t = np.array((0, 0.10, 0.30, 0.70, 0.90, 1.0))
    k = np.array((0.62, 0.92, 1.0, 1.0, 0.92, 0.62))
    pos, tri = tube(a + (b - a) * t[:, None], wide * k, thick * k, sides, up=up, square=0.62)
    m.add(pos, tri, shade(ramp, tone + 0.14 * noise(pos, 7, 27) + np.append(np.repeat(np.where((k < 0.95) & (k > 0.7), 0.16, 0), sides), (-0.2, -0.2))))


def fist(side):
    """A mallet: four fingers of three stones each, the thumb across them. The palm looks along side * z, the
    thumb is at +x. From the wrist to the knuckles 0.46."""
    def make():
        m = Mesh(641 + side)
        palm = Hull([(-0.10, 0.12, 0.10, 0), (-0.04, 0.20, 0.17, 0), (0.08, 0.250, 0.195, 0), (0.24, 0.262, 0.195, 0), (0.34, 0.245, 0.175, 0), (0.39, 0.12, 0.08, 0)], 'y', 0.66)
        hide(m, palm, 10, 641, tone=0.40, stretch=0.9, step=0.14)
        for k, x in enumerate((-0.196, -0.066, 0.066, 0.196)):
            w, less = 0.060, (0.022, 0.0, 0.0, 0.012)[k]
            at = lambda y, z: (x, y - less, -side * z)
            block(m, at(0.10, 0.205), at(0.330, 0.232), w, 0.046, (0, 0, -side), 0.44)
            block(m, at(0.355, 0.200), at(0.420, 0.010), w * 1.03, 0.050, (0, 1, 0), 0.52)
            block(m, at(0.412, -0.035), at(0.330, -0.195), w, 0.044, (0, 1, 0), 0.44)
        for a, b, wide in (((0.21, 0.05, 0.10), (0.285, 0.18, 0.16), 0.068), ((0.285, 0.20, 0.175), (0.215, 0.315, 0.235), 0.064), ((0.195, 0.335, 0.245), (0.060, 0.350, 0.262), 0.056)):
            block(m, np.array(a) * (1, 1, side), np.array(b) * (1, 1, side), wide, wide * 0.8, (0, 0.2, 1), 0.46, SKIN if wide > 0.066 else SHELL)
        return m
    return make


def foot():
    """Round like that of an elephant, with three broad nails."""
    m = Mesh(651)
    stump = Hull([(0.16, 0.182, 0.190, 0.0), (0.10, 0.228, 0.230, 0.01), (0.0, 0.245, 0.263, 0.035), (-0.06, 0.268, 0.297, 0.050), (-0.088, 0.257, 0.286, 0.050), (-0.092, 0.057, 0.056, 0.05)], 'z', 0.92)
    under(m, stump, 9, 22, shade(SKIN, 0.18), sink=0.003)
    plates(m, stump, 23, HIDE, gap=0.010, bevel=0.010, rise=0.007, deep=0.010, flat=0.1, stretch=0.8, step=0.07, tone=0.40, span=(0.0, 0.93), calm=3)
    for a, w in ((-0.55, 0.066), (0.0, 0.076), (0.55, 0.066)):
        c = stump.at(np.array([a]), np.array([0.72]))[0]
        way = np.array((np.sin(a) * 0.8, np.cos(a), 0))
        line = curve([c - way * 0.07 + (0, 0, 0.055), c + way * 0.010 + (0, 0, 0.040), c + way * 0.052 + (0, 0, -0.030)], 7)
        t = np.linspace(0, 1, 7)
        pos, tri = tube(line, w * np.interp(t, (0, 0.5, 1), (0.75, 1.0, 0.85)), 0.044 * np.interp(t, (0, 0.5, 1), (0.8, 1.0, 0.7)), 9, square=0.7)
        pos[:, 2] = np.maximum(pos[:, 2], -0.090)
        m.add(pos, tri, shade(CREAM, 0.42 + 0.2 * noise(pos, 9, 30)))
    return m


# --- the tail: three pieces, each along +y from its root, +z up ---

TAILS = [Hull([(-0.14, 0.12, 0.12, 0), (-0.06, 0.245, 0.23, 0), (0.08, 0.255, 0.235, 0), (0.28, 0.215, 0.20, 0), (0.44, 0.185, 0.17, 0), (0.52, 0.12, 0.11, 0), (0.54, 0.04, 0.04, 0)], 'y'),
         Hull([(-0.10, 0.08, 0.07, 0), (-0.04, 0.175, 0.16, 0), (0.06, 0.185, 0.170, 0), (0.22, 0.155, 0.14, 0), (0.38, 0.128, 0.118, 0), (0.45, 0.08, 0.07, 0), (0.47, 0.03, 0.03, 0)], 'y'),
         Hull([(-0.08, 0.06, 0.05, 0), (-0.03, 0.120, 0.112, 0), (0.05, 0.128, 0.118, 0), (0.18, 0.108, 0.10, 0), (0.32, 0.085, 0.08, 0), (0.44, 0.045, 0.045, 0), (0.48, 0.01, 0.01, 0)], 'y')]


def tail(k):
    def make():
        m = Mesh(661 + k)
        hull = TAILS[k]
        hide(m, hull, (20, 18, 15)[k], 661 + k, stretch=1.0, only=lambda a, u: abs(a) > 0.75, step=0.10 - 0.015 * k)
        # A row of scutes on top: a = 0 is +z.
        r = float(np.interp(0.4, np.linspace(0, 1, 200), hull.r[:, 1]))
        long = hull.long * 0.74
        flat = lambda q, lift: hull.at(q[:, 0] / r, 0.13 + q[:, 1] / hull.long) + hull.out(q[:, 0] / r, 0.13 + q[:, 1] / hull.long) * lift
        n = 3
        w = r * 0.82
        bound = [(-w, 0), (w, 0), (w * 0.72, long), (-w * 0.72, long)]
        for cell in voronoi(np.array([(0, long * (i + 0.5) / n) for i in range(n)]), bound):
            scute(m, cell, flat, 1.0, gap=0.020, step=0.07, rings=2, high=0.028, rise=0.012, peak=0.040 - 0.01 * k, tone=0.44, deep=0.014)
        for s in (-1, 1):
            stripe(m, hull, (s * 1.15, s * 1.25, s * 1.20), (0.12, 0.5, 0.88), 0.020 - 0.004 * k)
        return m
    return make


# --- the head: small and blunt; origin in the middle of the skull ---

HEAD = Hull([(-0.27, 0.05, 0.05, -0.01), (-0.24, 0.125, 0.120, -0.01), (-0.14, 0.168, 0.158, 0.005), (-0.02, 0.180, 0.172, 0.012), (0.09, 0.172, 0.160, 0.004), (0.18, 0.140, 0.128, -0.014), (0.245, 0.095, 0.090, -0.034), (0.285, 0.045, 0.046, -0.050), (0.295, 0.012, 0.012, -0.055)], 'y', 0.90)


def head_out(a, u):
    c = (np.asarray(a) + np.pi) % (2 * np.pi) - np.pi  # 0 is up, pi / 2 the right
    s = np.abs(c)
    brow = 0.026 * np.exp(-((s - 0.72) / 0.22) ** 2 - ((u - 0.55) / 0.10) ** 2)
    eye = -0.034 * np.exp(-((s - 1.12) / 0.17) ** 2 - ((u - 0.60) / 0.070) ** 2)
    mouth = -0.016 * np.exp(-((s - 2.02) / 0.09) ** 2) * np.clip((u - 0.42) / 0.12, 0, 1)
    jaw = 0.014 * np.exp(-((s - 2.35) / 0.25) ** 2) * np.clip((u - 0.35) / 0.15, 0, 1) * np.clip((0.95 - u) / 0.2, 0, 1)
    return brow + eye + mouth + jaw


HEAD.bend = head_out


def head():
    m = Mesh(671)
    n, rows = 48, 30
    a = np.arange(n) / n * 2 * np.pi
    u = np.linspace(0, 1, rows)
    aa, uu = np.tile(a, rows), np.repeat(u, n)
    pos = HEAD.at(aa, uu)
    pos = pos + HEAD.out(aa, uu) * (0.0035 * noise(pos, 16, 31))[:, None]
    tri = ring_faces(n, rows - 1)
    p = pos[tri]
    if (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) - pos.mean(0))).sum() < 0:
        tri = tri[:, ::-1]
    s = np.abs((aa + np.pi) % (2 * np.pi) - np.pi)
    colour = shade(SKIN, 0.44 + 0.16 * noise(pos, 7, 32) + 0.08 * noise(pos, 26, 33))
    mouth = (np.abs(s - 2.02) < 0.085) & (uu > 0.50)
    hollow = np.exp(-((s - 1.12) / 0.20) ** 2 - ((uu - 0.60) / 0.080) ** 2) > 0.45
    colour = np.where(mouth | hollow, shade(DARK, 0.25), colour)
    m.add(pos, tri, colour)
    # The beak, pale, above and below the mouth.
    for low, high, begins in ((-1.90, 1.90, 0.765), (2.16, 2 * np.pi - 2.16, 0.80)):
        t = np.linspace(low, high, 19)
        v = np.linspace(0, 1, 6)
        tt, vv = np.tile(t, 6), np.repeat(v, 19)
        w = begins + 0.05 * np.abs(np.cos(tt)) + (1 - begins - 0.05 * np.abs(np.cos(tt))) * vv
        q = HEAD.at(tt, w) + HEAD.out(tt, np.minimum(w, 0.97)) * np.where(vv == 0, -0.004, 0.010)[:, None]
        q[vv == 1] = HEAD.at(0.0, 1.0) * (0, 1, 0) + (0, 0.012, -0.055)
        i, j = [x.ravel() for x in np.meshgrid(np.arange(5), np.arange(18), indexing='ij')]
        k = i * 19 + j
        t3 = np.concatenate([np.stack([k, k + 1, k + 20], 1), np.stack([k, k + 20, k + 19], 1)])
        p = q[t3]
        flip = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) - (0, 0.10, -0.02))).sum(1) < 0
        t3[flip] = t3[flip][:, ::-1]
        m.add(q, t3, shade(CREAM, 0.36 + 0.22 * noise(q, 10, 34) + 0.12 * vv))
    # A helmet of three scutes on the skull and one over each eye.
    flat = lambda q, lift: HEAD.at(q[:, 0] / 0.17, 0.10 + q[:, 1] / 0.62) + HEAD.out(q[:, 0] / 0.17, 0.10 + q[:, 1] / 0.62) * lift
    bound = [(-0.115, 0.0), (0.115, 0.0), (0.150, 0.13), (0.125, 0.27), (0.045, 0.36), (-0.045, 0.36), (-0.125, 0.27), (-0.150, 0.13)]
    for cell in voronoi(np.array([(0, 0.07), (-0.075, 0.20), (0.075, 0.20), (0, 0.31)]), bound):
        scute(m, cell, flat, 1.0, gap=0.013, step=0.045, rings=1, high=0.017, rise=0.008, peak=0.008, tone=0.46, deep=0.010)
    for side in (-1, 1):  # pale lines from the eye back over the cheek
        stripe(m, HEAD, (side * 1.30, side * 1.42, side * 1.50), (0.50, 0.32, 0.12), 0.012, lift=0.006, n=11)
        stripe(m, HEAD, (side * 1.72, side * 1.76, side * 1.80), (0.62, 0.38, 0.14), 0.012, lift=0.006, n=11)
    # The neck, folded.
    line = curve([(0, -0.14, -0.02), (0, -0.28, -0.06), (0, -0.44, -0.12)], 8)
    pos, tri = tube(line, 0.15 + 0.012 * np.cos(np.arange(8) * np.pi), 0.14 + 0.012 * np.cos(np.arange(8) * np.pi), 14, up=(0, 0, 1))
    m.add(pos, tri, shade(SKIN, 0.34 + 0.16 * noise(pos, 6, 35)))
    return m


def eyes():
    m = Mesh(672)
    for s in (-1, 1):
        c, out = HEAD.at(np.array([s * 1.10]), np.array([0.605]))[0], HEAD.out(np.array([s * 1.10]), np.array([0.605]))[0]
        pos, tri = ball((0, 0, 0), (0.021, 0.024, 0.017), 7, 10)
        m.add(pos + c + out * 0.004, tri, BLACK)
    return m


# --- the ball he rolls up into: six pieces like the sides of a dice, blown up to a ball. Origin in the
# middle of the piece, +z outwards ---

ROLL = 0.95  # metres: its radius
PIECE = 0.86  # how far out the origin of a piece is


def cap(q, lift=0.0):
    """From a square (-1 to 1) to the ball, evenly."""
    t = np.tan(np.asarray(q, float) * np.pi / 4)
    n = np.concatenate([t, np.ones((len(t), 1))], 1)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    return n * (ROLL + np.reshape(lift, (-1, 1))) - (0, 0, PIECE)


def rolled():
    m = Mesh(681)
    seeds = np.array([(0, 0)] + [(0.70 * np.cos(a), 0.70 * np.sin(a)) for a in (np.arange(6) + 0.5) / 6 * 2 * np.pi] + [(x, y) for x in (-0.92, 0.92) for y in (-0.92, 0.92)])
    for i, cell in enumerate(voronoi(seeds, [(-1, -1), (1, -1), (1, 1), (-1, 1)])):
        scute(m, cell, cap, 0.75, gap=0.030, step=0.13, rings=(3 if i == 0 else 2) if i < 7 else 1, high=0.030, rise=0.016, peak=0.045 if i < 7 else 0.02, tone=0.44, deep=0.030)
    return m


def rolled_seams():
    m = Mesh(682)
    t = np.linspace(-1, 1, 9)
    x, y = [q.ravel() for q in np.meshgrid(t, t, indexing='ij')]
    pos = cap(np.stack([x, y], 1), 0.002)
    i, j = [q.ravel() for q in np.meshgrid(np.arange(8), np.arange(8), indexing='ij')]
    k = i * 9 + j
    tri = np.concatenate([np.stack([k, k + 9, k + 10], 1), np.stack([k, k + 10, k + 1], 1)])
    m.add(pos, facing(pos, tri, np.array((0, 0, 1.0))), shade(CREAM, 0.50 + 0.25 * noise(pos, 5, 36)))
    return m


# --- the plates of the shell he comes out of: origin in the middle, +y outwards, +z up ---

def plate(seed, wide, high, top, glow):
    """A scute, bent round the body. `top`: how wide it is at its upper end."""
    def make():
        m = Mesh(seed)
        half = np.array([(-0.42, -0.50), (0.42, -0.50), (0.54, 0.0), (0.42 * top, 0.50), (-0.42 * top, 0.50), (-0.54, 0.0)]) * (wide, high)
        def bent(q, lift):
            q = np.asarray(q, float)
            return np.stack([q[:, 0], np.reshape(lift, -1) + 0 * q[:, 0] - q[:, 0] ** 2 / (2 * 0.95), q[:, 1]], 1)
        cell = lambda less: half * (1 - less / (0.5 * min(wide, high)))
        if glow:
            q = outline(half * 1.05, 0.2)
            pos = np.vstack([bent(q, -0.010), bent(np.zeros((1, 2)), -0.010)])
            n = len(q)
            fan = np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, n)], 1)
            fan = facing(pos, fan, np.array((0, 1.0, 0)))
            m.add(pos, fan, BLACK)
            m.add(pos - (0, 0.004, 0), fan[:, ::-1], BLACK)
            return m
        scute(m, cell, bent, 1.0, gap=0.02, step=0.12, rings=4, high=0.030, rise=0.016, peak=0.05, tone=0.45, deep=0.020)
        q = outline(half * 0.98, 0.2)
        n = len(q)
        pos = np.vstack([bent(q, -0.022), bent(np.zeros((1, 2)), -0.022)])
        fan = np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, n)], 1)
        m.add(pos, facing(pos, fan, np.array((0, -1.0, 0))), shade(DARK, 0.5))
        return m
    return make


# --- what his blows do to the ground ---

def slab(seed, wide, thick):
    """A piece of road, broken off all round. Origin in the middle of it, +z up."""
    def make():
        m = Mesh(seed)
        n = 9
        a = (np.arange(n) + m.rng.uniform(-0.3, 0.3, n)) / n * 2 * np.pi
        r = wide / 2 * m.rng.uniform(0.72, 1.08, n)
        rim = outline(np.stack([r * np.cos(a), r * np.sin(a) * 0.82], 1), 0.16)
        k = len(rim)
        rough = lambda s: m.rng.uniform(-s, s, (k, 2))
        rows = [np.column_stack([rim, np.full(k, thick / 2)]), np.column_stack([rim * 1.02 + rough(0.02), np.full(k, thick * 0.18)]),
                np.column_stack([rim * 0.93 + rough(0.03), np.full(k, -thick * 0.25)]), np.column_stack([rim * 0.70 + rough(0.04), np.full(k, -thick * 0.62)])]
        top = np.vstack([rows[0], rim_in(rim, 0.6, thick / 2 + 0.006), [(0, 0, thick / 2)]])
        tri = np.concatenate([ring_faces(k, 1), np.stack([k + np.arange(k), k + (np.arange(k) + 1) % k, np.full(k, 2 * k)], 1)])
        m.add(top, facing(top, tri, np.array((0, 0, 1.0))), shade(TAR, 0.32 + 0.10 * noise(top, 9, 37) + 0.08 * noise(top, 31, 38)))
        side = np.concatenate(rows)
        tri = ring_faces(k, 3)
        p = side[tri]
        if (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) * (1, 1, 0))).sum() < 0:
            tri = tri[:, ::-1]
        tone = np.concatenate([shade(TAR, np.full(k, 0.62)), shade(TAR, 0.75 + m.rng.uniform(-0.15, 0.15, k)), shade(DARK, 0.80 + m.rng.uniform(-0.2, 0.2, k)), shade(DARK, np.full(k, 0.45))])
        m.add(side, tri, tone)
        low = np.vstack([rows[3], [(0, 0, -thick * 0.75)]])
        m.add(low, facing(low, np.stack([np.arange(k), (np.arange(k) + 1) % k, np.full(k, k)], 1), np.array((0, 0, -1.0))), shade(DARK, 0.35))
        return m
    return make


def rim_in(rim, share, z):
    return np.column_stack([rim * share, np.full(len(rim), z)])


def stone(seed, size):
    """A lump of road that flies about."""
    def make():
        m = Mesh(seed)
        pos, tri = ball((0, 0, 0), size, 6, 7)
        pos = pos * (1 + 0.45 * noise(pos, 0.9 / size, seed))[:, None]
        for t in tri:  # hard edges
            p = pos[t]
            m.add(p, [(0, 1, 2)], shade(TAR if m.rng.random() < 0.6 else DARK, np.full(3, m.rng.uniform(0.35, 0.85))))
        return m
    return make


CRACK = 1.7  # metres: a crack is this long, along +y


def crack(seed):
    """Dark, on the ground: a low ridge, so that it is seen on rough ground."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        def strip(p, wide, high):
            along = np.gradient(p, axis=0)
            side = np.stack([along[:, 1], -along[:, 0], 0 * along[:, 0]], 1)
            side /= np.linalg.norm(side, axis=1, keepdims=True)
            n = len(p)
            pos = np.concatenate([p - side * wide[:, None] - (0, 0, 0.03), p + (0, 0, high), p + side * wide[:, None] - (0, 0, 0.03)])
            i = np.arange(n - 1)
            tri = np.concatenate([np.concatenate([np.stack([r * n + i, r * n + i + 1, r * n + i + n + 1], 1), np.stack([r * n + i, r * n + i + n + 1, r * n + i + n], 1)]) for r in (0, 1)])
            m.add(pos, facing(pos, tri, np.array((0, 0, 1.0))), shade(DARK, np.concatenate([np.full(n, 0.30), np.full(n, 0.02), np.full(n, 0.30)])))
        y = np.linspace(-CRACK / 2, CRACK / 2, 11)
        x = np.cumsum(rng.uniform(-0.09, 0.09, 11))
        line = np.stack([x - x.mean(), y, 0 * y], 1)
        strip(line, np.interp(np.arange(11), (0, 2, 10), (0.05, 0.10, 0.012)) * rng.uniform(0.7, 1.2, 11), 0.025)
        for k in range(4):
            at = line[2 + 2 * k]
            t = np.linspace(0, 1, 6)
            way = np.array(((1 if k % 2 else -1) * rng.uniform(0.25, 0.50), rng.uniform(0.15, 0.40), 0))
            strip(at + way * t[:, None] + np.stack([rng.uniform(-0.03, 0.03, 6), rng.uniform(-0.03, 0.03, 6), 0 * t], 1) * (t > 0)[:, None], np.linspace(0.045, 0.006, 6), 0.018)
        return m
    return make


# Name: the shape, and how many files it is cut into. scripts/lib/aliens/tokmar.luau knows these names.
PARTS = {
    'tk_eyes': (eyes, 1), 'tk_head': (head, 2), 'tk_shell': (shell, 6), 'tk_seams': (shell_seams, 1), 'tk_trunk': (trunk, 3), 'tk_hips': (hips, 2),
    'tk_upper': (upper, 2), 'tk_fore': (fore, 2), 'tk_fist_l': (fist(-1), 1), 'tk_fist_r': (fist(1), 1),
    'tk_thigh': (thigh, 1), 'tk_calf': (calf, 1), 'tk_foot': (foot, 1), 'tk_tail_a': (tail(0), 1), 'tk_tail_b': (tail(1), 1), 'tk_tail_c': (tail(2), 1),
    'tk_plate_a': (plate(691, 1.12, 0.94, 0.95, False), 1), 'tk_plate_b': (plate(692, 1.08, 0.90, 0.66, False), 1),
    'tk_rim_a': (plate(691, 1.12, 0.94, 0.95, True), 1), 'tk_rim_b': (plate(692, 1.08, 0.90, 0.66, True), 1),
    # The powers: scripts/lib/aliens/tokmar_powers.luau.
    'tk_ball': (rolled, 1), 'tk_ball_seams': (rolled_seams, 1),
    'tk_slab_a': (slab(701, 1.10, 0.17), 1), 'tk_slab_b': (slab(702, 0.88, 0.15), 1), 'tk_slab_c': (slab(703, 0.66, 0.13), 1),
    'tk_stone_a': (stone(711, 0.075), 1), 'tk_stone_b': (stone(712, 0.13), 1), 'tk_crack_a': (crack(721), 1), 'tk_crack_b': (crack(722), 1),
}

AMBER, GOLD = (1.0, 0.45, 0.10), (1.0, 0.72, 0.30)
GLOWS = {'tk_eyes': (330.0, GOLD), 'tk_rim_a': (340.0, AMBER), 'tk_rim_b': (340.0, AMBER)}
