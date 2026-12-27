-- How somebody with wings flies: beats up into the air, goes where the player looks, glides without a beat, dives and
-- takes the speed of it along; past nothing that is solid. The game does not carry a player who is given speed, so
-- whoever flies is moved by the mod (lib/mover.luau).
-- Pure logic, no game calls. `world`: { ray(a, b) -> the first solid place between them and its normal, or nil;
-- water(p, up) -> how high the water stands there, looked for from `up` metres over it, or nil }.

local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm

local Flight = {}

Flight.FLY, Flight.GLIDE, Flight.DIVE = 15, 21, 46 -- metres a second
Flight.BEAT = 0.52 -- seconds from one beat to the next while the key is held
local RISES, FALLS_OFF = 8, 1.6 -- metres a second a beat gives upwards; how much of that is lost in a second
local GRAVITY = 9 -- of a glide, metres a second every second
local SINKS, STALLS = 1.1, 9 -- metres a second she loses gliding, and below which speed she only sinks
local DOWN = 4 -- metres a second straight down, when she glides on the spot
local MIDDLE, WIDE, NEAR = 1.0, 0.75, 0.6 -- metres of her middle over her feet; how near it comes to a wall head on, and along it
local LOW = 0.9 -- metres over the ground and the water that she keeps on the way
local GROUND = 0.5 -- how much of the ground looks up at least: steeper is a wall
local TOP = 400 -- metres over the ground, as high as she gets
local BELOW, BLIND = 600, 0.6 -- metres; seconds without any ground below her: the game may have her
local UP = { 0, 0, 1 }

-- `up`: metres a second she leaves the ground with.
function Flight.new(feet, v, yaw, up)
    return { at = feet, v = { v[1], v[2], math.max(v[3], up or 0) }, yaw = yaw, lift = up or 0, wait = Flight.BEAT, blind = 0, t = 0, way = "fly", over = 0, bank = 0, beats = 0 }
end

local function flat(v) return { v[1], v[2], 0 } end

-- The ground or the water under `p`: how high it is, its normal, and whether it is water.
local function floor(world, p)
    local g, n = world.ray(add(p, UP, MIDDLE), add(p, UP, -BELOW))
    local w = world.water(p, MIDDLE)
    if w and w < p[3] + MIDDLE + 0.5 and w > (g and g[3] or -math.huge) then return w, UP, true end
    return g and g[3], n, false
end

-- Speed for height and height for speed, without a beat.
local function glide(f, wish, dt)
    local speed = len(f.v)
    if speed < STALLS and wish.dir == nil then return add(flat(f.v), UP, -DOWN), 2.2 end
    local pitch = math.max(-0.75, math.min(0.55, wish.dir and math.asin(math.max(-1, math.min(1, wish.look[3]))) or -0.05))
    if speed < STALLS and pitch > -0.1 then pitch = -0.1 end
    local way = wish.dir or norm({ -math.sin(f.yaw), math.cos(f.yaw), 1e-6 })
    speed = math.max(speed, STALLS - 1)
    speed = speed - GRAVITY * math.sin(pitch) * dt - (speed - Flight.GLIDE) * (speed > Flight.GLIDE and 0.16 or 0.55) * dt
    local v = add({ 0, 0, 0 }, { way[1] * math.cos(pitch), way[2] * math.cos(pitch), math.sin(pitch) }, speed)
    return add(v, UP, -SINKS), 3.2
end

local function dive(f, wish)
    local pitch = math.min(-0.45, math.asin(math.max(-1, math.min(1, wish.look[3]))) - 0.15)
    local way = wish.dir or norm({ wish.look[1], wish.look[2], 1e-6 })
    return { way[1] * math.cos(pitch) * Flight.DIVE, way[2] * math.cos(pitch) * Flight.DIVE, math.sin(pitch) * Flight.DIVE }, 1.7
end

-- Every frame. `wish`: { dir = the level way the keys ask for, or nil; look = the way the camera looks; beat = the key was
-- pressed, up = it is held, glide, dive = those are }. Returns "land" when she stands on the ground, "lost" when there
-- is none, else "fly". f.beaten is true in a frame in which she has begun a beat.
function Flight.step(f, world, wish, dt)
    f.t, f.wait, f.beaten = f.t + dt, f.wait - dt, false
    f.way = wish.dive and "dive" or wish.glide and "glide" or "fly"
    if (wish.beat or wish.up and f.wait <= 0) and f.t > 0.12 then
        f.lift, f.wait, f.beaten, f.beats = RISES, Flight.BEAT, true, f.beats + 1
        if f.way == "dive" then f.way = "fly" end
    end
    local want, rate
    if f.way == "dive" then
        want, rate = dive(f, wish)
        f.lift = 0
    elseif f.way == "glide" and f.lift < 2 then
        want, rate = glide(f, wish, dt)
    else
        local speed = len(flat(f.v))
        want, rate = add({ 0, 0, f.lift }, wish.dir or UP, wish.dir and Flight.FLY or 0), wish.dir and 2.6 or 1.9
        -- What a dive has given her she keeps for a while.
        if wish.dir and speed > Flight.FLY then want, rate = add({ 0, 0, f.lift }, wish.dir, math.max(Flight.FLY, speed - 5 * dt / 0.15)), 4 end
    end
    f.lift = f.lift * math.exp(-FALLS_OFF * dt)
    if f.lift < 0.3 then f.lift = 0 end
    f.v = add(f.v, sub(want, f.v), 1 - math.exp(-rate * dt))
    f.v[3] = f.v[3] + (want[3] - f.v[3]) * (1 - math.exp(-3.5 * dt))

    -- Along whatever is in the way.
    for _ = 1, 3 do
        local far = len(f.v) * dt
        if far < 1e-5 then break end
        local way, middle = norm(f.v), add(f.at, UP, MIDDLE)
        local p, n = world.ray(middle, add(middle, way, far + WIDE))
        if p == nil or n[3] >= GROUND and f.v[3] < 0 then break end
        local into = dot(f.v, n)
        if into >= 0 then break end
        if into < -8 and f.bumped == nil then f.bumped = { at = p, hard = -into } end
        f.v, f.wall = add(f.v, n, -into * 1.02), n
    end
    local to = add(f.at, f.v, dt)
    -- What she slides along keeps its distance.
    if f.wall then
        local middle = add(to, UP, MIDDLE)
        local p = world.ray(middle, add(middle, f.wall, -NEAR))
        if p then to = add(to, f.wall, NEAR - len(sub(p, middle))) else f.wall = nil end
    end

    local z, n, wet = floor(world, { to[1], to[2], math.max(to[3], f.at[3]) })
    if z == nil then
        f.blind = f.blind + dt
        if f.blind > BLIND then return "lost" end
        f.over, f.at = TOP, to
        return "fly"
    end
    f.blind, f.wet = 0, wet
    if to[3] - z > TOP and f.v[3] > 0 then f.v[3], to[3] = 0, f.at[3] end
    local sinks = f.way ~= "fly" and f.lift < 1 and not wet
    if to[3] <= z + 0.02 and f.v[3] <= 0 and sinks and n[3] >= GROUND then
        f.fell = -f.v[3]
        f.at, f.over = { to[1], to[2], z }, 0
        return "land"
    end
    if not sinks and to[3] < z + LOW and f.t > 0.4 then
        to[3] = to[3] + (z + LOW - to[3]) * (1 - math.exp(-7 * dt))
        f.v[3] = math.max(f.v[3], 0)
    end
    to[3] = math.max(to[3], z) -- a slow frame can be long
    f.at, f.over = to, to[3] - z

    local before = f.yaw
    local level = flat(f.v)
    local ahead = len(level) > 1.5 and level or f.way ~= "dive" and wish.dir == nil and { wish.look[1], wish.look[2], 0 } or nil
    if ahead and len(ahead) > 0.1 then
        local turn = (math.atan2(-ahead[1], ahead[2]) - f.yaw + math.pi) % (2 * math.pi) - math.pi
        f.yaw = f.yaw + turn * (1 - math.exp(-(len(level) > 1.5 and 7 or 3) * dt))
    end
    local spin = (f.yaw - before) / dt
    f.bank = f.bank + (math.max(-0.9, math.min(0.9, -spin * len(level) * 0.055)) - f.bank) * (1 - math.exp(-5 * dt))
    return "fly"
end

return Flight
