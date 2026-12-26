"""JEODON, the crystal alien, as triangle meshes. Metres; made for a body 1.15 times human size like the others and
then made larger (GROW): he is 2.3 m tall.

Rough grey stone outside, a geode inside: the chest, the back and one temple have split open and are full of
honey and smoky crystal. The left arm is a boulder and a stone fist, the right one is all crystal and ends in a
long blade or in an axe; five crystals float round the head. No side of him is like the other.

Axes as for KORZAN: head, chest, hips and feet have +x right, +y ahead, +z up; limbs go along +y from their
upper joint, arms with +x ahead, legs with +z ahead. What the powers use has its origin in its middle.
"""
import numpy as np

import shapes
from shapes import Mesh, curve, noise, shade, tube
from tiles import Hull, facing, outline, plates, ring_faces, under

STONE, PALE, DEEP, DARK, HONEY, SMOKE, BAND, BLACK = range(0, 128, 16)
ROCK = (STONE, STONE, DARK)
GROW = 1.26 / 1.15


def palette():
    return shapes.palette(((44, 41, 37), (184, 176, 160)), ((78, 74, 68), (222, 214, 198)), ((16, 9, 18), (84, 56, 86)), ((22, 20, 19), (96, 90, 82)),
                          ((104, 48, 8), (255, 206, 112)), ((30, 19, 32), (158, 122, 160)), ((150, 88, 34), (255, 232, 184)), ((0, 0, 0), (0, 0, 0)))


def large(make):
    """The same shape at his own size."""
    def made():
        m = make()
        m.pos = [p * GROW for p in m.pos]
        return m
    return made


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


# --- crystals and stones, each side with an edge of its own ---

def crystal(m, root, tip, r, ramp=HONEY, sides=6, point=0.30, flat=1.0, face=(0.31, 0.52, 0.79), tone=0.42, both=False, dark=0.30, turn=None):
    """A six-sided crystal from `root` to `tip`. `point`: the share of its length that the tip takes; `flat`:
    how thick it is against its width, which lies along `face` as near as can be; `both`: a tip at either end;
    `dark`: how much darker the root is."""
    rng = m.rng
    root, tip = np.asarray(root, float), np.asarray(tip, float)
    z = unit(tip - root)
    x = np.cross(np.cross(z, np.asarray(face, float)), z)
    x = unit(x) if np.linalg.norm(x) > 1e-3 else unit(np.cross(z, (0.8, 0.1, 0.6)))
    y = np.cross(z, x)
    a = (rng.uniform(0, 1) if turn is None else turn) * 2 * np.pi / sides + np.arange(sides) * 2 * np.pi / sides
    ring = lambda at, k, w: at + ((np.cos(a) * w)[:, None] * x + (np.sin(a) * w * flat)[:, None] * y) * r * k
    long = tip - root
    w = rng.uniform(0.88, 1.10, sides)
    skew = (rng.uniform(-0.30, 0.30) * x + rng.uniform(-0.30, 0.30) * y * flat) * r  # no tip sits in the middle
    cut = 1 - point * rng.uniform(0.85, 1.12, sides)[:, None]
    rows = [ring(root + long * (point * 0.6 if both else 0), 1.0 if both else 0.90, w), ring(root, 0, w) + (ring(np.zeros(3), 1.0, w)) + long * cut]
    n = np.roll(np.arange(sides), -1)
    for k in range(sides):
        light = tone + rng.uniform(-0.16, 0.20)
        q = [rows[0][k], rows[0][n[k]], rows[1][n[k]], rows[1][k]]
        m.add(q, [(0, 1, 2), (0, 2, 3)], shade(ramp, [light - dark, light - dark, light + 0.12, light + 0.12]))
        m.add([rows[1][k], rows[1][n[k]], tip + skew], [(0, 1, 2)], shade(ramp, [light + 0.22, light + 0.22, light + 0.46]))
        if both:
            m.add([rows[0][n[k]], rows[0][k], root - skew], [(0, 1, 2)], shade(ramp, [light - dark, light - dark, light - 0.05]))


GOLDEN = (1 + 5 ** 0.5) / 2
ICO = np.array([(s * a, t * b, 0) for a, b in ((1, GOLDEN),) for s in (-1, 1) for t in (-1, 1)])
ICO = np.concatenate([ICO, ICO[:, [2, 0, 1]], ICO[:, [1, 2, 0]]]) / np.sqrt(1 + GOLDEN ** 2)
ICO_TRI = np.array([t for t in ((i, j, k) for i in range(12) for j in range(i + 1, 12) for k in range(j + 1, 12))
                    if max(np.linalg.norm(ICO[t[0]] - ICO[t[1]]), np.linalg.norm(ICO[t[1]] - ICO[t[2]]), np.linalg.norm(ICO[t[0]] - ICO[t[2]])) < 1.06])


def rock(m, centre, size, along=(0, 1, 0), up=(0, 0, 1), tone=0.42, ramp=STONE, square=0.62, rough=0.10):
    """A stone with twenty faces. `size`: half its width, its length along `along`, its height towards `up`."""
    y = unit(along)
    x = unit(np.cross(y, np.asarray(up, float)))
    z = np.cross(x, y)
    p = np.sign(ICO) * np.abs(ICO) ** square * (1 + m.rng.uniform(-rough, rough, (12, 3)))
    p = np.asarray(centre, float) + p[:, :1] * size[0] * x + p[:, 1:2] * size[1] * y + p[:, 2:] * size[2] * z
    for t in ICO_TRI:
        q = p[t]
        n = np.cross(q[1] - q[0], q[2] - q[0])
        if n @ (q.mean(0) - centre) < 0:
            q, n = q[::-1], -n
        m.add(q, [(0, 1, 2)], shade(ramp, np.full(3, tone + 0.14 * unit(n)[2] * 0.5 + m.rng.uniform(-0.13, 0.13))))


# --- where the stone has split open ---

def spread(rng, n):
    """`n` places in a round of radius 1, none near another."""
    out = [np.zeros(2)]
    while len(out) < n:
        a, r = rng.uniform(0, 2 * np.pi, 24), np.sqrt(rng.uniform(0, 1, 24))
        q = np.stack([r * np.cos(a), r * np.sin(a)], 1)
        out.append(q[np.linalg.norm(q[:, None] - np.array(out), axis=-1).min(1).argmax()])
    return np.array(out)


class Opening:
    """A split in a hull round the angle `a` and the place `u`: half as wide and as high as given, metres,
    turned by `tilt`."""

    def __init__(self, hull, a, u, wide, high, tilt=0.0, seed=0):
        self.hull, self.a, self.u, self.size, self.tilt, self.seed = hull, a, u, (wide, high), tilt, seed

    def edge(self, f):
        s = self.seed
        return 1 + 0.10 * np.sin(3 * f + s) + 0.07 * np.sin(5 * f + 2 * s) + 0.04 * np.sin(9 * f + 3 * s)

    def place(self, r, f):
        """The angle and the place on the hull of `r` (1 is the rim) towards `f`."""
        r = r * self.edge(f)
        x, y = r * np.cos(f) * self.size[0], r * np.sin(f) * self.size[1]
        c, s = np.cos(self.tilt), np.sin(self.tilt)
        x, y = x * c - y * s, x * s + y * c
        return self.a + x / self.hull.round * 2 * np.pi, np.clip(self.u - y / self.hull.long, 0, 1)

    def holds(self, a, u, more=1.0):
        c, s = np.cos(self.tilt), np.sin(self.tilt)
        x = ((a - self.a + np.pi) % (2 * np.pi) - np.pi) * self.hull.round / 2 / np.pi
        y = (self.u - u) * self.hull.long
        x, y = (x * c + y * s) / self.size[0], (-x * s + y * c) / self.size[1]
        return np.hypot(x, y) < more * self.edge(np.arctan2(y, x))


# From the lip to the bottom: how far out, how high over the hull (metres) or how deep (share of the depth), ramp, tone.
LAYERS = [((1.46, -0.006, 0, STONE, 0.34), (1.26, 0.013, 0, STONE, 0.50), (1.12, 0.014, 0, STONE, 0.60)), ((1.12, 0.012, 0, PALE, 0.42), (1.02, 0.015, 0, PALE, 0.62)), ((1.02, 0.015, 0, BAND, 0.70), (0.96, 0.002, 0, BAND, 0.90)),
          ((0.96, 0.002, 0, DEEP, 0.75), (0.90, 0, 0.16, DEEP, 0.55)), ((0.90, 0, 0.16, BAND, 0.55), (0.85, 0, 0.30, BAND, 0.30)), ((0.85, 0, 0.30, DEEP, 0.60), (0.55, 0, 0.80, DEEP, 0.25), (0.0, 0, 1.0, DEEP, 0.10))]


def geode(m, o, depth, count, long, thick=0.17, sides=28, lean=(0, 0, 0), smoky=0.30, grow=1.0, least=0.012, most=0.030):
    """The opening `o`: a lip of stone, bands like agate, a hollow, and crystals that grow out of it: as long as
    `long` in the middle, shorter at the rim. `lean`: which way they lean."""
    f = np.arange(sides) / sides * 2 * np.pi
    for layer in LAYERS:
        rows, colour = [], []
        for r, lift, deep, ramp, tone in layer:
            a, u = o.place(np.full(sides, r), f)
            rows.append(o.hull.at(a, u) + o.hull.out(a, u) * (lift - deep * depth))
            colour.append(shade(ramp, tone + 0.10 * np.sin(f * 7 + r * 30)))
        pos = np.concatenate(rows)
        a, u = o.place(np.zeros(1), np.zeros(1))
        m.add(pos, facing(pos, ring_faces(sides, len(layer) - 1), o.hull.out(a, u)[0]), np.concatenate(colour))
    q = spread(m.rng, count)
    r, f = np.hypot(q[:, 0], q[:, 1]) * 0.90, np.arctan2(q[:, 1], q[:, 0])
    a, u = o.place(r, f)
    out = o.hull.out(a, u)
    at = o.hull.at(a, u) - out * (depth * (1 - r ** 2) ** 0.8)[:, None]
    for k in range(count):
        size = long * (0.34 + 0.66 * (1 - r[k] ** 2)) * m.rng.uniform(0.70, 1.18) * grow
        way = unit(out[k] + np.asarray(lean, float) + m.rng.normal(0, 0.24, 3))
        ramp = SMOKE if m.rng.random() < smoky + 0.25 * r[k] ** 2 else HONEY
        crystal(m, at[k] - way * 0.012, at[k] + way * size, np.clip(size * thick, least, most), ramp, sides=6 if size > 0.07 else 5, tone=0.44 if ramp == HONEY else 0.40)


def stony(m, hull, n, tone=0.46, only=None, **more):
    """Covers a hull with broken stone."""
    plates(m, hull, n, ROCK, **{**dict(gap=0.0036, bevel=0.011, rise=0.011, deep=0.010, flat=0.80, stretch=1.05, step=0.060, tone=tone, only=only, calm=0, lean=0.45), **more})


def lumpy(k, seed):
    return lambda a, u: k * (np.sin(2 * a + seed) * np.sin(9 * u + seed) + 0.6 * np.sin(5 * a + 2 * seed) * np.sin(17 * u + 3 * seed))


# --- the head: origin at the bottom of the skull ---

HEAD = Hull([(-0.165, 0.030, 0.036, 0.040), (-0.145, 0.060, 0.070, 0.030), (-0.08, 0.086, 0.098, 0.016), (0.00, 0.094, 0.106, 0.004), (0.08, 0.096, 0.106, -0.004), (0.16, 0.090, 0.100, -0.010),
             (0.215, 0.068, 0.078, -0.014), (0.238, 0.030, 0.034, -0.016)], 'z', 0.74)
EYES = (0.07 + 0.165) / 0.403  # the place of the visor on it


def visor(a, u):
    """1 in the slit he looks out of."""
    a = (np.asarray(a) + np.pi) % (2 * np.pi) - np.pi
    return np.clip((0.98 - np.abs(a - 0.05)) / 0.12, 0, 1) * np.clip((0.050 - np.abs(np.asarray(u) - EYES - 0.02 * np.sin(2 * a))) / 0.022, 0, 1)


HEAD.bend = lambda a, u: lumpy(0.0035, 1.3)(a, u) - 0.012 * visor(a, u)
TEMPLE = Opening(HEAD, 1.12, 0.82, 0.056, 0.060, 0.5, 2)


def head():
    m = Mesh(801)
    under(m, HEAD, 13, 26, shade(DARK, 0.45), sink=0.006)
    low = lambda a, u: not (abs(a) < 1.22 and abs(u - EYES) < 0.105) and not TEMPLE.holds(a, u, 1.08)
    stony(m, HEAD, 28, only=low, bevel=0.008, rise=0.007, step=0.070)
    pos, tri = tube(curve([(0, -0.030, -0.20), (0, -0.024, -0.12), (0, -0.01, -0.05)], 5), np.full(5, 0.066), np.full(5, 0.068), 9, up=(0, 1, 0))
    m.add(pos, tri, shade(DARK, 0.6 + 0.3 * noise(pos, 12, 802)))
    return m


def temple():
    """One side of the head has split: crystals to the side and up. And the stones of the face."""
    m = Mesh(803)
    # A brow like a ledge, lower on one side, and a broken jaw.
    for x, y, z, w, ahead, up in ((-0.060, 0.094, 0.118, 0.050, 0.42, 0.10), (0.030, 0.106, 0.128, 0.052, -0.14, -0.10), (0.090, 0.050, 0.118, 0.040, -1.3, -0.2), (-0.104, 0.030, 0.108, 0.034, 2.2, 0.1)):
        rock(m, (x, y, z), (0.024, w, 0.020), along=(1, ahead, up), up=(0, 0.3, 1), tone=0.50)
    for x, y, z, w, ahead, up in ((-0.056, 0.092, 0.020, 0.048, 0.40, -0.10), (0.034, 0.100, 0.014, 0.046, -0.16, 0.12), (0.090, 0.046, 0.022, 0.040, -1.3, 0.1), (-0.102, 0.026, 0.026, 0.036, 2.2, 0)):
        rock(m, (x, y, z), (0.020, w, 0.020), along=(1, ahead, up), up=(0, 0.3, 1), tone=0.44)
    rock(m, (-0.036, 0.098, -0.118), (0.030, 0.040, 0.030), along=(1, 0.2, 0.1), tone=0.46)
    rock(m, (0.040, 0.094, -0.108), (0.026, 0.032, 0.036), along=(1, -0.3, 0.2), tone=0.40)
    rock(m, (-0.090, 0.024, -0.050), (0.018, 0.050, 0.050), tone=0.44)
    geode(m, TEMPLE, 0.028, 17, 0.105, thick=0.16, sides=20, lean=(0.10, -0.25, 0.55), least=0.009, most=0.019)
    return m


def eyes():
    m = Mesh(804)
    t = np.linspace(-1, 1, 15)
    a = 0.05 + 0.90 * t
    high = 0.032 * np.sqrt(np.clip(1 - t ** 4, 0.02, 1)) * np.interp(t, (-1, -0.2, 0.0, 0.2, 1), (1.05, 0.95, 0.70, 0.95, 0.85))
    rows = [HEAD.at(a, EYES + 0.02 * np.sin(2 * a) + high * k) + HEAD.out(a, np.full(15, EYES)) * (0.007 + 0.004 * (1 - abs(k))) for k in (-1, 0, 1)]
    pos = np.concatenate(rows)
    i = np.arange(14)
    for r in (0, 1):
        tri = np.concatenate([np.stack([r * 15 + i, r * 15 + i + 1, r * 15 + i + 16], 1), np.stack([r * 15 + i, r * 15 + i + 16, r * 15 + i + 15], 1)])
        m.add(pos, facing(pos, tri, np.array((0, 1, 0))), BLACK)
    return m


# --- the chest: origin at the neck ---

TORSO = Hull([(0.060, 0.060, 0.058, -0.030), (0.030, 0.120, 0.088, -0.024), (-0.02, 0.186, 0.116, -0.012), (-0.09, 0.212, 0.140, 0.002), (-0.17, 0.202, 0.146, 0.006), (-0.27, 0.168, 0.128, 0.004),
              (-0.36, 0.140, 0.106, 0.002), (-0.45, 0.134, 0.100, 0.000), (-0.53, 0.126, 0.094, 0.000)], 'z', 0.80, lumpy(0.007, 0.7))
# From his right shoulder, the crystal one, down to his left ribs, and over the back.
BREAST = Opening(TORSO, 0.02, 0.385, 0.080, 0.212, -0.46, 1)
SPINE = Opening(TORSO, np.pi - 0.35, 0.30, 0.112, 0.168, 0.55, 4)


def torso():
    m = Mesh(811)
    under(m, TORSO, 14, 30, shade(DARK, 0.45), sink=0.007, only=lambda a, u: not (BREAST.holds(a, u, 0.95) or SPINE.holds(a, u, 0.95)))
    stony(m, TORSO, 62, only=lambda a, u: not (BREAST.holds(a, u, 1.30) or SPINE.holds(a, u, 1.22)), gap=0.0050, bevel=0.012, rise=0.012, step=0.06, calm=1)
    # The left shoulder is a boulder; the right one was broken off.
    rock(m, (-0.262, -0.012, 0.018), (0.122, 0.128, 0.112), along=(0.1, 1, 0.1), up=(-0.3, 0, 1), tone=0.44, rough=0.13)
    rock(m, (-0.205, -0.070, 0.112), (0.066, 0.080, 0.056), along=(0.5, 1, 0), up=(-0.4, 0, 1), tone=0.50, rough=0.14)
    rock(m, (-0.332, 0.062, -0.056), (0.050, 0.070, 0.070), along=(0.1, 1, 0.3), tone=0.38, rough=0.14)
    rock(m, (0.150, 0.030, 0.030), (0.060, 0.070, 0.045), along=(1, 0.2, -0.3), tone=0.46, rough=0.14)
    rock(m, (0.090, -0.060, 0.062), (0.055, 0.060, 0.042), along=(1, 0.4, -0.2), tone=0.40, rough=0.14)
    return m


def breast():
    m = Mesh(812)
    geode(m, BREAST, 0.082, 34, 0.122, lean=(0.05, 0.1, 0.10))
    return m


def heart():
    """What glows at the bottom of the chest, behind the crystals."""
    m = Mesh(813)
    q = spread(m.rng, 15) * 0.62
    r, f = np.hypot(q[:, 0], q[:, 1]), np.arctan2(q[:, 1], q[:, 0])
    a, u = BREAST.place(r, f)
    out = TORSO.out(a, u)
    at = TORSO.at(a, u) - out * 0.070
    for k in range(15):
        way = unit(out[k] + m.rng.normal(0, 0.3, 3))
        crystal(m, at[k], at[k] + way * 0.085 * m.rng.uniform(0.7, 1.15) * (1 - 0.4 * r[k]), 0.012, BLACK, sides=5)
    return m


def spine():
    """The crystals on his back, and those where the right shoulder was."""
    m = Mesh(814)
    geode(m, SPINE, 0.050, 31, 0.205, thick=0.150, lean=(0.18, -0.10, 0.62), smoky=0.34, most=0.034)
    return m


def shoulder():
    m = Mesh(815)
    for k, (way, long, r) in enumerate((((0.55, -0.10, 0.85), 0.290, 0.036), ((0.95, -0.28, 0.42), 0.250, 0.033), ((0.28, -0.42, 1.0), 0.240, 0.030), ((0.80, 0.30, 0.62), 0.190, 0.029), ((0.25, 0.12, 1.0), 0.170, 0.027),
                                        ((1.0, 0.05, 0.10), 0.205, 0.031), ((0.75, -0.75, 0.55), 0.200, 0.027), ((0.95, 0.42, 0.05), 0.150, 0.026), ((0.60, -0.55, -0.10), 0.150, 0.028), ((0.55, 0.55, 0.35), 0.125, 0.024))):
        root = np.array((0.178, -0.012, -0.012)) + unit(way) * 0.020 + m.rng.uniform(-0.022, 0.022, 3)
        crystal(m, root, root + unit(way) * long, r, SMOKE if k in (1, 4, 6, 8) else HONEY, tone=0.44)
    for k in range(9):
        a = k * 0.70 + 0.2
        at = np.array((0.198 + 0.012 * np.cos(3 * a), 0.066 * np.cos(a) - 0.010, 0.062 * np.sin(a) - 0.020))
        crystal(m, at, at + unit((0.7, np.cos(a), np.sin(a))) * m.rng.uniform(0.05, 0.09), 0.016, HONEY if k % 3 else SMOKE, sides=5)
    return m


# --- the hips: origin at the pelvis, 0.61 under the neck ---

HIPS = Hull([(0.165, 0.112, 0.086, 0.000), (0.10, 0.130, 0.098, 0.000), (0.03, 0.148, 0.108, -0.004), (-0.05, 0.150, 0.106, -0.008), (-0.11, 0.116, 0.090, -0.006), (-0.155, 0.048, 0.050, -0.004)], 'z', 0.80, lumpy(0.005, 2.1))


def hips():
    m = Mesh(821)
    under(m, HIPS, 9, 20, shade(DARK, 0.45), sink=0.006)
    stony(m, HIPS, 21, step=0.075)
    rock(m, (-0.128, 0.040, -0.045), (0.034, 0.056, 0.072), up=(-1, 0, 0.2), along=(0.1, 0.2, 1), tone=0.46, rough=0.14)
    rock(m, (0.030, 0.108, -0.050), (0.056, 0.074, 0.024), up=(0, 1, 0.1), along=(0.2, 0, 1), tone=0.48, rough=0.14)
    rock(m, (-0.02, -0.104, -0.030), (0.070, 0.070, 0.026), up=(0, -1, 0.1), along=(0.1, 0, 1), tone=0.42, rough=0.14)
    for k, (z, y, long) in enumerate(((0.045, 0.030, 0.105), (0.000, 0.052, 0.125), (-0.030, 0.000, 0.150), (0.020, -0.030, 0.110), (-0.060, 0.040, 0.095), (0.075, 0.000, 0.080))):  # a wound on the right hip
        root = np.array((0.118, y, z))
        crystal(m, root, root + unit((0.85, 0.25 * np.sign(y + 0.001), -0.75)) * long, 0.020, HONEY if k % 3 else SMOKE)
    return m


# --- limbs, along +y ---

ARM = Hull([(-0.050, 0.040, 0.040, 0), (-0.015, 0.064, 0.062, 0), (0.06, 0.074, 0.070, 0), (0.17, 0.070, 0.064, 0), (0.28, 0.062, 0.058, 0), (0.36, 0.060, 0.056, 0), (0.395, 0.036, 0.036, 0)], 'y', 0.80, lumpy(0.004, 0.4))
FORE = Hull([(-0.040, 0.040, 0.040, 0), (0.0, 0.072, 0.070, 0), (0.08, 0.102, 0.094, 0), (0.19, 0.112, 0.100, 0), (0.28, 0.094, 0.084, 0), (0.335, 0.056, 0.052, 0)], 'y', 0.76, lumpy(0.005, 1.9))
THIGH = Hull([(-0.055, 0.060, 0.066, 0), (0.0, 0.096, 0.100, 0), (0.09, 0.104, 0.108, 0.004), (0.24, 0.092, 0.098, 0.006), (0.40, 0.076, 0.082, 0.002), (0.52, 0.072, 0.078, 0), (0.565, 0.046, 0.050, 0)], 'y', 0.80, lumpy(0.005, 3.2))
CALF = Hull([(-0.050, 0.046, 0.050, 0), (0.0, 0.072, 0.078, 0), (0.10, 0.082, 0.090, -0.008), (0.24, 0.080, 0.086, -0.006), (0.38, 0.086, 0.090, 0), (0.48, 0.092, 0.096, 0), (0.545, 0.070, 0.074, 0)], 'y', 0.80, lumpy(0.005, 4.4))


def limb(hull, n, seed, rocks=(), crystals=()):
    def make():
        m = Mesh(seed)
        under(m, hull, 10, 16, shade(DARK, 0.45), sink=0.006)
        stony(m, hull, n, stretch=1.25)
        for centre, size, along, up in rocks:
            rock(m, centre, size, along, up, tone=0.47, rough=0.14)
        for k, (root, way, long, r) in enumerate(crystals):
            crystal(m, root, np.asarray(root) + unit(way) * long, r, SMOKE if k % 3 == 1 else HONEY)
        return m
    return make


def crystal_arm(rows, spurs, seed):
    """An arm of crystals grown into each other. rows: (place along it, how far out, how many, how long, how
    thick); spurs: (place along it, which way round, how long, how thick) of those that stand out."""
    def make():
        m = Mesh(seed)
        for i, (y, r, n, long, thick) in enumerate(rows):
            for k in range(n):
                a = (k + 0.37 * i + m.rng.uniform(-0.22, 0.22)) / n * 2 * np.pi
                out = np.array((np.cos(a), 0, np.sin(a)))
                root = out * r + (0, y + m.rng.uniform(-0.02, 0.02), 0)
                crystal(m, root, root + unit((0, 1, 0) + out * m.rng.uniform(0.02, 0.24)) * long * m.rng.uniform(0.75, 1.25), thick * m.rng.uniform(0.75, 1.2), SMOKE if m.rng.random() < 0.28 else HONEY)
        for y, a, long, thick in spurs:
            out = np.array((np.cos(a), 0, np.sin(a)))
            crystal(m, out * 0.02 + (0, y, 0), out * 0.02 + (0, y, 0) + unit(out + (0, 0.55, 0)) * long, thick, HONEY if long > 0.13 else SMOKE)
        return m
    return make


# -z is away from the body, -x behind him.
arm_right = crystal_arm([(-0.050, 0.004, 1, 0.45, 0.056), (-0.040, 0.034, 5, 0.20, 0.034), (0.095, 0.036, 5, 0.21, 0.033), (0.215, 0.032, 4, 0.18, 0.030)],
                        [(0.10, -2.0, 0.17, 0.024), (0.16, -1.2, 0.12, 0.020), (0.22, -2.6, 0.15, 0.022), (0.05, -2.9, 0.12, 0.020), (0.29, 3.0, 0.14, 0.022)], 841)
fore_right = crystal_arm([(-0.045, 0.004, 1, 0.38, 0.056), (-0.035, 0.034, 5, 0.20, 0.036), (0.090, 0.042, 6, 0.22, 0.037)],
                         [(0.04, 3.0, 0.20, 0.028), (0.12, -2.5, 0.17, 0.024), (0.17, -1.5, 0.14, 0.023), (0.10, 0.5, 0.11, 0.020), (0.20, 2.7, 0.13, 0.022)], 842)

SWORD, AXE = 1.05, 0.86  # how far they reach from the elbow, metres before he is made larger


def sword():
    """A long blade with its edge ahead (+x); it begins in the forearm. Splinters along its back."""
    m = Mesh(851)
    face = (1, 0, 0)
    # The blade: three crystals grown into one, the middle one the longest, each with an edge.
    def slab(y0, y1, x0, x1, wide, thick, ramp, tone, seed):
        """Four long faces from the back over the ridge to the edge, and the same on the other side."""
        t = np.array((0, 0.10, 0.45, 0.80, 1.0))
        k = np.array((0.60, 0.92, 1.0, 0.74, 0.0))
        y = y0 + (y1 - y0) * t
        mid = x0 + (x1 - x0) * t ** 1.4
        edge, back, ridge = mid + wide * k, mid - wide * 0.55 * k, mid + wide * 0.10 * k
        ridge[-1] = edge[-1] = back[-1] = mid[-1]
        for s in (-1, 1):
            z = s * thick * np.array((0.8, 1.0, 1.0, 0.75, 0.0))
            lines = [np.stack([back, y, 0 * y + z * 0.18], 1), np.stack([ridge, y, z], 1), np.stack([mid + wide * 0.62 * k, y, z * 0.62], 1), np.stack([edge, y, 0 * y], 1)]
            for r in range(3):
                for i in range(4):  # every facet for itself
                    q = np.array([lines[r][i], lines[r][i + 1], lines[r + 1][i + 1], lines[r + 1][i]])
                    light = tone + (-0.10, 0.04, 0.26)[r] + 0.10 * t[i] + m.rng.uniform(-0.07, 0.07)
                    m.add(q, facing(q, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 0, s))), shade(BAND if r == 2 else ramp, [light, light + 0.04, light + 0.12, light + 0.08]))
    slab(0.17, SWORD, 0.000, 0.030, 0.088, 0.032, HONEY, 0.48, 1)
    slab(0.20, 0.80, -0.022, -0.050, 0.046, 0.034, SMOKE, 0.42, 2)
    slab(0.18, 0.66, 0.034, 0.084, 0.050, 0.027, HONEY, 0.40, 3)
    for k, y in enumerate((0.30, 0.41, 0.52, 0.62, 0.71)):  # like teeth, back and down
        crystal(m, (-0.022 - 0.004 * k, y, 0), (-0.098 + 0.007 * k, y + 0.105 - 0.008 * k, 0.012 * (-1) ** k), 0.017 - 0.0014 * k, SMOKE if k % 2 else HONEY, flat=0.7)
    for k in range(7):  # where it leaves the arm
        a = k * 2 * np.pi / 7
        out = np.array((np.cos(a), 0, np.sin(a)))
        crystal(m, out * 0.030 + (0, 0.17, 0), out * 0.066 + (0, 0.30 + 0.05 * (k % 3), 0), 0.020, HONEY if k % 3 else SMOKE)
    return m


def axe():
    """A shaft, and a broad head with a bent edge ahead (+x), drawn out to a horn at either end."""
    m = Mesh(852)
    crystal(m, (0, 0.10, 0), (-0.012, AXE, 0), 0.040, SMOKE, tone=0.44)
    crystal(m, (-0.010, 0.14, 0.014), (-0.014, 0.70, 0.012), 0.028, HONEY)
    y0 = 0.585
    # Lines from the shaft to the edge; between two of them lies one face of the crystal.
    at = np.array((-1.0, -0.66, -0.20, 0.24, 0.62, 1.0))
    line = lambda k: np.array([(0.000, y0 + 0.085 * k, 0.040), (0.115, y0 + 0.120 * k, 0.034), (0.250 - 0.030 * k ** 2, y0 + (0.215 if k < 0 else 0.235) * k, 0.022), (0.345 - 0.100 * k ** 2, y0 + (0.290 if k < 0 else 0.330) * k, 0.0)])
    for i in range(5):
        p, q = line(at[i]), line(at[i + 1])
        for s in (-1, 1):
            light = 0.44 + (0.10, -0.08, 0.06, -0.10, 0.12)[i] * s
            for r, (ramp, more) in enumerate(((HONEY, -0.06), (HONEY, 0.05), (HONEY, 0.40))):
                c = np.array([p[r], q[r], q[r + 1], p[r + 1]]) * (1, 1, s)
                m.add(c, facing(c, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, 0, s))), shade(SMOKE if i == 2 and r == 0 else ramp, np.array((-0.08, -0.08, 0.10, 0.10)) + light + more))
    for k in (-1.0, 1.0):  # shuts it above and below
        p = line(k)
        c = np.concatenate([p, p * (1, 1, -1)])
        i = np.arange(3)
        tri = np.concatenate([np.stack([i, i + 1, i + 5], 1), np.stack([i, i + 5, i + 4], 1)])
        m.add(c, facing(c, tri, np.array((-0.3, k, 0))), shade(HONEY, 0.34 + 0.2 * (k > 0)))
    for y, x, up, r, ramp in ((0.585, -0.190, 0.00, 0.040, HONEY), (0.66, -0.120, 0.05, 0.027, SMOKE), (0.51, -0.115, -0.04, 0.026, SMOKE)):  # the spike behind
        crystal(m, (0.0, y, 0), (x, y + up, 0), r, ramp, flat=0.8)
    for k in range(7):
        b = k * 2 * np.pi / 7
        out = np.array((np.cos(b), 0, np.sin(b)))
        crystal(m, out * 0.030 + (0, 0.17, 0), out * 0.066 + (0, 0.30 + 0.05 * (k % 3), 0), 0.020, HONEY if k % 3 else SMOKE)
    return m


def fist():
    """The left hand, of stone. The palm looks along -z, the thumb is at +x."""
    m = Mesh(861)
    rock(m, (0, 0.055, 0), (0.056, 0.078, 0.040), tone=0.42)
    for k, (x, less) in enumerate(((-0.042, 0.016), (-0.014, 0.0), (0.015, 0.0), (0.044, 0.010))):
        rock(m, (x, 0.128 - less, 0.012), (0.0165, 0.034, 0.024), along=(0, 1, -0.2), tone=0.48)
        rock(m, (x * 0.96, 0.150 - less, -0.032), (0.0155, 0.024, 0.030), along=(0, 0.2, -1), up=(0, 1, 0), tone=0.42)
    rock(m, (0.062, 0.062, -0.014), (0.020, 0.044, 0.022), along=(0.35, 1, -0.3), tone=0.46)
    rock(m, (0.060, 0.108, -0.040), (0.018, 0.030, 0.020), along=(-0.35, 1, -0.5), tone=0.42)
    m.pos = [p * 1.24 for p in m.pos]
    return m


def foot():
    m = Mesh(871)
    sole = Hull([(-0.095, 0.036, 0.040, -0.040), (-0.06, 0.056, 0.058, -0.022), (0.0, 0.064, 0.066, -0.014), (0.08, 0.066, 0.046, -0.034), (0.135, 0.062, 0.030, -0.050), (0.150, 0.040, 0.020, -0.054)], 'y', 0.72)
    under(m, sole, 8, 14, shade(DARK, 0.3), sink=0.004)
    stony(m, sole, 16, rise=0.004, tone=0.40, step=0.05)
    for x, y, w in ((-0.044, 0.160, 0.024), (0.0, 0.174, 0.026), (0.045, 0.158, 0.024)):
        rock(m, (x, y, -0.052), (w, 0.044, 0.024), along=(x * 2, 1, -0.1), tone=0.48)
    return m


def veins(hull, rings, sides, seed, only=None):
    """What glows in the cracks of the stone while the shell breaks."""
    def make():
        m = Mesh(seed)
        under(m, hull, rings, sides, BLACK, sink=0.002, span=(0.03, 0.97), only=only)
        return m
    return make


# --- the crown: five crystals round the head; origin in the middle, the longer tip up ---

def jewel(seed, long, r, ramp):
    def make():
        m = Mesh(seed)
        crystal(m, (0, 0, -0.42 * long), (0, 0, 0.58 * long), r, ramp, both=True, point=0.40, tone=0.48, dark=0.12, turn=0.3)
        for k, (z, s, size) in enumerate(((-0.10, 0.9, 0.36), (0.02, 3.3, 0.30))):  # two small ones that grow on it
            out = np.array((np.cos(s), np.sin(s), 0))
            crystal(m, out * r * 0.5 + (0, 0, z * long), out * r * 1.7 + (0, 0, (z + size) * long), r * 0.42, SMOKE if ramp == HONEY else HONEY, sides=5)
        return m
    return make


# --- the plates of the shell he comes out of: origin in the middle, +y outwards, +z up ---

def plate(seed, wide, high, top, glow):
    """A slab of rough stone, bent round the body, with crystal on the side that is broken."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        half = np.array([(-0.46, -0.44), (-0.05, -0.54), (0.44, -0.46), (0.54, -0.04), (0.44 * top, 0.46), (-0.02, 0.52), (-0.48 * top, 0.42), (-0.55, 0.02)]) * (1 + rng.uniform(-0.06, 0.06, (8, 1))) * (wide, high)
        curl = lambda q, lift: np.stack([q[:, 0], lift - q[:, 0] ** 2 / (2 * 0.56), q[:, 1]], 1)
        if glow:
            q = outline(half * 1.05, 0.16)
            n = len(q)
            pos = np.vstack([curl(q, -0.012), curl(np.zeros((1, 2)), -0.012)])
            fan = facing(pos, np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, n)], 1), np.array((0, 1.0, 0)))
            m.add(pos, fan, BLACK)
            m.add(pos - (0, 0.004, 0), fan[:, ::-1], BLACK)
            return m
        # Broken into pieces round a place off the middle, so that the light shows through.
        middle = np.array((wide * 0.08, -high * 0.04))
        cuts = (0, 2, 3, 5, 7)
        for k in range(5):
            i, j = cuts[k], cuts[(k + 1) % 5]
            piece = np.vstack([half[[(i + s) % 8 for s in range((j - i) % 8 + 1)]], middle])
            c = piece.mean(0)
            piece = c + (piece - c) * (1 - 0.010 / np.linalg.norm(piece - c, axis=1, keepdims=True).clip(0.05))
            piece = outline(piece, 0.13)
            piece += rng.uniform(-0.006, 0.006, piece.shape)
            w = len(piece)
            lift = rng.uniform(0.010, 0.030)
            inner = c + (piece - c) * 0.80
            rows = np.concatenate([curl(piece, -0.004), curl(piece, lift * 0.5), curl(inner, lift + 0.012)])
            tri = facing(rows, ring_faces(w, 2)[2 * w:], np.array((0, 1.0, 0)))
            wall = ring_faces(w, 1) if (tri[0] == ring_faces(w, 2)[2 * w]).all() else ring_faces(w, 1)[:, ::-1]
            m.add(rows, np.concatenate([wall, tri]), np.concatenate([shade(BAND, np.full(w, 0.35)), shade(PALE, np.full(w, 0.35)), shade(PALE, 0.50 + rng.uniform(-0.1, 0.1, w))]))
            up = np.vstack([curl(inner, lift + 0.012), curl(c[None], lift + 0.012)])
            up[:, 1] += (up[:, [0, 2]] - c) @ rng.uniform(-0.12, 0.12, 2)
            spoke = np.stack([np.arange(w), (np.arange(w) + 1) % w, np.full(w, w)], 1)
            m.add(up, facing(up, spoke, np.array((0, 1.0, 0))), shade(STONE, 0.44 + rng.uniform(-0.12, 0.14) + 0.12 * noise(up, 9, 7)))
        q = outline(half * 0.97, 0.16)
        n = len(q)
        pos = np.vstack([curl(q, -0.020), curl(np.zeros((1, 2)), -0.020)])
        m.add(pos, facing(pos, np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, n)], 1), np.array((0, -1.0, 0))), shade(DEEP, 0.4))
        for k in range(7):  # the inside of a geode
            x, z = rng.uniform(-0.34, 0.34) * wide, rng.uniform(-0.34, 0.34) * high
            at = curl(np.array([(x, z)]), -0.018)[0]
            crystal(m, at, at + (rng.uniform(-0.02, 0.02), -rng.uniform(0.04, 0.085), rng.uniform(-0.02, 0.02)), 0.017, HONEY if k % 3 else SMOKE, sides=5)
        return m
    return make


# --- what his powers use; origin in the middle ---

def splinter(seed, long, r, ramp):
    """It flies along +z."""
    def make():
        m = Mesh(seed)
        crystal(m, (0, 0, -0.5 * long), (0, 0, 0.5 * long), r, ramp, sides=5, both=True, point=0.55, tone=0.50, dark=0.1, turn=0.1)
        return m
    return make


def chip(seed, size, ramp):
    def make():
        m = Mesh(seed)
        if ramp == STONE:
            rock(m, (0, 0, 0), (size, size * 0.8, size * 0.6), tone=0.45, rough=0.25)
        else:
            crystal(m, (0, 0, -size), (0, 0, size), size * 0.42, ramp, sides=5, both=True, tone=0.5)
        return m
    return make


def spark(long, wide):
    """A thin glint, seen from all sides; it flies along +z."""
    def make():
        m = Mesh(881)
        crystal(m, (0, 0, -0.5 * long), (0, 0, 0.5 * long), wide, BLACK, sides=4, both=True, point=0.6)
        return m
    return make


PANE = 0.30  # metres from the middle of a pane of the shield to its corners


def pane(glow):
    """A six-sided plate of the shield, cut like a jewel; +y is away from him, +z up."""
    def make():
        m = Mesh(891)
        a = np.arange(6) * np.pi / 3 + np.pi / 6
        ring = lambda r, y: np.stack([r * np.cos(a), np.full(6, y), r * np.sin(a)], 1)
        if glow:  # a thin line all round, seen from both sides
            for s in (-1, 1):
                pos = np.concatenate([ring(PANE * 0.93, s * 0.004), ring(PANE * 1.01, s * 0.004)])
                m.add(pos, facing(pos, ring_faces(6, 1), np.array((0, s, 0))), BLACK)
            return m
        for s in (-1, 1):
            rows = [ring(PANE * 0.94, s * 0.006), ring(PANE * 0.70, s * 0.030), ring(PANE * 0.34, s * 0.042)]
            for i in range(2):
                for k in range(6):
                    n = (k + 1) % 6
                    q = np.array([rows[i][k], rows[i][n], rows[i + 1][n], rows[i + 1][k]])
                    light = (0.34, 0.54)[i] + 0.16 * np.sin(k * 2.1 + i) + m.rng.uniform(-0.05, 0.05)
                    m.add(q, facing(q, np.array([(0, 1, 2), (0, 2, 3)]), np.array((0, s, 0))), shade((SMOKE, HONEY)[i], [light, light, light + 0.14, light + 0.14]))
            pos = np.vstack([rows[2], [(0, s * 0.046, 0)]])
            m.add(pos, facing(pos, np.stack([np.arange(6), (np.arange(6) + 1) % 6, np.full(6, 6)], 1), np.array((0, s, 0))), shade(HONEY, 0.80))
        return m
    return make


WALL, HIGH = 0.72, 2.7  # metres: a piece of the wall is this wide, along x, and this high


def wall(seed):
    """Crystals side by side, out of the ground at -HIGH / 2; a part of them is under it."""
    def make():
        m = Mesh(seed)
        rng = m.rng
        low = -HIGH / 2 - 0.25
        for k, (x, y, high, r) in enumerate(((-0.19, 0.02, 0.90, 0.205), (0.17, -0.03, 1.0, 0.215), (0.0, 0.10, 0.72, 0.165), (-0.02, -0.12, 0.60, 0.150), (-0.36, -0.07, 0.62, 0.130), (0.37, 0.08, 0.68, 0.130), (0.30, 0.16, 0.36, 0.100), (-0.26, 0.17, 0.42, 0.105), (-0.24, -0.18, 0.34, 0.095), (0.24, -0.19, 0.40, 0.10))):
            top = low + 0.25 + HIGH * high * rng.uniform(0.92, 1.03)
            crystal(m, (x, y, low), (x + rng.uniform(-0.10, 0.10), y * 1.6 + rng.uniform(-0.05, 0.05), top), r, (HONEY, HONEY, SMOKE)[(k + seed) % 3], point=0.20 + 0.1 * rng.random(), tone=0.42, dark=0.36)
        for k in range(8):  # what lies at its foot
            x, s = rng.uniform(-0.38, 0.38), 1 if k % 2 else -1
            root = np.array((x, s * 0.16, -HIGH / 2 - 0.10))
            crystal(m, root, root + unit((rng.uniform(-0.4, 0.4), s * 0.9, 0.9)) * rng.uniform(0.28, 0.50), rng.uniform(0.04, 0.07), HONEY if k % 3 else SMOKE)
        return m
    return make


def spike(seed, long, r):
    """One of the ring: it stands along +z, from under the ground at -long / 2; smaller ones round it."""
    def make():
        m = Mesh(seed)
        rng = m.rng
        crystal(m, (0, 0, -long / 2), (0, 0, long / 2), r, HONEY, point=0.34, tone=0.46, dark=0.34)
        for k in range(6):
            a = k * 2 * np.pi / 6 + rng.uniform(-0.3, 0.3)
            out = np.array((np.cos(a), np.sin(a), 0))
            root = out * r * 0.7 + (0, 0, -long / 2)
            crystal(m, root, root + unit(out * rng.uniform(0.20, 0.55) + (0, 0, 1)) * long * rng.uniform(0.34, 0.72), r * rng.uniform(0.38, 0.62), SMOKE if k % 3 == 1 else HONEY)
        return m
    return make


body = {
    'jd_eyes': eyes, 'jd_heart': heart, 'jd_head': head, 'jd_temple': temple, 'jd_breast': breast, 'jd_spine': spine, 'jd_shoulder': shoulder, 'jd_hips': hips,
    'jd_arm_l': limb(ARM, 17, 831, [((-0.02, 0.33, -0.030), (0.034, 0.040, 0.030), (0, 1, 0), (0, 0, -1))]), 'jd_arm_r': arm_right,
    'jd_fore_l': limb(FORE, 19, 832, [((0.0, 0.10, -0.092), (0.066, 0.092, 0.036), (0.1, 1, 0), (0, 0, -1)), ((0.034, 0.235, -0.080), (0.052, 0.058, 0.030), (-0.2, 1, 0), (0.2, 0, -1))]), 'jd_fore_r': fore_right,
    'jd_sword': sword, 'jd_axe': axe, 'jd_fist': fist,
    'jd_thigh': limb(THIGH, 22, 833), 'jd_foot': foot,
    'jd_calf_l': limb(CALF, 19, 834, [((0, 0.005, 0.070), (0.052, 0.060, 0.034), (0, 1, 0), (0, 0, 1))]),
    'jd_calf_r': limb(CALF, 17, 835, [], [((0.010, -0.01, 0.055), (0.15, -0.2, 1), 0.125, 0.026), ((-0.025, 0.015, 0.058), (-0.35, 0.35, 1), 0.105, 0.022), ((0.035, 0.040, 0.055), (0.5, 0.4, 1), 0.095, 0.020), ((0.0, 0.075, 0.066), (0.0, 0.9, 1), 0.085, 0.018), ((-0.03, -0.035, 0.050), (-0.4, -0.8, 1), 0.085, 0.018)]),
    'jd_head_veins': veins(HEAD, 13, 26, 805, lambda a, u: not (abs(a) < 1.22 and abs(u - EYES) < 0.13) and not TEMPLE.holds(a, u, 1.2)), 'jd_torso_veins': veins(TORSO, 18, 36, 816, lambda a, u: not (BREAST.holds(a, u, 1.36) or SPINE.holds(a, u, 1.36))), 'jd_hips_veins': veins(HIPS, 9, 20, 822),
    'jd_arm_veins': veins(ARM, 10, 16, 836), 'jd_fore_veins': veins(FORE, 10, 16, 837), 'jd_thigh_veins': veins(THIGH, 10, 16, 838), 'jd_calf_veins': veins(CALF, 10, 16, 839),
    'jd_jewel_a': jewel(806, 0.175, 0.026, HONEY), 'jd_jewel_b': jewel(807, 0.150, 0.023, SMOKE),
}

# Name: the shape, and how many files it is cut into. scripts/lib/aliens/jeodon.luau knows these names.
PARTS = {name: (large(make), 1) for name, make in body.items()}
PARTS.update({
    'jd_torso': (large(torso), 2),
    'jd_plate_a': (plate(901, 0.62, 0.68, 0.90, False), 1), 'jd_plate_b': (plate(902, 0.58, 0.62, 0.62, False), 1), 'jd_rim_a': (plate(901, 0.62, 0.68, 0.90, True), 1), 'jd_rim_b': (plate(902, 0.58, 0.62, 0.62, True), 1),
    # The powers: scripts/lib/aliens/jeodon_powers.luau.
    'jd_splinter_a': (splinter(911, 0.46, 0.030, HONEY), 1), 'jd_splinter_b': (splinter(912, 0.40, 0.027, SMOKE), 1), 'jd_glint': (spark(0.40, 0.014), 1), 'jd_glint_long': (spark(1.10, 0.020), 1),
    'jd_chip_a': (chip(913, 0.055, STONE), 1), 'jd_chip_b': (chip(914, 0.075, HONEY), 1), 'jd_chip_c': (chip(915, 0.060, SMOKE), 1),
    'jd_pane': (pane(False), 1), 'jd_pane_rim': (pane(True), 1), 'jd_wall_a': (wall(921), 1), 'jd_wall_b': (wall(922), 1), 'jd_wall_c': (wall(923), 1),
    'jd_spike_a': (spike(931, 1.50, 0.130), 1), 'jd_spike_b': (spike(932, 1.90, 0.155), 1), 'jd_spike_c': (spike(933, 2.40, 0.185), 1),
})

AMBER, LIGHT = (1.0, 0.42, 0.07), (1.0, 0.66, 0.26)
GLOWS = {'jd_eyes': (420.0, LIGHT), 'jd_heart': (300.0, AMBER), 'jd_glint': (380.0, LIGHT), 'jd_glint_long': (420.0, LIGHT), 'jd_pane_rim': (330.0, LIGHT), 'jd_rim_a': (330.0, AMBER), 'jd_rim_b': (330.0, AMBER)}
GLOWS.update({k: (360.0, AMBER) for k in PARTS if k.endswith('_veins')})
