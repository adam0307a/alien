"""Bodies covered with separate plates: a smooth hull is cut into cells, and every cell becomes a plate with
a bevelled rim, with a gap to its neighbours. What lies under the gaps is a mesh of its own (`under`), so
that it can glow: a model file gives off one light only.
"""
import numpy as np

from shapes import curve, noise, shade, smooth


class Hull:
    """A closed surface round a straight line. rows: (place on the line, half width, half depth, shift
    forward), smoothed. axis 'z': the line goes up, forward is +y; 'y': along a limb, x is its width and
    +z its depth. `square`: below 1 rounder boxes. `bend(angle, u)`: more or less far out, metres."""

    def __init__(self, rows, axis='y', square=1.0, bend=None):
        self.r, self.axis, self.square, self.bend = curve(rows, 200), axis, square, bend
        self.long = abs(self.r[-1, 0] - self.r[0, 0])
        self.round = 2 * np.pi * float(np.mean((self.r[:, 1] + self.r[:, 2]) / 2))

    def at(self, a, u):
        """Points at the angles `a` (0 is forward, pi / 2 the right) and places `u` (0 to 1)."""
        a, u = np.broadcast_arrays(np.asarray(a, float), np.asarray(u, float))
        place, w, d, y = [np.interp(np.clip(u, 0, 1), np.linspace(0, 1, 200), self.r[:, k]) for k in range(4)]
        s, c = np.sin(a), np.cos(a)
        s, c = np.sign(s) * np.abs(s) ** self.square, np.sign(c) * np.abs(c) ** self.square
        more = self.bend(a, u) if self.bend else 0
        p = np.stack([(np.maximum(w, 1e-4) + more) * s, (np.maximum(d, 1e-4) + more) * c + y, place], -1)
        return p if self.axis == 'z' else np.stack([p[..., 0], p[..., 2], p[..., 1]], -1)

    def out(self, a, u):
        """The directions straight out of the surface there."""
        e = 1e-3
        n = np.cross(self.at(a + e, u) - self.at(a - e, u), self.at(a, np.minimum(u + e, 1)) - self.at(a, np.maximum(u - e, 0)))
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)
        middle = self.at(a, u) - (self.at(a, u) + self.at(np.asarray(a) + np.pi, u)) / 2
        return np.where((n * middle).sum(-1, keepdims=True) < 0, -n, n)


def clip(poly, n, d):
    """The part of a convex polygon where n . p <= d."""
    out = []
    for k in range(len(poly)):
        p, q = poly[k], poly[(k + 1) % len(poly)]
        a, b = p @ n - d, q @ n - d
        if a <= 0:
            out.append(p)
        if a * b < 0:
            out.append(p + (q - p) * a / (a - b))
    return np.array(out).reshape(-1, 2)


def cells(rng, n, wide, high, stretch=1.0, calm=2, lean=0.0):
    """Cuts a strip that is `wide` round and `high` long into `n` cells: for each the sides (n, d) that
    shut it in, so that it can be made smaller. `stretch`: how much longer than wide they are."""
    k = np.array([1.0, 1 / stretch])
    box = np.array([wide, high]) * k
    seeds = rng.random((n, 2)) * box
    turn = np.array([[1, lean], [0, 1]])

    def sides(i):
        out = [(np.array([0.0, -1.0]), 0.0), (np.array([0.0, 1.0]), box[1])]
        for shift in (-1, 0, 1):
            for j in range(n):
                q = seeds[j] + (shift * box[0], 0)
                if (j, shift) != (i, 0):
                    d = (q - seeds[i]) @ turn
                    far = np.linalg.norm(d)
                    if far < 1e-9:
                        continue
                    out.append((d / far, d @ (q + seeds[i]) / 2 / far))
        return out

    def shape(i, sides_, less=0.0):
        p = seeds[i] + np.array([(-1, -1), (1, -1), (1, 1), (-1, 1)]) * box.max()
        for m, d in sides_:
            p = clip(p, m, d - less)
            if len(p) < 3:
                return None
        return p

    for _ in range(calm):  # moves every seed to the middle of its cell: more even cells
        for i in range(n):
            p = shape(i, sides(i))
            if p is not None:
                seeds[i] += (p.mean(0) - seeds[i]) * 0.7
        seeds[:, 0] %= box[0]
    return [(lambda less, i=i, s=sides(i): None if shape(i, s, less) is None else shape(i, s, less) / k) for i in range(n)]


def outline(poly, step):
    """The polygon with points added so that none is further than `step` from the next."""
    out = []
    for k in range(len(poly)):
        p, q = poly[k], poly[(k + 1) % len(poly)]
        n = max(1, int(np.ceil(np.linalg.norm(q - p) / step)))
        out += [p + (q - p) * i / n for i in range(n)]
    return np.array(out)


def resample(poly, like):
    """As many points as `like` on the rim of `poly`, each as near as can be to the same one."""
    ends = np.roll(poly, -1, 0)
    d = ends - poly
    t = np.clip(((like[:, None] - poly) * d).sum(-1) / np.maximum((d * d).sum(-1), 1e-12), 0, 1)
    q = poly + d * t[..., None]
    return q[np.arange(len(like)), np.linalg.norm(q - like[:, None], axis=-1).argmin(1)]


def ring_faces(n, rows):
    a = np.arange(n)
    b = (a + 1) % n
    return np.concatenate([np.concatenate([np.stack([r * n + a, r * n + b, r * n + n + b], 1), np.stack([r * n + a, r * n + n + b, r * n + n + a], 1)]) for r in range(rows)])


def facing(pos, tri, way):
    """Triangles turned so that they look along `way`, one direction for all."""
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    return tri if (np.cross(b - a, c - a) @ way).sum() > 0 else tri[:, ::-1]


def plates(m, hull, n, ramps, gap=0.009, bevel=0.007, rise=0.007, deep=0.012, flat=0.55, stretch=1.7, step=0.045, tone=0.34, span=(0.0, 1.0), only=None, lean=0.0, calm=2):
    """Covers `hull` with about `n` plates. ramps: places in the palette for the face, the bright rim and
    the hot side walls. `flat`: 0 follows the surface, 1 is a flat facet. `only(angle, u)`: where."""
    rng, high = m.rng, hull.long * (span[1] - span[0])
    face, rim, hot = ramps
    where = lambda q: (q[:, 0] / hull.round * 2 * np.pi, span[0] + q[:, 1] / high * (span[1] - span[0]))
    for cell in cells(rng, n, hull.round, high, stretch, calm, lean):
        big, small = cell(gap / 2), cell(gap / 2 + bevel)
        if big is None or small is None:
            continue
        middle = small.mean(0)
        a, u = where(middle[None])
        if only is not None and not only((a[0] + np.pi) % (2 * np.pi) - np.pi, u[0]):
            continue
        q = outline(big, step)
        k = len(q)
        inner = resample(small, q)
        out = hull.out(a, u)[0]
        at = hull.at(a, u)[0] + out * rise
        surface = lambda r, lift: hull.at(*where(r)) + hull.out(*where(r)) * lift
        top = [surface(inner, rise), surface(middle + (inner - middle) * 0.5, rise), at[None]]
        tilt = out + rng.normal(0, 0.07, 3)  # broken glass: no facet lies quite like the next
        tilt /= np.linalg.norm(tilt)
        top = [p - tilt * ((p - at) @ tilt)[:, None] * flat for p in top]
        light = tone + rng.uniform(-0.12, 0.16)
        pos = np.concatenate([surface(q, -deep), surface(q, rise * 0.25), top[0]])
        tri = facing(pos, ring_faces(k, 2)[2 * k:], out)
        wall = ring_faces(k, 1)
        same = (facing(pos, ring_faces(k, 2)[2 * k:], out) == ring_faces(k, 2)[2 * k:]).all()
        wall = wall if same else wall[:, ::-1]
        colour = np.concatenate([shade(hot, np.full(k, 0.55)), shade(hot, np.full(k, 0.12)), shade(rim, 0.45 + 0.25 * noise(top[0], 14, 5))])
        m.add(pos, np.concatenate([wall, tri]), colour)
        pos = np.concatenate(top)
        spoke = np.stack([k + np.arange(k), k + (np.arange(k) + 1) % k, np.full(k, 2 * k)], 1)
        tri = np.concatenate([ring_faces(k, 1), spoke])
        m.add(pos, facing(pos, tri, out), shade(face, light + 0.16 * noise(pos, 7, 6) + 0.10 * noise(pos, 24, 7)))


def under(m, hull, rings, sides, colour, sink=0.006, span=(0.0, 1.0), only=None):
    """What shows between the plates."""
    a = np.arange(sides) / sides * 2 * np.pi
    u = np.linspace(span[0], span[1], rings)
    aa, uu = np.tile(a, rings), np.repeat(u, sides)
    pos = hull.at(aa, uu) - hull.out(aa, uu) * sink
    tri = ring_faces(sides, rings - 1)
    if only is not None:
        t = pos_angle = (aa[tri[:, 0]] + np.pi / sides + np.pi) % (2 * np.pi) - np.pi
        tri = tri[[bool(only(x, y)) for x, y in zip(pos_angle, uu[tri].mean(1))]]
    p = pos[tri]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    ways = hull.out(aa[tri[:, 0]], uu[tri].mean(1))
    flip = (n * ways).sum(1) < 0
    tri[flip] = tri[flip][:, ::-1]
    used, small = np.unique(tri, return_inverse=True)
    m.add(pos[used], small.reshape(-1, 3), np.broadcast_to(colour, len(used)), smooth(pos, tri)[used])


def shard(m, line, wide, thick, ramps, up=(0, 0, 1), tone=0.4, sharp=1.0):
    """A long splinter of glass along a line: four sides with hard edges, ending in a point."""
    face, rim, _ = ramps
    c = curve(line, 7)
    t = np.linspace(0, 1, 7)
    w = np.interp(t, (0, 0.25, 0.7, 1), (0.75, 1, 0.62, 0.02)) * wide * sharp
    d = np.interp(t, (0, 0.25, 0.7, 1), (0.8, 1, 0.6, 0.02)) * thick
    along = np.gradient(c, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, np.broadcast_to(np.asarray(up, float), c.shape))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    top = np.cross(side, along)
    edges = [c + side * w[:, None], c + top * d[:, None], c - side * w[:, None], c - top * d[:, None]]
    for k in range(4):
        pos = np.concatenate([edges[k], edges[(k + 1) % 4]])
        i = np.arange(6)
        tri = np.concatenate([np.stack([i, i + 1, i + 8], 1), np.stack([i, i + 8, i + 7], 1)])
        out = (edges[k] + edges[(k + 1) % 4]).mean(0) / 2 - c.mean(0)
        light = tone + (0.18, 0.05, -0.05, -0.12)[k] + 0.12 * noise(pos, 11, 8)
        colour = shade(face, light)
        colour[:7] = np.where(t < 0.9, colour[:7], shade(rim, 0.6))
        m.add(pos, facing(pos, tri, out), colour)


def ribbon(m, line, wide, colour, side=(1, 0, 0), twist=0.0):
    """A flat tongue, seen from both sides: widths along a smooth line."""
    n = len(np.atleast_1d(wide))
    c = curve(line, n)
    along = np.gradient(c, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    s = np.cross(along, np.cross(np.broadcast_to(np.asarray(side, float), c.shape), along))
    s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
    o = np.cross(along, s)
    a = np.linspace(0, twist, n)[:, None]
    s = s * np.cos(a) + o * np.sin(a)
    w = np.asarray(wide, float)[:, None]
    pos = np.concatenate([c - s * w, c + s * w])
    i = np.arange(n - 1)
    tri = np.concatenate([np.stack([i, i + 1, i + n + 1], 1), np.stack([i, i + n + 1, i + n], 1)])
    colour = np.broadcast_to(colour, n)
    nor = np.cross(along, s)
    # Both sides: the game leaves out what is seen from behind.
    m.add(pos, tri, np.tile(colour, 2), np.tile(-nor, (2, 1)))
    m.add(pos, tri[:, ::-1], np.tile(colour, 2), np.tile(nor, (2, 1)))
