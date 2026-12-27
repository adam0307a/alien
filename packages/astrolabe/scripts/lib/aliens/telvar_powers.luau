-- What TELVAR can do: lash out with a whip of copper; draw scrap out of the ground and hold it before him as a shield, or
-- fling it; flow into a vehicle, which is covered with copper then, faster and stronger, jumps, and throws a beam from his
-- face at its front; and make every vehicle round about light up and blow its horn.
-- Call from vise.on_tick or on_unload only.

local Aim = require("@/aim")
local Alarm = require("@/alarm")
local Around = require("@/around")
local Chain = require("@/chain")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Guns = require("@/guns")
local Harm = require("@/harm")
local Keys = require("@/keys")
local Merge = require("@/merge")
local Plating = require("@/plating")
local Powers = require("@/powers")
local Props = require("@/props")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Copper = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local TEAL, WARM = { 64, 220, 206 }, { 255, 176, 116 }

local LINKS, LINK, TIP = 11, 0.30, 0.345 -- pieces of the whip and their lengths, metres, as in model/telvar.py
local LASH, CRACK = 0.50, 0.30 -- seconds one blow takes; until the whip is stretched out and cracks
local LASHES, LASHES_WIDE = 5.0, 2.8 -- metres from him; metres to the side at its end
local BLOW, LAST_BLOW = 0.34, 0.55 -- of somebody's health; the third one in a row
local IN_A_ROW = 1.1 -- seconds within which the next blow belongs to the one before

local SHIELD_AT, SHIELD_HIGH = 1.05, 0.40 -- metres from him to the shield; its middle over his
local COVERS = math.rad(80) -- it stops what comes from this far to the side
local DRAWN = { 2.2, 6.5 } -- metres from him where the scrap comes out of the ground
local FLINGS, FLING_HURT, FLING_WIDE = 36, 0.20, 0.8 -- metres a second; of somebody's health for each piece; metres it may miss them by

local REACH, REACH_WIDE = 14, 1.6 -- metres to a vehicle, and beside the way he looks
local PLATES_IN = 0.85 -- seconds from the first copper on a vehicle to the last
local COMES_OUT, WEAVES = 0.75, 0.95 -- seconds until his body is whole again: out of a vehicle, out of the ground

local BEAM, BEAM_WIDE = 45, 0.8 -- metres
local BEAM_PIECE, BEAM_END = 3.0, 0.75 -- metres, as in model/telvar.py
local BEAM_AHEAD = 0.30 -- cosine: the beam goes no further to the side than this
local BEAM_AGAIN, BEAM_HURT, BEAM_HEATS = 0.14, 0.26, 0.10 -- seconds between two hits; of somebody's health; of what a vehicle stands

local P = Powers.new({
    { id = "power1", wait = 0.40, cost = 0.035, drain = 0.12 },
    { id = "power2", wait = 0.3, drain = 0.05 },
    { id = "power3", wait = 0.9, cost = 0.10 },
    { id = "ultimate", name = "Horns and lights", wait = 14, cost = 0.35 },
    { id = "jump", name = "Jump", wait = 0.3, cost = 0.05 },
})
local ON_FOOT, INSIDE = { "Copper whip", "Shield of scrap", "Flow into a vehicle" }, { "Beam", "On foot: shield", "Flow out" }
local function names(list)
    for i, name in ipairs(list) do P.list[i].name = name end
    P.list[5].name = list == INSIDE and "Jump" or "In a vehicle: jump"
end
names(ON_FOOT)

Sound.takes("telvar", { enter = 2, step = 4, rustle = 2, whip = 3, crack = 3, draw = 2, ping = 3, fling = 2, drop = 2, flow = 2, out = 2, beam = 2, burn = 3, leap = 2, land = 2, horn = 4, call = 2 })

-- The squares come with his body, for they are what he is woven of; the rest after him.
local Squares = Props.new("TELVAR's squares", "telvar squares, build 1", "telvar", { { name = "glint", models = { "tv_glint" }, count = 8 }, { name = "chip", models = { "tv_chip_a", "tv_chip_a", "tv_chip_b" }, count = 24 } })
local Stock = Props.new("TELVAR's copper", "telvar copper, build 1", "telvar", {
    { name = "seam", models = { "tv_seam" }, count = 5 },
    { name = "tip", models = { "tv_tip" }, count = 1 }, { name = "link", models = { "tv_link" }, count = LINKS }, { name = "beam_s", models = { "tv_beam_s" }, count = 4 }, { name = "beam", models = { "tv_beam" }, count = 15 },
    { name = "scrap", models = { "tv_scrap_b", "tv_scrap_a", "tv_scrap_c" }, count = 14 }, { name = "iris", models = { "tv_iris" }, count = 1 }, { name = "sheet_c", models = { "tv_sheet_c" }, count = 7 },
    { name = "face", models = { "tv_grille" }, count = 1 }, { name = "sheet_b", models = { "tv_sheet_b" }, count = 8 }, { name = "sheet_a", models = { "tv_sheet_a" }, count = 8 },
})
local Chips = Sparks.new(Squares, 0.6, -9)
local Drift = Sparks.new(Squares, 0.4, 1.5) -- those that stream into something

local swarm = nil -- his body: lib/swarm.luau
local age = 0
local show = nil -- { t }: he is woven, while the shell opens
local whip = nil -- { t, side, dir, right, cracked, pieces, tip }
local lash = Chain.new((function()
    local longs = {}
    for i = 1, LINKS do longs[i] = LINK end
    longs[LINKS + 1] = TIP
    return longs
end)(), 60, 0.965, 0.25)
local row, row_left = 0, 0 -- blows in a row, and seconds until they are forgotten
local shield = nil -- { t, dir, turned, middle, bits = { { piece, from, at, kick } } }
local loose = {} -- scrap in flight: { piece, at, v, axis, x, y, t, hot, hit }
local plating, car = nil, nil -- copper on the vehicle he is in; the vehicle in this frame
local beam = nil -- { t, hit_in, pieces, tail }
local called = 0 -- seconds since he called the vehicles, up to a few
local lamps = {}
local lid = 0

local function random(from, to) return from + (to - from) * math.random() end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end
local function lamp(at, colour, range, power, life) table.insert(lamps, { at = at, colour = colour, range = range, power = power, t = 0, life = life }) end
local function any() return norm({ random(-1, 1), random(-1, 1), random(-1, 1) + 1e-3 }) end

-- `n` chips fly off, `v` metres a second along `way`, some to all sides.
local function chips(at, way, n, v)
    for _ = 1, n do Chips.add(at, add(add({ 0, 0, 0 }, way, v * random(0.5, 1)), any(), v * 0.5), random(0.35, 0.7), { math.random() < 0.2 and "glint" or "chip" }) end
end

-- The body is his to come apart and together: lib/swarm.luau.
function Copper.body(of) swarm = of end

-- The whip --------------------------------------------------------------------------------------

local function drop_whip()
    if whip == nil then return end
    for _, piece in ipairs(whip.pieces) do Stock.give(piece) end
    Stock.give(whip.tip)
    whip = nil
    Chain.reset(lash)
end

-- Whom the whip can reach that way; not through a wall.
local function reached(at, dir)
    local list = {}
    for _, o in ipairs(Around.cone(at, dir, LASHES, LASHES_WIDE)) do
        if Game.ray(add(at, UP, 0.4), add(o.at, UP, 0.3)) == nil then table.insert(list, o) end
    end
    return list
end

local function begin_whip(ped, at)
    local to, dir = Aim.target(at, LASHES)
    if to == nil then return end
    P.use("power1")
    row = row_left > 0 and row % 3 + 1 or 1
    row_left = IN_A_ROW
    drop_whip()
    -- Whoever is nearest ahead of him is meant.
    local flat, near = level(dir), math.huge
    for _, o in ipairs(reached(at, flat)) do
        if o.far < near then near, to = o.far, o.car and o.at or add(o.at, UP, 0.25) end
    end
    if near < math.huge then flat = level(sub(to, at)) end
    Aim.face(ped, flat, 0.3)
    local rise = math.max(-0.6, math.min(0.6, math.asin(norm(sub(to, add(at, UP, 0.4)))[3])))
    whip = { t = 0, side = ({ 1, -1, 0 })[row], dir = flat, right = { flat[2], -flat[1], 0 }, rise = rise, pieces = {}, tip = Stock.take("tip") }
    for i = 1, LINKS do whip.pieces[i] = Stock.take("link") end
    Sound.play("telvar/whip", at)
end

-- Which way the piece points that is `k` of the way to its end. It comes from behind him, the end last.
local function sweep(w, k)
    local s = smooth((w.t - 0.03 - 0.12 * k) / 0.25)
    local turn, up = 0, 0
    if w.side == 0 then
        up = 2.5 * (1 - s) + (w.rise - 0.25) * s
    else
        turn = w.side * (2.3 - (2.45 + 0.55 * k) * s)
        up = 0.40 * (1 - s) + w.rise * s
    end
    local flat = add(add({ 0, 0, 0 }, w.dir, math.cos(turn)), w.right, math.sin(turn))
    return add(add({ 0, 0, 0 }, flat, math.cos(up)), UP, math.sin(up))
end

local function crack(at)
    local w = whip
    local last = w.side == 0
    for _, o in ipairs(reached(at, w.dir)) do
        local away = level(sub(o.at, at))
        Harm.hurt(o, (last and LAST_BLOW or BLOW) * (o.car and 0.25 or 1))
        Harm.throw(o, add(add(add({ 0, 0, 0 }, away, o.car and 2.5 or last and 9 or 5), w.right, -w.side * (o.car and 1 or 4)), UP, o.car and 0.6 or last and 4.5 or 2.5))
        if o.car then Fx.puff("col_bang_metal", add(o.at, away, -1.2), 1.2) end
        chips(add(o.at, UP, 0.3), away, 3, 5)
    end
    local tip = Chain.tip(lash) or add(at, w.dir, LASHES)
    Sound.play("telvar/crack", tip)
    lamp(tip, WARM, 5, 38, 0.14)
    chips(tip, w.dir, 4, 6)
    if last then Fx.shake(0.3) end
end

local function tick_whip(dt, at, hand)
    local w = whip
    w.t = w.t + dt
    local list = Chain.step(lash, hand, function(k) return sweep(w, k) end, UP, dt, at[3] - FEET)
    -- It grows out of his arm, and is drawn back into it.
    local out = math.min(smooth(w.t / 0.10), 1 - smooth((w.t - CRACK - 0.05) / (LASH - CRACK - 0.05))) * (LINKS + 1)
    for i, p in ipairs(list) do
        local piece = i > LINKS and w.tip or w.pieces[i]
        if piece then
            if i <= out + 0.5 then Stock.put(piece, p.at, p.x, p.y, p.z) else Stock.show_piece(piece, false) end
        end
    end
    if not w.cracked and w.t >= CRACK then
        w.cracked = true
        crack(at)
    end
    if w.t >= LASH then drop_whip() end
end

-- The shield ------------------------------------------------------------------------------------

-- Where the scrap goes: one piece in the middle, five round it, eight round those; and a layer of copper from his own
-- hand behind it. { metres from the middle, radians, `own` = it is copper }.
local SEATS = { { 0, 0 } }
for k = 1, 5 do table.insert(SEATS, { 0.38, k * 2 * math.pi / 5 }) end
for k = 1, 8 do table.insert(SEATS, { 0.72, (k + 0.5) * 2 * math.pi / 8 }) end
for k = 0, 6 do table.insert(SEATS, { k == 0 and 0 or 0.41, k * math.pi / 3, own = true }) end

local function begin_shield(ped, at)
    local _, dir = Aim.look()
    if dir == nil then return end
    Aim.face(ped, dir, 0.3)
    shield = { t = 0, dir = level(dir), turned = 0, bits = {} }
    for i, seat in ipairs(SEATS) do
        local a, r = random(0, 2 * math.pi), random(DRAWN[1], DRAWN[2])
        shield.bits[i] = { piece = Stock.take(seat.own and "sheet_c" or "scrap"), from = { at[1] + r * math.cos(a), at[2] + r * math.sin(a), at[3] - FEET - 0.3 }, kick = 0 }
        if seat.own then shield.bits[i].from = add(at, shield.dir, 0.4) elseif i % 3 == 1 then Fx.puff("debris_dust", add(shield.bits[i].from, UP, 0.35), 0.7) end
    end
    Sound.play("telvar/draw", at)
end

-- It comes apart. `to`: it is flung there, else it falls.
local function end_shield(to)
    local s = shield
    if s == nil then return end
    shield = nil
    P.use("power2")
    for i, b in ipairs(s.bits) do
        if b.at and SEATS[i].own then
            if i % 2 == 0 then chips(b.at, s.dir, 2, 2) end
            Stock.give(b.piece)
        elseif b.at then
            local v = add(add({ 0, 0, 0 }, s.dir, random(0.5, 2)), any(), 1.2)
            if to then v = add(add({ 0, 0, 0 }, norm(sub(to, b.at)), FLINGS * random(0.85, 1.05)), any(), 1.6) end
            table.insert(loose, { piece = b.piece, at = b.at, v = v, axis = any(), x = b.x, y = b.y, t = -0.012 * i * (to and 1 or 0), hot = to ~= nil, hit = {} })
        else
            Stock.give(b.piece)
        end
    end
    if s.middle then Sound.play(to and "telvar/fling" or "telvar/drop", s.middle) end
end

local function tick_shield(ped, dt, at)
    if not P.hold("power2", dt) then return end_shield(nil) end
    local s = shield
    s.t, s.turned = s.t + dt, s.turned + dt
    local _, dir = Aim.look()
    if dir then
        s.dir = level(add(s.dir, sub(level(dir), s.dir), 1 - math.exp(-14 * dt)))
        if s.turned > 0.4 then
            s.turned = 0
            Aim.face(ped, dir, 0.3)
        end
    end
    local right = { s.dir[2], -s.dir[1], 0 }
    s.middle = add(add(at, s.dir, SHIELD_AT), UP, SHIELD_HIGH)
    for i, seat in ipairs(SEATS) do
        local b = s.bits[i]
        local k = smooth((s.t - 0.018 * (seat.own and i - 14 or i)) / (seat.own and 0.16 or 0.34))
        b.kick = b.kick * math.exp(-11 * dt)
        -- What holds it turns slowly, and it trembles in that.
        local a = seat[2] + (seat.own and 0.16 or seat[1] > 0.5 and -0.35 or 0.5) * s.t
        local out = add(add({ 0, 0, 0 }, right, math.cos(a)), UP, math.sin(a))
        local y = norm(add(s.dir, out, 0.42 * seat[1]))
        local z = norm(add(out, y, -dot(out, y)))
        local to = add(add(add(s.middle, out, seat[1]), s.dir, -0.20 * seat[1] ^ 2 - (seat.own and 0.07 or 0) - 0.12 * b.kick), any(), 0.004)
        local x = cross(y, z)
        if k < 1 then
            to = add(mix(b.from, to, k), UP, (seat.own and 0.1 or 0.9) * math.sin(k * math.pi))
            x, y = rotate(x, z, (1 - k) * 7), rotate(y, z, (1 - k) * 7)
        end
        b.at, b.x, b.y = to, x, y
        Stock.put(b.piece, to, x, y, cross(x, y))
    end
    Fx.light(add(s.middle, s.dir, -0.3), TEAL, 4, 9 + 2 * math.sin(age * 9))
end

-- What comes from ahead is stopped by it.
local function cover(at) return function(o)
    if shield == nil or shield.middle == nil then return nil end
    local d = level(sub(o.at, at))
    return dot(d, shield.dir) > math.cos(COVERS) and add(add(shield.middle, d, 0.1), UP, random(-0.4, 0.4)) or nil
end end

local function stopped(o, place)
    chips(place, norm(sub(o.at, place)), 3, 5)
    lamp(place, WARM, 4, 30, 0.12)
    Sound.play("telvar/ping", place)
    local best, near = nil, math.huge
    for _, b in ipairs(shield and shield.bits or {}) do
        local far = b.at and len(sub(b.at, place)) or math.huge
        if far < near then best, near = b, far end
    end
    if best then best.kick = 1 end
end

local function tick_loose(dt, ground)
    for i = #loose, 1, -1 do
        local b = loose[i]
        b.t = b.t + dt
        local done = false
        if b.t > 0 then
            b.v = add(b.v, UP, (b.hot and -4 or -9.8) * dt)
            local to = add(b.at, b.v, dt)
            if b.hot then
                local wall, n = Game.ray_cars(b.at, to)
                for _, o in ipairs(Around.passed(b.at, to, FLING_WIDE)) do
                    if not b.hit[o.e] then
                        b.hit[o.e] = true
                        Harm.hurt(o, FLING_HURT * (o.car and 0.3 or 1))
                        Harm.throw(o, add(add({ 0, 0, 0 }, norm(b.v), o.car and 0.7 or 7), UP, o.car and 0.1 or 2.5))
                        chips(o.at, norm(b.v), 2, 4)
                    end
                end
                if wall then
                    chips(wall, n, 2, 4)
                    Fx.puff("col_bang_metal", wall, 0.8)
                    done = true
                end
            end
            b.at = to
            done = done or b.t > 1.4 or to[3] < ground - 0.2
        end
        if done then
            Stock.give(b.piece)
            table.remove(loose, i)
        else
            b.x, b.y = rotate(b.x, b.axis, (b.hot and 13 or 5) * dt), rotate(b.y, b.axis, (b.hot and 13 or 5) * dt)
            Stock.put(b.piece, b.at, b.x, b.y, cross(b.x, b.y))
        end
    end
end

-- In a vehicle ----------------------------------------------------------------------------------

local function drop_beam()
    if beam == nil then return end
    for _, piece in ipairs(beam.pieces) do Stock.give(piece) end
    for _, piece in ipairs(beam.tail) do Stock.give(piece) end
    beam = nil
    Sound.hush()
end

-- Bits of him stream from `a` to `b` in about half a second.
local function stream(a, b, n)
    for _ = 1, n do
        local from = add(a, any(), 0.45)
        Drift.add(from, add(add({ 0, 0, 0 }, sub(add(b, any(), 0.5), from), 2.0), any(), 1.2), random(0.35, 0.55), { math.random() < 0.25 and "glint" or "chip" })
    end
end

local function into(ped, at)
    local seat = Merge.seat(ped)
    local o = seat and { e = seat, at = Game.coords(seat) } or Aim.vehicle(REACH + 6, REACH_WIDE)
    if o == nil or len(sub(o.at, at)) > REACH then return "Look at a vehicle" end
    P.use("power3")
    drop_whip()
    end_shield(nil)
    if not seat then
        Aim.face(ped, sub(o.at, at), 0.2)
        Game.empty_hands(ped)
    end
    car = Plating.car(o.e)
    plating = Plating.new(Stock, PLATES_IN)
    Merge.begin(ped, o.e)
    swarm.fly("out", function(seed) return car and Plating.out(car, { 0.4 * math.cos(seed), 1.0 * math.sin(seed * 2.1), 0.1 }) or at end, Merge.FLOWS)
    Sound.play("telvar/flow", at)
    lamp(o.at, TEAL, 7, 45, 0.9)
    return nil
end

-- He is himself again, out of the vehicle `c` or where it was.
local function emerge(ped, c)
    drop_beam()
    local at = Game.coords(ped) or c and c.at
    if at == nil then return end
    if plating then
        for _, p in ipairs(plating.off(c)) do chips(p.at, p.out, 2, 4) end
        plating = nil
    end
    local from = c and add(c.at, UP, 0.2) or at
    swarm.fly("in", function(seed) return add(add(from, { math.cos(seed), math.sin(seed), 0 }, 0.7), UP, 0.4 * math.sin(seed * 3)) end, COMES_OUT)
    stream(from, at, 8)
    Sound.play("telvar/out", at)
    lamp(at, TEAL, 6, 40, 0.6)
    names(ON_FOOT)
    P.use("power3")
end

-- Where the beam comes out, and where it goes.
local function aims(c)
    local mouth = Plating.out(c, add(plating and plating.face or { 0, c.high[2], 0 }, { 0, 0.05, 0 }))
    local eye, look = Aim.look()
    if eye == nil then return mouth, c.y end
    -- What is between the camera and the front of the vehicle does not count: that is the vehicle itself.
    local from = add(eye, look, math.max(0, dot(sub(mouth, eye), look)) + 0.5)
    local to = Game.ray_cars(from, add(from, look, BEAM)) or add(from, look, BEAM)
    local best = 1.6
    for _, o in ipairs(Around.all()) do
        local along = dot(sub(o.at, from), look)
        local off = len(sub(o.at, add(from, look, along)))
        if not o.car and along > 1 and along < len(sub(to, from)) + 0.5 and off < best then to, best = o.at, off end
    end
    local way = norm(sub(to, mouth))
    return mouth, dot(way, c.y) > BEAM_AHEAD and way or c.y
end

local function tick_beam(c, dt)
    if not P.hold("power1", dt) then return drop_beam() end
    local b = beam
    b.t, b.hit_in = b.t + dt, b.hit_in - dt
    local mouth, way = aims(c)
    local far = BEAM * math.min(1, b.t / 0.18)
    local wall, n = Game.ray_cars(add(mouth, way, 0.4), add(mouth, way, far))
    local long = wall and len(sub(wall, mouth)) or far
    -- It goes as far as the first vehicle too, whatever the ray says of it.
    local best, where = nil, nil
    for _, o in ipairs(Around.passed(mouth, add(mouth, way, long), BEAM_WIDE)) do
        local along = dot(sub(o.at, mouth), way)
        if o.car and o.e ~= c.e and (where == nil or along < where) then best, where = o, along end
    end
    if best and where < long then long, n = math.max(1, where - 0.8), { -way[1], -way[2], -way[3] } end
    local to = add(mouth, way, long)
    local side = norm(cross(way, UP))
    local whole = math.floor(long / BEAM_PIECE)
    for i = 1, #b.pieces do
        if i <= whole then
            local x = rotate(side, way, b.t * (i % 2 == 0 and 9 or -7) + i)
            Stock.put(b.pieces[i], add(mouth, way, (i - 0.5) * BEAM_PIECE), x, way, cross(x, way))
        else
            Stock.show_piece(b.pieces[i], false)
        end
    end
    local rest = long - whole * BEAM_PIECE
    for i, piece in ipairs(b.tail) do
        if (i - 1) * BEAM_END < rest then
            local x = rotate(side, way, -b.t * 8 + i)
            Stock.put(piece, add(mouth, way, whole * BEAM_PIECE + math.min((i - 0.5) * BEAM_END, math.max(BEAM_END / 2, rest - BEAM_END / 2))), x, way, cross(x, way))
        else
            Stock.show_piece(piece, false)
        end
    end
    Fx.light(add(mouth, way, 0.8), TEAL, 9, 40)
    Fx.light(add(to, way, -0.4), TEAL, 8, 40 + 14 * math.sin(age * 40))
    Sound.follow(mouth)
    if not Sound.speaking() then Sound.speak("telvar/beam", mouth, 0.8) end
    if b.hit_in <= 0 then
        b.hit_in = BEAM_AGAIN
        for _, o in ipairs(Around.passed(mouth, add(to, way, 1.2), BEAM_WIDE)) do
            if o.e ~= c.e then
                Harm.hurt(o, o.car and BEAM_HEATS or BEAM_HURT)
                Harm.throw(o, add(add({ 0, 0, 0 }, way, o.car and 1.6 or 7), UP, o.car and 0.1 or 2.5))
            end
        end
        if n then
            chips(to, n, 2, 6)
            Fx.puff("col_bang_metal", to, 1.0)
            if b.t - (b.burnt or -1) > 0.35 then
                b.burnt = b.t
                Sound.play("telvar/burn", to)
            end
        end
    end
end

-- The four wheels, on the ground.
local function wheels(c)
    local list = {}
    for _, a in ipairs({ -1, 1 }) do
        for _, b in ipairs({ -1, 1 }) do table.insert(list, Plating.out(c, { a * c.high[1] * 0.85, b * c.high[2] * 0.62, c.low[3] + 0.05 })) end
    end
    return list
end

local function tick_vehicle(ped, dt, keys, at)
    local word = nil
    local way = Merge.way()
    if way == "flows" and car then stream(add(at, UP, 0.1), car.at, dt * 60 * math.random() < 1 and 1 or 2) end
    local got, c = Merge.tick(ped, dt, keys)
    car = c
    if c and plating and Merge.way() ~= "leaves" and got ~= "out" and got ~= "shut" then plating.tick(c, dt) end
    if got == "in" then
        names(INSIDE)
        lamp(c.at, TEAL, 8, 60, 0.5)
        word = "He is the vehicle now: " .. Keys.name("power3") .. " flows out"
    elseif got == "land" then
        Sound.play("telvar/land", c.at)
        Fx.shake(0.35)
        for _, p in ipairs(wheels(c)) do Fx.puff("sp_interaction_ground_dust_med", p, 1.1, "exp_core") end
    elseif got == "shut" then
        emerge(ped, c)
        word = "It does not let him in"
    elseif got == "out" or got == "gone" then
        emerge(ped, c)
    elseif got == "stuck" then
        emerge(ped, c)
        word = "Get out of the vehicle yourself"
    end
    if Merge.rides() and c and got ~= "in" then
        Keys.keep("INPUT_VEH_HANDBRAKE")
        Keys.keep("INPUT_VEH_HORN")
        if keys.pressed.power3 and P.can("power3") then
            drop_beam()
            Merge.leave(ped)
            return word
        end
        if keys.pressed.jump then
            local can, why = P.can("jump")
            if not can then
                word = why
            elseif Merge.jump(c) then
                P.use("jump")
                Sound.play("telvar/leap", c.at)
                for _, p in ipairs(wheels(c)) do
                    Fx.puff("sp_interaction_ground_dust_med", p, 0.9, "exp_core")
                    chips(p, { 0, 0, -1 }, 2, 4)
                end
            end
        end
        if beam == nil and keys.held("power1") then
            local can, why = P.can("power1")
            if can then
                beam = { t = 0, hit_in = 0, pieces = {}, tail = {} }
                for i = 1, math.floor(BEAM / BEAM_PIECE) do beam.pieces[i] = Stock.take("beam") end
                for i = 1, 4 do beam.tail[i] = Stock.take("beam_s") end
            elseif keys.pressed.power1 then
                word = why
            end
        end
        if beam and not keys.held("power1") then drop_beam() end
        if beam then tick_beam(c, dt) end
    end
    return word
end

-- All of him ------------------------------------------------------------------------------------

local function call_all(at)
    local n = Alarm.start(at, "telvar/horn")
    if n == 0 then return "No vehicle near" end
    P.use("ultimate")
    called = 0
    Sound.play("telvar/call", at)
    lamp(add(at, UP, 0.8), TEAL, 12, 90, 0.8)
    return nil
end

-- Whether nothing of him is to be seen, nor the human.
function Copper.hidden()
    local way = Merge.way()
    return way == "sits" or way == "rides" or way == "leaves"
end

-- How far his face is open, 0 to 1, and ways of his arms for lib/poser.luau, or nil.
function Copper.mood(dt)
    local open, limbs = 0.30 * math.max(0, math.sin(age * 0.55)) ^ 30, nil
    if show then
        open = show.t > 0.45 and show.t < 1.5 and 1 or 0
        if show.t > 0.35 and show.t < 1.35 then
            local a = { { 0.90, 0.15, -0.20 }, { 0.80, 0.35, 0.30 }, { 0.60, 0.40, 0.65 } }
            limbs = { armL = a, armR = a }
        end
    end
    if called < 1.3 then
        open = 1
        local a = { { 0.75, 0.30, 0.55 }, { 0.35, 0.40, 0.90 }, { 0.20, 0.35, 0.95 } }
        limbs = { armL = a, armR = a }
    end
    if whip then
        open = math.max(open, 0.45)
        local k = smooth((whip.t - 0.02) / 0.22)
        local wind, gone = { { 0.95, -0.30, 0.20 }, { 0.75, -0.40, 0.60 }, { 0.60, -0.60, 0.60 } }, { { 0.30, 0.92, 0.05 }, { -0.10, 1, 0.08 }, { -0.10, 1, 0.05 } }
        if whip.side == -1 then
            wind, gone = { { -0.10, 0.85, 0.15 }, { -0.90, 0.40, 0.25 }, { -1, 0.10, 0.25 } }, { { 0.65, 0.75, 0.05 }, { 0.50, 0.85, 0.08 }, { 0.40, 0.90, 0.05 } }
        elseif whip.side == 0 then
            wind, gone = { { 0.35, -0.10, 0.95 }, { 0.10, -0.50, 0.85 }, { 0, -0.75, 0.65 } }, { { 0.20, 0.95, -0.05 }, { 0.05, 1, -0.15 }, { 0, 1, -0.15 } }
        end
        local arm = {}
        for i = 1, 3 do arm[i] = mix(wind[i], gone[i], k) end
        limbs = { armR = arm }
    elseif shield then
        open = math.max(open, 0.35)
        limbs = { armL = { { 0.35, 0.92, 0.12 }, { -0.10, 0.95, 0.35 }, { -0.05, 0.75, 0.65 } }, armR = { { 0.60, 0.65, -0.25 }, { 0.10, 0.90, 0.40 }, { 0, 0.80, 0.60 } } }
    elseif Merge.way() == "flows" then
        open = 1
        local a = { { 0.25, 0.95, 0.10 }, { 0.05, 1, 0.10 }, { 0, 1, 0.05 } }
        limbs = { armL = a, armR = a }
    end
    lid = lid + (open - lid) * (1 - math.exp(-16 * dt))
    return lid, limbs
end

local function tick_lamps(dt)
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, l.colour, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
end

-- What the keys begin while he stands on his feet, or sits in a vehicle that he is not part of (`riding`).
local function begin(ped, at, keys, riding)
    if keys.pressed.power3 then
        local can, why = P.can("power3")
        if not can then return why end
        return into(ped, at)
    end
    if riding then return nil end
    if shield then
        if keys.pressed.power1 and shield.t > 0.35 then
            end_shield((Aim.target(at, 60)))
        elseif not keys.held("power2") then
            end_shield(nil)
        end
    elseif keys.pressed.power2 then
        local can, why = P.can("power2")
        if not can then return why end
        drop_whip()
        Game.empty_hands(ped)
        begin_shield(ped, at)
    elseif keys.pressed.power1 then
        local can, why = P.can("power1")
        if not can then return why end
        Game.empty_hands(ped)
        begin_whip(ped, at)
    end
    return nil
end

-- Every frame while the player is TELVAR. `keys`: lib/keys.luau, or Keys.NONE. `body`: his costume. Returns what the
-- player is to be told, or nil.
function Copper.tick(ped, dt, keys, body)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    Squares.ready(dt)
    P.tick(dt)
    called = math.min(9, called + dt)
    row_left = math.max(0, row_left - dt)
    Around.tick(dt, keys.pressed.power1 or keys.pressed.power2 or keys.pressed.power3 or keys.pressed.ultimate or whip ~= nil or shield ~= nil or #loose > 0 or Merge.way() ~= nil or Alarm.on())
    Harm.tick(dt)

    local word = nil
    local riding = Game.riding(ped)
    if keys.pressed.ultimate then
        local can, why = P.can("ultimate")
        if can then word = call_all(at) else word = why end
    end
    if Merge.way() then
        word = tick_vehicle(ped, dt, keys, at) or word
    elseif Game.limp(ped) or Game.boarding(ped) then
        drop_whip()
        end_shield(nil)
    else
        if riding then
            drop_whip()
            end_shield(nil)
        end
        word = begin(ped, at, keys, riding) or word
    end
    local hand = body.frame("handR")
    if whip then
        if hand then tick_whip(dt, at, add(hand.at, hand.y, 0.08)) else drop_whip() end
    end
    if shield then tick_shield(ped, dt, at) end
    if shield then Guns.tick(ped, at, dt, true, cover(at), stopped) elseif not Copper.hidden() then Guns.stop(ped) end
    tick_loose(dt, at[3] - FEET)
    Chips.tick(dt)
    Drift.tick(dt)
    Alarm.tick(dt, at)
    tick_lamps(dt)
    if not riding then
        for _, foot in ipairs(body.steps()) do Sound.play("telvar/step", foot, 0.5) end
    end
    return word
end

-- Every frame, before his body is drawn. `head`: where it is, or nil.
function Copper.breathe(dt, at, head)
    age = age + dt
    if swarm.tick(dt) and head and not Copper.hidden() then Sound.play("telvar/rustle", head.at, 0.35) end
    if show == nil then return end
    if show.t == 0 then
        Sound.play("telvar/enter", at)
        lamp(add(at, UP, 0.5), TEAL, 7, 45, 1.0)
    end
    show.t = show.t + dt
    if show.t < WEAVES * 0.7 then
        -- The squares come out of the ground all round him.
        for _ = 1, math.random() < dt * 45 and 2 or 1 do
            local a = random(0, 2 * math.pi)
            local from = { at[1] + 1.1 * math.cos(a), at[2] + 1.1 * math.sin(a), at[3] - FEET }
            Drift.add(from, { -1.5 * math.cos(a) - 1.4 * math.sin(a), -1.5 * math.sin(a) + 1.4 * math.cos(a), random(2.0, 3.6) }, random(0.35, 0.6), { math.random() < 0.15 and "glint" or "chip" })
        end
    end
    if show.t > 1.7 then show = nil end
end

function Copper.want(at) Stock.want(at) end
function Copper.squares(at) Squares.want(at) end
function Copper.hud(tint) P.hud(tint) end

-- He is in pieces under the ground, and comes together from there.
function Copper.start(at)
    P.reset()
    names(ON_FOOT)
    lid, called, row, row_left = 0, 9, 0, 0
    show = { t = 0 }
    swarm.fly("in", function(seed) return { at[1] + 1.1 * math.cos(seed), at[2] + 1.1 * math.sin(seed), at[3] - FEET - 1.1 } end, WEAVES)
end

-- Everything is as it was, at once.
function Copper.stop(ped)
    drop_beam()
    plating, car = nil, nil
    Merge.stop(ped)
    Alarm.stop()
    drop_whip()
    shield, show, loose, lamps = nil, nil, {}, {}
    Guns.stop(ped)
    Chips.clear()
    Drift.clear()
    Harm.clear()
    Sound.hush()
    Around.tick(0, false)
    for _, set in ipairs({ Stock, Squares }) do
        set.empty()
        set.remove()
        set.retry()
    end
end

function Copper.care(dt)
    Squares.tick(dt)
    Stock.tick(dt)
end

function Copper.unload()
    Squares.unload()
    Stock.unload()
end

return Copper
