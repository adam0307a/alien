-- A body that walks on legs of its own, as many as it has: foot placement and leg IK, on a surface facing any way.
-- Pure math, no game calls: the caller passes probe(from, n, p) -> point | nil, which finds
-- where a foot meant for p can stand (n: away from the surface, from: under the body).
-- Written in the subset shared by Luau and Lua 5.1 so the tests can run outside the game.
--
-- World axes: +X east, +Y north, +Z up. Right = forward x normal.
--
-- A shape says what walks: { stretch = metres a foot goes ahead of its place and behind it at most, high = metres of the
-- body over the surface, legs = { { rest = { right, ahead }: where its foot belongs, up = metres its foot comes up }, ... },
-- paces = { { speed = metres a second, beat = strides a second, stand = share of a stride that a foot is on the ground,
-- lift = times `up`, starts = { for every leg the share of the stride at which it comes down } }, ... }, slowest first }.
-- Between two paces everything is mixed, so a leg's `starts` should not leap from one to the next.

local Gait = {}

local SETTLED, MOVES = 0.10, 0.25 -- metres a foot may be off its place while the body stands; metres a second from which on it walks
local SHUFFLE = 1.7 -- strides a second while it stands and its feet look for their places
local SNAP_DISTANCE = 5 -- further than this the body was put elsewhere
local LEFT_BEHIND = 1.2 -- a foot this far above or below its place must step
local TURN_RATE, TILT_RATE, GLIDE_RATE = 9, 9, 8
local LANDS = 0.09 -- seconds until the feet are down after a flight

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function add(a, b, k)
    k = k or 1
    return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k }
end

local function sub(a, b)
    return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end

local function dot(a, b)
    return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function len(a)
    return math.sqrt(dot(a, a))
end

local function norm(a)
    local l = len(a)
    if l < 1e-6 then return { 0, 0, 1 } end
    return { a[1] / l, a[2] / l, a[3] / l }
end

local function cross(a, b)
    return {
        a[2] * b[3] - a[3] * b[2],
        a[3] * b[1] - a[1] * b[3],
        a[1] * b[2] - a[2] * b[1],
    }
end

local function mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- `v` turned about the unit vector `axis`.
local function rotate(v, axis, angle)
    local c, s = math.cos(angle), math.sin(angle)
    return add(add({ v[1] * c, v[2] * c, v[3] * c }, cross(axis, v), s), axis, dot(axis, v) * (1 - c))
end

-- Direction of `v` along the surface with normal `n`; nil when it points straight in or out.
local function along(v, n)
    local t = add(v, n, -dot(v, n))
    if len(t) < 1e-3 then return nil end
    return norm(t)
end

Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.along, Gait.rotate = add, sub, dot, len, norm, cross, mix, along, rotate

-- Knee position for a two-bone leg, `upper` and `lower` metres long. The knee bends towards `up`. The second result
-- is the foot, pulled in when the target is out of reach, so the bones never stretch.
function Gait.solve_leg(hip, foot, up, upper, lower)
    local to = sub(foot, hip)
    local dist = len(to)
    local dir = norm(to)
    local d = clamp(dist, math.abs(upper - lower) + 0.01, upper + lower - 0.005)
    local forth = (upper * upper - lower * lower + d * d) / (2 * d)
    local out = math.sqrt(math.max(0, upper * upper - forth * forth))
    local bend = add(up, dir, -dot(up, dir))
    if len(bend) < 1e-3 then
        bend = cross(dir, { 1, 0, 0 })
        if len(bend) < 1e-3 then bend = cross(dir, { 0, 1, 0 }) end
    end
    return add(add(hip, dir, forth), norm(bend), out), add(hip, dir, d)
end

-- Turns the surface frame (n, f, r) towards the wanted one. Tilting carries the forward
-- direction along, so one that walks at a wall ends up facing up it.
local function ease_frame(s, dt, n, f)
    local angle = math.acos(clamp(dot(s.n, n), -1, 1))
    if angle > 1e-4 then
        local axis = cross(s.n, n)
        if len(axis) < 1e-3 then axis = s.r else axis = norm(axis) end
        angle = angle * (1 - math.exp(-TILT_RATE * dt))
        s.n = norm(rotate(s.n, axis, angle))
    end
    s.f = along(s.f, s.n) or s.f
    s.turn = 0
    local want = along(f, s.n)
    if want then
        local off = math.atan2(dot(cross(s.f, want), s.n), dot(s.f, want))
        off = off * (1 - math.exp(-TURN_RATE * dt))
        s.f, s.turn = norm(rotate(s.f, s.n, off)), off / dt
    end
    s.r = norm(cross(s.f, s.n))
end

-- What it does at this speed: beat, stand, lift and starts, between those of the two nearest paces.
function Gait.pace(shape, speed)
    local paces = shape.paces
    local a, b = paces[1], paces[1]
    for _, p in ipairs(paces) do
        a, b = b, p
        if p.speed >= speed then break end
    end
    local k = a == b and 0 or clamp((speed - a.speed) / (b.speed - a.speed), 0, 1)
    local function between(x, y) return x + (y - x) * k end
    local starts = {}
    for i in ipairs(shape.legs) do starts[i] = between(a.starts[i], b.starts[i]) end
    return { beat = between(a.beat, b.beat), stand = between(a.stand, b.stand), lift = between(a.lift, b.lift), starts = starts }
end

-- Where a foot that belongs at `rest` ({ right, ahead }) can stand when the body is over `at`; and how far along the
-- surface that is from its place: a foot on a wall ahead or round an edge is off its place for good and must not keep
-- stepping.
local function foothold(s, leg, at, ahead, probe)
    local place = add(add(add(at, s.r, leg.rest[1]), s.f, leg.rest[2]), ahead)
    local p = probe(at, s.n, place)
    if p == nil then return place, 0, 0 end
    local d = sub(p, place)
    return p, dot(d, s.r), dot(d, s.f)
end

local function plant_all(s, probe)
    for _, leg in ipairs(s.legs) do
        leg.foot, leg.miss_r, leg.miss_f = foothold(s, leg, s.at, { 0, 0, 0 }, probe)
        leg.swing = nil
    end
end

-- `at`: the point on the surface under the body, `n`: its normal, `f`: forward.
function Gait.new(shape, at, n, f, probe)
    local s = {
        shape = shape, at = at, slip = { 0, 0, 0 }, -- `at` while it glides after a change of surface
        n = n, f = along(f, n) or { 0, 1, 0 }, turn = 0, -- radians a second it turns, to the left
        legs = {}, airborne = false, phase = 0, speed = 0, landed = 0, steps = 0, -- steps: so many feet have come down
        front = 0, side = 0, -- how the ground lies under the feet: metres it is higher in front, and on the right
    }
    s.r = norm(cross(s.f, s.n))
    s.pace = Gait.pace(shape, 0)
    for i, l in ipairs(shape.legs) do s.legs[i] = { rest = l.rest, up = l.up, turns = math.floor(-s.pace.starts[i] - s.pace.stand) } end
    plant_all(s, probe)
    return s
end

-- `rate`: how much of its swing a foot does in a second.
local function lift_off(s, leg, rate) leg.swing = { from = sub(leg.foot, s.at), t = 0, rate = rate } end

local function step_on_surface(s, dt, velocity, probe)
    velocity = add(velocity, s.n, -dot(velocity, s.n))
    s.speed = len(velocity)
    s.pace = Gait.pace(s.shape, s.speed)
    local pace, walks, restless = s.pace, s.speed > MOVES, false
    for _, leg in ipairs(s.legs) do
        local d = sub(leg.foot, add(add(s.at, s.r, leg.rest[1]), s.f, leg.rest[2]))
        local r, f, h = dot(d, s.r) - leg.miss_r, dot(d, s.f) - leg.miss_f, math.abs(dot(d, s.n))
        leg.off = math.sqrt(r * r + f * f) + (h > LEFT_BEHIND and h or 0)
        restless = restless or leg.swing ~= nil or leg.off > SETTLED
    end
    local beat = walks and pace.beat or SHUFFLE
    if walks or restless then s.phase = s.phase + beat * dt end
    -- No longer on the ground than the leg is long.
    local stand = math.min(pace.stand, 2 * s.shape.stretch * beat / math.max(s.speed, 0.01))
    if not walks then stand = 0.55 end
    local swings = (1 - stand) / beat

    for i, leg in ipairs(s.legs) do
        local turns = math.floor(s.phase - pace.starts[i] - stand)
        if turns > leg.turns then
            leg.turns = turns
            if leg.swing == nil and (walks or leg.off > SETTLED * 0.5) then lift_off(s, leg, 1 / swings) end
        end
        local swing = leg.swing
        if swing then
            if swing.rate < 1 / LANDS then swing.rate = 1 / swings end
            swing.t = math.min(1, swing.t + dt * swing.rate)
            -- It comes down as far ahead of its place as it will be behind it when it leaves the ground.
            local left = (1 - swing.t) / swing.rate
            local over = add(s.at, velocity, left)
            local ahead = add({ 0, 0, 0 }, velocity, stand / beat / 2)
            local target
            target, leg.miss_r, leg.miss_f = foothold(s, leg, over, ahead, probe)
            local t = swing.t
            leg.foot = add(add(s.at, mix(swing.from, sub(target, over), t * t * (3 - 2 * t))), s.n, math.sin(t * math.pi) * leg.up * pace.lift)
            if t >= 1 then
                leg.swing = nil
                s.steps = s.steps + 1
            end
        end
    end
end

-- Off the ground the feet go where they are asked to: `places`, for every leg { right, ahead, up } from `at`.
local function step_in_air(s, dt, places)
    local k = 1 - math.exp(-12 * dt)
    for i, leg in ipairs(s.legs) do
        leg.swing, leg.miss_r, leg.miss_f = nil, 0, 0
        local p = places and places[i] or { leg.rest[1] * 0.8, leg.rest[2] * 0.8, 0.2 }
        -- The foot moves with the body, only the way into the new place is eased.
        leg.foot = mix(add(leg.foot, s.moved), add(add(add(s.at, s.r, p[1]), s.f, p[2]), s.n, p[3]), k)
    end
end

-- How the ground lies under the feet, eased. Feet that swing count where they come from.
local function lie(s, dt)
    local front, back, left, right, n = 0, 0, 0, 0, #s.legs / 2
    for _, leg in ipairs(s.legs) do
        local h = clamp(dot(leg.swing and leg.swing.from or sub(leg.foot, s.at), s.n), -LEFT_BEHIND, LEFT_BEHIND) / n
        if leg.rest[2] > 0 then front = front + h else back = back + h end
        if leg.rest[1] < 0 then left = left + h else right = right + h end
    end
    local k = 1 - math.exp(-8 * dt)
    s.front = s.front + ((s.airborne and 0 or front - back) - s.front) * k
    s.side = s.side + ((s.airborne and 0 or right - left) - s.side) * k
end

-- One frame. `to`: at, n, f as in Gait.new, velocity (metres a second), airborne, and jump:
-- `at` moved to another surface, so glide there instead of following at once. `feet`: where they go in the air, see above.
function Gait.update(s, dt, to, probe)
    local before = s.at
    local moved = sub(s.at, to.at)
    local teleported = not to.jump and len(sub(moved, s.slip)) > SNAP_DISTANCE
    if to.jump then s.slip = moved elseif teleported then s.slip = { 0, 0, 0 } end
    local fade = math.exp(-GLIDE_RATE * dt)
    s.slip = { s.slip[1] * fade, s.slip[2] * fade, s.slip[3] * fade }
    s.at = add(to.at, s.slip)

    local landed = s.airborne and not to.airborne
    s.airborne = to.airborne == true
    ease_frame(s, dt, to.n, to.f)
    if teleported then plant_all(s, probe) end
    s.moved = teleported and { 0, 0, 0 } or sub(s.at, before)
    lie(s, dt)
    s.landed = landed and 1 or s.landed * math.exp(-7 * dt) -- its legs give way a little

    if s.airborne then
        step_in_air(s, dt, to.feet)
    else
        if landed then
            for _, leg in ipairs(s.legs) do lift_off(s, leg, 1 / LANDS) end
        end
        step_on_surface(s, dt, to.velocity, probe)
    end
end

return Gait
