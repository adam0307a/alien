"""Runs every test file, each in parts side by side: python tests/all.py [names]"""
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
HELPERS = ('harness.lua', 'fake.lua', 'screen.lua', 'pose.lua', 'clips.lua')
PARTS = 5
CALM = getattr(subprocess, 'BELOW_NORMAL_PRIORITY_CLASS', 0)  # whoever plays meanwhile does not notice


def run(job):
    name, part = job
    r = subprocess.run(['nvim', '-l', 'tests/' + name], cwd=os.path.dirname(HERE), env=dict(os.environ, PART='%d/%d' % (part, PARTS)),
                       capture_output=True, text=True, encoding='utf-8', timeout=300, creationflags=CALM)
    return name, r.returncode, (r.stdout + r.stderr).strip().splitlines()


if __name__ == '__main__':
    start = time.time()
    names = [n + '.lua' for n in sys.argv[1:]] or sorted(f for f in os.listdir(HERE) if f.endswith('.lua') and f not in HELPERS)
    bad, good = 0, {}
    with ThreadPoolExecutor(int(os.environ.get('THREADS', 8))) as pool:
        for name, code, lines in pool.map(run, [(n, p) for n in names for p in range(1, PARTS + 1)]):
            total = re.search(r'(\d+) tests, (\d+) failed$', lines[-1] if lines else '')
            passed = int(total[1]) - int(total[2]) if total else 0
            good[name] = good.get(name, 0) + passed
            if code or not lines or not lines[-1].endswith(' 0 failed'):
                bad += 1
                print(name + '\n' + '\n'.join(line for line in lines if not line.startswith('ok ')))
    for name in names:
        print('%-14s %3d passed' % (name, good[name]))
    print('%s, %.1f s' % ('ALL PASSED' if not bad else 'FAILED', time.time() - start))
    sys.exit(bool(bad))
