-- Running at a speed that nobody has: how he gets faster, turns and brakes, and what becomes of him at walls, kerbs,
-- edges and over water. The ground is run.luau, the air is leap.luau; the caller puts the player where S.at says.
-- Pure logic: `ray(a, b)` as in run.luau; what it gives third is true when the place is the top of water.

local Gait = require("@/gait")
local Leap = require("@/leap")
local Run = require("@/run")
local add, sub, dot, len, norm, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.rotate

local Sprint = {}

local UP = { 0, 0, 1 }
local GAINS, EASES, BRAKES = 48, 45, 75 -- metres a second, every second: faster; slower because the key is up; stopping
local TURNS, TURNS_MOST = 135, 9 -- radians a second he turns, times his speed; and at most
local SHARP, SHARP_BRAKES = math.rad(95), 95 -- further round than this he brakes for it
local FLOATS = 14 -- metres a second: slower than this he goes under, unless he wants to go on
local STANDS = 2 -- slower than this he stands
local CRASH = 20 -- metres a second from which on a wall ahead is a crash
local BURST = 80 -- metres a second in a dash
local SMOOTHS = 9 -- how fast he gets up a kerb, times a second
local INSTANT = 1000 -- run.luau is not to ease anything: that is done here
local ROOM = 0.6 -- kept free up to a wall in the air
Sprint.FLOATS = FLOATS

local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end

local function runs(ray, feet, velocity) return Run.new(ray, feet, velocity, { rush = INSTANT }) end

-- Begins on the ground, at `velocity`; nil when there is none. `way`: where he looks when he stands.
function Sprint.new(ray, feet, velocity, way)
    local run = runs(ray, feet, velocity)
    if run == nil then return nil end
    local flat = { velocity[1], velocity[2], 0 }
    return { run = run, at = run.at, velocity = flat, speed = len(flat), way = len(flat) > 1 and level(flat) or level(way), lift = 0, brake = 0 }
end

-- The same in the air.
function Sprint.fly(feet, velocity, way)
    local flat = { velocity[1], velocity[2], 0 }
    return { leap = Leap.new(feet, velocity, 12), at = feet, velocity = velocity, speed = len(flat), way = len(flat) > 1 and level(flat) or level(way), lift = 0, brake = 0 }
end

-- From now on straight along `way`, `far` metres, as good as at once or `fast` metres a second.
function Sprint.burst(s, way, far, fast)
    s.burst = { way = level(way), left = far, fast = fast or BURST, kept = s.burst and s.burst.kept or s.speed }
    s.way = s.burst.way
end

local function angle_to(from, to)
    return math.atan2(from[1] * to[2] - from[2] * to[1], dot(from, to))
end

-- How fast he wants to be, and which way.
local function steer(s, wish, top, dt)
    s.brake = math.max(0, s.brake - 4 * dt)
    if wish == nil then
        s.speed = math.max(0, s.speed - BRAKES * dt)
        if s.speed > STANDS + 3 then s.brake = math.min(1, s.brake + 12 * dt) end
        return
    end
    local off = angle_to(s.way, wish)
    local most = math.min(TURNS_MOST, TURNS / math.max(1, s.speed)) * dt
    if math.abs(off) > SHARP and s.speed > 8 then
        s.speed = math.max(7, s.speed - SHARP_BRAKES * dt)
        s.brake = math.min(1, s.brake + 12 * dt)
    elseif s.speed < top then
        s.speed = math.min(top, s.speed + GAINS * dt)
    else
        s.speed = math.max(top, s.speed - EASES * dt)
    end
    s.way = level(rotate(s.way, UP, math.max(-most, math.min(most, off))))
end

local function in_air(s, ray, wish, dt)
    local l = s.leap
    if s.burst then -- straight on, as if there were ground
        local far = math.min(s.burst.left, s.burst.fast * dt)
        local from = add(l.at, UP, 1)
        local p = ray(from, add(from, s.way, far + ROOM))
        if p then far, s.burst.left = math.max(0, len(sub(p, from)) - ROOM), 0 end
        l.at = add(l.at, s.way, far)
        s.burst.left = s.burst.left - far
        s.at, s.velocity = l.at, add({ 0, 0, 0 }, s.way, far / dt)
        if s.burst.left <= 0.01 then
            l.velocity = add({ 0, 0, 0 }, s.way, math.max(6, s.burst.kept))
            s.speed, s.burst = len(l.velocity), nil
        end
        return "air"
    end
    local state = Leap.step(l, ray, wish, dt)
    s.at, s.velocity = l.at, l.velocity
    local flat = { l.velocity[1], l.velocity[2], 0 }
    s.speed = len(flat)
    if s.speed > 1 then s.way = level(flat) end
    if state == "lost" then return "lost" end
    if state == "land" then
        s.fell = -l.velocity[3]
        s.run = runs(ray, l.at, flat)
        if s.run == nil then return "lost" end
        s.leap = nil
        return "land"
    end
    return "air"
end

-- One frame. `wish`: where the keys ask to go, level, or nil; `top`: metres a second he wants to have then. Returns
-- "run"; "air"; "land" on the ground after a flight (S.fell: metres a second); "crash" into something; "stop" when he
-- stands or goes under, and "lost" when there is no ground: the game can have him back.
function Sprint.step(s, ray, wish, top, dt)
    s.lift = s.lift * math.exp(-SMOOTHS * dt)
    if s.leap then return in_air(s, ray, wish, dt) end
    local burst, fast = s.burst, nil
    if burst then
        fast = math.min(burst.fast, burst.left / dt)
    else
        steer(s, wish, top, dt)
        if s.speed < STANDS and wish == nil then return "stop" end
        fast = s.speed
    end
    local before = s.at
    local state = Run.step(s.run, ray, s.way, fast / Run.SPRINT, true, dt)
    s.at, s.velocity = s.run.at, s.run.velocity
    s.lift = s.lift - s.run.step
    if state == "fall" then
        local v = add({ 0, 0, 0 }, s.way, burst and burst.kept + 6 or s.speed)
        s.leap, s.run, s.burst = Leap.new(s.at, v, 12), nil, nil
        s.velocity = v
        return "air"
    end
    local got = len(sub({ s.at[1], s.at[2], 0 }, { before[1], before[2], 0 })) / dt
    if burst then
        burst.left = burst.left - got * dt
        if burst.left > 0.05 and got > 0.5 * fast then return "run" end
        s.burst = nil
        s.speed = got > 0.5 * fast and burst.kept or math.min(burst.kept, got)
        return s.speed < STANDS and wish == nil and "stop" or "run"
    end
    if got < 0.5 * fast and fast > CRASH then
        s.speed = 0
        return "crash"
    end
    if got < 0.97 * fast and got > 1 then -- along a wall
        s.speed, s.way = math.max(got, math.min(fast, 5)), level(s.velocity)
    end
    if state == "stop" then return "stop" end
    local _, _, wet = ray(add(s.at, UP, 0.5), add(s.at, UP, -0.5))
    s.wet = wet == true
    if s.wet and wish == nil and s.speed < FLOATS then return "stop" end
    return "run"
end

return Sprint
