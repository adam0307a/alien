-- How one who has no weight floats: over the ground, up and down, past nothing that is solid; and how he goes through
-- a wall or a ceiling and comes out on the other side.
-- Pure logic, no game calls. Written in the subset shared by Luau and Lua 5.1 so the tests can run outside the game.
--
-- `world`: { ray(a, b) -> the first solid place between them and its normal, or nil;
-- water(p, up) -> how high the water stands there, looked for from `up` metres over it, or nil }.

local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm

local Drift = {}

Drift.PACE, Drift.FAST, Drift.RISE = 8, 12, 6 -- metres a second: over the ground, through walls, up and down
Drift.TALL = 2.45 -- metres
local WIDE, FLAT = 0.55, 0.35 -- metres his middle stays away from a wall; walls that he passes at a smaller slant than this (sine) are taken for one of it
local CHEST, HEAD = 1.30, 1.90 -- where walls are looked for, metres over the place under him; doors are little higher
local STEP = 1.35 -- what is lower than this he floats over
local LOW = 1.30 -- as near to the ground as this he follows it, up and down
local DEEP = 4 -- metres under him the ground is looked for in every frame
local TOP = 120 -- metres over the ground he can rise
local ABYSS = 250 -- metres: whatever has no ground so far down is not a place
local SKY = 600 -- metres: no mountain is higher
local THROUGH = { 0.6, 1.2, 2.5, 4, 6, 9, 13, 18, 25, 32, 40 } -- metres behind a wall where the other side is looked for
local ROOM = 7 -- a room is not higher than this; nor is the sky: an empty house has its roof far over the ground
local STRICT = 5.5 -- metres down to the floor of a room
local AGAIN = 0.4 -- seconds until a wall that is too thick is tried once more
local LOOK = 0.5 -- seconds between looks at where somebody could stand

local UP = { 0, 0, 1 }

function Drift.new(feet, v, yaw)
    return { feet = feet, v = { v[1], v[2], 0 }, yaw = yaw, home = feet, look = 0, thick = 0, pass = nil, over = 0 }
end

-- The ground or the water under `p`, from `up` metres over it to `down` metres under it.
local function ground(world, p, up, down)
    local g, n = world.ray(add(p, UP, up), add(p, UP, -down))
    local w = world.water(p, up)
    if w and w <= p[3] + up and w > (g and g[3] or p[3] - down) then return { p[1], p[2], w }, UP, true end
    return g, n
end

local function flat(v) return { v[1], v[2], 0 } end

-- Whether he fits at the place `feet`. "room": there is a floor under it, and a ceiling or the sky over it; "gap": it
-- may be the inside of a house that is only a shell; nil: he does not fit, or there is nothing under it.
local function fits(world, feet, way)
    local middle = add(feet, UP, CHEST)
    local side = norm({ way[2], -way[1], 1e-6 })
    for k = -1, 1, 2 do
        if world.ray(middle, add(middle, side, 0.42 * k)) then return nil end
    end
    if world.ray(add(middle, way, 0.02 - WIDE), add(middle, way, 0.40)) then return nil end
    if world.ray(middle, add(feet, UP, 2.2)) then return nil end
    local floor = ground(world, feet, CHEST, ABYSS)
    if floor == nil or floor[3] > feet[3] + 0.9 then return nil end
    local place = { feet[1], feet[2], math.max(feet[3], floor[3]) }
    local roof = world.ray(middle, add(middle, UP, SKY))
    if roof == nil then
        -- Under the open sky; or in the middle of something solid, where rays meet nothing on their way out.
        if world.ray(add(middle, UP, SKY), middle) then return nil end
        return "room", place
    end
    if feet[3] - floor[3] < STRICT and roof[3] - floor[3] < ROOM then return "room", place end
    return "gap", place
end

-- The other side of a wall that was met at `hit`, chest-high, on the way `way`: where his feet are there, or nil.
function Drift.find(world, hit, way)
    local spare = nil
    for _, far in ipairs(THROUGH) do
        local s = add(hit, way, far)
        -- Looking back from there: its far side, or, if it is as thin as paper, the place itself is behind it.
        local back = world.ray(s, add(hit, way, -0.05))
        local thick = back and dot(sub(back, hit), way) or 0
        for _, e in ipairs(thick > 0.12 and { add(back, way, WIDE), s } or { s }) do
            local kind, place = fits(world, add(e, UP, -CHEST), way)
            if kind == "room" then return place end
            spare = spare or place
        end
    end
    return spare
end

-- The floor over a ceiling that was met at `hit`: where his feet are there, or nil.
function Drift.above(world, hit)
    for _, far in ipairs(THROUGH) do
        local s = add(hit, UP, far)
        local top = world.ray(s, add(hit, UP, -0.05))
        if top and top[3] >= hit[3] - 0.02 then
            local place = add(top, UP, 0.02)
            local middle = add(place, UP, CHEST)
            local free = not world.ray(add(place, UP, 0.1), add(place, UP, Drift.TALL))
            for _, side in ipairs({ { 0.42, 0, 0 }, { -0.42, 0, 0 }, { 0, 0.42, 0 }, { 0, -0.42, 0 } }) do free = free and not world.ray(middle, add(middle, side)) end
            if free then return place end
        end
    end
    return nil
end

local function enter(s, to, hit)
    local d = sub(to, s.feet)
    s.pass = { from = s.feet, to = to, way = norm(d), far = len(d), gone = 0, hit = hit }
    return "in"
end

-- He is in a wall: on to the other side, or back if he turns round. Once the key is let go he comes out on the
-- nearer side by himself.
local function pass_on(s, wish, dt)
    local p = s.pass
    local ahead
    if wish.through then
        ahead = not (wish.dir and dot(wish.dir, p.way) < -0.3 or wish.up < 0 and p.way[3] > 0.5)
    else
        ahead = p.gone >= p.far / 2
    end
    local speed = math.max(Drift.FAST, p.far / 1.5) * (ahead and 1 or -1)
    p.gone = p.gone + speed * dt
    s.v = flat(add({ 0, 0, 0 }, p.way, speed))
    s.rise = p.way[3] * speed
    if p.gone >= p.far then
        s.feet, s.pass = p.to, nil
        return "out"
    elseif p.gone <= 0 then
        s.feet, s.pass = p.from, nil
        return "out"
    end
    s.feet = add(p.from, p.way, p.gone)
    return nil
end

-- The nearest wall that he would come too near to within `far` metres on the way `way`: where, chest-high, how far he
-- can go, and its normal.
local function wall(world, feet, way, far)
    local best, at, normal = nil, nil, nil
    for _, high in ipairs({ CHEST, HEAD }) do
        local from = add(feet, UP, high)
        local hit, n = world.ray(from, add(from, way, far + WIDE / FLAT))
        if hit and math.abs(n[3]) < 0.6 then
            local d = len(sub(hit, from)) - WIDE / math.max(FLAT, -dot(way, n))
            if d < (best or far) then best, at, normal = d, { hit[1], hit[2], feet[3] + CHEST }, n end
        end
    end
    return at, best, normal
end

-- Goes `move` metres level, along walls and not into them. Returns what happened at one, or nil.
local function level(s, world, wish, move)
    local event = nil
    for _ = 1, 2 do
        local far = len(move)
        if far < 1e-5 then return event end
        local way = norm(move)
        local at, d, n = wall(world, s.feet, way, far)
        if at == nil then
            s.feet = add(s.feet, move)
            return event
        end
        if wish.through and wish.dir and dot(wish.dir, n) < -0.25 and s.thick <= 0 then
            local to = Drift.find(world, at, way)
            if to then return enter(s, to, at) end
            s.thick, event = AGAIN, "thick"
        end
        local free = math.max(0, d)
        s.feet = add(s.feet, way, free)
        move = add({ 0, 0, 0 }, way, far - free)
        n = norm(flat(n))
        move = flat(add(move, n, -math.min(0, dot(move, n))))
        s.v = add(s.v, n, -math.min(0, dot(s.v, n)))
    end
    return event
end

-- Away from what he passes too near at his side; in a door both sides count, and he goes through the middle.
local function aside(s, world, dt)
    if len(s.v) < 0.3 then return end
    local way, from = norm(s.v), add(s.feet, UP, CHEST)
    local push = { 0, 0, 0 }
    for k = -1, 1, 2 do
        local side = { way[2] * k, -way[1] * k, 0 }
        local hit = world.ray(from, add(from, side, WIDE))
        if hit then push = add(push, side, len(sub(hit, from)) - WIDE) end
    end
    s.feet = add(s.feet, push, 1 - math.exp(-9 * dt))
end

-- Up or down by `d` metres, and with the ground.
local function high(s, world, wish, d, dt)
    if d > 0 then
        local from = add(s.feet, UP, CHEST)
        local roof = world.ray(from, add(s.feet, UP, Drift.TALL + d))
        if roof then
            if wish.through and wish.up > 0 and s.thick <= 0 then
                local to = Drift.above(world, roof)
                if to then return enter(s, to, roof) end
                s.thick = AGAIN
                s.rise = 0
                return "thick"
            end
            d, s.rise = math.max(0, roof[3] - Drift.TALL - s.feet[3]), 0
        elseif ground(world, s.feet, STEP, TOP) == nil then
            d, s.rise = 0, 0 -- as high as he gets
        end
    end
    local g, _, wet = ground(world, s.feet, STEP, DEEP)
    s.wet = wet == true
    local z = s.feet[3] + d
    s.over = g and math.max(0, z - g[3]) or DEEP
    if g then
        if wish.up == 0 and z - g[3] < LOW then z = g[3] + (z - g[3]) * math.exp(-8 * dt) end
        if z < g[3] then z = wish.up < 0 and g[3] or math.max(z, g[3] - 0.6) end
    end
    s.feet = { s.feet[1], s.feet[2], z }
    return nil
end

-- Every frame. `wish`: { dir = the level way the keys ask for, or nil; up = 1, 0 or -1; through = whether walls are to
-- let him in }. Returns "in" when he goes into a wall, "out" when he has come out, "thick" when there is no other side
-- to be found, or nil.
function Drift.step(s, world, wish, dt)
    s.thick = math.max(0, s.thick - dt)
    if s.pass then return pass_on(s, wish, dt) end
    local top = wish.through and Drift.FAST or Drift.PACE
    local to = wish.dir and add({ 0, 0, 0 }, wish.dir, top) or { 0, 0, 0 }
    s.v = add(s.v, sub(to, s.v), 1 - math.exp(-(wish.dir and 5 or 3.5) * dt))
    s.rise = (s.rise or 0) + (wish.up * Drift.RISE - (s.rise or 0)) * (1 - math.exp(-7 * dt))
    if wish.up == 0 and math.abs(s.rise) < 0.05 then s.rise = 0 end
    local event = level(s, world, wish, add({ 0, 0, 0 }, s.v, dt))
    if s.pass then return event end
    aside(s, world, dt)
    event = high(s, world, wish, s.rise * dt, dt) or event
    if wish.dir and len(s.v) > 0.5 then s.yaw = Drift.turn(s.yaw, math.atan2(-s.v[1], s.v[2]), 7, dt) end
    s.look = s.look - dt
    if s.look <= 0 and s.pass == nil then
        s.look = LOOK
        local kind = fits(world, s.feet, { -math.sin(s.yaw), math.cos(s.yaw), 0 })
        local g = kind == "room" and ground(world, s.feet, CHEST, STRICT)
        if g then s.home = g end
    end
    return event
end

function Drift.turn(yaw, to, rate, dt) return yaw + ((to - yaw + math.pi) % (2 * math.pi) - math.pi) * (1 - math.exp(-rate * dt)) end

-- Where somebody who cannot float is to be put: under him, or where one could last stand.
function Drift.land(s, world)
    local feet = s.feet
    if s.pass then feet = s.pass.gone < s.pass.far / 2 and s.pass.from or s.pass.to end
    local kind = fits(world, feet, { -math.sin(s.yaw), math.cos(s.yaw), 0 })
    local g = kind == "room" and ground(world, feet, CHEST, ABYSS)
    return g or s.home
end

return Drift
