-- lib/gait.luau: how something walks on four, six or eight legs; and lib/beast.luau: how IZBAR's body follows.
-- Run from the project folder: nvim -l tests/legs.lua

local H = dofile("tests/harness.lua")
local test, check, near = H.test, H.check, H.near
H.start()
local Gait, Climb, Beast = require("@/gait"), require("@/climb"), require("@/beast")
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local UP, NORTH = { 0, 0, 1 }, { 0, 1, 0 }
local GROUND = { -500, -500, -10, 500, 900, 0 }
local function ground(...) return Climb.probe(H.world({ GROUND, ... })) end

-- Something on `n` legs, in pairs, with a walk and a run.
local function creature(n)
    local legs, starts = {}, {}
    for i = 1, n / 2 do
        for side = -1, 1, 2 do
            table.insert(legs, { rest = { side * 0.3, 0.9 - 1.8 * (i - 1) / (n / 2 - 1) }, up = 0.1 })
            table.insert(starts, ((i + (side + 1) / 2) % 2) * 0.5)
        end
    end
    return { stretch = 0.5, legs = legs, paces = { { speed = 1, beat = 1, stand = 0.6, lift = 1, starts = starts }, { speed = 8, beat = 2.4, stand = 0.4, lift = 1.5, starts = starts } } }
end

-- Goes at `v` metres a second along `f` for `seconds`; `each(s, before)`, with where the feet were in the frame before.
local function go(s, probe, v, seconds, fps, each, more)
    for _ = 1, math.floor(seconds * fps + 0.5) do
        local before = {}
        for i, leg in ipairs(s.legs) do before[i] = { foot = leg.foot, swings = leg.swing ~= nil } end
        local to = vim.tbl_extend("force", { at = add(s.at, s.f, v / fps), n = s.n, f = s.f, velocity = { s.f[1] * v, s.f[2] * v, s.f[3] * v } }, more or {})
        Gait.update(s, 1 / fps, to, probe)
        if each then each(s, before) end
    end
end

-- The walker ------------------------------------------------------------------------------------

test("on four, six and eight legs, slow and fast: a foot on the ground stays where it is, and none is left behind", function()
    for _, shape in ipairs({ creature(4), creature(6), creature(8), Beast.SHAPE }) do
        for _, fps in ipairs({ 15, 30, 120 }) do
            for _, v in ipairs({ 0.6, 2, 6, 12, 22 }) do
                local probe, why = ground(), #shape.legs .. " legs, " .. v .. " m/s, " .. fps
                local s = Gait.new(shape, { 0, 0, 0 }, UP, NORTH, probe)
                go(s, probe, v, 1.5, fps)
                local steps, stood, least = s.steps, 0, 99
                go(s, probe, v, 2, fps, function(_, before)
                    local down = 0
                    for i, leg in ipairs(s.legs) do
                        if not leg.swing and not before[i].swings then near(len(sub(leg.foot, before[i].foot)), 0, 1e-6, why .. ": a foot slides") end
                        if not leg.swing then
                            down = down + 1
                            near(leg.foot[3], 0, 1e-6, why .. ": a foot is not on the ground")
                        end
                        check(leg.foot[3] >= -1e-6 and leg.foot[3] < 0.5, why .. ": a foot at " .. leg.foot[3])
                        local d = sub(leg.foot, add(add(s.at, s.r, leg.rest[1]), s.f, leg.rest[2]))
                        check(math.abs(d[1]) < 0.05, why .. ": a foot is beside its place")
                        check(math.abs(d[2]) < shape.stretch + v / fps * 1.5 + 0.12, why .. ": a foot is " .. d[2] .. " m from its place")
                    end
                    stood, least = stood + down, math.min(least, down)
                end)
                local beats = (s.steps - steps) / #s.legs / 2
                near(beats, s.pace.beat, 0.55, why .. ": steps a second")
                if v < 3 then check(least >= #s.legs / 2 - 1, why .. ": only " .. least .. " feet carry it") end
                if v > 20 then check(least == 0, why .. ": it never flies") end
            end
        end
    end
end)

test("it stops: the feet come under it, and then no foot moves any more", function()
    for _, v in ipairs({ 1.5, 6, 22 }) do
        local probe = ground()
        local s = Gait.new(Beast.SHAPE, { 0, 0, 0 }, UP, NORTH, probe)
        go(s, probe, v, 2.3, 30)
        go(s, probe, 0, 2.5, 30)
        local steps, phase = s.steps, s.phase
        go(s, probe, 0, 2, 30, function(_, before) for i, leg in ipairs(s.legs) do near(len(sub(leg.foot, before[i].foot)), 0, 1e-9, "it treads on the spot") end end)
        check(s.steps == steps and s.phase == phase, "it goes on stepping")
        for _, leg in ipairs(s.legs) do check(leg.off < 0.14, v .. ": a foot stays " .. leg.off .. " m from its place") end
    end
end)

test("up stairs every foot stands on a step, none in one", function()
    local boxes = {}
    for k = 1, 8 do table.insert(boxes, { -5, 3 + 0.4 * k, 0, 5, 30, 0.17 * k }) end
    local cast, probe = H.world({ GROUND, unpack(boxes) }), ground(unpack(boxes))
    local s = Gait.new(Beast.SHAPE, { 0, 0, 0 }, UP, NORTH, probe)
    local rose, floor = 0, 0
    for _ = 1, 150 do
        local at = add(s.at, NORTH, 2.5 / 30)
        at[3] = cast({ at[1], at[2], 3 }, { at[1], at[2], -1 })[3]
        Gait.update(s, 1 / 30, { at = at, n = UP, f = NORTH, velocity = { 0, 2.5, 0 }, step = at[3] - floor }, probe)
        floor = at[3]
        for _, leg in ipairs(s.legs) do
            if not leg.swing then near(leg.foot[3], cast({ leg.foot[1], leg.foot[2] + 1e-4, 3 }, { leg.foot[1], leg.foot[2] + 1e-4, -1 })[3], 0.02, "a foot is not on its step") end
        end
        rose = math.max(rose, s.front)
    end
    check(rose > 0.2 and rose < 0.7, "it does not lean up the stairs: " .. rose)
    near(s.at[3], 1.36, 0.05, "it is not at the top")
end)

test("on a wall the feet are on the wall; from the ground onto it, it glides", function()
    local probe = ground({ -5, 4, 0, 5, 8, 20 })
    local s = Gait.new(Beast.SHAPE, { 0, 2, 0 }, UP, NORTH, probe)
    Gait.update(s, 1 / 30, { at = { 0, 4, 1 }, n = { 0, -1, 0 }, f = UP, velocity = { 0, 0, 6 }, jump = true }, probe)
    check(len(sub(s.at, { 0, 2, 0 })) < 0.8, "it is on the wall at once")
    for k = 1, 40 do Gait.update(s, 1 / 30, { at = { 0, 4, 1 + 0.2 * k }, n = { 0, -1, 0 }, f = UP, velocity = { 0, 0, 6 } }, probe) end
    near(len(sub(s.at, { 0, 4, 9 })), 0, 0.02, "it is not where it should be")
    near(s.n[2], -1, 1e-3, "it does not stand on the wall")
    near(s.f[3], 1, 1e-3, "it does not look up it")
    for _, leg in ipairs(s.legs) do
        if not leg.swing then near(leg.foot[2], 4, 1e-6, "a foot is not on the wall") end
        check(leg.foot[2] < 4 + 1e-6, "a foot is in the wall")
    end
end)

test("put somewhere else its feet are there at once", function()
    local probe = ground()
    local s = Gait.new(Beast.SHAPE, { 0, 0, 0 }, UP, NORTH, probe)
    Gait.update(s, 1 / 30, { at = { 80, 40, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } }, probe)
    for _, leg in ipairs(s.legs) do check(len(sub(leg.foot, { 80, 40, 0 })) < 1, "a foot was left behind") end
end)

test("in the air the feet go where they are asked to; then they come down one time each", function()
    local probe = ground()
    local s = Gait.new(Beast.SHAPE, { 0, 0, 0 }, UP, NORTH, probe)
    local places = { { -0.2, 0.9, 0.5 }, { 0.2, 0.9, 0.5 }, { -0.2, -1.1, 0.2 }, { 0.2, -1.1, 0.2 } }
    for k = 1, 30 do Gait.update(s, 1 / 30, { at = { 0, 0.4 * k, 3 }, n = UP, f = NORTH, velocity = { 0, 12, 0 }, airborne = true, feet = places }, probe) end
    for i, leg in ipairs(s.legs) do near(len(sub(leg.foot, add({ 0, 12, 3 }, { places[i][1], places[i][2], places[i][3] }))), 0, 0.02, "a foot is not where it was asked to be") end
    local steps = s.steps
    Gait.update(s, 1 / 30, { at = { 0, 12.1, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } }, probe)
    check(s.landed == 1, "it does not give way")
    for _ = 1, 4 do Gait.update(s, 1 / 30, { at = { 0, 12.1, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } }, probe) end
    check(s.landed > 0.2 and s.landed < 0.6, "it gives way for one picture only, or for too long: " .. s.landed)
    for _, leg in ipairs(s.legs) do check(leg.swing == nil and leg.foot[3] < 0.01, "a foot comes down much later than it") end
    for _ = 1, 41 do Gait.update(s, 1 / 30, { at = { 0, 12.1, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } }, probe) end
    check(s.steps >= steps + 4 and s.landed < 0.01, "not every foot has come down: " .. s.steps - steps)
    for _, leg in ipairs(s.legs) do near(leg.foot[3], 0, 1e-6, "a foot stays in the air") end
end)

test("from a walk into a gallop at once: no foot is late", function()
    for k = 0, 7 do
        local probe, late = ground(), {}
        local s = Gait.new(Beast.SHAPE, { 0, 0, 0 }, UP, NORTH, probe)
        go(s, probe, 1, 2 + 0.1 * k, 60)
        go(s, probe, 22, 0.6, 60, function()
            for i, leg in ipairs(s.legs) do
                late[i] = leg.swing and (late[i] or 0) + 1 / 60 or 0
                check(late[i] < 0.28, "a foot is in the air for " .. late[i] .. " s")
            end
        end)
    end
end)

test("what it does between two paces is between them", function()
    local s, last = Beast.SHAPE, 0
    for v = 0, 30, 0.5 do
        local p = Gait.pace(s, v)
        check(p.beat >= last - 1e-9 and p.beat <= 3.3 and p.stand >= 0.22 - 1e-9 and p.stand <= 0.68 + 1e-9, "at " .. v)
        last = p.beat
    end
    near(Gait.pace(s, 9.5).beat, (2.35 + 2.7) / 2, 1e-6, "half way")
    near(Gait.pace(s, 9.5).starts[2], (1 + 0.6) / 2, 1e-6, "half way, a leg")
end)

test("a leg never stretches, and its knee is where it should be", function()
    for _, foot in ipairs({ { 0, 0.3, -0.5 }, { 0.1, -0.2, -0.75 }, { 0, 0, -2 }, { 0, 0, -0.01 } }) do
        local knee, ankle = Gait.solve_leg({ 0, 0, 0 }, foot, NORTH, 0.4, 0.45)
        near(len(knee), 0.4, 1e-6, "upper") near(len(sub(ankle, knee)), 0.45, 1e-6, "lower")
        check(knee[2] >= -0.2, "the knee is behind")
        if len(foot) < 0.8 and len(foot) > 0.1 then near(len(sub(ankle, foot)), 0, 1e-6, "the foot is somewhere else") end
    end
end)

-- The beast -------------------------------------------------------------------------------------

-- lists of two: the bones between which something has to have the same length always
local BONES = { { "arm", "fore", 0.35 }, { "fore", "paw", 0.43 }, { "thigh", "shank", 0.37 }, { "shank", "hock", 0.37 }, { "hock", "toes", 0.275 } }
local ONE = { "chest", "loin", "hips", "neck", "head", "jaw", "feelers", "tail_a", "tail_b", "fork" }
local LISTS = { "ear", "arm", "fore", "paw", "thigh", "shank", "hock", "toes", "ridge" }

local function every(pose, fn)
    for _, name in ipairs(ONE) do fn(pose[name], name) end
    for _, name in ipairs(LISTS) do for i, p in ipairs(pose[name]) do fn(p, name .. i) end end
end

local function whole(pose, why)
    every(pose, function(p, name)
        for _, v in ipairs({ p.at, p.x, p.y, p.z }) do check(v[1] - v[1] == 0 and v[2] - v[2] == 0 and v[3] - v[3] == 0, why .. ": " .. name .. " is nowhere") end
        near(len(p.x), 1, 1e-6, why .. ": " .. name .. " x") near(len(p.y), 1, 1e-6, why .. ": " .. name .. " y")
        near(len(sub(cross(p.x, p.y), p.z)), 0, 1e-5, why .. ": " .. name .. " is mirrored or bent")
    end)
    for _, b in ipairs(BONES) do
        for k = 1, 2 do near(len(sub(pose[b[1]][k].at, pose[b[2]][k].at)), b[3], 2e-3, why .. ": " .. b[1] .. k .. " has another length") end
    end
    near(len(sub(pose.chest.at, pose.loin.at)), 0.555, 0.06, why .. ": the chest comes off")
    near(len(sub(pose.hips.at, pose.loin.at)), 0.415, 0.06, why .. ": the hips come off")
    near(len(sub(pose.head.at, pose.neck.at)), 0.40, 0.01, why .. ": the head comes off")
    check(#pose.ridge == Beast.RIDGES, why .. ": slabs")
end

local MOODS = { {}, { jaw = 1, proud = 1, rise = 1 }, { crouch = 1 }, { shake = 1, rise = 1 }, { look = 1, nod = -0.6 }, { claw = { side = 1, k = 0.4 } }, { reach = 1 }, { cling = 1 } }

-- `seconds` of the beast at `v`; `each(pose, b)`.
local function live(b, v, seconds, fps, mood, each, more)
    local probe, pose = ground(), nil
    for _ = 1, math.floor(seconds * fps + 0.5) do
        local s = b.walk
        pose = Beast.update(b, 1 / fps, vim.tbl_extend("force", { at = add(s.at, NORTH, v / fps), n = UP, f = NORTH, velocity = { 0, v, 0 } }, more or {}), mood or {}, probe)
        if each then each(pose, b) end
    end
    return pose
end
local function beast() return Beast.new({ 0, 0, 0 }, UP, NORTH, ground()) end

test("whatever it does, its bones keep their length and every piece hangs on the next", function()
    for m, mood in ipairs(MOODS) do
        for _, v in ipairs({ 0, 1.5, 5, 14, 22 }) do
            for _, air in ipairs({ false, true }) do
                local why = "mood " .. m .. " at " .. v .. (air and " in the air" or "")
                live(beast(), v, 1.2, 24, mood, function(pose) whole(pose, why) end, { airborne = air })
            end
        end
    end
end)

test("it stands on its feet: none in the ground, and those that carry it are on it", function()
    for _, v in ipairs({ 0, 1.5, 5, 14, 22 }) do
        local b, carried, n = beast(), 0, 0
        live(b, v, 1, 30)
        live(b, v, 2, 30, {}, function(pose)
            for k = 1, 2 do
                check(pose.paw[k].at[3] > 0.13 and pose.toes[k].at[3] > 0.02, v .. ": a foot is in the ground: " .. pose.paw[k].at[3] .. " " .. pose.toes[k].at[3])
                if pose.feet[k] then n = n + 1 if pose.paw[k].at[3] < 0.20 then carried = carried + 1 end end
                if pose.feet[2 + k] then n = n + 1 if pose.toes[k].at[3] < 0.08 then carried = carried + 1 end end
            end
            check(pose.chest.at[3] > 0.6 and pose.hips.at[3] > 0.55 and pose.chest.at[3] < 1.25, v .. ": the back is at " .. pose.chest.at[3])
        end)
        check(carried >= 0.9 * n, v .. ": its feet hang over the ground: " .. carried .. " of " .. n)
    end
end)

test("left is left: legs, ears, and where it looks", function()
    local pose = live(beast(), 0, 1, 30, { look = 0.9 })
    for _, name in ipairs({ "ear", "arm", "paw", "thigh", "toes" }) do check(pose[name][1].at[1] < pose[name][2].at[1], name .. ": the left one is on the right") end
    check(pose.head.y[1] < -0.5, "it does not look to the left")
    check(math.abs(pose.chest.y[1]) < 0.05, "it turns with its body")
    local up = live(beast(), 0, 1, 30, { nod = 0.6 })
    local down = live(beast(), 0, 1, 30, { nod = -0.6 })
    check(up.head.y[3] > 0.2 and down.head.y[3] < -0.4 and up.head.at[3] > down.head.at[3] + 0.05, "it does not look up and down")
    local far = live(beast(), 0, 1, 30, { look = 9 })
    check(far.head.y[2] > 0.4, "it breaks its neck")
end)

test("its jaw opens, its slabs come up one after the other, and the head is thrown back", function()
    local shut, open = live(beast(), 0, 1, 30), live(beast(), 0, 1, 30, { jaw = 1, rise = 1, proud = 1 })
    local function angle(p) return math.acos(dot(p.jaw.y, p.head.y)) end
    check(angle(shut) < 0.12 and angle(open) > 0.6, "the jaw: " .. angle(shut) .. ", " .. angle(open))
    for i = 1, Beast.RIDGES do check(open.ridge[i].y[3] - shut.ridge[i].y[3] > 0.5, "slab " .. i .. " does not come up") end
    check(open.head.y[3] - shut.head.y[3] > 0.3, "the head is not thrown back")
    local b, up, t, half = beast(), live(beast(), 0, 2, 30, { rise = 1 }), 0, {}
    live(b, 0, 1, 60)
    live(b, 0, 1, 120, { rise = 1 }, function(p)
        t = t + 1 / 120
        for i = 1, Beast.RIDGES do
            if not half[i] and p.ridge[i].y[3] - shut.ridge[i].y[3] > (up.ridge[i].y[3] - shut.ridge[i].y[3]) / 2 then half[i] = t end
        end
    end)
    check(half[1] and half[6] and half[6] > half[1] + 0.04, "all slabs come up at once: " .. tostring(half[1]) .. " " .. tostring(half[6]))
end)

test("crouched, its belly is near the ground", function()
    local stands, lies = live(beast(), 0, 1, 30), live(beast(), 0, 1, 30, { crouch = 1 })
    check(stands.chest.at[3] - lies.chest.at[3] > 0.2, "the chest is only " .. stands.chest.at[3] - lies.chest.at[3] .. " m lower")
end)

test("a claw goes through the air from the outside to the inside, the other three feet stand", function()
    for _, side in ipairs({ -1, 1 }) do
        local b = beast()
        local rest = live(b, 0, 1, 30)
        local k = side == -1 and 1 or 2
        local out, inside, ahead = 0, 0, 0
        for i = 0, 20 do
            local p = live(b, 0, 1 / 60, 60, { claw = { side = side, k = i / 20 } })
            local d = sub(p.paw[k].at, rest.chest.at)
            out, inside, ahead = math.max(out, d[1] * side), math.min(inside, d[1] * side), math.max(ahead, d[2])
            near(len(sub(p.paw[3 - k].at, rest.paw[3 - k].at)), 0, 0.03, "the other paw goes too")
            whole(p, "claw")
            if i >= 19 then near(len(sub(p.paw[k].at, rest.paw[k].at)), 0, 0.15, "the paw is still in the air when it is over") end
        end
        check(out > 0.30 and inside < 0.0 and ahead > 0.6, "it does not strike: " .. out .. ", " .. inside .. ", " .. ahead)
        near(len(sub(live(b, 0, 0.6, 30).paw[k].at, rest.paw[k].at)), 0, 0.05, "the paw does not come back")
    end
end)

test("in the air it stretches on the way up, reaches for somebody, and lands on its feet", function()
    local b = beast()
    local up = live(b, 12, 0.4, 30, {}, nil, { airborne = true, velocity = { 0, 12, 7 } })
    local grab = live(beast(), 12, 0.6, 30, { reach = 1 }, nil, { airborne = true, velocity = { 0, 12, 0 } })
    for k = 1, 2 do
        check(up.paw[k].at[2] > up.chest.at[2] + 0.3 and up.toes[k].at[2] < up.hips.at[2] - 0.2, "it does not stretch")
        check(grab.paw[k].at[2] - grab.chest.at[2] > 0.55 and grab.paw[k].at[3] > grab.chest.at[3] - 0.35, "it does not reach")
    end
    check(up.chest.y[3] > 0.2, "it does not look where it goes")
    local down = live(b, 0, 0.8, 30)
    for i = 1, 4 do check(down.feet[i], "foot " .. i .. " is still in the air") end
end)

test("nothing about it jumps from one picture to the next", function()
    local b, last, v = beast(), nil, 0
    local most, what = { body = 0, legs = 0, tail = 0 }, {}
    local plan = { { 0, {} }, { 5, {} }, { 14, {} }, { 22, { jaw = 0.12 } }, { 22, {}, { airborne = true, velocity = { 0, 22, 9 } } }, { 22, {} }, { 5, {} }, { 0, {} }, { 0, { proud = 1, jaw = 1, rise = 1 } }, { 0, { crouch = 1, look = -1 } }, { 0, { look = 1 } }, { 1.5, {} } }
    for _, part in ipairs(plan) do
        for _ = 1, 72 do
            v = v + math.max(-1.2, math.min(0.8, part[1] - v)) -- as fast as lib/sprint.luau changes it
            live(b, v, 1 / 60, 60, part[2], function(pose)
                local now = {}
                every(pose, function(p, name) now[name] = { sub(p.at, b.walk.at), p.y } end)
                for name, p in pairs(last or {}) do
                    local kind = (name:find("tail") or name == "fork") and "tail" or "body"
                    for _, l in ipairs({ "arm", "fore", "paw", "thigh", "shank", "hock", "toes" }) do if name:find(l) then kind = "legs" end end
                    local d = math.max(len(sub(now[name][1], p[1])), 0.4 * len(sub(now[name][2], p[2])))
                    if d > most[kind] then most[kind], what[kind] = d, name .. " at " .. part[1] end
                end
                last = now
            end, part[3])
        end
    end
    check(most.body < 0.13, "it jumps " .. most.body .. " m: " .. tostring(what.body))
    check(most.tail < 0.19, "its tail jumps " .. most.tail .. " m: " .. tostring(what.tail))
    check(most.legs < 0.68, "a leg jumps " .. most.legs .. " m: " .. tostring(what.legs))
end)

test("its tail swings up and hangs down again, and does not snap", function()
    local b, last = beast(), nil
    live(b, 0, 1, 60)
    for _, part in ipairs({ { { proud = 1, rise = 1 } }, { {} }, { {}, { airborne = true, velocity = { 0, 12, 9 } } } }) do
        live(b, 0, 0.5, 60, part[1], function(p)
            if last then check(len(sub(p.fork.y, last)) < 0.045, "it turns by " .. len(sub(p.fork.y, last)) .. " in one picture") end
            last = p.fork.y
        end, part[2])
    end
end)

test("it blinks now and then, and shuts its eyes while it shakes itself", function()
    local b, shut, n = beast(), 0, 0
    live(b, 0, 10, 30, {}, function(p) n = n + 1 if p.blinks then shut = shut + 1 end end)
    check(shut > 3 and shut < n * 0.05, "it blinks in " .. shut .. " of " .. n)
    check(live(b, 0, 0.5, 30, { shake = 1 }).blinks, "its eyes are open")
end)

test("it bends its back in a gallop, and leans into a turn", function()
    local b = beast()
    live(b, 22, 1, 60)
    for _, two in ipairs({ { "chest", "loin", 0.2 }, { "loin", "hips", 0.4 } }) do
        local low, high = 9, -9
        live(b, 22, 0.5, 60, {}, function(p)
            local bend = math.asin(math.max(-1, math.min(1, p[two[1]].y[3]))) - math.asin(math.max(-1, math.min(1, p[two[2]].y[3])))
            low, high = math.min(low, bend), math.max(high, bend)
        end)
        check(high - low > two[3], "its back is stiff between " .. two[1] .. " and " .. two[2] .. ": " .. high - low)
    end
    local probe, t, pose = ground(), beast(), nil
    for k = 1, 40 do
        local a = 0.05 * k
        local f = { -math.sin(a), math.cos(a), 0 }
        pose = Beast.update(t, 1 / 30, { at = add(t.walk.at, f, 12 / 30), n = UP, f = f, velocity = { f[1] * 12, f[2] * 12, 0 } }, {}, probe)
    end
    check(pose.loin.x[3] > 0.02, "it does not lean to the left: " .. pose.loin.x[3])
end)

H.finish()
