"""The astrolabe: three brass rings in each other with notches, an amber stone in the middle and violet
stones set into the rings. Metres; it fits in a palm.

Loose, every ring is a file of its own, so that each can turn: the rings lie in the x-z plane and face +y,
origin in the middle. `as_pendant` is the whole of it on its chain, hung on a bone of the chest, whose own
axes are x up, y ahead, z left: it is made that way, so it needs no turning.
"""
import numpy as np

import shapes
from shapes import Mesh, curve, noise, shade, tube
from tiles import facing

BRASS, WORN, DARK, BLACK = range(0, 64, 16)
RINGS = (0.056, 0.0425, 0.0300)  # half as wide as each ring is, to the middle of its band
BAND = (0.0085, 0.0070, 0.0062)
THICK = (0.0070, 0.0058, 0.0048)


def palette():
    return shapes.palette(((58, 34, 10), (236, 186, 96)), ((34, 22, 10), (150, 108, 52)), ((10, 7, 4), (54, 38, 22)), ((0, 0, 0), (0, 0, 0)))


def quad(m, p, way, colour):
    p = np.asarray(p, float)
    m.add(p, facing(p, np.array([[0, 1, 2], [0, 2, 3]]), np.asarray(way, float)), colour)


def spin(a):
    """Out from the middle at angle `a`, and along the ring there."""
    return np.array((np.sin(a), 0, np.cos(a))), np.array((np.cos(a), 0, -np.sin(a)))


def band(m, r, wide, thick, n=44):
    """A flat ring with hard edges."""
    a = np.arange(n) / n * 2 * np.pi
    out = np.stack([np.sin(a), 0 * a, np.cos(a)], 1)
    y = np.array((0, 1.0, 0))
    i, j = np.arange(n), (np.arange(n) + 1) % n
    light = 0.62 + 0.18 * noise(out * r, 40, 5)
    for one, two, way, colour in (((r - wide / 2, thick / 2), (r + wide / 2, thick / 2), 'up', BRASS), ((r - wide / 2, -thick / 2), (r + wide / 2, -thick / 2), 'down', BRASS),
                                  ((r + wide / 2, -thick / 2), (r + wide / 2, thick / 2), 'out', BRASS), ((r - wide / 2, -thick / 2), (r - wide / 2, thick / 2), 'in', WORN)):
        pos = np.concatenate([out * one[0] + y * one[1], out * two[0] + y * two[1]])
        tri = np.concatenate([np.stack([i, j, j + n], 1), np.stack([i, j + n, i + n], 1)])
        want = {'up': np.tile(y, (2 * n, 1)), 'down': np.tile(-y, (2 * n, 1)), 'out': out[np.concatenate([i, i])], 'in': -out[np.concatenate([i, i])]}[way]
        p = pos[tri]
        flip = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * want).sum(1) < 0
        tri[flip] = tri[flip][:, ::-1]
        m.add(pos, tri, shade(colour, np.concatenate([light - 0.12, light + 0.12])))


def notches(m, r, n, long, thick, every):
    """Dark marks on both faces, longer ones among them."""
    for k in range(n):
        out, along = spin(k * 2 * np.pi / n)
        size, wide = long * (1.0 if k % every == 0 else 0.55), 0.0007 if k % every else 0.0011
        for s in (-1, 1):
            y = np.array((0, s * (thick / 2 + 0.0002), 0))
            quad(m, [out * (r - size) - along * wide + y, out * (r - size) + along * wide + y, out * r + along * wide + y, out * r - along * wide + y], (0, s, 0), shade(DARK, 0.3))


def teeth(m, r, n, thick):
    """Small bumps on the outer edge."""
    for k in range(n):
        out, along = spin((k + 0.5) * 2 * np.pi / n)
        a, b, y = out * (r - 0.0006), out * (r + 0.0022), np.array((0, thick * 0.42, 0))
        w, t = along * 0.0016, along * 0.0009
        quad(m, [b - t - y, b + t - y, b + t + y, b - t + y], out, shade(BRASS, 0.8))
        for s in (-1, 1):
            quad(m, [a + s * w - y, b + s * t - y, b + s * t + y, a + s * w + y], along * s, shade(WORN, 0.55))
            quad(m, [a - w + s * y, a + w + s * y, b + t + s * y, b - t + s * y], y * s, shade(BRASS, 0.55))


def ring(k, m=None):
    m = m or Mesh(501 + k)
    r, wide, thick = RINGS[k], BAND[k], THICK[k]
    band(m, r, wide, thick)
    notches(m, r + wide / 2 - 0.0004, (72, 48, 24)[k], wide * 0.42, thick, (6, 4, 6)[k])
    if k == 0:
        teeth(m, r + wide / 2, 24, thick)
        # The crown that the chain goes through.
        t = np.linspace(-np.pi * 0.15, np.pi * 1.15, 11)
        c = np.stack([0.0085 * np.cos(t), 0 * t, r + wide / 2 + 0.0065 + 0.0075 * np.sin(t)], 1)
        m.add(*tube(c, np.full(11, 0.0021), np.full(11, 0.0024), 6, up=(0, 1, 0)), shade(BRASS, 0.7))
    if k == 1:  # a pointer across it, to a side of the stone
        for s in (-1, 1):
            line = curve([(s * (r - 0.002), 0, 0), (s * (r - 0.008), 0, 0.003), (s * (r - 0.014), 0, 0.0)], 5)
            m.add(*tube(line, np.linspace(0.0020, 0.0006, 5), np.linspace(0.0018, 0.0006, 5), 5, up=(0, 1, 0)), shade(BRASS, 0.75))
    if k == 2:  # four claws that hold the stone
        for q in range(4):
            out, _ = spin(np.pi / 4 + q * np.pi / 2)
            line = np.stack([out * x for x in np.linspace(r - 0.002, 0.0115, 5)])
            m.add(*tube(line, np.linspace(0.0024, 0.0010, 5), np.linspace(0.0020, 0.0010, 5), 5, up=(0, 1, 0)), shade(BRASS, 0.7))
    return m


def inlay(k, m=None):
    """The violet stones of a ring: they show how much strength is left."""
    m = m or Mesh(511 + k)
    r, wide, thick = RINGS[k], BAND[k] * 0.26, THICK[k]
    n = (12, 8, 8)[k]
    for q in range(n):
        out, along = spin((q + 0.5) * 2 * np.pi / n)
        for s in (-1, 1):
            y = np.array((0, s * (thick / 2 + 0.0006), 0))
            c = out * (r - BAND[k] * 0.16)
            long = wide * 2.0
            pos = np.array([c - along * long, c + out * wide, c + along * long, c - out * wide]) + y
            pos = np.vstack([pos, c + y * 1.25])
            tri = np.array([(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)])
            m.add(pos, facing(pos, tri, np.array((0, s, 0))), BLACK)
    return m


def stone(m=None):
    m = m or Mesh(521)
    rows = [(-0.0085, 0.0040), (-0.0050, 0.0092), (0.0, 0.0108), (0.0050, 0.0092), (0.0085, 0.0040)]
    n = 8
    ring_ = [np.stack([rad * np.sin((np.arange(n) + (i % 2) / 2) * 2 * np.pi / n), np.full(n, y), rad * np.cos((np.arange(n) + (i % 2) / 2) * 2 * np.pi / n)], 1) for i, (y, rad) in enumerate(rows)]
    pos = np.vstack(ring_ + [[(0, -0.0092, 0), (0, 0.0092, 0)]])
    tri = []
    for i in range(4):
        for k in range(n):
            a, b = i * n + k, i * n + (k + 1) % n
            tri += [(a, b, b + n), (a, b + n, a + n)]
    for k in range(n):
        tri += [(k, (k + 1) % n, 5 * n), (4 * n + k, 4 * n + (k + 1) % n, 5 * n + 1)]
    tri = np.array(tri)
    p = pos[tri]
    flip = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * p.mean(1)).sum(1) < 0
    tri[flip] = tri[flip][:, ::-1]
    m.add(pos, tri, BLACK)
    return m


def halo():
    """The soft light round the stone: hundreds of flat rays, finer than what can be told apart. The mod
    turns their +y to whoever looks."""
    m, n, near = Mesh(531), 420, 0.0100
    a = (np.arange(n) + m.rng.uniform(-0.4, 0.4, n)) * 2 * np.pi / n
    far = near + 0.004 + np.minimum(m.rng.exponential(0.045, n), 0.20)
    d, side = np.stack([np.sin(a), 0 * a, np.cos(a)], 1), np.stack([np.cos(a), 0 * a, -np.sin(a)], 1)
    deep = np.stack([0 * a, m.rng.uniform(-0.003, 0.003, n), 0 * a], 1)
    pos = np.stack([d * near + deep - side * 0.00016, d * near + deep + side * 0.00016, d * far[:, None] + deep], 1).reshape(-1, 3)
    k = 3 * np.arange(n)
    m.add(pos, np.concatenate([np.stack([k, k + 1, k + 2], 1), np.stack([k, k + 2, k + 1], 1)]), BLACK, np.broadcast_to((0.0, 1.0, 0.0), pos.shape))
    return m


# --- hung round the neck: x up, y ahead, z left from the bone in the middle of the chest ---

HANGS = np.array((-0.020, 0.168, 0.0))  # the middle of the astrolabe


def hung(m):
    """Turns what was made facing +y with z up into the axes of the bone, and hangs it there."""
    for q in m.pos + m.nor:
        q[:] = np.stack([q[:, 2], q[:, 1], -q[:, 0]], 1)
    for q in m.pos:
        # It lies on the chest, its upper edge a little further back.
        q[:, 1] -= 0.16 * q[:, 0]
        q += HANGS
    return m


def pendant():
    m = Mesh(541)
    for k in range(3):
        ring(k, m)
    hung(m)
    top = HANGS + (RINGS[0] + 0.016, -0.012, 0)
    for s in (-1, 1):
        line = curve([top, (0.115, 0.146, s * 0.040), (0.175, 0.112, s * 0.074), (0.225, 0.045, s * 0.088), (0.245, -0.020, s * 0.066), (0.250, -0.052, 0)], 41)
        for k in range(40):  # links, every other one turned
            a, b = line[k], line[k + 1]
            d = (b - a) / np.linalg.norm(b - a)
            up = np.array((0, 1.0, 0)) if k % 2 else np.cross(d, (0, 1.0, 0))
            m.add(*tube(np.array([a - d * 0.0012, (a + b) / 2, b + d * 0.0012]), np.array((0.0009, 0.0021, 0.0009)), np.array((0.0008, 0.0010, 0.0008)), 4, up=tuple(up + 1e-3)), shade(BRASS if k % 2 else WORN, 0.65))
    return m


def pendant_amber():
    return hung(stone(Mesh(542)))


def pendant_violet():
    m = Mesh(543)
    for k in range(3):
        inlay(k, m)
    return hung(m)


PARTS = {'as_stone': (stone, 1), 'as_halo': (halo, 1), 'as_pendant_amber': (pendant_amber, 1), 'as_pendant_violet': (pendant_violet, 1), 'as_pendant': (pendant, 3)}
PARTS.update({'as_inlay_%d' % (k + 1): (lambda k=k: inlay(k), 1) for k in range(3)})
PARTS.update({'as_ring_%d' % (k + 1): (lambda k=k: ring(k), 1) for k in range(3)})

AMBER, VIOLET = (1.0, 0.42, 0.05), (0.30, 0.07, 1.0)
GLOWS = {'as_stone': (600.0, AMBER), 'as_halo': (110.0, AMBER), 'as_pendant_amber': (300.0, AMBER), 'as_pendant_violet': (260.0, VIOLET)}
GLOWS.update({'as_inlay_%d' % (k + 1): (380.0, VIOLET) for k in range(3)})
