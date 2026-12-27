-- lib/prowl.luau: running, leaping and hanging on walls; and lib/scent.luau: where people have walked.
-- Run from the project folder: nvim -l tests/prowl.lua

local H = dofile("tests/harness.lua")
local test, check, near = H.test, H.check, H.near
H.start()
local Gait, Prowl, Scent = require("@/gait"), require("@/prowl"), require("@/scent")
local add, sub, len, norm = Gait.add, Gait.sub, Gait.len, Gait.norm

local UP, NORTH, EAST, SOUTH = { 0, 0, 1 }, { 0, 1, 0 }, { 1, 0, 0 }, { 0, -1, 0 }
local GROUND = { -500, -500, -10, 500, 900, 0 }
local HOUSE = { -10, 20, 0, 10, 40, 9 } -- nine metres high, its wall 20 m to the north

local function world(...)
    local cast = H.world({ GROUND, ... })
    return { ray = cast, surface = cast }
end
-- The keys: `more` as in Prowl.step; he looks north.
local function keys(more) return vim.tbl_extend("force", { look = NORTH, side = EAST, aim = NORTH, yaw = 0, ahead = 0, right = 0 }, more or {}) end
-- Up to `seconds`, or until something happens that is in `ends`. Returns that and how long it took.
local function go(p, k, seconds, fps, ends, each, aimed)
    for i = 1, math.floor(seconds * fps + 0.5) do
        local event = Prowl.step(p, k, 1 / fps, aimed)
        if each then each(event) end
        if event and (ends == nil or ends[event]) then return event, i / fps end
        if event == "end" then return event, i / fps end
        k.jump, k.down = nil, nil
    end
end
local function runner(w, speed)
    local p = Prowl.new(w)
    check(Prowl.run(p, { 0, 0, 0 }, { 0, speed or 0, 0 }, NORTH), "he does not run")
    return p
end

test("he runs at 22 m/s with Shift; without it the game has him back while he walks", function()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local p = runner(world())
        go(p, keys({ dir = NORTH, ahead = 1, shift = true }), 1.5, fps)
        local y = Prowl.feet(p)[2]
        go(p, keys({ dir = NORTH, ahead = 1, shift = true }), 1, fps)
        near(Prowl.feet(p)[2] - y, 22, 0.3, fps .. ": metres in a second")
        check(p.on == "ground" and not p.glides, "not on the ground")
        local event, t = go(p, keys({ dir = NORTH, ahead = 1 }), 2, fps, { ["end"] = true })
        check(event == "end" and t < 1 and p.sprint.speed > 4, fps .. ": " .. tostring(event) .. " after " .. tostring(t) .. " at " .. p.sprint.speed)
        local q = runner(world(), 22)
        event, t = go(q, keys(), 2, fps, { ["end"] = true })
        check(event == "end" and t < 0.8, fps .. ": he does not stop")
    end
end)

test("a leap: twelve metres far, two and a half high, and he lands on his feet", function()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local p, high = runner(world()), 0
        check(Prowl.step(p, keys({ jump = true }), 1 / fps) == "leap" and p.on == "air", "he does not leap")
        local event = go(p, keys(), 3, fps, { land = true }, function() high = math.max(high, Prowl.feet(p)[3]) end)
        check(event == "land" and p.on == "ground", "he does not land")
        near(Prowl.feet(p)[2], 12, 1.1, fps .. ": metres far")
        near(high, 2.5, fps == 12 and 0.45 or 0.25, fps .. ": metres high")
        near(Prowl.feet(p)[3], 0, 0.02, "on the ground")
    end
end)

test("out of a run he leaps further, and where the keys point", function()
    local p = runner(world(), 22)
    go(p, keys({ dir = NORTH, shift = true, jump = true }), 3, 30, { land = true })
    check(Prowl.feet(p)[2] > 20, "he loses his speed: " .. Prowl.feet(p)[2])
    local q = runner(world())
    go(q, keys({ dir = EAST, right = 1, jump = true }), 3, 30, { land = true })
    check(Prowl.feet(q)[1] > 10 and math.abs(Prowl.feet(q)[2]) < 0.5, "not to the right")
end)

-- Leaps at the wall of HOUSE and holds on.
local function climber(...)
    local p = runner(world(HOUSE, ...))
    Prowl.fly(p, { 0, 14, 0 }, { 0, 11.5, 9.5 }, NORTH)
    check(go(p, keys({ dir = NORTH, ahead = 1 }), 2, 30, { grip = true, land = true }) == "grip", "he does not hold on")
    return p
end

test("he leaps at a wall and holds on: the body glides there, and stays while no key is held", function()
    local p = climber()
    check(p.on == "wall", "not on the wall")
    local body = Prowl.body(p)
    near(body.at[2], 20, 1e-6, "his body is not on the wall") near(body.n[2], -1, 1e-6, "it does not stand on it")
    check(body.jump and not body.airborne, "how his body gets there")
    local at = body.at
    go(p, keys(), 2, 30)
    check(p.on == "wall" and len(sub(p.climb.at, at)) < 1e-6 and not p.glides, "he slides")
    local feet = Prowl.feet(p)
    near(feet[2], 19.2, 1e-6, "the player is in the wall") check(feet[3] < p.climb.at[3], "the player is over him")
end)

test("on the wall: ahead is up, back is down, and to the sides; faster with Shift", function()
    for _, c in ipairs({ { 1, 0, false, 6.5 }, { 1, 0, true, 11 }, { -1, 0, false, 6.5 }, { 0, 1, false, 6.5 }, { 0, -1, true, 11 } }) do
        local p = climber({ -40, 20, 0, 40, 40, 60 })
        p.climb.at = { 0, 20, 30 }
        go(p, keys({ dir = NORTH, ahead = c[1], right = c[2], shift = c[3] }), 1, 30)
        local d = sub(p.climb.at, { 0, 20, 30 })
        near(d[3], c[1] * c[4], 0.1, "up") near(d[1], c[2] * c[4], 0.1, "to the side")
    end
end)

test("over the edge of the roof he is on it, and runs or walks on", function()
    local p = climber()
    local event = go(p, keys({ dir = NORTH, ahead = 1 }), 4, 30, { top = true, off = true })
    check(event == "top" and p.on == "ground" and p.glides, "he does not get over the edge: " .. tostring(event))
    near(Prowl.feet(p)[3], 9, 0.05, "not on the roof") check(Prowl.feet(p)[2] > 19.9, "not over the edge")
    check(go(p, keys({ dir = NORTH, ahead = 1 }), 2, 30, { ["end"] = true }) == "end", "the game does not get him back")
end)

test("off the wall: a leap goes away from it, Ctrl lets him fall and he lands", function()
    local p = climber()
    check(Prowl.step(p, keys({ jump = true, aim = NORTH }), 1 / 30) == "leap" and p.on == "air", "he does not leap off")
    check(Prowl.body(p).jump, "his body is not beside him at once")
    check(Prowl.velocity(p)[2] < -4, "he leaps into the wall")
    check(go(p, keys(), 3, 30, { land = true, grip = true }) == "land", "he does not land")
    local q = climber()
    check(Prowl.step(q, keys({ down = true }), 1 / 30) == "off" and q.on == "air", "he does not let go")
    check(go(q, keys(), 4, 30, { land = true, grip = true }) == "land", "he does not come down")
    check(Prowl.feet(q)[2] < 20, "he is in the wall")
end)

test("he runs up a wall that is in his way; walking, or with the key up, he does not", function()
    local p = runner(world(HOUSE), 0)
    local event = go(p, keys({ dir = NORTH, ahead = 1, shift = true }), 3, 30, { grip = true, crash = true })
    check(event == "grip" and p.on == "wall", "he runs against it: " .. tostring(event))
    near(Prowl.body(p).f[3], 1, 0.01, "he does not look up the wall")
    go(p, keys({ dir = NORTH, ahead = 1, shift = true }), 0.5, 30)
    check(p.climb.at[3] > 4, "he does not run up it: " .. p.climb.at[3])
    local q = Prowl.new(world(HOUSE))
    Prowl.run(q, { 0, 16, 0 }, { 0, 5, 0 }, NORTH)
    q.sprint.speed = 5
    for _ = 1, 40 do
        q.sprint.speed = math.min(q.sprint.speed, 5)
        local e = Prowl.step(q, keys({ dir = NORTH, ahead = 1, shift = true }), 1 / 30)
        check(e ~= "grip" or q.sprint == nil, "")
        if e == "grip" then break end
    end
    local slow = Prowl.new(world(HOUSE))
    Prowl.run(slow, { 0, 19, 0 }, { 0, 4, 0 }, NORTH)
    check(Prowl.step(slow, keys({ dir = NORTH, ahead = 1 }), 1 / 30) ~= "grip" and slow.on ~= "wall", "walking he climbs")
end)

test("no hanging on ceilings, and at somebody he flies past every wall", function()
    local p = Prowl.new(world({ -5, 0, 4, 5, 30, 6 }))
    Prowl.fly(p, { 0, 5, 0 }, { 0, 3, 12 }, NORTH)
    go(p, keys(), 3, 30, { land = true }, function() check(p.on ~= "wall", "he hangs on the ceiling") end)
    check(p.on == "ground", "he does not come down")
    local q = Prowl.new(world(HOUSE))
    Prowl.fly(q, { 0, 14, 0 }, { 0, 11.5, 9.5 }, NORTH)
    check(go(q, keys(), 3, 30, { land = true, grip = true }, nil, true) == "land", "he holds on though he flies at somebody")
end)

test("round a pillar one metre thick he goes on and on, at few pictures a second, too", function()
    for _, fps in ipairs({ 5, 10, 30 }) do
        local p, sides = climber({ -0.5, 19, 0, 0.5, 20, 30 }), {}
        p.world = world({ -0.5, 20, 0, 0.5, 21, 30 })
        p.climb.at = { 0, 20, 5 }
        for _ = 1, 3 * fps do
            check(Prowl.step(p, keys({ dir = EAST, right = 1, shift = true }), 1 / fps) == nil and p.on == "wall", fps .. ": he falls off it")
            for _, n in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                if p.climb.n[1] * n[1] + p.climb.n[2] * n[2] > 0.9 then sides[n[1] .. n[2]] = true end
            end
        end
        check(vim.tbl_count(sides) >= 2, fps .. ": he does not get round it")
    end
end)

test("round the corner of a house he goes on, and through no wall", function()
    local w = world(HOUSE)
    local p = climber()
    p.world = w
    p.climb.at = { 0, 20, 5 }
    local turned = false
    go(p, keys({ dir = EAST, right = 1, shift = true }), 3, 30, { off = true }, function()
        local feet = Prowl.feet(p)
        check(not (feet[1] > -9.95 and feet[1] < 9.95 and feet[2] > 20.05 and feet[2] < 39.95 and feet[3] < 9), "the player is in the house")
        turned = turned or p.climb ~= nil and p.climb.n[1] > 0.9
    end)
    check(turned, "he does not get round the corner")
end)

test("where a human can stand: on the ground under him, or nowhere", function()
    local p = climber()
    near(Prowl.below(p)[3], 0, 1e-6, "not on the ground")
    check(Prowl.below(p)[2] < 20, "in the house")
    local q = Prowl.new({ ray = function() end, surface = function() end })
    Prowl.fly(q, { 0, 0, 50 }, { 0, 0, 0 }, NORTH)
    check(Prowl.below(q) == nil, "there is none")
    check(Prowl.run(q, { 0, 0, 0 }, { 0, 0, 0 }, NORTH) == false, "he runs on nothing")
end)

-- Scents ----------------------------------------------------------------------------------------

-- Somebody walks from `from` along `way` at 1.5 m/s for `seconds`.
local function walk(s, who, from, way, seconds, foe)
    local p = from
    for _ = 1, seconds * 10 do
        p = add(p, way, 0.15)
        Scent.tick(s, 0.1)
        Scent.note(s, who, p, foe)
    end
    return p
end
local VIEW = { at = { 0, 0, 2 }, dir = NORTH, fov = 60 }
local W, HIGH = 1920, 1080

test("a trail has a mark every metre and a half, not too many, and is gone after forty seconds", function()
    local s = Scent.new()
    walk(s, "a", { 0, 10, 0 }, NORTH, 20)
    local marks = s.trails.a.marks
    for i = 2, #marks do near(len(sub(marks[i], marks[i - 1])), 1.6, 0.16, "from mark to mark") check(marks[i].t > marks[i - 1].t, "older or newer") end
    check(#marks >= 17 and #marks <= 20, #marks .. " marks of 30 m")
    walk(s, "a", { 0, 40, 0 }, NORTH, 40)
    check(#s.trails.a.marks <= 28, "too many: " .. #s.trails.a.marks)
    for _ = 1, 390 do Scent.tick(s, 0.1) end
    check(s.trails.a ~= nil, "gone too soon")
    for _ = 1, 20 do Scent.tick(s, 0.1) end
    check(s.trails.a == nil, "it stays for ever")
end)

test("whoever appears somewhere else leaves no line across the town", function()
    local s = Scent.new()
    walk(s, "a", { 0, 10, 0 }, NORTH, 8)
    Scent.note(s, "a", { 60, 10, 0 })
    check(#s.trails.a.marks == 1, "a line across the town")
end)

test("somebody seen for the first time has come from somewhere", function()
    local s = Scent.new()
    Scent.tick(s, 30)
    Scent.note(s, "a", { 0, 20, 0 })
    Scent.before(s, "a", { 0, 1.5, 0 }, 9)
    local marks = s.trails.a.marks
    check(#marks == 6, #marks .. " marks")
    near(marks[1][2], 12, 1e-6, "the first one") near(marks[1].t, 30 - 8 / 1.5, 1e-6, "its age")
    Scent.before(s, "a", { 0, 1.5, 0 }, 9)
    check(#marks == 6, "twice")
    Scent.note(s, "b", { 0, 20, 0 })
    Scent.before(s, "b", { 0, 0.1, 0 }, 9)
    check(#s.trails.b.marks == 1, "somebody who stands has come from nowhere")
end)

test("the lines are where the trail is to be seen, and nearer ones are thicker", function()
    local s = Scent.new()
    Scent.note(s, "a", { 0, 10, 0 }) Scent.note(s, "a", { 0, 12, 0 })
    local lines, dots = Scent.lines(s, VIEW, { 0, 0, 1 }, W, HIGH)
    check(#lines == 1 and #dots == 1, #lines .. " lines, " .. #dots .. " dots")
    local l, scale = lines[1], HIGH / 2 / math.tan(math.rad(30))
    near(l[1], W / 2, 0.01, "to the side") near(l[2], HIGH / 2 + 1.88 / 10 * scale, 0.01, "how low the near end is")
    near(l[4], HIGH / 2 + 1.88 / 12 * scale, 0.01, "how low the far end is")
    near(dots[1][2], HIGH / 2 + 1 / 12 * scale, 0.01, "the dot")
    local far = Scent.new()
    Scent.note(far, "a", { 0, 60, 0 }) Scent.note(far, "a", { 0, 62, 0 })
    check(Scent.lines(far, VIEW, { 0, 0, 1 }, W, HIGH)[1][7] < l[7], "far ones are as thick")
    local right = Scent.new()
    Scent.note(right, "a", { 3, 10, 0 }) Scent.note(right, "a", { 3, 12, 0 })
    check(Scent.lines(right, VIEW, { 0, 0, 1 }, W, HIGH)[1][1] > W / 2 + 200, "right is left")
    local turned = Scent.lines(s, { at = { 0, 0, 2 }, dir = norm({ 0.3, 1, 0 }), fov = 60 }, { 0, 0, 1 }, W, HIGH)
    check(turned[1][1] < W / 2 - 100, "it does not turn with the camera")
    local down = Scent.lines(s, { at = { 0, 0, 2 }, dir = norm({ 0, 1, -0.3 }), fov = 60 }, { 0, 0, 1 }, W, HIGH)
    check(down[1][2] < l[2] - 100, "it does not tilt with the camera")
end)

test("nothing behind the camera, and a line that begins there is cut", function()
    local s = Scent.new()
    Scent.note(s, "a", { 0, -10, 0 }) Scent.note(s, "a", { 0, -8, 0 })
    local lines, dots = Scent.lines(s, VIEW, { 0, 0, 1 }, W, HIGH)
    check(#lines == 0 and #dots == 0, "seen behind the camera")
    local level = Scent.new() -- as high as the camera
    Scent.note(level, "a", { 0, -10, 1.88 }) Scent.note(level, "a", { 0, -8, 1.88 })
    check(#Scent.lines(level, VIEW, { 0, 0, 1 }, W, HIGH) == 0, "a line behind the camera")
    for _, way in ipairs({ 1, -1 }) do
        local t = Scent.new()
        Scent.note(t, "a", { 0, -1 * way, 1.5 }) Scent.note(t, "a", { 0, 5 * way, 1.5 })
        lines = Scent.lines(t, VIEW, { 0, 0, 1 }, W, HIGH)
        check(#lines == 1, "a line through the camera: " .. #lines)
        for i = 1, 4 do check(lines[1][i] - lines[1][i] == 0 and math.abs(lines[1][i]) < 3000, "a line to nowhere") end
        check(math.min(lines[1][2], lines[1][4]) > HIGH / 2, "a line that is lower than the camera goes up")
        check(math.max(lines[1][2], lines[1][4]) > HIGH / 2 + 300, "it is not cut near the camera")
    end
end)

test("old ones are paler and greener, enemies red; from eighty metres on there is none", function()
    local s = Scent.new()
    walk(s, "a", { 0, 10, 0 }, NORTH, 1.6)
    local fresh = Scent.lines(s, VIEW, { 0, 0, 1 }, W, HIGH)[1]
    for _ = 1, 300 do Scent.tick(s, 0.1) end
    local lines, dots = Scent.lines(s, VIEW, { 0, 0, 1 }, W, HIGH)
    check(#dots == 0, "somebody who is not there any more")
    check(#lines >= 0 and fresh[5][1] > 0.9, "not amber")
    local two = Scent.new()
    walk(two, "a", { 0, 40, 0 }, SOUTH, 20)
    lines = Scent.lines(two, VIEW, { 0, 0, 1 }, W, HIGH)
    check(lines[#lines][6] < lines[1][6] - 0.2 and lines[#lines][5][1] < 0.6 and lines[1][5][1] > 0.9, "old ones look like new ones")
    local foe = Scent.new()
    walk(foe, "a", { 0, 10, 0 }, NORTH, 4, true)
    lines, dots = Scent.lines(foe, VIEW, { 0, 0, 1 }, W, HIGH)
    check(lines[1][5][2] < 0.3 and dots[1][4][2] < 0.3, "an enemy is not red")
    local far = Scent.new()
    walk(far, "a", { 0, 82, 0 }, NORTH, 4)
    check(#Scent.lines(far, VIEW, { 0, 0, 1 }, W, HIGH) == 0, "too far")
end)

test("in a crowd the nearest are drawn, and not more than the game can stand", function()
    local s = Scent.new()
    for k = 1, 40 do for m = 0, 27 do Scent.note(s, "p" .. k, { k - 20, 8 + k + 1.7 * m, 0 }) end end
    local lines, dots = Scent.lines(s, VIEW, { 0, 0, 1 }, W, HIGH)
    check(#lines <= 420 and #lines > 200, #lines .. " lines")
    for i = 2, #dots do check(dots[i][3] <= dots[i - 1][3], "they are not in the order of how near they are") end
    check(#dots > 8, #dots .. " people")
    local one = Scent.new()
    for m = 0, 27 do Scent.note(one, "p1", { -19, 9 + 1.7 * m, 0 }) end
    local first = Scent.lines(one, VIEW, { 0, 0, 1 }, W, HIGH)[1]
    for i = 1, 4 do near(lines[1][i], first[i], 1e-6, "somebody else than the nearest comes first") end
end)

H.finish()
