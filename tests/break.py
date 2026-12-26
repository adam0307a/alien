"""Breaks the code on purpose, one way at a time, and sees whether the tests notice: python tests/break.py

Works in copies in a temporary folder; the project itself is never changed.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = 'packages/astrolabe/scripts/'
FILES = ('wheel.lua', 'forms.lua')
# File, what is there, what is put in its place.
WAYS = [
    ('main.luau', 'local HOLD_SECONDS = 0.6', 'local HOLD_SECONDS = 1.6'),
    ('main.luau', 'local HOLD_SECONDS = 0.6', 'local HOLD_SECONDS = 0.2'),
    ('main.luau', 'local LINGER_SECONDS = 0.3', 'local LINGER_SECONDS = 0'),
    ('main.luau', '    Game.free(ped)\n', ''),
    ('main.luau', '    ask(alien, "stop", ped, why)\n', ''),
    ('main.luau', '    ask(coming, "stop", nil, why)\n', ''),
    ('main.luau', '    leave("becomes " .. alien.name)\n', ''),
    ('main.luau', '    Game.empty_hands(ped)\n', ''),
    ('main.luau', 'local ok, a, b = pcall(alien[name], ...)', 'local ok, a, b = true, alien[name](...)'),
    ('main.luau', '    if not told[mistake] then Game.log(mistake) end', '    Game.log(mistake)'),
    ('main.luau', 'if Game.riding(ped) or Game.boarding(ped) then', 'if Game.riding(ped) then'),
    ('main.luau', '    if Game.dead(ped) then return "Not now" end\n', ''),
    ('main.luau', 'if Game.carried(ped) or worn == nil and Game.hidden(ped) then', 'if Game.carried(ped) then'),
    ('main.luau', 'if Game.carried(ped) or worn == nil and Game.hidden(ped) then', 'if worn == nil and Game.hidden(ped) then'),
    ('main.luau', 'if Game.carried(ped) or worn == nil and Game.hidden(ped) then', 'if Game.carried(ped) or Game.hidden(ped) then'),
    ('main.luau', 'return not alien.swims and "Not in the water" or nil end', 'return "Not in the water" end'),
    ('main.luau', '    if Game.airborne(ped) then return "Not in the air" end\n', ''),
    ('main.luau', '    if worn ~= nil and ped ~= owner then leave("the player changed") end\n', ''),
    ('main.luau', '    if worn ~= nil and Game.dead(ped) then leave("dead") end\n', ''),
    ('main.luau', '        call_off("no player")\n', ''),
    ('main.luau', '        call_off("restore_all")\n', ''),
    ('main.luau', '    leave("unload")\n', ''),
    ('main.luau', '    for _, alien in ipairs(Roster) do ask(alien, "unload") end\n', ''),
    ('main.luau', '    Game.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, human)\n', ''),
    ('main.luau', 'if not Settings.open then ask(worn, "powers"', 'if true then ask(worn, "powers"'),
    ('main.luau', 'if Keys.pressed.settings and (Settings.open or Wheel.open or worn ~= nil) then', 'if Keys.pressed.settings then'),
    ('main.luau', 'if Keys.pressed.settings and (Settings.open or Wheel.open or worn ~= nil) then', 'if Keys.pressed.settings and (Settings.open or Wheel.open) then'),
    ('main.luau', "        if wanted ~= worn and wanted ~= coming then ask(wanted, \"stop\", nil, \"not chosen\") end\n", ''),
    ('main.luau', "        if wanted ~= worn and wanted ~= coming then", "        if wanted ~= worn then"),
    ('main.luau', 'if chosen ~= nil and chosen ~= worn then', 'if chosen ~= nil then'),
    ('lib/game.luau', '    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, false)\n    call("ENTITY::SET_ENTITY_INVINCIBLE"', '    call("ENTITY::SET_ENTITY_INVINCIBLE"'),
    ('lib/wheel.luau', 'Wheel.at = (Wheel.at - 2) % #Roster + 1', 'Wheel.at = math.max(1, Wheel.at - 1)'),
    ('lib/wheel.luau', '    Settings.hold_arrows()\n', ''),
    ('lib/wheel.luau', 'function Wheel.playable(alien) return alien.start ~= nil end', 'function Wheel.playable() return true end'),
    ('lib/settings.luau', 'Keys.arrow() and WALK_CONTROLS or {}', 'WALK_CONTROLS'),
    ('lib/settings.luau', 'Keys.arrow() and WALK_CONTROLS or {}', '{}'),
    ('lib/settings.luau', 'if r.id and fits(r, saved[r.id]) then', 'if r.id then'),
    ('lib/settings.luau', '    if not on then Keys.waiting = nil end\n', ''),
    ('lib/settings.luau', '        if way < 0 then return end\n', ''),
    ('lib/settings.luau', 'local function save() pcall(vise.storage.set, STORE, Settings.values) end', 'local function save() end'),
    ('lib/costume.luau', 'function Costume.new(label, note_name, folder, spec, size)\n', 'function Costume.new(label, note_name, folder, spec, size)\n    size = 1\n'),
]


def attempt(way):
    name, old, new = way
    with tempfile.TemporaryDirectory() as tmp:
        for folder in ('packages', 'tests', 'model'):
            shutil.copytree(os.path.join(ROOT, folder), os.path.join(tmp, folder), ignore=shutil.ignore_patterns('__pycache__'))
        path = os.path.join(tmp, SCRIPTS, name)
        with open(path, encoding='utf-8', newline='') as f:
            text = f.read()
        if text.count(old) != 1:
            return way, 'NOT THERE (%d times)' % text.count(old)
        with open(path, 'w', encoding='utf-8', newline='') as f:
            f.write(text.replace(old, new))
        for tests in FILES if 'wheel' in name or 'settings' in name else FILES[::-1]:
            r = subprocess.run(['nvim', '-l', 'tests/' + tests], cwd=tmp, env=dict(os.environ, FIRST='1', PART='1/1'),
                               capture_output=True, text=True, encoding='utf-8', timeout=300)
            if r.returncode:
                lines = [line for line in (r.stdout + r.stderr).splitlines() if line.startswith('FAIL')]
                return way, 'caught: ' + (lines[0][6:] if lines else 'the mod does not even start')
    return way, 'NOT NOTICED'


if __name__ == '__main__':
    start, missed = time.time(), 0
    with ThreadPoolExecutor(8) as pool:
        for (name, old, new), result in pool.map(attempt, WAYS):
            missed += not result.startswith('caught')
            if not result.startswith('caught') or '-v' in sys.argv:
                print('%-18s %s\n    %s  ->  %s' % (name, result, old.strip()[:110], new.strip()[:90] or '(nothing)'))
    print('%d ways, %d not noticed, %.1f s' % (len(WAYS), missed, time.time() - start))
    sys.exit(bool(missed))
