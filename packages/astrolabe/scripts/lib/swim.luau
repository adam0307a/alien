-- How somebody swims who is at home in the water: where the camera looks, much faster than anybody else, up through the
-- surface and through the air back into it, and out of it where it gets shallow. The mod moves whoever swims so
-- (lib/mover.luau), the game knows nothing of it.
-- Pure logic, no game calls. `world`: { ray(a, b) -> the first solid place between them and its normal, or nil;
-- water(p, up) -> how high the water stands there, looked for from `up` metres over it, or nil }.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local Swim = {}

Swim.EASY, Swim.FAST = 11, 25 -- metres a second
Swim.LEAP = 8 -- metres over the water
Swim.DEEP = 1.35 -- metres of water she needs to begin to swim
Swim.STAYS = 0.9 -- and to go on with it: with one number for both she would swim and stand by turns where it is just so deep
local FALLS = 12 -- metres a second, every second in the air
local FLOATS = 0.45 -- metres her middle lies under the surface when she swims along it
local AHEAD, WIDE, NEAR = 2.2, 0.75, 0.65 -- metres: how far ahead a wall is looked for; how near it comes; when it pushes her away
local BED = 0.6 -- metres her middle stays over the ground
local LOOK_UP = 30 -- metres over her the surface is looked for from
local BELOW, BLIND = 300, 0.6 -- metres; seconds without any ground or water below her
local UP = { 0, 0, 1 }

-- `at`: her middle. `v`: how fast she comes.
function Swim.new(at, v, yaw)
    return { at = at, v = { v[1], v[2], v[3] }, yaw = yaw, air = false, t = 0, blind = 0, under = 0, way = norm({ -math.sin(yaw), math.cos(yaw), 1e-6 }) }
end

-- Along what is in the way, and away from it.
local function slide(s, world, dt)
    for _ = 1, 3 do
        local far = len(s.v) * dt
        if far < 1e-5 then break end
        local way = norm(s.v)
        local p, n = world.ray(s.at, add(s.at, way, far + AHEAD))
        if p == nil or n[3] > 0.5 then break end -- the ground is dealt with below
        local into = dot(s.v, n)
        if into >= 0 or dot(sub(s.at, p), n) + into * dt > WIDE then break end
        if into < -12 and s.bumped == nil then s.bumped = { at = p, hard = -into } end
        s.v, s.wall = add(s.v, n, -into * 1.02), n
    end
    local to = add(s.at, s.v, dt)
    if s.wall then
        local p = world.ray(to, add(to, s.wall, -2 * NEAR)) -- it is remembered for as long as it is beside her
        if p then to = add(to, s.wall, math.max(0, NEAR - len(sub(p, to)))) else s.wall = nil end
    end
    return to
end

-- Every frame. `wish`: { dir = where to, any way in space, or nil; fast = the key for it is held; leap = the key was
-- pressed; face = the way she has to look, or nil: where she goes }.
-- Returns "swim", or "land" when she has ground under her and no water to swim in, or "lost" when there is nothing.
-- s.splash: how hard she went through the surface in this frame, or nil; s.left: true in the frame she leaps in.
function Swim.step(s, world, wish, dt)
    s.t, s.splash, s.left = s.t + dt, nil, false
    local level = world.water(s.at, LOOK_UP) or world.water(s.at, 200)
    local ground = world.ray(add(s.at, UP, 0.5), add(s.at, UP, -BELOW))
    if level and ground and level < ground[3] then level = nil end
    if level == nil and ground == nil then
        s.blind = s.blind + dt
        if s.blind > BLIND then return "lost" end
    else
        s.blind = 0
    end
    local wet = level ~= nil and s.at[3] < level

    if s.air then
        s.v = add(s.v, UP, -FALLS * dt)
        if wish.dir then
            local speed = math.max(6, len({ s.v[1], s.v[2], 0 }))
            local flat = norm({ wish.dir[1], wish.dir[2], 1e-6 })
            local want = { flat[1] * speed, flat[2] * speed, s.v[3] }
            s.v = add(s.v, sub(want, s.v), 1 - math.exp(-1.2 * dt))
        end
        if wet and s.v[3] < 0 then s.air, s.splash = false, -s.v[3] end
    end
    if not s.air then
        if level == nil then
            s.air = true -- the water ends here
        else
            local deep = level - s.at[3]
            local speed = wish.fast and Swim.FAST or Swim.EASY
            local want = wish.dir and add({ 0, 0, 0 }, wish.dir, speed) or { 0, 0, 0 }
            -- Along the surface she stays in it, unless she comes up steeply and fast.
            if deep < FLOATS + 1.2 and want[3] >= -0.5 then want[3] = math.min(want[3], (deep - FLOATS) * 3) end
            s.v = add(s.v, sub(want, s.v), 1 - math.exp(-(wish.dir and 2.8 or 1.6) * dt))
            local flat = len({ s.v[1], s.v[2], 0 })
            if wish.leap and deep < 4 or deep < 0.25 and s.v[3] > 4 then
                local up = math.sqrt(2 * FALLS * (Swim.LEAP + deep))
                local most = math.min(1, 15 / math.max(1, flat))
                s.v = { s.v[1] * most, s.v[2] * most, wish.leap and up or math.min(up, s.v[3]) }
                s.air, s.left, s.splash = true, true, s.v[3]
            end
        end
    end

    local was = s.at
    local to = slide(s, world, dt)
    ground = world.ray(add({ to[1], to[2], math.max(to[3], was[3]) }, UP, 0.5), add(to, UP, -BELOW))
    local bed = ground and ground[3]
    s.bed = bed
    if bed and to[3] < bed + BED then
        local shallow = level == nil or level - bed < Swim.STAYS
        if shallow and (not s.air or s.v[3] <= 0) then
            s.at, s.fell = { to[1], to[2], bed + BED }, s.air and -s.v[3] or 0
            return "land"
        end
        to[3] = bed + BED
        s.v[3] = math.max(0, s.v[3])
    end
    if level and not s.air then to[3] = math.min(to[3], level - 0.02) end
    s.at, s.under = to, level and math.max(0, level - to[3]) or 0

    -- She looks where she goes.
    local speed = len(s.v)
    local ahead = wish.face or speed > 1.2 and norm(s.v) or wish.dir
    if ahead then
        local old = s.yaw
        if dot(ahead, s.way) < -0.9 then ahead = norm(add(ahead, norm(cross(s.way, UP)), 0.6)) end -- right behind her: over her side
        s.way = norm(add(s.way, sub(ahead, s.way), 1 - math.exp(-7 * dt)))
        local flat = { s.way[1], s.way[2], 0 }
        if len(flat) > 0.15 then s.yaw = math.atan2(-flat[1], flat[2]) end
        s.turn = ((s.yaw - old + math.pi) % (2 * math.pi) - math.pi) / dt
    else
        local flat = norm({ s.way[1], s.way[2], 1e-6 }) -- at rest she lies level
        s.way = norm(add(s.way, sub(flat, s.way), 1 - math.exp(-2 * dt)))
        s.turn = 0
    end
    return "swim"
end

return Swim
