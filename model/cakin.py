"""CAKIN, the fast alien, as triangle meshes. Metres, as large as he is: 2.0 m, leaning ahead.

Built like a greyhound: a deep narrow chest, hardly any waist, long haunches. Below the knee each leg is one
curved blade. Smooth ivory plates flow backwards over dark sinews; a red fin runs from the top of the head down to
the waist and never stands still; the head is a wedge with one thin slit of light across it.

Axes as for KORZAN: head, chest and hips have +x right, +y ahead, +z up; limbs go along +y from their upper
joint, arms with +x ahead, legs with +z ahead. What the powers use has its origin in its middle.
scripts/lib/racer.luau knows how long the limbs are.
"""
import numpy as np

import shapes
from shapes import Mesh, curve, noise, shade, tube
from tiles import Hull, facing, outline, ring_faces, under

IVORY, RED, DARK, SAND, DEEP, STEEL, WIND, BLACK = range(0, 128, 16)

THIGH, BLADE, BACK, UPPER, FORE = 0.53, 0.645, 0.60, 0.335, 0.33  # as in scripts/lib/aliens/cakin.luau


def palette():
    return shapes.palette(((142, 106, 54), (255, 246, 206)), ((84, 14, 10), (255, 128, 92)), ((11, 11, 15), (92, 94, 108)), ((92, 70, 42), (208, 178, 124)),
                          ((34, 5, 8), (146, 32, 22)), ((22, 23, 30), (176, 182, 200)), ((112, 104, 92), (250, 244, 228)), ((0, 0, 0), (0, 0, 0)))


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


# --- plates that flow along a body ---

def plate(m, hull, line, wide, ramp=IVORY, tone=0.62, lift=0.009, n=13, k=5, sink=0.007, rim=0.20, ridge=0.0):
    """A smooth plate that lies on `hull` along a line of (angle, place), as wide as `wide` says (metres to either
    side) and pointed where that is nothing. `ridge`: how much higher its middle is."""
    size = np.array([hull.round / 2 / np.pi, hull.long])
    c = curve(np.asarray(line, float) * size, n)
    along = np.gradient(c, axis=0)
    along /= np.maximum(np.linalg.norm(along, axis=1, keepdims=True), 1e-9)
    side = np.stack([along[:, 1], -along[:, 0]], 1)
    w = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(wide)), wide)
    t = np.linspace(-1, 1, k)
    over = np.concatenate([[-1.0], t, [1.0]])  # the outermost row on either side goes down into the body
    rows, tones = [], []
    for i in [0] + list(range(n)) + [n - 1]:
        end = len(rows) in (0, n + 1)
        q = (c[i] + over[:, None] * w[i] * side[i]) / size
        s = i / (n - 1)
        edge = 1 - np.maximum(np.abs(over), abs(2 * s - 1) ** 3) ** 6
        up = lift * (0.45 + 0.55 * edge) + ridge * (1 - np.abs(over)) * np.sin(np.pi * s) ** 0.5
        up[[0, -1]] = -sink
        if end:
            up[:] = -sink
        rows.append(hull.at(q[:, 0], q[:, 1]) + hull.out(q[:, 0], q[:, 1]) * up[:, None])
        tones.append(tone + rim * (1 - edge) - 0.10 * s + (0.0 if not end else -0.3) - 0.35 * (np.arange(k + 2) % (k + 1) == 0))
    pos = np.concatenate(rows)
    high = k + 2
    a = np.arange(high - 1)
    tri = np.concatenate([np.concatenate([np.stack([r * high + a, r * high + a + 1, r * high + high + a + 1], 1), np.stack([r * high + a, r * high + high + a + 1, r * high + high + a], 1)]) for r in range(n + 1)])
    mid = n // 2
    out = hull.out(*(c[mid] / size))
    p = pos[tri[(mid + 1) * 2 * (high - 1) + high // 2]]
    if np.cross(p[1] - p[0], p[2] - p[0]) @ out < 0:
        tri = tri[:, ::-1]
    m.add(pos, tri, shade(ramp, np.concatenate(tones) + 0.05 * noise(pos, 9, 3)))


def both(m, hull, line, wide, **more):
    """The same plate on either side."""
    for s in (-1, 1):
        plate(m, hull, [(a * s, u) for a, u in line], wide, **more)


def ribs(k, count):
    """Sinews round a limb: `k` metres deep, `count` of them."""
    return lambda a, u: k * np.sin(np.asarray(u) * count * 2 * np.pi + 1.5 * np.cos(a))


# --- the head: origin at the bottom of the skull; a wedge that lies along +y ---

HEAD = Hull([(-0.150, 0.016, 0.018, 0.104), (-0.125, 0.046, 0.050, 0.100), (-0.060, 0.076, 0.082, 0.094), (0.015, 0.084, 0.084, 0.088), (0.085, 0.072, 0.066, 0.076), (0.155, 0.051, 0.045, 0.062), (0.225, 0.030, 0.027, 0.049), (0.285, 0.010, 0.010, 0.041)], 'y', 0.86)
at_y = lambda y: (y + 0.150) / 0.435


def eye_line(a):
    """The slit goes over the bridge of the nose and back to both temples."""
    return at_y(0.128 - 0.105 * (np.abs(a) / 1.75) ** 1.5)


def head():
    m = Mesh(1001)
    under(m, HEAD, 17, 20, shade(DARK, 0.42), sink=0.004)
    plate(m, HEAD, [(0, at_y(0.090)), (0, at_y(0.00)), (0, at_y(-0.13))], (0.030, 0.050, 0.044, 0.012), tone=0.66, ridge=0.006, n=11)
    plate(m, HEAD, [(0, at_y(0.152)), (0, at_y(0.21)), (0, at_y(0.282))], (0.034, 0.028, 0.017, 0.004), tone=0.70, ridge=0.005, n=9)
    both(m, HEAD, [(1.12, at_y(0.055)), (1.10, at_y(-0.02)), (1.0, at_y(-0.125))], (0.012, 0.034, 0.030, 0.004), tone=0.60, n=11)
    both(m, HEAD, [(1.02, at_y(0.268)), (1.06, at_y(0.20)), (1.16, at_y(0.115))], (0.003, 0.011, 0.018, 0.016, 0.004), tone=0.66, n=9)
    both(m, HEAD, [(1.86, at_y(0.270)), (1.92, at_y(0.16)), (1.96, at_y(0.03)), (1.94, at_y(-0.10))], (0.003, 0.019, 0.036, 0.034, 0.005), tone=0.58, n=13)
    both(m, HEAD, [(1.42, at_y(0.000)), (1.44, at_y(-0.06)), (1.38, at_y(-0.128))], (0.003, 0.009, 0.002), ramp=RED, tone=0.55, lift=0.013, n=8, k=3)
    return m


def eyes():
    m = Mesh(1002)
    a = np.linspace(-1.75, 1.75, 25)
    half = 0.0075 * np.sqrt(np.clip(1 - (np.abs(a) / 1.78) ** 5, 0.03, 1)) / 0.435
    rows = [HEAD.at(a, eye_line(a) + half * k) + HEAD.out(a, eye_line(a)) * (0.0050 + 0.0045 * (1 - abs(k))) for k in (-1, 0, 1)]
    pos = np.concatenate(rows)
    i = np.arange(24)
    tri = np.concatenate([np.concatenate([np.stack([r * 25 + i, r * 25 + i + 1, r * 25 + i + 26], 1), np.stack([r * 25 + i, r * 25 + i + 26, r * 25 + i + 25], 1)]) for r in (0, 1)])
    m.add(pos, facing(pos, tri, np.array((0, 0.4, 1))), BLACK)
    return m


def neck():
    """Along +y, from the chest to the skull."""
    m = Mesh(1003)
    hull = Hull([(-0.050, 0.026, 0.028, 0), (-0.02, 0.054, 0.058, 0), (0.06, 0.047, 0.052, 0), (0.14, 0.043, 0.047, 0), (0.20, 0.044, 0.046, 0), (0.225, 0.022, 0.024, 0)], 'y', 1.0, ribs(0.0032, 7))
    under(m, hull, 34, 16, shade(DARK, 0.50), sink=0.0)
    both(m, hull, [(1.35, 0.14), (1.2, 0.5), (1.0, 0.90)], (0.004, 0.017, 0.012, 0.003), ramp=SAND, tone=0.62, lift=0.006, n=9, k=3)
    return m


# --- the chest and the hips ---

TORSO = Hull([(0.050, 0.036, 0.038, -0.018), (0.022, 0.082, 0.066, -0.012), (-0.040, 0.126, 0.104, 0.002), (-0.120, 0.140, 0.136, 0.022), (-0.205, 0.129, 0.146, 0.032), (-0.295, 0.101, 0.114, 0.018), (-0.385, 0.073, 0.078, -0.006), (-0.465, 0.066, 0.066, -0.014), (-0.545, 0.076, 0.070, -0.010), (-0.605, 0.072, 0.064, -0.006)], 'z', 0.92)
down = lambda z: (0.050 - z) / 0.655
SINEW = Hull(TORSO.r[::8], 'z', 0.92, lambda a, u: 0.0040 * np.sin(np.asarray(u) * 60 + 2.2 * np.cos(np.asarray(a) - 0.4)) * (np.asarray(u) > 0.42))


def torso():
    m = Mesh(1011)
    under(m, SINEW, 38, 18, shade(DARK, 0.46), sink=0.004)
    return m


def mantle():
    """The plates of the chest: a keel ahead, long ones that sweep back over the ribs, and one on either shoulder blade."""
    m = Mesh(1012)
    plate(m, TORSO, [(0, down(-0.005)), (0, down(-0.14)), (0, down(-0.285)), (0, down(-0.41))], (0.026, 0.052, 0.050, 0.026, 0.002), tone=0.68, ridge=0.012, n=14)
    for k, (z, more) in enumerate(((-0.045, 0.0), (-0.125, 0.01), (-0.205, 0.02), (-0.280, 0.03))):
        both(m, TORSO, [(0.52 - 0.02 * k, down(z + 0.010)), (1.15, down(z - 0.020)), (1.85, down(z - 0.062 - more)), (2.55 - 0.05 * k, down(z - 0.112 - more))], (0.006, 0.033, 0.034, 0.024, 0.003), tone=0.62 - 0.035 * k, n=12)
    both(m, TORSO, [(2.62, down(0.012)), (2.55, down(-0.055)), (2.66, down(-0.165)), (2.86, down(-0.26))], (0.008, 0.034, 0.028, 0.003), tone=0.58, lift=0.012, n=11)
    both(m, TORSO, [(0.55, down(-0.375)), (0.95, down(-0.415)), (1.45, down(-0.485)), (1.9, down(-0.560))], (0.003, 0.016, 0.016, 0.003), ramp=SAND, tone=0.60, n=9, k=3)
    return m


def shoulder():
    """A cap over the joint; origin in the shoulder, +x outwards on the right."""
    m = Mesh(1013)
    cap = Hull([(-0.062, 0.018, 0.020, 0), (-0.040, 0.050, 0.052, 0), (0.0, 0.062, 0.066, 0), (0.045, 0.054, 0.058, 0), (0.085, 0.030, 0.034, 0), (0.100, 0.008, 0.010, 0)], 'y', 0.95)
    under(m, cap, 9, 14, shade(DARK, 0.44), sink=0.004)
    for s in (0, np.pi):
        plate(m, cap, [(s, 0.06), (s, 0.45), (s, 0.97)], (0.010, 0.036, 0.034, 0.003), tone=0.66, ridge=0.006, n=9)
    for s in (np.pi / 2, -np.pi / 2):
        plate(m, cap, [(s, 0.06), (s, 0.45), (s, 0.97)], (0.010, 0.036, 0.034, 0.003), tone=0.64, ridge=0.006, n=9)
    return m


HIPS = Hull([(0.130, 0.068, 0.060, -0.004), (0.070, 0.086, 0.074, -0.002), (0.010, 0.104, 0.088, -0.006), (-0.050, 0.102, 0.086, -0.012), (-0.105, 0.066, 0.058, -0.010), (-0.135, 0.022, 0.024, -0.008)], 'z', 0.92)


def hips():
    m = Mesh(1021)
    under(m, HIPS, 13, 20, shade(DARK, 0.44), sink=0.004)
    both(m, HIPS, [(0.45, 0.14), (0.95, 0.30), (1.6, 0.46), (2.4, 0.44)], (0.004, 0.024, 0.032, 0.026, 0.004), tone=0.62, n=11)
    both(m, HIPS, [(0.30, 0.38), (0.42, 0.62), (0.35, 0.90)], (0.004, 0.022, 0.020, 0.003), tone=0.58, n=9)
    both(m, HIPS, [(2.75, 0.24), (2.62, 0.55), (2.85, 0.88)], (0.004, 0.026, 0.024, 0.004), tone=0.56, n=9)
    return m


# --- limbs, along +y ---

ARM = Hull([(-0.040, 0.024, 0.026, 0), (0.0, 0.043, 0.045, 0), (0.08, 0.044, 0.044, 0), (0.20, 0.033, 0.034, 0), (0.30, 0.030, 0.031, 0), (0.355, 0.016, 0.018, 0)], 'y', 1.0, ribs(0.0022, 9))
LOWER = Hull([(-0.032, 0.022, 0.024, 0), (0.0, 0.036, 0.036, 0), (0.07, 0.043, 0.039, 0), (0.18, 0.034, 0.031, 0), (0.29, 0.024, 0.023, 0), (0.345, 0.014, 0.015, 0)], 'y', 1.0, ribs(0.0020, 9))
HAUNCH = Hull([(-0.070, 0.040, 0.050, -0.006), (-0.015, 0.074, 0.098, -0.010), (0.08, 0.082, 0.116, -0.014), (0.21, 0.068, 0.096, -0.008), (0.35, 0.050, 0.066, 0.002), (0.47, 0.042, 0.050, 0.006), (0.555, 0.024, 0.030, 0.004)], 'y', 0.92, ribs(0.0026, 10))


def arm():
    m = Mesh(1031)
    under(m, ARM, 30, 14, shade(DARK, 0.50), sink=0.0)
    for s in (0, np.pi):
        plate(m, ARM, [(s, 0.20), (s, 0.52), (s, 0.88)], (0.003, 0.024, 0.019, 0.002), tone=0.62, lift=0.010, n=10)
    return m


def fore():
    """With a spur that lies back along the arm past the elbow."""
    m = Mesh(1032)
    under(m, LOWER, 30, 14, shade(DARK, 0.50), sink=0.0)
    for s in (0, np.pi):
        plate(m, LOWER, [(s, 0.10), (s, 0.45), (s, 0.92)], (0.004, 0.026, 0.019, 0.002), tone=0.64, lift=0.010, n=10)
    sheet(m, [(-0.030, 0.150, 0), (-0.056, 0.060, 0), (-0.088, -0.045, 0), (-0.128, -0.150, 0)], [0.012, 0.030, 0.026, 0.0], [0.007, 0.009, 0.006, 0.001], STEEL, 0.50, (0, 0, 1), 10)
    return m


def thigh():
    m = Mesh(1033)
    under(m, HAUNCH, 32, 16, shade(DARK, 0.48), sink=0.0)
    plate(m, HAUNCH, [(0, 0.10), (0, 0.40), (0, 0.93)], (0.006, 0.044, 0.034, 0.010), tone=0.66, lift=0.012, ridge=0.008, n=13)
    both(m, HAUNCH, [(1.35, 0.02), (1.45, 0.30), (1.50, 0.62), (1.35, 0.90)], (0.010, 0.056, 0.042, 0.020, 0.002), tone=0.62, lift=0.012, n=13)
    both(m, HAUNCH, [(2.55, 0.10), (2.50, 0.36), (2.45, 0.66)], (0.004, 0.030, 0.022, 0.002), ramp=SAND, tone=0.58, lift=0.008, n=9)
    return m


def sheet(m, line, wide, thick, ramp, tone, flat, n, edge=0.22, colour=None):
    """A blade along a line: `flat` is the way its broad side looks. Eight faces round it, with bevelled edges."""
    c = curve(line, n)
    t = np.linspace(0, 1, n)
    w, d = [np.interp(t, np.linspace(0, 1, len(v)), v) for v in (wide, thick)]
    along = np.gradient(c, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, np.asarray(flat, float))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    up = np.cross(side, along)
    ring = [(1, 0), (0.80, 1), (0, 1.25), (-0.80, 1), (-1, 0), (-0.80, -1), (0, -1.25), (0.80, -1)]
    for k in range(8):
        p, q = ring[k], ring[(k + 1) % 8]
        a, b = [c + side * (w * r[0])[:, None] + up * (d * r[1])[:, None] for r in (p, q)]
        pos = np.concatenate([a, b])
        i = np.arange(n - 1)
        tri = np.concatenate([np.stack([i, i + 1, i + n + 1], 1), np.stack([i, i + n + 1, i + n], 1)])
        out = side[n // 2] * (p[0] + q[0]) * w[n // 2] + up[n // 2] * (p[1] + q[1]) * w[n // 2]
        bevel = abs(p[0] + q[0]) > 1.2
        light = tone + (edge if bevel else 0) + 0.10 * np.sin(k * 1.7) + 0.06 * noise(pos, 7, 4)
        m.add(pos, facing(pos, tri, out), shade(ramp if colour is None else colour, light))


# From the knee back, down, and ahead again to the ground.
SWEEP = [(0, -0.015, -0.004), (0, 0.10, -0.030), (0, 0.24, -0.082), (0, 0.39, -0.136), (0, 0.52, -0.142), (0, 0.605, -0.092), (0, 0.638, -0.018), (0, 0.642, 0.045), (0, 0.630, 0.090)]


def blade():
    m = Mesh(1041)
    sheet(m, SWEEP, [0.034, 0.044, 0.043, 0.038, 0.035, 0.036, 0.039, 0.033, 0.0], [0.020, 0.017, 0.013, 0.011, 0.010, 0.010, 0.009, 0.006, 0.001], STEEL, 0.40, (0, 0, 1), 30)
    # A second leaf like that of a spring, behind the first.
    sheet(m, [(0, 0.05, -0.052), (0, 0.17, -0.096), (0, 0.30, -0.146), (0, 0.42, -0.176)], [0.020, 0.027, 0.022, 0.006], [0.007, 0.007, 0.005, 0.002], STEEL, 0.34, (0, 0, 1), 11)
    # The knee.
    knee = Hull([(-0.070, 0.014, 0.018, 0.010), (-0.045, 0.040, 0.044, 0.010), (0.0, 0.050, 0.054, 0.006), (0.050, 0.046, 0.046, -0.004), (0.110, 0.034, 0.030, -0.022), (0.145, 0.012, 0.012, -0.034)], 'y', 0.95)
    under(m, knee, 11, 14, shade(DARK, 0.46), sink=0.004)
    plate(m, knee, [(0, 0.04), (0, 0.42), (0, 0.96)], (0.010, 0.034, 0.028, 0.003), tone=0.68, lift=0.011, ridge=0.010, n=11)
    both(m, knee, [(1.45, 0.16), (1.5, 0.50), (1.5, 0.92)], (0.004, 0.026, 0.020, 0.002), tone=0.60, lift=0.008, n=9)
    return m


def edge():
    """The line of light along the back of the blade."""
    m = Mesh(1042)
    c = curve(SWEEP, 30)[8:24]
    along = np.gradient(c, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    back = np.cross((1, 0, 0), along)
    back *= np.sign(-back[:, 2:].mean())
    for s in (-1, 1):
        w = 0.0055 * np.sin(np.linspace(0.06, np.pi - 0.06, 16)) ** 0.4
        x = np.array((s * 0.018, 0, 0))
        for way in (1, -1):  # on both sides of the leaf
            pos = np.concatenate([c + x + back * way * 0.0155 - np.outer(w, (1, 0, 0)), c + x + back * way * 0.0155 + np.outer(w, (1, 0, 0))])
            i = np.arange(15)
            tri = np.concatenate([np.stack([i, i + 1, i + 17], 1), np.stack([i, i + 17, i + 16], 1)])
            m.add(pos, facing(pos, tri, back[8] * way), BLACK)
    return m


def hand(right):
    """Three long fingers and a thumb. The left palm looks along -z, the thumb is at +x."""
    def make():
        m = Mesh(1051)
        pos, tri = shapes.body_part(m, [(-0.025, 0.014, 0.012, 0.012, 0), (0.0, 0.022, 0.018, 0.017, 0), (0.05, 0.034, 0.019, 0.018, 0), (0.085, 0.032, 0.015, 0.016, 0), (0.105, 0.016, 0.008, 0.010, 0)], 10, 10, 0.001, 5, 0.9)
        m.add(pos, tri, shade(DARK, 0.50))
        for k, x in enumerate((-0.024, 0.001, 0.026)):
            long = (0.92, 1.05, 0.97)[k]
            pts = [(x * 0.9, 0.080, 0.0), (x * 1.15, 0.080 + 0.052 * long, -0.004), (x * 1.2, 0.080 + 0.092 * long, -0.026), (x * 1.1, 0.080 + 0.116 * long, -0.058)]
            pos, tri = tube(curve(pts, 9), np.interp(np.linspace(0, 1, 9), (0, 0.4, 0.8, 1), (0.0125, 0.0105, 0.0085, 0.002)), np.interp(np.linspace(0, 1, 9), (0, 0.4, 0.8, 1), (0.0125, 0.011, 0.009, 0.002)), 7, up=(1, 0, 0))
            m.add(pos, tri, shade(DARK, np.interp(pos[:, 1], (0.08, 0.20), (0.45, 0.75))))
        pos, tri = tube(curve([(0.026, 0.026, -0.004), (0.050, 0.056, -0.012), (0.054, 0.088, -0.030), (0.046, 0.108, -0.046)], 8), np.linspace(0.013, 0.004, 8), np.linspace(0.013, 0.004, 8), 7, up=(0, 0, 1))
        m.add(pos, tri, shade(DARK, 0.55))
        back = Hull([(-0.02, 0.016, 0.014, 0), (0.02, 0.028, 0.019, 0), (0.06, 0.035, 0.020, 0), (0.10, 0.022, 0.012, 0)], 'y', 0.9)
        plate(m, back, [(0, 0.05), (0, 0.45), (0, 0.98)], (0.006, 0.020, 0.019, 0.003), tone=0.62, lift=0.004, n=8)
        if right:
            m.pos = [p * (1, 1, -1) for p in m.pos]
            m.nor = [p * (1, 1, -1) for p in m.nor]
            m.tri = [t[:, ::-1] for t in m.tri]
        return m
    return make


# --- the fin: leaves one behind the other; origin in the middle of the root, +y up the spine, +z outwards ---

def leaf(seed, high, long, back):
    """Rays that lie back, with skin between them; it is a little bent, and seen from both sides."""
    def make():
        m = Mesh(seed)
        rays, up = 5, 9
        s, t = np.meshgrid(np.linspace(0, 1, 4 * (rays - 1) + 1), np.linspace(0, 1, up), indexing='ij')
        root = long * (0.5 - s)
        tall = high * (0.52 + 0.48 * np.sin(np.pi * (0.18 + 0.62 * s)))
        notch = 1 - 0.13 * np.abs(np.sin(s * (rays - 1) * np.pi)) * t ** 3  # the skin hangs between the rays
        z = tall * t * notch
        y = root - back * tall * t ** 1.35
        x = 0.022 * np.sin(np.pi * s) * t ** 1.5 + 0.0035 * np.cos(s * (rays - 1) * 2 * np.pi) * t
        pos = np.stack([x, y, z - 0.020 * (1 - t)], -1).reshape(-1, 3)
        n = len(s)
        i, j = [v.ravel() for v in np.meshgrid(np.arange(n - 1), np.arange(up - 1), indexing='ij')]
        a, b, c, d = i * up + j, i * up + j + 1, (i + 1) * up + j + 1, (i + 1) * up + j
        tri = np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])
        ray = np.abs(np.cos(s * (rays - 1) * np.pi)) ** 6
        light = shade(RED, 0.30 + 0.46 * t ** 1.4 - 0.10 * ray * (1 - t) + 0.05 * np.sin(s * 9))
        for side in (1, -1):
            m.add(pos + (0.0016 * side, 0, 0), facing(pos, tri, np.array((side, 0, 0))), light.ravel())
        for k in range(rays):
            q = k * 4
            line = np.stack([x[q], y[q], z[q] - 0.020 * (1 - t[q])], 1)
            p, f = tube(line, np.linspace(0.0060, 0.0014, up), np.linspace(0.0060, 0.0014, up), 5, up=(1, 0, 0))
            m.add(p, f, shade(DEEP, 0.45 + 0.4 * np.clip(p[:, 2] / high, 0, 1)))
        return m
    return make


# --- the plates of the shell he comes out of: origin in the middle, +y outwards, +z up ---

def scale(seed, wide, high, lean, glow):
    """A long ivory plate drawn out to a point, bent round the body; the wind has bent it to one side."""
    def make():
        m = Mesh(seed)
        curl = lambda x, z, lift: np.stack([x, lift - x ** 2 / (2 * 0.56), z], -1)
        n, k = 13, 7
        s, t = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide / 2 * np.sin(np.pi * np.clip(0.07 + 0.88 * s, 0, 1)) ** 0.42
        x, z = t * w + lean * (s - 0.5) ** 2 * 2 - lean * 0.2, (s - 0.5) * high
        i, j = [v.ravel() for v in np.meshgrid(np.arange(n - 1), np.arange(k - 1), indexing='ij')]
        a, b, c, d = i * k + j, i * k + j + 1, (i + 1) * k + j + 1, (i + 1) * k + j
        tri = np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])
        if glow:
            # Only a frame: from behind, the plate is to be seen, not a lamp.
            side, end = (np.abs(t) > 0.6).ravel(), (np.abs(2 * s - 1) > 0.8).ravel()
            tri = tri[side[tri].all(1) | end[tri].all(1)]
            used, tri = np.unique(tri, return_inverse=True)
            tri = tri.reshape(-1, 3)
            grown = curl(x * 1.08, z * 1.05, -0.016).reshape(-1, 3)[used]
            m.add(grown, facing(grown, tri, np.array((0, 1.0, 0))), BLACK)
            m.add(grown - (0, 0.004, 0), facing(grown, tri, np.array((0, -1.0, 0))), BLACK)
            return m
        edge = 1 - np.maximum(np.abs(t), np.abs(2 * s - 1) ** 4) ** 5
        out = curl(x, z, 0.0) + np.stack([0 * x, 0.024 * edge + 0.030 * (1 - np.abs(t)) * np.sin(np.pi * s), 0 * x], -1)
        out = out.reshape(-1, 3)
        m.add(out, facing(out, tri, np.array((0, 1.0, 0))), shade(IVORY, 0.60 + 0.24 * (1 - edge).ravel() - 0.12 * (1 - np.abs(t.ravel())) + 0.05 * noise(out, 5, 6)))
        inner = curl(x, z, -0.012).reshape(-1, 3)
        m.add(inner, facing(inner, tri, np.array((0, -1.0, 0))), shade(DARK, 0.45))
        rim = np.concatenate([np.arange(k), np.arange(1, n) * k + k - 1, (n - 1) * k + np.arange(k - 2, -1, -1), np.arange(n - 2, 0, -1) * k])
        wall = np.concatenate([out[rim], inner[rim]])
        faces = ring_faces(len(rim), 1)
        p = wall[faces]
        turn = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) - out.mean(0))).sum(1) < 0
        faces[turn] = faces[turn][:, ::-1]
        m.add(wall, faces, np.concatenate([shade(SAND, np.full(len(rim), 0.6)), shade(SAND, np.full(len(rim), 0.3))]))
        for r in (0.30, 0.60):  # two seams of red across it
            q = int(round(r * (n - 1)))
            line = out.reshape(n, k, 3)[q, 1:-1] + (0, 0.004, 0)
            sheet(m, line, [0.001, 0.010, 0.001], [0.002, 0.004, 0.002], RED, 0.55, (0, 1, 0), 8)
        return m
    return make


# --- what his powers use; origin in the middle ---

def streak(long, wide, seed):
    """A line of light along +y, seen from all sides: two flat ribbons that cross. It thins out to both ends."""
    def make():
        m = Mesh(seed)
        n = 9
        y = np.linspace(-long / 2, long / 2, n)
        w = wide * np.sin(np.linspace(0.10, np.pi - 0.10, n)) ** 0.5
        i = np.arange(n - 1)
        for a in (0.4, 0.4 + np.pi / 2):
            side, out = np.array((np.cos(a), 0, np.sin(a))), np.array((-np.sin(a), 0, np.cos(a)))
            pos = np.concatenate([np.outer(y, (0, 1, 0)) - np.outer(w, side), np.outer(y, (0, 1, 0)) + np.outer(w, side)])
            tri = np.concatenate([np.stack([i, i + 1, i + n + 1], 1), np.stack([i, i + n + 1, i + n], 1)])
            for s in (1, -1):
                m.add(pos + out * 0.0008 * s, facing(pos, tri, out * s), BLACK)
        return m
    return make


def gust(seed, r, angle, high, ramp, strands=7, wide=0.060):
    """Air that goes round: a bundle of streaks, each on a circle of about `r` metres round the z axis, which is at
    (0, -r, 0). They are blown round towards +x, thick in front and thin behind, and seen from all sides."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        n, k = 15, 3
        i, j = [v.ravel() for v in np.meshgrid(np.arange(n - 1), np.arange(k - 1), indexing='ij')]
        a_, b, c, d = i * k + j, i * k + j + 1, (i + 1) * k + j + 1, (i + 1) * k + j
        tri = np.concatenate([np.stack([a_, b, c], 1), np.stack([a_, c, d], 1)])
        s, t = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        for q in range(strands):
            long = angle * rng.uniform(0.55, 0.95)
            a = (s - 0.5) * long + rng.uniform(-0.5, 0.5) * (angle - long)
            w = wide * rng.uniform(0.45, 1.0) * np.sin(np.pi * np.clip(0.02 + 0.96 * s ** 2.2, 0, 1)) ** 0.7
            z = ((q + 0.5) / strands - 0.5) * high + 0.10 * high * (s - 0.5) + t * w * 0.75
            far = r * rng.uniform(0.93, 1.07) + t * w * 0.65 + 0.012 * np.sin(s * 9 + q)
            pos = np.stack([far * np.sin(a), far * np.cos(a) - r, z], -1).reshape(-1, 3)
            light = shade(ramp, 0.60 + 0.32 * s + 0.06 * t).ravel() if ramp != BLACK else BLACK
            for side in (1, -1):
                m.add(pos + (0, 0.003 * side, 0), facing(pos, tri, np.array((0, side, 0))), light)
        return m
    return make


def flash(seed, r, wide):
    """What is seen where he hits: a crescent across his way, bent ahead (+y)."""
    def make():
        m = Mesh(seed)
        n = 19
        a = np.linspace(-1.25, 1.25, n)
        w = wide * np.cos(a / 1.27 * np.pi / 2) ** 0.8
        for tilt in (0.0, 0.5, -0.5):
            c, s = np.cos(tilt), np.sin(tilt)
            line = lambda k: np.stack([(r + k * w) * np.sin(a), (r + k * w) * np.cos(a) - r * 0.6, 0 * a], 1) @ np.array([(c, 0, s), (0, 1, 0), (-s, 0, c)])
            pos = np.concatenate([line(-1), line(1)])
            i = np.arange(n - 1)
            tri = np.concatenate([np.stack([i, i + 1, i + n + 1], 1), np.stack([i, i + n + 1, i + n], 1)])
            up = np.array((-s, 0, c))
            for side in (1, -1):
                m.add(pos + up * 0.001 * side, facing(pos, tri, up * side), BLACK)
        return m
    return make


def spark(long, wide):
    """A thin glint; it flies along +z."""
    def make():
        m = Mesh(1099)
        a = np.arange(4) * np.pi / 2
        ring = np.stack([np.cos(a) * wide, np.sin(a) * wide, 0 * a], 1)
        pos = np.vstack([ring, (0, 0, long / 2), (0, 0, -long / 2)])
        tri = np.array([(k, (k + 1) % 4, 4) for k in range(4)] + [((k + 1) % 4, k, 5) for k in range(4)])
        m.add(pos, tri, BLACK)
        return m
    return make


# --- his copies: the whole body, cut into thin level slices of light ---

def frame_of(x, y):
    y = unit(y)
    x = np.asarray(x, float)
    x = unit(x - y * (x @ y))
    return np.stack([x, y, np.cross(x, y)], 1)


def bent(a, b, one, two, way):
    """The joint between two bones from `a` to `b`, which points `way`."""
    d = b - a
    far = min(np.linalg.norm(d), one + two - 1e-3)
    d = unit(d)
    way = unit(np.asarray(way, float) - d * (d @ np.asarray(way, float)))
    forth = (one ** 2 - two ** 2 + far ** 2) / (2 * far)
    return a + d * forth + way * np.sqrt(max(0, one ** 2 - forth ** 2)), a + d * far


def figure(low, lean, tips, arms):
    """The hulls of the whole body in a pose: [(hull, where, axes)]. low: the hips over the ground; lean: radians;
    tips: where the blades stand, (ahead, up); arms: the ways of the upper arm and the forearm (out, ahead, up)."""
    pelvis = np.array((0, 0, low))
    z = np.array((0, np.sin(lean), np.cos(lean)))
    y = np.array((0, np.cos(lean), -np.sin(lean)))
    trunk = np.stack([(1, 0, 0), y, z], 1)
    top = pelvis + z * BACK
    skull = top + unit(z * 0.5 + np.array((0, 0.35, 0.5))) * 0.17
    out = [(TORSO, top, trunk), (HIPS, pelvis, trunk), (HEAD, skull, np.eye(3))]
    for s, tip, (one, two) in zip((-1, 1), tips, arms):
        hip = pelvis + (0.095 * s, 0, -0.02)
        knee, foot = bent(hip, np.array((0.095 * s, *tip)), THIGH, BLADE, (0, 1, 0.1))
        out += [(HAUNCH, hip, frame_of((1, 0, 0), knee - hip)), (SHANK, knee, frame_of((1, 0, 0), foot - knee))]
        joint = top + trunk @ np.array((0.160 * s, 0, -0.05))
        elbow = joint + unit(np.array(one) * (s, 1, 1)) * UPPER
        out += [(ARM, joint, frame_of((0, 1, 0.01), elbow - joint)), (LOWER, elbow, frame_of((0, 1, 0.01), np.array(two) * (s, 1, 1)))]
    return out


class Bent:
    """The blade as a hull: its axis is not straight."""

    def grid(self, rings, sides):
        c = curve(SWEEP, rings)
        a = np.arange(sides) / sides * 2 * np.pi
        along = np.gradient(c, axis=0)
        along /= np.linalg.norm(along, axis=1, keepdims=True)
        up = np.cross((1, 0, 0), along)
        return c[:, None] + np.cos(a)[None, :, None] * np.array((0.038, 0, 0)) + np.sin(a)[None, :, None] * up[:, None] * 0.016


SHANK = Bent()


def slices(pose, pitch, thick, seed, high):
    """Open rings, one over the other, where level planes cut the body; origin at `high` over the ground."""
    def make():
        m = Mesh(seed)
        sides, count = 16, 8
        for hull, at, axes in figure(*pose):
            if isinstance(hull, Bent):
                p = hull.grid(20, sides)
            else:
                a = np.arange(sides) / sides * 2 * np.pi
                u = np.linspace(0.0, 1.0, 20)
                p = hull.at(np.tile(a, (20, 1)), np.repeat(u[:, None], sides, 1))
            p = at + p @ axes.T
            i, j = [v.ravel() for v in np.meshgrid(np.arange(19), np.arange(sides), indexing='ij')]
            n = (j + 1) % sides
            pairs = np.concatenate([np.stack([p[i, j], p[i + 1, j]], 1), np.stack([p[i, j], p[i, n]], 1), np.stack([p[i, j], p[i + 1, n]], 1)])
            for level in np.arange(pitch / 2, p[..., 2].max(), pitch):
                d = pairs[..., 2] - level
                cut = pairs[(d[:, 0] * d[:, 1] < 0)]
                if len(cut) < 4:
                    continue
                k = (level - cut[:, 0, 2]) / (cut[:, 1, 2] - cut[:, 0, 2])
                q = (cut[:, 0] + (cut[:, 1] - cut[:, 0]) * k[:, None])[:, :2]
                way = np.arange(count) / count * 2 * np.pi
                q = q[(q @ np.stack([np.cos(way), np.sin(way)])).argmax(0)]  # the outermost to each side
                ring = lambda z: np.column_stack([q, np.full(count, z - high)])
                pos = np.concatenate([ring(level - thick / 2), ring(level + thick / 2)])
                a = np.arange(count)
                b = (a + 1) % count
                m.add(pos, np.concatenate([np.stack([a, b, b + count], 1), np.stack([a, b + count, a + count], 1)]), BLACK)
        return m
    return make


STAND = (0.975, 0.42, ((0.13, 0.0), (0.13, 0.0)), (((0.20, -0.15, -1), (0.05, 0.45, -1)), ((0.20, -0.15, -1), (0.05, 0.45, -1))))
STRETCH = (0.96, 0.98, ((0.62, 0.16), (-0.72, 0.30)), (((0.35, -0.85, -0.25), (0.12, -0.95, 0.05)), ((0.35, -0.85, -0.10), (0.12, -0.95, 0.20))))
MIDDLE = 1.0  # metres the origin of a copy is over the ground

body = {
    'ck_eyes': eyes, 'ck_edge': edge, 'ck_hand_l': hand(False), 'ck_hand_r': hand(True), 'ck_neck': neck, 'ck_shoulder': shoulder, 'ck_hips': hips, 'ck_arm': arm, 'ck_fore': fore, 'ck_thigh': thigh, 'ck_blade': blade,
    'ck_head': head, 'ck_torso': torso, 'ck_mantle': mantle, 'ck_leaf_a': leaf(1061, 0.250, 0.175, 0.80), 'ck_leaf_b': leaf(1062, 0.185, 0.165, 0.95), 'ck_leaf_c': leaf(1063, 0.120, 0.160, 1.15),
}

# Name: the shape, and how many files it is cut into. scripts/lib/aliens/cakin.luau knows these names.
PARTS = {name: (make, 1) for name, make in body.items()}
PARTS.update({
    'ck_plate_a': (scale(1071, 0.62, 0.89, 0.07, False), 1), 'ck_plate_b': (scale(1072, 0.60, 0.86, -0.08, False), 1), 'ck_rim_a': (scale(1071, 0.62, 0.89, 0.07, True), 1), 'ck_rim_b': (scale(1072, 0.60, 0.86, -0.08, True), 1),
    # The powers: scripts/lib/aliens/cakin_powers.luau.
    'ck_trail_a': (streak(2.95, 0.030, 1081), 1), 'ck_trail_b': (streak(2.95, 0.013, 1082), 1), 'ck_pale_a': (streak(2.95, 0.020, 1083), 1), 'ck_pale_b': (streak(2.95, 0.009, 1084), 1),
    'ck_ghost_a': (slices(STAND, 0.058, 0.026, 1085, MIDDLE), 1), 'ck_ghost_b': (slices(STAND, 0.058, 0.009, 1086, MIDDLE), 1), 'ck_dash_a': (slices(STRETCH, 0.050, 0.022, 1087, MIDDLE), 1), 'ck_dash_b': (slices(STRETCH, 0.050, 0.008, 1088, MIDDLE), 1),
    'ck_gust_a': (gust(1091, 1.0, 2.2, 0.55, WIND, 8, 0.050), 1), 'ck_gust_b': (gust(1092, 1.9, 1.55, 0.80, WIND, 8, 0.065), 1), 'ck_gust_c': (gust(1093, 2.9, 1.02, 0.95, WIND, 8, 0.080), 1), 'ck_glow_gust': (gust(1094, 1.9, 1.5, 0.60, BLACK, 3, 0.030), 1),
    'ck_flash': (flash(1095, 0.85, 0.060), 1), 'ck_spark': (spark(0.34, 0.012), 1),
})

EMBER, PALE = (1.0, 0.22, 0.09), (1.0, 0.74, 0.44)
GLOWS = {'ck_eyes': (430.0, (1.0, 0.34, 0.14)), 'ck_edge': (260.0, EMBER), 'ck_trail_a': (300.0, EMBER), 'ck_trail_b': (170.0, EMBER), 'ck_pale_a': (240.0, PALE), 'ck_pale_b': (140.0, PALE), 'ck_ghost_a': (230.0, EMBER), 'ck_ghost_b': (150.0, EMBER),
         'ck_dash_a': (230.0, EMBER), 'ck_dash_b': (150.0, EMBER), 'ck_glow_gust': (260.0, EMBER), 'ck_flash': (420.0, PALE), 'ck_spark': (400.0, PALE), 'ck_rim_a': (330.0, EMBER), 'ck_rim_b': (330.0, EMBER)}
