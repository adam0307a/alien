"""KORZAN, the fire alien, as triangle meshes. Metres; made for a body 1.15 times human size (2.1 m).

Plates of black-blue volcanic glass with ember between them, a chest like an empty lantern with a flame in
it, a long fluted head with two upright slits for eyes, and a smoking mane from the nape down the back.

What glows is always a file of its own, black under its light. Axes: head, chest, hips and feet have +x
right, +y ahead, +z up; limbs go along +y from their upper joint, arms with +x ahead, legs with +z ahead.
One arm and one leg serve both sides.
"""
import numpy as np

import shapes
from shapes import Mesh, ball, curve, noise, shade, tube
from tiles import Hull, facing, plates, ribbon, ring_faces, shard, under

GLASS, EDGE, HOT, CHAR, SMOKE, BLACK = range(0, 96, 16)
STONE = (GLASS, EDGE, HOT)


def palette():
    return shapes.palette(((4, 5, 9), (46, 52, 84)), ((22, 25, 44), (134, 144, 204)), ((20, 9, 44), (138, 91, 255)),
                          ((7, 6, 10), (38, 32, 52)), ((10, 9, 16), (92, 80, 124)), ((0, 0, 0), (0, 0, 0)))


# --- the head: origin at the bottom of the skull ---

HEAD = Hull([(-0.165, 0.012, 0.018, 0.070), (-0.150, 0.030, 0.036, 0.062), (-0.10, 0.052, 0.066, 0.040), (-0.04, 0.068, 0.092, 0.014), (0.03, 0.078, 0.108, -0.004),
             (0.10, 0.080, 0.112, -0.022), (0.17, 0.073, 0.103, -0.044), (0.23, 0.058, 0.084, -0.068), (0.285, 0.036, 0.054, -0.092), (0.318, 0.012, 0.020, -0.108)], 'z', 0.92)
FLUTES = 13


def face_share(a, u):
    """1 in the smooth face, 0 where the flutes are."""
    a = np.abs((np.asarray(a) + np.pi) % (2 * np.pi) - np.pi)
    return np.clip((0.86 - a) / 0.22, 0, 1) * np.clip((0.60 - u) / 0.07, 0, 1)


def head_out(a, u):
    ridge = np.abs(np.sin(a * FLUTES / 2)) ** 0.7
    flute = 0.0190 * (ridge - 0.80) * np.clip(u / 0.12, 0, 1) * np.clip((1.02 - u) / 0.15, 0, 1)
    c = (np.asarray(a) + np.pi) % (2 * np.pi) - np.pi
    # The face: a keel down the middle, hollows for the eyes, and the brow over them.
    face = 0.010 * np.exp(-(c / 0.13) ** 2) - 0.017 * np.exp(-((np.abs(c) - 0.42) / 0.17) ** 2 - ((u - 0.46) / 0.13) ** 2) + 0.012 * np.exp(-((u - 0.615) / 0.030) ** 2) * (np.abs(c) < 1.0)
    share = face_share(a, u)
    return flute * (1 - share) + face * np.clip((1.05 - np.abs(c)) / 0.2, 0, 1) * np.clip((0.68 - u) / 0.04, 0, 1)


HEAD.bend = head_out


def head():
    m = Mesh(301)
    per = 4
    a = np.concatenate([(k + np.array((0.0, 0.16, 0.5, 0.84))) * 2 * np.pi / FLUTES for k in range(FLUTES)])
    u = np.concatenate([np.linspace(0, 0.30, 6)[:-1], np.linspace(0.30, 0.66, 10)[:-1], np.linspace(0.66, 1, 7)])
    rows, cols = len(u), len(a)
    aa, uu = np.tile(a, rows), np.repeat(u, cols)
    pos = HEAD.at(aa, uu)
    tri = ring_faces(cols, rows - 1)
    p = pos[tri]
    if (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) - pos.mean(0))).sum() < 0:
        tri = tri[:, ::-1]
    valley = np.tile(np.isin(np.arange(cols) % per, (0,)), rows) & (face_share(aa, uu) < 0.4)
    top = np.tile(np.arange(cols) % per == 2, rows)
    light = 0.36 + 0.14 * noise(pos, 6, 302) + 0.10 * noise(pos, 22, 303) + 0.16 * top
    colour = np.where(valley, shade(HOT, 0.10 + 0.10 * (uu > 0.62)), shade(GLASS, light))
    brow = np.exp(-((uu - 0.61) / 0.03) ** 2) * (face_share(aa, uu * 0.9) > 0.3)
    colour = np.where((brow > 0.6) & ~valley, shade(EDGE, 0.40), colour)
    m.add(pos, tri, colour)
    # Splinters: a comb back from the crown, cheeks, and the chin.
    for s in (-1, 1):
        shard(m, [(s * 0.058, 0.000, 0.10), (s * 0.090, -0.070, 0.165), (s * 0.098, -0.165, 0.245)], 0.019, 0.011, STONE, tone=0.42)
        shard(m, [(s * 0.052, 0.050, -0.065), (s * 0.074, 0.020, -0.055), (s * 0.090, -0.052, -0.020)], 0.020, 0.010, STONE, tone=0.38)
    shard(m, [(0, 0.075, -0.125), (0, 0.092, -0.165), (0, 0.090, -0.205)], 0.018, 0.012, STONE, up=(0, 1, 0), tone=0.42)
    # The neck, dark.
    pos, tri = tube(curve([(0, -0.035, -0.17), (0, -0.030, -0.10), (0, -0.02, -0.02)], 5), np.full(5, 0.047), np.full(5, 0.050), 10, up=(0, 1, 0))
    m.add(pos, tri, shade(CHAR, 0.4 + 0.3 * noise(pos, 12, 304)))
    return m


def eyes():
    """Two upright slits."""
    m = Mesh(305)
    for s in (-1, 1):
        t = np.linspace(-1, 1, 9)
        u = 0.462 + 0.092 * t
        wide = 0.105 * np.sqrt(np.clip(1 - t ** 2, 0.004, 1)) * np.interp(t, (-1, 0, 1), (0.75, 1.0, 1.15))
        middle = s * (0.40 + 0.035 * t)
        rows = [HEAD.at(middle + wide * k, u) + HEAD.out(middle + wide * k, u) * (0.0035 + 0.003 * (1 - abs(k))) for k in (-1, 0, 1)]
        pos = np.concatenate(rows)
        i = np.arange(8)
        tri = np.concatenate([np.concatenate([np.stack([r * 9 + i, r * 9 + i + 1, r * 9 + i + 10], 1), np.stack([r * 9 + i, r * 9 + i + 10, r * 9 + i + 9], 1)]) for r in (0, 1)])
        m.add(pos, facing(pos, tri, np.array((0, 1, 0))), BLACK)
    return m


def head_ember():
    """Glowing lines at the bottom of the flutes, over the top of the head."""
    m = Mesh(306)
    for k in range(FLUTES):
        a = k * 2 * np.pi / FLUTES
        c = (a + np.pi) % (2 * np.pi) - np.pi
        if abs(c) < 0.05:
            continue  # the middle of the brow stays whole
        u = np.linspace(0.68 if abs(c) < 1.0 else 0.30, 0.93, 8)
        wide = 0.0034 * np.sin(np.pi * np.linspace(0.08, 0.96, 8)) ** 0.6
        out = HEAD.out(np.full(8, a), u)
        line = HEAD.at(np.full(8, a), u) + out * 0.0058
        along = np.gradient(line, axis=0)
        side = np.cross(along, out)
        side /= np.linalg.norm(side, axis=1, keepdims=True)
        pos = np.concatenate([line - side * wide[:, None], line + side * wide[:, None]])
        i = np.arange(7)
        tri = np.concatenate([np.stack([i, i + 1, i + 9], 1), np.stack([i, i + 9, i + 8], 1)])
        m.add(pos, facing(pos, tri, out.mean(0)), BLACK)
    return m


# --- the chest: origin at the neck ---

CAGE_TOP, CAGE_LOW = -0.095, -0.345
YOKE = Hull([(0.050, 0.030, 0.034, -0.030), (0.035, 0.062, 0.052, -0.028), (0.000, 0.135, 0.078, -0.016), (-0.045, 0.188, 0.098, -0.006), (-0.085, 0.186, 0.108, 0.000), (-0.115, 0.160, 0.100, 0.002)], 'z', 0.86)
BACK = Hull([(-0.09, 0.165, 0.112, -0.002), (-0.18, 0.160, 0.122, 0.000), (-0.28, 0.140, 0.112, 0.000), (-0.37, 0.108, 0.088, 0.000)], 'z', 0.9)
WAIST = Hull([(-0.335, 0.112, 0.088, 0.000), (-0.39, 0.092, 0.074, 0.002), (-0.45, 0.084, 0.068, 0.002), (-0.53, 0.088, 0.070, 0.000)], 'z', 0.9)
behind = lambda a, u: abs(a) > 1.95


def rib(m, s, z, drop, wide, thick, reach):
    """A bar of the lantern: from the back round to the front, where it ends in a point."""
    a = np.linspace(2.35, reach, 12) * s
    u = np.clip((BACK.r[0, 0] - (z + drop * np.linspace(0, 1, 12) ** 1.5)) / BACK.long, 0, 1)
    c = BACK.at(a, u)
    c[:, 2] = z + drop * np.linspace(0, 1, 12) ** 1.5
    t = np.linspace(0, 1, 12)
    w = np.interp(t, (0, 0.2, 0.75, 1), (0.8, 1.0, 0.85, 0.10))
    pos, tri = tube(c, w * thick, w * wide, 6, up=(0, 0, 1), square=0.8)
    light = np.append(np.repeat(0.40 + 0.12 * np.sin(t * 9 + z * 40), 6), (0.3, 0.5)) + 0.18 * np.append(np.tile((0.2, 1, 0.3, -0.4, -1, -0.4), 12), (0, 0))
    colour = shade(GLASS, light)
    top = np.append(np.tile((False, True, False, False, False, False), 12), (False, True))
    m.add(pos, tri, np.where(top, shade(EDGE, 0.30), colour))


def chest():
    m = Mesh(311)
    plates(m, YOKE, 19, STONE, gap=0.0085, bevel=0.009, rise=0.010, stretch=0.75, step=0.055, tone=0.36)
    plates(m, BACK, 17, STONE, gap=0.0085, bevel=0.009, rise=0.010, stretch=1.0, step=0.055, tone=0.34, only=behind)
    plates(m, WAIST, 14, STONE, gap=0.0070, bevel=0.007, rise=0.007, stretch=0.9, step=0.05, tone=0.33)
    # The bars of the lantern.
    for s in (-1, 1):
        for k, z in enumerate((-0.125, -0.175, -0.225, -0.275, -0.322)):
            rib(m, s, z, -0.022 - 0.004 * k, 0.0125, 0.011, (0.20, 0.24, 0.30, 0.38, 0.50)[k])
        # Shoulders: splinters that sweep out and back, the outline of him.
        shard(m, [(s * 0.118, -0.006, -0.012), (s * 0.215, -0.030, 0.058), (s * 0.300, -0.085, 0.135)], 0.040, 0.019, STONE, tone=0.44)
        shard(m, [(s * 0.130, -0.040, -0.030), (s * 0.228, -0.085, 0.016), (s * 0.292, -0.160, 0.058)], 0.034, 0.016, STONE, tone=0.40)
        shard(m, [(s * 0.130, 0.028, -0.025), (s * 0.215, 0.036, 0.020), (s * 0.268, 0.010, 0.062)], 0.030, 0.015, STONE, tone=0.42)
    # A thin keel closes the lantern in front.
    pos, tri = tube(curve([(0, 0.104, -0.070), (0, 0.122, -0.12), (0, 0.112, -0.165)], 7), np.linspace(0.015, 0.003, 7), np.linspace(0.010, 0.003, 7), 5, up=(0, 1, 0))
    m.add(pos, tri, shade(EDGE, 0.25))
    # What is seen inside, behind the flame.
    under(m, BACK, 7, 18, shade(CHAR, 0.35), sink=0.030, only=lambda a, u: abs(a) > 1.7)
    a = np.linspace(1.75, 2 * np.pi - 1.75, 15)
    u = np.linspace(0, 1, 6)
    aa, uu = np.tile(a, 6), np.repeat(u, 15)
    pos = BACK.at(aa, uu) - BACK.out(aa, uu) * 0.034
    i, j = [q.ravel() for q in np.meshgrid(np.arange(5), np.arange(14), indexing='ij')]
    k = i * 15 + j
    tri = np.concatenate([np.stack([k, k + 1, k + 16], 1), np.stack([k, k + 16, k + 15], 1)])
    m.add(pos, facing(pos, tri, np.array((0, 1, 0))), shade(HOT, 0.12 + 0.25 * noise(pos, 9, 312)))
    # The bowl the flame stands in, and the roof over it.
    for z, up in ((CAGE_LOW - 0.004, 1), (CAGE_TOP - 0.004, -1)):
        n = 16
        t = np.arange(n) / n * 2 * np.pi
        q = np.stack([np.sin(t) * 0.112 * (1 if up > 0 else 1.35), np.cos(t) * 0.088 * (1 if up > 0 else 1.05), np.full(n, z)], 1)
        pos = np.concatenate([q, [(0, 0, z - 0.022 * up)]])
        tri = np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, n)], 1)
        m.add(pos, facing(pos, tri, np.array((0, 0, up))), shade(HOT, np.append(np.full(n, 0.10), 0.55)))
    return m


def chest_ember():
    m = Mesh(313)
    under(m, YOKE, 8, 20, BLACK, sink=0.004)
    under(m, BACK, 7, 20, BLACK, sink=0.004, only=lambda a, u: abs(a) > 1.95)
    under(m, WAIST, 6, 16, BLACK, sink=0.003)
    return m


# --- the hips: origin at the pelvis, 0.61 under the neck ---

HIPS = Hull([(0.165, 0.080, 0.064, 0.000), (0.10, 0.092, 0.074, 0.000), (0.03, 0.118, 0.090, -0.006), (-0.05, 0.128, 0.094, -0.010), (-0.11, 0.104, 0.082, -0.008), (-0.155, 0.040, 0.044, -0.004)], 'z', 0.9)


def hips():
    m = Mesh(321)
    plates(m, HIPS, 21, STONE, gap=0.0075, bevel=0.008, rise=0.008, stretch=0.95, step=0.05, tone=0.34)
    for s in (-1, 1):  # long splinters over the thighs
        shard(m, [(s * 0.112, 0.030, 0.055), (s * 0.150, 0.036, -0.040), (s * 0.158, 0.020, -0.170)], 0.036, 0.013, STONE, up=(s, 0.3, 0), tone=0.40)
        shard(m, [(s * 0.105, -0.040, 0.050), (s * 0.148, -0.058, -0.045), (s * 0.150, -0.085, -0.150)], 0.034, 0.012, STONE, up=(s, -0.4, 0), tone=0.36)
    shard(m, [(0, 0.082, 0.030), (0, 0.108, -0.070), (0, 0.092, -0.215)], 0.040, 0.012, STONE, up=(0, 1, 0), tone=0.42)
    shard(m, [(0, -0.088, 0.040), (0, -0.118, -0.060), (0, -0.112, -0.200)], 0.042, 0.012, STONE, up=(0, -1, 0), tone=0.36)
    return m


def hips_ember():
    m = Mesh(322)
    under(m, HIPS, 9, 18, BLACK, sink=0.003)
    return m


# --- limbs, along +y ---

ARM = Hull([(-0.045, 0.030, 0.030, 0), (-0.015, 0.047, 0.045, 0), (0.05, 0.052, 0.048, 0), (0.16, 0.046, 0.042, 0), (0.28, 0.039, 0.036, 0), (0.37, 0.036, 0.034, 0), (0.395, 0.024, 0.024, 0)], 'y')
FORE = Hull([(-0.035, 0.026, 0.026, 0), (0.0, 0.040, 0.038, 0), (0.07, 0.049, 0.043, 0), (0.17, 0.042, 0.037, 0), (0.27, 0.030, 0.029, 0), (0.335, 0.027, 0.027, 0)], 'y')
THIGH = Hull([(-0.05, 0.050, 0.055, 0), (0.0, 0.078, 0.082, 0), (0.09, 0.082, 0.088, 0.004), (0.24, 0.070, 0.076, 0.006), (0.40, 0.055, 0.058, 0.002), (0.52, 0.051, 0.055, 0), (0.565, 0.034, 0.036, 0)], 'y')
CALF = Hull([(-0.045, 0.034, 0.036, 0), (0.0, 0.050, 0.054, 0), (0.10, 0.055, 0.064, -0.012), (0.22, 0.046, 0.055, -0.010), (0.36, 0.033, 0.038, 0), (0.47, 0.030, 0.034, 0), (0.545, 0.030, 0.034, 0)], 'y')


def limb(hull, n, seed, **more):
    def make():
        m = Mesh(seed)
        plates(m, hull, n, STONE, **dict(dict(gap=0.0062, bevel=0.007, rise=0.007, stretch=2.1, step=0.05, tone=0.34, lean=0.25), **more))
        return m
    return make


def arm():
    m = limb(ARM, 15, 331)()
    shard(m, [(-0.030, 0.30, 0), (-0.062, 0.355, 0), (-0.120, 0.335, 0)], 0.018, 0.014, STONE, tone=0.42)  # the elbow, backwards
    return m


def fore():
    m = limb(FORE, 13, 332)()
    for s in (-1, 1):  # a blade on either side: one arm serves both sides
        shard(m, [(-0.012, 0.215, s * 0.026), (-0.022, 0.10, s * 0.054), (-0.050, -0.030, s * 0.074)], 0.022, 0.010, STONE, up=(0, 0, 1), tone=0.42)
    return m


def thigh():
    m = limb(THIGH, 19, 333, gap=0.0072, stretch=2.0)()
    shard(m, [(0, 0.43, 0.050), (0, 0.50, 0.086), (0, 0.455, 0.130)], 0.026, 0.014, STONE, up=(0, 0, 1), tone=0.42)  # the knee
    return m


def calf():
    m = limb(CALF, 15, 334)()
    shard(m, [(0, 0.055, 0.046), (0, 0.20, 0.062), (0, 0.43, 0.036)], 0.026, 0.014, STONE, up=(0, 0, 1), tone=0.44)  # the shin
    shard(m, [(0, 0.36, -0.030), (0, 0.30, -0.075), (0, 0.18, -0.135)], 0.016, 0.012, STONE, up=(1, 0, 0), tone=0.38)  # the heel, up and back
    return m


def ember(hull, rings, sides, seed):
    def make():
        m = Mesh(seed)
        under(m, hull, rings, sides, BLACK, sink=0.003, span=(0.03, 0.97))
        return m
    return make


def hand(side):
    """`side`: 1 right, -1 left. The palm looks along side * z, the thumb is at +x."""
    def make():
        m = Mesh(341 + side)
        palm = Hull([(-0.02, 0.026, 0.020, 0), (0.02, 0.036, 0.021, 0), (0.07, 0.042, 0.018, 0), (0.105, 0.036, 0.014, 0)], 'y', 0.85)
        under(m, palm, 6, 12, shade(CHAR, 0.5), sink=0.002)
        plates(m, palm, 9, STONE, gap=0.007, bevel=0.005, rise=0.005, deep=0.006, stretch=1.2, step=0.04, tone=0.36, span=(0.05, 0.98))
        for k, (x, long) in enumerate(((-0.030, 0.082), (-0.010, 0.100), (0.011, 0.104), (0.031, 0.090))):  # little finger to index
            root = np.array((x, 0.098, 0.0))
            bend = side * 0.018
            shard(m, [root - (0, 0.012, 0), root + (x * 0.10, long * 0.50, bend * 0.2), root + (x * 0.16, long, bend)], 0.0105, 0.0095, STONE, tone=0.42)
        shard(m, [(0.030, 0.020, 0), (0.062, 0.058, side * 0.012), (0.070, 0.105, side * 0.030)], 0.0125, 0.0105, STONE, tone=0.42)
        return m
    return make


def foot():
    m = Mesh(351)
    sole = Hull([(-0.075, 0.020, 0.030, -0.046), (-0.05, 0.034, 0.046, -0.034), (0.0, 0.037, 0.052, -0.026), (0.07, 0.039, 0.036, -0.043), (0.125, 0.040, 0.024, -0.055)], 'y', 0.75)
    under(m, sole, 7, 12, shade(CHAR, 0.45), sink=0.002)
    plates(m, sole, 13, STONE, gap=0.008, bevel=0.006, rise=0.0035, deep=0.007, stretch=1.2, step=0.045, tone=0.35)
    for x, out in ((-0.024, -0.010), (0.0, 0.0), (0.024, 0.010)):  # three long toes
        shard(m, [(x, 0.105, -0.052), (x + out, 0.165, -0.054), (x + out * 1.8, 0.232, -0.073)], 0.0165, 0.013, STONE, tone=0.43)
    shard(m, [(0, -0.055, -0.045), (0, -0.090, -0.050), (0, -0.128, -0.036)], 0.017, 0.012, STONE, tone=0.38)
    return m


# --- fire ---

def tongue(m, root, long, wide, lean, twist, seed, colour=BLACK, face=(1, 0, 0), n=8, sways=1.0):
    """One flame: from its root up, swaying, to a point."""
    rng = np.random.default_rng(seed)
    t = np.linspace(0, 1, 5)
    sway = np.cumsum(rng.normal(0, 0.10 * sways, (5, 2)), 0) * long * t[:, None]
    line = np.asarray(root) + np.stack([sway[:, 0] + lean[0] * t ** 1.5, sway[:, 1] + lean[1] * t ** 1.5, long * t], 1)
    s = np.linspace(0, 1, n)
    ribbon(m, line, wide * np.interp(s, (0, 0.22, 0.55, 0.85, 1), (0.55, 1.0, 0.72, 0.28, 0.02)), colour, face, twist)


def core():
    """The white heart of the flame in the chest. Origin in its middle."""
    m = Mesh(361)
    t = np.linspace(0, 1, 11)
    r = 0.036 * np.interp(t, (0, 0.10, 0.30, 0.60, 0.85, 1), (0.10, 0.75, 1.0, 0.62, 0.22, 0.01))
    c = np.stack([0.010 * np.sin(5 * t) * t, 0.006 * np.cos(4 * t) * t, -0.095 + 0.185 * t], 1)
    pos, tri = tube(c, r, r, 10, up=(0, 1, 0))
    m.add(pos, tri, BLACK)
    for k in range(5):
        a = k * 2 * np.pi / 5 + 0.4
        tongue(m, (0.020 * np.cos(a), 0.020 * np.sin(a), -0.080), 0.115 + 0.02 * (k % 2), 0.011, (0.010 * np.cos(a), 0.010 * np.sin(a)), 0.7, 362 + k, face=(-np.sin(a), np.cos(a), 0))
    return m


def flame(seed, n, radius, long):
    def make():
        m = Mesh(seed)
        for k in range(n):
            a = k * 2 * np.pi / n + m.rng.uniform(-0.25, 0.25)
            r = radius * m.rng.uniform(0.75, 1.15)
            size = long * m.rng.uniform(0.62, 1.0)
            tongue(m, (r * np.cos(a), r * np.sin(a) * 0.8, -0.112), size, 0.017 * m.rng.uniform(0.7, 1.2), (-0.35 * r * np.cos(a), -0.35 * r * np.sin(a)), m.rng.uniform(-1, 1), seed + k,
                   face=(-np.sin(a), np.cos(a), 0))
        return m
    return make


# --- the mane: tufts on the spine, origin at the root; they go back (-y) and up like flames do ---

def tuft(seed, n, long, wide, colour, spread, high):
    """`long`: how far they reach back, `high`: how far up they curl. Colour None: smoke."""
    def make():
        m = Mesh(seed)
        rng = m.rng
        for k in range(n):
            x = spread * (2 * (k + 0.5) / n - 1) + rng.uniform(-0.008, 0.008)
            size = long * rng.uniform(0.60, 1.05) * (1 - 0.35 * abs(x) / max(spread, 1e-6))
            lift = high * rng.uniform(0.55, 1.15)
            z = rng.uniform(-0.045, 0.045)
            line = [(x * 0.5, 0.020, z), (x * 0.9, -0.22 * size, z + 0.05 * lift), (x * 1.5 + rng.uniform(-0.02, 0.02), -0.62 * size, z + 0.42 * lift),
                    (x * 1.7 + rng.uniform(-0.035, 0.035), -0.86 * size, z + 0.88 * lift), (x * 1.6 + rng.uniform(-0.04, 0.04), -0.90 * size, z + 1.30 * lift)]
            s = np.linspace(0, 1, 10)
            w = wide * rng.uniform(0.7, 1.2) * np.interp(s, (0, 0.18, 0.5, 0.8, 1), (0.6, 1.0, 0.80, 0.38, 0.02))
            tone = BLACK if colour is None else shade(colour, np.interp(s, (0, 0.5, 1), (0.10, 0.36, 0.85)) + rng.uniform(-0.08, 0.08))
            # Edgewise to each other, so that some are broad from every side.
            a = rng.uniform(-0.9, 0.9)
            ribbon(m, line, w, tone, (np.cos(a), 0, np.sin(a)), rng.uniform(-0.8, 0.8))
        return m
    return make


# --- the plates of the shell he comes out of: origin in the middle, +y outwards, +z up ---

def plate(seed, wide, high, top, glow):
    """Glass with a hot rim behind it. `top`: how wide it is at its upper end."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        half = np.array([(-0.50, -0.42), (-0.18, -0.52), (0.28, -0.48), (0.50, -0.30), (0.50 * top, 0.36), (0.10, 0.54), (-0.50 * top, 0.44), (-0.52, 0.05)])
        rim = half * (1 + rng.uniform(-0.05, 0.05, (8, 1))) * (wide, high)
        rim = np.concatenate([rim[k] + (np.roll(rim, -1, 0)[k] - rim[k]) * np.linspace(0, 1, 3)[:-1, None] for k in range(8)])
        curl = lambda q, lift: np.stack([q[:, 0], lift - q[:, 0] ** 2 / (2 * 0.50), q[:, 1]], 1)  # bent round the body
        n = len(rim)
        ways = facing(curl(rim, 0), np.array([[0, 2, 4]]), np.array((0, 1.0, 0)))
        sign = 1 if (ways == [[0, 2, 4]]).all() else -1
        fan = lambda at: np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, at)], 1)[:, ::sign]
        if glow:  # a little larger, thin, both sides
            q = curl(rim * 1.045, -0.004)
            pos = np.vstack([q, curl(np.zeros((1, 2)), -0.004)])
            m.add(pos, fan(n), BLACK)
            pos = pos - (0, 0.004, 0)
            m.add(pos, fan(n)[:, ::-1], BLACK)
            return m
        # The glass is broken into three or four pieces, so that the heat shows through the cracks.
        middle = np.array((wide * 0.05, high * 0.06))
        cuts = (0, 5, 9, 13)
        for k in range(4):
            a, b = cuts[k], cuts[(k + 1) % 4]
            pick = [(a + i) % n for i in range((b - a) % n + 1)]
            piece = np.vstack([rim[pick], middle])
            c = piece.mean(0)
            piece = c + (piece - c) * (1 - 0.011 / np.linalg.norm(piece - c, axis=1, keepdims=True))
            inner = c + (piece - c) * 0.84
            w = len(piece)
            low, mid, high_ = curl(piece, 0.000), curl(piece, 0.006), curl(inner, 0.016)
            pos = np.concatenate([low, mid, high_])
            tri = ring_faces(w, 2)
            tri = facing(pos, tri[2 * w:], np.array((0, 1.0, 0)))
            wall = ring_faces(w, 1)
            wall = wall if (tri[0] == ring_faces(w, 2)[2 * w]).all() else wall[:, ::-1]
            m.add(pos, np.concatenate([wall, tri]), np.concatenate([shade(HOT, np.full(w, 0.6)), shade(HOT, np.full(w, 0.2)), shade(EDGE, np.full(w, 0.42))]))
            tilt = rng.uniform(-0.05, 0.05, 2)
            top_ = np.vstack([high_, curl(c[None], 0.018)])
            top_[:, 1] += (top_[:, [0, 2]] - (c[0], c[1])) @ tilt
            t = np.stack([np.arange(w), (np.arange(w) + 1) % w, np.full(w, w)], 1)
            m.add(top_, facing(top_, t, np.array((0, 1.0, 0))), shade(GLASS, 0.40 + rng.uniform(-0.1, 0.2) + 0.15 * noise(top_, 9, 7)))
        back = np.vstack([curl(rim * 0.97, -0.012), curl(np.zeros((1, 2)), -0.012)])
        m.add(back, fan(n)[:, ::-1], shade(CHAR, 0.5))
        return m
    return make


# --- what his powers throw about; origin in the middle ---

def lick(seed, n, long, wide):
    """A flame in flight: tongues that point where it goes, +z."""
    def make():
        m = Mesh(seed)
        for k in range(n):
            a = k * 2 * np.pi / n + m.rng.uniform(-0.4, 0.4)
            r = 0.16 * long * m.rng.uniform(0.2, 1.0)
            size = long * m.rng.uniform(0.55, 1.0)
            out = m.rng.uniform(-0.3, 1.3) * r
            tongue(m, (r * np.cos(a), r * np.sin(a), -long / 2 + m.rng.uniform(0, 0.15) * long), size, wide * m.rng.uniform(0.7, 1.2), (out * np.cos(a), out * np.sin(a)), m.rng.uniform(-1.2, 1.2), seed + k,
                   face=(-np.sin(a), np.cos(a), 0))
        return m
    return make


def fireball():
    """Flames that sweep back round the heart of it; it flies along +z."""
    m = Mesh(421)
    for k in range(15):
        a, r = k * 2.399, 0.17 + 0.07 * (k % 3) / 2
        long = m.rng.uniform(0.55, 1.05)
        c, s = np.cos(a), np.sin(a)
        line = [(0.45 * r * c, 0.45 * r * s, 0.20), (r * c, r * s, 0.06), (1.1 * r * c, 1.1 * r * s, -0.16), (0.7 * r * c + m.rng.uniform(-0.05, 0.05), 0.7 * r * s + m.rng.uniform(-0.05, 0.05), -0.55 * long), (0.3 * r * c, 0.3 * r * s, -long)]
        t = np.linspace(0, 1, 11)
        ribbon(m, line, 0.046 * m.rng.uniform(0.7, 1.25) * np.interp(t, (0, 0.2, 0.5, 0.8, 1), (0.10, 0.6, 1.0, 0.45, 0.02)), BLACK, (-s, c, 0), m.rng.uniform(-0.6, 0.6))
    return m


def fireheart():
    m = Mesh(422)
    pos, tri = ball((0, 0, 0.02), (0.130, 0.130, 0.140), 11, 14)
    m.add(pos, tri, BLACK)
    for k in range(6):
        a = k * 2 * np.pi / 6
        tongue(m, (0.085 * np.cos(a), 0.085 * np.sin(a), 0.0), -0.40 - 0.10 * (k % 2), 0.038, (-0.03 * np.cos(a), -0.03 * np.sin(a)), 0.6, 423 + k, face=(-np.sin(a), np.cos(a), 0))
    return m


def stream(seed, n, long, r0, r1, wide):
    """A piece of the jet: flames that go round and outwards along +z, from the radius r0 to r1."""
    def make():
        m = Mesh(seed)
        for k in range(n):
            a, begin = k * 2.399 + m.rng.uniform(-0.3, 0.3), m.rng.uniform(0, 0.45) * (k % 3 > 0)
            size, turn = m.rng.uniform(0.45, 1.0) * (1 - begin), m.rng.uniform(0.2, 0.9)
            t = np.linspace(begin, begin + size, 6)
            r = (r0 + (r1 - r0) * t) * m.rng.uniform(0.25, 1.0)
            b = a + turn * (t - begin)
            line = np.stack([r * np.cos(b), r * np.sin(b), long * (t - 0.5)], 1)
            s = np.linspace(0, 1, 11)
            w = wide * m.rng.uniform(0.7, 1.25) * np.interp(s, (0, 0.15, 0.55, 0.85, 1), (0.25, 0.8, 1.0, 0.45, 0.02)) * (0.6 + 0.8 * (r0 + (r1 - r0) * begin) / r1)
            ribbon(m, line, w, BLACK, (-np.sin(a), np.cos(a), 0), m.rng.uniform(-1.0, 1.0))
        return m
    return make


WALL = 1.7  # metres: a piece of the ring of fire is this wide


def wall(seed, n, low, high, wide):
    """A piece of the ring of fire: flames side by side along x, out of the ground at -0.7."""
    def make():
        m = Mesh(seed)
        for k in range(n):
            x = WALL * ((k + 0.5) / n - 0.5) + m.rng.uniform(-0.05, 0.05)
            a = m.rng.uniform(-0.8, 0.8)
            tongue(m, (x, m.rng.uniform(-0.13, 0.13), -0.7), m.rng.uniform(low, high), wide * m.rng.uniform(0.7, 1.25), (m.rng.uniform(-0.12, 0.12), m.rng.uniform(-0.08, 0.08)), m.rng.uniform(-1, 1), seed + k,
                   face=(np.cos(a), np.sin(a), 0), n=9, sways=1.9)
        return m
    return make


CRACK = 1.35  # metres: a piece of the rift is this long, along +y


def crack_line(seed):
    """Where the crack runs, the same for what glows and for the splinters beside it."""
    rng = np.random.default_rng(seed)
    y = np.linspace(-CRACK / 2, CRACK / 2, 9)
    x = rng.uniform(-0.11, 0.11, 9)
    x[[0, -1]] = 0  # so that one piece goes on in the next
    return np.stack([x, y, np.zeros(9)], 1), rng


def crack(seed):
    def make():
        m = Mesh(seed)
        line, rng = crack_line(seed)
        def strip(p, wide, high):
            """A low ridge, so that it is seen on rough ground."""
            along = np.gradient(p, axis=0)
            side = np.stack([along[:, 1], -along[:, 0], 0 * along[:, 0]], 1)
            side /= np.linalg.norm(side, axis=1, keepdims=True)
            n = len(p)
            pos = np.concatenate([p - side * wide[:, None] - (0, 0, 0.04), p + (0, 0, high), p + side * wide[:, None] - (0, 0, 0.04)])
            i = np.arange(n - 1)
            tri = np.concatenate([np.concatenate([np.stack([r * n + i, r * n + i + 1, r * n + i + n + 1], 1), np.stack([r * n + i, r * n + i + n + 1, r * n + i + n], 1)]) for r in (0, 1)])
            m.add(pos, facing(pos, tri, np.array((0, 0, 1.0))), BLACK)
        strip(line, np.concatenate([[0.11], rng.uniform(0.09, 0.20, 7), [0.11]]), 0.045)
        for k in range(5):  # branches
            at = line[rng.integers(1, 8)]
            s = 1 if k % 2 else -1
            way = np.array((s * rng.uniform(0.25, 0.62), rng.uniform(-0.05, 0.40), 0))
            t = np.linspace(0, 1, 5)
            p = at + way * t[:, None] + np.stack([rng.uniform(-0.04, 0.04, 5), rng.uniform(-0.05, 0.05, 5), 0 * t], 1) * (t > 0)[:, None]
            strip(p, np.linspace(0.055, 0.006, 5), 0.03)
        return m
    return make


def splinters(seed):
    """Glass that the crack has pushed up on both sides."""
    def make():
        m = Mesh(seed + 50)
        line, rng = crack_line(seed)
        for k in range(16):
            s = 1 if k % 2 else -1
            at = line[min(8, k // 2)] + (s * rng.uniform(0.15, 0.27), rng.uniform(-0.06, 0.06), -0.12)
            high, out = rng.uniform(0.16, 0.46) * (1.2 if k % 5 == 0 else 0.8), rng.uniform(0.08, 0.26)
            turn = rng.uniform(-0.12, 0.16)
            shard(m, [at, at + (s * out * 0.35, turn * 0.5, 0.12 + high * 0.5), at + (s * out, turn, 0.12 + high)], rng.uniform(0.05, 0.10), rng.uniform(0.025, 0.045), STONE, up=(s, 0.2, 0), tone=rng.uniform(0.34, 0.46))
        return m
    return make


# Name: the shape, and how many files it is cut into. scripts/lib/aliens/korzan.luau knows these names.
PARTS = {
    'kz_eyes': (eyes, 1), 'kz_core': (core, 1), 'kz_flame_a': (flame(371, 11, 0.050, 0.235), 1), 'kz_flame_b': (flame(391, 9, 0.034, 0.250), 1),
    'kz_head_ember': (head_ember, 1), 'kz_hips_ember': (hips_ember, 1), 'kz_chest_ember': (chest_ember, 1),
    'kz_arm_ember': (ember(ARM, 9, 10, 381), 1), 'kz_fore_ember': (ember(FORE, 8, 10, 382), 1), 'kz_thigh_ember': (ember(THIGH, 9, 12, 383), 1), 'kz_calf_ember': (ember(CALF, 9, 10, 384), 1),
    'kz_mane_a': (tuft(401, 15, 0.36, 0.021, None, 0.050, 0.26), 1), 'kz_mane_b': (tuft(402, 12, 0.29, 0.019, None, 0.045, 0.20), 1),
    'kz_smoke_a': (tuft(403, 17, 0.42, 0.024, SMOKE, 0.062, 0.31), 1), 'kz_smoke_b': (tuft(404, 14, 0.34, 0.022, SMOKE, 0.055, 0.24), 1),
    'kz_head': (head, 1), 'kz_chest': (chest, 3), 'kz_hips': (hips, 1), 'kz_arm': (arm, 1), 'kz_fore': (fore, 1), 'kz_hand_l': (hand(-1), 1), 'kz_hand_r': (hand(1), 1),
    'kz_thigh': (thigh, 1), 'kz_calf': (calf, 1), 'kz_foot': (foot, 1),
    'kz_plate_a': (plate(411, 0.56, 0.62, 0.92, False), 1), 'kz_plate_b': (plate(412, 0.52, 0.58, 0.55, False), 1),
    'kz_rim_a': (plate(411, 0.56, 0.62, 0.92, True), 1), 'kz_rim_b': (plate(412, 0.52, 0.58, 0.55, True), 1),
    # The powers: scripts/lib/aliens/korzan_powers.luau.
    'kz_spark_a': (lick(431, 4, 0.30, 0.030), 1), 'kz_spark_b': (lick(441, 6, 0.62, 0.060), 1), 'kz_spark_c': (lick(451, 8, 0.98, 0.100), 1),
    'kz_jet_a': (stream(461, 13, 1.7, 0.05, 0.20, 0.060), 1), 'kz_jet_b': (stream(462, 16, 2.4, 0.16, 0.42, 0.115), 1), 'kz_jet_c': (stream(463, 18, 3.0, 0.32, 0.72, 0.190), 1),
    'kz_jet_heart_a': (stream(464, 8, 1.6, 0.03, 0.09, 0.034), 1), 'kz_jet_heart_b': (stream(465, 9, 2.0, 0.07, 0.17, 0.055), 1),
    'kz_ball': (fireball, 1), 'kz_ball_heart': (fireheart, 1), 'kz_wall_a': (wall(471, 13, 0.75, 1.65, 0.125), 1), 'kz_wall_b': (wall(491, 13, 0.70, 1.55, 0.125), 1), 'kz_wall_heart': (wall(511, 13, 0.30, 0.80, 0.066), 1),
    'kz_crack_a': (crack(531), 1), 'kz_crack_b': (crack(532), 1), 'kz_splinters_a': (splinters(531), 1), 'kz_splinters_b': (splinters(532), 1),
}

VIOLET, HEART = (0.22, 0.055, 1.0), (1.0, 0.86, 0.66)
GLOWS = {'kz_eyes': (700.0, HEART), 'kz_core': (700.0, HEART), 'kz_flame_a': (420.0, VIOLET), 'kz_flame_b': (420.0, VIOLET)}
GLOWS.update({'kz_ball': (270.0, VIOLET), 'kz_ball_heart': (450.0, HEART), 'kz_jet_heart_a': (450.0, HEART), 'kz_jet_heart_b': (400.0, HEART), 'kz_wall_heart': (360.0, HEART), 'kz_crack_a': (290.0, VIOLET), 'kz_crack_b': (290.0, VIOLET)})
# Large flames give off less, or they would be white at night.
GLOWS.update({k: (260.0, VIOLET) for k in PARTS if k.startswith('kz_spark') or k in ('kz_wall_a', 'kz_wall_b', 'kz_jet_a', 'kz_jet_b', 'kz_jet_c')})
GLOWS.update({k: (380.0, VIOLET) for k in PARTS if k.endswith('_ember') or k.startswith(('kz_mane', 'kz_rim'))})
