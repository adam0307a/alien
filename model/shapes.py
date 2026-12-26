"""Tools to make shapes out of triangles. Metres; +y is forward (along a limb), +z is up.

What an alien looks like is in the file with its name; that file has PARTS (name of the part: the
function that makes its Mesh, and how many files it is cut into, see build.py) and palette().
"""
import numpy as np


def ramp(a, b, n=16):
    t = np.linspace(0, 1, n)[:, None]
    return np.rint(np.array(a) * (1 - t) + np.array(b) * t).astype(int)


def palette(*ramps):
    """The 192 colours of a model, in ramps of 16 shades from dark to light: palette((dark, light), ...)
    with (red, green, blue) from 0 to 255. The first ramp starts at place 0, the next at 16: see shade()."""
    colours = np.zeros((192, 4), np.uint8)
    colours[:] = (40, 32, 28, 255)
    for k, (a, b) in enumerate(ramps):
        colours[16 * k:16 * k + 16, :3] = ramp(a, b)
    return colours.tobytes()


class Mesh:
    def __init__(self, seed):
        self.pos, self.nor, self.col, self.tri, self.n = [], [], [], [], 0
        self.rng = np.random.default_rng(seed)

    def add(self, pos, tri, col, nor=None):
        pos, tri = np.asarray(pos, float), np.asarray(tri, int)
        a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
        keep = np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-9
        tri = tri[keep]
        if nor is None:
            nor = smooth(pos, tri)
        self.pos.append(pos)
        self.nor.append(nor)
        self.col.append(np.broadcast_to(np.asarray(col), len(pos)).astype(int))
        self.tri.append(tri + self.n)
        self.n += len(pos)
        return pos, nor

    def arrays(self):
        return [np.concatenate(x) for x in (self.pos, self.nor, self.col, self.tri)]


def smooth(pos, tri):
    """Vertex normals; vertices at the same place share one."""
    _, same = np.unique(np.round(pos, 6), axis=0, return_inverse=True)
    same = same.ravel()
    n = np.zeros((same.max() + 1, 3))
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    face = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(n, same[tri[:, k]], face)
    n = n[same]
    size = np.linalg.norm(n, axis=1, keepdims=True)
    return np.where(size > 1e-12, n / np.maximum(size, 1e-12), (0, 0, 1))


def noise(p, scale, seed):
    """Smooth noise, about -1 to 1."""
    rng = np.random.default_rng(seed)
    out = np.zeros(len(p))
    for k in range(6):
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        out += np.sin(p @ d * scale * (1 + 0.5 * k) * 2 * np.pi + rng.uniform(0, 6.3)) / (1 + 0.5 * k)
    return out / 2


def curve(points, n):
    """`n` points on a smooth curve through the given ones."""
    p = np.asarray(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    t = np.linspace(0, len(points) - 1, n)
    i = np.minimum(t.astype(int), len(points) - 2)
    u = (t - i)[:, None]
    a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
    return 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3)


def tube(centres, wide, high, sides, up=(0, 0, 1), square=1.0):
    """A closed tube round a line of points. Returns points and triangles; the last two are the ends."""
    c = np.asarray(centres, float)
    along = np.gradient(c, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, np.broadcast_to(np.asarray(up, float), c.shape))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    top = np.cross(side, along)
    a = np.arange(sides) / sides * 2 * np.pi
    x, z = np.cos(a), np.sin(a)
    x, z = np.sign(x) * np.abs(x) ** square, np.sign(z) * np.abs(z) ** square
    wide, high = np.asarray(wide)[:, None, None], np.asarray(high)[:, None, None]
    p = c[:, None] + side[:, None] * x[None, :, None] * wide + top[:, None] * z[None, :, None] * high
    n = len(c)
    pos = np.vstack([p.reshape(-1, 3), c[0], c[-1]])
    tri = []
    for i in range(n - 1):
        for j in range(sides):
            q, r = i * sides + j, i * sides + (j + 1) % sides
            tri += [(q, r + sides, r), (q, q + sides, r + sides)]
    for j in range(sides):
        k = (j + 1) % sides
        tri += [(n * sides, j, k), (n * sides + 1, (n - 1) * sides + k, (n - 1) * sides + j)]
    tri = np.array(tri)
    # Whichever way the frame came out, triangles must face outwards.
    a, b, d = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    middle = np.repeat(c[:-1] + c[1:], 2 * sides, axis=0) / 2
    out = ((np.cross(b - a, d - a)) * ((a + b + d) / 3)[:]).sum(1)[:len(middle)] - (np.cross(b - a, d - a)[:len(middle)] * middle).sum(1)
    if out.sum() < 0:
        tri = tri[:, ::-1]
    return pos, tri


def ball(centre, r, rings=8, sides=12):
    t = np.linspace(0.02, np.pi - 0.02, rings)
    r = np.broadcast_to(np.asarray(r, float), 3)
    c = np.asarray(centre, float) + np.stack([0 * t, -np.cos(t) * r[1], 0 * t], 1)
    return tube(c, np.sin(t) * r[0], np.sin(t) * r[2], sides)


def shade(at, value):
    """A palette place: value 0..1 on the ramp that starts at `at`."""
    return at + np.clip(np.rint(np.asarray(value) * 15), 0, 15).astype(int)


def hair(mesh, pos, nor, tri, count, length, lean, colour, thick=0.007, where=None):
    """Bristles standing on a surface, leaning towards `lean`, lit like the surface under them."""
    rng = mesh.rng
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    if where is not None:
        area = area * where((a + b + c) / 3)
    pick = rng.choice(len(tri), count, p=area / area.sum())
    u, v = rng.random(count), rng.random(count)
    swap = u + v > 1
    u[swap], v[swap] = 1 - u[swap], 1 - v[swap]
    root = a[pick] + (b - a)[pick] * u[:, None] + (c - a)[pick] * v[:, None]
    n = nor[tri[pick, 0]]
    d = n + np.asarray(lean) + rng.normal(0, 0.22, (count, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    size = length * rng.uniform(0.55, 1.25, count)[:, None]
    side = np.cross(d, (0.31, 0.52, 0.79))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    other = np.cross(d, side)
    p = np.empty((count, 4, 3))
    for k in range(3):
        w = k * 2 * np.pi / 3
        p[:, k] = root - d * 0.01 + (side * np.cos(w) + other * np.sin(w)) * thick
    p[:, 3] = root + d * size
    base = np.arange(count)[:, None] * 4
    tris = np.concatenate([base + [k, (k + 1) % 3, 3] for k in range(3)])
    normals = np.repeat(n[:, None] + d[:, None] * 0.35, 4, axis=1).reshape(-1, 3)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    tone = np.repeat(colour + rng.integers(0, 7, count), 4)
    mesh.add(p.reshape(-1, 3), tris, tone, normals)


def body_part(mesh, rows, rings, sides, wave, seed, square=1.0):
    """Rows of (y, half width, height above, height below, z), smoothed into a lumpy hull."""
    r = curve(rows, rings)
    r[:, 1:4] = np.maximum(r[:, 1:4], 0.01)
    c = np.stack([0 * r[:, 0], r[:, 0], r[:, 4]], 1)
    pos, tri = tube(c, r[:, 1], np.ones(rings), sides, square=square)
    z = pos[:-2, 2] - np.repeat(r[:, 4], sides)
    pos[:-2, 2] = np.repeat(r[:, 4], sides) + np.where(z > 0, z * np.repeat(r[:, 2], sides), z * np.repeat(r[:, 3], sides))
    n = smooth(pos, tri)
    pos = pos + n * (noise(pos, 1.1, seed) * wave)[:, None]
    return pos, tri
