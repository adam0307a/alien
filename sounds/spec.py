"""Makes the mod's sounds: python sounds/spec.py [names]. Needs the earshot command and ffmpeg.

Every sound is put together from earshot's designs (new takes of public-domain recordings, free to use).
"""
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'packages', 'astrolabe', 'assets', 'sounds')


def air(dur, low, gain, **more):
    return dict(source='noise', color='white', dur=dur, highpass=low, gain=gain, **more)


# name: (how many takes, layers, how loud). scripts/lib/sound.luau knows the names and the takes.
SOUNDS = {
    # A brass ring goes on by one notch.
    'tick': (3, [dict(sound='lock/latch', pitch=5, cut=[0, 0.14], decay=0.07), dict(sound='tick/metal', pitch=-4, gain=-7, decay=0.12)], -26),
    # The rings turn faster and faster while it is raised and the light runs round the body: 1.12 s to the swap.
    'rise': (1, [dict(sound='bicycle/freewheel', pitch=-3, cut=[0.2, 1.3], fade_in=0.05, fade_out=0.15, gain=-7), dict(sound='cymbal/reverse', pitch=-5, cut=[0.35, 1.5], fade_in=0.25, gain=-3),
                 dict(sound='swell/gong', pitch=2, cut=[1.0, 2.15], fade_in=0.2, fade_out=0.05, gain=-4), air(1.1, 2500, -20, swell=0.95, decay=0.1)], -17),
    # The same in 0.4 s.
    'wind': (1, [dict(sound='bicycle/freewheel', pitch=2, cut=[0.2, 0.65], fade_in=0.03, fade_out=0.08, gain=-8), dict(sound='cymbal/reverse', pitch=-2, cut=[1.08, 1.5], fade_in=0.12, fade_out=0.05, gain=-3),
                 dict(sound='whoosh/airy', pitch=-3, cut=[0, 0.4], fade_out=0.1, gain=-5)], -19),
    # The shell bursts: glass, a low blow, and what falls to the ground.
    'burst': (2, [dict(sound='glass/break', pitch=-7), dict(sound='boom/heavy', cut=[0, 1.2], decay=0.6, gain=-1), dict(sound='whoosh/heavy', pitch=-2, gain=-4), dict(sound='bulb/burst', pitch=-4, at=0.05, gain=-9)], -15),
    # The plates close round the alien, and the astrolabe locks.
    'back': (1, [dict(sound='cymbal/reverse', pitch=-9, cut=[1.1, 1.5], fade_in=0.15, fade_out=0.05, gain=-2), dict(sound='whoosh/low', pitch=3, cut=[0.3, 1.1], fade_in=0.35, fade_out=0.3, gain=-8),
                 dict(sound='pot_lid/set', pitch=-5, at=0.34, decay=0.35, gain=-7), dict(sound='lock/latch', pitch=1, at=0.62, gain=-5)], -18),
}


def make(job):
    name, seed, folder = job
    takes, layers, loud = SOUNDS[name]
    file = name + ('_%d' % (seed + 1) if takes > 1 else '')
    recipe = os.path.join(folder, file + '.json')
    with open(recipe, 'w') as f:
        json.dump(dict(name=file, says='astrolabe ' + name, layers=[dict(l) if 'source' in l else dict(l, seed=seed) for l in layers]), f)
    raw = os.path.join(folder, file + '.wav')
    r = subprocess.run(['earshot', 'make', '--recipe', recipe, '-o', raw, '--lufs', str(loud)], capture_output=True, text=True)
    line = (r.stdout + r.stderr).strip().splitlines()
    if not os.path.exists(raw):
        return file + ': FAILED ' + ' '.join(line)
    # The game's sound code plays these at a place in the world: one channel, 16 bits.
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw, '-ac', '1', '-ar', '44100', '-c:a', 'pcm_s16le', '-bitexact', os.path.join(OUT, file + '.wav')], check=True)
    return line[0]


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor(4) as pool:
        jobs = [(name, seed, folder) for name in sys.argv[1:] or SOUNDS for seed in range(SOUNDS[name][0])]
        lines = list(pool.map(make, jobs))
    print('\n'.join(lines))
    sys.exit(any('FAILED' in line for line in lines))
