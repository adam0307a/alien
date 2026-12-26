-- What TOKMAR can do: punch, lift a car and throw it, shake the ground, roll in his shell, and leap. Blows hurt him
-- less. model/tokmar.py makes the pieces of road, model/moves.py the clips, sounds/spec.py the sounds.
-- Call from vise.on_tick only, Might.powers.hud from vise.ui.on_hud.

local Aim = require("@/aim")
local Anim = require("@/anim")
local Around = require("@/around")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Keys = require("@/keys")
local Leap = require("@/leap")
local Mover = require("@/mover")
local Parts = require("@/parts")
local Powers = require("@/powers")
local Props = require("@/props")
local Run = require("@/run")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local Tough = require("@/tough")
local call = Game.call
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Might = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local SPARED = 0.8 -- of every loss of health is given back

local REACH, REACH_WIDE = 2.7, 1.4 -- metres a fist reaches, and to the side there
local FLIES, FLIES_UP = 6.9, 5.0 -- metres a second: ten metres for a human, the last two along the ground
local PUSHED, PUSHED_UP = 6.5, 2.2 -- the same for a car: about six
local GRAB, GRAB_WIDE, LONGEST = 3.8, 2.4, 8 -- metres: how near a car has to be; what is longer is too heavy
local LIFT_SECONDS, OVERHEAD = 0.55, 3.05 -- until a car is up; metres from the soles to its underside
local HURLED, HURLED_UP, SPIN = 25, 2.5, 2.5 -- metres a second; radians a second
local AIM = 60 -- metres
local HOLD_CLIP, HOLD_AGAIN, HOLD_PHASE = "tk_lift", 2.0, 0.6 / 2.4 -- seconds after which the clip is begun anew; where the arms are up
local WAVE = 15 -- metres a second the ground heaves outwards
local QUAKE, LANDING, GREETING = 9, 5, 2.6 -- metres the ground shakes: the slam, a landing, his coming
local RINGS = { { r = 1.75, n = 6, kind = "slab" }, { r = 4.0, n = 9, kind = "slab" }, { r = 6.9, n = 12, kind = "chunk" } }
local CRACKS = { { r = 1.45, n = 7 }, { r = 3.15, n = 7 } }
local LIES, SINKS = 4.5, 0.8 -- seconds the broken road lies there; until it is gone
local CURL, ROLLS, BALL, PIECE = 0.30, 5.0, 0.95, 0.86 -- seconds; metres: how big the ball is, and as in model/tokmar.py
local ROLL_PACE = 16.5 / Run.SPRINT -- 16.5 metres a second
local ROLL_BEGINS = 7 -- metres a second
local CRUSH_AGAIN = 0.8 -- seconds until the same one is hit anew
local LEAP_UP, LEAP_AHEAD = 15, 10 -- metres a second: six metres high
local FALLS = 8 -- metres a second down from which on a fall becomes one of his own
local LANDS = 0.32 -- seconds he crouches after a landing

local P = Powers.new({
    { id = "power1", name = "Punch", wait = 0.36, cost = 0.035 },
    { id = "power2", name = "Lift, throw", wait = 0.8, cost = 0.15 },
    { id = "power3", name = "Ground slam", wait = 5, cost = 0.25 },
    { id = "ultimate", name = "Shell roll", wait = 14, cost = 0.5 },
    { id = "jump", name = "Leap", wait = 0.4, cost = 0.08 },
})
Might.powers = P

Sound.takes("tokmar", { enter = 2, step = 4, swing = 3, hit = 3, clang = 3, lift = 2, hurl = 2, crash = 2, slam = 2, curl = 2, roll = 2, leap = 2, land = 2 })

local Stock = Props.new("TOKMAR's road", "tokmar road, build 1", "tokmar", {
    { name = "crack", models = { "tk_crack_a", "tk_crack_b" }, count = 14 }, { name = "pebble", models = { "tk_stone_a" }, count = 14 },
    { name = "stone", models = { "tk_stone_b" }, count = 10 }, { name = "chunk", models = { "tk_slab_c", "tk_slab_b" }, count = 12 },
    { name = "slab", models = { "tk_slab_b", "tk_slab_a" }, count = 15 }, { name = "seam", models = { "tk_ball_seams" }, count = 6 },
    { name = "shell", models = { "tk_ball" }, count = 6 },
})
local Stones = Sparks.new(Stock, 0.25, -14)

local age = 0
local clip = nil -- the last one he has played
local act = nil -- what he is about to do: { id, t, dir }
local left = false -- which fist is next
local car = nil -- the one he holds: { e, low, high, t, from, yaw, clip }
local flown = {} -- cars he has thrown: { e, v, t, fast, hit }
local ball = nil -- he rolls: { t, run, leap, x, y, z, hit, dust, pieces }
local leap = nil -- he is in the air: lib/leap.luau
local lands = 0 -- seconds he still crouches after a landing
local quakes = {} -- { at, t, radius, power, slabs, cracks, hit }
local note = nil -- a word for the player

local function random(from, to) return from + (to - from) * math.random() end
local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
-- Whether nothing solid is between two places.
local function open(a, b) return Game.ray(a, b) == nil end
local function dust(at, size) Fx.puff("sp_interaction_ground_dust_med", at, size, "exp_core") end
local function feet_of(at) return add(at, UP, -FEET) end

local function play(ped, name, blend, upper, phase)
    clip = name
    Anim.play(ped, name, blend, upper, phase)
end

-- Where the keys ask to go, level; nil when none is held.
local function wish(keys)
    local right, ahead = keys.way()
    local _, dir = Aim.look()
    if right == 0 and ahead == 0 or dir == nil then return nil end
    local f = level(dir)
    return norm({ f[1] * ahead + f[2] * right, f[2] * ahead - f[1] * right, 0 })
end

local function face(ped, dir) Aim.face(ped, dir, len(Game.velocity(ped)) < 1.5 and math.rad(20) or math.rad(100)) end

-- The ground heaves ----------------------------------------------------------------------------

-- `power`: 1 for the slam.
local function quake(feet, radius, power)
    local q = { at = feet, t = 0, radius = radius, power = power, slabs = {}, cracks = {}, hit = {} }
    for _, ring in ipairs(RINGS) do
        local turn = random(0, 6.28)
        for i = 1, ring.r < radius and ring.n or 0 do
            table.insert(q.slabs, { way = turn + (i + random(-0.2, 0.2)) / ring.n * 2 * math.pi, r = ring.r * random(0.9, 1.1), due = ring.r / WAVE, kind = ring.kind,
                tilt = random(0.35, 0.8), high = random(0.35, 0.75) * power, turn = random(-0.5, 0.5) })
        end
    end
    for _, ring in ipairs(CRACKS) do
        local turn = random(0, 6.28)
        for i = 1, ring.r < radius * 0.7 and ring.n or 0 do
            table.insert(q.cracks, { way = turn + (i + random(-0.2, 0.2)) / ring.n * 2 * math.pi, r = ring.r, due = (ring.r - 1.4) / WAVE, kind = "crack" })
        end
    end
    table.insert(quakes, q)
    Fx.shake(power)
    Fx.puff("debris_dust", feet, 1.6 * power)
    for i = 1, 10 do
        local a = i / 10 * 2 * math.pi
        dust(add(feet, { math.cos(a) * 1.6, math.sin(a) * 1.6, 0.05 }), 1.0 + 0.5 * power)
    end
    Fx.startle(feet, 25 + 15 * power)
end

-- Looks for the ground under a piece when its time has come. False when there is none.
local function lay(q, s)
    local out = { math.cos(s.way), math.sin(s.way), 0 }
    local to = add(q.at, out, s.r)
    local ground, n = Game.ray(add(to, UP, 1.2), add(to, UP, -1.6))
    if ground == nil or n[3] < 0.6 or Game.water(add(ground, UP, 0.1), 2) then return false end
    s.piece = Stock.take(s.kind)
    if s.piece == nil then return false end
    s.at, s.n, s.y = ground, n, norm(add(out, n, -dot(out, n)))
    return true
end

local function clear_quake(q)
    for _, list in ipairs({ q.slabs, q.cracks }) do
        for _, s in ipairs(list) do
            Stock.give(s.piece)
            s.piece = nil
        end
    end
end

local function tick_quake(q, dt)
    q.t = q.t + dt
    local gone = smooth((q.t - LIES) / SINKS)
    for _, list in ipairs({ q.cracks, q.slabs }) do
        for _, s in ipairs(list) do
            if s.piece == nil and not s.void and q.t >= s.due then
                s.void = not lay(q, s)
                if not s.void and s.kind ~= "crack" then
                    Stones.add(add(s.at, UP, 0.2), add(add({ random(-1, 1), random(-1, 1), 0 }, s.y, random(1, 4)), UP, random(4, 7.5) * math.sqrt(q.power)), 0.95, { math.random() < 0.5 and "pebble" or "stone" })
                end
            end
            if s.piece then
                local t = q.t - s.due
                if s.kind == "crack" then
                    Stock.put(s.piece, add(s.at, s.n, 0.015 - 0.08 * gone), cross(s.y, s.n), s.y, s.n)
                else
                    -- Up at once, down again as things fall, and there it lies askew.
                    local up = t < 0.10 and s.high * smooth(t / 0.10) or math.max(0, s.high - 6.5 * (t - 0.10) ^ 2)
                    local lean = s.tilt * (0.35 + 0.65 * math.min(1, up / math.max(0.05, s.high)))
                    local z = norm(add(s.n, s.y, lean))
                    local y = norm(add(s.y, z, -dot(s.y, z)))
                    y = rotate(y, z, s.turn)
                    Stock.put(s.piece, add(s.at, s.n, up + 0.02 - 0.42 * gone), cross(y, z), y, z)
                end
            end
        end
    end
    local reach = 1.6 + WAVE * q.t
    if reach - WAVE * dt < q.radius then
        for _, o in ipairs(Around.near(add(q.at, UP, 0.9), q.radius)) do
            if q.hit[o.e] == nil and o.far < reach and math.abs(o.at[3] - q.at[3]) < 3 then
                q.hit[o.e] = true
                if o.car or open(add(q.at, UP, 0.9), o.at) then
                    local k = (1 - 0.55 * o.far / q.radius) * math.sqrt(q.power)
                    local out = level(sub(o.at, q.at))
                    Harm.hurt(o, (o.car and 0.22 or 0.42) * k)
                    Harm.throw(o, add(add({ 0, 0, 0 }, out, (o.car and 3 or 5.5) * k), UP, (o.car and 4.2 or 6) * k))
                end
            end
        end
    end
    if q.t > LIES + SINKS then
        clear_quake(q)
        return false
    end
    return true
end

-- The fists ------------------------------------------------------------------------------------

local function strike(at, dir)
    local from, way = add(at, UP, 0.1), level(dir)
    local met = false
    for _, o in ipairs(Around.cone(from, way, REACH, REACH_WIDE)) do
        if o.car then
            local side = add(from, way, math.max(0.8, o.far - 1.2))
            Harm.hurt(o, 0.3)
            Harm.throw(o, add(add({ 0, 0, 0 }, way, PUSHED), UP, PUSHED_UP))
            Fx.puff("col_bang_metal", side, 1.4)
            Sound.play("tokmar/clang", side)
            met = true
        elseif open(from, o.at) then
            Harm.hurt(o, 0.55)
            Harm.throw(o, add(add({ 0, 0, 0 }, way, FLIES), UP, FLIES_UP))
            Sound.play("tokmar/hit", o.at)
            met = true
        end
    end
    if not met then
        local wall = Game.ray(from, add(from, way, REACH - 0.3))
        if wall then
            Fx.puff("col_bang_concrete", wall, 1.6)
            Fx.puff("debris_dust", wall, 0.8)
            Sound.play("tokmar/hit", wall)
            for _ = 1, 3 do Stones.add(wall, add({ random(-2, 2), random(-2, 2), random(1, 4) }, way, -2.5), 0.7, { "pebble" }) end
            met = true
        end
    end
    if met then
        Fx.shake(0.45)
        Fx.startle(at, 18)
    end
end

-- The car over his head ------------------------------------------------------------------------

-- Gives the car back to the world with a speed.
local function release(v)
    local c = car
    car = nil
    if not Game.exists(c.e) then return end
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", c.e, true, true, false)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", c.e, false)
    call("PHYSICS::ACTIVATE_PHYSICS", "h->", c.e)
    Game.set_velocity(c.e, v)
    return c.e
end

-- Takes the nearest car before him. What he says when there is none.
local function grab(at, dir)
    local best = nil
    for _, o in ipairs(Around.cone(add(at, UP, -0.3), level(dir), GRAB, GRAB_WIDE)) do
        if o.car and (best == nil or o.far < best.far) then best = o end
    end
    if best == nil then return "No car near enough" end
    local low, high = Game.reach(best.e)
    if low == nil then low, high = { -1, -2.3, -0.6 }, { 1, 2.3, 0.9 } end
    if high[2] - low[2] > LONGEST then return "Too heavy, even for him" end
    P.use("power2")
    car = { e = best.e, low = low, high = high, t = 0, from = best.at, yaw = call("ENTITY::GET_ENTITY_HEADING", "h->f32", best.e) or 0, clip = HOLD_AGAIN }
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", car.e, false, false, false)
    Sound.play("tokmar/lift", best.at)
    dust(add(best.at, UP, -0.5), 1.2)
    Fx.startle(at, 25)
    return nil
end

local function tick_car(ped, dt, at, body)
    if not Game.exists(car.e) then
        car = nil
        return
    end
    car.t, car.clip = car.t + dt, car.clip - dt
    if car.clip <= 0 and act == nil then
        car.clip = HOLD_AGAIN - HOLD_PHASE * 2.4
        play(ped, HOLD_CLIP, 0.15, true, HOLD_PHASE)
    end
    local heading = call("ENTITY::GET_ENTITY_HEADING", "h->f32", ped) or 0
    local front = { -math.sin(heading), math.cos(heading), 0 }
    local one, two = body.grip("L"), body.grip("R")
    local hands = one and two and mix(one, two, 0.5)[3] or 0
    local over = add(at, front, 0.35)
    over[3] = math.max(hands + 0.22, at[3] - FEET + OVERHEAD) - car.low[3]
    local k = smooth(car.t / LIFT_SECONDS)
    local place = mix(car.from, over, k)
    place = add(place, front, 0.9 * math.sin(k * math.pi)) -- round his head, not through it
    -- It lies across his hands, turned the shorter way.
    local to = heading + math.pi / 2
    local off = (to - car.yaw + math.pi / 2) % math.pi - math.pi / 2
    local yaw = car.yaw + off * k
    local tilt = 0.30 * math.sin(k * math.pi) + 0.03 * math.sin(age * 2.6) * k
    local x, y = { math.cos(yaw), math.sin(yaw), 0 }, { -math.sin(yaw), math.cos(yaw), 0 }
    x = rotate(x, y, tilt)
    local a, b, c = Parts.angles(x, y, cross(x, y))
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", car.e, true)
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", car.e, place[1], place[2], place[3], false, false, false, 0)
    call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", car.e, a, b, c, 2, true)
    car.at = place
end

local function hurl(ped, at)
    if car == nil or car.at == nil then return end
    local target, dir = Aim.target(at, AIM)
    if target == nil then return end
    local way = sub(target, car.at)
    way = dot(way, dir) > 2 and norm(way) or dir
    local v = add(add({ 0, 0, 0 }, way, HURLED), UP, HURLED_UP)
    local from = car.at
    local e = release(v)
    if e == nil then return end
    local across = norm(cross(way, UP))
    call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", e, across[1] * -SPIN, across[2] * -SPIN, across[3] * -SPIN)
    table.insert(flown, { e = e, v = v, t = 0, fast = HURLED, hit = { [e] = true } })
    Sound.play("tokmar/hurl", from)
end

-- A car on its way. False when nobody has to look at it any more.
local function tick_flown(ped, c, dt)
    c.t = c.t + dt
    if c.t > 4 or not Game.exists(c.e) then return false end
    local at = Game.coords(c.e)
    if at == nil then return false end
    if c.t < 0.4 then call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY", "h,h,b->", c.e, ped, true) end
    if c.t < 0.10 then Game.set_velocity(c.e, c.v) end -- the game may have let it stand still at first
    local v = c.t < 0.10 and c.v or Game.velocity(c.e)
    local fast = len(v)
    for _, o in ipairs(Around.near(at, 1.6)) do
        if not c.hit[o.e] and fast > 5 then
            c.hit[o.e] = true
            Harm.hurt(o, o.car and 0.45 or 0.8)
            Harm.throw(o, add(add({ 0, 0, 0 }, v, o.car and 0.45 or 0.4), UP, 3))
        end
    end
    if c.t > 0.12 and fast < c.fast - 7 then
        Harm.hurt({ e = c.e, at = at, car = true }, 0.7)
        Fx.puff("col_bang_metal", at, 2)
        Fx.puff("debris_dust", at, 1.8)
        Fx.shake(0.7)
        Fx.startle(at, 40)
        Sound.play("tokmar/crash", at)
        for _, o in ipairs(Around.near(at, 3)) do
            if not c.hit[o.e] then
                Harm.hurt(o, 0.4)
                Harm.throw(o, add(add({ 0, 0, 0 }, level(sub(o.at, at)), o.car and 3 or 5), UP, o.car and 1.5 or 4))
            end
        end
        return false
    end
    c.fast = c.t < 0.12 and fast or math.max(fast, c.fast - 10 * dt)
    return true
end

-- He rolls -------------------------------------------------------------------------------------

local function begin_roll(ped, at, dir, body)
    local way = level(dir)
    local run = Run.new(Game.ray, feet_of(at), add({ 0, 0, 0 }, way, ROLL_BEGINS), { room = BALL + 0.1, rush = 1.3 })
    if run == nil then return end
    ball = { t = 0, run = run, way = way, x = cross(way, UP), y = way, z = UP, hit = {}, dust = 0, pieces = {} }
    for i = 1, 6 do ball.pieces[i] = { shell = Stock.take("shell"), seam = Stock.take("seam") } end
    body.veil(ball.pieces[1].shell ~= nil)
    Sound.speak("tokmar/roll", at)
end

local function end_roll(ped, body, hard)
    if ball == nil then return end
    local b = ball
    ball = nil
    for _, p in ipairs(b.pieces) do
        Stock.give(p.shell)
        Stock.give(p.seam)
    end
    body.veil(false)
    Sound.hush()
    local v = b.leap and b.leap.velocity or b.run.velocity
    Mover.free(b.leap and v or add({ 0, 0, 0 }, v, hard and 0 or 0.35))
    local at = b.leap and b.leap.at or b.run.at
    if ped then
        Sound.play("tokmar/curl", at)
        dust(at, 1.4)
        play(ped, "tk_open", 0.05, true)
    end
end

-- The ball, turned as far as it has rolled.
local function show_ball(b, feet, v, dt)
    local fast = len({ v[1], v[2], 0 })
    local middle = add(feet, UP, BALL + 0.03)
    if fast > 0.1 then
        local axis = norm(cross(UP, { v[1], v[2], 0 }))
        local angle = fast * dt / BALL
        b.x, b.y = norm(rotate(b.x, axis, angle)), rotate(b.y, axis, angle)
        b.y = norm(add(b.y, b.x, -dot(b.y, b.x)))
        b.z = cross(b.x, b.y)
    end
    local x, y, z = b.x, b.y, b.z
    local function other(a) return { -a[1], -a[2], -a[3] } end
    for i, s in ipairs({ { x, y, z }, { y, x, other(z) }, { y, z, x }, { z, y, other(x) }, { z, x, y }, { x, z, other(y) } }) do
        for _, piece in pairs(b.pieces[i]) do Stock.put(piece, add(middle, s[3], PIECE), s[1], s[2], s[3]) end
    end
    return middle
end

local function crush(b, middle, v)
    local way, fast = level(v), len(v)
    for e, wait in pairs(b.hit) do b.hit[e] = wait > 0 and wait or nil end
    if fast < 3 then return end
    for _, o in ipairs(Around.near(middle, BALL + 0.35)) do
        if b.hit[o.e] == nil then
            b.hit[o.e] = CRUSH_AGAIN
            local side = level(add(sub(o.at, middle), way, 0.6))
            Harm.hurt(o, o.car and 0.3 or 0.65)
            Harm.throw(o, add(add(add({ 0, 0, 0 }, way, fast * (o.car and 0.6 or 0.55)), side, 3), UP, o.car and 2.5 or 5))
            Sound.play(o.car and "tokmar/clang" or "tokmar/hit", o.at)
            if o.car then
                b.run.wanted = add({ 0, 0, 0 }, b.run.wanted, 0.75)
                Fx.puff("col_bang_metal", o.at, 1.5)
                Fx.shake(0.45)
            end
        end
    end
end

local function tick_roll(ped, dt, keys, body)
    local b = ball
    b.t = b.t + dt
    for e, wait in pairs(b.hit) do b.hit[e] = wait - dt end
    b.way = wish(keys) or b.way
    local feet, v
    if b.leap then
        local state = Leap.step(b.leap, Game.ray, b.way, dt)
        feet, v = b.leap.at, b.leap.velocity
        if state == "land" then
            local fell = -v[3]
            b.run = Run.new(Game.ray, feet, v, { room = BALL + 0.1, rush = 1.3 }) or b.run
            b.leap = nil
            if fell > 6 then
                quake(feet, LANDING, math.min(0.8, fell / 20))
                Sound.play("tokmar/land", feet)
            end
        elseif state == "lost" then
            return end_roll(ped, body)
        end
    else
        local state = Run.step(b.run, Game.ray, b.way, ROLL_PACE, true, dt)
        feet, v = b.run.at, b.run.velocity
        if state == "fall" then
            b.leap = Leap.new(feet, { v[1], v[2], 0 }, 16)
        elseif state == "stop" then
            Sound.play("tokmar/crash", feet)
            Fx.puff("col_bang_concrete", add(add(feet, UP, 1), b.way, BALL), 1.8)
            Fx.shake(0.7)
            return end_roll(ped, body, true)
        end
    end
    Mover.hold(ped, feet, v, dt)
    local middle = show_ball(b, feet, v, dt)
    if not Sound.speaking() then Sound.speak("tokmar/roll", middle) end
    Sound.follow(middle)
    crush(b, middle, v)
    b.dust = b.dust - dt
    if b.dust <= 0 and b.leap == nil then
        b.dust = 0.11
        dust(add(feet, level(v), -0.6), 0.9)
        Stones.add(add(add(feet, UP, 0.15), level(v), -0.7), add(add({ random(-1.5, 1.5), random(-1.5, 1.5), random(1.5, 4) }, v, 0.15), level(v), -1), 0.6, { "pebble" })
        Fx.startle(middle, 15)
    end
    if b.t > ROLLS or Game.deep(feet) then end_roll(ped, body) end
end

-- He leaps -------------------------------------------------------------------------------------

local function begin_leap(ped, at, keys)
    if Game.ray(at, add(at, UP, -2)) == nil then return end -- the ground is not known: he would fall through it
    local dir = wish(keys)
    local v = Game.velocity(ped)
    local flat = dir and add({ 0, 0, 0 }, dir, LEAP_AHEAD) or { v[1] * 0.6, v[2] * 0.6, 0 }
    leap = Leap.new(feet_of(at), add(flat, UP, LEAP_UP), LEAP_AHEAD)
    Sound.play("tokmar/leap", at)
    dust(leap.at, 1.8)
    for i = 1, 4 do dust(add(leap.at, { math.cos(i * 1.57), math.sin(i * 1.57), 0.05 }), 1) end
    Fx.shake(0.35)
end

local function tick_leap(ped, dt, keys)
    local state = Leap.step(leap, Game.ray_cars, wish(keys), dt)
    local feet, v = leap.at, leap.velocity
    if state == "lost" or v[3] < 0 and Game.deep(feet) then
        leap = nil
        Mover.free(v)
        return
    end
    Mover.hold(ped, feet, v, dt)
    if state == "land" then
        leap, lands = nil, LANDS
        quake(feet, LANDING, math.max(0.35, math.min(1, -v[3] / 22)))
        Sound.play("tokmar/land", feet)
        play(ped, "tk_land", 0.05)
    end
end

-- All together ---------------------------------------------------------------------------------

local CLIPS = { "tk_punch_r", "tk_punch_l", HOLD_CLIP, "tk_hurl", "tk_slam", "tk_curl", "tk_open", "tk_leap", "tk_land" }

-- What he starts, how long he takes for it, and whether he can walk meanwhile or stands where he is.
local STARTS = {
    power1 = { due = 0.17, over = 0.32, upper = true },
    power2 = { clip = HOLD_CLIP, due = 0.12, over = 0.12, upper = true },
    hurl = { clip = "tk_hurl", due = 0.20, over = 0.40, upper = true },
    power3 = { clip = "tk_slam", due = 0.50, over = 0.95, stands = true },
    ultimate = { clip = "tk_curl", due = CURL, over = CURL, stands = true },
    jump = { clip = "tk_leap", due = 0.13, over = 0.13, stands = true },
    enter = { due = 0.36, over = 0.60 },
}

local function begin(ped, id, at)
    local s = STARTS[id]
    local _, dir = Aim.look()
    if dir == nil then return end
    if id ~= "power2" and id ~= "hurl" then P.use(id) end
    if id ~= "power3" and id ~= "jump" then face(ped, dir) end
    local name = s.clip
    if id == "power1" then
        name = left and "tk_punch_l" or "tk_punch_r"
        left = not left
    end
    if s.stands then Mover.hold(ped, feet_of(at), nil, 0) end
    play(ped, name, 0.06, s.upper)
    act = { id = id, t = 0, dir = dir, at = feet_of(at) }
end

local function tick_act(ped, dt, at, keys, body)
    local s = STARTS[act.id]
    act.t = act.t + dt
    if s.stands then Mover.hold(ped, act.at, nil, dt) end
    if act.t >= (act.now and 0 or s.due) and not act.done then
        act.done = true
        local id = act.id
        if id == "power1" then
            Sound.play("tokmar/swing", at)
            strike(at, act.dir)
        elseif id == "power2" then
            note = grab(at, act.dir)
            if note then Anim.stop(ped, HOLD_CLIP) end
        elseif id == "hurl" then
            hurl(ped, at)
        elseif id == "power3" then
            quake(feet_of(add(at, level(act.dir), 0.9)), QUAKE, 1)
            Sound.play("tokmar/slam", at)
        elseif id == "ultimate" then
            Sound.play("tokmar/curl", at)
            begin_roll(ped, at, act.dir, body)
        elseif id == "jump" then
            begin_leap(ped, at, keys)
        else
            quake(feet_of(at), GREETING, 0.6)
            Sound.play("tokmar/land", at)
        end
    end
    if act.t >= s.over then
        act = nil
        if s.stands and not (ball or leap) then
            Mover.free()
            Anim.stop(ped, s.clip)
        end
    end
end

-- Ends what holds him, at whatever moment: the car, the roll, the leap.
local function let_go(ped, body)
    act, leap, lands = nil, nil, 0
    if car then
        local h = ped and call("ENTITY::GET_ENTITY_HEADING", "h->f32", ped) or 0
        release({ -math.sin(h) * 4, math.cos(h) * 4, 1 })
    end
    end_roll(nil, body)
    Mover.free()
end

-- How far away the picture is taken from: lib/film.luau.
Might.CAMERA = { far = 7.4, up = 1.6 }
local FAR, HIGH = { far = 8.4, up = 1.4 }, { far = 9.6, up = 3.4 }
function Might.camera() return car and HIGH or ball and FAR or Might.CAMERA end

function Might.want(at)
    Stock.want(at)
    for _, name in ipairs(CLIPS) do Anim.want(name) end
end

-- He has come: both fists on the ground. `long`: his clip shows it; else at once.
function Might.enter(ped, long) act = { id = "enter", t = 0, dir = { 0, 1, 0 }, now = not long } end

-- Every frame while he is TOKMAR. `keys`: lib/keys.luau, or Keys.NONE. `body`: his costume. Returns what the player
-- is to be told, or nil.
function Might.tick(ped, dt, keys, body)
    local at = Game.coords(ped)
    if at == nil then return nil end
    age, note = age + dt, nil
    Stock.ready(dt)
    Tough.tick(ped, SPARED)
    P.tick(dt)
    local riding = Game.riding(ped)
    local falls = riding or Game.limp(ped)
    if not riding then Keys.keep("INPUT_JUMP") end
    if falls and (act or car or ball or leap or lands > 0) then let_go(ped, body) end

    local word = nil
    if ball and keys.pressed.ultimate and ball.t > 0.4 then end_roll(ped, body) end
    for _, id in ipairs({ "ultimate", "power3", "jump", "power2", "power1" }) do
        local down = keys.pressed[id] or id == "power1" and keys.held(id)
        if down and not (act or ball or leap or falls) and lands <= 0 then
            local can, why = P.can(id)
            if car then
                if keys.pressed[id] and (id == "power1" or id == "power2") and car.t > LIFT_SECONDS then begin(ped, "hurl", at) end
            elseif not can then
                if keys.pressed[id] then word = why end
            elseif not (id ~= "power1" and id ~= "power2" and (Game.airborne(ped) or Game.swimming(ped))) then
                begin(ped, id, at)
            end
        end
    end
    Around.tick(dt, act ~= nil or car ~= nil or ball ~= nil or leap ~= nil or #flown > 0 or #quakes > 0)
    Harm.tick(dt)
    if act then tick_act(ped, dt, at, keys, body) end
    if car then tick_car(ped, dt, at, body) end
    if ball then tick_roll(ped, dt, keys, body)
    elseif leap then tick_leap(ped, dt, keys)
    elseif lands > 0 then
        lands = lands - dt
        if lands <= 0 then
            Mover.free()
            Anim.stop(ped, "tk_land")
        end
    elseif not falls and act == nil and car == nil and not Game.carried(ped) and Game.airborne(ped) then
        -- A long fall ends on his own feet.
        local v = Game.velocity(ped)
        if v[3] < -FALLS and not Game.swimming(ped) then
            leap = Leap.new(feet_of(at), v, LEAP_AHEAD)
            Mover.hold(ped, leap.at, v, dt)
            play(ped, "tk_leap", 0.2, nil, 0.3)
        end
    end
    for i = #flown, 1, -1 do if not tick_flown(ped, flown[i], dt) then table.remove(flown, i) end end
    for i = #quakes, 1, -1 do if not tick_quake(quakes[i], dt) then table.remove(quakes, i) end end
    Stones.tick(dt)
    body.knuckles(not (act or car or ball or leap or falls) and lands <= 0 and not Game.airborne(ped) and not Game.swimming(ped))
    if not (riding or ball or leap) then
        for _, foot in ipairs(body.steps()) do
            Sound.play("tokmar/step", foot, 0.8)
            Fx.puff("debris_dust", foot, 0.35)
        end
    end
    return note or word
end

function Might.start()
    P.reset()
    Tough.start()
    age, left, lands = 0, false, 0
end

-- Everything ends at once. `ped` nil: he was never there.
function Might.stop(ped, body)
    let_go(ped, body)
    if clip and ped then Anim.stop(ped, clip) end
    clip = nil
    for _, q in ipairs(quakes) do clear_quake(q) end
    quakes, flown = {}, {}
    Stones.clear()
    Harm.clear()
    Around.tick(0, false)
    Stock.empty()
    Stock.remove()
    Stock.retry()
end

function Might.care(dt) Stock.tick(dt) end
function Might.unload() Stock.unload() end

return Might
