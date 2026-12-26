-- The bones of a human made into those of somebody built quite differently: a broad back that leans ahead,
-- arms that reach the ground, short legs. Pure math, no game calls; lib/costume.luau puts the models there.
--
-- The legs stay as long as the human's, or nearly, so that the feet stand where the game puts them. Of the
-- arms only the way every bone points is used. Whoever walks on their knuckles swings them as the human does,
-- lifts the one that goes ahead, and never puts a fist into the ground.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Giant = {}

local UP = { 0, 0, 1 }
local SETTLES = 7 -- how fast the fists go down to the ground and come up again, times a second
local SWING, AHEAD, ASIDE = 1.7, 0.20, 0.10 -- times the human's swing; metres the fists stand before and beside the shoulders
local LIFTS, LIFT_MOST = 0.20, 0.30 -- metres a fist is up for every metre a second it goes ahead, and at most
local NEAR_GROUND = 0.35 -- metres over the ground from which on a fist turns down

-- The joint between two bones from `a` to `b` that points `way`, and where the second one ends.
function Giant.bend(a, b, one, two, way)
    local d = sub(b, a)
    local far = math.max(math.abs(one - two) + 0.01, math.min(one + two - 0.002, len(d)))
    d = len(d) > 1e-6 and norm(d) or { 0, 0, -1 }
    local side = add(way, d, -dot(way, d))
    if len(side) < 1e-3 then side = cross(d, math.abs(d[1]) < 0.9 and { 1, 0, 0 } or { 0, 1, 0 }) end
    local along = (one * one - two * two + far * far) / (2 * far)
    return add(add(a, d, along), norm(side), math.sqrt(math.max(0, one * one - along * along))), add(a, d, far)
end

-- `shape`: legs: times the human's. hips: metres each leg stands further out. back: metres from the hips to the
-- neck. stoop: how far it leans ahead, radians. shoulder, head: { right, ahead, up } from the neck. upper, fore:
-- metres of the arm. fist: from the wrist to the knuckles. round: { { right, ahead, up, radius }, ... } from the
-- neck, what must not sink into the ground when somebody lies there.
function Giant.new(shape)
    local G = {}
    local down, wanted = 1, 1 -- 0 to 1: the fists are on the ground
    local swing, lift = {}, {}

    function G.reset() down, wanted, swing, lift = 1, 1, {}, {} end

    -- Whether he goes on his knuckles; not while the arms do something else.
    function G.knuckles(on) wanted = on and 1 or 0 end

    -- `b`: where the human's bones are; `ground`: under the hips, where the soles are.
    function G.pose(b, ground, dt)
        down = down + (wanted - down) * (1 - math.exp(-SETTLES * dt))
        local p = {}
        local right = norm(sub(b.hipR, b.hipL))
        p.pelvis = add(ground, sub(b.pelvis, ground), shape.legs)
        for _, s in ipairs({ "L", "R" }) do
            local out = s == "R" and shape.hips or -shape.hips
            for _, name in ipairs({ "hip", "knee", "ankle", "toe" }) do
                local at = b[name .. s]
                p[name .. s] = at and add(add(ground, sub(at, ground), shape.legs), right, out)
            end
        end

        -- Somebody who lies there, or has bent down already, does not lean ahead as well.
        local spine = norm(sub(b.neck, b.pelvis))
        local across = norm(sub(b.shoulderR, b.shoulderL))
        local z = rotate(spine, right, -shape.stoop * math.max(0, spine[3]) ^ 2)
        local x = add(across, z, -dot(across, z))
        x = len(x) > 0.1 and norm(x) or right
        local y = cross(z, x)
        p.neck = add(p.pelvis, z, shape.back)
        local function spot(o, side) return add(add(add(p.neck, x, o[1] * (side or 1)), y, o[2]), z, o[3]) end
        p.head = spot(shape.head)

        local flat = { y[1], y[2], 0 }
        flat = len(flat) > 0.2 and norm(flat) or { 0, 1, 0 }
        local aside = cross(flat, UP)
        local floor = ground[3] + shape.fist
        for _, s in ipairs({ "L", "R" }) do
            local side = s == "R" and 1 or -1
            local shoulder = spot(shape.shoulder, side)
            local elbow = add(shoulder, norm(sub(b["elbow" .. s], b["shoulder" .. s])), shape.upper)
            local wrist = add(elbow, norm(sub(b["wrist" .. s], b["elbow" .. s])), shape.fore)
            local bent = sub(elbow, mix(shoulder, wrist, 0.5))

            local forth = dot(sub(b["wrist" .. s], b["shoulder" .. s]), flat)
            local speed = swing[s] and (forth - swing[s]) / dt * SWING or 0
            swing[s] = forth
            lift[s] = (lift[s] or 0) + (math.max(0, math.min(LIFT_MOST, speed * LIFTS)) - (lift[s] or 0)) * (1 - math.exp(-14 * dt))
            local stands = add(add(shoulder, flat, AHEAD + SWING * forth), aside, side * ASIDE)
            stands[3] = floor + lift[s]
            wrist = mix(wrist, stands, down)
            wrist[3] = math.max(wrist[3], floor)
            bent = mix(bent, add(add({ 0, 0, 0 }, flat, -0.45), aside, side * 0.55), down)
            elbow, wrist = Giant.bend(shoulder, wrist, shape.upper, shape.fore, bent)
            p["shoulder" .. s], p["elbow" .. s], p["wrist" .. s] = shoulder, elbow, wrist

            -- The hand goes on as the human's, but on the ground it stands on its knuckles.
            local first, last = b["first" .. s], b["last" .. s]
            local way, thumb = norm(sub(wrist, elbow)), flat
            if first and last and len(sub(first, last)) > 0.01 then
                way, thumb = norm(sub(mix(first, last, 0.5), b["wrist" .. s])), norm(sub(first, last))
            end
            local low = math.max(0, math.min(1, 1 - (wrist[3] - floor) / NEAR_GROUND))
            low = math.max(low, down)
            way = norm(add(mix(way, add({ 0, 0, -1 }, flat, 0.15), low), { 0, 0, -1 }, 0.02))
            thumb = mix(thumb, flat, low)
            p["first" .. s] = add(add(wrist, way, 0.2), thumb, 0.05)
            p["last" .. s] = add(add(wrist, way, 0.2), thumb, -0.05)
        end

        local up = 0
        for _, r in ipairs(shape.round) do up = math.max(up, ground[3] + r[4] - spot(r)[3]) end
        if up > 0 then for _, at in pairs(p) do at[3] = at[3] + up end end
        return p
    end

    return G
end

return Giant
