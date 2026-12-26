"""Reads and writes the game's clip files (.zcd): how a body moves, one turn for every bone and picture.

The layout is described by the VISE project (docs/custom-animations.md and scripts/stream-anim, MIT) and
was checked against clips that run in the game. A clip is a list of tracks. A track belongs to a bone and
holds either its turn (x, y, z, w, against the bone it hangs on) or its place there, one for every frame.
"""
import math
import struct

BASE = 0x50000000
LIMIT = 0xFFF0
TURN, PLACE = 0x98E1750C, 0xF791A95F
FORM = {TURN: (0, 4), PLACE: (2, 3)}
BITS = 12


def joaat(name):
    h = 0
    for c in name.lower().encode():
        h = (h + c) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


# ---- reading ----

def read(data):
    """{'name', 'clips': {hash: {'text', 'seconds', 'frames', 'tracks': {(bone, kind): [values, ...]}}}}"""
    magic, version, size, _ = struct.unpack_from('<4I', data)
    if magic != 0x38435352 or version & 0xFF != 0x41:
        raise ValueError('no clip file')
    s = data[16:]
    get = lambda form, at: struct.unpack_from('<' + form, s, at)

    def follow(at):
        q = get('Q', at)[0]
        if q == 0:
            return None
        if q >> 28 != 5 or q - BASE >= len(s):
            raise ValueError('pointer at %#x' % at)
        return q - BASE

    def text(at):
        at = follow(at)
        return s[at:s.index(b'\0', at)].decode()

    out = {'name': text(0x38), 'hash': get('I', 0x68)[0], 'clips': {}, 'size': len(s), 'map': follow(8)}
    buckets, count = follow(0x48), get('I', 0x50)[0]
    for b in range(count):
        node = follow(buckets + 8 * b)
        while node is not None:
            key, of = get('II', node)
            if of != out['hash'] or (of << 32 | key) % count != b:
                raise ValueError('a clip in the wrong bucket')
            out['clips'][key] = _clip(s, get, follow, text, follow(node + 8))
            node = follow(node + 0x10)
    return out


def _clip(s, get, follow, text, at):
    layer = follow(follow(at + 0x68))
    anim = follow(layer)
    _, _, frames, same = get('4H', anim + 0x20)
    blocks, tracks = follow(anim + 0x50), follow(anim + 0x60)
    n_blocks, n_tracks = get('H', anim + 0x58)[0], get('H', anim + 0x68)[0]
    heads = [get('3I', tracks + 12 * i) for i in range(n_tracks)]
    values = [[None] * 4 for _ in heads]
    for i in range(n_tracks):
        values[i] = [[] for _ in range(FORM.get(heads[i][1], (0, 4))[1])]
    odd = set()
    for b in range(n_blocks):
        block = follow(blocks + 8 * b)
        _, whole, _, first_bits, end, _, pictures, step, _, bits, _, _ = get('5I5H2B', block)
        body = block + 0x20
        params, rows, lists = body, body + first_bits, body + first_bits + pictures * step
        counts = get('11H', lists)
        lists += 22
        bit = 0
        for kind, n in enumerate(counts):
            for k in range(n):
                word = get('H', lists + 2 * k)[0]
                i, slot = word >> 2, word & 3
                if kind == 0:
                    x, y, z = get('3f', params)
                    params += 12
                    for c, v in enumerate((x, y, z, math.sqrt(max(0, 1 - x * x - y * y - z * z)))):
                        values[i][c] += [v] * (pictures - (b > 0))
                elif kind == 1:
                    for c, v in enumerate(get('3f', params)):
                        values[i][c] += [v] * (pictures - (b > 0))
                    params += 12
                elif kind == 2:
                    values[i][slot] += [get('f', params)[0]] * (pictures - (b > 0))
                    params += 4
                elif kind == 4:
                    wide, quantum, low = get('Iff', params)
                    params += 12
                    for f in range(b > 0, pictures):
                        word = int.from_bytes(s[rows + f * step:rows + (f + 1) * step], 'little')
                        values[i][slot].append((word >> bit & (1 << wide) - 1) * quantum + low)
                    bit += wide
                elif kind != 7:
                    odd.add(kind)
            lists += 2 * (n + -n % 4)
    out = {}
    for (bone, kind, _), v in zip(heads, values):
        if kind == TURN and v[0] and not v[3]:
            v[3] = [math.sqrt(max(0, 1 - x * x - y * y - z * z)) for x, y, z in zip(*v[:3])]
        out[bone, kind] = [list(x) for x in zip(*v)]
    return {'text': text(at + 0x28), 'seconds': get('f', at + 0x78)[0], 'frames': frames, 'blocks': n_blocks, 'tracks': out, 'odd': odd}


# ---- writing ----

def _channels(tracks, frames):
    """[(kind, track, component, what)], and the head of every track."""
    order = sorted(tracks, key=lambda k: (k[1], k[0]))
    out, heads = [], []
    for i, (bone, kind) in enumerate(order):
        rows = tracks[bone, kind]
        if len(rows) not in (1, frames):
            raise ValueError('a track of %d in a clip of %d' % (len(rows), frames))
        form, wide = FORM[kind]
        heads.append((bone, kind, form))
        if kind == TURN:
            # The last one is worked out by the game, which takes it to be positive.
            rows = [[c * (-1 if r[3] < 0 else 1) / math.sqrt(sum(x * x for x in r)) for c in r] for r in rows]
            wide = 3
        cols = [list(c) for c in zip(*rows)][:wide]
        still = [max(c) - min(c) < 1e-6 for c in cols]
        if all(still):
            out.append((0 if kind == TURN else 1, i, 0, [c[0] for c in cols]))
            continue
        for slot, c in enumerate(cols):
            if still[slot]:
                out.append((2, i, slot, c[0]))
            else:
                step = (max(c) - min(c)) / ((1 << BITS) - 1)
                out.append((4, i, slot, (step, min(c), [round((v - min(c)) / step) for v in c])))
        if kind == TURN:
            out.append((7, i, 3, None))
    return sorted(out, key=lambda c: c[0]), heads


def _block(channels, frames, n_tracks):
    params, wide, words = b'', 0, [0] * frames
    for kind, _, _, what in channels:
        if kind in (0, 1):
            params += struct.pack('<3f', *what)
        elif kind == 2:
            params += struct.pack('<f', what)
        elif kind == 4:
            params += struct.pack('<Iff', BITS, what[0], what[1])
            for f in range(frames):
                words[f] |= what[2][f] << wide
            wide += BITS
    step = (wide + 31) // 32 * 4
    rows = b''.join(w.to_bytes(step, 'little') for w in words) if wide else b''
    lists = [[c for c in channels if c[0] == kind] for kind in range(11)]
    tail = struct.pack('<11H', *map(len, lists))
    for part in lists:
        tail += b''.join(struct.pack('<H', i << 2 | slot) for _, i, slot, _ in part)
        tail += struct.pack('<H', n_tracks << 2) * (-len(part) % 4)  # one past the last track
    data = params + rows + tail
    return struct.pack('<5I5H2B', 0, len(data), 0, len(params), len(data), 2, frames, step if wide else 0, 0, wide, 11, 0) + data


def write(name, frames, tracks, fps=30, buckets=11):
    """A file with one clip that has the name of the file, as the ones that run in the game do."""
    channels, heads = _channels(tracks, frames)
    block = _block(channels, frames, len(heads))
    seconds = (frames - 1) / fps
    whole, inner = '%s@%s' % (name, name), name + '-0'
    texts = [name, inner, 'pack:/%s.clip' % name, 'pack:/%s.anim' % whole]
    # Where everything is: size, alignment.
    at, end = {}, 0
    for key, size, step in (('dict', 0xB0, 16), ('clip', 0x90, 16), ('anims', 0x70, 16), ('anim', 0x70, 16), ('blocks', 8, 8), ('tracks', 12 * len(heads), 8),
                            ('tags', 0x30, 8), ('props', 0x30, 8), ('clip_node', 0x18, 8), ('anim_node', 0x18, 8), ('clip_buckets', 8 * buckets, 8), ('anim_buckets', 8 * buckets, 8),
                            ('entry', 0x10, 8), ('part', 0x18, 8), ('layer', 0x38, 8), ('block', len(block), 16), *(('text%d' % i, len(t) + 1, 1) for i, t in enumerate(texts)), ('map', 0x20, 16)):
        at[key] = end + -end % step
        end = at[key] + size
    end += -end % 16
    if end > LIMIT:
        raise ValueError('%s is too big: %d' % (name, end))
    s = bytearray(end)
    put = lambda key, off, form, *v: struct.pack_into('<' + form, s, at[key] + off, *v)
    link = lambda key, off, to: put(key, off, 'Q', BASE + at[to])

    def text(key, off, i):
        link(key, off, 'text%d' % i)
        put(key, off + 8, 'HHI', len(texts[i]), len(texts[i]) + 1, 1)

    for i, t in enumerate(texts):
        s[at['text%d' % i]:at['text%d' % i] + len(t)] = t.encode()
    s[at['block']:at['block'] + len(block)] = block
    for i, h in enumerate(heads):
        put('tracks', 12 * i, '3I', *h)
    put('map', 8, 'B', 1)
    of, key, akey = joaat(name), joaat(name), joaat(whole)

    link('dict', 0x08, 'map')
    text('dict', 0x38, 0)
    link('dict', 0x48, 'clip_buckets')
    put('dict', 0x50, 'I', buckets)
    put('dict', 0x58, 'HHI', 1, 0, 0x01000000)
    put('dict', 0x68, 'II', of, 2)
    link('dict', 0x70, 'entry')
    put('dict', 0x78, 'HH', 1, 1)
    put('dict', 0x90, 'II', 1, 0x01000000)
    link('clip_buckets', 8 * ((of << 32 | key) % buckets), 'clip_node')
    put('clip_node', 0, 'II', key, of)
    link('clip_node', 8, 'clip')

    text('anims', 0x38, 1)
    link('anims', 0x48, 'anim_buckets')
    put('anims', 0x50, 'I', buckets)
    put('anims', 0x58, 'H', 1)
    put('anims', 0x68, 'II', joaat(inner), 2)
    link('anim_buckets', 8 * (akey % buckets), 'anim_node')
    put('anim_node', 0, 'II', akey, 0)
    link('anim_node', 8, 'anim')
    link('entry', 0, 'anims')
    put('entry', 8, 'II', joaat(inner), 1)

    put('clip', 0x10, 'I', 1)
    link('clip', 0x18, 'dict')
    put('clip', 0x20, 'I', 2)
    text('clip', 0x28, 2)
    for off, part in ((0x40, 'tags'), (0x48, 'props')):
        link('clip', off, part)
        link(part, 0x10, 'clip')
        put(part, 0x20, 'Q', 1)
    put('clip', 0x58, 'II', key, of)
    link('clip', 0x68, 'part')
    put('clip', 0x70, 'HH', 1, 1)
    put('clip', 0x78, 'f', seconds)
    link('part', 0, 'layer')
    put('part', 8, 'HH', 1, 1)
    put('part', 0x10, 'f', seconds)
    link('layer', 0, 'anim')
    put('layer', 8, 'I', akey)
    put('layer', 0x28, '3f', 0, seconds, 1)

    put('anim', 0x10, 'Q', 2)
    link('anim', 0x18, 'anims')
    put('anim', 0x20, '4H', 0x150, 0, frames, (frames + 16) // 16 * 16 - 1)  # 0x10: somebody's place is in it
    put('anim', 0x28, 'f', seconds)
    link('anim', 0x30, 'text3')
    put('anim', 0x48, 'I', len(block))
    link('anim', 0x50, 'blocks')
    put('anim', 0x58, 'HH', 1, 1)
    link('anim', 0x60, 'tracks')
    put('anim', 0x68, 'HH', len(heads), len(heads))
    link('blocks', 0, 'block')
    return struct.pack('<4I', 0x38435352, 0x1F41, 4 | end, 1) + bytes(s)
