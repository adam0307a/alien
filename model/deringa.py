"""DERINGA, the one from the water, as triangle meshes. Metres, as large as she is: 2.2 m.

Between an armoured fish of long ago and a mantis shrimp: a broad skull of thick plates with a sharp edge of bone
instead of teeth, a lower jaw on a hinge that shoots forward, plates in layers on the breast like roof tiles, a coral
belly, paddles folded along the lower arms, and pale lines between the plates. On land two legs; in the water they
close to one tail of armoured rings with a fan at its end.

Axes: skull, breast and hips have +x right, +y ahead, +z up; limbs and the rings of the tail go along +y from their
upper joint, arms with +x ahead, legs with +z ahead. The jaw has its origin on its hinge. A paddle has its origin at
the wrist and lies folded back along -y; +z is its outer side. What the powers use has its origin in its middle.
scripts/lib/aliens/deringa.luau puts them together and knows how long they are.
"""
import numpy as np

import shapes
from izbar import unit
from shapes import Mesh, ball, curve, noise, shade, smooth, tube
from sisvel import cloth, grid_faces, outwards
from tiles import Hull, facing, plates, under

ARMOUR, LINE, CORAL, BONE, FOAM, NIGHT, DEEP, BLACK = range(0, 128, 16)

THIGH, CALF, BACK, UPPER, FORE = 0.52, 0.50, 0.58, 0.36, 0.34  # as in scripts/lib/aliens/deringa.luau
RING = 0.27  # metres of one ring of the tail


def palette():
    return shapes.palette(((6, 24, 32), (44, 124, 146)), ((60, 140, 138), (214, 252, 242)), ((116, 44, 38), (250, 156, 122)), ((132, 126, 104), (246, 240, 218)),
                          ((60, 150, 164), (246, 255, 255)), ((3, 10, 15), (16, 46, 58)), ((6, 44, 62), (60, 164, 178)), ((0, 0, 0), (0, 0, 0)))


def skin(m, hull, n, k, colour, seed, wave_=0.0, ends=True):
    """A closed smooth body with palette places from `colour(angle, u, places)`."""
    u, a = np.meshgrid(np.linspace(0, 1, n), np.arange(k + 1) / k * 2 * np.pi, indexing='ij')
    pos = hull.at(a, u)
    p = pos.reshape(-1, 3)
    if wave_:
        p = p + hull.out(a, u).reshape(-1, 3) * (wave_ * noise(p, 4, seed))[:, None]
    s = (a + np.pi) % (2 * np.pi) - np.pi
    tri = outwards(p, grid_faces(n, k + 1), np.repeat(pos[:, :-1].mean(1), k + 1, 0))
    m.add(p, tri, np.asarray(colour(s, u, p)).ravel())
    if ends:
        for ring_, i in ((pos[0, :-1], 0), (pos[-1, :-1], 1)):
            c = np.concatenate([ring_, ring_.mean(0, keepdims=True)])
            t = np.stack([np.arange(k), (np.arange(k) + 1) % k, np.full(k, k)], 1)
            m.add(c, facing(c, t, ring_.mean(0) - pos[n // 2, :-1].mean(0)), shade(NIGHT, 0.5))


def tile(m, hull, u0, u1, a0, a1, lift=(0.004, 0.030), k=15, thick=0.014, light=0.45, tip=0.10, line=True, rough=0.05, seed=1):
    """A plate that lies on the body like a roof tile: from `u0`, where it goes under the one before, to `u1`, where it
    stands off; its free edge bends out in the middle by `tip` of the way and has a pale line along it."""
    t = np.linspace(-1, 1, k)
    rows = ((0.0, 0.0), (0.35, 0.45), (0.72, 0.80), (0.90, 0.97), (0.955, 1.0), (1.0, 0.96))
    a = a0 + (a1 - a0) * (t + 1) / 2
    end = u1 + (u1 - u0) * tip * (1 - t ** 2)
    grid = []
    for s, w in rows:
        u = u0 + (end - u0) * s
        side = np.clip((1 - np.abs(t)) / 0.16, 0, 1) ** 0.6  # it goes down to the body at its sides
        grid.append(hull.at(a, u) + hull.out(a, u) * ((lift[0] + (lift[1] - lift[0]) * w) * (0.30 + 0.70 * side) + thick * 0)[:, None])
    pos = np.concatenate(grid)
    n = len(rows)
    way = hull.out(np.array([(a0 + a1) / 2]), np.array([(u0 + u1) / 2]))[0]
    tri = facing(pos, grid_faces(n, k), way)
    s = np.repeat([r[0] for r in rows], k)
    grain = noise(pos, 7, seed) * 0.6 + noise(pos, 19, seed + 1) * 0.4
    tone = light - 0.20 * (1 - s) + 0.16 * s + rough * 2.2 * grain
    colour = shade(ARMOUR, tone)
    if line:
        colour = np.where((s > 0.93) & (s < 0.99), shade(LINE, 0.62 + 0.25 * grain), colour)
    m.add(pos, tri, colour)
    # The thickness of its edge, and a dark underside.
    edge = grid[-1]
    low = hull.at(a, end) + hull.out(a, end) * -0.004
    wall = np.concatenate([edge, low])
    i = np.arange(k - 1)
    f = np.concatenate([np.stack([i, i + 1, i + k + 1], 1), np.stack([i, i + k + 1, i + k], 1)])
    along = hull.at((a0 + a1) / 2, min(1, u1)) - hull.at((a0 + a1) / 2, u0)
    m.add(wall, facing(wall, f, along), np.concatenate([shade(ARMOUR, np.full(k, 0.30)), shade(NIGHT, np.full(k, 0.2))]))


# --- the skull: origin at the neck ---

SKULL = [(-0.060, 0.090, 0.096, -0.020), (0.000, 0.132, 0.150, -0.004), (0.070, 0.158, 0.200, 0.030), (0.140, 0.170, 0.226, 0.052), (0.215, 0.164, 0.222, 0.050), (0.290, 0.136, 0.184, 0.022), (0.350, 0.092, 0.126, -0.016), (0.388, 0.040, 0.058, -0.044), (0.400, 0.004, 0.006, -0.052)]
z_of = lambda u: -0.060 + 0.460 * np.asarray(u)
u_of = lambda z: (np.asarray(z) + 0.060) / 0.460
MOUTH = (1.12, 0.118)  # how far round it is open, radians, and how high the edge of the upper jaw is


def gape(a, u):
    """The skull falls in where the lower jaw goes."""
    s = (np.asarray(a) + np.pi) % (2 * np.pi) - np.pi
    z = z_of(u)
    open_ = np.clip((MOUTH[0] + 0.10 - np.abs(s)) / 0.12, 0, 1) * np.clip((MOUTH[1] + 0.020 * np.abs(s) - z) / 0.016, 0, 1)
    return -0.075 * open_


HEAD = Hull(SKULL, 'z', 0.94, gape)
CAP = Hull(SKULL, 'z', 0.94)


def skull():
    """Thick plates grown together, pale in the seams; the mouth is coral and dark."""
    m = Mesh(5001)

    def colour(s, u, p):
        z = z_of(u)
        inside = (np.abs(s) < MOUTH[0] + 0.03) & (z < MOUTH[1] - 0.004)
        seam = shade(LINE, 0.34 + 0.12 * noise(p, 9, 2).reshape(s.shape))
        return np.where(inside, np.where(z < MOUTH[1] - 0.05, shade(NIGHT, 0.3), shade(CORAL, 0.42)), seam)
    skin(m, HEAD, 21, 24, colour, 1)
    # The big plates of the skull roof.
    plates(m, CAP, 19, (ARMOUR, ARMOUR + 5, ARMOUR), gap=0.011, bevel=0.009, rise=0.014, deep=0.004, flat=0.25, stretch=1.0, step=0.085, tone=0.42, span=(u_of(MOUTH[1] + 0.005), 0.985), calm=6)
    plates(m, CAP, 11, (ARMOUR, ARMOUR + 5, ARMOUR), gap=0.011, bevel=0.009, rise=0.012, deep=0.004, flat=0.25, stretch=0.8, step=0.085, tone=0.36, span=(0.05, u_of(MOUTH[1] + 0.003)), only=lambda s, u: abs(s) > MOUTH[0] + 0.20, calm=6)
    # The edge of bone along the upper jaw, with two fangs that go past the lower ones.
    a = np.linspace(-MOUTH[0] + 0.02, MOUTH[0] - 0.02, 23)
    zz = MOUTH[1] + 0.020 * np.abs(a)
    fang = np.exp(-((np.abs(a) - 0.30) / 0.075) ** 2)
    deep = 0.022 + 0.052 * fang + 0.010 * np.abs(np.sin(a * 11))
    outer = CAP.at(a, u_of(zz + 0.022)) + CAP.out(a, u_of(zz + 0.022)) * 0.010
    mid = CAP.at(a, u_of(zz)) + CAP.out(a, u_of(zz)) * 0.012
    low = CAP.at(a, u_of(zz)) - CAP.out(a, u_of(zz)) * 0.006 - np.stack([0 * a, 0 * a, deep], 1)
    inner = CAP.at(a, u_of(zz)) - CAP.out(a, u_of(zz)) * 0.024
    pos = np.concatenate([outer, mid, low, inner])
    c = np.repeat((0.42, 0.72, 0.98, 0.35), len(a))
    m.add(pos, outwards(pos, grid_faces(4, len(a)), np.tile(CAP.at(a, u_of(zz)) - CAP.out(a, u_of(zz)) * 0.006, (4, 1)) - (0, 0, 0.004)), shade(BONE, c))
    return m


EYE = (0.98, 0.205)  # angle, height


def eyes():
    """Two round eyes with an upright slit, and the lines along her cheeks that glow."""
    m = Mesh(5002)
    for s in (-1, 1):
        c, out = CAP.at(s * EYE[0], u_of(EYE[1])), CAP.out(s * EYE[0], u_of(EYE[1]))
        p, f = ball(c + out * 0.006, 0.043, 10, 14)
        d = unit(p - c - out * 0.006)
        ahead = unit(out + (0, 0.55, 0))
        x = unit(np.cross((0, 0, 1.0), ahead))
        slit = np.exp(-((d @ x) / 0.16) ** 2 - ((d @ np.cross(ahead, x)) / 0.80) ** 2) * (d @ ahead > 0)
        m.add(p, f, np.where(slit > 0.45, BLACK, shade(LINE, 0.55 + 0.40 * (d @ ahead))))
    return m


def jaw():
    """The lower jaw: a horseshoe of armour with an edge of bone and two fangs, the floor of the mouth in it. +y ahead."""
    m = Mesh(5003)
    k = 31
    w = np.linspace(-1, 1, k)
    a = w * np.pi / 2
    line = np.stack([0.150 * np.sign(a) * np.abs(np.sin(a)) ** 0.80, -0.010 + 0.292 * np.cos(a) ** 0.72, 0.004 - 0.030 * np.cos(a) - 0.020 * np.cos(a) ** 6], 1)
    out = unit_rows(np.stack([line[:, 0] * 2.4, np.maximum(line[:, 1], 0.02) * np.cos(a) + 0.02, 0 * a], 1))
    grow = 0.55 + 0.45 * np.cos(a) ** 0.5
    fang = np.exp(-((np.abs(w) - 0.13) / 0.045) ** 2)
    up = np.array((0, 0, 1.0))
    rows = [(-0.050, -0.062, 0.30), (-0.004, -0.064, 0.36), (0.020, -0.040, 0.50), (0.026, -0.005, 0.55), (0.018, 0.022, 0.62), (0.010, 0.026, 0.40)]
    grid = [line + out * o * grow[:, None] + up * (z * grow)[:, None] for o, z, _ in rows]
    pos = np.concatenate(grid)
    tone = np.repeat([r[2] for r in rows], k) + 0.10 * noise(pos, 8, 3) - 0.16 * np.clip(np.cos(np.tile(w, len(rows)) * 21) * 6 - 5, 0, 1)
    colour = np.where(np.repeat(np.arange(len(rows)), k) == 4, shade(LINE, 0.55), shade(ARMOUR, tone))
    m.add(pos, outwards(pos, grid_faces(len(rows), k), np.tile(line - out * 0.030 + up * 0.0, (len(rows), 1))), colour)
    # Bone.
    high = (0.020 + 0.066 * fang + 0.009 * np.abs(np.sin(w * 17))) * np.clip((1.02 - np.abs(w)) / 0.15, 0, 1)
    bone = [line + out * 0.012 + up * 0.016, line + out * 0.004 + up * (0.026 + high)[:, None], line - out * 0.010 + up * 0.014]
    pos = np.concatenate(bone)
    m.add(pos, outwards(pos, grid_faces(3, k), np.tile(line + up * 0.012, (3, 1))), shade(BONE, np.repeat((0.60, 0.98, 0.40), k)))
    # What is in it: coral, dark behind, and a tongue plate.
    inner = line - out * 0.012 + up * 0.012
    half = k // 2
    sheet = np.concatenate([inner * (1, 1, 1), inner * (0.62, 0.80, 0) + (0, 0, -0.030), inner * (0.02, 0.45, 0) + (0, 0, -0.022)])
    tri = facing(sheet, grid_faces(3, k), up)
    m.add(sheet, tri, shade(CORAL, np.repeat((0.35, 0.55, 0.22), k)))
    below = np.concatenate([line - out * 0.040 * grow[:, None] - up * (0.060 * grow)[:, None], line * (0.02, 0.45, 0) + (0, 0, -0.058)])
    m.add(below, facing(below, grid_faces(2, k), -up), shade(CORAL, np.repeat((0.40, 0.62), k)))
    return m


def unit_rows(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)


def crest():
    """A low fin of rays from the brow to the nape, and the rings round her eyes. Same axes as the skull."""
    m = fin([(0.128, 0.335), (0.040, 0.385), (-0.050, 0.390), (-0.125, 0.335), (-0.165, 0.250), (-0.170, 0.160)], (0.030, 0.090, 0.125, 0.130, 0.105, 0.050), (0, -0.62, 0.78), 5004, 17)
    # The rings of small plates round the eyes.
    for s in (-1, 1):
        c, out = CAP.at(s * EYE[0], u_of(EYE[1])), CAP.out(s * EYE[0], u_of(EYE[1]))
        x = unit(np.cross((0, 0, 1.0), out))
        y = np.cross(out, x)
        for r, w, up_, tone in ((0.050, 0.014, 0.018, 0.60), (0.066, 0.012, 0.010, 0.34)):
            w_ = np.arange(17) / 16 * 2 * np.pi
            line = c + out * up_ + (np.cos(w_)[:, None] * x + np.sin(w_)[:, None] * y) * r
            p, f = tube(line, np.full(17, w), np.full(17, w * 0.8), 6, up=out)
            q = np.append(np.repeat(w_, 6), (0, 0))
            m.add(p, f, shade(ARMOUR, tone + 0.10 * np.cos(q * 8)))
    return m


def fin(roots, high, lean, seed, rays):
    """A sheet between rays, standing on a line in the y-z plane; coral at its root, pale at its edge."""
    m = Mesh(seed)
    line = curve([(0, y, z) for y, z in roots], rays)
    h = np.interp(np.linspace(0, 1, rays), np.linspace(0, 1, len(high)), high)
    along = np.gradient(line, axis=0)
    out = unit_rows(np.stack([0 * h, -along[:, 2], along[:, 1]], 1))
    out = np.where((out @ np.asarray(lean, float))[:, None] < 0, -out, out)
    out = unit_rows(out + np.asarray(lean, float) * 0.8)
    tooth = 1 - 0.13 * (np.arange(rays) % 2)
    s = np.array((0.0, 0.35, 0.72, 1.0))
    pos = np.concatenate([line - out * 0.012 + out * (h * tooth * q)[:, None] + (0.006 * q * np.sin(np.arange(rays) * 2.0))[:, None] * (1, 0, 0) for q in s])
    tri = facing(pos, grid_faces(4, rays), np.array((1.0, 0, 0)))
    c = np.concatenate([shade(CORAL, np.full(rays, 0.35)), shade(CORAL, np.full(rays, 0.62)), shade(CORAL, np.full(rays, 0.92)), shade(LINE, np.full(rays, 0.85))])
    cloth(m, pos, tri, c, c, 0.003)
    for i in range(0, rays, 2):
        q = np.linspace(0, 1.04, 5)
        ray = line[i] - out[i] * 0.012 + out[i] * (h[i] * q)[:, None]
        r = 0.0070 * (1 - 0.75 * q)
        p, f = tube(ray, r, r, 5, up=(1, 0, 0.01))
        m.add(p, f, shade(ARMOUR, 0.30 + 0.35 * np.append(np.repeat(q, 5), (0, 1))))
    return m


# --- the breast: origin at the neck ---

TORSO = Hull([(0.070, 0.066, 0.074, -0.022), (0.030, 0.130, 0.116, -0.018), (-0.040, 0.212, 0.158, -0.006), (-0.120, 0.232, 0.182, 0.008), (-0.210, 0.206, 0.174, 0.012), (-0.310, 0.166, 0.146, 0.004), (-0.420, 0.140, 0.122, -0.006), (-0.520, 0.146, 0.122, -0.012), (-0.600, 0.140, 0.112, -0.014)], 'z', 0.90)
down = lambda z: (0.070 - np.asarray(z)) / 0.670


def torso():
    """Hide of dark blue behind, coral with folds in front; rings of armour across the back like those of a shrimp."""
    m = Mesh(5011)

    def colour(s, u, p):
        z = p[:, 2].reshape(s.shape)
        belly = np.abs(s) < 0.86 - 0.20 * np.clip((z + 0.25) / 0.2, 0, 1)
        fold = 0.5 + 0.5 * np.cos(z * 2 * np.pi / 0.046)
        return np.where(belly, shade(CORAL, 0.40 + 0.40 * fold + 0.10 * noise(p, 6, 4).reshape(s.shape)), shade(ARMOUR, 0.24 + 0.10 * noise(p, 6, 5).reshape(s.shape)))
    skin(m, TORSO, 29, 22, colour, 11, 0.002)
    for i, z in enumerate(np.linspace(0.020, -0.510, 7)):
        tile(m, TORSO, down(z), down(z - 0.100), np.pi - 1.75 + 0.05 * i, np.pi + 1.75 - 0.05 * i, (0.004, 0.026), 13, light=0.44 + 0.03 * (i % 2), tip=0.12, seed=20 + i, line=i % 2 == 0)
    return m


def breast():
    """Plates in layers over the breast, each lying over the next like tiles, and one over each shoulder."""
    m = Mesh(5012)
    # From below upwards, so that each lies over the one under it.
    for i, (z0, z1, half, lift) in enumerate(((-0.200, -0.330, 0.62, 0.020), (-0.135, -0.262, 0.80, 0.034), (-0.075, -0.196, 0.98, 0.046), (-0.020, -0.132, 1.12, 0.056), (0.026, -0.070, 1.20, 0.064))):
        for s in (-1, 1):
            tile(m, TORSO, down(z0), down(z1), s * (0.5 - 0.5 * s) * 0 + min(s * 0.03, s * half), max(s * 0.03, s * half), (lift - 0.016, lift), 10, light=0.46 + 0.05 * (i % 2), tip=0.18, seed=40 + 2 * i + (s > 0))
    # A keel of bone where the halves meet.
    line = [TORSO.at(0.0, down(z)) + (0, 0.018 + lift, 0) for z, lift in ((0.030, 0.050), (-0.040, 0.046), (-0.120, 0.040), (-0.200, 0.030), (-0.270, 0.018), (-0.335, 0.004))]
    c = curve(line, 13)
    r = 0.016 * np.sin(np.linspace(0.5, np.pi - 0.12, 13)) ** 0.6
    p, f = tube(c, r, r, 6, up=(0, 1, 0))
    m.add(p, f, shade(ARMOUR, 0.62 + 0.15 * noise(p, 14, 5)))
    # Shoulders: three tiles each, hanging over the joint.
    for s in (-1, 1):
        dome = Hull([(0.075, 0.020, 0.024, 0), (0.060, 0.070, 0.082, 0), (0.020, 0.108, 0.120, 0), (-0.040, 0.122, 0.132, 0), (-0.110, 0.116, 0.126, 0), (-0.150, 0.108, 0.120, 0)], 'z', 0.92)
        part = Mesh(5013)
        for z0, z1, lift in ((0.2, 0.92, 0.000), (0.10, 0.70, 0.012), (0.0, 0.44, 0.022)):
            tile(part, dome, z0, z1, np.pi / 2 - 1.50, np.pi / 2 + 1.50, (lift, lift + 0.010), 11, light=0.48, tip=0.10, seed=60 + int(lift * 1000))
        p, n, c, t = part.arrays()
        m.add(p * (s, 1, 1) + (s * 0.232, -0.004, -0.028), t[:, ::-1] if s < 0 else t, c, n * (s, 1, 1))
    return m


def lights():
    """Pale lines that glow: down both sides of the breast and round the collar."""
    m = Mesh(5014)
    for s in (-1, 1):
        for a0, a1, z0, z1, r in ((0.78, 1.32, -0.215, -0.330, 0.0052), (0.70, 1.22, -0.270, -0.385, 0.0046), (0.66, 1.12, -0.325, -0.440, 0.0040)):
            q = np.linspace(0, 1, 11)
            a, z = s * (a0 + (a1 - a0) * q), z1 + (z0 - z1) * q ** 1.4
            c = TORSO.at(a, down(z)) + TORSO.out(a, down(z)) * 0.0065
            w = r * np.sin(np.linspace(0.25, np.pi - 0.1, 11)) ** 0.6
            p, f = tube(c, w, w, 5, up=(0.1, 0.2, 1))
            m.add(p, f, shade(LINE, 0.95))
    return m


def back_fin():
    """The fin down her back. Same axes as the breast."""
    return fin([(-0.150, 0.010), (-0.205, -0.080), (-0.205, -0.180), (-0.185, -0.290), (-0.160, -0.390)], (0.020, 0.115, 0.170, 0.140, 0.030), (0, -0.85, 0.35), 5015, 15)


HIPS = Hull([(0.120, 0.132, 0.112, -0.012), (0.055, 0.150, 0.124, -0.012), (-0.010, 0.158, 0.130, -0.014), (-0.080, 0.140, 0.118, -0.022), (-0.140, 0.092, 0.086, -0.032), (-0.185, 0.044, 0.046, -0.040)], 'z', 0.92)


def hips():
    m = Mesh(5016)
    low = lambda z: (0.120 - np.asarray(z)) / 0.305

    def colour(s, u, p):
        z = p[:, 2].reshape(s.shape)
        belly = np.abs(s) < 0.80 - 1.6 * np.clip(-z, 0, 0.3)
        fold = 0.5 + 0.5 * np.cos(z * 2 * np.pi / 0.046)
        return np.where(belly, shade(CORAL, 0.40 + 0.40 * fold), shade(ARMOUR, 0.24 + 0.10 * noise(p, 6, 6).reshape(s.shape)))
    skin(m, HIPS, 20, 26, colour, 12, 0.002)
    for i, z in enumerate((0.110, 0.045, -0.020)):
        tile(m, HIPS, low(z), low(z - 0.085), np.pi - 1.9, np.pi + 1.9, (0.004, 0.026), 19, light=0.46, tip=0.12, seed=70 + i, line=i == 1)
    for s in (-1, 1):
        for z0, z1, lift in ((0.050, -0.100, 0.020), (0.090, -0.040, 0.032)):
            tile(m, HIPS, low(z0), low(z1), s * 1.45 - 0.62, s * 1.45 + 0.62, (lift - 0.014, lift), 11, light=0.50, tip=0.22, seed=80 + int(z0 * 100) + s)
    return m


# --- limbs, along +y ---

def over(m, way=(1, 1, -1)):
    """The same for the other side: +z becomes -z."""
    m.pos = [p * way for p in m.pos]
    m.nor = [p * way for p in m.nor]
    m.tri = [t[:, ::-1] for t in m.tri]
    return m


def limb(rows, seed, rings, sides, tiles, coral):
    """Hide with tiles over it: tiles = (u0, u1, middle angle, half angle, lift). `coral`: the angle of the side without them."""
    def make():
        m = Mesh(seed)
        hull = Hull(rows, 'y', 0.96)

        def colour(s, u, p):
            t = shade(ARMOUR, 0.22 + 0.10 * noise(p, 7, seed).reshape(s.shape))
            near = np.abs((s - coral + np.pi) % (2 * np.pi) - np.pi) < 0.80
            fold = 0.5 + 0.5 * np.cos(u * hull.long * 2 * np.pi / 0.040)
            return np.where(near, shade(CORAL, 0.36 + 0.34 * fold), t)
        skin(m, hull, rings, sides, colour, seed, 0.0015)
        for i, (u0, u1, a, half, lift) in enumerate(tiles):
            tile(m, hull, u0, u1, a - half, a + half, (0.003, lift), 13, light=0.47 + 0.04 * (i % 2), tip=0.14, seed=seed + i, line=i % 2 == 0)
        return m
    return make


# Hull along y: angle 0 looks along +z, a quarter turn along +x. For an arm +x is ahead; +z is the inner side of the right one
# and the outer side of the left one.
arm = limb([(-0.060, 0.030, 0.034, 0), (-0.015, 0.066, 0.070, 0), (0.070, 0.070, 0.076, 0), (0.200, 0.054, 0.058, 0), (0.320, 0.050, 0.052, 0), (0.385, 0.026, 0.028, 0)], 5021, 18, 18,
           ((0.55, 0.90, np.pi, 1.7, 0.020), (0.34, 0.66, np.pi, 1.7, 0.022), (0.10, 0.44, np.pi, 1.7, 0.024)), coral=0.0)
fore = limb([(-0.040, 0.030, 0.032, 0), (0.005, 0.054, 0.056, 0), (0.090, 0.066, 0.068, 0), (0.210, 0.054, 0.056, 0), (0.310, 0.040, 0.041, 0), (0.355, 0.024, 0.026, 0)], 5022, 18, 18,
            ((0.62, 0.95, np.pi, 1.8, 0.018), (0.36, 0.72, np.pi, 1.8, 0.022), (0.08, 0.46, np.pi, 1.8, 0.026)), coral=0.0)
thigh = limb([(-0.090, 0.046, 0.056, -0.004), (-0.020, 0.094, 0.106, -0.006), (0.090, 0.100, 0.114, -0.006), (0.260, 0.076, 0.088, -0.002), (0.410, 0.060, 0.068, 0.003), (0.500, 0.056, 0.060, 0.004), (0.550, 0.028, 0.032, 0.003)], 5031, 22, 20,
             ((0.62, 0.92, 0.0, 1.5, 0.020), (0.42, 0.70, 0.0, 1.6, 0.024), (0.20, 0.50, 0.0, 1.6, 0.026)), coral=np.pi)
calf = limb([(-0.055, 0.030, 0.038, 0.004), (-0.005, 0.060, 0.066, 0.006), (0.100, 0.066, 0.078, -0.008), (0.240, 0.052, 0.060, -0.004), (0.390, 0.040, 0.043, 0.002), (0.490, 0.042, 0.044, 0.002), (0.535, 0.022, 0.024, 0.002)], 5032, 22, 18,
            ((0.70, 0.97, 0.0, 1.5, 0.016), (0.44, 0.78, 0.0, 1.6, 0.020), (0.10, 0.52, 0.0, 1.6, 0.026)), coral=np.pi)


def claw(m, line, r, sides=7):
    c = curve(line, 7)
    w = r * np.array((1, 1.02, 0.95, 0.8, 0.6, 0.36, 0.04))
    p, f = tube(c, w, w, sides, up=(0.1, 0.05, 1))
    m.add(p, f, shade(BONE, 0.30 + 0.60 * np.append(np.repeat(np.linspace(0, 1, 7), sides), (0, 1))))


def web(m, a, b, c, tone=0.70):
    """Skin between two toes or fingers: from the root `a` to the tips `b` and `c`, hollow at its edge."""
    a, b, c = [np.asarray(v, float) for v in (a, b, c)]
    q = np.linspace(0, 1, 6)[:, None]
    edge = b + (c - b) * q
    edge = edge + (a - edge) * (0.26 * np.sin(np.pi * q))
    pos = np.concatenate([a + (edge - a) * s for s in (0.0, 0.5, 1.0)])
    tri = facing(pos, grid_faces(3, 6)[6 // 6 - 1:], np.array((0, 0, 1.0)))
    col = np.concatenate([shade(CORAL, np.full(6, 0.35)), shade(CORAL, np.full(6, tone)), shade(LINE, np.full(6, 0.75))])
    cloth(m, pos, tri, col, col, 0.0035)


def foot():
    """From the ankle: a broad foot with three toes, webs between them. +y along the sole, +z up; the sole at -0.105."""
    m = Mesh(5033)
    p, f = shapes.body_part(m, [(-0.085, 0.022, 0.030, 0.026, -0.078), (-0.055, 0.044, 0.050, 0.030, -0.074), (0.0, 0.050, 0.062, 0.040, -0.064), (0.070, 0.060, 0.034, 0.030, -0.074), (0.125, 0.066, 0.022, 0.022, -0.082), (0.150, 0.050, 0.012, 0.012, -0.088)], 15, 16, 0.001, 3, 0.9)
    m.add(p, f, shade(ARMOUR, 0.30 + 0.12 * noise(p, 9, 3) + 0.20 * (p[:, 2] > -0.05)))
    p, f = tube(np.array([(0, -0.010, 0.020), (0, -0.008, -0.030), (0, 0.0, -0.066)]), np.array((0.034, 0.042, 0.040)), np.array((0.034, 0.044, 0.044)), 12, up=(0, 1, 0))
    m.add(p, f, shade(ARMOUR, 0.26))
    tips = []
    for x, y, w in ((-0.105, 0.225, 0.017), (0.0, 0.265, 0.020), (0.105, 0.225, 0.017)):
        line = curve([(x * 0.42, 0.110, -0.078), (x * 0.75, (y + 0.11) / 2, -0.076), (x, y, -0.088)], 8)
        r = np.linspace(w * 1.15, w, 8)
        p, f = tube(line, r, r * 0.95, 9)
        m.add(p, f, shade(ARMOUR, 0.34 + 0.10 * np.sin(np.append(np.repeat(np.arange(8), 9), (0, 0)) * 1.9)))
        claw(m, [(x, y - 0.012, -0.086), (x * 1.04, y + 0.030, -0.084), (x * 1.04, y + 0.066, -0.103)], w * 0.86)
        tips.append((x, y + 0.004, -0.090))
    for b, c in zip(tips, tips[1:]):
        web(m, (0, 0.110, -0.086), b, c)
    return m


def hand(left):
    """Three thick fingers and a thumb with webs: +y along them, the thumb at +x. The left palm looks along -z, the right one along +z."""
    def make():
        m = Mesh(5023)
        p, f = shapes.body_part(m, [(-0.035, 0.022, 0.022, 0.020, 0), (0.0, 0.036, 0.028, 0.026, 0), (0.060, 0.052, 0.028, 0.026, 0), (0.105, 0.054, 0.022, 0.022, 0), (0.122, 0.040, 0.012, 0.012, 0)], 12, 14, 0.001, 5, 0.92)
        m.add(p, f, np.where(p[:, 2] < -0.008, shade(CORAL, 0.50), shade(ARMOUR, 0.36 + 0.12 * noise(p, 9, 4))))
        tips = []
        for q, x in enumerate((-0.036, 0.0, 0.036)):
            long = (0.118, 0.136, 0.116)[q]
            line = curve([(x, 0.100, 0.002), (x * 1.5, 0.100 + long * 0.5, 0.004), (x * 1.8, 0.100 + long, -0.016)], 9)
            r = 0.0175 * np.interp(np.linspace(0, 1, 9), (0, 0.5, 1), (1, 0.95, 0.80))
            p, f = tube(line, r, r, 8, up=(1, 0.1, 0.1))
            m.add(p, f, shade(ARMOUR, 0.40 + 0.10 * np.sin(np.append(np.repeat(np.arange(9), 8), (0, 0)) * 1.6)))
            claw(m, [line[-1] - (0, 0.010, 0), line[-1] + (0, 0.026, -0.010), line[-1] + (0, 0.050, -0.032)], 0.0135)
            tips.append(line[-2])
        for b, c in zip(tips, tips[1:]):
            web(m, (0, 0.105, 0), b, c, 0.62)
        line = curve([(0.036, 0.030, -0.006), (0.074, 0.066, -0.014), (0.086, 0.112, -0.026)], 8)
        r = 0.0165 * np.linspace(1, 0.8, 8)
        p, f = tube(line, r, r, 8, up=(1, 0.1, 0.1))
        m.add(p, f, shade(ARMOUR, 0.40))
        claw(m, [line[-1] - (0, 0.010, 0), line[-1] + (0.002, 0.022, -0.012), line[-1] + (-0.002, 0.042, -0.032)], 0.0125)
        return m if left else over(m)
    return make


def paddle():
    """A fan of blades that turns on the wrist: folded it lies back along the arm. Origin at its pin, blades along -y and
    a little towards +x, which is back; that of the left arm is its mirror image."""
    m = Mesh(5024)
    blades = 6
    for i in range(blades):
        q = i / (blades - 1)
        a = -0.10 + 0.62 * q
        long = 0.42 + 0.10 * np.sin(np.pi * (0.25 + 0.6 * q))
        way = np.array((np.sin(a), -np.cos(a), 0))
        side = np.array((np.cos(a), np.sin(a), 0))
        t = np.linspace(0, 1, 9)
        w = 0.036 * np.interp(t, (0, 0.15, 0.6, 0.9, 1), (0.35, 0.60, 1.0, 0.85, 0.20))
        mid = way * (long * t)[:, None] + (0, 0, 1) * (0.0085 * (i % 2) + 0.012 * np.sin(np.pi * t))[:, None]
        for face in (1, -1):
            up_ = np.array((0, 0, 0.0060 * face))
            pos = np.concatenate([mid - side * w[:, None], mid + up_ * 1.3, mid + side * w[:, None]])
            c = np.concatenate([shade(ARMOUR, 0.28 + 0.2 * t), shade(ARMOUR, 0.62 - 0.1 * t), shade(ARMOUR, 0.34 + 0.2 * t)])
            c = np.where(np.tile(t, 3) > 0.93, shade(LINE, 0.80), c)
            m.add(pos, facing(pos, grid_faces(3, 9), up_), c)
    p, f = ball((0, 0, 0.004), (0.030, 0.030, 0.022), 7, 10)
    m.add(p, f, shade(ARMOUR, 0.55))
    # Skin between the blades.
    a = np.linspace(-0.14, 0.56, 9)
    pos = np.concatenate([np.stack([np.sin(a), -np.cos(a), 0 * a], 1) * r for r in (0.05, 0.24, 0.40)])
    c = np.concatenate([shade(CORAL, np.full(9, 0.3)), shade(CORAL, np.full(9, 0.62)), shade(CORAL, np.full(9, 0.85))])
    cloth(m, pos + (0, 0, 0.003), facing(pos, grid_faces(3, 9), np.array((0, 0, 1.0))), c, c, 0.002)
    return m


# --- the tail she has in the water: rings along +y, +z her front ---

def ring(r, r2, seed, spikes=True):
    def make():
        m = Mesh(seed)
        hull = Hull([(-0.040, r[0] * 0.80, r[1] * 0.80, 0), (0.0, r[0], r[1], 0), (0.5 * RING, (r[0] + r2[0]) / 2, (r[1] + r2[1]) / 2, 0), (RING, r2[0], r2[1], 0), (RING + 0.045, r2[0] * 0.75, r2[1] * 0.75, 0)], 'y', 0.94)

        def colour(s, u, p):
            fold = 0.5 + 0.5 * np.cos(u * hull.long * 2 * np.pi / 0.046)
            return np.where(np.abs(s) < 0.80, shade(CORAL, 0.38 + 0.40 * fold), shade(ARMOUR, 0.24 + 0.10 * noise(p, 7, seed).reshape(s.shape)))
        skin(m, hull, 14, 24, colour, seed, 0.001)
        for i, (u0, u1) in enumerate(((0.50, 0.93), (0.10, 0.58))):
            tile(m, hull, u0, u1, np.pi - 2.15, np.pi + 2.15, (0.004, 0.026), 17, light=0.46 + 0.04 * i, tip=0.05, seed=seed + i, line=i == 0)
        if spikes:
            for s in (-1, 1):
                for u in (0.40, 0.80):
                    c, o = hull.at(s * 2.0, u), hull.out(s * 2.0, u)
                    claw(m, [c + o * 0.010, c + o * 0.045 + (0, 0.030, 0), c + o * 0.062 + (0, 0.085, 0)], 0.017, 6)
        return m
    return make


def fan():
    """The end of the tail: five blades side by side, the outer ones the broadest. They lie flat: x across, +y back."""
    m = Mesh(5045)
    for i, (a, long, wide) in enumerate(((-0.82, 0.40, 0.100), (0.82, 0.40, 0.100), (-0.40, 0.45, 0.088), (0.40, 0.45, 0.088), (0.0, 0.40, 0.085))):
        way, side = np.array((np.sin(a), np.cos(a), 0)), np.array((np.cos(a), -np.sin(a), 0))
        n, k = 9, 7
        t, s = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide * np.interp(t, (0, 0.2, 0.6, 0.85, 1), (0.35, 0.62, 1.0, 0.92, 0.55))
        up_ = 0.018 * (i < 2) * -1 + 0.012 * (i == 4) + 0.022 * (1 - s ** 2) * np.sin(np.pi * np.clip(t, 0.05, 1))
        pos = way * (long * (t + 0.05 * (1 - s ** 2) * t))[..., None] + side * (s * w)[..., None] + np.array((0, 0, 1.0)) * up_[..., None]
        c = np.where(t > 0.90, shade(LINE, 0.85), np.where(t > 0.55, shade(CORAL, 0.40 + 0.5 * t), shade(ARMOUR, 0.34 + 0.25 * (1 - s ** 2) + 0.1 * t))).ravel()
        p = pos.reshape(-1, 3)
        cloth(m, p, facing(p, grid_faces(n, k), np.array((0, 0, 1.0))), c, c, 0.006)
        q = np.linspace(0, 0.92, 6)
        r = 0.013 * (1 - 0.7 * q)
        p, f = tube(way * (long * q)[:, None] + (0, 0, 0.016 + (0.012 if i == 4 else -0.012 if i < 2 else 0)), r, r, 6)
        m.add(p, f, shade(ARMOUR, 0.60))
    p, f = ball((0, -0.010, 0), (0.060, 0.060, 0.048), 8, 12)
    m.add(p, f, shade(ARMOUR, 0.40))
    return m


# --- the plates of the shell: scutes; origin in the middle, +y outwards, +z up ---

def scute(seed, wide, high, turn, glow):
    def make():
        m = Mesh(seed)
        n, k = 11, 13
        s, t = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide / 2 * np.interp(s, (0, 0.15, 0.5, 0.8, 1), (0.72, 0.96, 1.0, 0.86, 0.46))
        x = t * w + turn * np.sin(s * np.pi) * 0.4
        z = (0.5 - s) * high
        y = -x ** 2 / (2 * 0.60) + 0.030 * (1 - t ** 2) * np.sin(np.pi * s)
        pos = np.stack([x, y, z], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 1.0, 0)))
        if glow:
            edge = ((np.abs(t) > 0.80) | (np.abs(2 * s - 1) > 0.80)).ravel()
            tri = tri[edge[tri].all(1)]
            used, tri = np.unique(tri, return_inverse=True)
            grown = pos[used] * (1.06, 1, 1.05) - (0, 0.016, 0)
            m.add(grown, tri.reshape(-1, 3), BLACK)
            m.add(grown - (0, 0.004, 0), tri.reshape(-1, 3)[:, ::-1], BLACK)
            return m
        # Lines of growth, as on a scale; a knob where it began.
        d = np.maximum(np.abs(t), np.abs(s - 0.4) * 1.7)
        grain = noise(pos, 5, seed).reshape(s.shape)
        colour = np.where(np.abs(np.abs(t) - 0.667) < 0.02, shade(LINE, 0.50), shade(ARMOUR, 0.26 + 0.30 * d + 0.10 * grain))
        cloth(m, pos, tri, colour.ravel(), shade(CORAL, 0.34 + 0.2 * s).ravel(), 0.010)
        for q in range(5):
            a = q * 2 * np.pi / 5 + seed
            c = np.array((0.055 * np.cos(a), 0.030, 0.22 * high + 0.055 * np.sin(a)))
            p, f = ball(c, (0.026, 0.020, 0.026), 6, 8)
            m.add(p, f, shade(BONE, 0.62))
        return m
    return make


# --- what her powers use; origin in the middle ---

def drops(seed, size, count, flat_=False):
    """Drops and flakes of foam thrown up."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        for _ in range(count):
            d = rng.normal(size=3)
            c = d / np.linalg.norm(d) * size * rng.uniform(0.2, 1) ** 0.7
            if flat_:
                c[2] *= 0.25
            r = rng.uniform(0.012, 0.045) * (1.25 - np.linalg.norm(c) / size)
            p, f = ball(c, (r, r, r * rng.uniform(1.0, 2.2)), 5, 6)
            m.add(p, f, shade(FOAM, rng.uniform(0.45, 1.0)))
        return m
    return make


def jet():
    """A length of water under pressure, 1.5 m along +y: a twisted core with foam torn off it."""
    m = Mesh(5071)
    n = 15
    t = np.linspace(0, 1, n)
    y = -0.75 + 1.5 * t
    for q in range(3):
        a = q * 2 * np.pi / 3 + t * 5.5
        line = np.stack([0.026 * np.cos(a), y, 0.026 * np.sin(a)], 1)
        w = 0.036 * np.sin(np.linspace(0.35, np.pi - 0.35, n)) ** 0.5
        p, f = tube(line, w, w, 7, up=(0.05, 0, 1))
        m.add(p, f, shade(FOAM, 0.50 + 0.35 * np.append(np.tile(np.sin(np.arange(7) * 0.9), n), (0, 0)) + 0.1 * q))
    rng = np.random.default_rng(71)
    for _ in range(34):
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.06, 0.13)
        c = np.array((r * np.cos(a), rng.uniform(-0.75, 0.7), r * np.sin(a)))
        s = rng.uniform(0.008, 0.020)
        p, f = ball(c, (s, s * 4, s), 5, 5)
        m.add(p, f, shade(FOAM, rng.uniform(0.7, 1)))
    return m


def wave_(seed):
    """A slice of a breaking wave, 1.7 m wide: +y is the way it goes, z = 0 the ground."""
    def make():
        m = Mesh(seed)
        shape = curve([(-1.25, 0.0), (-0.85, 0.42), (-0.42, 1.05), (0.02, 1.62), (0.42, 1.86), (0.80, 1.72), (0.93, 1.42), (0.80, 1.40), (0.55, 1.50), (0.28, 1.28), (0.12, 0.80), (0.20, 0.32), (0.42, 0.0)], 25)
        k = 13
        x = np.linspace(-0.88, 0.88, k)
        rows = len(shape)
        yy = np.repeat(shape[:, 0], k).reshape(rows, k)
        zz = np.repeat(shape[:, 1], k).reshape(rows, k)
        xx = np.broadcast_to(x, yy.shape)
        p0 = np.stack([xx, yy, zz], -1).reshape(-1, 3)
        rough = noise(p0, 0.9, seed) * 0.11 * np.clip(zz.ravel() / 0.6, 0, 1) * (1 - np.abs(xx.ravel() / 0.88) ** 3)  # its ends fit those of the next
        p = p0 + np.stack([0 * rough, rough, rough * 0.8], 1)
        s = np.repeat(np.linspace(0, 1, rows), k)
        streak = 0.5 + 0.5 * np.sin(xx.ravel() * 17 + noise(p0, 0.8, seed + 1) * 3)
        crest_ = np.exp(-((s - 0.47) / 0.10) ** 2)
        c = np.where(crest_ + 0.35 * streak > 0.95, shade(FOAM, 0.72 + 0.26 * streak), shade(DEEP, 0.16 + 0.36 * zz.ravel() / 1.9 + 0.42 * streak * (0.4 + crest_)))
        centre = np.stack([p0[:, 0], np.full(len(p0), -0.15), np.minimum(p0[:, 2], 0.9) * 0.8], 1)
        tri = grid_faces(rows, k)
        # The curl is hollow, so what is outside is told by the way the line runs.
        a, b, d = p[tri[:, 0]], p[tri[:, 1]], p[tri[:, 2]]
        nor = np.cross(b - a, d - a)
        along = np.gradient(shape, axis=0)
        out = np.stack([0 * along[:, 0], -along[:, 1], along[:, 0]], 1)
        want = np.repeat(out, k, 0)[tri[:, 0]]
        turn = (nor * want).sum(1) < 0
        tri = tri.copy()
        tri[turn] = tri[turn][:, ::-1]
        m.add(p, tri, c)
        for q in (0, k - 1):  # its two ends
            edge = p.reshape(rows, k, 3)[:, q]
            both = np.concatenate([edge, [(x[q], -0.35, 0.0)], [(x[q], -0.10, 0.75)], [(x[q], 0.30, 1.55)]])
            hub = [rows if i < 5 else rows + 1 if i < 10 or i > 19 else rows + 2 for i in range(rows - 1)]
            f = np.array([(i, i + 1, hub[i]) for i in range(rows - 1)])
            m.add(both, np.concatenate([f, f[:, ::-1]]) if False else facing(both, f, np.array((-1.0 if q == 0 else 1.0, 0, 0))), np.append(shade(DEEP, np.full(rows, 0.40)), shade(DEEP, np.full(3, 0.25))))
        rng = np.random.default_rng(seed)
        for _ in range(17):  # foam along its crest and at its foot
            low = rng.random() < 0.4
            c = np.array((rng.uniform(-0.8, 0.8), rng.uniform(0.25, 0.75), rng.uniform(0.02, 0.12))) if low else np.array((rng.uniform(-0.8, 0.8), rng.uniform(0.5, 1.02), rng.uniform(1.4, 1.95)))
            r = rng.uniform(0.04, 0.11)
            q, f = ball(c, (r * 1.3, r, r * 0.8), 6, 7)
            m.add(q, f, shade(FOAM, rng.uniform(0.72, 1)))
        return m
    return make


def swirl(r, seed, half=0.95, high=0.16, tilt=0.55):
    """An arc of a whirlpool, `r` from its middle, which is at (0, -r, 0); it leans inwards like a funnel."""
    def make():
        m = Mesh(seed)
        n = 17
        for band_ in range(3):
            a = np.linspace(-half, half, n) + 0.12 * (band_ - 1)
            q = np.linspace(-1, 1, n)
            w = high * (1 - np.abs(q) ** 2.4) * (1 - 0.18 * band_) + 0.004
            rr = r + (band_ - 1) * high * 1.05
            mid = np.stack([np.sin(a) * rr, np.cos(a) * rr - r, (band_ - 1) * high * tilt + 0.02 * np.sin(a * 9)], 1)
            out = np.stack([np.sin(a) * np.cos(tilt), np.cos(a) * np.cos(tilt), np.full(n, np.sin(tilt))], 1)
            pos = np.concatenate([mid - out * w[:, None], mid + (0, 0, 0.018), mid + out * w[:, None]])
            c = np.concatenate([shade(DEEP, np.full(n, 0.55)), shade(FOAM, 0.62 + 0.3 * np.sin(a * 14 + band_)), shade(DEEP, np.full(n, 0.85))])
            cloth(m, pos, facing(pos, grid_faces(3, n), np.array((0, 0, 1.0))), c, c, 0.004)
        return m
    return make


def crown():
    """A sheet of water that shoots up round her and curls outwards, torn at its edge: an arc 2.2 m long, 2 m from the
    middle, which is at (0, -2, 0)."""
    m = Mesh(5085)
    n, k = 8, 21
    t, a = np.meshgrid(np.linspace(0, 1, n), np.linspace(-0.56, 0.56, k), indexing='ij')
    i = np.arange(k)
    peak = 0.80 + 0.20 * np.sin(i * 1.9) + 0.16 * np.sin(i * 0.83 + 1) + 0.10 * np.cos(i * 3.1)
    high = (1.05 * peak * (1 - (np.abs(np.linspace(-1, 1, k)) ** 5) * 0.6))[None] * np.sin(t * np.pi * 0.56)
    r = 2 + 0.60 * t ** 2.2 - 0.05 * np.sin(t * np.pi) + 0.03 * np.sin(i * 1.3)[None]
    pos = np.stack([np.sin(a) * r, np.cos(a) * r - 2, high], -1).reshape(-1, 3)
    streak = 0.5 + 0.5 * np.sin(i * 1.7)[None]
    c = np.where(t > 0.74 - 0.20 * streak, shade(FOAM, 0.62 + 0.36 * t), shade(DEEP, 0.24 + 0.50 * t + 0.26 * streak)).ravel()
    cloth(m, pos, facing(pos, grid_faces(n, k), np.array((0, 1.0, 0.4))), c, c, 0.012)
    rng = np.random.default_rng(85)
    edge = pos.reshape(n, k, 3)[-1]
    for q in range(20):  # it breaks into drops
        at = edge[rng.integers(0, k)] + rng.normal(0, 1, 3) * (0.07, 0.10, 0.09) + (0, 0.05, 0.05)
        w = rng.uniform(0.022, 0.060)
        p, f = ball(at, (w, w, w * 1.3), 5, 6)
        m.add(p, f, shade(FOAM, rng.uniform(0.75, 1)))
    for q in range(6):  # and foam lies at its foot
        b = rng.uniform(-0.54, 0.54)
        w = rng.uniform(0.05, 0.10)
        p, f = ball((np.sin(b) * 2.03, np.cos(b) * 2.03 - 2, 0.03), (w * 1.5, w, w * 0.7), 5, 7)
        m.add(p, f, shade(FOAM, rng.uniform(0.7, 0.95)))
    return m


PARTS = {'dr_skull': (skull, 1), 'dr_eyes': (eyes, 1), 'dr_jaw': (jaw, 1), 'dr_crest': (crest, 1), 'dr_torso': (torso, 1), 'dr_breast': (breast, 1), 'dr_lights': (lights, 1), 'dr_fin': (back_fin, 1), 'dr_hips': (hips, 1),
         'dr_arm_l': (lambda: over(arm()), 1), 'dr_arm_r': (arm, 1), 'dr_fore_l': (lambda: over(fore()), 1), 'dr_fore_r': (fore, 1), 'dr_hand_l': (hand(True), 1), 'dr_hand_r': (hand(False), 1), 'dr_paddle_l': (lambda: over(paddle(), (-1, 1, 1)), 1), 'dr_paddle_r': (paddle, 1), 'dr_thigh': (thigh, 1), 'dr_calf': (calf, 1), 'dr_foot': (foot, 1),
         'dr_ring_a': (ring((0.150, 0.124), (0.128, 0.108), 5041), 1), 'dr_ring_b': (ring((0.128, 0.108), (0.102, 0.088), 5042), 1), 'dr_ring_c': (ring((0.102, 0.088), (0.076, 0.066), 5043), 1), 'dr_ring_d': (ring((0.076, 0.066), (0.052, 0.044), 5044), 1), 'dr_fan': (fan, 1),
         'dr_plate_a': (scute(5061, 0.60, 0.78, 0.04, False), 1), 'dr_plate_b': (scute(5062, 0.58, 0.76, -0.05, False), 1), 'dr_rim_a': (scute(5061, 0.60, 0.78, 0.04, True), 1), 'dr_rim_b': (scute(5062, 0.58, 0.76, -0.05, True), 1),
         # The powers: scripts/lib/aliens/deringa_powers.luau.
         'dr_jet': (jet, 1), 'dr_wave_a': (wave_(5072), 1), 'dr_wave_b': (wave_(5073), 1), 'dr_swirl_a': (swirl(1.2, 5081, high=0.22), 1), 'dr_swirl_b': (swirl(2.6, 5082, high=0.34, tilt=0.42), 1), 'dr_swirl_c': (swirl(4.6, 5083, 0.70, 0.46, 0.25), 1),
         'dr_crown': (crown, 1), 'dr_drops': (drops(5086, 0.55, 36), 1), 'dr_foam': (drops(5087, 0.80, 40, True), 1)}

SEA = (0.62, 1.0, 0.92)
GLOWS = {'dr_eyes': (22.0, SEA), 'dr_lights': (60.0, SEA), 'dr_rim_a': (330.0, SEA), 'dr_rim_b': (330.0, SEA)}
