"""SISVEL, the ghost, as triangle meshes. Metres, as large as he is: 2.4 m, floating.

A body of veils in layers, like a jellyfish: three bells one under the other, each with loose veils round it, and
ribbons below. No legs. In the hood there is no face, only darkness and three level slits of light, one over the
other. Two long thin hands float beside the veils and are joined to nothing.

Axes: hood and bells have +x right, +y ahead, +z up, and hang from their origin. A loose veil has its origin in the
middle of its upper edge, +y away from the body, and hangs down along -z; so does a ribbon. Hands go along +y from the
wrist, the back of the hand looks along +z. What the powers use has its origin in its middle.
scripts/lib/veil.luau puts them together and knows how long they are.
"""
import numpy as np

import shapes
from shapes import Mesh, curve, noise, shade, tube
from tiles import Hull, facing, ring_faces, under

VEIL, HEM, THIN, NIGHT, SKIN, BLACK = range(0, 96, 16)


def palette():
    return shapes.palette(((13, 10, 34), (84, 72, 160)), ((70, 78, 140), (214, 222, 255)), ((30, 26, 78), (134, 128, 214)), ((3, 3, 9), (30, 26, 62)),
                          ((44, 40, 96), (206, 212, 250)), ((0, 0, 0), (0, 0, 0)))


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def grid_faces(n, k):
    """Triangles of a grid of n rows and k columns."""
    i, j = [v.ravel() for v in np.meshgrid(np.arange(n - 1), np.arange(k - 1), indexing='ij')]
    a, b, c, d = i * k + j, i * k + j + 1, (i + 1) * k + j + 1, (i + 1) * k + j
    return np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])


def outwards(pos, tri, middle):
    """Triangles turned so that each looks away from `middle` (one point for each vertex)."""
    p, q = pos[tri], np.broadcast_to(middle, pos.shape)[tri]
    turn = (np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]) * (p - q).mean(1)).sum(1) < 0
    tri = tri.copy()
    tri[turn] = tri[turn][:, ::-1]
    return tri


def cloth(m, pos, tri, light, dark, thick=0.0035):
    """A veil seen from both sides, `tri` looking outwards; inside it is darker. `light`, `dark`: palette places."""
    nor = shapes.smooth(pos, tri)
    m.add(pos + nor * thick, tri, light, nor)
    m.add(pos - nor * thick, tri[:, ::-1], dark, -nor)


def tone(t, edge, fold, base=0.20, rise=0.42):
    """How light a veil is: dark where it hangs, paler towards the hem, as if light came through."""
    return base + rise * t ** 1.6 + 0.10 * fold + 0.16 * edge


# --- the hood: origin at the neck ---

HOOD = [(-0.085, 0.118, 0.118, -0.006), (-0.02, 0.142, 0.146, -0.002), (0.09, 0.186, 0.190, 0.006), (0.21, 0.214, 0.224, 0.018), (0.32, 0.214, 0.232, 0.026), (0.42, 0.184, 0.210, 0.020), (0.50, 0.128, 0.156, 0.004), (0.558, 0.064, 0.082, -0.012), (0.585, 0.0006, 0.0008, -0.020)]
pleats = lambda a, u: 0.0080 * np.cos(11 * np.asarray(a)) * (0.25 + np.abs(np.sin(np.asarray(a) / 2))) * np.sin(np.pi * np.clip(1.0 - np.asarray(u), 0, 1)) ** 0.7
OUTER = Hull(HOOD, 'z', 1.0, pleats)
lower = lambda z, by: z - by * max(0.0, z - 0.30) / 0.285  # what is inside ends under the crown, or it comes out at the top
INNER = Hull([(lower(z, 0.030), w * 0.86, d * 0.84, y - 0.016) for z, w, d, y in HOOD], 'z', 1.0)
VOID = Hull([(lower(z, 0.075), w * 0.72, d * 0.66, y - 0.030) for z, w, d, y in HOOD], 'z', 1.0)  # what is in there: nothing
at_z = lambda z: (z + 0.085) / 0.670
LOW, HIGH = at_z(0.040), at_z(0.445)  # where the opening begins and ends


def opening(u):
    """Half the width of the opening, radians: like a leaf, widest over its middle."""
    k = np.clip((np.asarray(u, float) - LOW) / (HIGH - LOW), 0, 1)
    return 0.94 * np.sin(np.pi * k ** 0.92) ** 0.66


def cowl(inside):
    """The hood; `inside`: what is seen in the opening, and the canals on it, which are a file of their own."""
    def make():
        m = Mesh(2001)
        n, k = (24, 11) if inside else (30, 31)
        u = np.linspace(0, 1, n)
        round_ = np.array((0, 0.03, 0.08, 0.15, 0.25, 0.5, 0.75, 0.85, 0.92, 0.97, 1)) if inside else np.linspace(0, 1, k)
        uu, ss = np.meshgrid(u, round_, indexing='ij')
        gap = opening(uu)
        a = gap + ss * (2 * np.pi - 2 * gap)
        near = np.exp(-(np.minimum(ss, 1 - ss) * 2 * np.pi * 0.15 / 0.018) ** 2) * (gap > 0.02)  # beside the opening
        hull = INNER if inside else OUTER
        rim = OUTER.at(a, uu) + OUTER.out(a, uu) * (0.012 * near)[..., None]
        pos = (hull.at(a, uu) if inside else rim).reshape(-1, 3)
        tri = outwards(pos, grid_faces(n, k), pos * (0, 0, 1))
        if inside:
            m.add(pos, tri[:, ::-1], shade(NIGHT, 0.20 + 0.5 * near).ravel())
            under(m, VOID, 14, 16, BLACK, sink=0.0)
            # Canals from the crown down, like those of a jellyfish.
            for way in np.arange(9) * 2 * np.pi / 9 + np.pi:
                top = np.linspace(0.99, HIGH + 0.05, 5) if np.cos(way) > 0.35 else np.linspace(0.99, 0.20, 15)
                line = OUTER.at(way, top) + OUTER.out(way, top) * 0.0025
                r = 0.0034 * np.sin(np.linspace(0.25, np.pi - 0.12, len(top))) ** 0.6
                p, t = tube(line, r, r, 5, up=unit((np.cos(way), -np.sin(way), 0.01)))
                m.add(p, t, shade(THIN, 0.70))
            return m
        fold = 0.5 + 0.5 * np.cos(11 * a)
        m.add(pos, tri, shade(VEIL, 0.16 + 0.34 * uu ** 1.3 + 0.16 * fold + 0.05 * noise(pos, 3, 2).reshape(uu.shape)).ravel())
        # The wall from its edge to the inner side.
        for q in (0, k - 1):
            both = np.concatenate([rim[:, q], INNER.at(a[:, q], u)])
            i = np.arange(n - 1)
            t = np.concatenate([np.stack([i, i + 1, i + n + 1], 1), np.stack([i, i + n + 1, i + n], 1)])
            m.add(both, facing(both, t, np.array((-1.0 if q == 0 else 1.0, 0.6, 0))), np.concatenate([shade(HEM, np.full(n, 0.55)), shade(VEIL, np.full(n, 0.5))]))
        return m
    return make


def lip():
    """The line of light round the opening."""
    m = Mesh(2002)
    k = np.linspace(0.02, 0.98, 25)
    u = LOW + (HIGH - LOW) * k
    r = opening(u)
    line = np.concatenate([OUTER.at(r, u) + OUTER.out(r, u) * 0.014, (OUTER.at(-r, u) + OUTER.out(-r, u) * 0.014)[::-1]])
    ring_ = len(line)
    ahead = np.array((0, 1.0, 0.1))
    along = np.roll(line, -1, 0) - np.roll(line, 1, 0)
    side = np.cross(along, ahead)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    pos = np.concatenate([line - side * 0.0042, line + side * 0.0042])
    i = np.arange(ring_)
    j = (i + 1) % ring_
    tri = np.concatenate([np.stack([i, j, j + ring_], 1), np.stack([i, j + ring_, i + ring_], 1)])
    m.add(pos, facing(pos, tri, ahead), BLACK)
    m.add(pos - (0, 0.004, 0), facing(pos, tri, -ahead), BLACK)
    return m


def slit(z, wide, half, sag, wild=0.0):
    """A level slit of light on the darkness in the hood; `wild`: torn open, with ragged edges."""
    def make():
        m = Mesh(2003)
        n = 27
        t = np.linspace(-1, 1, n)
        a = t * wide
        h = half * np.sqrt(np.clip(1 - np.abs(t) ** 2.6, 0.004, 1))
        rag = wild * half * np.sin(np.arange(n) * 2.4) * (1 - t ** 2)
        middle = z - sag * t ** 2
        rows = []
        for k, lift in ((-1, 0.006), (0, 0.011), (1, 0.006)):
            u = at_z(middle + k * h + (rag if k else 0) * k)
            rows.append(VOID.at(a, u) + VOID.out(a, u) * lift)
        pos = np.concatenate(rows)
        m.add(pos, facing(pos, grid_faces(3, n), np.array((0, 1.0, 0))), BLACK)
        return m
    return make


# --- the bells: origin at the middle of the upper edge, hanging down along -z ---

WITHIN = 0.88  # how much narrower a whole bell is than the loose veils round it, so that they can swing onto it


class Bell:
    """A bell of cloth. rows: (how far down, radius), smoothed; `folds` of them, `deep` metres at the hem."""

    def __init__(self, rows, folds, deep, turn=0.0):
        self.r, self.folds, self.deep, self.turn = curve(rows, 100), folds, deep, turn

    def radius(self, t):
        return np.interp(t, np.linspace(0, 1, 100), self.r[:, 1])

    def at(self, a, t, longer=0.0):
        """Points at the angles `a` (0 is ahead) and `t` from the top (0) to the hem (1)."""
        a, t = np.broadcast_arrays(np.asarray(a, float), np.asarray(t, float))
        down = np.interp(t, np.linspace(0, 1, 100), self.r[:, 0]) + longer * t ** 3
        r = self.radius(t) * WITHIN + self.deep * np.cos(self.folds * a + self.turn) * t ** 1.3
        return np.stack([r * np.sin(a), r * np.cos(a), -down], -1)


# How far down each bell goes, and how wide it is there; the loose veils are the same, a little further out.
BELLS = (Bell([(0, 0.100), (0.05, 0.182), (0.14, 0.260), (0.25, 0.312), (0.35, 0.346), (0.42, 0.380)], 10, 0.016),
         Bell([(0, 0.190), (0.06, 0.248), (0.17, 0.312), (0.31, 0.360), (0.43, 0.392), (0.53, 0.432)], 9, 0.018, 0.7),
         Bell([(0, 0.180), (0.06, 0.224), (0.17, 0.268), (0.31, 0.292), (0.44, 0.304), (0.54, 0.330)], 8, 0.017, 1.5))


def bell(i):
    """One whole bell, a dark one: it fills what shows between the loose veils."""
    def make():
        m = Mesh(2010 + i)
        b, n, k = BELLS[i], 13, 45
        t, a = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 2 * np.pi, k), indexing='ij')
        pos = b.at(a, t, 0.030 * np.cos(b.folds * a)).reshape(-1, 3)
        tri = outwards(pos, grid_faces(n, k), np.stack([0 * a, 0 * a, pos[:, 2].reshape(a.shape)], -1).reshape(-1, 3))
        fold = 0.5 + 0.5 * np.cos(b.folds * a + b.turn)
        light = np.where(t > 0.94, shade(HEM, 0.30), shade(VEIL, 0.06 + 0.26 * t ** 1.5 + 0.16 * fold * t))
        cloth(m, pos, tri, light.ravel(), shade(NIGHT, 0.25 + 0.4 * t).ravel())
        return m
    return make


def hem(i):
    """The light along its lower edge, and a few canals that run up from it."""
    def make():
        m = Mesh(2020 + i)
        b, k = BELLS[i], 73
        a = np.linspace(0, 2 * np.pi, k)
        more = 0.030 * np.cos(b.folds * a)
        low, up = b.at(a, 1.0, more) - (0, 0, 0.004), b.at(a, 0.975, more)
        pos = np.concatenate([low, up])
        tri = grid_faces(2, k)
        middle = np.stack([0 * pos[:, 0], 0 * pos[:, 0], pos[:, 2]], 1)
        t = outwards(pos, tri, middle)
        nor = shapes.smooth(pos, t)
        for side in (1, -1):
            m.add(pos + nor * 0.006 * side, t if side > 0 else t[:, ::-1], BLACK, nor * side)
        for q in range(b.folds):
            way = (2 * np.pi * q - b.turn) / b.folds
            t_ = np.linspace(0.42 + 0.12 * (q % 3), 0.97, 9)
            line = b.at(way, t_) + np.array((np.sin(way), np.cos(way), 0)) * 0.006
            r = 0.0030 * np.linspace(0.15, 1, 9)
            p, f = tube(line, r, r, 4, up=(np.sin(way), np.cos(way), 0.01))
            m.add(p, f, BLACK)
        return m
    return make


# --- the loose veils: pieces of a bell that hang on their own ---

VEILS = 5  # of them round each bell
OUT = 0.030  # metres


def veil(i, half, longer, seed):
    """One of them, `half` its width in radians; it ends in a tongue."""
    def make():
        m = Mesh(seed)
        b, n, k = BELLS[i], 22, 23
        t, s = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        a = s * half * (1 - 0.10 * t ** 2) * (0.90 + 0.10 * np.minimum(1, t * 6))
        r = b.radius(t) + OUT * np.minimum(1, 0.25 + 3 * t) + 0.016 * np.cos(4.2 * s * np.pi / 2 + seed) * t ** 1.2 + 0.050 * t ** 5
        tongue = 1 - np.abs(s) ** 2.4
        down = np.interp(t, np.linspace(0, 1, 100), b.r[:, 0]) + t ** 3 * (longer * tongue - 0.055 * (1 - tongue))
        r0 = b.radius(0.0) + OUT * 0.25
        pos = np.stack([r * np.sin(a), r * np.cos(a) - r0, -down], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 1.0, 0.0)))
        rim = np.maximum(np.clip((t - 0.93) / 0.05, 0, 1), np.clip((np.abs(s) - 0.90) / 0.08, 0, 1) * np.clip(t * 3 - 0.3, 0, 1))
        fold = 0.5 + 0.5 * np.cos(4.2 * s * np.pi / 2 + seed)
        light = np.where(rim > 0.5, shade(HEM, 0.40 + 0.35 * t), shade(VEIL if i != 1 else THIN, tone(t, rim, fold, 0.18 if i != 1 else 0.06, 0.62 if i != 1 else 0.46) + 0.04 * noise(pos, 4, seed).reshape(t.shape)))
        dark = np.where(rim > 0.5, shade(HEM, 0.28), shade(NIGHT, 0.35 + 0.5 * t))
        cloth(m, pos, tri, light.ravel(), dark.ravel())
        # Two canals run down it.
        for q in (6, 11, 16):
            line = pos.reshape(n, k, 3)[2:-2, q] + (0, 0.0055, 0)
            r_ = 0.0026 * np.sin(np.linspace(0.3, np.pi - 0.2, len(line))) ** 0.6
            p, f = tube(line, r_, r_, 4, up=(0, 1, 0.01))
            m.add(p, f, shade(HEM, 0.45))
        return m
    return make


def ribbon(seed, long, wide, tail):
    """A long frill that hangs from under the last bell; `tail`: it ends in a point."""
    def make():
        m = Mesh(seed)
        n, k = 20, 7
        t, s = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide * ((1 - t) ** 0.6 if tail else 0.75 + 0.25 * np.cos(t * 2.2))
        w = np.maximum(w, 0.002)
        x = s * w + 0.012 * np.sin(t * 5 + seed)
        y = 0.022 * np.sin(t * 7.5 + 2.6 * np.abs(s) + seed) * np.abs(s) + 0.014 * np.sin(t * 4.1 + seed)
        pos = np.stack([x, y, -t * long], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 1.0, 0)))
        rim = np.abs(s) > 0.8
        light = np.where(rim, shade(HEM, 0.35 + 0.35 * t), shade(THIN, 0.12 + 0.5 * t))
        cloth(m, pos, tri, light.ravel(), np.where(rim, shade(HEM, 0.25), shade(VEIL, 0.3)).ravel(), 0.0025)
        return m
    return make


# --- the hands ---

def finger(m, points, r, seed):
    n = 13
    c = curve(points, n)
    t = np.linspace(0, 1, n)
    knots = 1 + 0.30 * np.exp(-((t - 0.36) / 0.07) ** 2) + 0.24 * np.exp(-((t - 0.67) / 0.06) ** 2)
    w = r * np.interp(t, (0, 0.5, 0.85, 1), (1.0, 0.80, 0.55, 0.10)) * knots
    p, f = tube(c, w, w * 1.05, 8, up=(1, 0.1, 0.2))
    m.add(p, f, shade(SKIN, np.concatenate([np.repeat(0.34 + 0.52 * t, 8), [0.3, 1.0]]) + 0.05 * noise(p, 9, seed)))


def hand(left, wide):
    """Long and thin, with a wisp of veil instead of an arm. `wide`: the fingers are spread, like claws."""
    def make():
        m = Mesh(2050)
        palm = [(-0.030, 0.010, 0.009, 0.009, 0), (0.0, 0.019, 0.014, 0.013, 0), (0.045, 0.030, 0.016, 0.015, 0.002), (0.088, 0.036, 0.014, 0.014, 0.002), (0.112, 0.030, 0.009, 0.010, 0)]
        pos, tri = shapes.body_part(m, palm, 12, 12, 0.0008, 5, 0.92)
        m.add(pos, tri, shade(SKIN, 0.22 + 0.9 * np.clip(pos[:, 1] + 0.03, 0, 0.15) + 0.05 * noise(pos, 9, 4)))
        for q, x in enumerate((-0.026, -0.009, 0.010, 0.027)):
            long = (0.88, 1.03, 1.0, 0.82)[q] * 0.215
            if wide:
                out = (x / 0.027) * 0.42
                pts = [(x, 0.095, 0.002), (x + out * 0.30 * long, 0.095 + 0.33 * long, 0.022), (x + out * 0.72 * long, 0.095 + 0.70 * long, 0.004), (x + out * 0.95 * long, 0.095 + 0.92 * long, -0.045)]
            else:
                out = (x / 0.027) * 0.10
                bow = 0.018 * q
                pts = [(x, 0.095, 0.001), (x + out * 0.33 * long, 0.095 + 0.35 * long, 0.004 - bow * 0.3), (x + out * 0.66 * long, 0.095 + 0.68 * long, -0.024 - bow), (x + out * 0.8 * long, 0.095 + 0.94 * long, -0.074 - bow)]
            finger(m, pts, 0.0098, 11 + q)
        thumb = [(-0.022, 0.020, -0.004), (-0.056, 0.060, -0.010), (-0.080, 0.110, -0.016), (-0.092, 0.158, -0.036)] if wide else [(-0.020, 0.022, -0.006), (-0.043, 0.066, -0.020), (-0.047, 0.115, -0.038), (-0.036, 0.158, -0.058)]
        finger(m, thumb, 0.0098, 17)
        # Wisps of veil: they flow back from the wrist, and there is no arm in them.
        for q in range(5):
            a = q * 2 * np.pi / 5 + 0.4
            root = np.array((np.cos(a) * 0.015, 0.012, np.sin(a) * 0.012))
            long = 0.15 + 0.05 * (q % 3)
            line = [root, root * (1.7, 0, 1.7) + (0, -0.04, 0), root * (2.2, 0, 2.2) + (0, -long * 0.6, -0.006), root * (1.2, 0, 1.2) + (0, -long, -0.022)]
            c = curve(line, 11)
            along = np.gradient(c, axis=0)
            along /= np.linalg.norm(along, axis=1, keepdims=True)
            side = np.cross(along, (np.cos(a), 0, np.sin(a)))
            side /= np.linalg.norm(side, axis=1, keepdims=True)
            w = 0.017 * np.interp(np.linspace(0, 1, 11), (0, 0.35, 0.7, 1), (0.8, 1.15, 0.8, 0.06))[:, None]
            pos = np.concatenate([c - side * w, c, c + side * w]).reshape(3, 11, 3).transpose(1, 0, 2).reshape(-1, 3)
            tri = facing(pos, grid_faces(11, 3), np.array((np.cos(a), 0, np.sin(a))))
            t = np.repeat(np.linspace(0, 1, 11), 3)
            cloth(m, pos, tri, shade(THIN, 0.55 - 0.40 * t), shade(VEIL, 0.35 - 0.2 * t), 0.0018)
        if left:
            m.pos = [p * (-1, 1, 1) for p in m.pos]
            m.nor = [p * (-1, 1, 1) for p in m.nor]
            m.tri = [t[:, ::-1] for t in m.tri]
        return m
    return make


# --- the plates of the shell he comes out of: origin in the middle, +y outwards, +z up ---

def petal(seed, wide, high, turn, glow):
    """A stiff piece of veil, folded and drawn out to a tongue below, bent round the body."""
    def make():
        m = Mesh(seed)
        n, k = 19, 17
        s, t = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
        w = wide / 2 * np.interp(s, np.linspace(0, 1, 7), (0.62, 0.93, 1.0, 0.98, 0.86, 0.60, 0.10))
        x = t * w + turn * np.sin(s * np.pi) * 0.5
        z = (0.5 - s) * high + 0.03 * np.cos(t * 3 * np.pi) * s ** 2
        y = -x ** 2 / (2 * 0.56) + 0.020 * np.cos(t * 3.4 * np.pi + seed) * (0.25 + 0.75 * s) + 0.03 * s ** 4
        pos = np.stack([x, y, z], -1).reshape(-1, 3)
        tri = facing(pos, grid_faces(n, k), np.array((0, 1.0, 0)))
        if glow:
            # Only a frame: from behind, the plate is to be seen, not a lamp.
            edge = ((np.abs(t) > 0.80) | (np.abs(2 * s - 1) > 0.88)).ravel()
            tri = tri[edge[tri].all(1)]
            used, tri = np.unique(tri, return_inverse=True)
            grown = pos[used] * (1.06, 1, 1.03) - (0, 0.014, 0)
            m.add(grown, tri.reshape(-1, 3), BLACK)
            m.add(grown - (0, 0.004, 0), tri.reshape(-1, 3)[:, ::-1], BLACK)
            return m
        rim = np.maximum(np.abs(t), np.abs(2 * s - 1) ** 3) > 0.90
        fold = 0.5 + 0.5 * np.cos(t * 3.4 * np.pi + seed)
        light = np.where(rim, shade(HEM, 0.62), shade(VEIL, 0.26 + 0.34 * s + 0.26 * fold))
        cloth(m, pos, tri, light.ravel(), shade(NIGHT, 0.5 * np.ones_like(s)).ravel(), 0.006)
        for q in (4, 8, 12):
            line = pos.reshape(n, k, 3)[1:-2, q] + (0, 0.009, 0)
            r = 0.0045 * np.sin(np.linspace(0.3, np.pi - 0.2, len(line))) ** 0.6
            p, f = tube(line, r, r, 4, up=(0, 1, 0.01))
            m.add(p, f, shade(HEM, 0.40))
        return m
    return make


# --- what his powers use; origin in the middle ---

def wave(r, angle, wide, seed, lines=3):
    """A piece of a ring of sound with the radius `r` round the z axis, which is at (0, -r, 0): thin lines, one over
    the other, the middle one the thickest. Seen from all sides."""
    def make():
        m = Mesh(seed)
        n = 21
        s = np.linspace(-1, 1, n)
        for q in range(lines):
            off = q - (lines - 1) / 2
            a = s * angle / 2 * (1 - 0.16 * abs(off))
            w = wide * (1 - 0.45 * abs(off)) * np.cos(s * np.pi / 2 * 0.97) ** 0.6
            far = r - abs(off) * 0.10 * r ** 0.5 + 0.014 * np.sin(s * 17 + q * 2) * r ** 0.5
            for tilt in (0.0, np.pi / 2):  # a level band and an upright one
                edge = lambda k: np.stack([(far + k * w * np.cos(tilt)) * np.sin(a), (far + k * w * np.cos(tilt)) * np.cos(a) - r, off * 0.16 * r ** 0.5 + k * w * np.sin(tilt)], 1)
                pos = np.concatenate([edge(-1), edge(1)])
                way = np.array((0, 0, 1.0)) if tilt == 0 else np.array((0, 1.0, 0))
                for side in (1, -1):
                    m.add(pos + way * 0.0012 * side, facing(pos, grid_faces(2, n), way * side), BLACK)
        return m
    return make


def wisp(seed, long, wide):
    """A curl of mist that stands up from its origin along +z, seen from all sides: it is a thin rolled veil."""
    def make():
        m = Mesh(seed)
        rng = np.random.default_rng(seed)
        for q in range(3):
            n, k = 15, 4
            t, s = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing='ij')
            a = rng.uniform(0, 6.3) + t * 3.2
            r = wide * (0.25 + 0.9 * t) * rng.uniform(0.7, 1.0)
            w = wide * 0.42 * np.sin(np.pi * np.clip(0.05 + 0.93 * t, 0, 1)) ** 0.8
            z = (t - 0.35) * long * rng.uniform(0.8, 1.05) + s * w * 0.75
            pos = np.stack([r * np.cos(a + s * 0.35), r * np.sin(a + s * 0.35), z], -1).reshape(-1, 3)
            tri = grid_faces(n, k)
            cloth(m, pos, tri, shade(THIN, 0.30 + 0.6 * t).ravel(), shade(HEM, 0.20 + 0.5 * t).ravel(), 0.0025)
        return m
    return make


SLITS = {'a': (0.334, 0.92, 0.0080, 0.010), 'b': (0.254, 1.16, 0.0098, 0.014), 'c': (0.180, 0.86, 0.0074, 0.008)}  # height over the neck, half width in radians, half height, sag

body = {'sv_hood': cowl(False), 'sv_inside': cowl(True), 'sv_lip': lip}
for name, spec in SLITS.items():
    body['sv_slit_' + name] = slit(*spec)
    body['sv_gape_' + name] = slit(spec[0], spec[1] * 0.92, spec[2] * 3.3, spec[3], 0.22)
for i_, name in enumerate('abc'):
    body['sv_bell_' + name] = bell(i_)
    body['sv_hem_' + name] = hem(i_)
    body['sv_veil_' + name] = veil(i_, 0.86, (0.075, 0.105, 0.120)[i_], 2031 + i_)
body.update({'sv_frill': ribbon(2041, 0.31, 0.078, False), 'sv_tail': ribbon(2042, 0.33, 0.068, True), 'sv_hand_l': hand(True, False), 'sv_hand_r': hand(False, False), 'sv_claw_l': hand(True, True), 'sv_claw_r': hand(False, True)})

# Name: the shape, and how many files it is cut into. scripts/lib/aliens/sisvel.luau knows these names.
PARTS = {name: (make, 1) for name, make in body.items()}
PARTS.update({
    'sv_plate_a': (petal(2071, 0.64, 0.92, 0.05, False), 1), 'sv_plate_b': (petal(2072, 0.62, 0.90, -0.06, False), 1), 'sv_rim_a': (petal(2071, 0.64, 0.92, 0.05, True), 1), 'sv_rim_b': (petal(2072, 0.62, 0.90, -0.06, True), 1),
    # The powers: scripts/lib/aliens/sisvel_powers.luau.
    'sv_wave_a': (wave(1.0, 0.70, 0.022, 2081), 1), 'sv_wave_b': (wave(2.8, 0.66, 0.034, 2082), 1), 'sv_wave_c': (wave(6.0, 0.56, 0.048, 2083), 1),
    'sv_mist_a': (wisp(2091, 0.55, 0.16), 1), 'sv_mist_b': (wisp(2092, 0.80, 0.24), 1),
})

CORAL, EDGE = (1.0, 0.26, 0.17), (0.40, 0.52, 1.0)
GLOWS = {'sv_lip': (120.0, EDGE), 'sv_rim_a': (330.0, CORAL), 'sv_rim_b': (330.0, CORAL), 'sv_wave_a': (330.0, CORAL), 'sv_wave_b': (270.0, CORAL), 'sv_wave_c': (220.0, CORAL)}
GLOWS.update({k: (300.0, CORAL) for k in PARTS if k.startswith(('sv_slit', 'sv_gape'))})
GLOWS.update({k: (120.0, EDGE) for k in PARTS if k.startswith('sv_hem')})
