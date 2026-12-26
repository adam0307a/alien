-- The rig of the big ones and the flight through the air by themselves: no aliens, only places and times.
-- Run from the project folder: nvim -l tests/giant.lua

local H = dofile("tests/harness.lua")
local test, check, near = H.test, H.check, H.near
H.start()
local Gait, Giant, Leap = require("@/gait"), require("@/giant"), require("@/leap")
local add, sub, len, dot = Gait.add, Gait.sub, Gait.len, Gait.dot
local SHAPE = { legs = 1.05, hips = 0.2, back = 1.1, stoop = 0.6, shoulder = { 0.6, 0, -0.1 }, head = { 0, 0.4, 0.2 }, upper = 0.8, fore = 0.75, fist = 0.46,
    round = { { 0, -0.2, -0.3, 0.8 } } }
local FLOOR = { 0, 0, 0 }

-- A human who walks north: `s` from -1 to 1, how far the right leg is ahead. `lies`: on the back.
local function bones(s, lies)
    local b = { pelvis = { 0, 0, 0.95 }, neck = { 0, 0.02, 1.48 }, head = { 0, 0.05, 1.6 } }
    for _, one in ipairs({ { "L", -1 }, { "R", 1 } }) do
        local n, x = one[1], one[2]
        local arm, leg = -x * s * 0.6, x * s * 0.5
        b["shoulder" .. n] = { x * 0.18, 0, 1.43 }
        b["elbow" .. n] = { x * 0.24, math.sin(arm) * 0.3, 1.43 - math.cos(arm) * 0.3 }
        b["wrist" .. n] = { x * 0.26, math.sin(arm) * 0.3 + math.sin(arm + 0.3) * 0.27, 1.43 - math.cos(arm) * 0.3 - math.cos(arm + 0.3) * 0.27 }
        b["first" .. n], b["last" .. n] = add(b["wrist" .. n], { 0, 0.05, -0.08 }), add(b["wrist" .. n], { 0, -0.02, -0.08 })
        b["hip" .. n], b["knee" .. n] = { x * 0.09, 0, 0.9 }, { x * 0.1, math.sin(leg) * 0.44, 0.9 - math.cos(leg) * 0.44 }
        b["ankle" .. n] = { x * 0.1, math.sin(leg) * 0.8, 0.9 - math.cos(leg) * 0.82 }
        b["toe" .. n] = add(b["ankle" .. n], { 0, 0.13, -0.06 })
    end
    if lies then for name, at in pairs(b) do b[name] = { at[1], at[3] - 0.95, 0.15 - at[2] } end end
    return b
end

local function rig() local g = Giant.new(SHAPE) g.reset() return g end
local function settled(g, b) local p for _ = 1, 60 do p = g.pose(b, FLOOR, 1 / 30) end return p end

test("two bones meet at a joint, however far apart their ends are, and it bends the way it is told", function()
    for _, d in ipairs({ 0.01, 0.3, 0.9, 1.5, 1.7, 4 }) do
        for _, way in ipairs({ { 0, 1, 0 }, { 0, -1, 0.2 }, { 1, 0, 0 } }) do
            local a, b = { 1, 2, 3 }, { 1, 2, 3 - d }
            local joint, ends = Giant.bend(a, b, 0.8, 0.75, way)
            near(len(sub(joint, a)), 0.8, 1e-6, "the first bone")
            near(len(sub(ends, joint)), 0.75, 1e-6, "the second bone")
            if d > 0.1 and d < 1.5 then near(len(sub(ends, b)), 0, 1e-6, "its end") end
            check(dot(sub(joint, a), { way[1], way[2], 0 }) > 0, "it bends the other way")
        end
    end
    -- Told to bend along the limb itself it still gives a place.
    local joint = Giant.bend({ 0, 0, 1 }, { 0, 0, 0 }, 0.8, 0.75, { 0, 0, -1 })
    near(len(sub(joint, { 0, 0, 1 })), 0.8, 1e-6, "told to bend along itself")
end)

test("every bone keeps its length in every pose, and he is as broad and as tall as he should be", function()
    for _, on in ipairs({ true, false }) do
        local g = rig()
        g.knuckles(on)
        for i = 0, 120 do
            local p = g.pose(bones(math.sin(i / 8)), FLOOR, 1 / 30)
            near(len(sub(p.neck, p.pelvis)), 1.1, 1e-6, "back")
            for _, s in ipairs({ "L", "R" }) do
                near(len(sub(p["elbow" .. s], p["shoulder" .. s])), 0.8, 1e-6, "upper arm")
                near(len(sub(p["wrist" .. s], p["elbow" .. s])), 0.75, 1e-6, "forearm")
            end
            near(p.shoulderR[1] - p.shoulderL[1], 1.2, 0.02)
            check(p.neck[2] > p.pelvis[2] + 0.4 and p.neck[3] > 1.7, "he does not lean ahead")
        end
    end
end)

test("the feet stay on the ground where the human's are, only further apart", function()
    local g = rig()
    for i = 0, 40 do
        local b = bones(math.sin(i / 8))
        local p = g.pose(b, FLOOR, 1 / 30)
        near(p.toeR[3], b.toeR[3] * 1.05, 1e-6)
        near(p.ankleR[1] - b.ankleR[1] * 1.05, 0.2, 1e-6)
        near(p.ankleL[1] - b.ankleL[1] * 1.05, -0.2, 1e-6)
    end
end)

test("standing he rests on both fists; walking he lifts the one that goes ahead, and none is ever in the ground", function()
    local g = rig()
    local p = settled(g, bones(0))
    near(p.wristL[3], 0.46, 0.01, "the left fist")
    near(p.wristR[3], 0.46, 0.01, "the right fist")
    check(p.wristR[2] > 0.3, "they are not before him")
    local lifted, both = { L = 0, R = 0 }, 0
    local before = nil
    for i = 0, 300 do
        p = g.pose(bones(math.sin(i / 30 * 9)), FLOOR, 1 / 30)
        local up = 0
        for _, s in ipairs({ "L", "R" }) do
            local h = p["wrist" .. s][3] - 0.46
            check(h > -1e-6, "a fist is " .. h .. " m in the ground")
            lifted[s] = math.max(lifted[s], h)
            if h > 0.12 then
                up = up + 1
                if before then check(p["wrist" .. s][2] > before["wrist" .. s][2] - 0.12, "the one that goes back is up") end
            end
        end
        if up == 2 then both = both + 1 end
        before = p
    end
    check(lifted.L > 0.15 and lifted.R > 0.15 and lifted.R < 0.5, "they are lifted " .. lifted.L .. ", " .. lifted.R)
    check(both == 0, "both are up at once in " .. both .. " pictures")
end)

test("when the arms do something else they point where the human's do; the change is not a jump", function()
    local g = rig()
    local b = bones(0)
    for _, s in ipairs({ "L", "R" }) do -- both arms straight up
        local x = s == "R" and 1 or -1
        b["elbow" .. s], b["wrist" .. s] = { x * 0.2, 0, 1.73 }, { x * 0.2, 0, 2.0 }
        b["first" .. s], b["last" .. s] = { x * 0.2, 0.03, 2.08 }, { x * 0.2, -0.03, 2.08 }
    end
    local p = settled(g, b)
    near(p.wristR[3], 0.46, 0.02, "on his knuckles")
    g.knuckles(false)
    local last = p
    for _ = 1, 60 do
        p = g.pose(b, FLOOR, 1 / 30)
        check(len(sub(p.wristR, last.wristR)) < 0.75, "it jumps")
        last = p
    end
    check(p.wristR[3] > p.shoulderR[3] + 1.4 and p.firstR[3] > p.wristR[3], "his arms are not up")
    -- Hanging down they are longer than there is room for.
    p = settled(g, bones(0))
    check(p.wristR[3] > 0.4599 and p.wristL[3] > 0.4599, "his fists hang into the ground: " .. p.wristR[3])
    g.reset()
    near(g.pose(b, FLOOR, 1 / 30).wristR[3], 0.46, 0.02, "reset")
end)

test("somebody who lies there lies on the ground, not in it", function()
    local g = rig()
    g.knuckles(false)
    local p = settled(g, bones(0, true))
    local spine = Gait.norm(sub(p.neck, p.pelvis))
    check(spine[3] < 0.3, "he stands")
    local middle = add(p.neck, spine, -0.3)
    check(middle[3] > 0.55, "his back is in the ground: " .. middle[3])
end)

local GROUND = H.world({ H.GROUND })

-- Flies until something happens. Returns what, how long it took and how high it came.
local function fly(l, ray, dir, dt, watch)
    local top, t = -math.huge, 0
    while true do
        local state = Leap.step(l, ray, dir, dt)
        t, top = t + dt, math.max(top, l.at[3])
        if watch then watch(l) end
        if state ~= "fly" then return state, t, top end
        check(t < 60, "it never ends")
    end
end

test("a leap is as high and as long whatever the frame rate, and ends on the ground", function()
    for _, fps in ipairs({ 8, 23, 60, 144 }) do
        local l = Leap.new({ 0, 0, 0 }, { 0, 10, 15 }, 10)
        local state, t, top = fly(l, GROUND, nil, 1 / fps)
        check(state == "land", state)
        near(top, 6.25, fps < 20 and 1.0 or 0.4, fps .. ": how high")
        near(t, 1.67, fps < 20 and 0.15 or 0.06, fps .. ": how long")
        near(l.at[2], 16.7, fps < 20 and 1.5 or 0.6, fps .. ": how far")
        near(l.at[3], 0, 1e-6)
        check(l.velocity[3] < -13, "the caller cannot tell how hard he lands")
    end
end)

test("keys turn a flight, but do not make it faster than it may be; without them it goes straight on", function()
    local l = Leap.new({ 0, 0, 0 }, { 0, 6, 15 }, 8)
    fly(l, GROUND, { 1, 0, 0 }, 1 / 30, function() check(len({ l.velocity[1], l.velocity[2], 0 }) < 8.01, "too fast") end)
    check(l.at[1] > 5 and l.at[2] > 1)
    l = Leap.new({ 0, 0, 0 }, { 0, 14, 5 }, 8) -- from a roll over an edge
    fly(l, GROUND, { 0, 1, 0 }, 1 / 30)
    near(len({ l.velocity[1], l.velocity[2], 0 }), 14, 0.01, "slowed down in the air")
end)

test("walls stop a flight and let it slide on along them; ceilings end the way up; steep ground is no ground", function()
    local ray = H.world({ H.GROUND, { -50, 5, 0, 50, 6, 30 } })
    for _, fps in ipairs({ 8, 30, 120 }) do
        local l = Leap.new({ 0, 0, 0 }, { 6, 12, 15 }, 12)
        fly(l, ray, nil, 1 / fps, function() check(l.at[2] < 4.75, fps .. ": in the wall " .. l.at[2]) end)
        check(l.at[1] > 8, "it sticks to the wall")
    end
    ray = H.world({ H.GROUND, { -50, -50, 4, 50, 50, 5 } })
    local l = Leap.new({ 0, 0, 0 }, { 0, 3, 15 }, 3)
    local state, _, top = fly(l, ray, nil, 1 / 30)
    check(state == "land" and top < 2.4, "its head is in the ceiling: " .. top)
    -- A slope of some 70 degrees from y = 3 on.
    local n = Gait.norm({ 0, -0.94, 0.34 })
    local function slope(a, b)
        local da, db = dot(sub(a, { 0, 3, 0 }), n), dot(sub(b, { 0, 3, 0 }), n)
        local p, m = GROUND(a, b)
        if da > 0 and db < 0 then
            local q = add(a, sub(b, a), da / (da - db))
            if p == nil or len(sub(q, a)) < len(sub(p, a)) then return q, n end
        end
        return p, m
    end
    l = Leap.new({ 0, 0, 0 }, { 0, 9, 12 }, 9)
    check(fly(l, slope, nil, 1 / 30) == "land" and l.at[3] < 0.3, "he stands on a wall, " .. l.at[3] .. " m up")
end)

test("a flight over nothing is given up soon, one from a high roof is not, and none falls faster than 45 m a second", function()
    local state, t = fly(Leap.new({ 0, 0, 0 }, { 0, 0, 5 }), function() end, nil, 1 / 30)
    check(state == "lost" and t < 0.5, state .. " after " .. t)
    local l = Leap.new({ 0, 0, 250 }, { 0, 0, 0 })
    state, t = fly(l, GROUND, nil, 1 / 30, function() check(l.velocity[3] >= -45) end)
    check(state == "land" and t > 5 and t < 9, state .. " after " .. t)
    local high = Leap.new({ 0, 0, 100 }, { 0, 0, 1e4 })
    state, t = fly(high, function(_, b) if b[3] < 0 or true then return { b[1], b[2], b[3] - 1 }, { 0, 0, 0 } end end, nil, 1 / 30)
    check(state == "lost" and t < 21, "for ever: " .. t)
end)

H.finish()
