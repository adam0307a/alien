"""IZBAR, the predator, as triangle meshes. Metres, as large as he is: 1.3 m at the shoulder, on four legs.

The shoulders of a hyena and the head of a lynx, in shaggy dark green fur; slabs of mossy stone along the spine that
can stand up; long thin ears; on both cheeks feelers with a light at their tips; amber eyes; a forked tail.

Axes: chest, loin, hips, neck, head, jaw, paws and toes have +x right, +y ahead, +z up. The neck, the tail and the
limbs go along +y from their upper joint, limbs with +z ahead. An ear stands up along +z and opens to +y. A slab goes
along +y from its hinge, +z is its upper side. One leg serves both sides. What the powers use has its origin in the
middle. scripts/lib/beast.luau puts them together and knows how long they are.
"""
import numpy as np

import shapes
from shapes import Mesh, ball, curve, noise, shade, smooth, tube
from sisvel import grid_faces
from tiles import facing

FUR, PALE, STONE, MOSS, NIGHT, CLAW, GUM, BLACK = range(0, 128, 16)


def palette():
    return shapes.palette(((12, 17, 12), (118, 142, 110)), ((48, 50, 36), (192, 188, 146)), ((44, 43, 32), (186, 182, 146)), ((18, 30, 14), (104, 128, 56)),
                          ((6, 6, 6), (60, 56, 48)), ((84, 72, 48), (246, 236, 200)), ((52, 14, 14), (176, 78, 66)), ((0, 0, 0), (0, 0, 0)))


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def barrel(rows, rings, sides, wave, seed, square=1.0):
    """Rows of (y, half width, height above, height below, middle), smoothed into a lumpy hull. Its cuts stay upright
    where the middle rises, however much; those of shapes.body_part do not."""
    r = curve(rows, rings)
    r[:, 1:4] = np.maximum(r[:, 1:4], 0.01)
    a = np.arange(sides) / sides * 2 * np.pi
    x, z = [np.sign(v) * np.abs(v) ** square for v in (np.cos(a), np.sin(a))]
    ring = lambda k: np.stack([x * r[k, 1], 0 * x + r[k, 0], r[k, 4] + z * np.where(z > 0, r[k, 2], r[k, 3])], 1)
    pos = np.concatenate([ring(k) for k in range(rings)] + [np.array([(0, r[0, 0], r[0, 4]), (0, r[-1, 0], r[-1, 4])])])
    i, j = [v.ravel() for v in np.meshgrid(np.arange(rings - 1), np.arange(sides), indexing='ij')]
    k = (j + 1) % sides
    e, g = np.arange(sides), (np.arange(sides) + 1) % sides
    last = (rings - 1) * sides
    tri = np.concatenate([np.stack([i * sides + j, i * sides + sides + k, i * sides + k], 1), np.stack([i * sides + j, i * sides + sides + j, i * sides + sides + k], 1),
                          np.stack([0 * e + rings * sides, e, g], 1), np.stack([0 * e + rings * sides + 1, last + g, last + e], 1)])
    q = pos[tri]
    if (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * (q.mean(1) - pos.mean(0))).sum() < 0:
        tri = tri[:, ::-1]
    return pos + smooth(pos, tri) * (noise(pos, 1.1, seed) * wave)[:, None], tri


def locks(m, pos, tri, count, long, wide, flow, colour, lift=0.20, where=None, wild=0.16):
    """Locks of fur lying on a surface along `flow` (one direction, or a function of the places). `long`, `wide`:
    metres, or functions of the places; `colour`: a function of the places and of how far to the tip, to a palette place."""
    rng, nor = m.rng, smooth(pos, tri)
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    if where is not None:
        area = area * where((a + b + c) / 3)
    pick = rng.choice(len(tri), count, p=area / area.sum())
    u, v = rng.random(count), rng.random(count)
    swap = u + v > 1
    u[swap], v[swap] = 1 - u[swap], 1 - v[swap]
    root = a[pick] + (b - a)[pick] * u[:, None] + (c - a)[pick] * v[:, None]
    n = unit(nor[tri[pick]].mean(1))
    way = np.broadcast_to(np.asarray(flow(root) if callable(flow) else flow, float), root.shape) + rng.normal(0, wild, root.shape)
    way = unit(way - n * (way * n).sum(1, keepdims=True))
    size = lambda s: (s(root) if callable(s) else np.full(count, s)) * rng.uniform(0.7, 1.25, count)
    length, half = size(long)[:, None], size(wide)[:, None] / 2
    side = np.cross(way, n)
    out = unit(way + n * lift)
    root = root - n * 0.006
    p = np.stack([root - side * half, root + side * half, root + out * length * 0.34 + n * half * 0.75, root + out * length - n * length * lift * 0.45], 1)
    base = np.arange(count)[:, None] * 4
    tris = np.concatenate([base + f for f in ((0, 1, 2), (0, 2, 3), (2, 1, 3), (1, 0, 3))])
    # Each face looks away from the middle of its lock.
    q = p.reshape(-1, 3)
    middle = p.mean(1)
    f = q[tris]
    turned = (np.cross(f[:, 1] - f[:, 0], f[:, 2] - f[:, 0]) * (f.mean(1) - np.tile(middle, (4, 1)))).sum(1) < 0
    tris[turned] = tris[turned][:, ::-1]
    normals = unit(np.stack([n - side * 0.55, n + side * 0.55, n, n + way * 0.35], 1)).reshape(-1, 3)
    along = np.tile([0.0, 0.0, 0.45, 1.0], count)
    tone = np.repeat(rng.uniform(-0.07, 0.07, count), 4)
    m.add(q, tris, colour(np.repeat(root, 4, 0), along, tone), normals)


def coat(low, high, belly=-0.10, band=0.0, step=9.0, axis=1, turn=0.0):
    """Colours of fur: dark on the back, pale below `belly` (z), with dark bands across `axis`. Returns the colours of
    the skin and those of the locks."""
    def tone(p):
        stripes = np.sin(p[:, axis] * step * 2 * np.pi + 1.4 * noise(p, 1.6, 71) + turn)
        return low + 0.5 * (high - low) + 0.10 * noise(p, 2.4, 72) - band * np.clip(stripes, 0, 1) ** 0.6

    def pale(p):
        return p[:, 2] < belly + 0.035 * noise(p, 5, 73)

    skin = lambda p: np.where(pale(p), shade(PALE, 0.22 + 0 * p[:, 0]), shade(FUR, tone(p) - 0.12))
    lock = lambda p, t, more: np.where(pale(p), shade(PALE, 0.20 + 0.42 * t + more), shade(FUR, tone(p) - 0.10 + (high - low) * 0.75 * t + more))
    return skin, lock


# --- the trunk: three pieces that bend against each other ---

CHEST = [(-0.45, 0.130, 0.130, 0.130, -0.020), (-0.38, 0.188, 0.205, 0.195, -0.012), (-0.20, 0.235, 0.268, 0.262, -0.005), (0.00, 0.268, 0.345, 0.318, 0.0), (0.16, 0.266, 0.365, 0.300, 0.012), (0.33, 0.222, 0.280, 0.235, 0.030), (0.41, 0.165, 0.200, 0.160, 0.050), (0.44, 0.095, 0.110, 0.090, 0.060)]
LOIN = [(-0.35, 0.120, 0.120, 0.110, 0.010), (-0.28, 0.168, 0.182, 0.165, 0.012), (-0.10, 0.178, 0.196, 0.172, 0.022), (0.10, 0.190, 0.208, 0.198, 0.012), (0.27, 0.196, 0.210, 0.212, 0.0), (0.35, 0.130, 0.130, 0.140, 0.0)]
HIPS = [(-0.31, 0.055, 0.060, 0.060, 0.020), (-0.28, 0.120, 0.120, 0.130, 0.015), (-0.20, 0.175, 0.175, 0.185, 0.005), (-0.06, 0.205, 0.202, 0.205, 0.0), (0.08, 0.204, 0.206, 0.196, 0.0), (0.24, 0.180, 0.190, 0.170, 0.006), (0.33, 0.120, 0.125, 0.110, 0.012)]


def trunk(rows, rings, sides, seed, count, long, coats, where=None, flow=(0, -1.0, -0.30)):
    def make():
        m = Mesh(seed)
        pos, tri = barrel(rows, rings, sides, 0.008, seed, 0.96)
        skin, lock = coats
        m.add(pos, tri, skin(pos))
        locks(m, pos, tri, count, long, lambda p: 0.052 + 0 * p[:, 0], flow, lock, where=where)
        return m
    return make


def shoulders(p):
    """Longer where the mane is: on the top of the shoulders."""
    return 0.105 + 0.085 * np.clip((p[:, 2] - 0.10) / 0.20, 0, 1) * np.clip((p[:, 1] + 0.35) / 0.4, 0, 1)


# --- neck and head ---

NECK = [(-0.12, 0.120, 0.150, 0.150, -0.030), (-0.03, 0.178, 0.212, 0.200, -0.015), (0.12, 0.165, 0.190, 0.180, 0.0), (0.27, 0.138, 0.150, 0.148, 0.005), (0.40, 0.118, 0.122, 0.120, 0.005), (0.47, 0.070, 0.070, 0.070, 0.0)]


def neck():
    m = Mesh(3011)
    pos, tri = barrel(NECK, 15, 18, 0.006, 3011, 0.96)
    skin, lock = coat(0.20, 0.62, belly=-0.115)
    m.add(pos, tri, skin(pos))
    locks(m, pos, tri, 215, lambda p: 0.125 + 0.080 * np.clip(p[:, 2] / 0.15, 0, 1) + 0.03 * np.clip(-p[:, 2] / 0.15, 0, 1), 0.056, (0, -1.0, -0.12), lock, lift=0.26)
    return m


# Skull and upper jaw: (place, half width, height above, height below, middle). A broad skull, a step, a short blunt nose.
SKULL = [(-0.115, 0.056, 0.060, 0.055, 0.022), (-0.075, 0.115, 0.108, 0.088, 0.022), (0.000, 0.142, 0.130, 0.096, 0.024), (0.075, 0.138, 0.128, 0.084, 0.022), (0.130, 0.112, 0.104, 0.066, 0.010), (0.175, 0.086, 0.074, 0.054, -0.004), (0.235, 0.076, 0.062, 0.046, -0.012), (0.295, 0.073, 0.058, 0.043, -0.016), (0.335, 0.062, 0.050, 0.038, -0.018), (0.352, 0.036, 0.030, 0.024, -0.016)]
EYE = np.array((0.090, 0.126, 0.062)) # on the slope between the skull and the nose


def head():
    m = Mesh(3021)
    pos, tri = barrel(SKULL, 25, 22, 0.0020, 3021, 0.92)
    # A brow over the eyes, a hollow round them, cheekbones under them.
    for s in (-1, 1):
        d = np.linalg.norm((pos - EYE * (s, 1, 1)) * (1.0, 1.0, 1.3), axis=1)
        pos = pos - np.array((s * 0.5, 0.75, 0.15)) * (0.013 * np.exp(-(d / 0.030) ** 2))[:, None]
        b = np.linalg.norm((pos - (EYE + (-0.012, -0.004, 0.046)) * (s, 1, 1)) * (0.75, 0.9, 1.7), axis=1)
        pos = pos + np.array((s * 0.30, 0.70, 0.60)) * (0.030 * np.exp(-(b / 0.034) ** 2))[:, None]
        b = np.linalg.norm((pos - (EYE + (0.020, -0.030, -0.052)) * (s, 1, 1)) * (0.9, 0.7, 1.4), axis=1)
        pos = pos + np.array((s * 0.80, 0.35, 0.10)) * (0.020 * np.exp(-(b / 0.036) ** 2))[:, None]
    x, y, z = np.abs(pos[:, 0]), pos[:, 1], pos[:, 2]
    muzzle = np.clip((y - 0.150) / 0.05, 0, 1)
    nose = (y > 0.322) & (z > -0.030) & (x < 0.046) | (y > 0.345)
    lip = z < -0.047
    dark = np.exp(-((x - 0.080) / 0.030) ** 2 - ((y - 0.140) / 0.045) ** 2 - ((z - 0.040) / 0.060) ** 2)
    streak = np.exp(-((x - 0.050 - 0.25 * (z + 0.02)) / 0.012) ** 2) * muzzle  # dark lines from the eyes to the nose
    fur = 0.40 + 0.10 * noise(pos, 6, 31) - 0.40 * dark + 0.16 * np.exp(-(x / 0.020) ** 2) * (y > 0.02)
    pale = 0.52 + 0.10 * noise(pos, 9, 33) - 0.42 * streak - 0.25 * dark
    colour = np.where(nose, shade(NIGHT, 0.40 + 0.2 * noise(pos, 14, 32)), np.where(lip, shade(NIGHT, 0.60), np.where((muzzle > 0.5) & (x > 0.026) | (z < -0.020), shade(PALE, pale), shade(FUR, fur))))
    m.add(pos, tri, colour)
    # Short fur on the skull, none on the nose; the ruffs of a lynx on the cheeks.
    skin, lock = coat(0.26, 0.66, belly=-0.040)
    locks(m, pos, tri, 118, 0.055, 0.032, lambda p: np.stack([p[:, 0] * 2.5, -1.0 + 0 * p[:, 0], 0.25 + 0 * p[:, 0]], 1), lock, lift=0.22, where=lambda p: ((p[:, 1] < 0.070) & (p[:, 2] > -0.02)) * 1.0)
    for s in (-1, 1):
        ruff = lambda p, s=s: np.stack([0 * p[:, 0] + s * 0.50, -0.70 + 0 * p[:, 0], -0.62 + 0 * p[:, 0]], 1)
        cheek = lambda p, s=s: ((p[:, 0] * s > 0.080) & (p[:, 1] > -0.05) & (p[:, 1] < 0.09) & (p[:, 2] < 0.03)) * 1.0
        locks(m, pos, tri, 26, 0.155, 0.046, ruff, lambda p, t, more: np.where(t > 0.9, shade(NIGHT, 0.5 + 0 * t), shade(PALE, 0.24 + 0.55 * t + more)), lift=0.42, where=cheek, wild=0.10)
        # A nostril.
        p, f = ball((s * 0.019, 0.348, -0.012), (0.0085, 0.008, 0.007), 5, 7)
        m.add(p, f, shade(NIGHT, 0.0))
        # Two teeth that are seen when the mouth is shut, and small ones behind them.
        for q, w, long, r in ((0.306, 0.048, 0.060, 0.0110), (0.262, 0.058, 0.024, 0.0085), (0.226, 0.062, 0.021, 0.0085), (0.334, 0.022, 0.018, 0.0060)):
            line = curve([(s * w, q, -0.044), (s * w * 1.05, q + 0.006, -0.050 - long * 0.55), (s * w * 1.0, q - 0.004, -0.052 - long)], 5)
            thick = r * np.interp(np.linspace(0, 1, 5), (0, 0.5, 1), (1, 0.75, 0.06))
            p, f = tube(line, thick, thick, 6, up=(0, 1, 0.1))
            m.add(p, f, shade(CLAW, 0.55 + 0.35 * np.append(np.repeat(np.linspace(0, 1, 5), 6), (0, 1))))
    # The palate, dark red: it is seen when he roars.
    p, f = tube(np.array([(0, 0.02, -0.052), (0, 0.10, -0.060), (0, 0.22, -0.054), (0, 0.315, -0.050)]), np.array((0.060, 0.074, 0.054, 0.034)), np.full(4, 0.012), 8)
    m.add(p, f, shade(GUM, 0.35))
    # Stone has grown on his brow and down the bridge of the nose.
    for (x, y, z), w, d, seed in (((0, 0.062, 0.146), 0.050, 0.060, 42), ((0, 0.118, 0.110), 0.036, 0.062, 41), ((0, 0.186, 0.056), 0.026, 0.056, 43)):
        slab(m, w, d, 0.018, seed, at=(x, y, z), tilt=-0.72 if 0.1 < y < 0.15 else -0.12, moss=0.30, rows=1, sides=11)
    return m


JAW = [(-0.050, 0.060, 0.022, 0.028, 0.0), (0.00, 0.090, 0.026, 0.048, -0.004), (0.09, 0.082, 0.018, 0.048, -0.016), (0.19, 0.062, 0.014, 0.038, -0.020), (0.265, 0.052, 0.014, 0.034, -0.020), (0.296, 0.030, 0.010, 0.022, -0.018)]


def jaw():
    """The lower jaw: origin at its hinge."""
    m = Mesh(3031)
    pos, tri = barrel(JAW, 14, 14, 0.0015, 3031, 0.90)
    inside = pos[:, 2] > np.interp(pos[:, 1], [r[0] for r in JAW], [r[4] for r in JAW]) + 0.009
    m.add(pos, tri, np.where(inside, shade(GUM, 0.30 + 0.12 * noise(pos, 12, 34)), shade(PALE, 0.32 + 0.12 * noise(pos, 8, 35))))
    p, f = tube(curve([(0, 0.03, 0.016), (0, 0.12, 0.012), (0, 0.21, 0.004), (0, 0.262, 0.004)], 9), 0.034 * np.interp(np.linspace(0, 1, 9), (0, 0.6, 1), (1, 0.95, 0.35)), np.full(9, 0.010), 9)
    m.add(p, f, shade(GUM, 0.72 + 0.1 * noise(p, 16, 36)))
    for s in (-1, 1):
        for y, x, long, r in ((0.276, 0.032, 0.046, 0.0090), (0.228, 0.046, 0.020, 0.0075), (0.190, 0.052, 0.021, 0.0080), (0.148, 0.060, 0.023, 0.0088)):
            line = curve([(s * x, y, -0.012), (s * x * 1.05, y + 0.004, long * 0.45), (s * x * 1.02, y - 0.003, long)], 6)
            w = r * np.interp(np.linspace(0, 1, 6), (0, 0.5, 1), (1, 0.75, 0.06))
            p, f = tube(line, w, w, 6, up=(0, 1, 0.1))
            m.add(p, f, shade(CLAW, 0.55 + 0.35 * np.append(np.repeat(np.linspace(0, 1, 6), 6), (0, 1))))
    # A beard.
    locks(m, pos, tri, 60, 0.080, 0.036, (0, -0.8, -1.0), lambda p, t, more: shade(PALE, 0.18 + 0.45 * t + more), lift=0.30, where=lambda p: (p[:, 2] < -0.040) * (p[:, 1] < 0.24) * 1.0)
    return m


def eyes():
    """Almonds of amber light with an upright pupil, one file with both: origin like that of the head."""
    m = Mesh(3041)
    for s in (-1, 1):
        ahead = unit((s * 0.66, 0.70, 0.20))
        up = unit(np.array((-s * 0.10, -0.20, 1.0)) - ahead * (np.array((-s * 0.10, -0.20, 1.0)) @ ahead))
        side = np.cross(ahead, up)
        c = EYE * (s, 1, 1) + ahead * 0.010
        a = np.arange(16) / 16 * 2 * np.pi
        x, z = np.cos(a), np.sin(a)
        rim = c + side * (x * 0.0290)[:, None] + up * (z * 0.0155 * (1 - 0.55 * np.abs(x) ** 1.6) + 0.007 * x * s)[:, None] - ahead * (0.010 * x ** 2)[:, None]
        # Two halves, with the dark of the pupil between them.
        for k in (-1, 1):
            half = rim[(x * k > 0.10)]
            inner = np.array([c + side * k * 0.0036 + up * 0.0140 + ahead * 0.006, c + side * k * 0.0044 + ahead * 0.0085, c + side * k * 0.0036 - up * 0.0140 + ahead * 0.006])
            pts = np.concatenate([half, inner])
            flat = np.stack([(pts - c) @ side, (pts - c) @ up], 1)
            mid = flat.mean(0)
            order = np.argsort(np.arctan2(flat[:, 1] - mid[1], flat[:, 0] - mid[0]))
            pts = pts[order]
            n = len(pts)
            pos = np.concatenate([pts, pts.mean(0, keepdims=True) + ahead * 0.002])
            tri = np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, n)], 1)
            m.add(pos, facing(pos, tri, ahead), BLACK)
    return m


def ear():
    """Long and thin, open to +y, with a tuft at its tip: origin at its root, along +z."""
    m = Mesh(3051)
    n, k = 15, 11
    t, s = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
    w = 0.050 * np.interp(t, (0, 0.18, 0.45, 0.8, 1), (0.72, 1.0, 0.92, 0.46, 0.04))
    x, y = np.sin(s * 1.25) / np.sin(1.25) * w, -w * 0.95 * (np.cos(s * 1.25) - np.cos(1.25)) * 1.25 - 0.050 * t ** 2
    pos = np.stack([x, y, -0.02 + t * 0.335], -1).reshape(-1, 3)
    tri = facing(pos, grid_faces(n, k), np.array((0, -1.0, 0)))
    nor = smooth(pos, tri)
    rim = np.abs(s) > 0.85
    m.add(pos + nor * 0.004, tri, np.where(rim, shade(FUR, 0.62), np.where(t > 0.80, shade(NIGHT, 0.25), shade(FUR, 0.28 + 0.25 * t))).ravel(), nor)
    m.add(pos - nor * 0.004, tri[:, ::-1], np.where(rim, shade(PALE, 0.62), shade(NIGHT, 0.95 - 0.55 * t)).ravel(), -nor)
    locks(m, pos, tri, 26, 0.060, 0.026, (0, 0, 1.0), lambda p, q, more: shade(FUR, 0.30 + 0.35 * q + more), lift=0.22, where=lambda p: (p[:, 2] < 0.07) * 1.0)
    for q in range(6):
        a = q * 2 * np.pi / 6
        line = curve([(0, -0.050, 0.300), (np.cos(a) * 0.010, -0.058 + np.sin(a) * 0.010, 0.345), (np.cos(a) * 0.016, -0.074 + np.sin(a) * 0.014, 0.392)], 5)
        r = 0.0052 * np.array((1, 0.9, 0.7, 0.4, 0.05))
        p, f = tube(line, r, r, 4, up=(1, 0.2, 0))
        m.add(p, f, shade(NIGHT, 0.30))
    return m


# The feelers, two on a cheek: out to the side, a little ahead and then back. The origin is between the cheeks.
FEELERS = (((0.052, 0, 0), (0.155, 0.080, 0.030), (0.295, 0.075, 0.010), (0.415, -0.015, -0.070), (0.470, -0.110, -0.150)),
           ((0.054, -0.030, -0.022), (0.135, 0.030, -0.035), (0.240, 0.020, -0.095), (0.325, -0.055, -0.185), (0.350, -0.130, -0.270)))


def feeler(lit):
    """`lit`: the drops of light at the ends, a file of their own; else the feelers. One file has both cheeks."""
    def make():
        m = Mesh(3061)
        for s, line, r in [(s, line, r) for s in (-1, 1) for line, r in zip(FEELERS, (0.0068, 0.0056))]:
            c = curve(np.array(line) * (s, 1, 1), 17)
            if lit:
                tip, way = c[-1], unit(c[-1] - c[-3])
                t = np.linspace(0, 1, 8)
                w = 0.0165 * np.sin(np.pi * np.clip(t * 0.93 + 0.04, 0, 1)) ** 0.75
                pos, tri = tube(tip - way * 0.030 + way * (t * 0.074)[:, None], w, w, 7, up=(0.1, 0.2, 1))
                m.add(pos, tri, BLACK)
                # Beads of light run a little way back along it.
                for k, size in ((13, 0.0092), (11, 0.0072)):
                    p, f = ball(c[k], size, 4, 6)
                    m.add(p, f, BLACK)
                continue
            w = r * np.interp(np.linspace(0, 1, 17), (0, 0.2, 1), (1.5, 1.0, 0.45))
            pos, tri = tube(c, w, w, 5, up=(0.1, 0.2, 1))
            m.add(pos, tri, shade(CLAW, 0.12 + 0.55 * np.append(np.repeat(np.linspace(0, 1, 17), 5), (0, 1))))
        return m
    return make


# --- stone: slabs that have grown on him, with moss on them ---

def slab(m, half, long, thick, seed, at=(0, 0, 0), tilt=0.0, moss=0.5, rows=4, curl=0.0, tufts=0, sides=14):
    """A slab with an uneven outline, `half` its width and `long` metres along +y, layered like slate. `moss`: how
    much of it is green; `curl`: metres its far end comes up."""
    rng = np.random.default_rng(seed)
    n = sides
    a = np.arange(n) / n * 2 * np.pi
    # From the hinge, narrow there, broad in the middle, broken off at the end.
    wide = half * np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.72 * (1 - 0.18 * np.clip(-np.cos(a), 0, 1))
    deep = long * (0.5 + 0.5 * np.sign(-np.cos(a)) * np.abs(np.cos(a)) ** 0.80)
    rim = np.stack([wide, deep], 1) * rng.uniform(0.80, 1.10, (n, 1))
    middle = rim.mean(0)
    bow = lambda q: -0.40 * q[:, 0] ** 2 / max(half, 1e-6) + curl * (q[:, 1] / long) ** 2
    layers = [(1.0, -0.5), (1.03, 0.0)]
    for r in range(rows):
        k = 1 - 0.16 * r
        layers += [(k * 0.97, 0.20 + 0.80 * (r + 0.6) / rows), (k * 0.90, 0.28 + 0.80 * (r + 0.8) / rows)]
    under_ = [(0.55, -0.62)]
    pts, tones, green = [], [], []
    for s, h in under_ + layers:
        q = middle + (rim - middle) * s
        jag = rng.uniform(-0.22, 0.22, n) * thick
        pts.append(np.stack([q[:, 0], q[:, 1], bow(q) + h * thick + jag], 1))
        tones.append(np.full(n, 0.20 if h < 0 else 0.42 + 0.10 * (len(pts) % 2) + 0.05 * len(pts)))
        green.append(np.full(n, 0.0 if h < 0.2 else 1.0))
    top = middle + np.array((rng.uniform(-0.1, 0.1) * half, rng.uniform(-0.1, 0.1) * long))
    ends = [np.array([[middle[0], middle[1], bow(middle[None])[0] - 0.64 * thick]]), np.array([[top[0], top[1], bow(top[None])[0] + 1.10 * thick]])]
    pos = np.concatenate(pts + ends)
    k = len(pts)
    i, j = np.meshgrid(np.arange(k - 1), np.arange(n), indexing='ij')
    i, j = i.ravel(), j.ravel()
    jj = (j + 1) % n
    tri = np.concatenate([np.stack([i * n + j, i * n + jj, (i + 1) * n + jj], 1), np.stack([i * n + j, (i + 1) * n + jj, (i + 1) * n + j], 1),
                          np.stack([np.arange(n), (np.arange(n) + 1) % n, np.full(n, k * n)], 1), np.stack([(k - 1) * n + np.arange(n), (k - 1) * n + (np.arange(n) + 1) % n, np.full(n, k * n + 1)], 1)])
    centre = np.array((middle[0], middle[1], 0.15 * thick + bow(middle[None])[0]))
    p = pos[tri]
    flip = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) - centre)).sum(1) < 0
    tri[flip] = tri[flip][:, ::-1]
    value = np.concatenate(tones + [np.array((0.2, 0.62))]) + 0.13 * noise(pos + seed, 7, seed) + 0.08 * noise(pos + seed, 21, seed + 1)
    on = np.concatenate(green + [np.array((0.0, 1.0))]) * (noise(pos + seed * 0.37, 4.5, seed + 2) + 2 * moss - 1.0 > 0.0)
    c, s = np.cos(tilt), np.sin(tilt)
    pos = np.stack([pos[:, 0], pos[:, 1] * c - pos[:, 2] * s, pos[:, 1] * s + pos[:, 2] * c], 1) + at
    # Broken stone: every face has its own light and its own colour.
    flat = pos[tri].reshape(-1, 3)
    face = unit(np.cross(flat[1::3] - flat[0::3], flat[2::3] - flat[0::3]))
    moss_on = (on[tri] > 0.5).sum(1) >= 2
    tone = value[tri].mean(1) + rng.uniform(-0.09, 0.09, len(tri))
    paint = np.where(moss_on, shade(MOSS, 0.30 + 0.45 * tone), shade(STONE, tone))
    m.add(flat, np.arange(len(flat)).reshape(-1, 3), np.repeat(paint, 3), np.repeat(face, 3, 0))
    if tufts:
        up = tri[len(tri) - n:]
        locks(m, pos, np.concatenate([up, tri[(k - 3) * n:(k - 1) * n]]), tufts, 0.040, 0.026, lambda p: np.stack([p[:, 0] * 4, 0.6 + 0 * p[:, 0], 0 * p[:, 0]], 1), lambda p, t, more: shade(MOSS, 0.30 + 0.55 * t + more), lift=0.55, wild=0.5)


def ridge(half, long, thick, seed, moss):
    def make():
        m = Mesh(seed)
        slab(m, half, long, thick, seed, moss=moss, curl=0.030, tufts=26, rows=4)
        # A smaller one has grown on it.
        slab(m, half * 0.52, long * 0.46, thick * 0.8, seed + 7, at=(half * 0.12, long * 0.16, thick * 0.95), tilt=0.10, moss=moss + 0.10, rows=3, curl=0.012)
        return m
    return make


# --- limbs, along +y, +z ahead: (place, half width, ahead, behind, middle) ---

ARM = [(-0.13, 0.060, 0.070, 0.080, 0.0), (-0.07, 0.104, 0.120, 0.150, 0.0), (0.05, 0.118, 0.128, 0.172, -0.004), (0.18, 0.100, 0.104, 0.136, -0.006), (0.30, 0.076, 0.078, 0.092, -0.004), (0.40, 0.062, 0.064, 0.074, 0.0), (0.440, 0.034, 0.034, 0.040, 0.0)]
FORE = [(-0.060, 0.040, 0.040, 0.050, -0.006), (-0.015, 0.064, 0.064, 0.078, -0.008), (0.08, 0.066, 0.068, 0.070, 0.0), (0.22, 0.052, 0.054, 0.050, 0.002), (0.36, 0.047, 0.048, 0.045, 0.002), (0.44, 0.052, 0.052, 0.050, 0.0), (0.475, 0.030, 0.030, 0.030, 0.0)]
THIGH = [(-0.15, 0.070, 0.080, 0.090, 0.0), (-0.08, 0.124, 0.150, 0.160, 0.0), (0.05, 0.138, 0.172, 0.190, 0.0), (0.20, 0.116, 0.142, 0.162, 0.004), (0.34, 0.086, 0.100, 0.116, 0.004), (0.44, 0.068, 0.076, 0.082, 0.002), (0.490, 0.036, 0.040, 0.042, 0.0)]
SHANK = [(-0.070, 0.040, 0.046, 0.044, 0.0), (-0.020, 0.068, 0.076, 0.074, 0.0), (0.08, 0.068, 0.064, 0.092, -0.004), (0.22, 0.050, 0.048, 0.066, -0.004), (0.36, 0.038, 0.040, 0.046, -0.002), (0.46, 0.041, 0.042, 0.050, 0.0), (0.495, 0.026, 0.026, 0.030, 0.0)]
HOCK = [(-0.050, 0.028, 0.030, 0.034, -0.004), (-0.010, 0.042, 0.042, 0.052, -0.004), (0.08, 0.038, 0.040, 0.042, 0.0), (0.19, 0.040, 0.041, 0.040, 0.002), (0.275, 0.046, 0.046, 0.044, 0.002), (0.310, 0.028, 0.028, 0.026, 0.0)]


def shorter(rows, k):
    """The same limb, `k` times as long."""
    return [(y * k, *rest) for y, *rest in rows]


def limb(rows, rings, sides, seed, count, long, low, high, band, step, wide=0.042, brush=None):
    """`brush`: (from, to, metres): longer hair behind, between two places."""
    def make():
        m = Mesh(seed)
        pos, tri = barrel(rows, rings, sides, 0.004, seed, 0.96)
        skin, lock = coat(low, high, belly=-9, band=band, step=step)
        m.add(pos, tri, skin(pos))
        locks(m, pos, tri, count, long, wide, (0, 1.0, -0.15), lock, lift=0.16)
        if brush:
            locks(m, pos, tri, 34, brush[2], 0.044, (0, 0.65, -0.8), lock, lift=0.45, where=lambda p: ((p[:, 1] > brush[0]) & (p[:, 1] < brush[1]) & (p[:, 2] < -0.03)) * 1.0)
        return m
    return make


def toes(m, back, floor, wide, long):
    """Four toes with claws on a pad. `back`: where the pad begins, `floor`: the height of the sole."""
    rows = [(back - 0.030, wide * 0.45, 0.034, 0.030, floor + 0.042), (back - 0.010, wide * 0.78, 0.058, 0.044, floor + 0.046), (back + long * 0.40, wide, 0.058, 0.044, floor + 0.046), (back + long * 0.72, wide * 0.92, 0.042, 0.038, floor + 0.040), (back + long * 0.84, wide * 0.55, 0.022, 0.024, floor + 0.034)]
    pos, tri = barrel(rows, 10, 14, 0.0015, 81, 0.86)
    skin, lock = coat(0.22, 0.56, belly=floor + 0.014)
    m.add(pos, tri, np.where(pos[:, 2] < floor + 0.012, shade(NIGHT, 0.35), skin(pos)))
    locks(m, pos, tri, 40, 0.050, 0.032, (0, 1.0, -0.2), lock, lift=0.16, where=lambda p: (p[:, 2] > floor + 0.030) * (p[:, 1] < back + long * 0.6) * 1.0)
    for k, x in enumerate((-0.74, -0.27, 0.27, 0.74)):
        y = back + long * (0.50 if abs(x) > 0.5 else 0.66)
        way = np.array((x * 0.22, 1.0, 0))
        c = curve([(x * wide, y, floor + 0.056), (x * wide * 1.04, y + 0.028, floor + 0.056), (x * wide * 1.08, y + 0.056, floor + 0.034), (x * wide * 1.10, y + 0.064, floor + 0.020)], 7)
        r = 0.0300 * np.array((0.80, 0.98, 1.0, 0.98, 0.88, 0.64, 0.20))
        p, f = tube(c, r, r * 0.95, 9)
        p[:, 2] = np.maximum(p[:, 2], floor)
        m.add(p, f, np.where(p[:, 2] < floor + 0.012, shade(NIGHT, 0.40), shade(FUR, 0.34 + 0.12 * noise(p, 12, 82 + k))))
        c = curve([c[-2] + (0, -0.006, 0.006), c[-1] + way * 0.022 + (0, 0, 0.012), c[-1] + way * 0.050 + (0, 0, 0.000), c[-1] + way * 0.064 + (0, 0, -0.015)], 7)
        r = 0.0100 * np.interp(np.linspace(0, 1, 7), (0, 0.5, 1), (1, 0.72, 0.05))
        p, f = tube(c, r * 0.8, r, 6)
        m.add(p, f, shade(CLAW, 0.12 + 0.62 * np.append(np.repeat(np.linspace(0, 1, 7), 6), (0, 1))))


def paw():
    """A front paw: origin at the wrist, 0.16 over the ground."""
    m = Mesh(3131)
    c = curve([(0, -0.004, 0.045), (0, 0.0, 0.0), (0, 0.016, -0.060), (0, 0.036, -0.115)], 9)
    r = np.interp(np.linspace(0, 1, 9), (0, 0.3, 0.7, 1), (0.036, 0.052, 0.050, 0.058))
    pos, tri = tube(c, r, r * 0.95, 14, up=(0, 1, 0.1))
    skin, lock = coat(0.20, 0.56, belly=-9)
    m.add(pos, tri, skin(pos))
    locks(m, pos, tri, 40, 0.055, 0.034, (0, 0.25, -1.0), lock, lift=0.16)
    toes(m, -0.030, -0.160, 0.092, 0.150)
    return m


def hind_paw():
    """The toes of a hind foot: origin at their joint, 0.045 over the ground."""
    m = Mesh(3132)
    toes(m, -0.040, -0.045, 0.084, 0.140)
    return m


# --- the tail: two pieces, and a fork ---

def tail(rows, seed, count, long):
    def make():
        m = Mesh(seed)
        pos, tri = barrel(rows, 11, 12, 0.003, seed)
        skin, lock = coat(0.20, 0.60, belly=-9, band=0.16, step=7.0)
        m.add(pos, tri, skin(pos))
        locks(m, pos, tri, count, long, 0.040, (0, 1.0, 0), lock, lift=0.30)
        return m
    return make


def fork():
    """It splits in two: origin where the tail ends, both prongs along +y."""
    m = Mesh(3143)
    skin, lock = coat(0.18, 0.62, belly=-9, band=0.10, step=8.0)
    for s in (-1, 1):
        c = curve([(0, -0.050, 0), (s * 0.014, 0.020, 0), (s * 0.072, 0.120, 0.006), (s * 0.128, 0.235, 0.022), (s * 0.140, 0.355, 0.052)], 13)
        r = np.interp(np.linspace(0, 1, 13), (0, 0.15, 0.5, 0.85, 1), (0.024, 0.032, 0.029, 0.024, 0.006))
        pos, tri = tube(c, r, r, 10)
        m.add(pos, tri, skin(pos))
        locks(m, pos, tri, 85, lambda p: 0.075 + 0.055 * np.clip(p[:, 1] / 0.3, 0, 1), 0.034, lambda p, s=s: np.stack([s * 0.38 * np.clip(1 - p[:, 1] / 0.36, 0, 1), 1.0 + 0 * p[:, 0], 0.18 + 0 * p[:, 0]], 1),
              lambda p, t, more: np.where((p[:, 1] > 0.24) & (t > 0.3), shade(PALE, 0.30 + 0.45 * t + more), lock(p, t, more)), lift=0.28)
    return m


# --- the plates of the shell he comes out of: origin in the middle, +y outwards, +z up ---

def crust(seed, wide, high, glow):
    """A slab of mossy stone, bent round the body."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        n = 9
        a = np.sort(np.arange(n) / n * 2 * np.pi + rng.uniform(-0.18, 0.18, n))
        r = rng.uniform(0.88, 1.10, n)
        rim = np.stack([np.sin(a) * wide / 2 * r, np.cos(a) * high / 2 * r], 1)
        # More points on the rim, so that it can bend.
        rim = np.concatenate([rim + (np.roll(rim, -1, 0) - rim) * k for k in (0, 0.5)]).reshape(2, n, 2).transpose(1, 0, 2).reshape(-1, 2)
        n = len(rim)
        put = lambda q, out: np.stack([q[:, 0], out - q[:, 0] ** 2 / (2 * 0.62), q[:, 1]], 1)
        if glow:
            rows = [put(rim * k, -0.030) for k in (1.10, 0.84)]
            pos = np.concatenate(rows)
            i, j = np.arange(n), (np.arange(n) + 1) % n
            tri = np.concatenate([np.stack([i, j, j + n], 1), np.stack([i, j + n, i + n], 1)])
            m.add(pos, facing(pos, tri, np.array((0, 1.0, 0))), BLACK)
            m.add(pos - (0, 0.004, 0), facing(pos, tri, np.array((0, -1.0, 0))), BLACK)
            return m
        levels = [(0.0, -0.024), (0.72, -0.026), (0.98, -0.020), (1.0, 0.006), (0.93, 0.030), (0.80, 0.030), (0.76, 0.044), (0.55, 0.045), (0.50, 0.058), (0.26, 0.060), (0.0, 0.068)]
        rows = [put(rim * max(k, 0.01) + (rng.uniform(-0.012, 0.012, (n, 2)) if k > 0.2 else 0), y) for k, y in levels]
        pos = np.concatenate(rows)
        i, j = [v.ravel() for v in np.meshgrid(np.arange(len(levels) - 1), np.arange(n), indexing='ij')]
        jj = (j + 1) % n
        tri = np.concatenate([np.stack([i * n + j, i * n + jj, (i + 1) * n + jj], 1), np.stack([i * n + j, (i + 1) * n + jj, (i + 1) * n + j], 1)])
        p = pos[tri]
        centre = np.stack([p.mean(1)[:, 0], 0.018 - p.mean(1)[:, 0] ** 2 / (2 * 0.62), p.mean(1)[:, 2] * 0.98], 1)
        flip = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p.mean(1) - centre)).sum(1) < 0
        tri[flip] = tri[flip][:, ::-1]
        level = np.repeat([y for _, y in levels], n)
        value = 0.34 + 3.6 * np.clip(level, 0, 1) + 0.16 * noise(pos + seed, 5, seed) + 0.10 * noise(pos + seed, 17, seed + 1)
        green = (level > 0) & (noise(pos + seed * 0.3, 2.6, seed + 2) > 0.02)
        colour = np.where(level < 0, shade(NIGHT, 0.45), np.where(green, shade(MOSS, 0.55 * value + 0.18 + 0.2 * noise(pos, 23, seed + 3)), shade(STONE, value)))
        m.add(pos, tri, colour)
        locks(m, pos, tri, 60, 0.060, 0.034, (0.2, 0.3, -1.0), lambda p, t, more: shade(MOSS, 0.26 + 0.55 * t + more), lift=0.5, wild=0.5, where=lambda p: (p[:, 1] + p[:, 0] ** 2 / 1.24 > 0.02) * (noise(p + seed * 0.3, 2.6, seed + 2) > 0.0) * 1.0 + 1e-6)
        return m
    return make


# --- what his powers use; origin in the middle ---

def slash():
    """Four claws through the air: bent lines of light in the plane of x and z, +y is the way they fly. Seen from all sides."""
    m = Mesh(3171)
    n = 17
    t = np.linspace(-1, 1, n)
    for k in range(4):
        off = k - 1.5
        r = 0.92 - 0.035 * off ** 2
        a = t * (0.72 - 0.07 * abs(off))
        c = np.stack([np.sin(a) * r, np.cos(a) * r * 0.55 - 0.42, off * 0.115 + 0.05 * t ** 2 * off], 1)
        w = 0.020 * np.cos(t * np.pi / 2 * 0.98) ** 0.7 * (1 - 0.12 * abs(off))
        pos, tri = tube(c, w, w * 0.8, 5, up=(0, 0, 1))
        m.add(pos, tri, BLACK)
    return m


def arc(r, angle, wide, seed):
    """A piece of a ring of sound with the radius `r` round the y axis, which is at (0, 0, -r): a thin band, uneven like
    the edge of a leaf. Seen from ahead and from behind."""
    def make():
        m = Mesh(seed)
        n = 21
        s = np.linspace(-1, 1, n)
        for q in (0, 1):
            a = s * angle / 2 * (1 - 0.2 * q)
            w = wide * (1 - 0.4 * q) * np.cos(s * np.pi / 2 * 0.97) ** 0.6
            far = r * (1 - 0.16 * q) + 0.030 * r ** 0.5 * np.sin(s * 11 + q * 2)
            edge = lambda k: np.stack([(far + k * w) * np.sin(a), 0 * a - 0.10 * q * r ** 0.5, (far + k * w) * np.cos(a) - r], 1)
            pos = np.concatenate([edge(-1), edge(1)])
            for side in (1, -1):
                m.add(pos + (0, 0.0012 * side, 0), facing(pos, grid_faces(2, n), np.array((0, 1.0, 0)) * side), BLACK)
        return m
    return make


def chip(seed, size, green):
    """A crumb of stone, or of moss, that he shakes off."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        pos, tri = ball((0, 0, 0), size, 5, 7)
        pos = pos * (1 + rng.uniform(-0.25, 0.25, (len(pos), 1))) * ((1.2, 0.8, 0.55) if green else (1.0, 0.8, 0.7))
        m.add(pos, tri, shade(MOSS if green else STONE, 0.45 + 0.3 * noise(pos, 30, seed)))
        if green:
            locks(m, pos, tri, 14, size * 1.5, size * 0.7, (1.0, 0, 0.4), lambda p, t, more: shade(MOSS, 0.35 + 0.5 * t + more), lift=0.7, wild=0.8)
        return m
    return make


body = {
    'iz_eyes': eyes, 'iz_tips': feeler(True), 'iz_feelers': feeler(False), 'iz_ear': ear, 'iz_jaw': jaw, 'iz_head': head, 'iz_neck': neck,
    'iz_chest': trunk(CHEST, 19, 20, 3001, 262, shoulders, coat(0.20, 0.60, belly=-0.215, band=0.10, step=2.6)),
    'iz_loin': trunk(LOIN, 13, 18, 3002, 200, 0.100, coat(0.20, 0.58, belly=-0.110, band=0.13, step=3.4)),
    'iz_hips': trunk(HIPS, 14, 18, 3003, 215, 0.095, coat(0.20, 0.58, belly=-0.150, band=0.13, step=3.4, turn=1.0)),
    'iz_arm': limb(shorter(ARM, 0.84), 14, 14, 3101, 150, 0.085, 0.20, 0.58, 0.10, 4.0, brush=(0.20, 0.42, 0.11)), 'iz_fore': limb(shorter(FORE, 0.96), 14, 12, 3102, 120, 0.060, 0.20, 0.56, 0.16, 7.0, 0.034, brush=(-0.05, 0.10, 0.10)),
    'iz_thigh': limb(shorter(THIGH, 0.82), 14, 14, 3111, 165, 0.090, 0.20, 0.58, 0.12, 4.0, brush=(0.10, 0.36, 0.11)), 'iz_shank': limb(shorter(SHANK, 0.79), 14, 12, 3112, 125, 0.065, 0.20, 0.56, 0.16, 6.0, 0.036, brush=(0.02, 0.24, 0.09)),
    'iz_hock': limb(HOCK, 11, 11, 3113, 80, 0.050, 0.18, 0.52, 0.14, 8.0, 0.032, brush=(-0.03, 0.05, 0.06)), 'iz_paw': paw, 'iz_toes': hind_paw,
    'iz_tail_a': tail([(-0.060, 0.040, 0.040, 0.040, 0), (0.0, 0.056, 0.054, 0.054, 0), (0.18, 0.046, 0.045, 0.045, 0), (0.34, 0.040, 0.040, 0.040, 0), (0.38, 0.022, 0.022, 0.022, 0)], 3141, 130, 0.090),
    'iz_tail_b': tail([(-0.045, 0.026, 0.026, 0.026, 0), (0.0, 0.040, 0.040, 0.040, 0), (0.16, 0.038, 0.037, 0.037, 0), (0.32, 0.034, 0.034, 0.034, 0), (0.36, 0.018, 0.018, 0.018, 0)], 3142, 125, 0.095), 'iz_fork': fork,
    'iz_ridge_a': ridge(0.205, 0.370, 0.050, 3151, 0.52), 'iz_ridge_b': ridge(0.170, 0.310, 0.044, 3152, 0.60), 'iz_ridge_c': ridge(0.125, 0.230, 0.036, 3153, 0.55),
}

# Name: the shape, and how many files it is cut into. scripts/lib/aliens/izbar.luau knows these names.
PARTS = {name: (make, 2 if name == 'iz_head' else 1) for name, make in body.items()}
PARTS.update({
    'iz_plate_a': (crust(3161, 0.66, 0.84, False), 1), 'iz_plate_b': (crust(3162, 0.60, 0.88, False), 1), 'iz_rim_a': (crust(3161, 0.66, 0.84, True), 1), 'iz_rim_b': (crust(3162, 0.60, 0.88, True), 1),
    # The powers: scripts/lib/aliens/izbar_powers.luau.
    'iz_slash': (slash, 1), 'iz_arc_a': (arc(0.55, 1.00, 0.020, 3181), 1), 'iz_arc_b': (arc(1.40, 0.72, 0.030, 3182), 1), 'iz_arc_c': (arc(2.90, 0.50, 0.042, 3183), 1),
    'iz_chip_a': (chip(3191, 0.022, False), 1), 'iz_chip_b': (chip(3192, 0.026, True), 1),
})

AMBER = (1.0, 0.44, 0.045)
GLOWS = {'iz_eyes': (330.0, AMBER), 'iz_tips': (260.0, AMBER), 'iz_rim_a': (330.0, AMBER), 'iz_rim_b': (330.0, AMBER), 'iz_slash': (330.0, AMBER), 'iz_arc_a': (300.0, AMBER), 'iz_arc_b': (250.0, AMBER), 'iz_arc_c': (200.0, AMBER)}
