-- The body of one who has no legs and floats: a hood, bells of cloth one under the other, loose veils round each of
-- them, ribbons below, and two hands that are joined to nothing. Every layer hangs from the one over it and comes
-- after it, so that the whole body bends and trails like a jellyfish.
-- Pure math, no game calls. Written in the subset shared by Luau and Lua 5.1 so the tests can run outside the game.
--
-- The lengths are those of the models in model/sisvel.py. All axes are x to the right, y ahead (for a loose veil:
-- away from the body), z up; for a hand y goes along the fingers and z out of the back of it.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Veil = {}

Veil.LOOSE = 5 -- loose veils round a bell
Veil.RIBBONS = 3

local UP = { 0, 0, 1 }
local NECK = 1.800 -- metres over the ground, when he does not move
-- The bells: how far each hangs under the one before; the radius its loose veils hang from; how fast it comes after
-- him; how far the wind of his way bends it, radians for a metre a second; the angle of its first veil.
local BELLS = {
    { down = 0.000, ring = 0.1075, rate = 9.0, bend = 0.026, first = 0.62 },
    { down = 0.305, ring = 0.1975, rate = 5.5, bend = 0.046, first = 0 },
    { down = 0.420, ring = 0.1875, rate = 3.6, bend = 0.066, first = 0.40 },
}
local FRILL = { down = 0.440, ring = 0.130, rate = 2.6, bend = 0.082, long = 0.300 }
local TAIL = { rate = 1.9, bend = 0.096 }
local MOST = 1.15 -- radians a layer is bent at most
local PULSE, PULSE_FAST = 0.62, 1.25 -- beats of the bells in a second: at rest, and on the way
local BOB = 0.045 -- metres he goes up and down on the spot
local OUT_MOST, IN_MOST = 1.15, -0.10 -- how far a loose veil swings: away from him, onto him
local FAR = 12 -- metres a second at which everything is as it is at full speed

local function clamp(v, low, high) return math.max(low, math.min(high, v)) end

local function turned(yaw) return { math.cos(yaw), math.sin(yaw), 0 }, { -math.sin(yaw), math.cos(yaw), 0 } end

local function closer(from, to, rate, dt) return from + (to - from) * (1 - math.exp(-rate * dt)) end

-- `right` without its share along `z`, and what is square to both.
local function square(right, z)
    local x = norm(add(right, z, -dot(right, z)))
    return x, cross(z, x)
end

-- What his hands do. at: right (of the right hand), ahead and up in metres from the ground; along: the way of the
-- fingers, back: the way of the back of the hand; `trail`: how much of it is blown back on the way.
Veil.HANDS = {
    rest = { at = { 0.60, 0.20, 1.24 }, along = { 0.10, 0.42, -0.90 }, back = { 0.80, 0.45, 0.30 }, trail = 1 },
    ahead = { at = { 0.27, 0.72, 1.62 }, along = { -0.12, 1.00, 0.06 }, back = { 0.25, 0, 1.00 }, trail = 0 },
    wide = { at = { 0.72, 0.24, 1.92 }, along = { 0.62, 0.18, 0.80 }, back = { 0.35, -0.90, 0.10 }, trail = 0, claws = true },
    grab = { at = { 0.34, 0.86, 1.52 }, along = { -0.18, 0.95, 0.10 }, back = { 0.30, -0.15, 0.95 }, trail = 0, claws = true },
    fold = { at = { 0.24, 0.10, 1.10 }, along = { -0.25, 0.30, -0.90 }, back = { 0.80, 0.55, 0.10 }, trail = 0 },
}

function Veil.new(feet, yaw)
    local s = { feet = feet, yaw = yaw, t = 0, beat = 0, winds = {}, yaws = {}, swings = {}, hands = {}, spin = 0, flare = 0, tilt = 0, face = 0, nod = 0 }
    for i = 1, 5 do s.winds[i], s.yaws[i] = { 0, 0, 0 }, yaw end
    return s
end

-- Where one layer hangs down to when the wind `v` blows it back.
local function hang(v, bend)
    local flat = { v[1], v[2], 0 }
    local speed = len(flat)
    if speed < 1e-4 then return { 0, 0, -1 } end
    local a = math.min(MOST, speed * bend)
    return { -flat[1] / speed * math.sin(a), -flat[2] / speed * math.sin(a), -math.cos(a) }
end

local function loose(s, i, k, bell, wind, flow, dt)
    local a = bell.first + (k - 1) * 2 * math.pi / Veil.LOOSE
    local out = add(add({ 0, 0, 0 }, bell.x, math.sin(a)), bell.y, math.cos(a))
    -- The beat goes from the top down: together quickly, apart again slowly.
    local p = s.beat - 0.95 * (i - 1)
    local beat = (0.075 + 0.075 * flow) * (math.sin(p) + 0.35 * math.sin(2 * p + 0.6))
    local want = 0.03 + beat + 0.030 * math.sin(s.t * 1.7 + k * 2.3 + i) - dot(wind, out) * 0.040 + clamp(-s.wind_up * 0.060, -0.16, 0.65)
        + math.min(0.35, math.abs(s.spin) * 0.07) + s.flare * (0.95 - 0.12 * i)
    local n = (i - 1) * Veil.LOOSE + k
    s.swings[n] = closer(s.swings[n] or 0, clamp(want, IN_MOST, OUT_MOST), 10 - 1.6 * i, dt)
    local x = cross(out, bell.z)
    return { at = add(bell.at, out, BELLS[i].ring), x = x, y = rotate(out, x, s.swings[n]), z = rotate(bell.z, x, s.swings[n]) }
end

-- One hand comes after its place, and is never quite still.
local function hand(s, side, pose, neck, x, y, flow, dt)
    local sign = side == "R" and 1 or -1
    local sway = pose.trail * flow
    local function out(v) return add(add({ 0, 0, v[3] }, x, v[1] * sign), y, v[2]) end
    local at = { pose.at[1] - 0.10 * sway, pose.at[2] - 0.62 * sway, pose.at[3] + 0.05 * sway }
    local t = s.t + (sign > 0 and 0 or 1.9)
    at = { at[1] + 0.030 * math.sin(t * 1.13), at[2] + 0.035 * math.sin(t * 0.87 + 1), at[3] + 0.045 * math.sin(t * 1.41 + 2) }
    local want = add(add({ s.feet[1], s.feet[2], s.feet[3] }, out(at)), sub(neck, add(s.feet, UP, NECK)), 0.5)
    local along = norm(out(mix(pose.along, { 0.05, -1.0, -0.25 }, sway)))
    local back = out(pose.back)
    local h = s.hands[side]
    if h == nil or len(sub(h.at, want)) > 3 then h = { at = want, along = along, back = back } end
    local k = 1 - math.exp(-7.5 * dt)
    h = { at = add(mix(h.at, want, k), s.moved, 0.80 * (1 - k)), along = mix(h.along, along, k), back = mix(h.back, back, k) }
    s.hands[side] = h
    local w = norm(h.along)
    w = norm(add(w, out({ 0, 0, 1 }), 0.05 * math.sin(t * 1.9)))
    local z = add(h.back, w, -dot(h.back, w))
    z = len(z) > 0.05 and norm(z) or square(x, w)
    return { at = h.at, x = cross(w, z), y = w, z = z }
end

-- Every frame. `feet`: the place on the ground under him, or the same in the air; `v`: metres a second; `yaw`: where he
-- turns to. `mood`: { hands = a name in Veil.HANDS, flare = 0 to 1, how far the veils are thrown open, tilt = radians he
-- leans back, face = radians the hood is turned from his body, nod = the same, up }.
-- Returns where everything is, each { at, x, y, z }: hood, bells[1 to 3], loose[1 to 15], frills[1 to 3], tails[1 to 3],
-- hands.L and hands.R.
function Veil.pose(s, feet, v, yaw, mood, dt)
    s.moved = sub(feet, s.feet)
    if len(s.moved) > 6 then -- put somewhere else: nothing comes after him
        s.hands, s.moved = {}, { 0, 0, 0 }
    end
    s.feet, s.t = feet, s.t + dt
    local flat = len({ v[1], v[2], 0 })
    local flow = math.min(1, flat / FAR)
    s.beat = (s.beat + 2 * math.pi * (PULSE + (PULSE_FAST - PULSE) * math.min(1, flat / 8)) * dt) % (2 * math.pi * 100)
    local off = (yaw - s.yaw + math.pi) % (2 * math.pi) - math.pi
    s.spin = closer(s.spin, off / dt, 6, dt)
    s.yaw = yaw
    s.flare, s.tilt = closer(s.flare, mood.flare or 0, 14, dt), closer(s.tilt, mood.tilt or 0, 12, dt)
    s.face, s.nod = closer(s.face, clamp(mood.face or 0, -0.9, 0.9), 6, dt), closer(s.nod, clamp(mood.nod or 0, -0.5, 0.5), 6, dt)
    s.wind_up = closer(s.wind_up or 0, v[3], 6, dt)
    for i, layer in ipairs({ BELLS[1], BELLS[2], BELLS[3], FRILL, TAIL }) do
        local k = 1 - math.exp(-layer.rate * dt)
        s.winds[i] = mix(s.winds[i], v, k)
        s.yaws[i] = s.yaws[i] + ((yaw - s.yaws[i] + math.pi) % (2 * math.pi) - math.pi) * k
    end

    local bob = BOB * (1 - 0.6 * flow) * math.sin(s.beat - 0.8)
    local right, ahead = turned(yaw)
    -- The hood goes ahead of the rest, so that the middle of him stays over the place.
    local lean = math.min(0.40, 0.034 * len(s.winds[1]))
    local wind = norm({ s.winds[1][1], s.winds[1][2], 1e-6 })
    local neck = add(add({ feet[1], feet[2], feet[3] + NECK + bob - 0.30 * lean }, { wind[1], wind[2], 0 }, lean * math.min(1, len(s.winds[1]))), ahead, -0.20 * s.tilt)

    local out = { bells = {}, loose = {}, frills = {}, tails = {}, hands = {}, bob = bob }
    local at = neck
    for i, b in ipairs(BELLS) do
        local down = hang(s.winds[i], b.bend)
        if i > 1 then at = add(at, out.bells[i - 1].down, b.down) end
        local z = rotate({ -down[1], -down[2], -down[3] }, right, s.tilt * (0.55 - 0.15 * i))
        local x, y = square((turned(s.yaws[i])), z)
        out.bells[i] = { at = at, x = x, y = y, z = z, down = { -z[1], -z[2], -z[3] }, first = b.first }
        for k = 1, Veil.LOOSE do table.insert(out.loose, loose(s, i, k, out.bells[i], s.winds[i], flow, dt)) end
    end

    local last = out.bells[3]
    local root = add(last.at, last.down, FRILL.down)
    local down = hang(s.winds[4], FRILL.bend)
    local after = hang(s.winds[5], TAIL.bend)
    for k = 1, Veil.RIBBONS do
        local a = 0.5 + (k - 1) * 2 * math.pi / Veil.RIBBONS
        local side = add(add({ 0, 0, 0 }, last.x, math.sin(a)), last.y, math.cos(a))
        local wave = 0.10 * math.sin(s.beat - 2.6 - k * 0.5) + 0.05 * math.sin(s.t * 2.3 + k * 2)
        local function layer(way, from, more)
            local z = norm(add({ -way[1], -way[2], -way[3] }, side, -(0.16 + more)))
            local y = norm(add(side, z, -dot(side, z)))
            return { at = from, x = cross(y, z), y = y, z = z }
        end
        out.frills[k] = layer(down, add(root, side, FRILL.ring), wave)
        out.tails[k] = layer(after, add(out.frills[k].at, out.frills[k].z, -FRILL.long), -0.10 + 1.4 * wave)
    end

    -- The hood: it leans into the way, and looks where the player looks.
    local z = norm(add(UP, { wind[1], wind[2], 0 }, 0.55 * lean))
    z = rotate(z, right, s.tilt + s.nod)
    local x, y = square((turned(yaw + s.face)), z)
    out.hood = { at = neck, x = x, y = y, z = z }
    local pose = Veil.HANDS[mood.hands or "rest"]
    for _, side in ipairs({ "L", "R" }) do out.hands[side] = hand(s, side, pose, neck, right, ahead, flow, dt) end
    out.claws = pose.claws == true
    return out
end

return Veil
