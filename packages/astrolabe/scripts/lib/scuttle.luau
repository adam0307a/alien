-- The body of a beetle that is eighteen centimetres long: six legs that go three by three, a head with two lenses that
-- turn and slide, feelers with tools at their tips, wheels under a glass on its back.
-- Pure math, no game calls. Written in the subset shared by Luau and Lua 5.1 so the tests can run outside the game.
--
-- The lengths are those of the models in model/minzu.py. Axes: x right, y ahead, z up; a leg, a feeler, a tool, a barrel
-- and the crown go along y from where they are joined.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Scuttle = {}

local HIGH = 0.062 -- metres its middle is over the ground
local BELLY, CHEST, HEAD = { 0, -0.024, 0 }, { 0, 0.025, 0.004 }, { 0, 0.055, 0.006 }
local LENS = { 0.0198, 0.0200, 0.0060 } -- on the head: where a barrel begins
local OUT, SLIDES = 0.20, 0.0110 -- radians a barrel looks to its side; metres it comes out
local JAW, FEELER = { 0.0070, 0.0225, -0.0085 }, { 0.0118, 0.0075, 0.0222 }
local STEM = 0.072 -- metres from the root of a feeler to its tool
local CROWN = { 0, -0.0585, 0.0035 }
-- The wheels in their cup, on the belly: where, how fast each turns, radians a second.
local WHEELS = { { -0.0050, -0.0165, 0.0112, 0.9 }, { 0.0098, 0.0015, 0.0146, -1.35 }, { -0.0088, 0.0092, 0.0128, 5.2 } }
-- Legs: where one is joined, and where its foot stands; the left ones first. `first`: this one goes with the first three.
local LEGS = {}
for i, l in ipairs({ { 0.0250, 0.0440, 0.066, 0.098 }, { 0.0310, 0.0230, 0.090, 0.022 }, { 0.0290, 0.0030, 0.078, -0.066 } }) do
    for side = -1, 1, 2 do table.insert(LEGS, { hip = { side * l[1], l[2], -0.007 }, rest = { side * l[3], l[4] }, first = (i % 2 == 1) == (side < 0), side = side }) end
end
Scuttle.LEGS = #LEGS
local THIGH, SHANK = 0.54, 0.82 -- tenths of a metre: the solver counts in larger ones
local STAND = 0.56 -- share of a stride in which a foot is on the ground
local STRIDE, LIFT = 0.027, 0.020 -- metres a foot goes ahead and back of its place at most; how high it is lifted
local MOST = 8 -- strides in a second: more cannot be seen
local TILTS, TURNS, SETTLES = 16, 14, 15 -- how fast it gets used to another surface, another way, another place
local JUMP = 0.30 -- metres in one frame: further than that it was put somewhere else

local function clamp(v, low, high) return math.max(low, math.min(high, v)) end
local function closer(from, to, rate, dt) return from + (to - from) * (1 - math.exp(-rate * dt)) end
local function smooth(k) k = clamp(k, 0, 1) return k * k * (3 - 2 * k) end

function Scuttle.new(to) return { at = to.at, n = to.n, f = to.f, off = { 0, 0, 0 }, t = 0, beat = 0, steps = 0, size = 0, air = 0, nod = 0, look = 0, slide = { 0, 0 }, shut = { 0, 0 }, turn = { 0, 0 }, crouch = 0, work = 0 } end

local function turned(v, from, to, k)
    local axis, cos = cross(from, to), clamp(dot(from, to), -1, 1)
    local angle = math.acos(cos)
    if angle < 1e-4 then return v end
    if len(axis) < 1e-3 then axis = cross(from, math.abs(from[1]) < 0.8 and { 1, 0, 0 } or { 0, 1, 0 }) end
    return rotate(v, norm(axis), angle * k)
end

-- What it does by itself while nothing happens: every few seconds it sets one of its lenses, and blinks.
local function idle(t)
    local round = t / 3.7
    local k, one = (round - math.floor(round)) * 3.7, math.floor(round) % 2 + 1
    local slide = { 0.25, 0.25 }
    slide[one] = 0.25 + 0.45 * smooth(k / 0.35) * smooth((3.0 - k) / 0.4)
    local wink = (t % 4.9) < 0.11
    return slide, wink
end

-- Goes on by `dt`. `to`: { at = where it stands, n = away from the surface, f = the way it looks, velocity, air = it is in
-- the air }. `mood`, all may be missing: look, nod = radians its head is turned to the left and up; slide = { left,
-- right }: how far the lenses are out, 0 to 1; shut = the same for their lids; work = its feelers are busy with
-- something, 0 to 1; hold = it holds on to somebody and kicks; crouch.
-- Returns where every part is, { at, x, y, z } each, and lists of those that there are two, three or six of.
function Scuttle.update(s, dt, to, mood)
    s.t = s.t + dt
    -- Where: round a corner it is put onto the other surface at once, and glides there.
    local jumped = sub(add(s.at, s.off), to.at)
    if len(jumped) > JUMP then s.off = { 0, 0, 0 } elseif len(sub(to.at, s.at)) > len(to.velocity) * dt * 1.5 + 0.01 then s.off = jumped end
    s.at = to.at
    local rest = math.exp(-SETTLES * dt)
    s.off = { s.off[1] * rest, s.off[2] * rest, s.off[3] * rest }
    local k = 1 - math.exp(-TILTS * dt)
    s.f = turned(s.f, s.n, to.n, k)
    s.n = norm(turned(s.n, s.n, to.n, k))
    local want = add(to.f, s.n, -dot(to.f, s.n))
    if len(want) > 1e-3 then s.f = turned(s.f, norm(add(s.f, s.n, -dot(s.f, s.n))), norm(want), 1 - math.exp(-TURNS * dt)) end
    s.f = norm(add(s.f, s.n, -dot(s.f, s.n)))
    local z, y = s.n, s.f
    local x = cross(y, z)

    s.air = closer(s.air, to.air and 1 or 0, 14, dt)
    s.crouch = closer(s.crouch, mood.crouch or 0, 10, dt)
    s.work = closer(s.work, mood.work or 0, 9, dt)
    s.look, s.nod = closer(s.look, clamp(mood.look or 0, -0.9, 0.9), 9, dt), closer(s.nod, clamp(mood.nod or 0, -0.45, 0.6), 9, dt)

    -- The legs.
    local flat = add(to.velocity, z, -dot(to.velocity, z))
    local speed = to.air and 0 or len(flat)
    local way = { dot(flat, x), dot(flat, y) }
    local reach = math.min(STRIDE, speed * 0.10)
    s.size = closer(s.size, mood.hold and STRIDE * 0.8 or reach, 12, dt)
    local rate = mood.hold and MOST * 0.8 or reach > 1e-4 and math.min(MOST, speed * STAND / (2 * reach)) or s.size > 0.002 and 3 or 0
    local before = s.beat
    s.beat = s.beat + rate * dt
    if not to.air and not mood.hold and speed > 0.05 and math.floor(s.beat * 2) > math.floor(before * 2) then s.steps = s.steps + 1 end
    local dir = speed > 0.02 and { way[1] / speed, way[2] / speed } or { 0, 1 }
    if mood.hold then dir = { 0, 1 } end

    local bob = 0.0022 * math.sin(s.beat * 4 * math.pi) * s.size / STRIDE
    local high = HIGH + bob - 0.022 * s.crouch + 0.0012 * math.sin(s.t * 2.1)
    local root = add(add(s.at, s.off), z, high)
    local lean = clamp(-0.05 * speed / 5 + 0.10 * s.crouch, -0.2, 0.2)
    local by, bz = rotate(y, x, lean), rotate(z, x, lean)
    local function out(p) return add(add(add(root, x, p[1]), by, p[2]), bz, p[3]) end
    local function at(p) return { at = out(p), x = x, y = by, z = bz } end

    local pose = { belly = at(BELLY), chest = at(CHEST), wheel = {}, thigh = {}, shank = {}, barrel = {}, lid = {}, jaw = {}, feeler = {}, tool = {}, foot = {}, shut = {} }
    for i, w in ipairs(WHEELS) do
        -- The last one goes to and fro, as in a watch; all of them faster when it is busy.
        local a = i == 3 and 1.1 * math.sin(s.t * w[4] * 1.2) or w[4] * (s.t + 2.2 * s.beat * 0.4)
        pose.wheel[i] = { at = out(add(BELLY, w)), x = rotate(x, bz, a), y = rotate(by, bz, a), z = bz }
    end
    local wind = 0.8 * s.t + 1.5 * s.beat
    pose.crown = { at = out(add(BELLY, CROWN)), x = rotate({ -x[1], -x[2], -x[3] }, by, wind), y = { -by[1], -by[2], -by[3] }, z = rotate(bz, by, wind) }

    for i, l in ipairs(LEGS) do
        local p = (s.beat + (l.first and 0 or 0.5)) % 1
        local along, up
        if p < STAND then
            along, up = 1 - 2 * p / STAND, 0
        else
            local q = (p - STAND) / (1 - STAND)
            along, up = -1 + 2 * smooth(q), math.sin(q * math.pi)
        end
        local share = s.size / STRIDE
        local foot = { l.rest[1] + dir[1] * along * s.size, l.rest[2] + dir[2] * along * s.size, 0 }
        -- In the air it stretches them to all sides, and back.
        foot[1] = foot[1] * (1 + 0.06 * s.air)
        foot[2] = foot[2] - 0.030 * s.air
        local lifted = LIFT * up * math.min(1, share * 1.4) + 0.030 * s.air + (mood.hold and i <= 2 and 0.020 * (1 + math.sin(s.t * 31 + i * 3)) or 0)
        -- When it works it holds one foot before it, now this one, now that.
        if i <= 2 and s.work > 0.01 then
            local b = math.max(0, math.sin(s.t * 6 + i * math.pi)) * s.work
            foot[1], foot[2], lifted = foot[1] * (1 - 0.45 * b), foot[2] + 0.004 * b, lifted + 0.050 * b
        end
        local hip = out(l.hip)
        local to_foot = add(add(add(add(s.at, s.off), x, foot[1]), y, foot[2]), z, lifted)
        local side = add(add(add({ 0, 0, 0 }, bz, 1), x, l.side * 0.35), by, l.rest[2] > 0.05 and 0.12 or l.rest[2] < 0 and -0.15 or 0)
        local d = sub(to_foot, hip)
        local knee, tip = Gait.solve_leg({ 0, 0, 0 }, { d[1] * 10, d[2] * 10, d[3] * 10 }, side, THIGH, SHANK)
        local ky = norm(knee)
        local kz = norm(add(side, ky, -dot(side, ky)))
        pose.thigh[i] = { at = hip, x = cross(ky, kz), y = ky, z = kz }
        local sy = norm(sub(tip, knee))
        local sz = norm(add(side, sy, -dot(side, sy)))
        pose.shank[i] = { at = add(hip, knee, 0.1), x = cross(sy, sz), y = sy, z = sz }
        pose.foot[i] = add(hip, tip, 0.1)
    end

    -- The head, and what is on it.
    local slide, wink = idle(s.t)
    slide = mood.slide or slide
    local hx, hy, hz = rotate(x, bz, s.look), rotate(by, bz, s.look), bz
    hy, hz = rotate(hy, hx, s.nod), rotate(hz, hx, s.nod)
    local neck = out(HEAD)
    local function on(p) return add(add(add(neck, hx, p[1]), hy, p[2]), hz, p[3]) end
    pose.head = { at = neck, x = hx, y = hy, z = hz }
    for i = 1, 2 do
        local side = i == 1 and -1 or 1
        s.slide[i] = closer(s.slide[i], slide[i], 13, dt)
        s.turn[i] = s.slide[i] * 4.2 -- it turns as it comes out
        s.shut[i] = closer(s.shut[i], mood.shut and mood.shut[i] or wink and 1 or 0, 40, dt)
        local by_, bx_ = rotate(hy, hz, -side * OUT), rotate(hx, hz, -side * OUT)
        local a = side * s.turn[i]
        pose.barrel[i] = { at = add(on({ side * LENS[1], LENS[2], LENS[3] }), by_, SLIDES * s.slide[i]), x = rotate(bx_, by_, a), y = by_, z = rotate(hz, by_, a) }
        pose.shut[i] = s.shut[i] > 0.5

        local open = 0.18 + 0.10 * math.sin(s.t * 1.7) + 0.30 * s.work * math.abs(math.sin(s.t * 9)) + (mood.hold and 0.4 * math.abs(math.sin(s.t * 14)) or 0)
        local jy, jx = rotate(hy, hz, -side * open), rotate(hx, hz, -side * open)
        jy = rotate(jy, jx, -0.25)
        -- The left one is the right one turned over.
        local jz = cross(jx, jy)
        pose.jaw[i] = { at = on({ side * JAW[1], JAW[2], JAW[3] }), x = { jx[1] * side, jx[2] * side, jx[3] * side }, y = jy, z = { jz[1] * side, jz[2] * side, jz[3] * side } }

        -- A feeler: up and ahead and to the side; back in the wind of its way; down to what it works at.
        local sway = 0.10 * math.sin(s.t * 1.9 + i * 2.4) + 0.05 * math.sin(s.t * 5.3 + i)
        local busy = s.work * (0.5 + 0.10 * math.sin(s.t * 21 + i * 2))
        local fy = norm(add(add(add({ 0, 0, 0 }, hz, 0.80 - 0.62 * busy), hy, 0.62 - 0.11 * math.min(5, speed) + sway + 0.75 * busy), hx, side * (0.40 - 0.20 * busy + 0.5 * sway)))
        local fz = norm(add(hz, fy, -dot(hz, fy)))
        if dot(hz, fy) > 0.98 then fz = norm(add({ -hy[1], -hy[2], -hy[3] }, fy, dot(hy, fy))) end
        fz = { fz[1], fz[2], fz[3] }
        local root_ = on({ side * FEELER[1], FEELER[2], FEELER[3] })
        pose.feeler[i] = { at = root_, x = cross(fy, fz), y = fy, z = fz }
        local ty = norm(add(add(fy, hy, 0.55), hz, -0.25 - 0.3 * busy))
        local spin = (i == 1 and 1 or 0) * s.work * s.t * 12 -- it screws something
        local tx = norm(add(hx, ty, -dot(hx, ty)))
        pose.tool[i] = { at = add(root_, fy, STEM), x = rotate(tx, ty, spin), y = ty, z = rotate(cross(tx, ty), ty, spin) }
    end
    pose.eye = add(add(neck, hy, 0.045), hz, 0.006)
    pose.back = out({ 0, -0.03, 0.05 })
    return pose
end

return Scuttle
