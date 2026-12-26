-- What JEODON can do: a rain of splinters, a blade that is a sword or an axe, a shield that sends bullets back, a wall
-- of crystal and a ring of it round him. model/jeodon.py makes the crystals, model/moves.py the clips,
-- sounds/spec.py the sounds.
-- Call from vise.on_tick only, Crystal.powers.hud from vise.ui.on_hud.

local Aim = require("@/aim")
local Anim = require("@/anim")
local Around = require("@/around")
local Barrier = require("@/barrier")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Growth = require("@/growth")
local Guns = require("@/guns")
local Harm = require("@/harm")
local Keys = require("@/keys")
local Powers = require("@/powers")
local Props = require("@/props")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local add, sub, dot, len, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Crystal = {}

local UP = { 0, 0, 1 }
local HONEY = { 255, 170, 70 }
local FEET = 1.0 -- the player's origin above the soles, metres
local BLADE = { sword = 1.10, axe = 0.85 } -- metres from the elbow to the end of it

local RAIN, DROPS, DROP_EVERY = 45, 12, 0.016 -- metres it reaches; splinters; seconds between two of them
local RAIN_WIDE, RAIN_NEAR = 1.4, 0.75 -- metres it is spread to each side; metres a splinter may miss somebody by
local DEEP = 60 -- metres the ground may be under the place in the air he looks at
local STUCK = 1.4 -- seconds a splinter stays in the ground
local REACH, SWEEP = 2.9, 2.3 -- metres the sword reaches, and to the side at its end
local CHOP_AT, CHOP_WIDE = 1.6, 2.4 -- metres ahead of him the axe comes down; metres its blow reaches
local PANE, SHIELD_AT, SHIELD_HIGH = 0.30, 1.05, 0.42 -- metres: a pane; from him to the shield; its middle over his
local COVERS = math.rad(80) -- the shield stops what comes from this far to the side
local RICOCHET = 75 -- metres a second
local WALL_AT, WALL_HALF, WALL_STAYS, PIECES, PIECE = 2.7, 2.05, 12, 6, 0.68 -- metres; seconds
local WALL_HIGH = 2.7 -- metres, as high as the model
local STEP_UP, STEP_DOWN = 1.4, 2.0 -- metres the ground may rise and fall round him
local RINGS = { -- metres from him; crystals; how high; seconds after the first
    { far = 1.7, count = 8, group = "spike_a", high = 1.25, delay = 0 }, { far = 3.2, count = 13, group = "spike_b", high = 1.60, delay = 0.09 },
    { far = 4.9, count = 18, group = "spike_c", high = 2.05, delay = 0.19 },
}
local LONG = { spike_a = 1.50, spike_b = 1.90, spike_c = 2.40 } -- metres, the models
local SLIDES = 0.45 -- metres a new blade comes out of the arm

local P = Powers.new({
    { id = "power1", name = "Splinters", wait = 0.6, cost = 0.05 },
    { id = "power2", name = "Shield", wait = 0.3, drain = 0.07 },
    { id = "power3", name = "Crystal wall", wait = 8, cost = 0.25 },
    { id = "ultimate", name = "Crystal ring", wait = 12, cost = 0.5 },
    { id = "dive", name = "Sword or axe", wait = 0.6 },
})
Crystal.powers = P
local FIRST = P.list[1] -- what it does depends on the blade
local WITH = { sword = { name = "Splinters", wait = 0.6 }, axe = { name = "Axe", wait = 0.85 } }

Sound.takes("jeodon", { enter = 2, crack = 2, step = 4, rain = 3, shatter = 3, swing = 3, hit = 3, chop = 2, change = 2, shield = 2, ping = 3, drop = 2, wall = 2, crash = 2, crumble = 2, ring = 2 })

local Stock = Props.new("JEODON's crystals", "jeodon crystals, build 1", "jeodon", {
    { name = "glint", models = { "jd_glint" }, count = 8 }, { name = "ricochet", models = { "jd_glint_long" }, count = 5 },
    { name = "stone", models = { "jd_chip_a" }, count = 10 }, { name = "chip", models = { "jd_chip_b", "jd_chip_c" }, count = 18 },
    { name = "splinter", models = { "jd_splinter_a", "jd_splinter_a", "jd_splinter_b" }, count = 30 }, { name = "rim", models = { "jd_pane_rim" }, count = 7 },
    { name = "pane", models = { "jd_pane" }, count = 7 }, { name = "spike_a", models = { "jd_spike_a" }, count = 14 }, { name = "spike_b", models = { "jd_spike_b" }, count = 13 },
    { name = "spike_c", models = { "jd_spike_c" }, count = 18 }, { name = "wall", models = { "jd_wall_a", "jd_wall_b", "jd_wall_c" }, count = 2 * PIECES },
})
local Chips = Sparks.new(Stock, 0.3, -14)
local Spikes = Growth.new(Stock)

local age = 0
local clip = nil -- the last one he has played
local act = nil -- what he is about to do: { id, what, t, dir }
local blade, slid, other_hand = "sword", 0, false -- what the arm ends in; metres it is still inside; which cut is next
local glow, glows = 0, 0 -- 0 to 1: how much the cracks glow; seconds until that fades
local shield = nil -- { t, dir, clip, turned, panes, kick }
local volleys, wall, returned = {}, nil, {}
local flashes = {} -- lamps that go out: { at, range, power, t, life }

local function random(from, to) return from + (to - from) * math.random() end
local function flash(at, range, power, life) table.insert(flashes, { at = at, range = range, power = power, t = 0, life = life }) end
local function level(v) return norm({ v[1], v[2], 1e-6 }) end
local function shine(much, seconds) glow, glows = math.max(glow, much), math.max(glows, seconds) end
local function open(a, b) return Game.ray(a, b) == nil end

-- The ground under a place, and which way it looks; nil when there is none he could reach, or water over it.
local function ground(p)
    local hit, n = Game.ray(add(p, UP, STEP_UP), add(p, UP, -STEP_DOWN))
    if hit == nil or n[3] < 0.5 or Game.water(add(hit, UP, 0.1), 2) then return nil end
    return hit, n
end

-- Chips to all sides, away from what was hit; every third one glows.
local function shatter(at, n, count, speed, group)
    for i = 1, count do
        local v = norm(add({ random(-1, 1), random(-1, 1), random(-0.2, 1) }, n, 0.8))
        Chips.add(at, add({ 0, 0, 0 }, v, speed * random(0.5, 1.3)), random(0.35, 0.7), { group or i % 3 == 0 and "glint" or "chip" })
    end
end

local function face(ped, dir)
    Aim.face(ped, dir, len(Game.velocity(ped)) < 1.5 and math.rad(20) or math.rad(100))
end

local function away(o, from, out, up)
    local d = level(sub(o.at, from))
    return { d[1] * out, d[2] * out, up }
end

-- The rain -------------------------------------------------------------------------------------

-- Where something that comes along `dir` stays near a place: the ground, or a wall. Nil in the air.
local function land(p, dir) return ground(p) or Game.ray(add(p, dir, -1.5), add(p, dir, 1.5)), nil end

local function begin_rain(at, tip)
    local from = tip or add(at, UP, 0.8)
    local target, dir = Aim.target(at, RAIN)
    if target == nil then return end
    -- He looks into the air: they come down under that place.
    if land(target, dir) == nil then target = Game.ray(target, add(target, UP, -DEEP)) or target end
    local far = len(sub(target, from))
    local top = Game.ray(from, add(from, UP, 8))
    local room = top and top[3] - from[3] - 0.3 or 8
    table.insert(volleys, { from = from, target = target, look = dir, dir = level(dir), far = far, lift = math.max(0, math.min(0.6 + 0.10 * far, room)), left = DROPS, next = 0, drops = {}, hits = {}, heard = 0 })
    Sound.play("jeodon/rain", from)
    flash(from, 6, 26, 0.2)
end

-- One more splinter on its way.
local function let_go(v)
    v.left = v.left - 1
    local a, r = random(0, 2 * math.pi), RAIN_WIDE * math.sqrt(math.random()) * math.min(1, 0.4 + v.far / 20)
    local to = add(v.target, { math.cos(a), math.sin(a), 0 }, r)
    local rest = ground(to) or land(add(to, UP, random(-0.7, 0.7)), v.look)
    table.insert(v.drops, { to = rest or to, free = rest == nil, from = add(v.from, { random(-1, 1), random(-1, 1), random(-1, 1) }, 0.12), t = 0, life = 0.26 + v.far / 52 + random(0, 0.08), lift = v.lift * random(0.8, 1.15), piece = Stock.take("splinter"), at = v.from })
end

local function struck(v, o, z)
    v.hits[o.e] = (v.hits[o.e] or 0) + 1
    Harm.hurt(o, o.car and 0.030 or 0.08)
    if v.hits[o.e] == 2 then Harm.throw(o, add({ 0, 0, 0 }, v.dir, o.car and 0.6 or 2.5)) end
    shatter(add(o.at, z, -0.3), { -z[1], -z[2], -z[3] }, 2, 3.5)
end

-- Moves a splinter. False when nothing is left of it.
local function fall(v, d, dt)
    d.t = d.t + dt
    if d.stuck then
        local sunk = math.max(0, (d.t - d.stuck) / 0.3)
        if sunk >= 1 then return false end
        Stock.put(d.piece, add(d.to, d.z, 0.55 * sunk - 0.06), d.x, d.y, d.z)
        return true
    end
    local k = math.min(1, d.t / d.life)
    local now = add(add(d.from, sub(d.to, d.from), k), UP, d.lift * 4 * k * (1 - k))
    local way = add(sub(d.to, d.from), UP, d.lift * 4 * (1 - 2 * k))
    d.z = norm(way)
    d.x = norm(cross(math.abs(d.z[3]) < 0.9 and UP or { 1, 0, 0 }, d.z))
    d.y = cross(d.z, d.x)
    local o = Around.on_way(d.at, now, RAIN_NEAR)
    if o then
        struck(v, o, d.z)
        return false
    end
    d.at = now
    if k >= 1 and d.free then return false end
    if k >= 1 then
        d.stuck = d.t + STUCK * random(0.7, 1.2)
        shatter(d.to, UP, 1, 3)
        if v.heard < 3 then
            v.heard = v.heard + 1
            Sound.play("jeodon/shatter", d.to, 0.8)
            Fx.puff("debris_dust", d.to, 0.35)
        end
        if v.heard == 1 then
            flash(add(d.to, UP, 0.5), 7, 34, 0.35)
            Fx.startle(d.to, 18)
        end
    end
    Stock.put(d.piece, now, d.x, d.y, d.z)
    return true
end

local function tick_rain(dt)
    for i = #volleys, 1, -1 do
        local v = volleys[i]
        v.next = v.next - dt
        while v.next <= 0 and v.left > 0 do
            v.next = v.next + DROP_EVERY
            let_go(v)
        end
        for k = #v.drops, 1, -1 do
            if not fall(v, v.drops[k], dt) then
                Stock.give(v.drops[k].piece)
                table.remove(v.drops, k)
            end
        end
        if v.left == 0 and #v.drops == 0 then table.remove(volleys, i) end
    end
end

-- The blade ------------------------------------------------------------------------------------

-- Everybody the sword would reach.
local function in_reach(at, dir) return Around.cone(add(at, UP, 0.1), level(dir), REACH, SWEEP) end

local function cut(at, dir)
    local way = level(dir)
    local side = { way[2] * (other_hand and 1 or -1), -way[1] * (other_hand and 1 or -1), 0 }
    local any = false
    for _, o in ipairs(in_reach(at, dir)) do
        if o.car or open(add(at, UP, 0.3), o.at) then
            any = true
            Harm.hurt(o, o.car and 0.12 or 0.45)
            Harm.throw(o, add(add(add({ 0, 0, 0 }, way, o.car and 1.2 or 3.5), side, o.car and 0.4 or 2), UP, o.car and 0.2 or 2))
            shatter(add(o.at, way, o.car and -1.2 or -0.2), { -way[1], -way[2], 0.4 }, 5, 4.5)
        end
    end
    if any then
        Sound.play("jeodon/hit", add(at, way, 1.5))
        flash(add(at, way, 1.5), 5, 30, 0.2)
        Fx.shake(0.2)
    end
end

-- Crystals out of the ground; `out`: how far they lean, radians, that way.
local function spike(group, at, n, way, lean, high, delay, stays, born)
    local z = norm(add({ n[1] * math.cos(lean), n[2] * math.cos(lean), n[3] * math.cos(lean) }, way, math.sin(lean)))
    local x = rotate(norm(cross(way, z)), z, random(0, 6.28))
    return Spikes.add({ group = group, at = at, x = x, y = cross(z, x), z = z, high = high, low = high - LONG[group] / 2, delay = delay, rise = 0.11, stays = stays, sinks = 0.4, born = born })
end

local function chop(at, dir)
    local way = level(dir)
    local stop = Game.ray(add(at, UP, 0.3), add(add(at, UP, 0.3), way, CHOP_AT + 0.3))
    local to = add(at, way, stop and math.max(0.4, len(sub(stop, at)) - 0.4) or CHOP_AT)
    local foot, n = ground(add(to, UP, -FEET))
    Sound.play("jeodon/chop", to)
    Fx.shake(0.6)
    if foot then
        for k = -1, 1 do
            local side = rotate(way, UP, k * 0.7)
            spike("spike_a", add(foot, side, k == 0 and 0.55 or 0.40), n, side, 0.45, 0.75, 0.02, 0.7)
        end
        shatter(add(foot, UP, 0.2), UP, 7, 5.5)
        shatter(add(foot, UP, 0.1), UP, 4, 4.5, "stone")
        Fx.puff("debris_dust", foot, 1.2)
        Fx.puff("mtl_exp_concrete", foot, 0.5, "exp_core")
    end
    flash(to, 7, 50, 0.3)
    Fx.startle(to, 25)
    for _, o in ipairs(Around.near(to, CHOP_WIDE)) do
        if o.car or open(add(at, UP, 0.3), o.at) then
            Harm.hurt(o, o.car and 0.34 or 0.85)
            Harm.throw(o, add(away(o, at, o.car and 3.5 or 6, o.car and 1.5 or 4), way, 1))
        end
    end
end

-- The sword goes, the axe comes, or the other way round.
local function change_blade(fore)
    blade = blade == "sword" and "axe" or "sword"
    slid = SLIDES
    FIRST.name, FIRST.wait = WITH[blade].name, WITH[blade].wait
    if fore == nil then return end
    for k = 1, 3 do shatter(add(fore.at, fore.y, 0.25 + 0.22 * k), UP, 4, 2.6) end
    flash(add(fore.at, fore.y, 0.6), 5, 40, 0.3)
    Sound.play("jeodon/change", fore.at)
end

-- The shield -----------------------------------------------------------------------------------

-- Where the panes are: one in the middle, six round it, bent back a little.
local SEATS = { { 0, 0, 0 } }
for k = 0, 5 do table.insert(SEATS, { math.cos(k * math.pi / 3) * PANE * 1.76, math.sin(k * math.pi / 3) * PANE * 1.76, 1 }) end

local function begin_shield(ped)
    local _, dir = Aim.look()
    if dir == nil then return end
    face(ped, dir)
    clip = "jd_guard"
    Anim.play(ped, clip, 0.10, true)
    shield = { t = 0, dir = level(dir), clip = 1.75, turned = 0, panes = {}, kick = {} }
    Sound.play("jeodon/shield", Game.coords(ped) or { 0, 0, 0 })
    shine(0.3, 0.2)
end

local function end_shield(ped)
    if shield == nil then return end
    for _, p in pairs(shield.panes) do
        if p.at then shatter(p.at, shield.dir, 2, 2.5) end
        Stock.give(p.pane)
        Stock.give(p.rim)
    end
    if shield.middle then Sound.play("jeodon/drop", shield.middle) end
    shield = nil
    P.use("power2")
    if ped then Anim.stop(ped, "jd_guard") end
end

local function tick_shield(ped, dt, at, hand)
    if not P.hold("power2", dt) then return end_shield(ped) end
    local s = shield
    s.t, s.clip, s.turned = s.t + dt, s.clip - dt, s.turned + dt
    if s.clip <= 0 then
        s.clip = 1.60
        Anim.play(ped, "jd_guard", 0.15, true, 0.15 / 2.2)
    end
    local _, dir = Aim.look()
    if dir then
        s.dir = level(add(s.dir, sub(level(dir), s.dir), 1 - math.exp(-14 * dt)))
        if s.turned > 0.4 then
            s.turned = 0
            face(ped, dir)
        end
    end
    local right = { s.dir[2], -s.dir[1], 0 }
    s.middle = add(add(at, s.dir, SHIELD_AT), UP, SHIELD_HIGH)
    local from = hand or s.middle
    for i, seat in ipairs(SEATS) do
        local k = math.max(0, math.min(1, (s.t - 0.08 - 0.035 * i) / 0.13))
        if k > 0 then
            local p = s.panes[i] or { pane = Stock.take("pane"), rim = Stock.take("rim") }
            s.panes[i] = p
            s.kick[i] = (s.kick[i] or 0) * math.exp(-11 * dt)
            local out = norm(add({ right[1] * seat[1], right[2] * seat[1], seat[2] }, s.dir, 1e-4))
            local y = seat[3] == 0 and s.dir or norm(add(s.dir, out, 0.36))
            local to = add(add(add(s.middle, right, seat[1]), UP, seat[2]), s.dir, -0.11 * seat[3] - 0.10 * s.kick[i] + 0.012 * math.sin(age * 2.6 + i * 1.9))
            p.at = add(from, sub(to, from), 1 - (1 - k) ^ 2)
            local x = norm(cross(y, UP))
            x = rotate(x, y, (1 - k) * 3)
            local z = cross(x, y)
            Stock.put(p.pane, p.at, x, y, z)
            Stock.put(p.rim, p.at, x, y, z)
        end
    end
    Fx.light(add(s.middle, s.dir, 0.4), HONEY, 6, 16 + 3 * math.sin(age * 5))
end

-- What comes from ahead is stopped by the shield, and what comes through the wall by that.
local function cover(at) return function(o)
    if shield and shield.middle then
        local d = level(sub(o.at, at))
        if dot(d, shield.dir) > math.cos(COVERS) then return add(add(shield.middle, d, 0.1), UP, random(-0.25, 0.25)) end
    end
    if wall then return Barrier.between(wall.line, add(o.at, UP, 0.5), add(at, UP, 0.3)) end
    return nil
end end

-- A bullet: off the shield it goes back to where it came from, the wall only swallows it.
local function stopped(o, place)
    local back = norm(sub(o.at, place))
    shatter(place, back, 3, 4)
    flash(place, 5, 45, 0.15)
    Sound.play("jeodon/ping", place)
    if shield == nil then return end
    local best, near = 1, math.huge
    for i, p in pairs(shield.panes) do
        local far = p.at and len(sub(p.at, place)) or math.huge
        if far < near then best, near = i, far end
    end
    shield.kick[best] = 1
    table.insert(returned, { o = o, at = place, piece = Stock.take("ricochet") })
end

local function tick_returned(dt)
    for i = #returned, 1, -1 do
        local r = returned[i]
        local to = Game.exists(r.o.e) and Game.coords(r.o.e)
        local d = to and sub(add(to, UP, 0.2), r.at)
        if not d or len(d) <= RICOCHET * dt + 0.3 then
            if d then
                Harm.hurt(r.o, 0.34)
                Harm.throw(r.o, add(add({ 0, 0, 0 }, norm(d), 3), UP, 1.5))
                shatter(to, { -d[1], -d[2], 0 }, 3, 3)
            end
            Stock.give(r.piece)
            table.remove(returned, i)
        else
            local z = norm(d)
            r.at = add(r.at, z, RICOCHET * dt)
            local x = norm(cross(math.abs(z[3]) < 0.9 and UP or { 1, 0, 0 }, z))
            Stock.put(r.piece, r.at, x, cross(z, x), z)
            Fx.light(r.at, HONEY, 4, 14)
        end
    end
end

-- The wall -------------------------------------------------------------------------------------

local function end_wall()
    if wall == nil then return end
    for _, g in ipairs(wall.pieces) do
        if not g.gone then
            Spikes.fell(g)
            shatter(add(g.at, UP, 1.2), UP, 3, 2.5)
        end
    end
    Sound.play("jeodon/crumble", wall.line.at)
    wall = nil
end

-- Returns why there cannot be one, or nil.
local function begin_wall(at, dir)
    local way = level(dir)
    local side = { way[2], -way[1], 0 }
    local middle = add(add(at, UP, -FEET), way, WALL_AT)
    local eye = add(at, UP, 0.4)
    local pieces = {}
    for i = 1, PIECES do
        local off = (i - (PIECES + 1) / 2) * PIECE
        local p = add(middle, side, off)
        local foot = open(eye, add(p, UP, FEET + 0.4)) and ground(p)
        if foot then
            local s = math.random() < 0.5 and 1 or -1 -- the same crystal, turned round, is another one
            local tilt = norm(add(UP, side, 0.05 * off))
            local x = norm(cross({ way[1] * s, way[2] * s, 0 }, tilt))
            local high = WALL_HIGH * (1 - 0.10 * math.abs(off))
            table.insert(pieces, { group = "wall", at = foot, x = x, y = cross(tilt, x), z = tilt, high = high, low = high - WALL_HIGH / 2, delay = 0.045 * math.abs(i - (PIECES + 1) / 2), rise = 0.17, stays = WALL_STAYS, sinks = 0.6 })
        end
    end
    if #pieces < 2 then return "No room for a wall here" end
    end_wall()
    local foot = pieces[math.ceil(#pieces / 2)].at
    wall = { t = 0, pieces = pieces, line = Barrier.new({ middle[1], middle[2], foot[3] }, way, side, WALL_HALF, WALL_HIGH, 0.25) }
    for _, g in ipairs(pieces) do
        g.born = function()
            Fx.puff("debris_dust", g.at, 0.9)
            shatter(add(g.at, UP, 0.3), UP, 2, 4, "stone")
        end
        Spikes.add(g)
    end
    -- Whoever stands there goes up with it.
    for _, o in ipairs(Around.near(add(wall.line.at, UP, 0.9), WALL_HALF + 1.2)) do
        local d = sub(o.at, wall.line.at)
        local far = dot(d, way)
        if math.abs(far) < (o.car and 2.6 or 0.9) and math.abs(dot(d, side)) < WALL_HALF + (o.car and 1.5 or 0.3) then
            local s = far < 0 and -1 or 1
            Harm.hurt(o, o.car and 0.10 or 0.18)
            Harm.throw(o, add(add({ 0, 0, 0 }, way, s * (o.car and 3 or 4)), UP, o.car and 4 or 5.5))
        end
    end
    Sound.play("jeodon/wall", wall.line.at)
    Fx.shake(0.6)
    Fx.startle(wall.line.at, 30)
    flash(add(wall.line.at, UP, 1), 9, 60, 0.5)
    shine(0.45, 0.3)
    return nil
end

local function crash(o, speed)
    Harm.hurt(o, speed / 45)
    local place = add(o.at, norm(sub(add(wall.line.at, UP, 0.6), o.at)), 1.6)
    shatter(place, UP, 8, 5)
    Fx.puff("col_bang_metal", place, 1.0)
    Fx.shake(math.min(1, speed / 20))
    flash(place, 7, 40, 0.3)
    Sound.play("jeodon/crash", place)
end

local function tick_wall(dt)
    wall.t = wall.t + dt
    if wall.t > WALL_STAYS then return end_wall() end
    if wall.t > 0.2 then Barrier.tick(wall.line, dt, crash) end
    if wall.t > 0.1 then Fx.light(add(wall.line.at, UP, 1.0), HONEY, 6, 12 + 2 * math.sin(age * 3)) end
end

-- The ring -------------------------------------------------------------------------------------

local ring = nil -- { at, t, next, hit }

local function begin_ring(at)
    ring = { at = add(at, UP, -FEET), t = 0, next = 1, hit = {} }
    Sound.play("jeodon/ring", at)
    Fx.shake(1)
    Fx.puff("debris_dust", ring.at, 1.6)
    Fx.startle(at, 40)
    flash(at, 11, 90, 0.5)
    shine(0.8, 0.7)
end

local function tick_ring(dt)
    ring.t = ring.t + dt
    while RINGS[ring.next] and ring.t >= RINGS[ring.next].delay do
        local r = RINGS[ring.next]
        local turned = random(0, 6.28)
        for i = 1, r.count do
            local a = turned + (i + random(-0.2, 0.2)) / r.count * 2 * math.pi
            local out = { math.cos(a), math.sin(a), 0 }
            local far = r.far * random(0.92, 1.08)
            local middle = add(ring.at, UP, 0.9)
            local foot, n = nil, nil
            if open(middle, add(middle, out, far + 0.3)) then foot, n = ground(add(ring.at, out, far)) end
            if foot then
                spike(r.group, foot, n, out, random(0.30, 0.62), r.high * random(0.75, 1.1), random(0, 0.05), random(1.1, 1.5), i % 5 == 1 and function()
                    Fx.puff("debris_dust", foot, 0.9)
                    shatter(add(foot, UP, 0.4), out, 2, 5)
                end or nil)
            end
        end
        for _, o in ipairs(Around.near(add(ring.at, UP, 0.9), r.far + 0.9)) do
            if not ring.hit[o.e] and (o.car or open(add(ring.at, UP, 0.9), o.at)) then
                ring.hit[o.e] = true
                Harm.hurt(o, o.car and 0.45 or 0.55)
                Harm.throw(o, away(o, ring.at, o.car and 3.5 or 6, o.car and 4 or 6))
            end
        end
        for k = 0, 2 do flash(add(add(ring.at, { math.cos(k * 2.1), math.sin(k * 2.1), 0 }, r.far), UP, 0.8), 7, 34, 1.1) end
        ring.next = ring.next + 1
    end
    if RINGS[ring.next] == nil then ring = nil end
end

-- All together ---------------------------------------------------------------------------------

local CLIPS = { "jd_rain", "jd_cut_r", "jd_cut_l", "jd_chop", "jd_change", "jd_guard", "jd_wall", "jd_ring" }

-- What he starts, how long he takes for it, and whether he can walk meanwhile.
local STARTS = {
    rain = { clip = "jd_rain", due = 0.17, over = 0.34, upper = true },
    cut = { clip = "jd_cut_r", due = 0.13, over = 0.30, upper = true },
    chop = { clip = "jd_chop", due = 0.29, over = 0.60, upper = true },
    dive = { clip = "jd_change", due = 0.15, over = 0.35, upper = true },
    power3 = { clip = "jd_wall", due = 0.24, over = 0.50, upper = true },
    ultimate = { clip = "jd_ring", due = 0.44, over = 0.95, upper = false },
}

local function begin(ped, id, at)
    local _, dir = Aim.look()
    if dir == nil then return end
    local what = id
    if id == "power1" then what = blade == "axe" and "chop" or #in_reach(at, dir) > 0 and "cut" or "rain" end
    local s = STARTS[what]
    P.use(id)
    if id ~= "dive" and id ~= "ultimate" then face(ped, dir) end
    clip = s.clip
    if what == "cut" then
        other_hand = not other_hand
        clip = other_hand and "jd_cut_r" or "jd_cut_l"
    end
    if what == "cut" or what == "chop" then Sound.play("jeodon/swing", at, what == "chop" and 1.2 or 1) end
    Anim.play(ped, clip, 0.06, s.upper)
    act = { id = id, what = what, t = 0, dir = dir }
end

-- Returns what the player is to be told, or nil.
local function tick_act(dt, at, fore)
    local s, word = STARTS[act.what], nil
    act.t = act.t + dt
    local tip = fore and add(fore.at, fore.y, BLADE[blade])
    if act.t >= s.due and not act.done then
        act.done = true
        if act.what == "rain" then begin_rain(at, tip)
        elseif act.what == "cut" then cut(at, act.dir)
        elseif act.what == "chop" then chop(at, act.dir)
        elseif act.what == "dive" then change_blade(fore)
        elseif act.what == "power3" then word = begin_wall(at, act.dir)
        else begin_ring(at) end
    elseif tip and not act.done then
        Fx.light(tip, HONEY, 5, 26 * act.t / s.due) -- it gathers
    end
    if act.t >= s.over then act = nil end
    return word
end

-- What the arm ends in, and how many metres of it are still inside.
function Crystal.arm() return blade, slid end

-- How much the cracks in him glow, 0 to 1.
function Crystal.glow() return glow end

function Crystal.want(at)
    Stock.want(at)
    for _, name in ipairs(CLIPS) do Anim.want(name) end
end

-- He has come out of the shell: the stone cracks, and what is inside shines.
function Crystal.enter(ped, long)
    local at = Game.coords(ped)
    if at == nil then return end
    shine(1, long and 1.0 or 0.35)
    Sound.play("jeodon/crack", at)
    flash(add(at, UP, 0.4), 9, 70, long and 1.0 or 0.5)
    for k = 1, 3 do Fx.puff("debris_dust", add(at, UP, 0.5 * k - 0.9), 0.6) end
    shatter(add(at, UP, 0.4), UP, 10, 4, "stone")
end

-- Every frame while he is JEODON. `keys`: lib/keys.luau, or Keys.NONE. `body`: his costume. Returns what the player
-- is to be told, or nil.
function Crystal.tick(ped, dt, keys, body)
    local at = Game.coords(ped)
    if at == nil then return nil end
    age = age + dt
    Stock.ready(dt)
    P.tick(dt)
    slid = math.max(0, slid - dt * SLIDES / 0.14)
    glows = math.max(0, glows - dt)
    if glows == 0 then glow = math.max(0, glow - dt / 0.8) end
    local riding = Game.riding(ped)
    local falls = Game.limp(ped) or riding
    if keys ~= Keys.NONE and not riding then Keys.keep("INPUT_DUCK") end
    local wants = keys.pressed.power1 or keys.held("power1")
    Around.tick(dt, wants or act ~= nil or shield ~= nil or #volleys > 0 or #returned > 0 or wall ~= nil or ring ~= nil)
    Harm.tick(dt)

    local word = nil
    if shield and (falls or not keys.held("power2")) then end_shield(ped) end
    for _, id in ipairs({ "ultimate", "power3", "dive", "power1", "power2" }) do
        local down = keys.pressed[id] or (id == "power1" or id == "power2") and keys.held(id)
        if down and act == nil and shield == nil and not falls then
            local can, why = P.can(id)
            if can and id == "ultimate" and Game.airborne(ped) then can = false end
            if not can then
                if keys.pressed[id] then word = why end
            elseif id == "power2" then
                begin_shield(ped)
            else
                begin(ped, id, at)
            end
        end
    end
    if falls then act = nil end
    if act then word = tick_act(dt, at, body.frame("foreR")) or word end
    if shield then tick_shield(ped, dt, at, body.grip("L")) end
    tick_rain(dt)
    if ring then tick_ring(dt) end
    if wall then tick_wall(dt) end
    if shield or wall then Guns.tick(ped, at, dt, shield ~= nil, cover(at), stopped) else Guns.stop(ped) end
    tick_returned(dt)
    Spikes.tick(dt)
    Chips.tick(dt)
    for i = #flashes, 1, -1 do
        local f = flashes[i]
        f.t = f.t + dt
        if f.t >= f.life then table.remove(flashes, i) else Fx.light(f.at, HONEY, f.range, f.power * (1 - f.t / f.life) ^ 2) end
    end
    if not riding then
        for _, foot in ipairs(body.steps()) do Sound.play("jeodon/step", foot, 0.7) end
    end
    return word
end

function Crystal.start()
    P.reset()
    blade, slid, glow, glows = "sword", 0, 0, 0
    FIRST.name, FIRST.wait = WITH.sword.name, WITH.sword.wait
end

-- Everything is gone at once.
function Crystal.stop(ped)
    if clip and ped then Anim.stop(ped, clip) end
    clip, act, shield, wall, ring = nil, nil, nil, nil, nil
    volleys, returned, flashes = {}, {}, {}
    Guns.stop(ped)
    Spikes.clear()
    Chips.clear()
    Harm.clear()
    Around.tick(0, false)
    Stock.empty()
    Stock.remove()
    Stock.retry()
end

function Crystal.care(dt) Stock.tick(dt) end
function Crystal.unload() Stock.unload() end

return Crystal
