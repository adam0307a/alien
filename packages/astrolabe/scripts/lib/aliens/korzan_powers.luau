-- What KORZAN can do: fireballs, a jet of flame, a ring of fire, and a rift of ember in the ground. Water puts
-- him out. model/korzan.py makes the flames, model/moves.py the clips, sounds/spec.py the sounds.
-- Call from vise.on_tick only, Fire.hud from vise.ui.on_hud.
--
-- The other aliens are made after this one: a stock of objects (props), flames in flight (sparks), who is there
-- (around), what is done to them (harm), where it goes (aim), and how often (powers) are shared; how a power
-- looks and what it does is here.

local Aim = require("@/aim")
local Anim = require("@/anim")
local Around = require("@/around")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Powers = require("@/powers")
local Props = require("@/props")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local Fire = {}

local UP = { 0, 0, 1 }
local VIOLET = { 138, 91, 255 }
local FEET = 1.0 -- the player's origin above the soles, metres

local AIM = 60 -- metres a fireball is aimed
local BALL_SPEED, BALL_LIFE, BALL_NEAR = 34, 1.8, 0.45 -- metres a second; seconds; metres it may miss somebody by
local BLAST = 2.6 -- metres its fire reaches
local JET, JET_WIDE, JET_SPEED, JET_LIFE, JET_EVERY = 8, 1.5, 15.5, 0.62, 1 / 44 -- metres; seconds between two flames
-- The jet where it is thick: metres from the hands to the middle and the end of each piece, turns a second.
local SPOUTS = { { name = "jet1", at = 0.75, ends = 1.6, turn = 13 }, { name = "jet2", at = 2.3, ends = 3.5, turn = -9 }, { name = "jet3", at = 4.5, ends = 6.0, turn = 6 } }
local JET_BURNS = 0.2 -- seconds between two times it hurts
local JET_CLIP, JET_AGAIN, JET_PHASE = "kz_jet", 1.75, 0.14 / 2.2 -- seconds after which the clip is begun anew, where the hands are up
local RING, WALLS, RING_SPREADS, RING_BURNS = 5, 18, 0.5, 3.0 -- metres; pieces; seconds
local WALL_FOOT = 0.7 -- metres from the middle of a piece of the ring down to the ground
local RIFT, PIECE, RIFT_EVERY, RIFT_GLOWS, RIFT_STAYS = 10, 1.2, 0.045, 6.0, 1.6 -- pieces; metres; seconds
local STEP_UP, STEP_DOWN = 1.1, 2.0 -- metres the ground may rise and fall from one piece to the next
local WET, WET_EVERY, DRY = 0.45, 0.2, 3.0 -- metres of water he can stand in; seconds between looks; until he burns again

local P = Powers.new({
    { id = "power1", name = "Fireball", wait = 0.45, cost = 0.06 },
    { id = "power2", name = "Fire jet", wait = 0.25, drain = 0.17 },
    { id = "power3", name = "Ring of fire", wait = 5, cost = 0.25 },
    { id = "ultimate", name = "Ember rift", wait = 12, cost = 0.5 },
})
Fire.powers = P

Sound.takes("korzan", { enter = 2, step = 4, throw = 3, blast = 3, jet = 2, gutter = 2, ring = 2, slam = 2, hiss = 2 })

local Stock = Props.new("KORZAN's fire", "korzan fire, build 1", "korzan", {
    { name = "spark", models = { "kz_spark_a" }, count = 14 }, { name = "flame", models = { "kz_spark_b" }, count = 20 },
    { name = "blaze", models = { "kz_spark_c" }, count = 16 }, { name = "jet1", models = { "kz_jet_heart_a", "kz_jet_a" }, count = 2 },
    { name = "jet2", models = { "kz_jet_heart_b", "kz_jet_b" }, count = 2 }, { name = "jet3", models = { "kz_jet_c" }, count = 1 },
    { name = "heart", models = { "kz_ball_heart" }, count = 4 }, { name = "ball", models = { "kz_ball" }, count = 4 },
    { name = "crack", models = { "kz_crack_a", "kz_crack_b" }, count = RIFT }, { name = "low", models = { "kz_wall_heart" }, count = WALLS },
    { name = "wall", models = { "kz_wall_a", "kz_wall_b" }, count = WALLS }, { name = "glass", models = { "kz_splinters_a", "kz_splinters_b" }, count = RIFT },
})
-- How a flame grows, and goes out.
local LITTLE, TAIL, BURST, SPOUT, SHORT = { "spark" }, { "flame", "spark" }, { "blaze", "flame", "spark" }, { "flame", "blaze", "blaze", "flame" }, { "flame", "blaze" }
local Flames = Sparks.new(Stock, 0.6, 1.5)

local age = 0
local clip = nil -- the last one he has played
local act = nil -- what he is about to do: { id, clip, t, due, dir }
local jet = nil -- { t, next, burns, clip }
local balls, ring, rift = {}, nil, nil
local flashes = {} -- lamps that go out: { at, range, power, t, life }
local wet, dry_for, look_in = false, 0, 0

local function random(from, to) return from + (to - from) * math.random() end
local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end
local function flash(at, range, power, life) table.insert(flashes, { at = at, range = range, power = power, t = 0, life = life }) end
local function steam(at, size) Fx.puff("exp_sht_steam", at, size, "exp_core") end
-- Whether nothing solid is between two places: fire does not go through walls.
local function open(a, b) return Game.ray(a, b) == nil end

-- Two directions square to `z`.
local function beside(z)
    local x = norm(cross(math.abs(z[3]) < 0.9 and UP or { 1, 0, 0 }, z))
    return x, cross(z, x)
end

-- Flames to all sides, away from what was hit.
local function splash(at, n, count, speed, life)
    for _ = 1, count do
        local v = norm({ random(-1, 1), random(-1, 1), random(-1, 1) })
        if dot(v, n) < 0 then v = add(v, n, -2 * dot(v, n)) end
        Flames.add(at, add({ 0, 0, 0 }, norm(add(v, n, 0.4)), speed * random(0.5, 1.2)), life * random(0.7, 1.3), BURST)
    end
end

-- Turns him to where he looks, once. Somebody who walks is only turned when the fire would go through his back.
local function face(ped, dir)
    Aim.face(ped, dir, len(Game.velocity(ped)) < 1.5 and math.rad(20) or math.rad(100))
end

-- The fireball ---------------------------------------------------------------------------------

local function throw(ped, at, hand)
    local from = hand or add(at, UP, 0.5)
    local target, dir = Aim.target(at, AIM)
    if target == nil then return end
    local way = sub(target, from)
    way = dot(way, dir) > 0.5 and norm(way) or dir
    table.insert(balls, { at = from, v = add({ 0, 0, 0 }, way, BALL_SPEED), t = 0, next = 0, heart = Stock.take("heart"), ball = Stock.take("ball") })
    Sound.play("korzan/throw", from)
    flash(from, 5, 14, 0.2)
end

local function blast(at, n)
    splash(at, n, 15, 8.5, 0.5)
    flash(at, 9, 60, 0.45)
    Fx.puff("debris_dust", at, 0.7)
    Fx.startle(at, 20)
    Sound.play("korzan/blast", at)
    for _, o in ipairs(Around.near(at, BLAST)) do
        if o.car or open(add(at, n, 0.1), o.at) then
            local k = 1 - 0.6 * o.far / BLAST
            local out = sub(o.at, at)
            Harm.hurt(o, (o.car and 0.36 or 0.45) * k)
            Harm.burn(o)
            Harm.throw(o, add(add({ 0, 0, 0 }, norm({ out[1], out[2], 1e-6 }), (o.car and 1.5 or 5) * k), UP, (o.car and 0.5 or 3) * k))
        end
    end
end

local function put_ball(b, dt)
    local z = norm(b.v)
    local x, y = beside(z)
    x = Gait.rotate(x, z, age * 11)
    y = cross(z, x)
    Stock.put(b.heart, b.at, x, y, z)
    Stock.put(b.ball, b.at, x, y, z)
    Fx.light(b.at, VIOLET, 8, 22)
    b.next = b.next - dt
    if b.next <= 0 then
        b.next = b.next + 0.035
        Flames.add(add(b.at, z, -0.3), add(add({ random(-0.7, 0.7), random(-0.7, 0.7), 0.3 }, b.v, 0.08), z, 1), 0.3, TAIL)
    end
end

-- Moves a ball. False when it is over.
local function fly(b, dt)
    b.t = b.t + dt
    b.v = add(b.v, UP, -2.5 * dt)
    local to = add(b.at, b.v, dt)
    local hit, n = Game.ray_cars(b.at, to)
    local victim, where = Around.on_way(b.at, hit or to, BALL_NEAR)
    if victim then hit, n = where, norm(add(norm(b.v), UP, -0.6)) n = { -n[1], -n[2], -n[3] } end
    if Game.water(hit or to, 2) then
        steam(hit or to, 1.0)
        Sound.play("korzan/hiss", hit or to)
        return false
    end
    if hit then
        blast(add(hit, n, 0.12), n)
        return false
    end
    b.at = to
    return b.t < BALL_LIFE
end

local function tick_balls(dt)
    for i = #balls, 1, -1 do
        local b = balls[i]
        if fly(b, dt) then
            put_ball(b, dt)
        else
            Stock.give(b.heart)
            Stock.give(b.ball)
            table.remove(balls, i)
        end
    end
end

-- The jet --------------------------------------------------------------------------------------

local function end_jet(ped, at)
    if jet == nil then return end
    for _, p in pairs(jet.pieces) do Stock.give(p) end
    jet = nil
    P.use("power2")
    Anim.stop(ped, JET_CLIP)
    Sound.hush()
    if at then Sound.play("korzan/gutter", at) end
end

local function begin_jet(ped)
    local _, dir = Aim.look()
    if dir == nil then return end
    face(ped, dir)
    clip = JET_CLIP
    Anim.play(ped, clip, 0.10, true)
    jet = { t = 0, next = 0, burns = 0, clip = JET_AGAIN, turned = 0, pieces = {} }
end

local function tick_jet(ped, dt, at, left, right)
    if not P.hold("power2", dt) then return end_jet(ped, at) end
    jet.t, jet.clip, jet.turned = jet.t + dt, jet.clip - dt, jet.turned + dt
    if jet.clip <= 0 then
        jet.clip = JET_AGAIN - JET_PHASE * 2.2
        Anim.play(ped, JET_CLIP, 0.15, true, JET_PHASE)
    end
    if jet.t < 0.12 then return end -- the hands are on the way up
    local hands = left and right and add(left, sub(right, left), 0.5) or add(at, UP, 0.4)
    local target, dir = Aim.target(at, 25)
    if target == nil then return end
    if jet.turned > 0.4 then
        jet.turned = 0
        face(ped, dir)
    end
    local way = sub(target, hands)
    way = dot(way, dir) > 1 and norm(way) or dir
    if not Sound.speaking() then Sound.speak("korzan/jet", hands) end
    Sound.follow(hands)
    local from = add(hands, way, 0.2)
    local hit, n = Game.ray_cars(from, add(from, way, JET))
    local reach = hit and len(sub(hit, from)) or JET
    local x, y = beside(way)
    for k, s in ipairs(SPOUTS) do
        for i = 1, k == 3 and 1 or 2 do
            local n = k * 2 + i
            if reach > s.ends - 0.5 and jet.t > 0.12 + s.ends / JET_SPEED then
                jet.pieces[n] = jet.pieces[n] or Stock.take(s.name)
                local r = Gait.rotate(x, way, age * s.turn * (i == 1 and 1 or -0.7))
                Stock.put(jet.pieces[n], add(from, way, s.at - 0.15 + 0.10 * math.sin(age * 31 + n)), r, cross(way, r), way)
            else
                Stock.give(jet.pieces[n])
                jet.pieces[n] = nil
            end
        end
    end
    local along = Game.velocity(ped)
    jet.next = jet.next - dt
    while jet.next <= 0 do
        jet.next = jet.next + JET_EVERY
        local v = add(add(add({ along[1] * 0.7, along[2] * 0.7, along[3] * 0.3 }, way, JET_SPEED * random(0.9, 1.1)), x, random(-1.7, 1.7)), y, random(-1.7, 1.7))
        -- The one that has been on its way for a part of this frame is that far already.
        Flames.add(add(from, v, math.min(-jet.next + JET_EVERY, dt) * 0.5), v, JET_LIFE * math.max(0.25, math.min(1, reach / JET)), reach < JET and SHORT or SPOUT)
    end
    Fx.light(add(from, way, 0.6), VIOLET, 7, 24 + 6 * math.sin(age * 23))
    Fx.light(add(from, way, math.max(0.8, reach * 0.65)), VIOLET, 10, 34 + 9 * math.sin(age * 19 + 1))
    if hit and math.random() < 14 * dt then splash(add(hit, n, 0.15), n, 1, 3.5, 0.35) end
    jet.burns = jet.burns - dt
    if jet.burns <= 0 then
        jet.burns = JET_BURNS
        for _, o in ipairs(Around.cone(from, way, reach, JET_WIDE)) do
            Harm.hurt(o, o.car and 0.06 or 0.07)
            Harm.burn(o)
        end
        Fx.startle(add(from, way, reach * 0.5), 15)
    end
end

-- The ring -------------------------------------------------------------------------------------

local function begin_ring(at)
    ring = { at = { at[1], at[2], at[3] - FEET }, t = 0, hit = {}, burns = 0, walls = {} }
    for i = 1, WALLS do
        local a = i / WALLS * 2 * math.pi
        local out = { math.cos(a), math.sin(a), 0 }
        -- Up to a wall, on the ground that is there; none over an edge or in the water.
        local middle = add(ring.at, UP, 0.9)
        local stop = Game.ray(middle, add(middle, out, RING + 0.4))
        local reach = stop and len(sub(stop, middle)) - 0.4 or RING
        local foot = add(ring.at, out, reach)
        local ground = reach > 0.8 and Game.ray(add(foot, UP, 1.6), add(foot, UP, -STEP_DOWN))
        if ground and Game.water(add(ground, UP, 0.1), 2) then
            steam(ground, 0.8)
            ground = nil
        end
        if ground then table.insert(ring.walls, { out = out, side = { -out[2], out[1], 0 }, reach = reach, z = ground[3], beat = random(0, 6), wall = Stock.take("wall"), low = Stock.take("low") }) end
    end
    Sound.play("korzan/ring", at)
    flash(at, 10, 70, 0.5)
    Fx.shake(0.4)
    Fx.puff("sp_interaction_ground_dust_med", ring.at, 1.2, "exp_core")
    Fx.startle(at, 25)
end

local function end_ring()
    if ring == nil then return end
    for _, w in ipairs(ring.walls) do
        Stock.give(w.wall)
        Stock.give(w.low)
    end
    ring = nil
end

local function tick_ring(dt)
    ring.t = ring.t + dt
    local t = ring.t
    if t > RING_SPREADS + RING_BURNS + 0.4 then return end_ring() end
    local spread = 1 - (1 - math.min(1, t / RING_SPREADS)) ^ 2
    local high = smooth(t / 0.25) * (1 - smooth((t - RING_SPREADS - RING_BURNS) / 0.4))
    for i, w in ipairs(ring.walls) do
        local r = 0.7 + (w.reach - 0.7) * spread
        local at = add(ring.at, w.out, r)
        at[3] = ring.at[3] + (w.z - ring.at[3]) * r / w.reach + WALL_FOOT - 1.5 * (1 - high) + 0.06 * math.sin(age * 13 + w.beat) - 0.05
        -- Turned round every now and then it is another flame.
        local function flicker(piece, rate, lean)
            local s = math.floor(age * rate + w.beat) % 2 == 0 and 1 or -1
            local z = norm(add(UP, w.out, lean + 0.10 * math.sin(age * 5 + w.beat)))
            local x = { w.side[1] * s, w.side[2] * s, 0 }
            Stock.put(piece, at, x, cross(z, x), z)
        end
        flicker(w.wall, 9, 0.25 * (1 - spread))
        flicker(w.low, 12, 0.25 * (1 - spread))
        if i % 5 == 1 then Fx.light(add(at, UP, 0.1), VIOLET, 8, (26 + 6 * math.sin(age * 17 + w.beat)) * high) end
    end
    local r = 0.7 + (RING - 0.7) * spread
    ring.burns = ring.burns - dt
    local again = ring.burns <= 0
    if again then ring.burns = 0.3 end
    if high < 0.5 and t > 1 then return end
    for _, o in ipairs(Around.near(add(ring.at, UP, 0.9), RING + 1.2)) do
        local out = sub(o.at, ring.at)
        out[3] = 0
        local far = len(out)
        if ring.hit[o.e] == nil and far < r + 0.6 and spread < 1 then
            ring.hit[o.e] = true
            if o.car or open(add(ring.at, UP, 0.9), o.at) then
                Harm.hurt(o, 0.32)
                Harm.burn(o)
                Harm.throw(o, add(add({ 0, 0, 0 }, norm({ out[1], out[2], 1e-6 }), o.car and 4 or 6.5), UP, o.car and 0.6 or 3.5))
            end
        elseif again and spread >= 1 and math.abs(far - RING) < 0.9 then
            Harm.hurt(o, 0.05)
            Harm.burn(o)
        end
    end
end

-- The rift -------------------------------------------------------------------------------------

local function begin_rift(at, dir)
    local way = norm({ dir[1], dir[2], 1e-6 })
    way[3] = 0
    rift = { t = 0, next = 0, at = add(add(at, UP, -FEET), way, 0.35), way = way, pieces = {}, hit = {} }
    Sound.play("korzan/slam", at)
    Fx.shake(1)
    Fx.puff("debris_dust", rift.at, 1.6)
    Fx.puff("sp_interaction_ground_dust_med", rift.at, 1.5, "exp_core")
    Fx.startle(at, 40)
    flash(add(rift.at, UP, 0.5), 11, 90, 0.5)
end

local function end_rift()
    if rift == nil then return end
    for _, p in ipairs(rift.pieces) do
        Stock.give(p.crack)
        Stock.give(p.glass)
    end
    rift = nil
end

-- The next piece of the rift. False when it cannot go on.
local function open_ground()
    local k = #rift.pieces
    local to = add(rift.at, rift.way, k == 0 and PIECE / 2 or PIECE)
    local over = add(rift.at, UP, STEP_UP)
    if not open(over, add(to, UP, STEP_UP)) then return false end
    local ground, n = Game.ray(add(to, UP, STEP_UP), add(to, UP, -STEP_DOWN))
    if ground == nil or n[3] < 0.5 then return false end
    if Game.water(add(ground, UP, 0.1), 2) then
        steam(ground, 1.4)
        Sound.play("korzan/hiss", ground)
        return false
    end
    -- Along the ground, a little to the left and to the right by turns.
    local y = norm(add(rift.way, cross(UP, rift.way), (k % 2 == 0 and 1 or -1) * random(0.03, 0.10)))
    y = norm(add(y, n, -dot(y, n)))
    table.insert(rift.pieces, { at = ground, t = 0, x = cross(y, n), y = y, z = n, beat = random(0, 6), crack = Stock.take("crack"), glass = Stock.take("glass") })
    rift.at = ground
    splash(ground, n, 2, 6, 0.4)
    if k % 3 == 0 then Fx.puff("debris_dust", ground, 1.0) end
    if k == 5 then Fx.shake(0.4) end
    for _, o in ipairs(Around.near(add(ground, UP, 0.8), 1.7)) do
        if not rift.hit[o.e] then
            rift.hit[o.e] = true
            Harm.hurt(o, 0.5)
            Harm.burn(o)
            Harm.throw(o, add(add({ 0, 0, 0 }, rift.way, o.car and 3 or 4), UP, o.car and 4 or 6.5))
        end
    end
    return true
end

local function tick_rift(dt)
    rift.t = rift.t + dt
    rift.next = rift.next - dt
    while rift.next <= 0 and not rift.done do
        rift.next = rift.next + RIFT_EVERY
        rift.done = not open_ground() or #rift.pieces >= RIFT
    end
    if rift.t > RIFT * RIFT_EVERY + RIFT_GLOWS + RIFT_STAYS then return end_rift() end
    for i, p in ipairs(rift.pieces) do
        p.t = p.t + dt
        local cold = p.t > RIFT_GLOWS
        local up = smooth(p.t / 0.12)
        local gone = smooth((p.t - RIFT_GLOWS - RIFT_STAYS + 0.8) / 0.8)
        Stock.put(p.glass, add(p.at, p.z, -0.5 * (1 - up) - 0.6 * gone), p.x, p.y, p.z)
        if cold then
            Stock.give(p.crack)
            p.crack = nil
        else
            Stock.put(p.crack, add(p.at, p.z, 0.02 - 0.12 * smooth((p.t - RIFT_GLOWS + 1.2) / 1.2)), p.x, p.y, p.z)
            local heat = (1 - 0.7 * p.t / RIFT_GLOWS) * up
            if i % 3 == 2 then Fx.light(add(p.at, p.z, 0.4), VIOLET, 6, (22 + 5 * math.sin(age * 9 + p.beat)) * heat) end
            if math.random() < 1.6 * heat * dt then Flames.add(add(p.at, p.y, random(-0.5, 0.5)), { random(-0.3, 0.3), random(-0.3, 0.3), 1.6 }, 0.7, TAIL) end
        end
    end
    -- Who walks into it burns.
    rift.burns = (rift.burns or 0.5) - dt
    if rift.burns > 0 or rift.t > RIFT_GLOWS then return end
    rift.burns = 0.4
    for _, p in ipairs(rift.pieces) do
        for _, o in ipairs(Around.near(add(p.at, UP, 0.8), 0.7)) do
            if not o.car then Harm.burn(o) end
        end
    end
end

-- All together ---------------------------------------------------------------------------------

local CLIPS = { "kz_throw", JET_CLIP, "kz_ring", "kz_slam" }

-- What he starts, how long he takes for it, and whether he can walk meanwhile.
local STARTS = {
    power1 = { clip = "kz_throw", due = 0.20, over = 0.30, upper = true },
    power3 = { clip = "kz_ring", due = 0.30, over = 0.55, upper = true },
    ultimate = { clip = "kz_slam", due = 0.52, over = 1.0, upper = false },
}

-- Lets go of what he was about to do.
local function forget()
    if act then
        Stock.give(act.heart)
        Stock.give(act.ball)
    end
    act = nil
end

local function begin(ped, id)
    local s = STARTS[id]
    local _, dir = Aim.look()
    if dir == nil then return end
    P.use(id)
    if id ~= "power3" then face(ped, dir) end
    clip = s.clip
    Anim.play(ped, clip, 0.06, s.upper)
    act = { id = id, t = 0, dir = dir }
end

local function tick_act(ped, dt, at, hand)
    local s = STARTS[act.id]
    act.t = act.t + dt
    if act.t >= s.due and not act.done then
        act.done = true
        Stock.give(act.heart)
        Stock.give(act.ball)
        act.heart, act.ball = nil, nil
        if act.id == "power1" then throw(ped, at, hand)
        elseif act.id == "power3" then
            end_ring()
            begin_ring(at)
        else
            end_rift()
            begin_rift(at, act.dir)
        end
    elseif not act.done and hand then
        Fx.light(hand, VIOLET, 5, 26 * act.t / s.due) -- it gathers
        if act.id == "power1" then
            act.heart, act.ball = act.heart or Stock.take("heart"), act.ball or Stock.take("ball")
            local x, y = beside(act.dir)
            for _, piece in ipairs({ act.ball or 0, act.heart or 0 }) do
                if piece > 0 then Stock.put(piece, add(hand, UP, 0.12), x, y, act.dir) end
            end
        end
    end
    if act.t >= s.over then forget() end
end

local function look_at_water(ped, dt, at)
    look_in = look_in - dt
    if look_in > 0 then return end
    look_in = WET_EVERY
    if Game.water(add(at, UP, WET - FEET), 2) then
        if not wet then
            wet = true
            forget()
            end_jet(ped)
            Sound.play("korzan/hiss", at)
            for k = 1, 3 do steam(add(at, UP, 0.5 * k - 0.9), 1.2) end
            Game.log("in the water: the fire is out")
        elseif dry_for > 0 or math.random() < 0.25 then
            steam(add(at, UP, 0.1), 0.7)
        end
        dry_for = 0
    elseif wet then
        dry_for = dry_for + WET_EVERY
        if dry_for >= DRY then
            wet = false
            Sound.play("korzan/enter", at)
        end
    end
end

-- Whether the water has put him out.
function Fire.out() return wet end

function Fire.want(at)
    Stock.want(at)
    for _, name in ipairs(CLIPS) do Anim.want(name) end
end

-- Every frame while he is KORZAN. `keys`: lib/keys.luau, or Keys.NONE. `body`: his costume. Returns what the
-- player is to be told, or nil.
function Fire.tick(ped, dt, keys, body)
    local at = Game.coords(ped)
    if at == nil then return nil end
    age = age + dt
    Stock.ready(dt)
    look_at_water(ped, dt, at)
    P.tick(dt)
    local word = nil
    local falls = Game.limp(ped) or Game.riding(ped)
    for _, id in ipairs({ "ultimate", "power3", "power1", "power2" }) do
        local down = keys.pressed[id] or (id == "power1" or id == "power2") and keys.held(id)
        if down and act == nil and jet == nil and not falls then
            local can, why = P.can(id)
            if wet then can, why = false, "The water has put out his fire" end
            if can and id == "ultimate" and Game.airborne(ped) then can = false end
            if not can then
                if keys.pressed[id] then word = why end
            elseif id == "power2" then
                begin_jet(ped)
            else
                begin(ped, id)
            end
        end
    end
    if jet and (falls or not keys.held("power2")) then end_jet(ped, at) end
    Around.tick(dt, act ~= nil or jet ~= nil or #balls > 0 or ring ~= nil or rift ~= nil)
    Harm.tick(dt)
    if falls then forget() end
    if act then tick_act(ped, dt, at, body.grip("R")) end
    if jet then tick_jet(ped, dt, at, body.grip("L"), body.grip("R")) end
    tick_balls(dt)
    if ring then tick_ring(dt) end
    if rift then tick_rift(dt) end
    Flames.tick(dt)
    for i = #flashes, 1, -1 do
        local f = flashes[i]
        f.t = f.t + dt
        if f.t >= f.life then table.remove(flashes, i) else Fx.light(f.at, VIOLET, f.range, f.power * (1 - f.t / f.life) ^ 2) end
    end
    if not Game.riding(ped) then
        for _, foot in ipairs(body.steps()) do
            Sound.play("korzan/step", foot, 0.7)
            if not wet then Flames.add(add(foot, UP, 0.12), { random(-0.3, 0.3), random(-0.3, 0.3), 0.9 }, 0.3, LITTLE) end
        end
    end
    return word
end

function Fire.start()
    P.reset()
    wet, dry_for, look_in = false, 0, 0
end

-- Everything goes out at once.
function Fire.stop(ped)
    if clip and ped then Anim.stop(ped, clip) end
    if jet then Sound.hush() end
    clip, act, jet, ring, rift = nil, nil, nil, nil, nil
    balls, flashes = {}, {}
    Flames.clear()
    Harm.clear()
    Around.tick(0, false)
    Stock.empty()
    Stock.remove()
    Stock.retry()
end

function Fire.care(dt) Stock.tick(dt) end
function Fire.unload() Stock.unload() end

return Fire
