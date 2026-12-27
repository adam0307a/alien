"""VELARA, the flyer, as triangle meshes. Metres, as large as she is: 1.9 m, five metres from wing tip to wing tip.

Between a ray and a moth at night: a slender dark body, a narrow face with two pearls for eyes, two feathered
feelers, a collar of pale fur; two broad wings, each one sheet of velvet with a comb along its edge; and a long thin
tail that ends in three sacs of silk. On the ground the wings hang from her back like a cloak.

Axes: head, chest and hips have +x right, +y ahead, +z up; limbs and the pieces of the tail go along +y from their
upper joint, arms with +x ahead, legs with +z ahead. A feeler stands up along +z and bends back. A piece of a wing
has its origin on its inner rib, over the shoulder: +x goes out (on the left side the piece lies towards -x), +y up
along her back, +z away from her back. scripts/lib/sail.luau knows how wide the pieces are.
"""
import numpy as np

import shapes
from izbar import locks, unit
from shapes import Mesh, ball, curve, noise, shade, smooth, tube
from sisvel import cloth, grid_faces, outwards, wave
from tiles import Hull, facing, under

# One long ramp from the dark of her body over coral to the pale of her wings, so that whatever lies between two
# colours is a colour of hers as well.
DEEP, MID, WARM, PEARL, SILK, NIGHT, CLAW, BLACK = range(0, 128, 16)

THIGH, CALF, BACK, UPPER, FORE = 0.47, 0.46, 0.50, 0.31, 0.30  # as in scripts/lib/aliens/velara.luau
WIDTHS = (0.40, 0.62, 0.72, 0.73)  # of the pieces of a wing: scripts/lib/sail.luau
LINK = 0.21  # metres of one piece of the tail


def palette():
    return shapes.palette(((20, 13, 24), (70, 49, 76)), ((76, 50, 76), (212, 84, 73)), ((216, 87, 74), (250, 228, 218)), ((150, 104, 126), (255, 240, 236)), ((150, 140, 146), (255, 252, 246)),
                          ((12, 8, 16), (86, 64, 94)), ((40, 26, 40), (170, 140, 150)), ((0, 0, 0), (0, 0, 0)))


def velvet(t):
    """A place on the long ramp: 0 dark, a half coral, 1 pale."""
    return DEEP + np.clip(np.rint(np.interp(t, (0, 0.25, 0.5, 1), (0, 15.5, 31.5, 47))), 0, 47).astype(int)


# --- the head: origin at the bottom of the skull ---

HEAD = Hull([(-0.045, 0.010, 0.012, 0.074), (-0.015, 0.024, 0.026, 0.066), (0.030, 0.038, 0.046, 0.050), (0.080, 0.050, 0.066, 0.032), (0.135, 0.060, 0.082, 0.014), (0.185, 0.057, 0.080, 0.000), (0.230, 0.040, 0.060, -0.012), (0.262, 0.010, 0.016, -0.020)], 'z', 0.94)
at_z = lambda z: (np.asarray(z, float) + 0.045) / 0.307
EYE = (1.02, 0.122)  # angle, height


def head():
    m = Mesh(4001)
    n, k = 27, 30
    u, a = np.meshgrid(np.linspace(0, 1, n), np.arange(k + 1) / k * 2 * np.pi, indexing='ij')
    s = (a + np.pi) % (2 * np.pi) - np.pi
    z = -0.045 + u * 0.307
    pos = HEAD.at(a, u)
    out = HEAD.out(a, u)
    # Hollows for the eyes, a ridge between them, cheeks that fall in towards the mouth.
    eye = np.exp(-(((np.abs(s) - EYE[0]) / 0.44) ** 2 + ((z - EYE[1]) / 0.040) ** 2))
    ridge = np.exp(-(s / 0.20) ** 2) * np.clip((z - 0.02) / 0.05, 0, 1)
    cheek = np.exp(-(((np.abs(s) - 0.95) / 0.40) ** 2 + ((z - 0.030) / 0.026) ** 2))
    lid = np.exp(-(((np.abs(s) - 0.92) / 0.50) ** 2 + ((z - EYE[1] - 0.046 + 0.02 * (np.abs(s) - 0.9)) / 0.014) ** 2))
    pos = pos + out * (-0.017 * eye + 0.010 * ridge - 0.010 * cheek + 0.013 * lid)[..., None]
    # Pale on the brow, a coral line from the eyes to the nape, dark cheeks.
    brow = np.exp(-(((np.abs(s) - 0.42) / 0.22) ** 2 + ((z - 0.176 - 0.05 * np.abs(s)) / 0.020) ** 2))
    line = np.exp(-(((z - 0.140 - 0.030 * (np.abs(s) - 1.4)) / 0.010) ** 2)) * (np.abs(s) > 1.42)
    chin = np.exp(-(s / 0.55) ** 2) * np.clip((0.060 - z) / 0.03, 0, 1)
    t = 0.17 + 0.08 * ridge + 0.05 * noise(pos.reshape(-1, 3), 9, 5).reshape(s.shape) + 0.80 * brow + 0.36 * line - 0.13 * eye + 0.10 * lid + 0.30 * chin
    p = pos.reshape(-1, 3)
    tri = outwards(p, grid_faces(n, k + 1), np.array((0, 0.02, 0.11)))
    m.add(p, tri, velvet(t).ravel())
    # Short fur over the crown and down the nape, a pale tuft between the feelers.
    locks(m, p, tri, 74, 0.050, 0.024, lambda q: np.stack([q[:, 0] * 3, -1.0 + 0 * q[:, 0], -0.4 + 0 * q[:, 0]], 1), lambda q, u_, more: velvet(0.14 + 0.24 * u_ + more), lift=0.20, where=lambda q: ((q[:, 1] < 0.030) & (q[:, 2] > 0.03)) * 1.0)
    locks(m, p, tri, 20, 0.062, 0.021, (0, 0.10, 1.0), lambda q, u_, more: velvet(0.42 + 0.55 * u_ + more), lift=0.30, where=lambda q: ((np.abs(q[:, 0]) < 0.020) & (q[:, 1] > 0.0) & (q[:, 2] > 0.19)) * 1.0)
    # A mouth part like that of a moth: a thin coil under the chin.
    q = np.linspace(0, 1, 30)
    r = 0.020 * (1 - 0.72 * q)
    w = 2 * np.pi * 1.9 * q
    coil = np.stack([0 * q, 0.080 + 0.012 - r * np.cos(w) + 0.006, -0.050 - 0.004 - r * np.sin(w)], 1)
    line = np.concatenate([[(0, 0.074, -0.020)], coil])
    thick = np.concatenate([[0.0060], 0.0052 * (1 - 0.65 * q)])
    p, f = tube(line, thick, thick, 6, up=(1, 0, 0))
    m.add(p, f, shade(CLAW, 0.62))
    return m


def eyes():
    """Two pearls."""
    m = Mesh(4002)
    for s in (-1, 1):
        a, u = s * EYE[0], at_z(EYE[1])
        c = HEAD.at(a, u) + HEAD.out(a, u) * -0.0125
        p, f = ball(c, (0.025, 0.030, 0.034), 13, 16)
        n = smooth(p, f)
        # Light from above, a rosy rim below, a glint.
        glint = np.exp(-(np.arccos(np.clip(n @ unit((s * 0.55, 0.70, 0.55)), -1, 1)) / 0.32) ** 2)
        m.add(p, f, shade(PEARL, 0.30 + 0.26 * n[:, 2] + 0.10 * np.sin(n[:, 1] * 6 + n[:, 2] * 4) + 0.75 * glint))
    return m


def feeler():
    """A feather: a bent quill with a comb on either side. Origin at its root, up along +z and back."""
    m = Mesh(4003)
    c = curve([(0, 0, 0), (0, 0.010, 0.10), (0, -0.010, 0.21), (0, -0.070, 0.32), (0, -0.165, 0.395), (0, -0.265, 0.420)], 27)
    t = np.linspace(0, 1, 27)
    r = 0.0070 * (1 - 0.80 * t)
    p, f = tube(c, r, r, 6, up=(1, 0, 0.1))
    m.add(p, f, velvet(np.append(np.repeat(0.30 + 0.30 * t, 6), (0.3, 0.6))))
    way = unit(np.gradient(c, axis=0))
    long = 0.088 * np.sin(np.pi * np.clip(0.10 + 0.86 * t, 0, 1)) ** 0.75
    for i in range(3, 27):
        for s in (-1, 1):
            side = unit(np.array((s * 1.0, 0, 0)) + way[i] * 0.62)
            up = np.cross(way[i], side)
            root, tip = c[i], c[i] + side * long[i] + up * 0.010 * s
            mid = root + side * long[i] * 0.55 + up * 0.012 * s
            w = way[i] * 0.0050
            q = np.array([root - w, root + w, mid + w * 0.9, mid - w * 0.9, tip])
            tri = np.array([(0, 1, 2), (0, 2, 3), (3, 2, 4)])
            tone = velvet((0.55, 0.55, 0.78, 0.78, 0.98))
            nor = smooth(q, tri)
            m.add(q + nor * 0.0009, tri, tone, nor)
            m.add(q - nor * 0.0009, tri[:, ::-1], tone, -nor)
    return m


# --- the body ---

TORSO = Hull([(0.060, 0.030, 0.034, -0.012), (0.026, 0.070, 0.062, -0.010), (-0.035, 0.122, 0.092, -0.004), (-0.105, 0.130, 0.108, 0.006), (-0.180, 0.112, 0.102, 0.008), (-0.260, 0.086, 0.080, 0.002), (-0.340, 0.070, 0.066, -0.004), (-0.430, 0.072, 0.066, -0.008), (-0.520, 0.078, 0.068, -0.008)], 'z', 0.96)


def skin(m, hull, n, k, tone, seed, wave=0.0):
    """A closed smooth body with colours from `tone(angle, u, places)`."""
    u, a = np.meshgrid(np.linspace(0, 1, n), np.arange(k + 1) / k * 2 * np.pi, indexing='ij')
    pos = hull.at(a, u)
    p = pos.reshape(-1, 3)
    if wave:
        p = p + hull.out(a, u).reshape(-1, 3) * (wave * noise(p, 4, seed))[:, None]
    s = (a + np.pi) % (2 * np.pi) - np.pi
    tri = outwards(p, grid_faces(n, k + 1), np.repeat(pos[:, :-1].mean(1), k + 1, 0))
    m.add(p, tri, velvet(tone(s, u, p).ravel()))
    # Its two ends.
    for ring_, i in ((pos[0, :-1], 0), (pos[-1, :-1], 1)):
        c = np.concatenate([ring_, ring_.mean(0, keepdims=True)])
        t = np.stack([np.arange(k), (np.arange(k) + 1) % k, np.full(k, k)], 1)
        m.add(c, facing(c, t, ring_.mean(0) - pos[n // 2, :-1].mean(0)), velvet(0.10))
    return p, tri


def torso():
    """Dark velvet; rings of coral round her waist, a pale leaf down the breast."""
    m = Mesh(4011)

    def tone(s, u, p):
        z = p[:, 2].reshape(s.shape)
        ring_ = np.clip(np.cos((z + 0.300) * 2 * np.pi / 0.058) * 3 - 2.0, 0, 1) * (z < -0.225)
        leaf = np.clip(1.4 - np.abs(s) / (0.62 * np.sin(np.pi * np.clip((-z - 0.030) / 0.215, 0, 1)) ** 0.8 + 1e-3), 0, 1) * (z < -0.03) * (z > -0.245)
        return 0.13 + 0.05 * noise(p, 6, 11).reshape(s.shape) + 0.40 * ring_ + 0.78 * np.minimum(1, leaf * 2.2)
    pos, tri = skin(m, TORSO, 40, 22, tone, 11, 0.002)
    dark = lambda p, t, more: velvet(0.10 + 0.16 * t + more)
    locks(m, pos, tri, 90, 0.045, 0.026, (0, 0, -1.0), dark, lift=0.14, where=lambda p: ((p[:, 1] < 0.02) & (p[:, 2] < 0.02)) * 1.0)
    return m


def mantle():
    """The collar of fur round her neck and over her shoulders, pale with coral roots."""
    m = Mesh(4012)
    hull = Hull([(0.085, 0.046, 0.050, -0.012), (0.045, 0.082, 0.078, -0.014), (-0.010, 0.142, 0.108, -0.010), (-0.065, 0.158, 0.122, -0.004), (-0.105, 0.140, 0.116, 0.000)], 'z', 0.96)
    u, a = np.meshgrid(np.linspace(0, 1, 9), np.arange(25) / 24 * 2 * np.pi, indexing='ij')
    pos = hull.at(a, u).reshape(-1, 3)
    tri = outwards(pos, grid_faces(9, 25), pos * (0, 0, 1) + (0, -0.008, 0))
    m.add(pos, tri, velvet(0.40 + 0.25 * u).ravel())
    flow = lambda p: np.stack([p[:, 0] * 5.0, p[:, 1] * 5.0, -0.75 - 1.2 * np.clip(-p[:, 2] / 0.1, 0, 1)], 1)
    pale = lambda p, t, more: velvet(np.where(t > 0.9, 0.98, 0.52 + 0.55 * t) + more)
    locks(m, pos, tri, 250, lambda p: 0.075 + 0.045 * np.clip((0.06 - p[:, 2]) / 0.12, 0, 1), 0.030, flow, pale, lift=0.34, wild=0.22)
    return m


HIPS = Hull([(0.100, 0.070, 0.062, -0.006), (0.045, 0.084, 0.074, -0.008), (-0.010, 0.098, 0.084, -0.012), (-0.065, 0.090, 0.078, -0.022), (-0.115, 0.055, 0.052, -0.034), (-0.150, 0.026, 0.028, -0.046)], 'z', 0.96)


def hips():
    m = Mesh(4013)

    def tone(s, u, p):
        z = p[:, 2].reshape(s.shape)
        ring_ = np.clip(np.cos((z - 0.040) * 2 * np.pi / 0.058) * 3 - 2.0, 0, 1) * (z > -0.02)
        return 0.13 + 0.05 * noise(p, 6, 12).reshape(s.shape) + 0.40 * ring_
    pos, tri = skin(m, HIPS, 24, 24, tone, 12, 0.002)
    locks(m, pos, tri, 46, 0.055, 0.028, (0, -0.2, -1.0), lambda p, t, more: velvet(0.12 + 0.26 * t + more), lift=0.18, where=lambda p: (p[:, 2] < 0.02) * 1.0)
    return m


# --- limbs, along +y ---

def limb(rows, seed, rings, sides, tone, fur=None):
    def make():
        m = Mesh(seed)
        hull = Hull(rows, 'y', 1.0)
        pos, tri = skin(m, hull, rings, sides, tone, seed, 0.0015)
        if fur:
            count, long, wide, flow, where, colour, lift = fur
            locks(m, pos, tri, count, long, wide, flow, colour, lift=lift, where=where)
        return m
    return make


def tones(low, high, rings=()):
    """From `low` at the upper joint to `high` at the end, with coral rings at these shares of the way."""
    def tone(s, u, p):
        t = low + (high - low) * u + 0.05 * noise(p, 7, 21).reshape(s.shape)
        for at in rings:
            t = t + 0.38 * np.exp(-((u - at) / 0.018) ** 2)
        return t
    return tone


arm = limb([(-0.045, 0.018, 0.020, 0), (-0.01, 0.040, 0.042, 0), (0.06, 0.038, 0.040, 0), (0.18, 0.029, 0.031, 0), (0.28, 0.026, 0.028, 0), (0.335, 0.014, 0.015, 0)], 4021, 20, 14, tones(0.12, 0.16, (0.52, 0.60)))
# A comb of pale fur along the back of the lower arm, like that on her wings.
fore = limb([(-0.030, 0.016, 0.018, 0), (0.0, 0.028, 0.029, 0), (0.07, 0.032, 0.031, 0), (0.18, 0.025, 0.024, 0), (0.27, 0.018, 0.018, 0), (0.315, 0.010, 0.011, 0)], 4022, 18, 14, tones(0.16, 0.12, (0.70,)),
            (70, 0.085, 0.022, (-0.75, 0.55, 0), lambda p: ((p[:, 0] < -0.010) & (p[:, 1] > 0.0) & (p[:, 1] < 0.24)) * 1.0, lambda p, t, more: velvet(0.45 + 0.52 * t + more), 0.30))
thigh = limb([(-0.070, 0.032, 0.040, -0.004), (-0.015, 0.064, 0.078, -0.006), (0.08, 0.066, 0.084, -0.006), (0.22, 0.050, 0.064, -0.002), (0.36, 0.039, 0.048, 0.003), (0.45, 0.036, 0.040, 0.004), (0.495, 0.018, 0.022, 0.003)], 4031, 24, 16, tones(0.12, 0.15, (0.66, 0.72)))
# Tufts below the knee, as moths have them on their legs.
calf = limb([(-0.045, 0.016, 0.022, 0.004), (-0.005, 0.036, 0.042, 0.004), (0.08, 0.038, 0.048, -0.006), (0.22, 0.028, 0.034, -0.004), (0.36, 0.020, 0.023, 0.002), (0.445, 0.020, 0.022, 0.002), (0.480, 0.011, 0.012, 0.002)], 4032, 24, 14, tones(0.14, 0.12),
            (105, lambda p: 0.075 + 0.055 * np.clip((p[:, 1] - 0.05) / 0.25, 0, 1), 0.026, (0, 1.0, -0.25), lambda p: ((p[:, 1] > 0.02) & (p[:, 1] < 0.33) & (p[:, 2] < 0.022)) * (0.4 + p[:, 1] * 3), lambda p, t, more: velvet(0.48 + 0.50 * t + more), 0.26))


def foot():
    """From the ankle: a slender sole and two long toes with claws. +y along the sole, +z up."""
    m = Mesh(4033)
    p, f = tube(curve([(0, -0.045, -0.050), (0, -0.010, -0.040), (0, 0.045, -0.055), (0, 0.105, -0.072)], 11), np.interp(np.linspace(0, 1, 11), (0, 0.3, 1), (0.016, 0.026, 0.026)), np.interp(np.linspace(0, 1, 11), (0, 0.3, 1), (0.024, 0.030, 0.016)), 12)
    m.add(p, f, velvet(0.13 + 0.04 * noise(p, 9, 3)))
    p, f = tube(np.array([(0, -0.008, 0.012), (0, -0.006, -0.020), (0, 0.0, -0.050)]), np.array((0.020, 0.024, 0.020)), np.array((0.020, 0.026, 0.022)), 10, up=(0, 1, 0))
    m.add(p, f, velvet(0.13))
    for s in (-1, 1):
        line = curve([(s * 0.012, 0.090, -0.072), (s * 0.026, 0.135, -0.070), (s * 0.032, 0.180, -0.080), (s * 0.030, 0.212, -0.094)], 11)
        r = np.interp(np.linspace(0, 1, 11), (0, 0.45, 0.7, 1), (0.015, 0.013, 0.009, 0.0008))
        p, f = tube(line, r, r, 8)
        t = np.append(np.repeat(np.linspace(0, 1, 11), 8), (0, 1))
        m.add(p, f, np.where(t > 0.62, shade(CLAW, 0.35 + 0.6 * t), velvet(0.13)))
    p, f = tube(curve([(0, -0.036, -0.058), (0, -0.066, -0.072), (0, -0.088, -0.094)], 7), 0.010 * np.array((1, 1, 0.9, 0.75, 0.55, 0.3, 0.05)), 0.010 * np.array((1, 1, 0.9, 0.75, 0.55, 0.3, 0.05)), 7)
    m.add(p, f, shade(CLAW, 0.5))
    return m


def hand(left):
    """Three long fingers and a thumb: +y along them, the thumb at +x. The left palm looks along -z, the right one along +z."""
    def make():
        m = Mesh(4023)
        pos, tri = shapes.body_part(m, [(-0.030, 0.010, 0.010, 0.009, 0), (0.0, 0.018, 0.014, 0.013, 0), (0.045, 0.028, 0.014, 0.014, 0), (0.082, 0.030, 0.011, 0.012, 0), (0.098, 0.022, 0.007, 0.008, 0)], 11, 12, 0.0006, 5, 0.92)
        m.add(pos, tri, velvet(0.13 + 0.04 * noise(pos, 9, 4)))
        for q, x in enumerate((-0.019, 0.0, 0.019)):
            long = (0.150, 0.168, 0.142)[q]
            line = curve([(x, 0.080, 0.001), (x * 1.3, 0.080 + long * 0.40, 0.006), (x * 1.5, 0.080 + long * 0.75, -0.012), (x * 1.4, 0.080 + long, -0.040)], 11)
            t = np.linspace(0, 1, 11)
            r = 0.0088 * np.interp(t, (0, 0.6, 0.8, 1), (1, 0.76, 0.52, 0.06)) * (1 + 0.20 * np.exp(-((t - 0.40) / 0.07) ** 2))
            p, f = tube(line, r, r, 7, up=(1, 0.1, 0.1))
            k = np.append(np.repeat(t, 7), (0, 1))
            m.add(p, f, np.where(k > 0.76, shade(CLAW, 0.7), velvet(0.14 + 0.05 * k)))
        line = curve([(-0.020, 0.020, -0.004), (-0.044, 0.052, -0.014), (-0.050, 0.090, -0.026), (-0.042, 0.122, -0.042)], 9)
        r = 0.0086 * np.array((1, 1, 0.95, 0.9, 0.8, 0.7, 0.55, 0.35, 0.06))
        p, f = tube(line, r, r, 7, up=(1, 0.1, 0.1))
        m.add(p, f, velvet(0.15))
        if left:
            m.pos = [p * (-1, 1, 1) for p in m.pos]
            m.nor = [p * (-1, 1, 1) for p in m.nor]
            m.tri = [t[:, ::-1] for t in m.tri]
        else:
            m.pos = [p * (-1, 1, -1) for p in m.pos]
            m.nor = [p * (-1, 1, -1) for p in m.nor]
        return m
    return make


# --- the tail: pieces along +y ---

def link(r, r2, seed):
    def make():
        m = Mesh(seed)
        n = 15
        t = np.linspace(0, 1, n)
        y = -0.012 + t * (LINK + 0.024)
        knot = 1 + 0.16 * np.cos(t * 4 * np.pi)
        w = (r + (r2 - r) * t) * knot
        w[[0, -1]] *= 0.55
        p, f = tube(np.stack([0 * t, y, 0 * t], 1), w, w, 10)
        k = np.append(np.repeat(t, 10), (0, 1))
        m.add(p, f, velvet(0.13 + 0.36 * np.clip(np.cos(k * 4 * np.pi) * 3 - 2, 0, 1)))
        return m
    return make


def sacs():
    """Three sacs of silk at the end of the tail, wound round with thread, and the spinneret between them."""
    m = Mesh(4045)
    for q in range(3):
        a = q * 2 * np.pi / 3 + 0.5
        side = np.array((np.cos(a), 0, np.sin(a)))
        line = curve([(0, -0.010, 0) + side * 0.004, (0, 0.045, 0) + side * 0.026, (0, 0.105, 0) + side * 0.032, (0, 0.165, 0) + side * 0.016], 15)
        t = np.linspace(0, 1, 15)
        w = 0.030 * np.sin(np.pi * np.clip(0.06 + 0.90 * t, 0, 1)) ** 0.62
        p, f = tube(line, w, w, 12, up=(0.1, 0, 1))
        band = 0.5 + 0.5 * np.sin(np.append(np.repeat(t * 46, 12), (0, 0)) + np.append(np.tile(np.arange(12) * np.pi / 3, 15), (0, 0)))
        m.add(p, f, shade(SILK, 0.52 + 0.42 * band))
    p, f = tube(curve([(0, 0.10, 0), (0, 0.17, 0), (0, 0.215, 0)], 7), 0.013 * np.array((1, 1, 0.95, 0.8, 0.6, 0.4, 0.08)), 0.013 * np.array((1, 1, 0.95, 0.8, 0.6, 0.4, 0.08)), 8)
    m.add(p, f, velvet(0.42))
    return m


# --- the wings ---

EDGES = np.concatenate([[0], np.cumsum(WIDTHS)])  # where the ribs are, metres from her back
SPAN = EDGES[-1]
_x = np.linspace(0, SPAN, 200)
_lead = np.interp(_x, curve([(0, 0.02), (0.40, 0.085), (0.95, 0.115), (1.50, 0.010), (2.05, -0.265), (SPAN, -0.72)], 200)[:, 0], curve([(0, 0.02), (0.40, 0.085), (0.95, 0.115), (1.50, 0.010), (2.05, -0.265), (SPAN, -0.72)], 200)[:, 1])
_trail = np.interp(_x, curve([(0, -0.90), (0.40, -1.20), (0.95, -1.245), (1.50, -1.060), (2.05, -0.930), (SPAN, -0.80)], 200)[:, 0], curve([(0, -0.90), (0.40, -1.20), (0.95, -1.245), (1.50, -1.060), (2.05, -0.930), (SPAN, -0.80)], 200)[:, 1])
lead = lambda x: np.interp(x, _x, _lead)
trail = lambda x: np.interp(x, _x, _trail)
# Rows of colour across the sheet, from its front edge to the comb: (share of the way, tone); two at nearly the same
# place make a hard edge. `sway`: how much a row waves.
ROWS = [(0.00, 0.10, 0), (0.05, 0.16, 0), (0.12, 0.44, 0), (0.20, 0.80, 0), (0.28, 0.95, 0), (0.36, 0.99, 0), (0.44, 0.96, 0), (0.52, 0.93, 0.6), (0.580, 0.88, 1), (0.586, 0.50, 1), (0.615, 0.46, 1), (0.645, 0.52, 1), (0.651, 0.92, 1),
        (0.70, 0.97, 1), (0.752, 0.94, 1), (0.758, 0.44, 1), (0.80, 0.34, 1), (0.845, 0.42, 1), (0.851, 0.16, 1), (0.880, 0.12, 0.8), (0.886, 0.86, 0.6), (0.92, 0.98, 0.4), (0.965, 0.92, 0.2), (0.971, 0.55, 0), (1.00, 0.48, 0)]
SPOT = ((1.36, -0.50, 0.150), (0.70, -0.42, 0.075))  # eyes on the wing: place, radius


def billow(x, v, i):
    """How far the sheet stands out between two ribs, and its small folds."""
    s = np.clip((x - EDGES[i]) / WIDTHS[i], 0, 1)
    return np.sin(np.pi * s) * (0.040 * np.sin(np.pi * np.clip(v, 0, 1)) ** 0.8 + 0.006 * np.sin(v * 5 + s * 9))


def wing(i, left):
    """Piece `i` of a wing, from one rib to the next."""
    def make():
        m = Mesh(4050 + i)
        a, b = EDGES[i], EDGES[i + 1]
        k = int(np.ceil((b - a) / 0.057)) + 1
        n = len(ROWS)
        x = np.linspace(a, b, k)
        x[-1] = min(x[-1], SPAN - 0.004)
        rows = np.array(ROWS)
        sway = 0.016 * np.sin(x * 2 * np.pi / 0.21) + 0.012 * np.sin(x * 2 * np.pi / 0.9)
        v = rows[:, 0:1] + rows[:, 2:3] * sway[None]
        top, low = lead(x), trail(x)
        xx = np.broadcast_to(x, v.shape)
        y = top + (low - top) * v
        # Dark where it grows from her back, and at the very tip.
        root = np.clip(1 - xx / 0.34, 0, 1) ** 1.3
        tip = np.clip((xx - 2.10) / 0.37, 0, 1)
        tone = rows[:, 1:2] * (1 - 0.86 * root) * (1 - 0.45 * tip) + 0.035 * noise(np.stack([xx, y, 0 * y], -1).reshape(-1, 3), 3, 7).reshape(v.shape)
        pos = np.stack([xx, y, billow(xx, v, i)], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 0, 1.0)))
        cloth(m, pos - (a, 0, 0), tri, velvet(tone).ravel(), velvet(tone * 0.96 + 0.01).ravel())
        at = lambda x_, v_, up=0.0: np.array((x_ - a, lead(x_) + (trail(x_) - lead(x_)) * v_, float(billow(x_, v_, i)) + up))
        # The comb.
        step = 0.050
        for q in np.arange(a + step / 2, b, step):
            q = min(q, SPAN - 0.03)
            e = 0.012
            edge = at(q + e, 1.0) - at(q - e, 1.0)
            out = unit(np.array((edge[1], -edge[0], 0)))
            along = unit(edge)
            long = 0.078 + 0.020 * np.sin(q * 11)
            r0 = at(q, 0.992)
            pts = np.array([r0 - along * 0.0150, r0 + along * 0.0150, r0 + out * long * 0.62 + along * 0.0125, r0 + out * long * 0.62 - along * 0.0125, r0 + out * long * 0.92 + along * 0.0065, r0 + out * long * 0.92 - along * 0.0065, r0 + out * long])
            f = facing(pts, np.array([(0, 1, 2), (0, 2, 3), (3, 2, 4), (3, 4, 5), (5, 4, 6)]), np.array((0, 0, 1.0)))
            c = velvet((0.48, 0.48, 0.60, 0.60, 0.88, 0.88, 0.98))
            cloth(m, pts, f, c, c, 0.0022)
        # Its ribs: the one it hangs from, and thin ones between.
        def rib(x0, x1, r, v1=1.0, dark=0.10):
            t = np.linspace(0, 1, 12)
            line = np.array([at(x0 + (x1 - x0) * q ** 1.4, 0.004 + (v1 - 0.004) * q) for q in t])
            w = r * (1 - 0.35 * t)
            p, f = tube(line, w, w * 0.9, 5, up=(0, 0, 1))
            m.add(p, f, velvet(np.append(np.repeat(dark + 0.26 * t, 5), (0.1, 0.4))))
        rib(a + (0.012 if i == 0 else 0), a + (0.012 if i == 0 else 0), 0.0125)
        for s in ((0.5,) if i == 0 else (0.33, 0.67)):
            rib(a + (b - a) * s * 0.92, a + (b - a) * s, 0.0088, 0.87, 0.18)
        # The strong front edge.
        q = np.linspace(a, min(b, SPAN - 0.004), 12)
        line = np.array([at(p_, 0.0) for p_ in q])
        w = np.interp(q, (0, 0.5, SPAN), (0.026, 0.024, 0.006))
        p, f = tube(line, w, w * 0.85, 7, up=(0, 0, 1))
        m.add(p, f, velvet(np.append(np.repeat(0.12 + 0.05 * np.sin(q * 40), 7), (0.1, 0.1))))
        # Eyes on it: rings of colour, on both sides.
        for x0, y0, r in SPOT:
            if not a < x0 < b:
                continue
            ring_ = np.arange(21) / 20 * 2 * np.pi
            stages = ((0.0, 0.05), (0.42, 0.10), (0.46, 0.98), (0.60, 1.0), (0.64, 0.50), (0.84, 0.46), (0.88, 0.10), (1.0, 0.06))
            grid, colours = [], []
            for share, t in stages:
                px, py = x0 + np.cos(ring_) * r * share * 1.12, y0 + np.sin(ring_) * r * share
                pv = (py - lead(px)) / (trail(px) - lead(px))
                grid.append(np.stack([px - a, py, billow(px, pv, i)], 1))
                colours.append(np.full(21, t))
            pos = np.concatenate(grid)
            tri = facing(pos, grid_faces(len(stages), 21), np.array((0, 0, 1.0)))
            cloth(m, pos, tri, velvet(np.concatenate(colours)), velvet(np.concatenate(colours)), 0.0060)
        if left:
            m.pos = [p * (-1, 1, 1) for p in m.pos]
            m.nor = [p * (-1, 1, 1) for p in m.nor]
            m.tri = [t[:, ::-1] for t in m.tri]
        return m
    return make


# --- the plates of the shell she comes out of: a cocoon; origin in the middle, +y outwards, +z up ---

def cocoon(seed, wide, high, turn, glow):
    """A piece of felted silk with a comb along its lower edge."""
    def make():
        m = Mesh(seed)
        n, k = 14, 17
        s, t = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide / 2 * np.interp(s, (0, 0.2, 0.5, 0.8, 1), (0.66, 0.95, 1.0, 0.94, 0.72))
        x = t * w + turn * np.sin(s * np.pi) * 0.5
        z = (0.5 - s) * high - 0.045 * s ** 3 * np.cos(t * np.pi / 2)
        y = -x ** 2 / (2 * 0.56) + 0.014 * np.sin(s * 9 + t * 3 + seed) * np.sin(np.pi * s)
        pos = np.stack([x, y, z], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 1.0, 0)))
        if glow:
            edge = ((np.abs(t) > 0.80) | (np.abs(2 * s - 1) > 0.86)).ravel()
            tri = tri[edge[tri].all(1)]
            used, tri = np.unique(tri, return_inverse=True)
            grown = pos[used] * (1.06, 1, 1.03) - (0, 0.014, 0)
            m.add(grown, tri.reshape(-1, 3), BLACK)
            m.add(grown - (0, 0.004, 0), tri.reshape(-1, 3)[:, ::-1], BLACK)
            return m
        band = np.exp(-((s - 0.72 - 0.03 * np.cos(t * 9)) / 0.05) ** 2)
        cloth(m, pos, tri, velvet(0.93 + 0.05 * np.sin(s * 40 + t * 5) - 0.46 * band).ravel(), velvet(0.20 + 0.25 * s).ravel(), 0.007)
        # Threads wound across it, and the comb.
        rng = np.random.default_rng(seed)
        g = pos.reshape(n, k, 3)
        for _ in range(7):
            i0, i1 = rng.uniform(1, n - 2, 2)
            j = np.arange(k)
            i = i0 + (i1 - i0) * j / (k - 1)
            lo = i.astype(int)
            line = g[lo, j] + (g[lo + 1, j] - g[lo, j]) * (i - lo)[:, None] + (0, 0.010, 0)
            r = np.full(k, 0.0042)
            p, f = tube(line, r, r, 4, up=(0, 1, 0.01))
            m.add(p, f, shade(SILK, 0.92))
        for j in range(1, k - 1):
            root = g[-1, j]
            q = np.array([root + (-0.012, 0, 0.004), root + (0.012, 0, 0.004), root + (0.009, 0.004, -0.050), root + (-0.009, 0.004, -0.050), root + (0, 0.005, -0.072)])
            cloth(m, q, facing(q, np.array([(0, 1, 2), (0, 2, 3), (3, 2, 4)]), np.array((0, 1.0, 0))), velvet((0.5, 0.5, 0.8, 0.8, 0.98)), velvet((0.3, 0.3, 0.4, 0.4, 0.5)), 0.004)
        return m
    return make


# --- what her powers use; origin in the middle ---

def thread(m, line, r, tone, sides=4):
    c = np.asarray(line, float)
    w = np.full(len(c), r) if np.isscalar(r) else np.asarray(r)
    way = c[-1] - c[0]
    p, f = tube(c, w, w, sides, up=(0.13, 0.21, 1.0) if abs(way[2]) < 0.9 * np.linalg.norm(way) + 1e-9 else (1.0, 0.2, 0.1))
    m.add(p, f, shade(SILK, tone))


def wad():
    """A ball of silk in flight, with loose ends that trail along -z."""
    m = Mesh(4071)
    p, f = ball((0, 0, 0), 0.085, 9, 13)
    m.add(p + smooth(p, f) * (0.010 * noise(p, 9, 2))[:, None], f, shade(SILK, 0.62 + 0.2 * noise(p, 14, 3)))
    rng = np.random.default_rng(3)
    for q in range(7):
        n = unit(rng.normal(size=3))
        side = unit(np.cross(n, (0.3, 0.5, 0.8)))
        a = np.arange(17) / 16 * 2 * np.pi
        thread(m, (side * np.cos(a)[:, None] + np.cross(n, side) * np.sin(a)[:, None]) * 0.097, 0.0052, 0.95)
    for q in range(5):
        a = q * 2 * np.pi / 5
        s = np.linspace(0, 1, 9)
        line = np.stack([np.cos(a + s) * 0.06 * (1 - 0.4 * s), np.sin(a + s) * 0.06 * (1 - 0.4 * s), -0.03 - s * (0.36 + 0.10 * (q % 2))], 1)
        thread(m, line, 0.0062 * (1 - 0.8 * s), 0.90)
    return m


def wrap(r, high, turns, seed):
    """Silk wound round somebody: a tube of slanting threads with a felt between them, open at both ends."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        n, k = 7, 17
        s, a = np.meshgrid(np.linspace(-0.5, 0.5, n), np.arange(k) / (k - 1) * 2 * np.pi, indexing='ij')
        rr = r * (1 + 0.05 * np.sin(3 * a + s * 6) - 0.25 * (2 * s) ** 4)
        pos = np.stack([rr * np.cos(a), rr * 0.82 * np.sin(a), s * high * 0.8], -1).reshape(-1, 3)
        tri = outwards(pos, grid_faces(n, k), pos * (0, 0, 1))
        # Not a closed one: here and there he is seen through it.
        hole = noise(pos[tri].mean(1), 3.0 / r * 0.25, seed) < 0.55
        used, small = np.unique(tri[hole], return_inverse=True)
        cloth(m, pos[used], small.reshape(-1, 3), shade(SILK, 0.70 + 0.2 * noise(pos[used], 9, 1)), shade(SILK, 0.35), 0.004)
        for q in range(turns):
            a = np.linspace(0, 2 * np.pi, 25) + rng.uniform(0, 6)
            z = (q + 0.5) / turns * high - high / 2 + rng.uniform(0.10, 0.22) * high * np.sin(a + rng.uniform(0, 6))
            rr = r * (1.05 - 0.22 * (2 * z / high) ** 4)
            thread(m, np.stack([rr * np.cos(a), rr * 0.82 * np.sin(a), z], 1), 0.0085, 0.95)
        return m
    return make


def splat(r, seed, arms=9):
    """Silk that has hit something flat: a clot with arms, lying in the plane of x and y."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        a = np.arange(24) / 24 * 2 * np.pi
        rim = r * 0.34 * (1 + 0.24 * np.sin(5 * a + seed) + 0.10 * np.sin(11 * a))
        pos = np.concatenate([np.stack([rim * np.cos(a), rim * np.sin(a), 0 * a - 0.006], 1), np.stack([rim * 0.6 * np.cos(a), rim * 0.6 * np.sin(a), 0 * a + 0.035 * r ** 0.5], 1), [(0, 0, 0.055 * r ** 0.5)]])
        i = np.arange(24)
        j = (i + 1) % 24
        tri = np.concatenate([np.stack([i, j, j + 24], 1), np.stack([i, j + 24, i + 24], 1), np.stack([i + 24, j + 24, 0 * i + 48], 1)])
        m.add(pos, facing(pos, tri, np.array((0, 0, 1.0))), shade(SILK, 0.72 + 0.2 * noise(pos, 8, 2)))
        for q in range(arms):
            way = q * 2 * np.pi / arms + rng.uniform(-0.2, 0.2)
            s = np.linspace(0.2, 1, 8)
            bow = rng.uniform(-0.25, 0.25)
            line = np.stack([r * s * np.cos(way + bow * s), r * s * np.sin(way + bow * s), 0.018 - 0.016 * s], 1)
            thread(m, line, 0.020 * (1.05 - 0.75 * s) * r ** 0.5, 0.92, 5)
        return m
    return make


RADIUS = 3.4  # metres of the web on the ground


def web():
    """A quarter of the sticky web: +x and +y are its two sides, it lies on z = 0."""
    m = Mesh(4081)
    rng = np.random.default_rng(8)
    spokes = 5
    at = lambda a, r: np.array((r * np.cos(a), r * np.sin(a), 0.030 + 0.010 * np.sin(r * 5 + a * 9)))
    for q in range(spokes):
        a = (q + 0.5) / spokes * np.pi / 2
        thread(m, [at(a + 0.02 * np.sin(k * 1.9), r) for k, r in enumerate(np.linspace(0.05, RADIUS * rng.uniform(0.90, 1.0), 10))], np.linspace(0.024, 0.011, 10), 0.95)
    for k, r in enumerate(np.linspace(0.38, RADIUS * 0.92, 10)):
        a = np.linspace(0, np.pi / 2, 16)
        sag = 1 - 0.075 * np.abs(np.sin(a * spokes)) ** 1.0
        thread(m, [at(x, r * (1 + 0.02 * np.sin(k * 2.2)) * y) for x, y in zip(a, sag)], 0.0115, 0.86, 3)
    # Clots where threads cross, and felt between some of them.
    for q in range(16):
        a, r = rng.uniform(0.05, np.pi / 2 - 0.05), RADIUS * rng.uniform(0.15, 0.9) ** 0.8
        p, f = ball(at(a, r), (rng.uniform(0.05, 0.12), rng.uniform(0.05, 0.12), 0.022), 4, 7)
        m.add(p, f, shade(SILK, 0.80))
    n, k = 7, 9
    r, a = np.meshgrid(np.linspace(0.0, RADIUS * 0.80, n), np.linspace(0, np.pi / 2, k), indexing='ij')
    pos = np.stack([r * np.cos(a), r * np.sin(a), 0 * r + 0.014], -1).reshape(-1, 3)
    tri = facing(pos, grid_faces(n, k), np.array((0, 0, 1.0)))
    keep = noise(pos[tri].mean(1), 0.35, 5) > 0.15
    used, small = np.unique(tri[keep], return_inverse=True)
    m.add(pos[used], small.reshape(-1, 3), shade(SILK, 0.40 + 0.1 * noise(pos[used], 2, 3)))
    return m


def dust(seed, r, count):
    """Scales from her wings, hanging in the air."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        c = rng.normal(size=(count, 3))
        c = c / np.linalg.norm(c, axis=1, keepdims=True) * (r * rng.uniform(0.05, 1, count) ** 0.45)[:, None]
        for p in c:
            x = unit(rng.normal(size=3))
            y = unit(np.cross(x, rng.normal(size=3)))
            w, h = rng.uniform(0.016, 0.030), rng.uniform(0.026, 0.050)
            q = np.array([p - y * h, p + x * w, p + y * h * 0.7 + x * w * 0.6, p + y * h, p + y * h * 0.7 - x * w * 0.6, p - x * w])
            tri = np.array([(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 5)])
            n = np.cross(x, y)
            t = velvet(rng.uniform(0.55, 1.0))
            m.add(q + n * 0.0012, facing(q, tri, n), t)
            m.add(q - n * 0.0012, facing(q, tri, -n), t)
        return m
    return make


PARTS = {'vl_head': (head, 1), 'vl_eyes': (eyes, 1), 'vl_feeler': (feeler, 1), 'vl_torso': (torso, 1), 'vl_mantle': (mantle, 1), 'vl_hips': (hips, 1),
         'vl_arm': (arm, 1), 'vl_fore': (fore, 1), 'vl_hand_l': (hand(True), 1), 'vl_hand_r': (hand(False), 1), 'vl_thigh': (thigh, 1), 'vl_calf': (calf, 1), 'vl_foot': (foot, 1),
         'vl_tail_a': (link(0.030, 0.024, 4041), 1), 'vl_tail_b': (link(0.024, 0.018, 4042), 1), 'vl_tail_c': (link(0.018, 0.013, 4043), 1), 'vl_sacs': (sacs, 1)}
for i_ in range(4):
    for side_ in 'lr':
        PARTS['vl_wing_%s%d' % (side_, i_ + 1)] = (wing(i_, side_ == 'l'), 1)
PARTS.update({
    'vl_plate_a': (cocoon(4061, 0.60, 0.78, 0.05, False), 1), 'vl_plate_b': (cocoon(4062, 0.58, 0.76, -0.06, False), 1), 'vl_rim_a': (cocoon(4061, 0.60, 0.78, 0.05, True), 1), 'vl_rim_b': (cocoon(4062, 0.58, 0.76, -0.06, True), 1),
    # The powers: scripts/lib/aliens/velara_powers.luau.
    'vl_silk': (wad, 1), 'vl_wrap_a': (wrap(0.27, 0.42, 7, 4072), 1), 'vl_wrap_b': (wrap(0.30, 0.55, 9, 4073), 1), 'vl_splat': (splat(0.75, 4074), 1), 'vl_web': (web, 1),
    'vl_gust_a': (wave(1.1, 1.00, 0.030, 4082), 1), 'vl_gust_b': (wave(2.6, 0.95, 0.050, 4083), 1), 'vl_gust_c': (wave(5.0, 0.72, 0.070, 4084), 1),
    'vl_dust_a': (dust(4085, 0.75, 90), 1), 'vl_dust_b': (dust(4086, 1.05, 110), 1),
})

ROSE, SILVER = (1.0, 0.34, 0.24), (1.0, 0.82, 0.74)
GLOWS = {'vl_eyes': (16.0, SILVER), 'vl_rim_a': (330.0, ROSE), 'vl_rim_b': (330.0, ROSE), 'vl_gust_a': (70.0, SILVER), 'vl_gust_b': (55.0, SILVER), 'vl_gust_c': (45.0, SILVER), 'vl_dust_a': (26.0, SILVER), 'vl_dust_b': (26.0, SILVER)}
