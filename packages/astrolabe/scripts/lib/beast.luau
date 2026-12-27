-- How a beast on four legs stands, walks, trots, gallops, leaps and clings to walls: where every piece of it is. Its
-- back bends when it gallops and turns, its head looks where the player looks, tail and feelers come after.
-- lib/gait.luau says where the feet are. Pure math, no game calls; the measures are those of model/izbar.py.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Beast = {}

local HIGH = 0.925 -- metres the middle of the back is over the ground
local CHEST, LOIN, HIPS = 0.37, 0.185, 0.23 -- metres from the middle of the chest, of the loin (both ways) and of the hips to where they bend
local BEHIND = -0.225 -- metres the middle of the loin is behind the middle of the feet
local SHOULDER, HIP = { 0.195, 0.13, -0.09 }, { 0.155, 0.02, -0.03 } -- in the chest, in the hips: { right, ahead, up }
local ARM, FORE, WRIST = 0.35, 0.43, 0.16 -- metres; the wrist is so far over the sole
local THIGH, SHANK, HOCK, TOES = 0.37, 0.37, 0.275, 0.045
local BLADE, RUMP = 0.12, 0.07 -- metres the shoulder blade, and the hip, go along with a foot that is far away
local NECK, NECK_LONG = { 0, 0.36, 0.10 }, 0.40 -- where it begins in the chest, and metres to the head
local JAW, EAR, FEELER = { 0, 0.045, -0.060 }, { 0.080, -0.052, 0.105 }, { 0, 0.232, -0.028 } -- in the head
local TAIL, TAIL_LONG = { 0, -0.30, 0.06 }, { 0.34, 0.32 }
-- The slabs along the back, front to back: on what, where they are hinged, how far they lie down.
local RIDGES = { { "chest", 0.22, 0.280, 0.24 }, { "chest", -0.04, 0.290, 0.18 }, { "chest", -0.31, 0.215, 0.20 }, { "loin", -0.06, 0.165, 0.18 }, { "hips", 0.10, 0.175, 0.16 }, { "hips", -0.12, 0.155, 0.05 } }
Beast.RIDGES = #RIDGES
local STANDS_UP = 0.95 -- radians a slab comes up
local FEEDS = { 0.86, 0.22 } -- shares of a gallop at which the back is bent the most, and the head the highest

-- Legs: front left, front right, hind left, hind right. A walk, a trot, a gallop.
local WALK, TROT, GALLOP = { 0.25, 0.75, 0, 0.5 }, { 0.5, 1, 0, 0.5 }, { 0.46, 0.60, 0, 0.14 }
Beast.SHAPE = {
    stretch = 0.52,
    legs = { { rest = { -0.17, 0.46 }, up = 0.10 }, { rest = { 0.17, 0.46 }, up = 0.10 }, { rest = { -0.16, -0.70 }, up = 0.09 }, { rest = { 0.16, -0.70 }, up = 0.09 } },
    paces = {
        { speed = 0.5, beat = 0.75, stand = 0.68, lift = 1.0, starts = WALK }, { speed = 1.8, beat = 1.2, stand = 0.62, lift = 1.1, starts = WALK },
        { speed = 4, beat = 1.95, stand = 0.46, lift = 1.5, starts = TROT }, { speed = 7, beat = 2.35, stand = 0.40, lift = 1.8, starts = TROT },
        { speed = 12, beat = 2.7, stand = 0.28, lift = 2.3, starts = GALLOP }, { speed = 22, beat = 3.3, stand = 0.22, lift = 2.6, starts = GALLOP },
    },
}
-- Where the feet are in the air, from the place under the body: on the way up, on the way down, and when it reaches for
-- somebody. { right, ahead, up }
local RISES = { { -0.16, 0.80, 0.42 }, { 0.16, 0.86, 0.48 }, { -0.15, -1.22, 0.26 }, { 0.15, -1.16, 0.20 } }
local FALLS = { { -0.17, 0.74, 0.06 }, { 0.17, 0.68, 0.02 }, { -0.15, -0.46, 0.22 }, { 0.15, -0.54, 0.26 } }
local GRABS = { { -0.24, 1.10, 0.72 }, { 0.24, 1.12, 0.76 }, { -0.15, -1.10, 0.30 }, { 0.15, -1.04, 0.26 } }

-- What it does besides walking, each 0 to 1 or in radians; see Beast.update. How fast each comes, times a second.
local MOODS = { jaw = 16, rise = 11, crouch = 9, look = 8, nod = 8, proud = 9, shake = 14, reach = 12, cling = 8 }

local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- A frame { x, y, z } turned in itself: to the left, then up in front, then over to the right.
local function turned(f, yaw, pitch, roll)
    local x, y, z = f.x, f.y, f.z
    if yaw ~= 0 then x, y = rotate(x, z, yaw), rotate(y, z, yaw) end
    if pitch ~= 0 then y, z = rotate(y, x, pitch), rotate(z, x, pitch) end
    if roll and roll ~= 0 then z, x = rotate(z, y, roll), rotate(x, y, roll) end
    return { x = x, y = y, z = z }
end

local function out(at, f, v) return add(add(add(at, f.x, v[1]), f.y, v[2]), f.z, v[3]) end
local function piece(at, f) return { at = at, x = f.x, y = f.y, z = f.z } end

-- A limb from `a` to `b`, with its front to `ahead`.
local function limb(a, b, ahead)
    local y = norm(sub(b, a))
    local z = norm(add(ahead, y, -dot(ahead, y)))
    return { at = a, x = cross(y, z), y = y, z = z }
end

-- Where a joint goes from which a limb `long` metres long has to reach `to`: up to `most` metres nearer.
local function follow(joint, to, long, most)
    local d = sub(to, joint)
    return add(joint, norm(d), math.max(0, math.min(most, len(d) - long + 0.01)))
end

function Beast.new(at, n, f, probe)
    local b = { walk = Gait.new(Beast.SHAPE, at, n, f, probe), t = 0, mood = {}, bend = 0, tail = { 0, 0, 0 }, drag = 0, pitch = 0, wind = 0, gallop = 0, trot = 0, still = 1, up = 0, hangs = 1, lean = 0, gives = 0 }
    for name in pairs(MOODS) do b.mood[name] = 0 end
    return b
end

-- One frame. `to`: as in Gait.update. `mood`, all of it may be left out: jaw = how far it is open; rise = how far the
-- slabs stand up; crouch; look, nod = radians the head is turned to the left, and up; proud = the head is thrown back;
-- shake = it shakes itself; reach = in the air both paws reach for somebody; cling = it hangs on a wall;
-- claw = { side = -1 or 1, k = 0 to 1 }: a paw strikes.
-- Returns { name = { at, x, y, z } }; ear, arm, fore, paw, thigh, shank, hock, toes are lists of the left and the right
-- one, ridge a list from front to back; feet: whether each foot stands; mouth: where its voice comes from.
function Beast.update(b, dt, to, mood, probe)
    local s, m = b.walk, b.mood
    b.t = b.t + dt
    for name, rate in pairs(MOODS) do m[name] = m[name] + ((mood[name] or 0) - m[name]) * (1 - math.exp(-rate * dt)) end
    local flat = len(to.velocity)
    local up = to.airborne and dot(to.velocity, to.n) / math.max(4, flat) or 0
    if to.airborne then
        to.feet = {}
        for i = 1, 4 do to.feet[i] = mix(mix(FALLS[i], RISES[i], smooth(0.5 + up * 0.9)), GRABS[i], m.reach) end
    end
    Gait.update(s, dt, to, probe)
    local t, turns = b.t, 2 * math.pi * s.phase
    -- Eased, so that the back does not snap straight when it leaps out of a gallop.
    local speed, k = to.airborne and 0 or s.speed, 1 - math.exp(-11 * dt)
    local fast = smooth((speed - 7) / 5)
    b.gallop = b.gallop + (fast - b.gallop) * k
    b.trot = b.trot + (smooth((speed - 1.8) / 2) * (1 - fast) - b.trot) * k
    b.still = b.still + ((to.airborne and 0 or 1 - smooth(speed / 1.5)) - b.still) * k
    b.up = b.up + (up - b.up) * k
    b.lean = b.lean + (math.max(-0.3, math.min(0.3, -s.turn * speed * 0.010)) - b.lean) * k
    b.gives = b.gives + (s.landed - b.gives) * (1 - math.exp(-25 * dt))
    local gallop, trot, still = b.gallop, b.trot, b.still
    up = b.up
    b.wind = b.wind + (math.min(1, flat / 18) - b.wind) * (1 - math.exp(-5 * dt))
    b.bend = b.bend + (math.max(-0.42, math.min(0.42, s.turn * 0.14)) - b.bend) * (1 - math.exp(-8 * dt))

    -- The back. flex: 1 = bent like a bow, the hind feet under the belly; -1 = stretched.
    local flex = gallop * math.cos(turns - 2 * math.pi * FEEDS[1]) - 0.75 * up + 0.45 * m.crouch * still
    local pitch = math.atan2(s.front, 1.12) + 0.07 * gallop * math.cos(turns - 2 * math.pi * FEEDS[2]) + 0.60 * math.asin(math.max(-1, math.min(1, up)))
    b.pitch = b.pitch + (pitch - b.pitch) * (1 - math.exp(-20 * dt))
    local bob = 0.035 * gallop * math.cos(2 * turns - 4 * math.pi * 0.37) + 0.018 * trot * math.cos(2 * turns) + 0.006 * still * math.sin(1.9 * t)
    local shaken = 0.34 * m.shake
    local roll = math.atan2(s.side, 0.5) * -0.6 + b.lean + 0.03 * trot * math.sin(turns)
    local high = HIGH - 0.24 * m.crouch - 0.16 * b.gives - 0.05 * gallop - 0.14 * m.cling + 0.05 * m.proud + bob
    local base = { x = s.r, y = s.f, z = s.n }
    local pose = {}
    local loin = turned(base, 0, b.pitch + 0.10 + 0.05 * m.proud, roll + shaken * math.sin(27 * t - 0.9))
    local at = add(add(s.at, s.n, high), s.f, BEHIND - 0.03 * m.crouch)
    local chest = turned(loin, b.bend, -0.08 - 0.15 * flex + 0.10 * m.proud, shaken * 0.8 * (math.sin(27 * t) - math.sin(27 * t - 0.9)))
    local hips = turned(loin, -b.bend, 0.06 + 0.34 * math.max(0, flex) + 0.20 * math.min(0, flex), shaken * 0.8 * (math.sin(27 * t - 1.8) - math.sin(27 * t - 0.9)) + 0.05 * trot * math.sin(turns))
    local middle = add(add(at, loin.y, LOIN), chest.y, CHEST)
    local rump = add(add(at, loin.y, -LOIN), hips.y, -HIPS)
    pose.loin, pose.chest, pose.hips = piece(at, loin), piece(middle, chest), piece(rump, hips)

    -- Neck and head. The head stays as level as it can.
    local look, nod = math.max(-1.1, math.min(1.1, m.look)), math.max(-0.7, math.min(0.6, m.nod))
    local rock = 0.05 * trot * math.sin(2 * turns) - 0.06 * gallop * math.cos(turns)
    local steady = turned(base, 0, 0.35 * b.pitch, 0)
    local neck = turned(steady, 0.5 * look + b.bend, 0.62 - 0.44 * b.wind - 0.48 * m.crouch + 0.35 * nod + 0.30 * m.proud + rock + 0.02 * math.sin(1.9 * t - 0.6) * still, -shaken * 0.6 * math.sin(27 * t + 0.5))
    local throat = out(middle, chest, NECK)
    pose.neck = piece(throat, neck)
    local skull = add(add(throat, neck.y, NECK_LONG), neck.z, 0.012)
    local head = turned(steady, look + b.bend, -0.16 + 0.10 * b.wind + 0.75 * nod + 0.46 * m.proud + 0.12 * m.crouch - 0.5 * rock, -shaken * 1.3 * math.sin(27 * t + 1.2))
    pose.head = piece(skull, head)
    pose.jaw = piece(out(skull, head, JAW), turned(head, 0, 0.05 - 0.72 * m.jaw - 0.05 * b.wind * (1 + math.sin(9 * t)) * 0.5, 0))
    pose.mouth = out(skull, head, { 0, 0.30, -0.06 })
    -- It shuts its eyes for a moment now and then.
    pose.blinks = (t % 4.7) < 0.11 or m.shake > 0.4
    -- The ears turn by themselves; in the wind, and when it is angry, they lie back.
    pose.ear = {}
    local laid = math.max(0.9 * b.wind, 0.75 * m.proud, 0.5 * m.crouch * still)
    for k, side in ipairs({ -1, 1 }) do
        local twitch = 0.10 * math.sin(1.3 * t + 2 * k) + 0.32 * math.max(0, math.sin(0.83 * t + 2.6 * k)) ^ 24
        local f = turned(turned(head, -side * (0.42 + twitch + 0.5 * laid), 0, 0), 0, 0.16 + 1.0 * laid + shaken * math.sin(27 * t + k), side * (0.30 + 0.12 * laid))
        pose.ear[k] = piece(out(skull, head, { side * EAR[1], EAR[2], EAR[3] }), f)
    end
    b.drag = b.drag + (-s.turn * 0.07 - b.drag) * (1 - math.exp(-6 * dt))
    pose.feelers = piece(out(skull, head, FEELER), turned(head, b.drag, 0.07 * math.sin(2.3 * t) + 0.05 * math.sin(3.7 * t + 1) - 0.12 * b.wind + 0.25 * m.proud + 0.5 * shaken * math.sin(27 * t - 1), shaken * math.sin(27 * t - 1.6)))

    -- The slabs lie like scales, and come up one after the other.
    pose.ridge = {}
    local on = { chest = { middle, chest }, loin = { at, loin }, hips = { rump, hips } }
    for i, r in ipairs(RIDGES) do
        local where, f = on[r[1]][1], on[r[1]][2]
        local a = r[4] + STANDS_UP * smooth(1.5 * m.rise - 0.1 * (i - 1)) + 0.03 * math.sin(1.9 * t - 0.5 * i) * still + 0.10 * gallop * math.sin(turns - 0.5 * i) + 0.12 * m.shake * math.sin(27 * t - i)
        local y, z = add(add({ 0, 0, 0 }, f.y, -math.cos(a)), f.z, math.sin(a)), add(add({ 0, 0, 0 }, f.z, math.cos(a)), f.y, math.sin(a))
        pose.ridge[i] = { at = add(add(where, f.y, r[2]), f.z, r[3]), x = cross(y, z), y = y, z = z }
    end

    -- The front legs: the elbow is behind.
    pose.arm, pose.fore, pose.paw, pose.thigh, pose.shank, pose.hock, pose.toes, pose.feet = {}, {}, {}, {}, {}, {}, {}, {}
    for k, side in ipairs({ -1, 1 }) do
        local leg = s.legs[k]
        local swing = leg.swing and math.sin(math.pi * math.min(1, leg.swing.t * 1.15)) or 0
        if to.airborne then swing = 0.75 * (1 - m.reach) end
        local foot, sole = leg.foot, turned(base, 0, -0.95 * swing, 0)
        pose.feet[k] = leg.swing == nil and not to.airborne
        local claw = mood.claw
        if claw and claw.side == side then
            local w = smooth(claw.k * 6) * (1 - smooth((claw.k - 0.72) / 0.28))
            local across = smooth((claw.k - 0.18) / 0.42)
            foot = mix(foot, out(middle, chest, { side * (0.46 - 0.78 * across), 0.62 + 0.26 * math.sin(math.pi * across), 0.10 - 0.62 * across }), w)
            sole = turned(base, side * (-0.5 + 1.0 * across) * w, (0.55 - 0.9 * across) * w - 0.95 * swing * (1 - w), -side * 0.7 * w)
        end
        local shoulder = out(middle, chest, { side * SHOULDER[1], SHOULDER[2], SHOULDER[3] })
        local hand = add(foot, sole.z, WRIST)
        shoulder = follow(shoulder, hand, ARM + FORE, BLADE)
        local elbow, wrist = Gait.solve_leg(shoulder, hand, add(add({ 0, 0, 0 }, s.f, -1), s.r, side * 0.15), ARM, FORE)
        pose.arm[k], pose.fore[k] = limb(shoulder, elbow, chest.y), limb(elbow, wrist, chest.y)
        pose.paw[k] = piece(wrist, sole)
    end
    -- The hind ones: the knee is in front, and the heel stands high behind the toes.
    for k, side in ipairs({ -1, 1 }) do
        local leg = s.legs[2 + k]
        local swing = leg.swing and math.sin(math.pi * math.min(1, leg.swing.t * 1.15)) or 0
        if to.airborne then swing = 0.6 end
        pose.feet[2 + k] = leg.swing == nil and not to.airborne
        local hip = out(rump, hips, { side * HIP[1], HIP[2], HIP[3] })
        local sole = turned(base, 0, -0.9 * swing, 0)
        local toes = add(leg.foot, s.n, TOES)
        local way = sub(hip, toes)
        local lean = norm(add(add({ 0, 0, 0 }, s.n, 0.92), s.f, -0.40 - 0.35 * swing))
        local heel = add(toes, norm(mix(lean, norm(way), 0.8 * smooth((len(way) - 0.70) / 0.26))), HOCK)
        hip = follow(hip, heel, THIGH + SHANK, RUMP)
        local knee, ankle = Gait.solve_leg(hip, heel, add(add({ 0, 0, 0 }, s.f, 1), s.r, side * 0.18), THIGH, SHANK)
        toes = add(toes, sub(ankle, heel)) -- one that cannot reach so far is pulled along
        pose.thigh[k], pose.shank[k], pose.hock[k] = limb(hip, knee, s.f), limb(knee, ankle, s.f), limb(ankle, toes, s.f)
        pose.toes[k] = piece(toes, sole)
    end

    -- The tail: each piece comes a little later than the one before it.
    local want = -s.turn * 0.22 + (0.16 * still + 0.05) * math.sin(1.6 * t) + 0.5 * shaken * math.sin(27 * t - 2.6)
    for i = 1, 3 do
        b.tail[i] = b.tail[i] + (want - b.tail[i]) * (1 - math.exp(-(11 - 3 * i) * dt))
        want = b.tail[i]
    end
    b.hangs = b.hangs + (1 - math.max(b.wind, 0.8 * m.proud, 0.6 * m.rise, to.airborne and 0.8 or 0) - b.hangs) * (1 - math.exp(-9 * dt))
    local hangs = b.hangs
    local wave = 0.10 * gallop * math.sin(turns) + 0.04 * still * math.sin(1.1 * t)
    local from, f = out(rump, hips, TAIL), { x = { -hips.x[1], -hips.x[2], -hips.x[3] }, y = { -hips.y[1], -hips.y[2], -hips.y[3] }, z = hips.z }
    for i, name in ipairs({ "tail_a", "tail_b", "fork" }) do
        f = turned(f, b.tail[i] * 0.8, ({ -0.10 - 0.75 * hangs, 0.10 + 0.22 * hangs, 0.16 + 0.42 * hangs })[i] + wave * (i - 0.5), 0)
        pose[name] = piece(from, f)
        from = add(from, f.y, TAIL_LONG[i] or 0)
    end
    return pose
end

return Beast
