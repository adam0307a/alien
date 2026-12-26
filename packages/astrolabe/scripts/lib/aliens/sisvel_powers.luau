-- What SISVEL can do: float where he likes, go through walls, be seen by nobody, scream so that everybody runs, and go
-- into somebody and walk about in them. He has no weight and nothing touches him.
-- Call from vise.on_tick or on_unload only.

local Aim = require("@/aim")
local Around = require("@/around")
local Draw = require("@/draw")
local Drift = require("@/drift")
local Film = require("@/film")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Keys = require("@/keys")
local Mover = require("@/mover")
local People = require("@/people")
local Powers = require("@/powers")
local Props = require("@/props")
local Ride = require("@/ride")
local Settings = require("@/settings")
local Sound = require("@/sound")
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local Haunt = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local CORAL, EDGE = { 255, 122, 102 }, { 150, 170, 255 }
local MOUTH = 2.0 -- metres over the ground his scream comes from
local HEARD, HIT = 14, 5 -- metres: so near they run; so near it throws them back
local SCREAM, CALL = 0.95, 0.12 -- seconds he screams; seconds until it is out
local FLEES_AGAIN = 2.6 -- seconds: whoever fell down is told once more to run
local WAVES, WAVE_EVERY, WAVE_SPEED, WAVE_FAR = 3, 0.14, 18, 9.2 -- so far that the third never needs the pieces of the first
local ARCS, RIPPLE = 8, 0.36 -- pieces of a ring; seconds a ring on a wall is seen
local FADE = 0.35 -- seconds he needs to go out of sight
local BLIND_AGAIN = 1 -- seconds after which everybody is told once more that he is not to be seen
local TAKES, TAKES_WIDE, FLIGHT = 14, 3.2, 0.42 -- metres to somebody he goes into, and beside the way he looks; seconds he flies there
local RISES = { long = 0.68, short = 0.42 } -- seconds he needs to come up out of the ground
local LIT = { { 0.34, 0.50, 0.66 }, { 0.75, 0.95, 1.15 } } -- shares of that after which his slits light up, one after the other; and when nobody waits for it
local WAITS = 0.45 -- seconds until he comes up by himself when no shell opens for him
local ELSEWHERE = 4 -- metres: the game has put the player somewhere else
local BESIDE = 0.9 -- metres behind somebody he comes out of them
local CAMERA, IN_THEM = { far = 4.7, up = 0.60 }, { far = 3.3, up = 0.30 }
local NEAR = 0.35 -- metres the picture is taken from behind him at least: right behind a wall there is no more room

local P = Powers.new({
    { id = "power1", name = "Scream", wait = 2.4, cost = 0.16 },
    { id = "power3", name = "Unseen", wait = 0.8, drain = 0.045 },
    { id = "ultimate", name = "Take over", wait = 22, cost = 0.40 },
    { id = "sprint", name = "Through walls", wait = 0, drain = 0.05 },
    { id = "jump", name = "Up", wait = 0 },
    { id = "dive", name = "Down", wait = 0 },
})
-- While he is in somebody.
local Inside = Powers.new({ { id = "power1", name = "Strike", wait = 0.6 }, { id = "sprint", name = "Run", wait = 0 }, { id = "ultimate", name = "Out of them", wait = 0 } })

Sound.takes("sisvel", { enter = 2, one = 1, two = 1, three = 1, glide = 4, pass = 2, out = 2, bump = 2, hide = 2, show = 2, scream = 3, seize = 2, leave = 2 })

local Stock = Props.new("SISVEL's rings", "sisvel rings, build 1", "sisvel", {
    { name = "a", models = { "sv_wave_a" }, count = 20 }, { name = "b", models = { "sv_wave_b" }, count = 8 }, { name = "c", models = { "sv_wave_c" }, count = 16 },
})
-- What is seen when he comes out of the ground: it has to be there before him.
local Mists = Props.new("SISVEL's mist", "sisvel mist, build 1", "sisvel", { { name = "mist", models = { "sv_mist_a", "sv_mist_b" }, count = 10 } })

local World = { ray = Game.ray, water = Game.water_level }

local age = 0
local drift = nil -- how he floats: lib/drift.luau; nil while the game moves him
local scream = nil -- { t, out, look }
local unseen = nil -- { t, off }: he goes out of sight, and comes back once `off` is set
local blind, blind_in = false, 0 -- whether everybody was told that he is not there; seconds until they are told again
local flight = nil -- { t, from, e }: on his way into somebody
local ride = nil -- he is in them: lib/ride.luau
local rise = nil -- { t, long, lit }: he comes out of the ground; t below 0: he waits for the shell to open
local burst = 0 -- 1 to 0: his veils fly open
local waves, ripples, mists, lamps, scared = {}, {}, {}, {}, {}
local proof_in = 0
local told = {}

local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function ahead(yaw) return { -math.sin(yaw), math.cos(yaw), 0 } end
local function lamp(at, colour, range, power, life) table.insert(lamps, { at = at, colour = colour, range = range, power = power, t = 0, life = life }) end
local function smooth(k) return k * k * (3 - 2 * k) end

-- Where the keys ask to go, level; nil when none is held.
local function wish(keys)
    local right, on = keys.way()
    if right == 0 and on == 0 then return nil end
    local _, dir = Aim.look()
    if dir == nil then return nil end
    local f = level(dir)
    return norm({ f[1] * on + f[2] * right, f[2] * on - f[1] * right, 0 })
end

-- Puts the player where he is, turned like him: the shell of the next change stands the same way.
local function carry(ped, dt) Mover.hold(ped, drift.feet, add({ 0, 0, 0 }, ahead(drift.yaw), 2), dt) end

-- Rings -----------------------------------------------------------------------------------------

-- Puts the pieces of a ring round `at`, `r` metres wide; `z`: the way it looks.
local function ring(w, group, at, r, x, y, z)
    if w.group ~= group then
        for i = 1, w.n do
            Stock.give(w.pieces[i])
            w.pieces[i] = Stock.take(group)
        end
        w.group = group
    end
    for i = 1, w.n do
        local a = w.first + i * 2 * math.pi / w.n
        local out = add(add({ 0, 0, 0 }, x, math.sin(a)), y, math.cos(a))
        Stock.put(w.pieces[i], add(at, out, r), cross(out, z), out, z)
    end
end

local function no_ring(w) for i = 1, w.n do Stock.give(w.pieces[i]) end end

local function tick_rings(dt)
    -- The widest first: the next one takes the pieces that it gives back.
    local on = {}
    for _, w in ipairs(waves) do
        w.t = w.t + dt
        local r = 0.5 + WAVE_SPEED * w.t
        if r > WAVE_FAR then
            no_ring(w)
        else
            if w.t > 0 then ring(w, r < 1.9 and "a" or r < 4.4 and "b" or "c", w.at, r, { 1, 0, 0 }, { 0, 1, 0 }, UP) end
            table.insert(on, w)
        end
    end
    waves = on
    for i = #ripples, 1, -1 do
        local w = ripples[i]
        w.t = w.t + dt
        if w.t > RIPPLE then
            no_ring(w)
            table.remove(ripples, i)
        else
            ring(w, "a", w.at, 0.35 + 1.15 * (w.t / RIPPLE) ^ 0.6, w.x, w.y, w.z)
        end
    end
end

-- A ring that spreads over a wall where he goes through it.
local function ripple(at, way)
    local x = norm(cross(way, math.abs(way[3]) < 0.9 and UP or { 0, 1, 0 }))
    table.insert(ripples, { t = 0, at = at, n = 6, first = 0.3, pieces = {}, x = x, y = cross(way, x), z = way })
    lamp(at, CORAL, 5, 30, 0.35)
end

-- Mist ------------------------------------------------------------------------------------------

-- `n` wisps round the place `feet`, which curl up `high` metres and sink back.
local function mist(feet, n, r, high, life)
    for i = 1, n do
        local a = i * 2 * math.pi / n + age
        table.insert(mists, { t = -0.04 * (i % 3), life = life * (0.8 + 0.4 * math.random()), at = add(feet, { math.sin(a) * r, math.cos(a) * r, 0 }), high = high * (0.7 + 0.6 * math.random()), turn = a, piece = Mists.take("mist") })
    end
end

local function tick_mist(dt)
    for i = #mists, 1, -1 do
        local m = mists[i]
        m.t = m.t + dt
        if m.t > m.life then
            Mists.give(m.piece)
            table.remove(mists, i)
        elseif m.t > 0 then
            local k = m.t / m.life
            local a = m.turn + 2.6 * k
            Mists.put(m.piece, add(m.at, UP, -0.55 + m.high * math.sin(math.pi * k)), { math.cos(a), math.sin(a), 0 }, { -math.sin(a), math.cos(a), 0 }, UP)
        end
    end
end

-- The scream ------------------------------------------------------------------------------------

local function frighten(o, mouth)
    People.flee(o.e, mouth)
    table.insert(scared, { e = o.e, t = 0, far = len(sub(o.at, mouth)), from = mouth })
end

local function out_it_goes(mouth, look)
    Fx.startle(mouth, 30)
    Fx.shake(0.35)
    lamp(add(mouth, look, 0.6), CORAL, 10, 90, 0.7)
    for k = 1, WAVES do table.insert(waves, { t = (1 - k) * WAVE_EVERY, at = add(mouth, UP, -0.18 * k), n = ARCS, first = k * 0.26, pieces = {} }) end
    local screams = 3
    for _, o in ipairs(Around.near(mouth, HEARD)) do
        if not o.car then
            local away = level(sub(o.at, mouth))
            if o.far < HIT and dot(away, look) > -0.2 then Harm.throw(o, add({ 0, 0, 2.6 }, away, 7.5 - o.far)) end
            frighten(o, mouth)
            if screams > 0 then People.scream(o.e) end
            screams = screams - 1
        end
    end
end

local function tick_scream(feet, dt)
    if scream then
        scream.t = scream.t + dt
        local mouth = add(feet, UP, MOUTH)
        if not scream.out and scream.t >= CALL then
            scream.out = true
            out_it_goes(mouth, scream.look)
        end
        Sound.follow(mouth)
        if scream.t > SCREAM then scream = nil end
    end
    for i = #scared, 1, -1 do
        local s = scared[i]
        s.t = s.t + dt
        if not Game.exists(s.e) or Game.dead(s.e) or s.t > 8 or ride and ride.e == s.e then
            table.remove(scared, i)
        elseif s.t > FLEES_AGAIN and not Game.limp(s.e) then
            table.remove(scared, i)
            local at = Game.coords(s.e)
            if not told.flees and at then
                told.flees = true
                Game.log(string.format("somebody who heard the scream was %.1f m away, and %.1f m after %.1f s", s.far, len(sub(at, s.from)), s.t))
            end
            People.flee(s.e, s.from)
        end
    end
end

-- Out of sight ----------------------------------------------------------------------------------

local function go_unseen(at)
    unseen = { t = 0 }
    Sound.play("sisvel/hide", at)
    lamp(add(at, UP, 0.5), EDGE, 6, 30, 0.4)
end

local function be_seen(at)
    if unseen == nil or unseen.off then return end
    -- From where he is on his way out of sight, back again.
    unseen.off, unseen.t = true, math.max(0, FADE - unseen.t)
    P.use("power3")
    if at then Sound.play("sisvel/show", at) end
end

local function tick_unseen(ped, at, dt)
    if unseen then
        unseen.t = unseen.t + dt
        if unseen.off then
            if unseen.t >= FADE then unseen = nil end
        elseif not P.hold("power3", dt) then
            be_seen(at)
        end
    end
    -- Nor can anybody see him in somebody else.
    local on = unseen ~= nil and not unseen.off or ride ~= nil
    blind_in = blind_in - dt
    if on ~= blind or on and blind_in <= 0 then
        blind, blind_in = on, BLIND_AGAIN
        People.blind(ped, on)
    end
end

-- Somebody else ---------------------------------------------------------------------------------

-- Who is meant: the one nearest to where he looks. Nil when there is nobody.
local function victim(at)
    local _, dir = Aim.look()
    if dir == nil then return nil end
    local best, least = nil, math.huge
    for _, o in ipairs(Around.cone(at, dir, TAKES, TAKES_WIDE)) do
        local d = sub(o.at, at)
        local off = 1 - dot(norm(d), dir) + 0.01 * o.far
        if not o.car and off < least then best, least = o, off end
    end
    return best
end

local function begin_flight(at)
    local o = victim(at)
    if o == nil then return "Nobody here to go into" end
    P.use("ultimate")
    flight = { t = 0, from = drift.feet, e = o.e }
    Sound.play("sisvel/pass", at)
    return nil
end

local function tick_flight(ped, dt)
    local f = flight
    f.t = f.t + dt
    local to = Game.exists(f.e) and not Game.dead(f.e) and not Game.riding(f.e) and Game.coords(f.e)
    if not to then
        flight = nil
        return
    end
    local k = math.min(1, f.t / FLIGHT)
    local before = drift.feet
    drift.feet = Gait.mix(f.from, add(to, UP, -FEET), k * k)
    drift.v = sub(drift.feet, before)
    drift.v, drift.rise = { drift.v[1] / dt, drift.v[2] / dt, 0 }, 0
    drift.yaw = Drift.turn(drift.yaw, math.atan2(-(to[1] - f.from[1]), to[2] - f.from[2]), 14, dt)
    carry(ped, dt)
    if k < 1 then return end
    flight = nil
    be_seen(nil)
    ride = Ride.new(f.e)
    Inside.reset()
    ride.at = to
    Sound.play("sisvel/seize", to)
    lamp(add(to, UP, 0.5), CORAL, 6, 70, 0.6)
    mist(add(to, UP, -FEET), 5, 0.45, 1.0, 0.8)
    Fx.startle(to, 8)
end

-- He comes out of them again. `why`: for the log.
local function get_out(why, gently)
    local r = ride
    ride = nil
    local at = r.at
    Ride.over(r, gently)
    Game.log(string.format("out of them after %.1f s (%s)", r.t, why))
    local feet = add(at, UP, -FEET)
    local back = add(feet, ahead(drift.yaw), -BESIDE)
    if not Game.ray(add(feet, UP, 1.3), add(back, UP, 1.3)) then feet = back end
    drift = Drift.new(feet, { 0, 0, 0 }, drift.yaw)
    if gently then return end
    burst = 1
    Sound.play("sisvel/leave", at)
    lamp(add(at, UP, 0.8), CORAL, 7, 60, 0.5)
    mist(add(at, UP, -FEET), 5, 0.55, 1.1, 0.9)
    table.insert(scared, { e = r.e, t = 0, far = 0, from = at })
end

local function tick_ride(ped, dt, keys)
    local _, dir = Aim.look()
    local strike = keys.pressed.power1 and Inside.can("power1") == true
    if strike then Inside.use("power1") end
    local way = wish(keys)
    local over, nobody = Ride.step(ride, dt, way, keys.held("sprint"), dir and level(dir) or ahead(drift.yaw), strike)
    if keys.pressed.ultimate and ride.t > 0.3 then over = over or "the key" end
    if way then drift.yaw = Drift.turn(drift.yaw, math.atan2(-way[1], way[2]), 7, dt) end
    if over then return get_out(over) end
    drift.feet = add(ride.at, UP, -FEET)
    drift.v = { 0, 0, 0 }
    carry(ped, dt)
    return nobody and "Nobody to strike" or nil
end

-- Floating --------------------------------------------------------------------------------------

local function let_go(why)
    if drift == nil then return end
    if ride then get_out(why, true) end
    drift, flight, scream = nil, nil, nil
    Mover.free({ 0, 0, 0 })
end

local function tick_drift(ped, at, dt, keys)
    local dir = wish(keys)
    local up = (keys.held("jump") and 1 or 0) - (keys.held("dive") and 1 or 0)
    local through = keys.held("sprint") and P.can("sprint") == true
    local before = drift.pass
    local event = Drift.step(drift, World, { dir = dir, up = up, through = through }, dt)
    carry(ped, dt)
    if through and (dir or drift.pass) then P.hold("sprint", dt) end
    if event == "in" then
        local p = drift.pass
        Sound.play("sisvel/pass", p.hit)
        ripple(p.hit, p.way)
        if not told.wall then
            told.wall = true
            Game.log(string.format("through a wall: %.1f m to the other side", p.far))
        end
    elseif event == "out" then
        local face = add(add(drift.feet, UP, before.way[3] > 0.5 and 0 or 1.3), before.way, (drift.feet == before.to and -0.5 or 0.5) * (before.way[3] > 0.5 and 0 or 1))
        Sound.play("sisvel/out", face)
        ripple(face, before.way)
    elseif event == "thick" and (told.thick or 0) <= age then
        told.thick = age + 1.2
        Sound.play("sisvel/bump", at)
        return "Too thick to go through here"
    end
    return nil
end

-- His bells have beaten once.
function Haunt.beats()
    if drift == nil or ride or rise and rise.t < 0 then return end
    Sound.play("sisvel/glide", add(drift.feet, UP, FEET), (0.35 + 0.5 * math.min(1, len(drift.v) / 8)) * (unseen and 0.6 or 1))
end

-- He has come out of the shell, or will soon.
local function tick_rise(at, dt)
    if rise == nil then return end
    local before = rise.t
    rise.t = rise.t + dt
    if rise.t < 0 then return end
    local feet = add(at, UP, -FEET)
    if before < 0 or not rise.began then
        rise.began = true
        Sound.play("sisvel/enter", at)
        mist(feet, rise.long and 10 or 6, 0.62, rise.long and 1.2 or 0.8, rise.long and 1.4 or 0.8)
        lamp(add(feet, UP, 0.3), CORAL, 6, 40, 0.8)
    end
    local whole = rise.long and RISES.long or RISES.short
    for k, name in ipairs({ "one", "two", "three" }) do
        if rise.lit < k and rise.t >= whole * LIT[rise.long and 1 or 2][k] then
            rise.lit = k
            local eyes = add(add(feet, UP, 2.0), ahead(drift and drift.yaw or 0), 0.3)
            Sound.play("sisvel/" .. name, eyes, rise.long and 1 or 0.6)
            lamp(eyes, CORAL, 3, 22, 0.25)
        end
    end
    if rise.t > whole * 1.2 then rise = nil end
end

-- All together ----------------------------------------------------------------------------------

-- What lib/aliens/sisvel.luau shows. Nil before he floats.
--   feet, v, yaw, mood: for lib/veil.luau; body: whether his veils are to be seen; faint: 0 to 1, how much of them is
--   gone; trace: whether the line round the hood and the hems are; slits: how many of them are lit; gape: they are torn
--   open; face: { at, yaw } of the one he is in: there his slits are then
function Haunt.shape()
    if drift == nil then return nil end
    if ride then
        local yaw = Game.exists(ride.e) and Game.heading(ride.e) or 0
        return { body = false, trace = false, slits = 3, faint = 0, face = { e = ride.e, yaw = yaw }, feet = drift.feet, v = drift.v, yaw = drift.yaw, mood = {} }
    end
    local mood = { flare = burst, tilt = 0, hands = "rest" }
    local _, dir = Aim.look()
    if dir and len(drift.v) < 2 then
        local off = math.atan2(-dir[1], dir[2]) - drift.yaw
        mood.face = (off + math.pi) % (2 * math.pi) - math.pi
        if math.abs(mood.face) > 2.2 then mood.face = 0 end -- behind him: he does not break his neck
        mood.nod = 0.6 * math.asin(math.max(-1, math.min(1, dir[3])))
    end
    local feet, slits, gape = drift.feet, 3, false
    if rise then
        local k = math.max(0, math.min(1, rise.t / (rise.long and RISES.long or RISES.short)))
        feet = add(feet, UP, -2.6 * (1 - smooth(k)))
        slits = rise.lit
        mood.hands, mood.flare = k < 0.75 and "fold" or "rest", math.max(burst, 0.5 * math.sin(math.pi * k))
    end
    if scream then
        local k = math.min(1, scream.t / 0.10) * math.min(1, math.max(0, (SCREAM - scream.t) / 0.25))
        mood = { flare = k, tilt = 0.30 * k, hands = "wide", face = mood.face, nod = 0 }
        gape = scream.t > 0.06 and scream.t < SCREAM - 0.12
    elseif flight then
        mood.hands, mood.face, mood.nod = "grab", 0, 0
    elseif drift.pass or len(drift.v) > Drift.PACE + 1 then
        mood.hands = "ahead"
    end
    local faint = 0
    if unseen then faint = math.min(1, unseen.t / FADE) end
    if unseen and unseen.off then faint = 1 - faint end
    return { body = faint < 1, trace = true, slits = faint < 0.5 and slits or 0, gape = gape, faint = faint, feet = feet, v = add(drift.v, UP, drift.rise or 0), yaw = drift.yaw, mood = mood }
end

-- Where the picture is taken from.
function Haunt.camera()
    if drift == nil then return nil end
    if ride then return { far = IN_THEM.far, up = IN_THEM.up, at = add(drift.feet, UP, FEET) } end
    return { far = CAMERA.far, up = CAMERA.up, at = add(drift.feet, UP, FEET), bare = drift.pass ~= nil, near = NEAR }
end

-- Whether he is off the ground, or over water: the game does not know, for it does not move him.
function Haunt.aloft() return drift ~= nil and (drift.over > 1.5 or drift.wet or drift.pass ~= nil) end

function Haunt.want(at) Stock.want(at) end
function Haunt.early(at) Mists.want(at) end
function Haunt.waits() return Mists.stage() == "load" or Mists.stage() == "ask" end

function Haunt.enter(ped, long)
    if rise and not rise.began then rise = { t = 0, long = long == true, lit = 0 } end
end

local function tick_lamps(dt)
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, l.colour, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
    -- What his slits give off.
    if drift and not unseen and not rise then
        Fx.light(add(add(drift.feet, UP, ride and 1.75 or 2.05), ahead(ride and Game.heading(ride.e) or drift.yaw), 0.55), CORAL, 3.5, scream and 14 or 3)
    end
end

-- What the keys begin. Returns what the player is to be told, or nil.
local function begin(ped, at, keys)
    local word = nil
    for _, id in ipairs({ "ultimate", "power3", "power1" }) do
        if keys.pressed[id] and flight == nil and ride == nil and scream == nil then
            local can, why = P.can(id)
            if id == "power3" and unseen and not unseen.off then
                be_seen(at)
            elseif not can then
                word = why
            elseif id == "power3" then
                if unseen == nil then go_unseen(at) end
            elseif id == "power1" then
                local _, dir = Aim.look()
                local look = dir and level(dir) or ahead(drift.yaw)
                P.use("power1")
                be_seen(nil) -- everybody looks now
                scream = { t = 0, look = look }
                Sound.speak("sisvel/scream", add(at, UP, MOUTH - FEET))
            elseif drift.pass == nil then
                word = begin_flight(at)
            end
        end
    end
    return word
end

-- Every frame while he is SISVEL. `keys`: lib/keys.luau, or Keys.NONE. Returns what the player is to be told, or nil.
function Haunt.tick(ped, dt, keys)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    Mists.ready(dt)
    age = age + dt
    P.tick(dt)
    Inside.tick(dt)
    burst = math.max(0, burst - 1.6 * dt)
    Around.tick(dt, keys.pressed.ultimate or keys.pressed.power1 or scream ~= nil or ride ~= nil)
    Harm.tick(dt)

    local word = nil
    if Game.riding(ped) or Game.boarding(ped) then
        let_go("in a vehicle")
        be_seen(nil)
    else
        if drift and len(sub(at, add(drift.feet, UP, FEET))) > ELSEWHERE then drift, flight = nil, nil end -- the game has moved the player
        drift = drift or Drift.new(add(at, UP, -FEET), Game.velocity(ped), Game.heading(ped) or 0)
        word = begin(ped, at, keys)
        if ride then
            word = tick_ride(ped, dt, keys) or word
        elseif flight then
            tick_flight(ped, dt)
        else
            word = tick_drift(ped, at, dt, keys) or word
        end
        proof_in = proof_in - dt
        if proof_in <= 0 then
            proof_in = 0.5
            Game.proof(ped, Game.BULLETS) -- they go through him
        end
        at = add(drift.feet, UP, FEET)
    end
    tick_rise(at, dt)
    tick_unseen(ped, at, dt)
    tick_scream(add(at, UP, -FEET), dt)
    tick_rings(dt)
    tick_mist(dt)
    tick_lamps(dt)
    return word
end

-- The keys and the energy; while nobody sees him the picture has a pale rim, and while he is in somebody it says for
-- how long.
function Haunt.hud(tint)
    local w, h = vise.ui.viewport_size()
    if ride then
        Inside.hud(tint)
        local s, left = h / 1080, math.max(0, 1 - ride.t / Ride.SECONDS)
        vise.ui.draw_rect(w / 2 - 150 * s, h * 0.86, 300 * s, 10 * s, 0.03, 0.03, 0.05, 0.6, 5 * s)
        vise.ui.draw_rect(w / 2 - 148 * s, h * 0.86 + 2 * s, 296 * s * left, 6 * s, tint[1], tint[2], tint[3], 0.95, 3 * s)
        Draw.text(w / 2, h * 0.86 + 14 * s, string.format("%d s", math.ceil(Ride.SECONDS - ride.t)), 18 * s, { 0.94, 0.92, 0.88 }, 1, "center", true)
        return
    end
    if unseen and not unseen.off then
        for k = 0, 5 do
            local high, a = h * 0.012, 0.22 * (1 - k / 6)
            vise.ui.draw_rect(0, k * high, w, high, 0.73, 0.78, 1, a, 0)
            vise.ui.draw_rect(0, h - (k + 1) * high, w, high, 0.73, 0.78, 1, a, 0)
        end
    end
    P.hud(tint)
end

-- With a shell round him he comes when it opens.
function Haunt.start(ped)
    P.reset()
    rise = { t = Settings.values.morph == "Off" and 0 or -WAITS, long = false, lit = 0 }
    burst, proof_in = 0, 0
    local at = Game.coords(ped)
    if at then drift = Drift.new(add(at, UP, -FEET), { 0, 0, 0 }, Game.heading(ped) or 0) end
end

-- Everything is as it was, at once; the player stands where somebody can stand.
function Haunt.stop(ped)
    if drift then
        if ride then get_out("he is human again", true) end
        local to = ped and Game.exists(ped) and not Game.dead(ped) and Drift.land(drift, World)
        drift = nil
        Mover.free({ 0, 0, 0 })
        if to then Game.place(ped, add(to, UP, FEET + 0.02)) end
    end
    if blind and ped then People.blind(ped, false) end
    if ped then Game.proof(ped, 0) end
    Sound.hush()
    scream, unseen, flight, ride, rise, blind, blind_in, burst = nil, nil, nil, nil, nil, false, 0, 0
    waves, ripples, mists, lamps, scared = {}, {}, {}, {}, {}
    Harm.clear()
    Around.tick(0, false)
    for _, s in ipairs({ Stock, Mists }) do
        s.empty()
        s.remove()
        s.retry()
    end
end

function Haunt.care(dt)
    Stock.tick(dt)
    Mists.tick(dt)
end

function Haunt.unload()
    Stock.unload()
    Mists.unload()
end

return Haunt
