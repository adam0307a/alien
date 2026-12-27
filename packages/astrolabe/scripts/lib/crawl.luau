-- How something very small gets about: over the ground, up walls, along ceilings, round every ledge and step; it leaps,
-- and falls from any height without harm. The mod carries the player all the time, for the game knows only people.
-- Pure logic. `world`: ray(a, b) -> point, normal | nil, and water(p) -> how high the water stands there | nil.
--
-- The walls are climb.luau, which is made for somebody as tall as a human. Here it is used in a world that is six times
-- as large: what it does at arm's length there happens within a hand's breadth here.

local Climb = require("@/climb")
local Gait = require("@/gait")
local add, sub, dot, len, norm, along = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.along

local Crawl = {}

local GROWN = 6
local UP = { 0, 0, 1 }
Crawl.WALKS, Crawl.RUNS = 1.5, 5.0 -- metres a second
local LEAPS, HOPS, FAR, OFF = 4.6, 2.6, 6.5, 3.2 -- metres a second: up, along at least and at most, and away from a wall
local GRAVITY = 12
local FALLS = 38 -- metres a second at most: something so small is slowed down by the air
local WET = 0.06 -- metres of water it can walk through
local LOST = 12 -- seconds it falls at most
local PIECE = 0.6 -- of the large world: it goes no further than that before it looks again
local FLOOR = 0.75 -- as in climb.luau
local TALL, WIDE = 1.85, 0.34 -- metres: what a human needs to stand somewhere

local function times(v, k) return { v[1] * k, v[2] * k, v[3] * k } end

function Crawl.new(world)
    local function ray(a, b)
        local p, n = world.ray(times(a, 1 / GROWN), times(b, 1 / GROWN))
        if p == nil then return nil end
        return times(p, GROWN), n
    end
    return { world = world, ray = ray, on = nil, v = { 0, 0, 0 } }
end

local function hold(c, p, n, way)
    c.climb = Climb.at(times(p, GROWN), n, way)
    if way and along(way, n) then c.climb.f = along(way, n) end
    c.at, c.n, c.f, c.on, c.v, c.jump = p, n, c.climb.f, n[3] > FLOOR and "floor" or "wall", { 0, 0, 0 }, true
end

-- It is there from now on: on the ground under `feet`, or in the air.
function Crawl.start(c, feet, velocity, way)
    local p, n = c.world.ray(add(feet, UP, 0.6), add(feet, UP, -0.7))
    if p then return hold(c, p, n, way) end
    Crawl.fly(c, feet, velocity, way)
end

function Crawl.stop(c) c.climb, c.on, c.v = nil, nil, { 0, 0, 0 } end

function Crawl.fly(c, at, velocity, way)
    c.climb, c.on, c.at, c.v, c.t = nil, "air", at, velocity, 0
    c.n = c.n or UP
    c.f = way and norm(way) or c.f or { 0, 1, 0 }
end

-- Where the player's soles are kept: as far off the surface as a human is thick, and upright.
function Crawl.feet(c)
    if c.on == "air" then return c.at end
    return add(add(c.at, c.n, 0.6 + 0.4 * math.abs(c.n[3])), UP, -1)
end

local function air(c, dt)
    c.t = c.t + dt
    c.jump = false
    c.v = add(c.v, UP, -GRAVITY * dt)
    if c.v[3] < -FALLS then c.v[3] = -FALLS end
    local next_ = add(c.at, c.v, dt)
    c.n = UP
    local p, n = c.world.ray(c.at, add(next_, norm(c.v), 0.03))
    if p then
        local hard = -dot(c.v, n)
        local v = c.v
        hold(c, p, n, len({ v[1], v[2], 0 }) > 0.5 and { v[1], v[2], 0 } or c.f)
        c.fell = hard
        return n[3] > FLOOR and "land" or "grip"
    end
    local level = c.world.water(next_)
    if level and level > next_[3] + WET then
        c.at = next_
        return "splash"
    end
    c.at = next_
    if c.t > LOST then return "lost" end
    return nil
end

-- As Climb.run, for one to whom a floor is no end: it goes on in pieces until it comes round a corner, for there the keys
-- mean another direction.
local function run(m, ray, wish, speed, dt)
    local pieces = math.max(1, math.ceil(speed * dt / PIECE))
    local jump = false
    for _ = 1, pieces do
        local n = m.n
        local state = Climb.step(m, ray, wish and along(wish, n) or wish, speed, dt / pieces)
        jump = jump or m.jump
        if state == "lost" then return state end
        if m.misses > 0 or wish == nil or dot(n, m.n) < 0.7 then break end
    end
    m.jump = jump
    return nil
end

-- One frame. `k`: look, side = the camera's, level; aim = the way it looks; yaw; ahead, right = the keys, -1 to 1; fast;
-- jump and down: these keys went down. Returns what has happened: "leap", "off" a wall, "corner": it is on another
-- surface, "lost": nothing is under it any more, "land" (c.fell: metres a second) and "grip" at the end of a leap,
-- "wet": the water is too deep to go on, "splash": it has fallen in; or nil.
function Crawl.step(c, k, dt)
    if c.on == "air" then return air(c, dt) end
    local m, before = c.climb, { at = c.at, n = c.n }
    local wish = Climb.steer(m, Climb.wish(m.n, k.look, k.side, k.ahead, k.right), k.ahead * 3 + k.right, k.yaw)
    if k.jump then
        local fast = math.max(HOPS, math.min(FAR, len(c.v) * 1.15))
        local v = times(c.n, c.n[3] > FLOOR and LEAPS or OFF)
        if c.n[3] <= FLOOR and c.n[3] > -0.5 then v = add(v, UP, 2.4) end
        if wish then v = add(v, wish, fast) end
        Crawl.fly(c, add(c.at, c.n, 0.05), v, wish and len({ wish[1], wish[2], 0 }) > 0.3 and { wish[1], wish[2], 0 } or nil)
        return "leap"
    end
    if k.down and c.n[3] <= FLOOR then
        Crawl.fly(c, add(c.at, c.n, 0.05), times(c.n, 1.2), nil)
        return "off"
    end
    local speed = k.fast and Crawl.RUNS or Crawl.WALKS
    local state = run(m, c.ray, wish, speed * GROWN, dt)
    c.jump = m.jump
    if state == "lost" then
        Crawl.fly(c, c.at, times(m.velocity, 1 / GROWN), nil)
        return "lost"
    end
    local at = times(m.at, 1 / GROWN)
    local level = wish and c.world.water(at)
    if level and level > at[3] + WET and level > before.at[3] - 0.5 then -- it stays where it was
        local kept = { before.at, before.n, c.f }
        hold(c, kept[1], kept[2], kept[3])
        return "wet"
    end
    c.at, c.n, c.f = at, m.n, m.f
    c.v = times(m.velocity, 1 / GROWN)
    c.on = c.n[3] > FLOOR and "floor" or "wall"
    if dot(before.n, c.n) < 0.7 then return "corner" end
    return nil
end

-- Whether a human can stand with the soles at `p`.
local function free(world, p)
    if world.ray(add(p, UP, 0.12), add(p, UP, TALL)) then return false end
    for i = 0, 3 do
        local d = { math.cos(i * math.pi / 2) * WIDE, math.sin(i * math.pi / 2) * WIDE, 0 }
        for _, high in ipairs({ 0.45, 1.4 }) do
            local from = add(p, UP, high)
            if world.ray(from, add(from, d)) or world.ray(add(from, d), from) then return false end
        end
    end
    return true
end

-- Where a human can stand near by: right there, or up to three metres away, or under it. Where it is itself when there
-- is no such place.
function Crawl.room(c)
    local world, from = c.world, add(c.at, c.n, 0.08)
    for _, far in ipairs({ 0, 0.5, 1, 1.7, 2.5, 3.2 }) do
        for i = 0, far == 0 and 0 or 7 do
            local d = { math.cos(i * math.pi / 4) * far, math.sin(i * math.pi / 4) * far, 0 }
            local over = add(from, d)
            if far == 0 or world.ray(from, over) == nil then -- not through a wall
                local p, n = world.ray(over, add(over, UP, -300))
                if p and n[3] > 0.6 and free(world, p) then return p end
            end
        end
    end
    local p = world.ray(from, add(from, UP, -300))
    return p or c.at
end

return Crawl
