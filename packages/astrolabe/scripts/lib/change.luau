-- Carries out a transformation: the astrolabe, the light, the shell, the camera, the slow moment and the
-- sounds, all as lib/morph.luau says. It changes nothing about who the player is: main.luau does that when
-- Change.tick answers `swap`.
-- Call from vise.on_tick or on_unload only; Change.hud only draws.

local Anim = require("@/anim")
local Costume = require("@/costume")
local Device = require("@/device")
local Draw = require("@/draw")
local Film = require("@/film")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Morph = require("@/morph")
local Roster = require("@/roster")
local Settings = require("@/settings")
local Sound = require("@/sound")
local call = Game.call
local add, sub = Gait.add, Gait.sub

local Change = {}

local RAISE = "as_raise" -- the clip
local TAKE_SECONDS = 0.14 -- until both hands have hold of it, as in the clip
local CHEST = { 0, 0.18, 1.27 } -- where the astrolabe hangs, from the soles
local SLOW = 0.25 -- how fast the world goes in the slow moment
local LINES, STEPS = 3, 15 -- light lines, and pieces of each
local BRIGHT = 0.55 -- of the screen in the colour of the alien, for a moment
local STARTLED = 25 -- metres
local DUST, DUST_RADIUS = 10, 1.1 -- puffs in the ring on the ground
local FINGERS = { Costume.tag("SKEL_L_Finger11"), Costume.tag("SKEL_R_Finger11") }

local now = nil -- { s, ped, alien, from, held, slowed, frames, seconds, slowest }
local shown = {} -- alien -> it has come the long way since the game was started
local strokes, flash, colour = {}, 0, nil -- for the screen
local out_x, out_y = buffer.create(8), buffer.create(8)

-- How this alien comes now: "long", "short", or nil for at once.
function Change.kind(alien, ped)
    local set = Settings.values.morph
    if set == "Off" then return nil end
    -- Nobody is held still in the water.
    if set == "Short" or set == "Auto" and shown[alien] or Game.swimming(ped) then return "short" end
    return "long"
end

-- The ped that is changing, or nil.
function Change.running() return now and now.ped end

-- Loads what a change into an alien needs and lets go of the rest. Every frame. `at`: where the player is,
-- nil when there is none; `needed(alien)`: whether they are it or may soon be.
function Change.care(dt, at, needed)
    Device.tick(dt, at)
    for _, alien in ipairs(Roster) do
        local shell = alien.shell
        if shell then
            shell.tick(dt)
            if needed(alien) then
                shell.want(at)
                Anim.want(RAISE)
                if alien.pose then Anim.want(alien.pose) end
            elseif shell.stage() ~= "off" and not (now and now.alien == alien) then
                shell.remove()
                shell.retry()
            end
        end
    end
end

-- Whether nothing is on its way any more. What does not come is done without.
function Change.ready(alien)
    local stage = alien.shell and alien.shell.stage()
    return stage ~= "load" and stage ~= "ask"
end

local function frame_of(ped)
    local at = Game.coords(ped)
    if at == nil then return nil end
    local h = call("ENTITY::GET_ENTITY_HEADING", "h->f32", ped) or 0 -- radians
    return { at = { at[1], at[2], at[3] - 1 }, x = { math.cos(h), math.sin(h), 0 }, y = { -math.sin(h), math.cos(h), 0 }, z = { 0, 0, 1 } }
end

local function out(f, p) return add(add(add(f.at, f.x, p[1]), f.y, p[2]), f.z, p[3]) end

local function hold(n)
    n.held = true
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", n.ped, true)
end

-- `alien`: whose shell and colour it is; `from`: the alien the player is before, if any.
function Change.start(ped, kind, alien, from)
    now = { s = Morph.new(kind), ped = ped, alien = alien, from = from, held = false, slowed = false, frames = 0, seconds = 0, slowest = 0 }
    if kind == "long" then
        shown[alien] = true
        hold(now)
        Anim.play(ped, RAISE, 0.10)
    end
    local at = Game.coords(ped)
    if at then Sound.play(({ long = "rise", short = "wind", back = "back" })[kind], at) end
end

-- Puts everything back, at whatever moment.
function Change.stop()
    if now == nil then return end
    local n = now
    now, strokes, flash = nil, {}, 0
    if n.slowed then call("MISC::SET_TIME_SCALE", "f32->", 1) end
    if n.held then call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", n.ped, false) end
    if n.s.kind == "long" then
        Anim.stop(n.ped, RAISE)
        if n.alien.pose then Anim.stop(n.ped, n.alien.pose) end
    end
    if n.alien.shell and n.alien.shell.stage() == "ready" then n.alien.shell.show(false) end
    if n.frames > 0 then
        Game.log(string.format("%s, %s: %d pictures in %.2f s, the slowest took %.0f ms%s", n.alien.name, n.s.kind, n.frames, n.seconds, n.slowest * 1000,
            n.s.t < n.s.plan.done and ", broken off" or ""))
    end
end

-- Where the astrolabe is held: between the fingers of both hands.
local function hands(n, f)
    local p = {}
    for i, bone in ipairs(FINGERS) do
        local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", n.ped, bone, 0, 0, 0)
        p[i] = x and { x, y, z }
        if p[i] == nil or Gait.len(sub(p[i], f.at)) > 4 then return out(f, { 0, 0.1, 2.05 }) end
    end
    local middle = add(p[1], sub(p[2], p[1]), 0.5)
    -- Another alien is as much taller than the human who moves it.
    middle = add(f.at, sub(middle, f.at), n.from and n.from.size or 1)
    local chest = out(f, CHEST)
    return add(chest, sub(middle, chest), math.min(1, n.s.t / TAKE_SECONDS))
end

local function on_screen(p)
    if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", p[1], p[2], p[3], out_x, out_y) ~= true then return nil end
    local x, y = buffer.readf32(out_x, 0), buffer.readf32(out_y, 0)
    return x == x and y == y and x or nil, y
end

-- The light lines as strokes on the screen. They have no depth, so what is behind the body is faint.
local function draw_lines(look, f, stone, eye, high)
    strokes = {}
    local from, to = Morph.lit(look.lines)
    if from == nil or look.fade <= 0 then return end
    local d = sub(stone, f.at)
    local own = { Gait.dot(d, f.x), Gait.dot(d, f.y), Gait.dot(d, f.z) }
    local _, fov = Film.eye()
    for k = 1, LINES do
        local px, py
        for i = 0, STEPS do
            local q = i / STEPS
            local local_ = Morph.thread(k, LINES, from + (to - from) * q, own, high)
            local p = out(f, local_)
            local x, y = on_screen(p)
            if x and px then
                local away = sub(eye, p)
                local behind = Gait.dot(sub(p, add(f.at, f.z, local_[3])), away) < 0
                local thick = 0.022 / (math.max(0.5, Gait.len(away)) * 2 * math.tan(math.rad(fov) / 2)) -- in screen heights
                table.insert(strokes, { px, py, x, y, thick, look.fade * q * (behind and 0.25 or 1) })
            end
            px, py = x, y
        end
    end
end

local function burst(n, f)
    Sound.play("burst", out(f, { 0, 0, 1 }))
    if Game.airborne(n.ped) or Game.swimming(n.ped) then return end
    for i = 1, DUST do
        local a = i * 2 * math.pi / DUST
        Fx.puff("debris_dust", out(f, { math.sin(a) * DUST_RADIUS, math.cos(a) * DUST_RADIUS, 0.05 }), 1.0)
    end
    if n.s.kind ~= "back" then Fx.startle(f.at, STARTLED) end
end

-- Every frame of a change; `real`: how long the last picture really took. Returns what happens in this
-- frame: { swap, enter = true }, and `long` in a long one.
function Change.tick(ped, dt, real)
    local n = now
    local s = n.s
    local passed = Morph.step(s, dt)
    passed.long = s.plan.film
    n.frames, n.seconds, n.slowest = n.frames + 1, n.seconds + real, math.max(n.slowest, real)
    local f = frame_of(ped)
    if f == nil or passed.done then
        Change.stop()
        return passed
    end
    local long = s.plan.film
    local look = Morph.look(s)
    Game.owner = ped -- the camera looks past them for walls
    if long then hold(n) end -- every frame: whoever they become may have let go
    if look.slow ~= n.slowed then
        n.slowed = look.slow
        call("MISC::SET_TIME_SCALE", "f32->", look.slow and SLOW or 1)
    end
    local tall = math.max(1, n.alien.size or 1) -- the human in the shell is no smaller
    local eye = long and Film.update(s, f, tall, n.alien.camera, n.alien.close) or Film.seen_from() or Film.eye() or out(f, { 0, -4, 2 })
    if n.alien.shell then n.alien.shell.draw(s, f, eye, dt) end

    local before = s.t < s.plan.swap
    local stone = out(f, CHEST)
    if long and before then
        stone = hands(n, f)
        Device.hold(stone, eye, s.t, dt)
    else
        Device.hang((s.kind == "back" and not before or s.kind ~= "back" and before and n.from == nil) and ped or nil, dt)
    end

    colour = Draw.colour(n.alien.colours[n.alien.tint])
    local rgb = { colour[1] * 255, colour[2] * 255, colour[3] * 255 }
    Fx.light(long and before and look.lines < 1 and stone or out(f, { 0, 0.3, 1.2 }), rgb, 9, 70 * look.glow + 160 * look.flash)
    flash = look.flash
    draw_lines(look, f, stone, eye, 2 * tall)

    if passed.burst then burst(n, f) end
    if passed.enter and long and n.alien.pose then Anim.play(ped, n.alien.pose, 0.12) end
    return passed
end

-- Every frame without a change: the human wears the astrolabe. `ped` nil: it is not to be seen.
Change.rest = Device.hang

function Change.hud()
    if colour == nil then return end
    local w, h = vise.ui.viewport_size()
    for pass = 1, 2 do -- a wide faint line in the colour of the alien, a thin bright one in it
        for _, t in ipairs(strokes) do
            local c, white = colour, pass == 2 and 0.7 or 0
            vise.ui.draw_line(t[1] * w, t[2] * h, t[3] * w, t[4] * h, c[1] + (1 - c[1]) * white, c[2] + (1 - c[2]) * white, c[3] + (1 - c[3]) * white,
                t[6] * (pass == 1 and 0.45 or 0.95), math.max(1, t[5] * h * (pass == 1 and 3 or 0.9)))
        end
    end
    if flash > 0 then vise.ui.draw_rect(0, 0, w, h, colour[1], colour[2], colour[3], BRIGHT * flash, 0) end
end

function Change.unload()
    Change.stop()
    Film.stop()
    for _, alien in ipairs(Roster) do
        if alien.shell then alien.shell.unload() end
    end
    Device.unload()
end

return Change
