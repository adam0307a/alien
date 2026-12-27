-- The timeline of the transformation by itself: no game, only times and places.
-- Run from the project folder: nvim -l tests/morph.lua

local H = dofile("tests/harness.lua")
local test, check, near = H.test, H.check, H.near
H.start()
local Morph, Gait = require("@/morph"), require("@/gait")
local SHELL = { radius = 0.56, high = 2.45, rows = 4 }
local N = 24
local EYE = { 0.9, 2.6, 1.3 }

local function at(kind, t)
    local s = Morph.new(kind)
    s.t = t
    return s
end

test("the times are those that were asked for: 2.1, 0.9 and 0.8 s", function()
    for kind, want in pairs({ long = 2.1, short = 0.9, back = 0.8 }) do
        near(Morph.PLANS[kind].done, want, 1e-9, kind)
        local p = Morph.PLANS[kind]
        check(p.fly[2] <= p.swap and p.swap < p.burst[1] and p.burst[2] <= p.done, kind .. ": the swap can be seen")
    end
    local p = Morph.PLANS.long
    check(p.swap >= 1.05 and p.swap <= 1.20 and p.burst[1] == 1.20 and p.burst[2] == 1.70)
    near(p.slow[2] - p.slow[1], 0.3, 1e-9, "the slow moment")
end)

test("every mark is passed once, whatever the frame rate, also when one picture takes longer than all of it", function()
    for _, dt in ipairs({ 1 / 144, 1 / 60, 1 / 23, 0.1, 0.4, 3 }) do
        for kind, plan in pairs(Morph.PLANS) do
            local s, seen, t = Morph.new(kind), {}, 0
            for _ = 1, 600 do
                t = t + dt
                for name in pairs(Morph.step(s, dt)) do
                    seen[name] = (seen[name] or 0) + 1
                    local want = type(plan[name]) == "table" and plan[name][1] or plan[name]
                    check(t >= want - 1e-9 and t - dt < want, kind .. ": " .. name .. " at the wrong time")
                end
            end
            check(seen.swap == 1 and seen.burst == 1 and seen.done == 1, kind .. " at " .. dt)
            check(seen.enter == (kind ~= "back" and 1 or nil), kind .. ": enter")
        end
    end
end)

test("the closed shell has no holes: from the hips to the head a plate is near every point round the body", function()
    local plates = {}
    for i = 1, N do plates[i] = Morph.closed(i, N, SHELL) end
    for h = 0.15, 2.2, 0.05 do
        for a = 0, 6.28, 0.1 do
            local best = 9
            for _, q in ipairs(plates) do
                -- In the plate's own axes: beside it and over it, as a share of half its size.
                local r = Gait.len({ q.at[1], q.at[2], 0 })
                local d = Gait.sub({ math.sin(a) * r, math.cos(a) * r, h }, q.at)
                best = math.min(best, math.max(math.abs(Gait.dot(d, q.x)) / 0.30, math.abs(Gait.dot(d, q.z)) / 0.36))
            end
            check(best <= 1.15, string.format("a hole at height %.2f, angle %.1f: %.2f", h, a, best))
        end
    end
    for _, q in ipairs(plates) do
        check(Gait.dot(q.y, q.at) > 0, "a plate looks inwards")
        near(Gait.dot(Gait.cross(q.x, q.y), q.z), 1, 1e-6, "axes")
    end
    -- Like bricks: no seam runs from the ground to the top.
    check(Gait.dot(plates[1].x, plates[7].x) < 0.95 and Gait.dot(plates[7].x, plates[13].x) < 0.95, "the seams lie over each other")
end)

test("the plates come from outside, the lowest first, and are all in place when it closes", function()
    for _, kind in ipairs({ "long", "short", "back" }) do
        local p = Morph.PLANS[kind]
        local first = {}
        for t = 0, p.fly[2], 0.005 do
            for i = 1, N do
                local q = Morph.plate(at(kind, t), i, N, SHELL, EYE)
                if q and not first[i] then
                    first[i] = t
                    check(Gait.len({ q.at[1], q.at[2], 0 }) > 3, "plate " .. i .. " appears next to the body")
                    check(q.at[3] > 0, "it comes out of the ground")
                end
            end
        end
        for i = 2, N do check(first[i] and first[i] >= first[i - 1], kind .. ": plate " .. i .. " is not after the one before") end
        for i = 1, N do
            local q, want = Morph.plate(at(kind, p.swap), i, N, SHELL, EYE), Morph.closed(i, N, SHELL)
            near(Gait.len(Gait.sub(q.at, want.at)), 0, 1e-9, "place")
            near(Gait.dot(q.y, want.y), 1, 1e-9, "turn")
        end
    end
end)

test("it flies apart: every plate moves away, turns, and goes while it shows its edge", function()
    for _, kind in ipairs({ "long", "short", "back" }) do
        local s, p = at(kind, Morph.PLANS[kind].burst[1]), Morph.PLANS[kind]
        local last, sudden = {}, 0
        while s.t < p.burst[2] + 0.1 do
            for i = 1, N do
                local q = Morph.plate(s, i, N, SHELL, EYE)
                if q == nil and last[i] then
                    if math.abs(Gait.dot(last[i].y, Gait.norm(Gait.sub(EYE, last[i].at)))) > 0.65 then sudden = sudden + 1 end
                    check(Gait.len({ last[i].at[1], last[i].at[2], 0 }) > 0.75, "gone before it flew")
                end
                check(q == nil or last[i] ~= nil or s.t < p.burst[1] + 0.001, "one came back")
                last[i] = q
            end
            s.t = s.t + 1 / 60
        end
        check(next(last) == nil, "some are left")
        check(sudden <= N / 4, kind .. ": " .. sudden .. " of 24 go while they are seen from the front")
    end
end)

test("no plate flies past in front of the camera, and none jumps for it", function()
    local wide = { radius = 0.92, high = 1.75, rows = 3 }
    for _, shell in ipairs({ SHELL, wide }) do
        for _, eye in ipairs({ { 0, 3.4, 1.4 }, { 1.2, 3.1, 1.1 }, { 0.3, -4, 1.9 } }) do
            local s, last = at("long", 0.45), {}
            local way = Gait.norm(Gait.sub({ 0, 0, 1 }, eye))
            while s.t < 1.05 do
                for i = 1, N do
                    local q = Morph.plate(s, i, N, shell, eye)
                    if q then
                        local d = Gait.sub(q.at, eye)
                        local ahead = Gait.dot(d, way)
                        if ahead > 0 and ahead < 0.8 then check(Gait.len(Gait.add(d, way, -ahead)) > 0.9, "plate " .. i .. " hides everything at " .. s.t) end
                        if last[i] then check(Gait.len(Gait.sub(q.at, last[i])) < 1.0, "plate " .. i .. " jumps " .. Gait.len(Gait.sub(q.at, last[i])) .. " at " .. s.t) end
                    end
                    last[i] = q and q.at
                end
                s.t = s.t + 1 / 60
            end
        end
    end
end)

test("the light runs from the stone to the ground and round the body over the head", function()
    local stone = { 0, 0.1, 2.05 }
    for k = 1, 3 do
        near(Gait.len(Gait.sub(Morph.thread(k, 3, 0, stone, 2.3), stone)), 0, 1e-6, "begins at the stone")
        near(Morph.thread(k, 3, 0.22, stone, 2.3)[3], 0.04, 0.01, "reaches the ground")
        check(Morph.thread(k, 3, 1, stone, 2.3)[3] > 2.3, "ends under the top of the head")
        local before = Morph.thread(k, 3, 0, stone, 2.3)
        for u = 0.01, 1, 0.01 do
            local p = Morph.thread(k, 3, u, stone, 2.3)
            check(Gait.len(Gait.sub(p, before)) < 0.2, "a jump at " .. u)
            check(u < 0.12 or Gait.len({ p[1], p[2], 0 }) > 0.24, "through the body at " .. u)
            before = p
        end
    end
    check(Morph.lit(0) == nil)
    local from, to = Morph.lit(0.5)
    check(from > 0 and to < 1 and to > from)
    from, to = Morph.lit(1)
    check(to == 1)
end)

test("the camera begins and ends where the game's own is, sees the front in between and never jumps", function()
    for _, from in ipairs({ { 0, -4, 1.8 }, { 0.02, -4, 1.8 }, { -0.02, -4, 1.8 }, { 3, 2, 1.5 }, { 0.1, 0.1, 1.7 } }) do
        local s = at("long", 0)
        local first = Morph.film(s, from, 1.15)
        if Gait.len({ from[1], from[2], 0 }) > 1.5 then near(Gait.len(Gait.sub(first, from)), 0, 1e-6, "the beginning") end
        local before, nearest = first, 99
        while s.t < 2.1 do
            s.t = s.t + 1 / 60
            -- The game's camera sways a little behind the player: from one side to the other.
            local swayed = { from[1] + 0.05 * math.sin(s.t * 20), from[2], from[3] }
            local p = Morph.film(s, swayed, 1.15)
            check(Gait.len(Gait.sub(p, before)) < 0.75, string.format("a jump of %.2f m at %.2f s", Gait.len(Gait.sub(p, before)), s.t))
            nearest = math.min(nearest, Gait.len({ p[1], p[2], 0 }))
            if s.t > 0.55 and s.t < 1.5 then check(p[2] > 2 and p[3] > 0.3, "not in front of the player") end
            before = p
        end
        check(nearest > 1.4, "through the player")
        s.t = 2.1
        if Gait.len({ from[1], from[2], 0 }) > 1.5 then near(Gait.len(Gait.sub(Morph.film(s, from, 1.15), from)), 0, 0.01, "the end") end
    end
end)

test("what is to be seen stays between 0 and 1, and the flash is brightest at the swap", function()
    for kind, p in pairs(Morph.PLANS) do
        for t = 0, p.done, 0.01 do
            for name, v in pairs(Morph.look(at(kind, t))) do check(type(v) == "boolean" or v >= 0 and v <= 1, name) end
        end
        check(Morph.look(at(kind, p.swap)).flash == 1 and Morph.look(at(kind, p.swap - 0.2)).flash == 0 and Morph.look(at(kind, p.swap + 0.25)).flash == 0, kind .. ": flash")
        check(Morph.look(at(kind, p.done)).glow == 0)
    end
    check(Morph.spin(1) - Morph.spin(0.9) > 2 * (Morph.spin(0.2) - Morph.spin(0.1)), "the rings do not get faster")
end)

H.finish()
