"""Breaks the code on purpose, one way at a time, and sees whether the tests notice: python tests/break.py [files]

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
# Which tests are tried first for a file; then the others.
FIRST = {'wheel.luau': ('wheel.lua',), 'settings.luau': ('wheel.lua', 'change.lua'), 'morph.luau': ('morph.lua', 'change.lua'), 'main.luau': ('forms.lua', 'change.lua', 'wheel.lua'),
         'game.luau': ('forms.lua',), 'costume.luau': ('forms.lua',)}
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
    ('main.luau', 'if worn ~= nil and ped ~= owner or Change.running() and ped ~= Change.running() then', 'if worn ~= nil and ped ~= owner then'),
    ('main.luau', 'if worn ~= nil and ped ~= owner or Change.running() and ped ~= Change.running() then', 'if Change.running() and ped ~= Change.running() then'),
    ('main.luau', 'if (worn ~= nil or Change.running()) and Game.dead(ped) then', 'if worn ~= nil and Game.dead(ped) then'),
    ('main.luau', 'if (worn ~= nil or Change.running()) and Game.dead(ped) then', 'if Change.running() and Game.dead(ped) then'),
    ('main.luau', '        drop("no player")\n', ''),
    ('main.luau', '        Change.care(dt, nil, function() return false end)\n', ''),
    ('main.luau', '        drop("restore_all")\n', ''),
    ('main.luau', '    drop("unload")\n', ''),
    ('main.luau', '    Change.unload()\n', ''),
    ('main.luau', 'if Settings.values.morph == "Off" or Game.riding(ped) then return leave(why) end', 'if Settings.values.morph == "Off" then return leave(why) end'),
    ('main.luau', 'if ready and Change.ready(coming) then', 'if ready then'),
    ('main.luau', 'if going then drop(going) else Change.stop() end', 'Change.stop()'),
    ('main.luau', '            say("Get out of the vehicle first")\n', ''),
    ('main.luau', '    if passed.enter and worn ~= nil then ask(worn, "enter", ped) end\n', ''),
    ('main.luau', 'if Change.running() then held = nil else wheel_key(ped, dt) end', 'wheel_key(ped, dt)'),
    ('main.luau', 'Change.rest(worn == nil and not Game.hidden(ped) and ped or nil, dt)', 'Change.rest(worn == nil and ped or nil, dt)'),
    ('main.luau', 'Change.rest(worn == nil and not Game.hidden(ped) and ped or nil, dt)', 'Change.rest(ped, dt)'),
    ('main.luau', 'then text, seen = coming.name .. " is coming...", 1 end', 'then end'),
    ('main.luau', 'if not Wheel.open then Settings.walk_arrows() end', ''),
    ('main.luau', "        local name = worn.name\n        drop(why)\n", "        local name = worn.name\n        leave(why)\n"),
    ('main.luau', '    for _, alien in ipairs(Roster) do ask(alien, "unload") end\n', ''),
    ('main.luau', '    Game.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, human)\n', ''),
    ('main.luau', 'if Settings.open or Change.running() then return end', 'if Change.running() then return end'),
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
    ('lib/settings.luau', 'if value ~= 0 then Game.call("PAD::SET_CONTROL_VALUE_NEXT_FRAME", "i32,u32,f32->b", 0, WALK_CONTROLS[i], value) end', ''),
    ('lib/keys.luau', 'down("down") - down("up")', 'down("up") - down("down")'),
    ('lib/morph.luau', 'swap = 1.12', 'swap = 1.0'),
    ('lib/morph.luau', 'slow = { 1.05, 1.35 }', 'slow = { 1.05, 1.95 }'),
    ('lib/morph.luau', 'if at and before < at and s.t >= at then', 'if at and s.t >= at then'),
    ('lib/morph.luau', 'if at and before < at and s.t >= at then', 'if at and before < at and s.t >= at and s.t < at + 0.1 then'),
    ('lib/morph.luau', '+ (row % 2) / 2)', ')'),
    ('lib/morph.luau', 'local out = { math.sin(a) * math.cos(tilt)', 'local out = { -math.sin(a) * math.cos(tilt)'),
    ('lib/morph.luau', '        if e <= 0 then return nil end\n', ''),
    ('lib/morph.luau', '* (i - 1) / math.max(1, n - 1)', '* (n - i) / math.max(1, n - 1)'),
    ('lib/morph.luau', '        s.gone[i] = true\n', ''),
    ('lib/morph.luau', ' and math.abs(dot(q.y, norm(sub(eye, q.at)))) < EDGE then', ' then'),
    ('lib/morph.luau', 'if s.gone[i] or t >= p.burst[2] then', 'if s.gone[i] then'),
    ('lib/morph.luau', '    if a0 * s.side < -math.pi / 2 then a0 = a0 + 2 * math.pi * s.side end\n', ''),
    ('lib/morph.luau', ' * (1 - smooth(share(t, { 1.58, s.plan.done })))', ''),
    ('lib/morph.luau', 'return 2 * t + 13 * t * t', 'return 2 * t'),
    ('lib/morph.luau', 'local head = progress * 1.45', 'local head = progress'),
    ('lib/change.luau', '    if n.slowed then call("MISC::SET_TIME_SCALE", "f32->", 1) end\n', ''),
    ('lib/change.luau', '    Film.stop()\n', ''),
    ('lib/change.luau', '    if n.held then call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", n.ped, false) end\n', ''),
    ('lib/change.luau', '        Anim.stop(n.ped, RAISE)\n', ''),
    ('lib/change.luau', '        if n.alien.pose then Anim.stop(n.ped, n.alien.pose) end\n', ''),
    ('lib/change.luau', 'then n.alien.shell.show(false) end', 'then end'),
    ('lib/change.luau', '    if long then hold(n) end', '    if false then hold(n) end'),
    ('lib/change.luau', 'if set == "Short" or set == "Auto" and shown[alien] or Game.swimming(ped) then', 'if set == "Short" or set == "Auto" and shown[alien] then'),
    ('lib/change.luau', 'if set == "Short" or set == "Auto" and shown[alien] or Game.swimming(ped) then', 'if set == "Short" or Game.swimming(ped) then'),
    ('lib/change.luau', '                shell.remove()\n', ''),
    ('lib/change.luau', ' and not (now and now.alien == alien) then', ' then'),
    ('lib/change.luau', "    return stage ~= \"load\" and stage ~= \"ask\"", "    return true"),
    ('lib/change.luau', '    if Game.airborne(n.ped) or Game.swimming(n.ped) then return end\n', ''),
    ('lib/change.luau', "    if n.s.kind ~= \"back\" then Fx.startle(f.at, STARTLED) end", "    Fx.startle(f.at, STARTLED)"),
    ('lib/change.luau', "(s.kind == \"back\" and not before or s.kind ~= \"back\" and before and n.from == nil) and ped or nil", "ped"),
    ('lib/change.luau', '        if alien.shell then alien.shell.unload() end\n', ''),
    ('lib/change.luau', '    Device.unload()\n', ''),
    ('lib/change.luau', '    if flash > 0 then vise.ui.draw_rect', '    if false then vise.ui.draw_rect'),
    ('lib/change.luau', '    draw_lines(look, f, stone, eye, 2 * tall)\n', ''),
    ('lib/change.luau', 'at[3] - 1 }, x = {', 'at[3] }, x = {'),
    ('lib/change.luau', '    if f == nil or passed.done then', '    if f == nil then'),
    ('lib/film.luau', '    if hit then at =', '    if false then at ='),
    ('lib/film.luau', '    call("CAMERA::DESTROY_CAM", "i32,b->", camera, false)\n', ''),
    ('lib/film.luau', '    call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, true, EASE, true, false, 0)\n', ''),
    ('lib/film.luau', '        if made == nil or made == 0 then', '        if made == nil then'),
    ('lib/device.luau', '    if bearer ~= ped then fasten(ped) end\n', '    if bearer == nil then fasten(ped) end\n'),
    ('lib/device.luau', '    if slips then follow(ped) end\n', ''),
    ('lib/device.luau', '    show(1, FIRST - 1, false)\n', ''),
    ('lib/device.luau', '    show(FIRST, #PIECES, false)\n', ''),
    ('lib/device.luau', 'if index == nil or index < 0 then', 'if index == nil then'),
    ('lib/shell.luau', 'local COUNT = 24', 'local COUNT = 12'),
    ('lib/shell.luau', '                Set.show_piece(piece, q ~= nil)\n', '                Set.show_piece(piece, true)\n'),
    ('lib/anim.luau', 'loop = false,', 'loop = false, hold_last_frame = true,'),
    ('lib/sound.luau', 'tick = 3, rise = 1', 'tick = 4, rise = 1'),
    ('lib/sound.luau', '        if queue[i].t > QUEUE_SECONDS then table.remove(queue, i) end\n', ''),
    ('lib/aliens/korzan.luau', 'local HEARTH = { 0, 0.004, -0.225 }', 'local HEARTH = { 0, 0.004, 0.225 }'),
    ('lib/aliens/korzan.luau', 'fire("flame_a", turn, lift)', 'fire("flame_a", age * (2.6 + 5 * flare), lift)'),
    ('lib/aliens/korzan.luau', 'enter = function() flares = true end', 'enter = function() end'),
    ('lib/aliens/korzan.luau', 'flares = flares and flare < 1', 'flares = flares'),
    ('lib/aliens/korzan.luau', 'if Body.seen() then burn(ped, dt) end', ''),
    ('lib/aliens/korzan.luau', 'local SIZE = 1.15', 'local SIZE = 1.0'),
]
TESTS = ('change.lua', 'forms.lua', 'wheel.lua', 'morph.lua')


def attempt(way):
    name, old, new = way
    with tempfile.TemporaryDirectory() as tmp:
        for folder in ('packages', 'tests', 'model', 'stream'):
            shutil.copytree(os.path.join(ROOT, folder), os.path.join(tmp, folder), ignore=shutil.ignore_patterns('__pycache__'))
        path = os.path.join(tmp, SCRIPTS, name)
        with open(path, encoding='utf-8', newline='') as f:
            text = f.read()
        if text.count(old) != 1:
            return way, 'NOT THERE (%d times)' % text.count(old)
        with open(path, 'w', encoding='utf-8', newline='') as f:
            f.write(text.replace(old, new))
        first = FIRST.get(os.path.basename(name), ('change.lua',))
        for tests in first + tuple(t for t in TESTS if t not in first):
            r = subprocess.run(['nvim', '-l', 'tests/' + tests], cwd=tmp, env=dict(os.environ, FIRST='1', PART='1/1'),
                               capture_output=True, text=True, encoding='utf-8', timeout=300)
            if r.returncode:
                lines = [line for line in (r.stdout + r.stderr).splitlines() if line.startswith('FAIL')]
                return way, 'caught: ' + (lines[0][6:] if lines else 'the mod does not even start')
    return way, 'NOT NOTICED'


if __name__ == '__main__':
    start, missed = time.time(), 0
    # python tests/break.py change film: only these files.
    ways = [w for w in WAYS if not [a for a in sys.argv[1:] if a != '-v'] or os.path.basename(w[0])[:-5] in sys.argv]
    with ThreadPoolExecutor(8) as pool:
        for (name, old, new), result in pool.map(attempt, ways):
            missed += not result.startswith('caught')
            if not result.startswith('caught') or '-v' in sys.argv:
                print('%-18s %s\n    %s  ->  %s' % (name, result, old.strip()[:110], new.strip()[:90] or '(nothing)'))
    print('%d ways, %d not noticed, %.1f s' % (len(ways), missed, time.time() - start))
    sys.exit(bool(missed))
