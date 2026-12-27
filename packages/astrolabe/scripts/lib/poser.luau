-- The bones of a human made into those of somebody with other lengths who is carried at times and lies in the air or in
-- the water in a way of their own: whoever carries them says every frame how the body lies (R.hold). Any limb can be
-- given a way of its own as well, for a throw or a blow (R.limbs). Pure math, no game calls; lib/costume.luau puts the
-- models there.
--
-- What is mixed is the way every bone points, never where its ends are, so no limb gets shorter on the way from one
-- pose to the other.

local Gait = require("@/gait")
local Giant = require("@/giant")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Poser = {}

local UP = { 0, 0, 1 }
local HOLDS, LETS_GO, REACHES = 9, 6, 16 -- how fast a pose is taken, and given up again, times a second; the same for a limb
local NECK = 0.10 -- metres from the neck to the bottom of the skull, by the spine
local TOE = 0.14 -- metres from the ankle to the ball of the foot
local LIES = { pelvis = 0.11, neck = 0.14, head = 0.10, kneeL = 0.06, kneeR = 0.06, shoulderL = 0.07, shoulderR = 0.07 } -- how thick somebody is there who lies on the ground

-- `v` without its share along the unit vector `n`, one long; `other` when nothing is left.
local function square(v, n, other)
    local s = add(v, n, -dot(v, n))
    return len(s) > 1e-3 and norm(s) or other
end

-- `shape`: legs: times the human's. hips: metres each leg stands further out. hip: { out, ahead, up } from the hips to
-- the joint of a leg, for a body that is held. thigh, calf, upper, fore, back: metres. stoop: radians the back leans
-- ahead. shoulder: { out, ahead, up } from the neck. calm: 0 to 1, how little the arms swing on the way.
function Poser.new(shape)
    local R = {}
    local held, weight, wanted = nil, 0, false
    local own = {} -- limb -> { ways, w = 0 to 1, on }

    function R.reset() held, weight, wanted, own = nil, 0, false, {} end

    -- For this frame: { at = where the hips are, x, y, z = the ways to the right, out of the breast and up the back,
    -- look = the way of the face, armL, armR, legL, legR = three ways each, { out, ahead, up } as the body lies }; nil:
    -- they stand or walk like the human.
    function R.hold(pose)
        held, wanted = pose or held, pose ~= nil
        if pose == nil and weight == 0 then held = nil end
    end

    -- For this frame: { armR = three ways, ... }, over whatever else the body does.
    function R.limbs(ways)
        for name, o in pairs(own) do o.on = ways ~= nil and ways[name] ~= nil end
        for name, w in pairs(ways or {}) do
            own[name] = own[name] or { w = 0 }
            own[name].ways, own[name].on = w, true
        end
    end

    function R.held() return weight end

    -- `b`: where the human's bones are; `ground`: under the hips, where the soles are.
    function R.pose(b, ground, dt)
        weight = weight + ((wanted and 1 or 0) - weight) * (1 - math.exp(-(wanted and HOLDS or LETS_GO) * dt))
        if wanted and weight > 0.995 then weight = 1 elseif not wanted and weight < 0.005 then weight, held = 0, nil end
        local k, h = held and weight or 0, held
        local function human(name) return add(ground, sub(b[name], ground), shape.legs) end

        local right = norm(sub(b.hipR, b.hipL))
        local spine = norm(sub(b.neck, b.pelvis))
        local z = rotate(spine, right, -shape.stoop * math.max(0, spine[3]) ^ 2)
        local across = norm(sub(b.shoulderR, b.shoulderL))
        local stands = math.max(0, z[3])
        local p = { pelvis = human("pelvis") }
        if k > 0 then
            p.pelvis = mix(p.pelvis, h.at, k)
            z = norm(add(mix(z, h.z, k), h.z, 1e-3))
            across, right = norm(add(mix(across, h.x, k), h.x, 1e-3)), norm(add(mix(right, h.x, k), h.x, 1e-3))
        end
        local x = square(across, z, right)
        local y = cross(z, x)
        p.neck = add(p.pelvis, z, shape.back)
        local function spot(from, side, v) return add(add(add(from, x, v[1] * side), y, v[2]), z, v[3]) end
        local function way(side, v) return norm(spot({ 0, 0, 0 }, side, v)) end

        -- The neck comes up again out of the lean, so that they look ahead.
        p.head = add(p.neck, norm(add(mix(z, norm(add(UP, y, 0.45)), 0.5 * stands * (1 - k)), y, 0.05)), NECK)
        local up, ahead = b.head_up or z, b.head_ahead or y
        if k > 0 then
            ahead = norm(add(mix(ahead, h.look, k), h.look, 1e-3))
            up = square(add(mix(up, norm(add(z, UP, 0.8)), k), z, 1e-3), ahead, z)
        end
        p.head_up, p.head_ahead = square(up, ahead, z), ahead

        for i, s in ipairs({ "L", "R" }) do
            local side = i == 2 and 1 or -1

            -- The ways of a limb: as the human's, as the body is held, or its own.
            local function ways(name, as_human)
                local out, mine, o = as_human, h and h[name], own[name]
                if k > 0 then for n = 1, 3 do out[n] = norm(add(mix(out[n], way(side, mine[n]), k), way(side, mine[n]), 1e-3)) end end
                if o and o.w > 0 then for n = 1, 3 do out[n] = norm(add(mix(out[n], way(side, o.ways[n]), o.w), way(side, o.ways[n]), 1e-3)) end end
                return out
            end

            local hip = add(human("hip" .. s), right, side * shape.hips)
            local ankle, toe = human("ankle" .. s), b["toe" .. s] and human("toe" .. s)
            local knee, foot = Giant.bend(hip, ankle, shape.thigh, shape.calf, add(sub(human("knee" .. s), mix(hip, ankle, 0.5)), y, 0.05))
            local sole = toe and sub(toe, ankle) or add({ y[1], y[2], 0 }, UP, -0.35)
            local leg = ways("leg" .. s, { norm(sub(knee, hip)), norm(sub(foot, knee)), norm(sole) })
            if k > 0 then hip = mix(hip, spot(p.pelvis, side, shape.hip), k) end
            p["hip" .. s], p["knee" .. s] = hip, add(hip, leg[1], shape.thigh)
            p["ankle" .. s] = add(p["knee" .. s], leg[2], shape.calf)
            p["toe" .. s] = add(p["ankle" .. s], leg[3], TOE)

            local shoulder = spot(p.neck, side, shape.shoulder)
            local one, two = norm(sub(b["elbow" .. s], b["shoulder" .. s])), norm(sub(b["wrist" .. s], b["elbow" .. s]))
            local first, last = b["first" .. s], b["last" .. s]
            local hand, thumb = two, y
            if first and last and len(sub(first, last)) > 0.01 then
                hand, thumb = norm(sub(mix(first, last, 0.5), b["wrist" .. s])), norm(sub(first, last))
            end
            local calm = (shape.calm or 0) * stands
            if calm > 0 then
                local rest = norm(add(add({ 0, 0, 0 }, z, -1), x, 0.12 * side))
                one, two = norm(mix(one, rest, calm)), norm(mix(two, norm(add(rest, y, 0.25)), calm))
            end
            local arm = ways("arm" .. s, { one, two, hand })
            local elbow = add(shoulder, arm[1], shape.upper)
            local wrist = add(elbow, arm[2], shape.fore)
            p["shoulder" .. s], p["elbow" .. s], p["wrist" .. s] = shoulder, elbow, wrist
            local across_hand = square(mix(thumb, y, k), arm[3], x)
            p["first" .. s], p["last" .. s] = add(add(wrist, arm[3], 0.16), across_hand, 0.04), add(add(wrist, arm[3], 0.16), across_hand, -0.04)
        end
        for name, o in pairs(own) do
            o.w = o.w + ((o.on and 1 or 0) - o.w) * (1 - math.exp(-REACHES * dt))
            if not o.on and o.w < 0.01 then own[name] = nil end
        end

        -- Whoever lies there does not sink into the ground.
        if stands < 0.7 and k == 0 then
            local over = 0
            for name, r in pairs(LIES) do over = math.max(over, ground[3] + r - p[name][3]) end
            if over > 0 then for name, at in pairs(p) do if name ~= "head_up" and name ~= "head_ahead" then at[3] = at[3] + over end end end
        end
        return p
    end

    return R
end

return Poser
