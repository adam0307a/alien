-- The bones of a human made into those of somebody who runs on two blades: a narrow back that leans ahead, the
-- knees in front, and below each knee one curved blade that stands where the human's toes stand. Pure math, no
-- game calls; lib/costume.luau puts the models there.
--
-- Faster than a human the stride is his own: whoever carries him says every frame where the soles are and how fast
-- he is (R.run). The bones of the human do not count then, only how they lie to each other: the game moves them
-- after the mod has moved the player, and at sixty metres a second one picture is two metres.

local Gait = require("@/gait")
local Giant = require("@/giant")
local add, sub, dot, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Racer = {}

local UP = { 0, 0, 1 }
local SETTLES, STRIKES = 11, 26 -- how fast one way of standing goes over into the other, times a second; when he strikes
local TOE, ANKLE = 0.035, 0.10 -- metres these bones of a human are over the ground when the sole is on it
local FAST_FROM, FAST = 8, 34 -- metres a second: he begins to stretch, and lies in the wind
local STRIDE, STRIDE_FAST = 0.40, 0.80 -- metres a blade goes ahead of the hips and behind them
local LIFT, LIFT_FAST = 0.24, 0.42 -- metres it comes up
local LOW, LOW_FAST = 0.985, 0.900 -- metres the hips are over the ground
local LEAN, LEAN_FAST = 0.52, 0.98 -- radians the back leans ahead
local NECK = 0.17 -- metres from the neck to the bottom of the skull

local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- `v` without its share along the unit vector `n`.
local function off(v, n) return add(v, n, -dot(v, n)) end

-- How many strides he makes in a second at that speed: no more than the eye can follow.
function Racer.beat(speed) return 1.35 + 1.95 * smooth(speed / FAST) end

-- `shape`: legs: times the human's. hips: metres each leg stands further out. thigh, blade, upper, fore: metres.
-- back: metres from the hips to the neck. stoop: how far it leans ahead, radians. shoulder: { right, ahead, up }
-- from the neck.
function Racer.new(shape)
    local R = {}
    local run, weight = nil, 0 -- what he was told last; 0 to 1: how much of it is seen
    local wanted = 0
    local shake, age = 0, 0

    function R.reset() run, weight, wanted, shake = nil, 0, 0, 0 end

    -- For this frame: { feet = where the soles are, way = level, speed, phase = strides so far, brake = 0 to 1,
    -- air = he is off the ground, strike = -1 to 1: the left or the right arm is held out }. Nil: he stands or walks.
    function R.run(state)
        run, wanted = state or run, state and 1 or 0
    end

    -- He trembles, that many metres to either side.
    function R.shiver(much) shake = much end

    -- `b`: where the human's bones are; `ground`: under the hips, where the soles are.
    function R.pose(b, ground, dt)
        age = age + dt
        weight = weight + (wanted - weight) * (1 - math.exp(-(wanted == 1 and run.strike ~= 0 and STRIKES or SETTLES) * dt))
        if wanted == 1 and weight > 0.99 then weight = 1 end
        if wanted == 0 and weight < 0.01 then weight, run = 0, nil end
        local k = run and weight or 0
        if run and wanted == 1 then ground = run.feet end
        ground = add(add(ground, { 1, 0, 0 }, shake * math.sin(age * 83)), { 0, 1, 0 }, shake * math.sin(age * 97 + 1))
        local under = { b.pelvis[1], b.pelvis[2], b.pelvis[3] - math.max(0.05, b.pelvis[3] - ground[3]) }
        if run and wanted == 1 then under = { b.pelvis[1], b.pelvis[2], math.min(b.ankleL[3], b.ankleR[3]) - ANKLE } end
        local function human(name) return add(ground, sub(b[name], under), shape.legs) end

        -- How he stands: like the human, leaning ahead. Somebody who lies there or has bent down does not lean.
        local right = norm(sub(b.hipR, b.hipL))
        local spine = norm(sub(b.neck, b.pelvis))
        local across = norm(sub(b.shoulderR, b.shoulderL))
        local pelvis = human("pelvis")
        local z = rotate(spine, right, -shape.stoop * math.max(0, spine[3]) ^ 2)
        local stands = math.max(0, z[3])

        -- How he runs.
        local fast, turn, way, side, seat = 0, 0, nil, nil, nil
        if k > 0 then
            fast = smooth((run.speed - FAST_FROM) / (FAST - FAST_FROM))
            turn = run.phase * 2 * math.pi
            way = run.way
            side = { way[2], -way[1], 0 }
            local lean = LEAN + (LEAN_FAST - LEAN) * fast - 0.95 * run.brake
            local up = norm(add({ way[1] * math.sin(lean), way[2] * math.sin(lean), math.cos(lean) }, side, 0.05 * math.sin(turn)))
            local low = LOW + (LOW_FAST - LOW) * fast - 0.16 * run.brake + 0.045 * math.cos(2 * turn)
            seat = add(add(ground, UP, low), way, -0.22 * fast - 0.20 * run.brake)
            pelvis = mix(pelvis, seat, k)
            z = norm(mix(z, up, k))
            right = norm(add(mix(right, side, k), side, 1e-3))
            across = norm(add(mix(across, add(side, way, 0.22 * math.sin(turn) * (1 - 0.6 * fast)), k), side, 1e-3))
        end
        local p = { pelvis = pelvis }
        local x = norm(off(across, z))
        local y = cross(z, x)
        p.neck = add(p.pelvis, z, shape.back)
        local function spot(v) return add(add(add(p.neck, x, v[1]), y, v[2]), z, v[3]) end
        -- The neck comes up again out of the lean, so that he looks ahead.
        local rise = norm(add(mix(z, norm(add(UP, y, 0.75)), 0.55 * stands), y, 0.08))
        p.head = add(p.neck, rise, NECK)
        local level = k > 0 and way or nil
        if b.head_up and b.head_ahead then
            p.head_up, p.head_ahead = b.head_up, b.head_ahead
            if level then
                p.head_ahead = norm(add(mix(b.head_ahead, add(level, UP, -0.10), k), level, 1e-3))
                p.head_up = norm(off(mix(b.head_up, UP, k), p.head_ahead))
            end
        end

        for i, s in ipairs({ "L", "R" }) do
            local out = i == 2 and 1 or -1
            -- The blade stands where the lowest part of the human's foot is.
            local ankle, toe = human("ankle" .. s), b["toe" .. s] and human("toe" .. s)
            local tip = toe and { toe[1], toe[2], math.min(toe[3] - TOE * shape.legs, ankle[3] - ANKLE * shape.legs) }
                or add(ankle, UP, -ANKLE * shape.legs)
            if stands > 0.5 then tip[3] = math.max(tip[3], ground[3]) end
            local hip = add(human("hip" .. s), right, out * shape.hips)
            if k > 0 then
                hip = mix(hip, add(add(seat, side, out * (0.095 + shape.hips)), UP, -0.02), k)
                local a = turn + (i == 2 and math.pi or 0)
                local reach = STRIDE + (STRIDE_FAST - STRIDE) * fast
                local forth, high = -reach * math.cos(a) - 0.10 * fast, 0
                if math.sin(a) > 0 then high = (LIFT + (LIFT_FAST - LIFT) * fast) * math.sin(a) * (1 + 0.45 * math.cos(a)) end
                if run.air then -- one ahead, one behind, off the ground
                    forth, high = i == 2 and 0.62 or -0.66, i == 2 and 0.40 or 0.46
                end
                forth, high = forth + (0.52 + 0.16 * out - forth) * run.brake, high * (1 - run.brake)
                tip = mix(tip, add(add(add(ground, way, forth), side, out * (0.085 - 0.03 * fast)), UP, high), k)
            end
            local knee, foot = Giant.bend(hip, tip, shape.thigh, shape.blade, add(y, UP, 0.12))
            p["hip" .. s], p["knee" .. s], p["ankle" .. s] = hip, knee, foot

            -- The arms go on as the human's; in a run they swing, and lie back in the wind.
            local shoulder = spot({ shape.shoulder[1] * out, shape.shoulder[2], shape.shoulder[3] })
            local upper, fore = norm(sub(b["elbow" .. s], b["shoulder" .. s])), norm(sub(b["wrist" .. s], b["elbow" .. s]))
            local first, last = b["first" .. s], b["last" .. s]
            local hand, thumb = fore, y
            if first and last and Gait.len(sub(first, last)) > 0.01 then
                hand, thumb = norm(sub(mix(first, last, 0.5), b["wrist" .. s])), norm(sub(first, last))
            end
            if k > 0 then
                local swing = -0.75 * math.cos(turn + (i == 2 and 0 or math.pi))
                local pump = add(add({ way[1] * math.sin(swing), way[2] * math.sin(swing), -math.cos(swing) }, side, 0.18 * out), way, -0.10)
                local bent = add(add({ way[1] * math.sin(swing + 1.45), way[2] * math.sin(swing + 1.45), -math.cos(swing + 1.45) }, side, -0.10 * out), way, 0)
                local flutter = 0.07 * math.sin(turn * 2 + i)
                local back = add(add(add({ 0, 0, 0 }, way, -0.86), UP, -0.16 + flutter), side, 0.36 * out)
                local far = add(add(add({ 0, 0, 0 }, way, -0.96), UP, 0.10 + flutter), side, 0.10 * out)
                local one, two = mix(norm(pump), norm(back), fast), mix(norm(bent), norm(far), fast)
                local hits = math.max(0, run.strike * out)
                if hits > 0 then
                    one = mix(one, norm(add(add(way, side, 0.75 * out), UP, 0.05)), hits)
                    two = mix(two, norm(add(add(way, side, 0.30 * out), UP, 0.10)), hits)
                end
                if run.brake > 0 then
                    one = mix(one, norm(add(add({ 0, 0, 0.1 }, side, 0.85 * out), way, 0.35)), run.brake)
                    two = mix(two, norm(add(add({ 0, 0, 0.35 }, side, 0.75 * out), way, 0.45)), run.brake)
                end
                upper, fore = norm(mix(upper, norm(one), k)), norm(mix(fore, norm(two), k))
                hand, thumb = norm(mix(hand, fore, k)), norm(add(mix(thumb, UP, k), way, 0.05))
            end
            local elbow = add(shoulder, upper, shape.upper)
            local wrist = add(elbow, fore, shape.fore)
            p["shoulder" .. s], p["elbow" .. s], p["wrist" .. s] = shoulder, elbow, wrist
            p["first" .. s], p["last" .. s] = add(add(wrist, hand, 0.2), thumb, 0.05), add(add(wrist, hand, 0.2), thumb, -0.05)
        end

        -- Whoever lies there does not sink into the ground.
        if stands < 0.7 and k == 0 then
            local up = 0
            for name, r in pairs({ pelvis = 0.11, neck = 0.14, head = 0.09, kneeL = 0.06, kneeR = 0.06, shoulderL = 0.07, shoulderR = 0.07 }) do
                up = math.max(up, ground[3] + r - p[name][3])
            end
            if up > 0 then for name, at in pairs(p) do if name ~= "head_up" and name ~= "head_ahead" then at[3] = at[3] + up end end end
        end
        return p
    end

    return R
end

return Racer
