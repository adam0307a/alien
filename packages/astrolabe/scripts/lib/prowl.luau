-- How a beast gets about where the game cannot carry it: running on all fours, leaping twelve metres, hanging on
-- walls and walking on them. The ground is sprint.luau, the walls are climb.luau; the caller puts the player where
-- Prowl.feet says.
-- Pure logic. `world`: { ray(a, b) = what can be climbed, surface(a, b) = what can be run on }, both as in climb.luau.

local Climb = require("@/climb")
local Gait = require("@/gait")
local Sprint = require("@/sprint")
local add, len, norm = Gait.add, Gait.len, Gait.norm

local Prowl = {}

local UP = { 0, 0, 1 }
Prowl.TOP, Prowl.WALKS = 22, 5.5 -- metres a second: with Shift; what the game can do by itself
local ALONG, HIGH = 11.5, 9.5 -- metres a second of a leap: twelve metres far, two and a half high
local OFF_WALL = 13 -- metres a second he leaps off a wall
local CLIMBS, CLIMBS_FAST = 6.5, 11 -- metres a second on a wall
local RUNS_UP = 8 -- as fast as this he runs up a wall that is in his way
local CHEST = 0.9 -- metres over his feet he reaches for a wall
local CEILING = -0.6 -- a surface that faces down more than this he cannot hang on
local STANDS_OFF, BELOW = 0.8, 0.9 -- metres: where his feet are when he lets go of a wall, away from it and down

-- `on`: nil while the game carries him, "ground", "air" or "wall". glides: off a wall his body was put elsewhere in this
-- frame, so it has to glide there.
function Prowl.new(world) return { world = world, on = nil, glides = false } end

local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end

-- He runs from here on. False when there is no ground.
function Prowl.run(p, feet, velocity, way)
    local s = Sprint.new(p.world.surface, feet, velocity, way)
    if s == nil then return false end
    p.sprint, p.climb, p.on = s, nil, "ground"
    return true
end

-- He is in the air from here on.
function Prowl.fly(p, feet, velocity, way) p.sprint, p.climb, p.on = Sprint.fly(feet, velocity, way), nil, "air" end

-- He leaps off the ground along `way`, no slower than he was.
function Prowl.leap(p, feet, speed, way) Prowl.fly(p, feet, add(add({ 0, 0, 0 }, way, math.max(ALONG, speed)), UP, HIGH), way) end

function Prowl.stop(p) p.sprint, p.climb, p.on = nil, nil, nil end

-- Where his soles are, and those of the player.
function Prowl.feet(p)
    if p.climb then return add(add(p.climb.at, p.climb.n, STANDS_OFF), UP, -BELOW) end
    return add(p.sprint.at, UP, p.sprint.lift)
end

function Prowl.velocity(p) return p.climb and p.climb.velocity or p.sprint.velocity end

-- What lib/beast.luau has to know: see Gait.update.
function Prowl.body(p)
    local c, s = p.climb, p.sprint
    if c then return { at = c.at, n = c.n, f = c.f, velocity = c.velocity, jump = c.jump } end
    return { at = add(s.at, UP, s.lift), n = UP, f = s.way, velocity = s.velocity, airborne = s.leap ~= nil, jump = p.glides }
end

local function grip(p, c)
    p.climb, p.sprint, p.on = c, nil, "wall"
    return "grip"
end

local function off(p, velocity, way, event)
    local feet = Prowl.feet(p)
    Prowl.fly(p, feet, velocity, way)
    p.glides = true
    return event
end

local function on_wall(p, k, dt)
    local c, ray = p.climb, p.world.ray
    if k.jump then
        local v = Climb.leap(c, k.aim, OFF_WALL)
        return off(p, v, level(v), "leap")
    end
    local wish = Climb.steer(c, Climb.wish(c.n, k.look, k.side, k.ahead, k.right), k.ahead * 3 + k.right, k.yaw)
    local state = Climb.run(c, ray, wish, k.shift and CLIMBS_FAST or CLIMBS, dt)
    if k.down or c.n[3] < CEILING then return off(p, add({ 0, 0, 0 }, c.n, 2), level(c.f), "off") end
    if state == "lost" then return off(p, c.velocity, level(c.f), "off") end
    if state == "floor" then
        local at, v, way = c.at, c.velocity, level(c.f)
        p.glides = true
        if not Prowl.run(p, at, v, way) then return off(p, v, way, "off") end
        return "top"
    end
    return nil
end

-- One frame. `k`: dir = where the keys ask to go, level, or nil; look, side = the camera's, level; aim = the way it
-- looks; yaw = its yaw; ahead, right = the keys, -1 to 1; shift; jump and down: these keys went down.
-- `aimed`: he flies at somebody, and does not grip a wall. Returns what has happened: "leap", "grip" on a wall, "off" it,
-- "top": over its edge onto the ground, "land" (p.sprint.fell: metres a second), "crash" into something, "end": the game
-- can have him back; or nil.
function Prowl.step(p, k, dt, aimed)
    p.glides = false
    if p.climb then return on_wall(p, k, dt) end
    local s, ray = p.sprint, p.world.ray
    if s.leap then
        local c = not aimed and Climb.from_air(ray, add(s.at, UP, CHEST), s.velocity, dt)
        if c and c.n[3] > CEILING then return grip(p, c) end
    elseif k.jump then
        Prowl.leap(p, s.at, s.speed, k.dir or k.look)
        return "leap"
    elseif k.shift and k.dir and s.speed > RUNS_UP and not s.burst then
        local c = Climb.from_floor(ray, s.at, s.way, s.speed * dt)
        if c then return grip(p, c) end
    end
    local state = Sprint.step(s, p.world.surface, k.dir, k.shift and Prowl.TOP or Prowl.WALKS, dt)
    p.on = s.leap and "air" or "ground"
    if state == "lost" or state == "stop" then return "end" end
    if state == "crash" or state == "land" then return state end
    if s.leap == nil and not s.burst and not k.shift and k.dir and s.speed <= Prowl.WALKS + 0.2 then return "end" end
    return nil
end

-- Where a human can stand who was hanging or flying here: on the ground below. Nil when there is none.
function Prowl.below(p)
    local feet = Prowl.feet(p)
    return (p.world.surface(add(feet, UP, 0.8), add(feet, UP, -300)))
end

return Prowl
