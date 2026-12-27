"""MINZU, the tiny genius, as triangle meshes: a beetle of brass, eighteen centimetres long, that mends watches.

Half of its head are two big lenses in barrels that turn and slide like those of a camera; on its feelers it carries a
screwdriver and a spanner; on its back, under a glass with three hoops, wheels turn; at its tail is the crown that winds
it. The belly is dark green, in rings.

Everything is drawn ten times as large as it is and made small at the end (`small`). Axes: x right, y ahead, z up; legs,
feelers and tools go along +y from their upper joint with +z as their outer side; a barrel, a ring of light and a lid look
along +y; the crown goes along +y away from the body; a wheel turns round z. What the powers use has its origin in the
middle. scripts/lib/scuttle.luau puts the body together and knows how long everything is.
"""
import numpy as np

import shapes
from deringa import skin
from izbar import unit
from shapes import Mesh, ball, curve, noise, shade, tube
from sisvel import cloth, grid_faces, outwards
from tiles import Hull, facing

BRASS, WORN, BELLY, LENS, STEEL, DARK, GLASS, BLACK = range(0, 128, 16)
SMALL = 0.1


def palette():
    return shapes.palette(((66, 42, 12), (246, 202, 112)), ((36, 22, 8), (150, 104, 46)), ((10, 22, 18), (92, 142, 120)), ((150, 84, 14), (255, 224, 150)),
                          ((38, 42, 46), (212, 220, 226)), ((6, 5, 4), (46, 38, 28)), ((110, 140, 138), (244, 255, 252)), ((0, 0, 0), (0, 0, 0)))


def small(make):
    def made():
        m = make()
        m.pos = [p * SMALL for p in m.pos]
        return m
    return made


def turned(m, rows, sides=20, at=(0, 0, 0), along=(0, 1, 0), knurl=(), ends=True):
    """A turned piece round `along`: rows of (place on the line, radius, palette ramp, tone), every step with a hard
    edge. `knurl`: numbers of rows with a milled edge."""
    d = unit(np.asarray(along, float))
    x = unit(np.cross(d, (0.13, 0.2, 1.0) if abs(d[2]) < 0.9 else (1.0, 0.1, 0)))
    y = np.cross(d, x)
    for k in range(len(rows) - 1):
        (p0, r0, c0, t0), (p1, r1, c1, t1) = rows[k], rows[k + 1]
        many = sides * (3 if k in knurl else 1)
        a = np.arange(many + 1) / many * 2 * np.pi
        out = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y
        teeth = np.where(np.arange(many + 1) % 2 == 0, 1.0, 0.93) if k in knurl else 1.0
        rings = [np.asarray(at) + d * p + out * (np.maximum(r, 1e-4) * teeth)[:, None] if k in knurl else np.asarray(at) + d * p + out * max(r, 1e-4) for p, r in ((p0, r0), (p1, r1))]
        pos = np.concatenate(rings)
        tri = grid_faces(2, many + 1)
        want = out * (p1 - p0) - d * (r1 - r0)  # square to the slope, away from the axis
        q = pos[tri]
        n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
        flip = (n * want[tri[:, 0] % (many + 1)]).sum(1) < 0
        tri[flip] = tri[flip][:, ::-1]
        glint = 0.10 * np.cos(a * 2 + 0.7) + 0.05 * np.cos(a * 5)
        m.add(pos, tri, np.concatenate([shade(c0, t0 + glint), shade(c0, t0 + glint)]))
    if ends:
        for (p, r, c, t), s in ((rows[0], -1), (rows[-1], 1)):
            if r > 2e-3:
                a = np.arange(sides) / sides * 2 * np.pi
                ring = np.asarray(at) + d * p + (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y) * r
                pos = np.concatenate([ring, ring.mean(0, keepdims=True)])
                tri = np.stack([np.arange(sides), (np.arange(sides) + 1) % sides, np.full(sides, sides)], 1)
                m.add(pos, facing(pos, tri, d * s), shade(c, t))


def rivet(m, at, out, r=0.018, ramp=BRASS, tone=0.85):
    p, f = ball(np.asarray(at, float), (r, r, r), 5, 7)
    m.add(p, f, shade(ramp, tone + 0.12 * ((p - at) @ unit(np.asarray(out, float))) / r))


def wire(m, line, r, ramp, tone, sides=6, up=(0.02, 0.01, 1)):
    line = np.asarray(line, float)
    r = np.broadcast_to(np.asarray(r, float), len(line))
    p, f = tube(line, r, r, sides, up=up)
    top = np.append(np.tile(0.14 * np.sin(np.arange(sides) / sides * 2 * np.pi), len(line)), (0, 0))
    m.add(p, f, shade(ramp, tone + top))


# --- the belly and what is on its back; origin in the middle of the belly ---

BODY = [(-0.60, 0.030, 0.026, 0.030), (-0.52, 0.170, 0.130, 0.020), (-0.36, 0.300, 0.210, 0.004), (-0.12, 0.360, 0.250, 0.0), (0.14, 0.345, 0.245, 0.0), (0.36, 0.270, 0.205, 0.004), (0.46, 0.180, 0.150, 0.010)]
RINGS = 6


def belly():
    """Rings of dark green, pale at their edges."""
    m = Mesh(6001)
    high = curve(BODY, 200)[:, 2]

    def bend(a, u):
        ring = 0.014 * np.abs(np.sin(np.asarray(u) * RINGS * np.pi)) ** 0.5
        d = np.interp(np.clip(u, 0, 1), np.linspace(0, 1, 200), high)
        # Flat above: there the cup with the wheels stands on it.
        return np.where(np.cos(a) > 0.05, np.minimum(ring, 0.035 / np.maximum(np.cos(a), 0.05) - d), ring)
    hull = Hull(BODY, 'y', 0.95, bend)

    def colour(s, u, p):
        w = np.abs(np.sin(u * RINGS * np.pi))
        under = np.clip((np.abs(s) - 1.7) / 1.2, 0, 1)
        return np.where(w < 0.20, shade(DARK, 0.55), shade(BELLY, 0.30 + 0.30 * w * under + 0.14 * under + 0.10 * noise(p, 3, 3).reshape(s.shape)))
    skin(m, hull, 31, 22, colour, 1)
    # A band of brass between two rings, with a rivet on each side.
    for u in (1.5 / RINGS, 2.5 / RINGS, 3.5 / RINGS):
        a = np.linspace(1.5, 2 * np.pi - 1.5, 21)
        line = hull.at(a, u) + hull.out(a, u) * 0.006
        wire(m, line, 0.016 * np.sin(np.linspace(0.3, np.pi - 0.3, 21)) ** 0.3, BRASS, 0.50)
    return m


BEZEL, RIM = (0.250, 0.335, 0.215), (0.425, 0.590, -0.045)  # half as wide and as long, and how high


def case():
    """The shell of brass on its back: round a window, down to a rim."""
    m = Mesh(6002)
    mid = np.array((0, -0.06, 0.0))
    n, k = 8, 38
    t, a = np.meshgrid(np.linspace(0, 1, n), np.arange(k + 1) / k * 2 * np.pi, indexing='ij')
    out, down = np.sin(t * np.pi / 2), 1 - np.cos(t * np.pi / 2)
    wide, long, z = (BEZEL[i] + (RIM[i] - BEZEL[i]) * (out if i < 2 else down) for i in range(3))
    pos = np.stack([wide * np.sin(a), long * np.cos(a), z], -1) + mid
    p = pos.reshape(-1, 3)
    tri = outwards(p, grid_faces(n, k + 1), np.tile(mid - (0, 0, 0.3), (len(p), 1)))
    back = np.abs((a - np.pi + np.pi) % (2 * np.pi) - np.pi)
    seam = (back < 0.035) & (t > 0.05)
    grain = noise(p, 4, 7).reshape(t.shape)
    fine = np.abs(np.sin(a * 12)) < 0.13  # engraved lines, like rays
    tone = 0.62 - 0.26 * t + 0.10 * np.cos(a * 2 + 0.6) + 0.07 * grain
    colour = np.where(seam, shade(DARK, 0.4), np.where(fine & (t > 0.18) & (t < 0.85), shade(WORN, 0.55), shade(BRASS, tone)))
    cloth(m, p, tri, colour.ravel(), shade(DARK, np.full(len(p), 0.3)), 0.012)
    ring = np.linspace(0, 2 * np.pi, 33)
    lip = np.stack([RIM[0] * np.sin(ring), RIM[1] * np.cos(ring), 0 * ring + RIM[2]], 1) + mid
    wire(m, lip, 0.022, BRASS, 0.72, 5)
    bezel = np.stack([BEZEL[0] * np.sin(ring), BEZEL[1] * np.cos(ring), 0 * ring + BEZEL[2] + 0.004], 1) + mid
    wire(m, bezel, 0.026, BRASS, 0.80, 5)
    for q in range(10):
        b = (q + 0.5) * 2 * np.pi / 10
        rivet(m, np.array((0.392 * np.sin(b), 0.548 * np.cos(b), 0.035)) + mid, (np.sin(b), np.cos(b), 0.6), 0.021, WORN, 0.75)
    return m


def window():
    """The cup, and the three hoops of the glass over it."""
    m = Mesh(6009)
    mid = np.array((0, -0.06, 0.0))
    # A dark wall, and a floor with rings turned into it.
    s = np.linspace(0, 2 * np.pi, 33)
    top, low = np.stack([0.235 * np.sin(s), 0.320 * np.cos(s), 0 * s + 0.215], 1) + mid, np.stack([0.225 * np.sin(s), 0.310 * np.cos(s), 0 * s + 0.085], 1) + mid
    wall = np.concatenate([top, low])
    f = grid_faces(2, 33)
    f = outwards(wall, f, np.tile(mid + (0, 0, 0.15), (66, 1)))[:, ::-1]
    m.add(wall, f, np.concatenate([shade(WORN, np.full(33, 0.42)), shade(DARK, np.full(33, 0.5))]))
    r, b = np.meshgrid(np.linspace(0, 1, 9), s, indexing='ij')
    floor = np.stack([0.225 * r * np.sin(b), 0.310 * r * np.cos(b), 0 * r + 0.085], -1).reshape(-1, 3) + mid
    m.add(floor, facing(floor, grid_faces(9, 33), np.array((0, 0, 1.0))), shade(WORN, 0.34 + 0.20 * (np.arange(9 * 33) // 33 % 2)))
    # Jewels in the floor.
    for x, y in ((-0.115, -0.235), (0.145, -0.150), (0.02, 0.225)):
        rivet(m, mid + (x, y, 0.092), (0, 0, 1), 0.022, LENS, 0.45)
    # The glass: three hoops, and what is mirrored in it.
    top_ = 0.175
    for y0 in (-0.125, 0.125):
        q = np.linspace(-np.pi / 2, np.pi / 2, 17)
        w = np.sqrt(1 - (y0 / BEZEL[1]) ** 2)
        wire(m, np.stack([BEZEL[0] * w * np.sin(q), 0 * q + y0, BEZEL[2] + top_ * w * np.cos(q)], 1) + mid, 0.0105, BRASS, 0.78, 5, (0.02, 1, 0.01))
    q = np.linspace(-np.pi / 2, np.pi / 2, 25)
    wire(m, np.stack([0 * q, BEZEL[1] * np.sin(q), BEZEL[2] + top_ * np.cos(q)], 1) + mid, 0.0105, BRASS, 0.78, 5, (1, 0.02, 0.01))
    for a0, a1, lift, w in ((0.35, 1.25, 0.62, 0.016), (0.55, 1.00, 0.44, 0.009), (3.6, 4.2, 0.55, 0.010)):
        b = np.linspace(a0, a1, 13)
        half = w * np.sin(np.linspace(0, np.pi, 13))
        rows = []
        for e in (-1, 1):
            h = lift + e * half / top_
            c = np.sqrt(1 - h ** 2)
            rows.append(np.stack([BEZEL[0] * c * np.sin(b), BEZEL[1] * c * np.cos(b), BEZEL[2] + top_ * h], 1) + mid)
        g = np.concatenate(rows)
        tr = outwards(g, grid_faces(2, 13), np.tile(mid + (0, 0, 0.1), (26, 1)))
        m.add(g, tr, shade(GLASS, 0.85))
        m.add(g, tr[:, ::-1], shade(GLASS, 0.6))
    return m


def wheel(r, teeth, spokes, thick, ramp, seed, hub=0.24):
    """A wheel of a watch that turns round z."""
    def make():
        m = Mesh(seed)
        k = teeth * 4
        a = np.arange(k) / k * 2 * np.pi
        edge = np.where(np.isin(np.arange(k) % 4, (0, 1)), r, r * 0.86)
        inner = np.full(k, r * 0.68)
        way = np.stack([np.sin(a), np.cos(a), 0 * a], 1)
        i, j = np.arange(k), (np.arange(k) + 1) % k
        for z, s in ((thick / 2, 1), (-thick / 2, -1)):
            pos = np.concatenate([way * inner[:, None], way * edge[:, None]]) + (0, 0, z)
            tri = np.concatenate([np.stack([i, j, j + k], 1), np.stack([i, j + k, i + k], 1)])
            m.add(pos, facing(pos, tri, np.array((0, 0, 1.0 * s))), np.concatenate([shade(ramp, np.full(k, 0.62)), shade(ramp, np.full(k, 0.85))]))
        for radius, s in ((edge, 1), (inner, -1)):
            pos = np.concatenate([way * radius[:, None] + (0, 0, thick / 2), way * radius[:, None] - (0, 0, thick / 2)])
            tri = np.concatenate([np.stack([i, j, j + k], 1), np.stack([i, j + k, i + k], 1)])
            q = pos[tri]
            flip = (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * way[tri[:, 0] % k]).sum(1) * s < 0
            tri[flip] = tri[flip][:, ::-1]
            m.add(pos, tri, shade(ramp, 0.42))
        for q in range(spokes):
            b = q * 2 * np.pi / spokes
            d, side = np.array((np.sin(b), np.cos(b), 0)), np.array((np.cos(b), -np.sin(b), 0))
            wire(m, [d * r * f + side * 0.10 * r * np.sin(f * 4) for f in (0.1, 0.3, 0.5, 0.72)], np.array((0.10, 0.075, 0.075, 0.10)) * r, ramp, 0.62, 4)
        turned(m, [(-thick, r * hub, ramp, 0.55), (thick * 0.8, r * hub, ramp, 0.80), (thick * 0.8, r * 0.13, STEEL, 0.80), (thick * 2.2, r * 0.11, STEEL, 0.90)], 12, along=(0, 0, 1))
        return m
    return make


def crown():
    """The knob that winds it: on a short stem, with a milled edge."""
    m = Mesh(6006)
    turned(m, [(-0.06, 0.045, WORN, 0.5), (0.055, 0.045, STEEL, 0.6), (0.055, 0.100, BRASS, 0.55), (0.070, 0.118, BRASS, 0.70), (0.165, 0.118, BRASS, 0.60), (0.182, 0.098, BRASS, 0.85), (0.190, 0.050, BRASS, 0.75), (0.215, 0.030, LENS, 0.7)], 14, knurl=(3,))
    return m


# --- in front of it: origin where the belly ends ---

CHEST = [(-0.16, 0.250, 0.190, 0.0), (-0.08, 0.335, 0.240, 0.010), (0.06, 0.350, 0.255, 0.016), (0.20, 0.300, 0.220, 0.010), (0.28, 0.200, 0.160, 0.0), (0.31, 0.110, 0.090, 0.0)]


def thorax():
    """A shield of brass with a scale along its front edge like that of a watch, green below."""
    m = Mesh(6007)
    hull = Hull(CHEST, 'y', 0.92)

    def colour(s, u, p):
        top = np.abs(s) < 1.75
        edge = np.abs(np.abs(s) - 1.75) < 0.12
        scale = (u > 0.60) & (u < 0.74) & (np.abs(np.sin(s * 11)) < 0.30)
        line = (np.abs(u - 0.57) < 0.018) | (np.abs(u - 0.20) < 0.018)
        brass = shade(BRASS, 0.52 + 0.16 * np.cos(s * 1.5) + 0.06 * noise(p, 4, 9).reshape(s.shape))
        return np.where(edge, shade(WORN, 0.4), np.where(top, np.where(scale | line, shade(DARK, 0.45), brass), shade(BELLY, 0.36 + 0.12 * np.cos(u * 25))))
    skin(m, hull, 27, 34, colour, 2)
    a = np.linspace(-1.75, 1.75, 21)
    for u, r in ((0.085, 0.020), (0.80, 0.017)):
        wire(m, hull.at(a, u) + hull.out(a, u) * 0.004, r, BRASS, 0.76)
    for s in (-1, 1):
        for u in (0.33, 0.47):
            c = hull.at(s * 1.35, u)
            rivet(m, c, hull.out(s * 1.35, u), 0.022, WORN, 0.75)
    return m


FACE = [(-0.10, 0.110, 0.090, 0.0), (-0.03, 0.215, 0.165, 0.004), (0.07, 0.250, 0.190, 0.010), (0.17, 0.235, 0.165, 0.004), (0.24, 0.170, 0.110, -0.014), (0.28, 0.070, 0.050, -0.030)]


def head():
    """What is left of it behind the lenses: a cap of brass, a bridge between the barrels, a small dark mouth."""
    m = Mesh(6008)
    hull = Hull(FACE, 'y', 0.9)

    def colour(s, u, p):
        brass = shade(BRASS, 0.50 + 0.14 * np.cos(s) + 0.06 * noise(p, 4, 11).reshape(s.shape))
        mouth = (np.abs(np.abs(s) - np.pi) < 1.0) & (u > 0.70)
        return np.where(mouth, shade(DARK, 0.3), np.where(np.abs(s) > 2.0, shade(BELLY, 0.40), np.where(np.abs(np.abs(s) - 0.35) < 0.05, shade(WORN, 0.4), brass)))
    skin(m, hull, 23, 28, colour, 3)
    wire(m, [(-0.17, 0.235, 0.125), (-0.07, 0.262, 0.150), (0.07, 0.262, 0.150), (0.17, 0.235, 0.125)], 0.022, BRASS, 0.78)
    for s in (-1, 1):  # where the feelers begin
        turned(m, [(0, 0.044, WORN, 0.5), (0.05, 0.036, BRASS, 0.7), (0.06, 0.020, STEEL, 0.6)], 10, (s * 0.115, 0.055, 0.165), (s * 0.25, 0.35, 1))
    return m


LENS_R = 0.150


def barrel():
    """A lens in its barrel: a milled ring, a step, the glass a little inside; its middle is dark."""
    m = Mesh(6010)
    turned(m, [(-0.12, 0.130, WORN, 0.45), (-0.02, 0.140, WORN, 0.55), (-0.02, 0.176, BRASS, 0.60), (0.075, 0.176, BRASS, 0.66), (0.075, 0.162, WORN, 0.45), (0.100, 0.162, WORN, 0.50), (0.100, 0.186, BRASS, 0.70), (0.150, 0.192, BRASS, 0.78), (0.165, 0.182, BRASS, 0.92), (0.165, LENS_R + 0.004, BRASS, 0.70)], 24, knurl=(3,), ends=False)
    # Inside, down to the glass.
    a = np.linspace(0, 2 * np.pi, 25)
    way = np.stack([np.sin(a), 0 * a, np.cos(a)], 1)
    wall = np.concatenate([way * (LENS_R + 0.004) + (0, 0.165, 0), way * LENS_R + (0, 0.120, 0)])
    m.add(wall, outwards(wall, grid_faces(2, 25), np.tile((0, 0.14, 0), (50, 1)))[:, ::-1], shade(DARK, 0.45))
    r, b = np.meshgrid(np.linspace(0, 1, 10), a, indexing='ij')
    glass = np.stack([LENS_R * r * np.sin(b), 0.120 + 0.050 * (1 - r ** 2), LENS_R * r * np.cos(b)], -1).reshape(-1, 3)
    r_, b_ = r.ravel(), b.ravel()
    light = 0.40 + 0.45 * np.clip(np.cos(b_ - 2.6), 0, 1) * r_ + 0.18 * (1 - r_)
    colour = np.where(r_ < 0.30, shade(DARK, 0.15), np.where(np.abs(r_ - 0.62) < 0.05, shade(LENS, light - 0.14), shade(LENS, light)))
    m.add(glass, facing(glass, grid_faces(10, 25), np.array((0, 1.0, 0))), colour)
    # Where the sky is mirrored in it.
    for x, z, w, h in ((-0.052, 0.062, 0.026, 0.018), (0.050, -0.060, 0.011, 0.009)):
        c = np.linspace(0, 2 * np.pi, 11)[:-1]
        ring = np.stack([x + w * np.cos(c) - 0.4 * h * np.sin(c), 0 * c, z + h * np.sin(c) + 0.3 * w * np.cos(c)], 1)
        ring[:, 1] = 0.123 + 0.050 * (1 - (ring[:, 0] ** 2 + ring[:, 2] ** 2) / LENS_R ** 2)
        pos = np.concatenate([ring, ring.mean(0, keepdims=True)])
        m.add(pos, facing(pos, np.stack([np.arange(10), (np.arange(10) + 1) % 10, np.full(10, 10)], 1), np.array((0, 1.0, 0))), shade(GLASS, 0.95))
    return m


def halo():
    """The ring of light round the glass."""
    m = Mesh(6011)
    a = np.linspace(0, 2 * np.pi, 33)
    way = np.stack([np.sin(a), 0 * a, np.cos(a)], 1)
    pos = np.concatenate([way * 0.112 + (0, 0.1445, 0), way * 0.140 + (0, 0.1325, 0)])
    m.add(pos, facing(pos, grid_faces(2, 33), np.array((0, 1.0, 0))), BLACK)
    return m


def lid():
    """Shut: leaves of steel that lie over each other, as in a camera."""
    m = Mesh(6012)
    for q in range(6):
        b = q * np.pi / 3
        a = np.linspace(b, b + 1.25, 7)
        pos = np.concatenate([[(0, 0.176, 0)], np.stack([0.152 * np.sin(a), 0.168 + 0.006 * np.linspace(0, 1, 7), 0.152 * np.cos(a)], 1)])
        tri = np.stack([np.zeros(6, int), np.arange(1, 7), np.arange(2, 8)], 1)
        m.add(pos, facing(pos, tri, np.array((0, 1.0, 0))), np.concatenate([shade(STEEL, np.array([0.30])), shade(STEEL, np.linspace(0.62, 0.34, 7))]))
    return m


def jaw():
    """A small pincer that bends inwards, to -x; the left one is the same turned over."""
    m = Mesh(6013)
    line = curve([(0.0, 0.0, 0), (0.035, 0.07, 0), (0.030, 0.14, 0), (-0.015, 0.195, 0)], 9)
    r = np.interp(np.linspace(0, 1, 9), (0, 0.4, 1), (0.026, 0.024, 0.006))
    wire(m, line, r, STEEL, 0.55, 7)
    for t in (4, 6):
        wire(m, [line[t], line[t] + (-0.022, 0.006, 0), line[t] + (-0.036, 0.004, 0)], (0.010, 0.007, 0.002), STEEL, 0.80, 5)
    return m


# --- feelers, tools and legs ---

FEELER, TOOL = 0.72, 0.26
THIGH, SHANK = 0.54, 0.82


def feeler():
    """A thin stem with two joints; its tip is at (0, FEELER, 0)."""
    m = Mesh(6014)
    line = curve([(0, 0, 0), (0, 0.16, 0.045), (0, 0.36, 0.075), (0, 0.56, 0.055), (0, FEELER, 0)], 17)
    wire(m, line, np.linspace(0.020, 0.012, 17), WORN, 0.70, 6, (1, 0.02, 0.02))
    for t, r in ((0, 0.030), (6, 0.027), (12, 0.024), (16, 0.022)):
        rivet(m, line[t], (0, 0, 1), r, BRASS, 0.75)
    return m


def driver():
    """A screwdriver: a grooved grip, a shaft, a flat tip."""
    m = Mesh(6015)
    turned(m, [(-0.02, 0.020, WORN, 0.5), (0.00, 0.034, BELLY, 0.6), (0.085, 0.038, BELLY, 0.65), (0.105, 0.024, BRASS, 0.8), (0.118, 0.013, STEEL, 0.6), (0.210, 0.012, STEEL, 0.75)], 10, knurl=(1,))
    pos = np.array([(x * w, y, z * t) for y, w, t in ((0.205, 0.010, 0.012), (0.232, 0.024, 0.010), (TOOL, 0.022, 0.003)) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    tri = [(i * 4 + j, i * 4 + (j + 1) % 4, i * 4 + 4 + (j + 1) % 4) for i in range(2) for j in range(4)] + [(i * 4 + j, i * 4 + 4 + (j + 1) % 4, i * 4 + 4 + j) for i in range(2) for j in range(4)] + [(8, 9, 10), (8, 10, 11)]
    m.add(pos, outwards(pos, np.array(tri), np.tile((0, 0.225, 0), (12, 1))), shade(STEEL, 0.85))
    return m


def spanner():
    """An open spanner."""
    m = Mesh(6016)
    wire(m, [(0, -0.02, 0), (0, 0.06, 0), (0, 0.15, 0)], (0.018, 0.015, 0.018), STEEL, 0.66, 6, (0.02, 0.01, 1))
    for s in (-1, 1):
        wire(m, curve([(0, 0.135, 0), (s * 0.050, 0.165, 0), (s * 0.058, 0.215, 0), (s * 0.036, TOOL, 0)], 8), np.linspace(0.024, 0.014, 8), STEEL, 0.78, 6)
    rivet(m, (0, 0.02, 0), (0, 0, 1), 0.028, BRASS, 0.8)
    return m


def thigh():
    """The upper half of a leg: green, with a plate of brass on its outer side."""
    m = Mesh(6017)
    line = curve([(0, 0, 0), (0, 0.18, 0.030), (0, 0.38, 0.026), (0, THIGH, 0)], 11)
    r = np.interp(np.linspace(0, 1, 11), (0, 0.30, 0.8, 1), (0.036, 0.062, 0.042, 0.032))
    p, f = tube(line, r * 0.80, r, 10, up=(0.02, 0, 1))
    m.add(p, f, shade(BELLY, np.append(np.tile(0.42 + 0.22 * np.sin(np.arange(10) / 10 * 2 * np.pi), 11), (0.3, 0.3))))
    n = 9
    t = np.linspace(0.08, 0.90, n)
    mid = np.stack([np.interp(t, np.linspace(0, 1, 11), line[:, i]) for i in range(3)], 1)
    rr = np.interp(t, np.linspace(0, 1, 11), r)
    rows = []
    for b in np.linspace(-1.15, 1.15, 7):
        w = np.sin(np.linspace(0.25, np.pi - 0.25, n)) ** 0.4
        rows.append(mid + np.stack([rr * 1.04 * np.sin(b * w), 0 * t, rr * 1.18 * np.cos(b * w)], 1))
    plate = np.concatenate(rows)
    b = np.repeat(np.abs(np.linspace(-1, 1, 7)), n)
    m.add(plate, facing(plate, grid_faces(7, n), np.array((0, 0, 1.0))), np.where(b > 0.9, shade(WORN, 0.5), shade(BRASS, 0.80 - 0.28 * b)))
    for y, r_ in ((0, 0.044), (THIGH, 0.040)):
        turned(m, [(-0.045, r_ * 0.8, WORN, 0.5), (-0.036, r_, BRASS, 0.7), (0.036, r_, BRASS, 0.7), (0.045, r_ * 0.8, WORN, 0.5)], 12, (0, y, 0), (1, 0, 0))
    return m


def shank():
    """The lower half: thin, with a comb of small teeth behind and two claws at its end."""
    m = Mesh(6018)
    line = curve([(0, 0, 0), (0, 0.25, 0.022), (0, 0.55, 0.016), (0, 0.745, 0.0)], 12)
    wire(m, line, np.interp(np.linspace(0, 1, 12), (0, 0.2, 1), (0.030, 0.038, 0.016)), BRASS, 0.60, 8)
    for t in np.linspace(0.30, 0.82, 6):
        c = np.array((0, 0.745 * t, 0.018))
        wire(m, [c - (0, 0, 0.022), c - (0, -0.022, 0.050), c - (0, -0.040, 0.066)], (0.011, 0.007, 0.002), WORN, 0.65, 5, (1, 0.02, 0.02))
    rivet(m, (0, 0.745, 0), (0, 0, 1), 0.024, STEEL, 0.6)
    for s in (-1, 1):
        wire(m, curve([(0, 0.745, 0), (s * 0.030, 0.790, 0.014), (s * 0.036, SHANK, -0.004)], 6), np.linspace(0.014, 0.004, 6), STEEL, 0.7, 5)
    return m


# --- the plates of the shell, as large as a human needs them; origin in the middle, +y outwards, +z up ---

def plate(seed, wide, high, dial, glow):
    """A piece of the case of a watch: corners cut off, a turned circle on it, rivets along its edge."""
    def make():
        m = Mesh(seed)
        n, k = 15, 15
        s, t = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide / 2 * np.interp(np.abs(s), (0, 0.72, 1), (1.0, 0.98, 0.66))
        x, z = t * w, -s * high / 2
        c = np.array((0, 0.10 if dial else -0.06)) * high
        r = np.hypot(x - c[0], z - c[1])
        y = -x ** 2 / (2 * 0.62) + 0.012 * (r < 0.17)
        pos = np.stack([x, y, z], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 1.0, 0)))
        if glow:
            edge = ((np.abs(t) > 0.82) | (np.abs(s) > 0.82)).ravel()
            tri = tri[edge[tri].all(1)]
            used, tri = np.unique(tri, return_inverse=True)
            grown = pos[used] * (1.06, 1, 1.05) - (0, 0.016, 0)
            m.add(grown, tri.reshape(-1, 3), BLACK)
            m.add(grown - (0, 0.004, 0), tri.reshape(-1, 3)[:, ::-1], BLACK)
            return m
        grain = noise(pos, 4, seed).reshape(s.shape)
        colour = np.where((np.abs(t) > 0.80) | (np.abs(s) > 0.80), shade(WORN, 0.62 + 0.1 * grain), shade(BRASS, 0.48 + 0.10 * grain + 0.10 * np.cos(z * 9)))
        cloth(m, pos, tri, colour.ravel(), shade(BELLY, 0.30 + 0.05 * grain).ravel(), 0.010)
        face = lambda px, pz: -px ** 2 / (2 * 0.62)
        for sx in (-0.88, 0.88):
            for sz in (-0.62, 0, 0.62):
                px, pz = sx * wide / 2, sz * high / 2
                rivet(m, (px, face(px, pz) + 0.004, pz), (0, 1, 0), 0.017, STEEL, 0.75)
        a = np.linspace(0, 2 * np.pi, 31)
        for rr, thick, ramp, tone in ((0.170, 0.011, BRASS, 0.85), (0.085, 0.008, WORN, 0.6)):
            px, pz = c[0] + rr * np.sin(a), c[1] + rr * np.cos(a)
            wire(m, np.stack([px, face(px, pz) + 0.014, pz], 1), thick, ramp, tone, 5, (0.02, 1, 0.01))
        for q in range(12):
            b = q * np.pi / 6
            line = [(c[0] + rr * np.sin(b), face(c[0] + rr * np.sin(b), 0) + 0.018, c[1] + rr * np.cos(b)) for rr in (0.115, 0.135, 0.152)]
            wire(m, line, (0.007, 0.007, 0.007) if q % 3 else (0.011, 0.011, 0.011), DARK if dial else STEEL, 0.6, 4, (0.02, 1, 0.01))
        return m
    return make


# --- what its powers use; origin in the middle ---

def screw():
    """A bolt with six sides."""
    m = Mesh(6031)
    turned(m, [(-0.045, 0.011, STEEL, 0.5), (0.020, 0.011, STEEL, 0.55)], 8, along=(0, 0, 1))
    turned(m, [(0.020, 0.024, STEEL, 0.6), (0.040, 0.024, STEEL, 0.7), (0.046, 0.018, STEEL, 0.85)], 6, along=(0, 0, 1))
    return m


def spring():
    m = Mesh(6032)
    a = np.linspace(0, 6 * 2 * np.pi, 73)
    wire(m, np.stack([0.026 * np.cos(a), 0.026 * np.sin(a), np.linspace(-0.075, 0.075, 73)], 1), 0.0052, STEEL, 0.70, 5)
    return m


def cog():
    m = wheel(0.052, 10, 4, 0.014, BRASS, 6033)()
    return m


def signal(r, angle, wide):
    """A bow of light that flies along +y; it bends round the y axis at (0, 0, 0) and is open at its sides."""
    def make():
        m = Mesh(6034)
        n = 15
        s = np.linspace(-1, 1, n)
        for q in range(2):
            a = s * angle / 2 + q * np.pi
            w = wide * np.cos(s * np.pi / 2 * 0.96) ** 0.6
            pos = np.concatenate([np.stack([(r + e * w) * np.sin(a), 0 * a + 0.02 * e, (r + e * w) * np.cos(a)], 1) for e in (-1, 1)])
            for side in (1, -1):
                m.add(pos + (0, 0.0008 * side, 0), facing(pos, grid_faces(2, n), np.array((0, 1.0, 0)) * side), BLACK)
        return m
    return make


PARTS = {'mz_belly': (small(belly), 1), 'mz_case': (small(case), 1), 'mz_window': (small(window), 1), 'mz_wheel_a': (small(wheel(0.150, 18, 5, 0.030, BRASS, 6003)), 1), 'mz_wheel_b': (small(wheel(0.100, 12, 4, 0.026, WORN, 6004)), 1), 'mz_wheel_c': (small(wheel(0.075, 9, 3, 0.022, STEEL, 6005)), 1), 'mz_crown': (small(crown), 1),
         'mz_thorax': (small(thorax), 1), 'mz_head': (small(head), 1), 'mz_barrel': (small(barrel), 1), 'mz_halo': (small(halo), 1), 'mz_lid': (small(lid), 1), 'mz_jaw': (small(jaw), 1),
         'mz_feeler': (small(feeler), 1), 'mz_driver': (small(driver), 1), 'mz_spanner': (small(spanner), 1), 'mz_thigh': (small(thigh), 1), 'mz_shank': (small(shank), 1),
         'mz_plate_a': (plate(6021, 0.60, 0.80, True, False), 1), 'mz_plate_b': (plate(6022, 0.58, 0.78, False, False), 1), 'mz_rim_a': (plate(6021, 0.60, 0.80, True, True), 1), 'mz_rim_b': (plate(6022, 0.58, 0.78, False, True), 1),
         # The powers: scripts/lib/aliens/minzu_powers.luau.
         'mz_cog': (cog, 1), 'mz_screw': (screw, 1), 'mz_spring': (spring, 1), 'mz_signal': (signal(0.11, 2.0, 0.012), 1)}

LIGHT = (1.0, 0.78, 0.40)
GLOWS = {'mz_halo': (40.0, LIGHT), 'mz_rim_a': (330.0, LIGHT), 'mz_rim_b': (330.0, LIGHT), 'mz_signal': (160.0, LIGHT)}
