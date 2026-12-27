"""TELVAR, who flows into machines, as triangle meshes. Metres, as large as he is: 2.0 m.

Hundreds of small squares of copper and strips of folded foil that hang together loosely, over a hull that glows
turquoise in the gaps. His head is a box with one square lid for a face: behind it is a tunnel of light. Broad
shoulders of stacked plates, a narrow waist, heavy forearms, two tails of foil behind him, and bits that hover beside him.

Axes: head, chest and hips have +x right, +y ahead, +z up; limbs go along +y from their upper joint, arms with +x
ahead, legs with +z ahead. A bit that hovers and a sheet lie in x and z and look along +y. The lid hangs down from
its hinge along -z. scripts/lib/aliens/telvar.luau puts all of it together.
"""
import numpy as np

import shapes
from shapes import Mesh, ball, curve, noise, shade, smooth, tube
from sisvel import grid_faces
from tiles import Hull, facing, under

COPPER, BRIGHT, FOIL, GREEN, HOLLOW, STEEL, LAST, BLACK = range(0, 128, 16)

THIGH, CALF, UPPER, FORE = 0.48, 0.47, 0.32, 0.30  # as in scripts/lib/aliens/telvar.luau


def palette():
    return shapes.palette(((62, 24, 10), (216, 122, 66)), ((140, 66, 30), (255, 200, 156)), ((146, 102, 78), (255, 236, 212)), ((26, 62, 58), (112, 176, 162)), ((12, 6, 4), (74, 38, 24)),
                          ((44, 48, 54), (196, 204, 212)), ((40, 20, 12), (120, 70, 44)), ((0, 0, 0), (0, 0, 0)))


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


# --- what everything is made of ---

def square(m, c, out, up, s, ramp=COPPER, tone=0.55, thick=0.006, long=1.0, fold=0.0, back=False, bevel=0.13):
    """One square of metal: its middle, the way it looks, a way along its side, half its side. `fold`: two of its corners
    stand up by this share of its side, bent along the line between the others. `back`: it is seen from behind as well."""
    n = unit(out)
    y = unit(np.asarray(up, float) - n * np.dot(up, n))
    x = np.cross(y, n)
    q = np.array([(-1, -1), (1, -1), (1, 1), (-1, 1)], float)
    flat = lambda k, high: c + x * (q[:, :1] * s * k) + y * (q[:, 1:] * s * k * long) + n * (high + s * fold * np.array((0, 1, 0, 1))[:, None])
    low, top = flat(1.0, 0.0), flat(1 - bevel, thick)
    if fold:
        for t in ((0, 1, 2), (0, 2, 3)):
            p = top[list(t)]
            k = unit(np.cross(p[1] - p[0], p[2] - p[0]))
            m.add(p, [(0, 1, 2)], shade(ramp, tone + 0.30 * k[2] - 0.12 * (t[1] == 2)), np.tile(k, (3, 1)))
    else:
        m.add(top, [(0, 1, 2), (0, 2, 3)], shade(ramp, tone + np.array((-0.10, -0.03, 0.10, 0.04))), np.tile(n, (4, 1)))
    # The rim catches the light.
    side = unit(low - c - n * 0.0)
    pos = np.concatenate([low, top])
    nor = np.concatenate([unit(side + n * 0.25), unit(side * 0.6 + n)])
    tri = np.concatenate([[(k, (k + 1) % 4, 4 + (k + 1) % 4), (k, 4 + (k + 1) % 4, 4 + k)] for k in range(4)])
    m.add(pos, tri, np.concatenate([shade(HOLLOW, np.full(4, 0.7)), shade(BRIGHT if ramp in (COPPER, LAST) else ramp, np.full(4, min(1, tone + 0.28)))]), nor)
    if back:
        m.add(low, [(0, 2, 1), (0, 3, 2)], shade(LAST, 0.35), np.tile(-n, (4, 1)))


def kind(rng):
    """Most are copper, some are foil, a few have gone green."""
    k = rng.random()
    return (COPPER, rng.uniform(0.38, 0.78)) if k < 0.80 else (FOIL, rng.uniform(0.45, 0.80)) if k < 0.95 else (GREEN, rng.uniform(0.35, 0.65))


def cover(m, hull, size, rows, lift=0.010, loose=0.10, bare=0.05, only=None, span=(0.03, 0.97), wide=1.0):
    """Squares in courses round a hull, like shingles that somebody has shaken. `size`: half a side; `bare`: so many are
    missing; `only(angle, u)`: where; `wide`: how close they lie in a course."""
    rng = m.rng
    for r in range(rows):
        u = np.interp((r + 0.5) / rows, (0, 1), span)
        a = np.linspace(0, 2 * np.pi, 181)
        ring = hull.at(a, np.full(181, u))
        far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(ring, axis=0), axis=1))])
        n = max(4, int(round(far[-1] / (2 * size * wide))))
        for k in range(n):
            b = np.interp((k + (r % 2) * 0.5 + rng.normal(0, 0.05)) / n % 1 * far[-1], far, a)
            v = np.clip(u + rng.normal(0, 0.05) / rows, 0, 1)
            if rng.random() < bare or only is not None and not only((b + np.pi) % (2 * np.pi) - np.pi, v):
                continue
            c, o = hull.at(b, v), hull.out(b, v)
            up = hull.at(b, min(1, v + 0.02)) - hull.at(b, max(0, v - 0.02))
            ramp, tone = kind(rng)
            up = unit(up) + np.cross(o, unit(up)) * rng.normal(0, loose)
            square(m, c + o * (lift * rng.uniform(0.2, 1.3)), o + rng.normal(0, loose, 3), up, size * rng.uniform(0.86, 1.10), ramp, tone, fold=rng.uniform(0.25, 0.45) if ramp == FOIL else 0.0)


def strip(m, line, out, wide, folds, deep, tone=0.6, ramp=FOIL):
    """Foil folded to and fro along a line; `out`: which way it stands off (one for all, or one for each fold)."""
    c = curve(line, folds + 1)
    w = np.broadcast_to(np.asarray(wide, float), folds + 1) if np.ndim(wide) == 0 else np.interp(np.linspace(0, 1, folds + 1), np.linspace(0, 1, len(wide)), wide)
    way = unit(np.gradient(c, axis=0))
    o = np.broadcast_to(np.asarray(out, float), c.shape)
    o = unit(o - way * (o * way).sum(1, keepdims=True))
    s = np.cross(way, o)
    c = c + o * (deep * np.where(np.arange(folds + 1) % 2, 1, -1))[:, None]
    for k in range(folds):
        p = np.array([c[k] - s[k] * w[k], c[k] + s[k] * w[k], c[k + 1] + s[k + 1] * w[k + 1], c[k + 1] - s[k + 1] * w[k + 1]])
        n = unit(np.cross(p[1] - p[0], p[2] - p[0]))
        light = tone + (0.22 if k % 2 else -0.16)
        for side in (1, -1):
            q = p + n * 0.0008 * side
            t = [(0, 1, 2), (0, 2, 3)] if side == 1 else [(0, 2, 1), (0, 3, 2)]
            m.add(q, t, shade(ramp, light + 0.08 * side + np.array((-0.06, 0.02, 0.06, -0.02))), np.tile(n * side, (4, 1)))


def hoop(m, hull, turns, start, folds, wide=0.016, deep=0.007, off=0.020, span=(0.1, 0.9)):
    """A folded strip wound round a hull."""
    u = np.linspace(span[0], span[1], folds + 1)
    a = start + np.linspace(0, turns * 2 * np.pi, folds + 1)
    o = hull.out(a, u)
    strip(m, hull.at(a, u) + o * off, o, wide, folds, deep, m.rng.uniform(0.5, 0.7))


def bar(m, a, b, wide, high, up, ramp, tone):
    """A straight bar with four sides."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    y = unit(b - a)
    z = unit(np.asarray(up, float) - y * np.dot(up, y))
    x = np.cross(y, z)
    for o, s, d, e in ((z, x, high, wide), (-z, x, high, wide), (x, z, wide, high), (-x, z, wide, high)):
        p = np.array([a + o * d - s * e, a + o * d + s * e, b + o * d + s * e, b + o * d - s * e])
        m.add(p, facing(p, np.array([(0, 1, 2), (0, 2, 3)]), o), shade(ramp, tone + 0.14 * o[2] + 0.05 * o[1]), np.tile(o, (4, 1)))
    for c, o in ((a, -y), (b, y)):
        p = np.array([c - x * wide - z * high, c + x * wide - z * high, c + x * wide + z * high, c - x * wide + z * high])
        m.add(p, facing(p, np.array([(0, 1, 2), (0, 2, 3)]), o), shade(ramp, tone - 0.1), np.tile(o, (4, 1)))


# --- the head: origin at the bottom of the skull ---

HEAD = Hull([(-0.050, 0.040, 0.045, -0.004), (-0.020, 0.074, 0.082, 0.000), (0.040, 0.094, 0.104, 0.004), (0.120, 0.099, 0.108, 0.004), (0.200, 0.096, 0.104, 0.000), (0.240, 0.080, 0.086, -0.004), (0.256, 0.050, 0.054, -0.006)], 'z', 0.42)
FACE, HOLE = 0.112, 0.068  # how high the middle of the face is; half of its opening
HINGE = (0.0, 0.134, FACE + 0.076)  # as in scripts/lib/aliens/telvar.luau


def head():
    m = Mesh(7001)
    front = lambda a, u: abs(np.sin(a)) < 0.52 and np.cos(a) > 0 and 0.26 < u < 0.82
    under(m, HEAD, 9, 18, shade(HOLLOW, 0.35), 0.004, only=lambda a, u: not front(a, u))
    cover(m, HEAD, 0.0235, 7, 0.008, 0.09, 0.05, only=lambda a, u: not front(a, u))
    # The tunnel behind the lid, and the frame round it.
    for k, (y, half) in enumerate(((0.128, HOLE), (0.092, HOLE * 0.98))):
        if k == 0:
            for a, b in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
                p, q = np.array((a[0] * (half + 0.010), y - 0.012, FACE + a[1] * (half + 0.010))), np.array((b[0] * (half + 0.010), y - 0.012, FACE + b[1] * (half + 0.010)))
                bar(m, p, q, 0.011, 0.020, (0, 1, 0), COPPER, 0.62)
    p = np.array([(-HOLE, 0.082, FACE - HOLE), (HOLE, 0.082, FACE - HOLE), (HOLE, 0.082, FACE + HOLE), (-HOLE, 0.082, FACE + HOLE)])
    m.add(p, facing(p, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 1.0, 0))), shade(HOLLOW, 0.1))
    # Hinges, a jaw of three small squares, foil that stands up behind like a crest.
    for s in (-1, 1):
        bar(m, (s * 0.030, 0.134, FACE + 0.086), (s * 0.058, 0.134, FACE + 0.086), 0.008, 0.008, (0, 1, 0), BRIGHT, 0.6)
    for k, x in enumerate((-0.038, 0.0, 0.038)):
        square(m, np.array((x, 0.092, -0.006 - 0.004 * (k == 1))), (x * 3, 1, -0.35), (0, 0, 1), 0.018, COPPER, 0.5 + 0.1 * (k == 1))
    for x, long, lean in ((-0.045, 0.17, -0.25), (0.0, 0.23, 0.0), (0.045, 0.18, 0.25)):
        strip(m, [(x, -0.050, 0.225), (x + lean * 0.05, -0.085, 0.225 + long * 0.42), (x + lean * 0.16, -0.150, 0.225 + long * 0.72), (x + lean * 0.30, -0.245, 0.225 + long * 0.80)], (0, -0.4, 1), (0.026, 0.024, 0.018, 0.006), 13, 0.009, 0.62)
    return m


def lid():
    """His face: hangs from its hinge, along -z; a square within a square, and a small opening in the middle."""
    m = Mesh(7002)
    half, hole = 0.070, 0.017
    c = -0.076
    for a, b, wide in (((-1, 1), (1, 1), 0), ((-1, -1), (1, -1), 0), ((-1, 0), (-1, 0), 1), ((1, 0), (1, 0), 1)):
        # Four boards round the opening.
        w = (half - hole) / 2
        if wide:
            p, q = np.array((a[0] * (hole + w), 0, c - hole)), np.array((a[0] * (hole + w), 0, c + hole))
            bar(m, p, q, w, 0.006, (0, 1, 0), COPPER, 0.60)
        else:
            p, q = np.array((-half, 0, c + a[1] * (hole + w))), np.array((half, 0, c + a[1] * (hole + w)))
            bar(m, p, q, w, 0.006, (0, 1, 0), COPPER, 0.64 if a[1] > 0 else 0.54)
    for r, wide, y, ramp, tone in ((half - 0.005, 0.0050, 0.008, BRIGHT, 0.70), (0.044, 0.0035, 0.008, BRIGHT, 0.45), (hole + 0.004, 0.0045, 0.009, FOIL, 0.80)):
        for a, b in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            bar(m, (a[0] * r, y, c + a[1] * r), (b[0] * r, y, c + b[1] * r), wide, 0.0035, (0, 1, 0), ramp, tone)
    for sx in (-1, 1):
        for sz in (-1, 1):
            square(m, np.array((sx * 0.055, 0.007, c + sz * 0.055)), (0, 1, 0), (sx, 0, sz), 0.0065, FOIL, 0.7, 0.003)
    return m


def lamp():
    """The light behind it: squares, each further in than the one before."""
    m = Mesh(7003)
    for half, wide, y in ((HOLE - 0.004, 0.0032, 0.114), (0.046, 0.0050, 0.104), (0.030, 0.0050, 0.096)):
        for a, b in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            bar(m, (a[0] * half, y, FACE + a[1] * half), (b[0] * half, y, FACE + b[1] * half), wide, 0.003, (0, 1, 0), BLACK, 0)
    p = np.array([(-1, 0, -1), (1, 0, -1), (1, 0, 1), (-1, 0, 1)]) * 0.0155 + (0, 0.090, FACE)
    m.add(p, facing(p, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 1.0, 0))), BLACK)
    return m


# --- the body ---

CHEST = Hull([(0.050, 0.050, 0.055, -0.010), (0.010, 0.105, 0.085, -0.008), (-0.050, 0.178, 0.112, 0.000), (-0.130, 0.198, 0.134, 0.008), (-0.220, 0.178, 0.128, 0.008), (-0.300, 0.132, 0.106, 0.002), (-0.350, 0.100, 0.084, -0.002)], 'z', 0.72)
WAIST = Hull([(-0.330, 0.092, 0.078, -0.002), (-0.400, 0.074, 0.066, -0.006), (-0.470, 0.080, 0.070, -0.006), (-0.530, 0.098, 0.082, -0.004)], 'z', 0.8)
HIPS = Hull([(0.080, 0.100, 0.084, 0.000), (0.030, 0.142, 0.108, 0.000), (-0.040, 0.152, 0.116, -0.004), (-0.105, 0.118, 0.098, -0.006), (-0.165, 0.050, 0.054, -0.006)], 'z', 0.75)


def chest():
    m = Mesh(7011)
    cover(m, CHEST, 0.0300, 8, 0.012, 0.09, 0.07)
    # A collar of larger squares, and a square of them on the breast that is set like a door.
    for k in range(9):
        a = -1.9 + 3.8 * k / 8 + np.pi * 0
        c = CHEST.at(a, 0.10)
        square(m, c + np.array((0, 0, 0.026)), CHEST.out(a, 0.10) + (0, 0, 0.35), (0, 0, 1), 0.031, COPPER, m.rng.uniform(0.5, 0.8), 0.008)
    for x in (-1, 1):
        for z in (-1, 1):
            c = np.array((x * 0.037, 0, -0.145 + z * 0.037))
            square(m, c + (0, 0.158, 0), (x * 0.10, 1, z * 0.06), (0, 0, 1), 0.034, COPPER if x * z > 0 else BRIGHT, 0.62 if x * z > 0 else 0.42, 0.010)
    return m


def core():
    """What glows in the gaps of his chest and his waist."""
    m = Mesh(7012)
    under(m, CHEST, 12, 30, BLACK, 0.004)
    under(m, WAIST, 6, 20, BLACK, 0.004)
    return m


def waist():
    m = Mesh(7013)
    cover(m, WAIST, 0.0235, 5, 0.008, 0.10, 0.10)
    hoop(m, WAIST, 1.6, 0.4, 34, 0.019, 0.009, 0.024, (0.12, 0.88))
    hoop(m, WAIST, -1.3, 2.2, 28, 0.013, 0.007, 0.030, (0.85, 0.15))
    return m


def hips():
    m = Mesh(7014)
    under(m, HIPS, 9, 24, shade(HOLLOW, 0.4), 0.004)
    cover(m, HIPS, 0.0280, 6, 0.011, 0.09, 0.05)
    for s in (-1, 1):  # flaps over the thighs
        for k in range(3):
            square(m, np.array((s * (0.142 + 0.010 * k), 0.010 - 0.004 * k, -0.035 - 0.052 * k)), (s, 0.1, 0.18 - 0.05 * k), (0, 0, 1), 0.044 - 0.004 * k, COPPER if k != 1 else FOIL, 0.60, 0.008, back=True)
    return m


def pauldron():
    """Plates stacked over a shoulder, the right one: +x is out."""
    m = Mesh(7015)
    H = Hull([(-0.10, 0.030, 0.050, 0), (-0.03, 0.074, 0.088, 0), (0.04, 0.066, 0.082, 0), (0.085, 0.022, 0.030, 0)], 'z', 0.7)
    under(m, H, 6, 14, shade(HOLLOW, 0.4), 0.008)
    cover(m, H, 0.0225, 4, 0.004, 0.10, 0.02, span=(0.10, 0.86))
    for k, (x, z, lean, half, ramp, tone) in enumerate(((-0.030, 0.092, 0.25, 0.070, COPPER, 0.66), (0.030, 0.078, 0.62, 0.074, COPPER, 0.56), (0.074, 0.044, 1.05, 0.072, FOIL, 0.62), (0.096, -0.004, 1.38, 0.066, COPPER, 0.60), (0.100, -0.058, 1.60, 0.054, COPPER, 0.50))):
        for y in (-1, 1):
            t = m.rng.normal(0, 0.05, 2)
            square(m, np.array((x, y * half * 0.92, z)) + (0, 0, 0.004 * (y > 0)), (np.sin(lean + t[0]), y * 0.22 + t[1], np.cos(lean + t[0])), (0, 1, 0.02), half * 0.95, ramp if y > 0 or ramp == COPPER else COPPER, tone + 0.08 * y, 0.010, 0.98, back=True)
    # Two that stand up, folded.
    for y, x in ((-0.045, -0.010), (0.045, 0.004)):
        strip(m, [(x, y, 0.085), (x + 0.022, y * 1.15, 0.135), (x + 0.060, y * 1.3, 0.180)], (1, 0, 0.5), (0.030, 0.026, 0.012), 7, 0.007, 0.62)
    return m


def limb(seed, hull, half, rows, bare=0.05, wound=(), more=None):
    def make():
        m = Mesh(seed)
        under(m, hull, 9, 16, shade(HOLLOW, 0.4), 0.003)
        cover(m, hull, half, rows, 0.008, 0.10, bare)
        for w in wound:
            hoop(m, hull, *w)
        if more:
            more(m)
        return m
    return make


ARM = Hull([(-0.035, 0.034, 0.038, 0), (0.030, 0.056, 0.060, 0), (0.130, 0.052, 0.056, 0), (0.250, 0.043, 0.047, 0), (0.340, 0.034, 0.036, 0)], 'y', 0.75)
FOREARM = Hull([(-0.035, 0.036, 0.038, 0), (0.040, 0.058, 0.062, 0), (0.130, 0.069, 0.074, 0), (0.230, 0.058, 0.062, 0), (0.312, 0.038, 0.040, 0)], 'y', 0.62)
LEG = Hull([(-0.050, 0.060, 0.066, 0), (0.050, 0.086, 0.094, 0), (0.200, 0.078, 0.084, 0), (0.380, 0.058, 0.064, 0), (0.500, 0.046, 0.050, 0)], 'y', 0.70)
SHIN = Hull([(-0.040, 0.046, 0.052, 0), (0.060, 0.062, 0.070, -0.008), (0.180, 0.058, 0.066, -0.008), (0.340, 0.044, 0.050, 0), (0.480, 0.040, 0.044, 0)], 'y', 0.62)


def fins(m):
    """A comb of squares that stand on the forearm, thumb side."""
    for k in range(6):
        y = 0.055 + 0.040 * k
        s = 0.030 + 0.006 * np.sin(k / 5 * np.pi)
        square(m, np.array((0.066 + 0.6 * s, y, 0)), (0.10, 1, 0.12 * (-1) ** k), (1, 0, 0), s, COPPER if k % 3 else FOIL, 0.60, 0.005, back=True)


def knee(m):
    for k, (y, half) in enumerate(((0.000, 0.046), (0.060, 0.040), (0.115, 0.034))):
        square(m, np.array((0, y, 0.074 - 0.006 * k)), (0, 0.32 - 0.12 * k, 1), (0, 1, 0), half, COPPER if k != 1 else BRIGHT, 0.64 if k != 1 else 0.40, 0.010, back=True)


def hand(left):
    """A block and four fingers of cubes, a thumb: +y along them, the thumb at +x; the right palm looks along +z, the left one along -z."""
    def make():
        m = Mesh(7031)
        H = Hull([(-0.030, 0.024, 0.022, 0), (0.010, 0.036, 0.026, 0), (0.060, 0.044, 0.026, 0), (0.100, 0.040, 0.022, 0)], 'y', 0.45)
        under(m, H, 6, 14, shade(HOLLOW, 0.4), 0.002)
        cover(m, H, 0.0145, 4, 0.004, 0.07, 0.03)
        square(m, np.array((0, 0.045, 0.030)), (0, 0, 1), (0, 1, 0), 0.030, COPPER, 0.62, 0.006)
        for q, x in enumerate((-0.032, -0.0107, 0.0107, 0.032)):
            at, bend = np.array((x, 0.098, 0.002)), 0.10
            for k, long in enumerate((0.034, 0.028, 0.022)):
                way = np.array((x * 0.6, np.cos(bend), -np.sin(bend)))
                end = at + unit(way) * long * (1.0, 1.10, 1.06, 0.88)[q]
                w = 0.0092 - 0.0011 * k
                bar(m, at + unit(way) * 0.003, end, w, w, (0, 0.1, 1), COPPER if (k + q) % 3 else BRIGHT, 0.60 if (k + q) % 3 else 0.42)
                at, bend = end, bend + 0.30
        at = np.array((0.040, 0.030, -0.004))
        for k, (way, long) in enumerate((((0.75, 0.62, -0.25), 0.036), ((0.45, 0.86, -0.30), 0.030), ((0.15, 0.92, -0.35), 0.024))):
            end = at + unit(way) * long
            bar(m, at, end, 0.0105 - 0.001 * k, 0.0105 - 0.001 * k, (0, 0, 1), COPPER, 0.55 + 0.06 * k)
            at = end
        if not left:
            m.pos, m.nor, m.tri = [p * (1, 1, -1) for p in m.pos], [p * (1, 1, -1) for p in m.nor], [t[:, ::-1] for t in m.tri]
        return m
    return make


def foot():
    """From the ankle: a wedge of stacked squares. +y along the sole, +z up."""
    m = Mesh(7041)
    bar(m, (0, -0.075, -0.074), (0, 0.175, -0.082), 0.046, 0.013, (0, 0, 1), LAST, 0.45)
    H = Hull([(-0.080, 0.036, 0.022, -0.050), (-0.030, 0.046, 0.044, -0.030), (0.050, 0.048, 0.034, -0.044), (0.130, 0.046, 0.018, -0.062), (0.180, 0.038, 0.008, -0.074)], 'y', 0.55)
    under(m, H, 8, 14, shade(HOLLOW, 0.4), 0.003)
    cover(m, H, 0.0215, 6, 0.006, 0.08, 0.02, only=lambda a, u: np.cos(a) > -0.6)
    for k in range(4):
        square(m, np.array((0, 0.018 + 0.043 * k, 0.012 - 0.021 * k)), (0, 0.34, 1), (0, 1, 0), 0.036 - 0.002 * k, COPPER if k % 2 else BRIGHT, 0.62 if k % 2 else 0.42, 0.007, back=True)
    return m


def ribbon(long, wide, folds, seed):
    """One piece of a tail of foil, along +y."""
    def make():
        m = Mesh(seed)
        strip(m, [(0, -0.01, 0), (0, long * 0.5, 0.004), (0, long + 0.015, 0)], (0, 0, 1), wide, folds, 0.010, 0.62)
        for y in (0.25, 0.75):
            square(m, np.array((0, long * y, 0.013)), (0, 0, 1), (0.3, 1, 0), wide[0] * 0.55, COPPER, 0.6, 0.004, back=True)
        return m
    return make


def flake(seed, n, spread, half):
    """A few squares that hang together and hover."""
    def make():
        m = Mesh(seed)
        rng = m.rng
        for k in range(n):
            a = k * 2.4 + rng.uniform(-0.3, 0.3)
            r = spread * np.sqrt((k + 0.3) / n)
            ramp, tone = kind(rng) if k else (COPPER, 0.62)
            square(m, np.array((r * np.cos(a), 0.007 * (k % 3), r * np.sin(a))), np.array((0, 1, 0)) + rng.normal(0, 0.16, 3), (rng.normal(0, 0.12), 0, 1), half * rng.uniform(0.75, 1.1), ramp, tone, 0.007, back=True, fold=0.3 if ramp == FOIL else 0.0)
        return m
    return make


# --- his powers ---

def sheet(seed, nx, nz, half, glow=False, bend=0.0):
    """Squares in rows on a backing, for a vehicle: lies in x and z, looks along +y."""
    def make():
        m = Mesh(seed)
        rng = m.rng
        face = lambda x, z: -bend * (x ** 2 + z ** 2)
        wide, high = nx * half * 1.92, nz * half * 1.92
        p = np.array([(-wide / 2, 0, -high / 2), (wide / 2, 0, -high / 2), (wide / 2, 0, high / 2), (-wide / 2, 0, high / 2)]) * (0.94, 1, 0.94)
        p[:, 1] = face(p[:, 0], p[:, 2])
        t = facing(p, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 1.0, 0)))
        m.add(p, t, shade(HOLLOW, 0.5))
        m.add(p - (0, 0.003, 0), t[:, ::-1], shade(HOLLOW, 0.3))
        for i in range(nx):
            for k in range(nz):
                if rng.random() < 0.06:
                    continue
                x, z = (i - (nx - 1) / 2) * half * 1.92 + rng.normal(0, 0.06) * half, (k - (nz - 1) / 2) * half * 1.92 + rng.normal(0, 0.06) * half
                ramp, tone = kind(rng)
                square(m, np.array((x, face(x, z) + rng.uniform(0.004, 0.022), z)), np.array((2 * bend * x, 1, 2 * bend * z)) + rng.normal(0, 0.09, 3), (rng.normal(0, 0.10), 0, 1), half * rng.uniform(0.86, 1.04), ramp, tone, 0.009, back=True, fold=0.25 if ramp == FOIL else 0.0)
        return m
    return make


def seam():
    """A line of light between two sheets, along x."""
    m = Mesh(7055)
    bar(m, (-0.42, 0, 0), (0.42, 0, 0), 0.010, 0.006, (0, 1, 0), BLACK, 0)
    for x in (-0.28, 0.0, 0.28):
        bar(m, (x, 0, -0.05), (x, 0, 0.05), 0.008, 0.006, (0, 1, 0), BLACK, 0)
    return m


def grille(glow):
    """His face on the front of a vehicle: a frame, and the tunnel of light in it. Lies in x and z, looks along +y."""
    def make():
        m = Mesh(7056)
        sides = (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1)))
        if glow:
            for half, wide, y in ((0.158, 0.008, 0.012), (0.110, 0.012, 0.004), (0.068, 0.012, -0.004)):
                for a, b in sides:
                    bar(m, (a[0] * half, y, a[1] * half), (b[0] * half, y, b[1] * half), wide, 0.005, (0, 1, 0), BLACK, 0)
            p = np.array([(-1, 0, -1), (1, 0, -1), (1, 0, 1), (-1, 0, 1)]) * 0.036 + (0, 0.0, 0)
            m.add(p, facing(p, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 1.0, 0))), BLACK)
            return m
        p = np.array([(-1, 0, -1), (1, 0, -1), (1, 0, 1), (-1, 0, 1)]) * 0.17 + (0, -0.016, 0)
        m.add(p, facing(p, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 1.0, 0))), shade(HOLLOW, 0.1))
        m.add(p - (0, 0.004, 0), facing(p, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, -1.0, 0))), shade(HOLLOW, 0.2))
        for a, b in sides:
            bar(m, (a[0] * 0.182, 0.012, a[1] * 0.182), (b[0] * 0.182, 0.012, b[1] * 0.182), 0.020, 0.032, (0, 1, 0), COPPER, 0.62)
        for k in range(20):
            a = k * np.pi / 10
            c = np.array((np.cos(a), 0, np.sin(a)))
            c = c / max(abs(c[0]), abs(c[2])) * 0.235
            square(m, c + (0, 0.006 + 0.010 * (k % 2), 0), (c[0] * 1.2, 1, c[2] * 1.2), (0, 0, 1), 0.040, *kind(m.rng), 0.009, back=True)
        return m
    return make


def link(long, half, seed, last=False):
    """One piece of the whip, along +y: squares threaded on folded foil."""
    def make():
        m = Mesh(seed)
        strip(m, [(0, -0.012, 0), (0, long / 2, 0), (0, long + 0.012, 0)], (0, 0, 1), (half * 0.62, half * (0.15 if last else 0.58)), 12, 0.008, 0.60)
        n = 4
        for k in range(n):
            y, s = long * (k + 0.5) / n, half * (1 - 0.16 * k if last else 1)
            for z in (1, -1):
                square(m, np.array((0, y, 0.010 * z)), (0.10 * z, -0.28, z), (0, 1, 0), s, COPPER if (k + (z > 0)) % 3 else BRIGHT, 0.62 if (k + (z > 0)) % 3 else 0.45, 0.005)
        if last:  # it ends in an edge
            p = np.array([(-half, long * 0.80, 0), (half, long * 0.80, 0), (0, long + 0.085, 0), (0, long * 0.88, 0.014), (0, long * 0.88, -0.014)])
            for t in ((0, 1, 3), (1, 2, 3), (2, 0, 3), (1, 0, 4), (2, 1, 4), (0, 2, 4)):
                q = p[list(t)]
                n_ = unit(np.cross(q[1] - q[0], q[2] - q[0]))
                n_ = n_ if n_[2] * (1 if 3 in t else -1) > 0 else -n_
                m.add(q, facing(q, np.array([(0, 1, 2)]), n_), shade(BRIGHT, 0.75), np.tile(n_, (3, 1)))
        return m
    return make


def beam(long, frames):
    """Light with four sides, and squares round it; along +y, its middle at the origin."""
    def make():
        m = Mesh(7061)
        bar(m, (0, -long / 2, 0), (0, long / 2, 0), 0.022, 0.022, (0, 0, 1), BLACK, 0)
        for k in range(frames):
            y = -long / 2 + long * (k + 0.5) / frames
            half = 0.085 if k % 2 else 0.060
            c, s = np.cos(k * 0.5), np.sin(k * 0.5)
            q = [(c * a - s * b, s * a + c * b) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for i in range(4):
                a, b = q[i], q[(i + 1) % 4]
                bar(m, (a[0] * half, y, a[1] * half), (b[0] * half, y, b[1] * half), 0.0065, 0.0065, (0, 1, 0), BLACK, 0)
        return m
    return make


def scrap_a():
    """A dented panel with ribs. A piece of scrap lies in x and z and looks along +y."""
    m = Mesh(7071)
    n, k = 9, 8
    s, t = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, k), indexing='ij')
    p = np.stack([s * 0.24, 0.018 * np.cos(s * 9) + 0.02 * noise(np.stack([s.ravel(), t.ravel(), 0 * s.ravel()], 1), 0.7, 3).reshape(s.shape), t * 0.19 * (1 - 0.12 * s)], -1).reshape(-1, 3)
    tri = facing(p, grid_faces(n, k), np.array((0, 1.0, 0)))
    nor = smooth(p, tri)
    rust = np.clip(0.5 + 0.8 * noise(p, 3, 4), 0, 1)
    colour = np.where(rust > 0.72, shade(LAST, 0.7), shade(STEEL, 0.48 + 0.16 * noise(p, 6, 5)))
    m.add(p + nor * 0.004, tri, colour, nor)
    m.add(p - nor * 0.004, tri[:, ::-1], shade(STEEL, 0.25), -nor)
    for x, z in ((-0.2, -0.15), (-0.2, 0.15), (0.2, -0.13), (0.2, 0.13)):
        b, f = ball((x, 0.028, z), (0.014, 0.008, 0.014), 5, 8)
        m.add(b, f, shade(STEEL, 0.8))
    return m


def scrap_b():
    """A hub cap."""
    m = Mesh(7072)
    k = 26
    a = np.arange(k + 1) / k * 2 * np.pi
    rows = ((0.012, 0.040, 0.8), (0.050, 0.034, 0.65), (0.070, 0.016, 0.42), (0.150, 0.010, 0.55), (0.170, 0.026, 0.85), (0.198, 0.018, 0.7), (0.204, -0.004, 0.4))
    r = np.array([v[0] for v in rows])[:, None] * np.ones(k + 1)
    y = np.array([v[1] for v in rows])[:, None] - 0.010 * (np.abs(r - 0.11) < 0.05) * (np.cos(a * 6) > 0.2)
    p = np.stack([r * np.cos(a), y, r * np.sin(a)], -1).reshape(-1, 3)
    tri = facing(p, grid_faces(len(rows), k + 1), np.array((0, 1.0, 0)))
    nor = smooth(p, tri)
    m.add(p, tri, shade(STEEL, np.repeat([v[2] for v in rows], k + 1) - 0.25 * ((np.abs(r - 0.11) < 0.05) & (np.cos(a * 6) > 0.2)).ravel()), nor)
    m.add(p - (0, 0.006, 0), tri[:, ::-1], shade(STEEL, 0.25), -nor)
    c = np.array([(0, 0.041, 0)] + [(0.012 * np.cos(v), 0.040, 0.012 * np.sin(v)) for v in a])
    m.add(c, facing(c, np.array([(0, i, i + 1) for i in range(1, k + 1)]), np.array((0, 1.0, 0))), shade(STEEL, 0.9))
    return m


def scrap_c():
    """A bent pipe with a flange, and a strip of copper on it."""
    m = Mesh(7073)
    line = curve([(-0.27, 0, 0.02), (-0.10, 0.015, 0.0), (0.08, 0.0, -0.015), (0.22, -0.01, 0.05), (0.27, -0.01, 0.13)], 15)
    p, f = tube(line, np.full(15, 0.032), np.full(15, 0.032), 12, up=(0, 1, 0.01))
    m.add(p, f, shade(STEEL, 0.45 + 0.2 * noise(p, 5, 6)))
    for i, x in ((0, 0.050), (1, 0.046), (10, 0.041)):
        q, f = tube(np.array([line[i] - unit(line[i + 1] - line[i]) * 0.010, line[i] + unit(line[i + 1] - line[i]) * 0.012]), np.full(2, x), np.full(2, x), 14, up=(0, 1, 0.01))
        m.add(q, f, shade(LAST if i > 1 else STEEL, 0.7))
    return m


def chip(half, ramp, tone, fold):
    def make():
        m = Mesh(7081)
        square(m, np.zeros(3), (0, 0, 1), (0, 1, 0), half, ramp, tone, 0.006, back=True, fold=fold)
        return m
    return make


def glint():
    m = Mesh(7083)
    bar(m, (0, 0, -0.10), (0, 0, 0.10), 0.010, 0.010, (0, 1, 0), BLACK, 0)
    return m


# --- the shell ---

def plate(seed, wide, high, half, glow):
    """A bent sheet of squares; what glows behind it is its edge."""
    def make():
        m = Mesh(seed)
        rng = m.rng
        face = lambda x: -x ** 2 / (2 * 0.56)
        n, k = 19, 15
        s, t = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, k), indexing='ij')
        # Its edge goes in steps, as the squares do.
        x, z = t * wide / 2, -s * high / 2
        p = np.stack([x, face(x) - 0.004, z], -1).reshape(-1, 3)
        tri = facing(p, grid_faces(n, k), np.array((0, 1.0, 0)))
        if glow:
            edge = ((np.abs(t) > 0.70) | (np.abs(s) > 0.76)).ravel()
            tri = tri[edge[tri].all(1)]
            used, tri = np.unique(tri, return_inverse=True)
            grown = p[used] * (1.09, 1, 1.07) - (0, 0.014, 0)
            m.add(grown, tri.reshape(-1, 3), BLACK)
            m.add(grown - (0, 0.004, 0), tri.reshape(-1, 3)[:, ::-1], BLACK)
            return m
        nor = smooth(p, tri)
        m.add(p, tri, shade(HOLLOW, 0.4), nor)
        m.add(p - nor * 0.004, tri[:, ::-1], shade(HOLLOW, 0.25), -nor)
        nx, nz = int(round(wide / (1.95 * half))), int(round(high / (1.95 * half)))
        for i in range(nx):
            for j in range(nz):
                x, z = (i - (nx - 1) / 2) * wide / nx + rng.normal(0, 0.05) * half, (j - (nz - 1) / 2) * high / nz + rng.normal(0, 0.05) * half
                ramp, tone = kind(rng)
                square(m, np.array((x, face(x) + rng.uniform(0.004, 0.018), z)), np.array((x / 0.56, 1, 0)) + rng.normal(0, 0.07, 3), (rng.normal(0, 0.07), 0, 1), half * rng.uniform(0.90, 1.06), ramp, tone, 0.009, fold=0.25 if ramp == FOIL else 0.0)
        return m
    return make


PARTS = {'tv_head': (head, 1), 'tv_lid': (lid, 1), 'tv_lamp': (lamp, 1), 'tv_chest': (chest, 1), 'tv_core': (core, 1), 'tv_waist': (waist, 1), 'tv_hips': (hips, 1), 'tv_pauldron': (pauldron, 1),
         'tv_arm': (limb(7021, ARM, 0.0215, 8, wound=((1.5, 0.3, 22, 0.013, 0.006, 0.020, (0.15, 0.85)),)), 1), 'tv_fore': (limb(7022, FOREARM, 0.0230, 7, wound=((1.2, 1.0, 20, 0.014, 0.006, 0.022, (0.2, 0.9)),), more=fins), 1),
         'tv_hand_l': (hand(True), 1), 'tv_hand_r': (hand(False), 1), 'tv_thigh': (limb(7023, LEG, 0.0290, 9, wound=((1.3, 2.0, 24, 0.017, 0.007, 0.022, (0.3, 0.92)),)), 1),
         'tv_calf': (limb(7024, SHIN, 0.0245, 10, wound=((-1.4, 0.5, 22, 0.013, 0.006, 0.020, (0.35, 0.95)),), more=knee), 1), 'tv_foot': (foot, 1),
         'tv_ribbon_a': (ribbon(0.27, (0.030, 0.028), 15, 7051), 1), 'tv_ribbon_b': (ribbon(0.27, (0.028, 0.022), 16, 7052), 1), 'tv_ribbon_c': (ribbon(0.27, (0.022, 0.008), 17, 7053), 1),
         'tv_flake_a': (flake(7043, 4, 0.055, 0.030), 1), 'tv_flake_b': (flake(7044, 3, 0.040, 0.027), 1), 'tv_flake_c': (flake(7045, 5, 0.070, 0.028), 1),
         'tv_plate_a': (plate(7091, 0.56, 0.76, 0.045, False), 1), 'tv_plate_b': (plate(7092, 0.54, 0.74, 0.060, False), 1), 'tv_rim_a': (plate(7091, 0.56, 0.76, 0.045, True), 1), 'tv_rim_b': (plate(7092, 0.54, 0.74, 0.060, True), 1),
         # The powers: scripts/lib/aliens/telvar_powers.luau.
         'tv_sheet_a': (sheet(7054, 7, 7, 0.050, bend=0.06), 1), 'tv_sheet_b': (sheet(7057, 10, 4, 0.050), 1), 'tv_sheet_c': (sheet(7058, 5, 5, 0.044, bend=0.10), 1), 'tv_seam': (seam, 1), 'tv_grille': (grille(False), 1), 'tv_iris': (grille(True), 1),
         'tv_link': (link(0.30, 0.036, 7059), 1), 'tv_tip': (link(0.26, 0.034, 7060, True), 1), 'tv_beam': (beam(3.0, 8), 1), 'tv_beam_s': (beam(0.75, 2), 1),
         'tv_scrap_a': (scrap_a, 1), 'tv_scrap_b': (scrap_b, 1), 'tv_scrap_c': (scrap_c, 1), 'tv_chip_a': (chip(0.034, COPPER, 0.62, 0.0), 1), 'tv_chip_b': (chip(0.030, FOIL, 0.62, 0.4), 1), 'tv_glint': (glint, 1)}

LIGHT = (0.16, 0.82, 0.76)
GLOWS = {'tv_lamp': (300.0, LIGHT), 'tv_core': (150.0, LIGHT), 'tv_rim_a': (330.0, LIGHT), 'tv_rim_b': (330.0, LIGHT), 'tv_seam': (300.0, LIGHT), 'tv_iris': (330.0, LIGHT), 'tv_beam': (420.0, LIGHT), 'tv_beam_s': (420.0, LIGHT), 'tv_glint': (380.0, LIGHT)}
