-- DERINGA's powers in the made-up game: swimming and leaping, drying out, the bite, the jet, the wave, the whirlpool and
-- the burst; and by itself lib/swim.luau.
-- Run from the project folder: nvim -l tests/tide.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm
local ME = "ped-1"
local POWERS = { "dr_jet", "dr_wave", "dr_swirl", "dr_crown", "dr_drops", "dr_foam" } -- what only the powers put into the world
local LEGS, TAIL = { "dr_thigh", "dr_calf", "dr_foot" }, { "dr_ring", "dr_fan" }
local BODY = { dr_skull = 1, dr_eyes = 1, dr_crest = 1, dr_jaw = 1, dr_torso = 1, dr_breast = 1, dr_lights = 1, dr_fin = 1, dr_hips = 1, dr_arm = 2, dr_fore = 2, dr_hand = 2, dr_paddle = 2, dr_thigh = 2, dr_calf = 2, dr_foot = 2 }
local GROUND = { -900, -900, -10, 900, 1900, 0 }
local SEA, DEEP = { { -900, -900, -60, 900, 1900, -30 } }, { -900, 3 } -- water everywhere, its ground and its surface
local SHORE, BAY = { { -900, -900, -60, 900, 20, 0 }, { -900, 20, -60, 900, 1900, -12 } }, { 20, -0.4 } -- land, and water from y = 20 on
local KEYS = { "LMB", "RMB", "E", "G" }

local function into(g, name)
    g.press("T")
    for _ = 1, 10 do
        if g.texts[name] then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as DERINGA, looking north. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into(g, "DERINGA")
    local fps = opts.fps
    opts.fps = 12 -- quicker until she is there
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no DERINGA")
    for _ = 1, 40 do -- her water comes after her
        if g.logged("DERINGA's water ready") and g.time > 3 then break end
        g.run(0.25)
    end
    opts.fps = fps
    g.run(0.1)
    check(g.logged("DERINGA's water ready"), "her water does not come")
    g.shaken, g.puffs, g.shocks, g.sounds, g.playing = {}, {}, {}, {}, {}
    return g
end
local function sea(more) return game(vim.tbl_extend("force", { boxes = SEA, water = DEEP }, more or {})) end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function seen(g, model) return H.pieces(g, model, true) end
local function count(g, list)
    local n = 0
    for _, k in ipairs(list) do n = n + seen(g, k) end
    return n
end
local function places(g, model)
    local out = {}
    for h, o in pairs(g.objects) do if g.visible[h] and o.model:sub(1, #model) == model then table.insert(out, o.pos) end end
    return out
end
local function fine(g, why)
    local line = g.logged(" failed: ")
    for _, f in ipairs({ "deringa", "swim", "chain", "poser" }) do line = line or g.logged(f .. ".") or g.logged(f .. "_powers") end
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function untouched(o) return o.hp == 200 and not o.limp and len(o.vel) == 0 and (o.pace or 1) == 1 and not o.doors end
local function quiet(g, why)
    fine(g, why)
    check(count(g, POWERS) == 0, why .. ": " .. count(g, POWERS) .. " of her things are left")
    check(not g.frozen and g.solid, why .. ": she is held")
    local asked = g.calls["PED::GET_PED_NEARBY_VEHICLES"]
    g.run(1)
    check(g.calls["PED::GET_PED_NEARBY_VEHICLES"] == asked, why .. ": she still looks which cars are there")
end
local function said(g, text) for t in pairs(g.texts) do if t:find(text, 1, true) then return true end end return false end

-- lib/swim.luau by itself -----------------------------------------------------------------------

local function swim() return require("@/swim") end
local NORTH, SOUTH = { 0, 1, 0 }, { 0, -1, 0 }
local function world(boxes, wet)
    return { ray = H.world(boxes), water = function(p, h) if wet and p[2] > wet[1] and wet[2] < p[3] + h then return wet[2] end end }
end
local OCEAN = { { -9000, -9000, -80, 9000, 9000, -50 } }
local function go(s, w, wish, seconds, dt, each)
    dt = dt or 1 / 30
    local got
    for _ = 1, math.floor(seconds / dt + 0.5) do
        got = swim().step(s, w, wish, dt)
        wish.leap = false
        if each then each(got) end
        if got ~= "swim" then break end
    end
    return got
end

test("swim: easy and fast in every direction, the same at any frame rate, and still when no key is down", function()
    for _, fps in ipairs({ 10, 30, 120 }) do
        for _, dir in ipairs({ NORTH, SOUTH, { 1, 0, 0 }, norm({ 0, 1, -0.7 }) }) do
            local w = world(OCEAN, { -9000, 0 })
            local s = swim().new({ 0, 0, -12 }, { 0, 0, 0 }, 0)
            check(go(s, w, { dir = dir }, 2, 1 / fps) == "swim")
            near(len(s.v), swim().EASY, 0.3, fps .. ": easy")
            check(dot(norm(s.v), dir) > 0.99, "the wrong way")
            check(dot(s.way, dir) > 0.95, "she does not look there: " .. vim.inspect(s.way))
            go(s, w, { dir = dir, fast = true }, 1.4, 1 / fps)
            near(len(s.v), 25, 0.6, fps .. ": fast")
            go(s, w, {}, 3.5, 1 / fps)
            check(len(s.v) < 0.4, fps .. ": she drifts on: " .. len(s.v))
            check(math.abs(s.way[3]) < 0.2, "she does not lie level: " .. s.way[3])
        end
    end
end)

test("swim: she stays in the water along its surface, and leaps eight metres out of it", function()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local w = world(OCEAN, { -9000, 0 })
        local s = swim().new({ 0, 0, -3 }, { 0, 0, 0 }, 0)
        go(s, w, { dir = norm({ 0, 1, 0.3 }), fast = true }, 4, 1 / fps, function() check(s.at[3] < 0 and not s.air, fps .. ": out of the water") end)
        check(s.at[3] > -0.7, fps .. ": she does not come up: " .. s.at[3])
        local top, left, back, from = -9, 0, 0, s.at[2]
        go(s, w, { dir = NORTH, fast = true, leap = true }, 4, 1 / fps, function()
            top = math.max(top, s.at[3])
            if s.left then left = left + 1 elseif s.splash then back = back + 1 end
        end)
        near(top, 8, 0.7, fps .. ": how high")
        check(left == 1 and back == 1 and not s.air and s.at[3] < 0, fps .. ": in and out: " .. left .. " " .. back)
        check(s.at[2] > from + 25, "she does not get on")
        -- Steeply up and fast she shoots out without the key.
        s = swim().new({ 0, 0, -15 }, { 0, 0, 0 }, 0)
        top = -99
        go(s, w, { dir = norm({ 0, 0.5, 1 }), fast = true }, 2.6, 1 / fps, function() top = math.max(top, s.at[3]) end)
        check(top > 3 and top < 9.5, fps .. ": how high from below: " .. top)
        -- From deep down the key does nothing.
        s = swim().new({ 0, 0, -20 }, { 0, 0, 0 }, 0)
        go(s, w, { leap = true }, 1, 1 / fps)
        check(not s.air and s.at[3] < -15, "leaps from the deep")
    end
end)

test("swim: on the ground, on the shore, over an edge, and where there is nothing", function()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local w = world({ { -900, -900, -60, 900, 40, -8 }, { -900, 40, -60, 900, 900, -0.6 } }, { -900, 0 })
        local s = swim().new({ 0, 0, -3 }, { 0, 0, 0 }, 0)
        check(go(s, w, { dir = { 0, 0, -1 }, fast = true }, 2, 1 / fps) == "swim")
        near(s.at[3], -7.4, 0.05, "how near the ground")
        near(s.bed, -8, 0.01, "the ground")
        s = swim().new({ 0, 20, -0.5 }, { 0, 0, 0 }, 0)
        local got = go(s, w, { dir = NORTH }, 5, 1 / fps)
        check(got == "land" and s.at[2] > 40 and s.at[2] < 43, fps .. ": the shore: " .. tostring(got) .. " " .. s.at[2])
        near(s.at[3], 0, 0.05, "how high she stands there")
        -- A leap onto the land.
        w = world({ { -900, -900, -60, 900, 20, -9 }, { -900, 20, -60, 900, 900, 1 } }, { -900, 0 })
        w.water = function(p, h) if p[2] < 20 and p[3] + h > 0 then return 0 end end
        s = swim().new({ 0, 8, -0.4 }, { 0, 9, 0 }, 0)
        got = go(s, w, { dir = NORTH, leap = true }, 6, 1 / fps)
        check(got == "land" and s.at[2] > 20 and s.fell > 8, "onto land: " .. tostring(got) .. " " .. s.at[2] .. " " .. tostring(s.fell))
        near(s.at[3], 1.6, 0.05, "how high on land")
    end
    -- Where the water ends she falls.
    local s = swim().new({ 0, 0, -2 }, { 0, 0, 0 }, 0)
    local w = world({ { -900, -900, -90, 900, 900, -30 } }, { -900, 0 })
    w.water = function(p) return p[2] < 10 and 0 or nil end
    check(go(s, w, { dir = NORTH }, 6) == "land" and s.fell > 15, "she hangs in the air")
    s = swim().new({ 0, 0, 0 }, { 0, 0, 0 }, 0)
    check(go(s, { ray = function() end, water = function() end }, {}, 3) == "lost" and s.t < 1.2, "falls for ever")
end)

test("swim: walls stop her, along them she slides, and she never gets into one", function()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local wall = { -900, 12, -90, 900, 900, 60 }
        local w = world({ OCEAN[1], wall }, { -9000, 0 })
        for _, dir in ipairs({ NORTH, norm({ 1, 1, 0 }), norm({ 1, 0.4, -0.2 }) }) do
            local s = swim().new({ 0, 0, -10 }, { 0, 0, 0 }, 0)
            local bumped = nil
            go(s, w, { dir = dir, fast = true }, 3, 1 / fps, function()
                check(s.at[2] < 11.6, fps .. ": she is in the wall: " .. s.at[2])
                bumped = bumped or s.bumped
            end)
            if dir == NORTH then check(bumped and bumped.hard > 12, "it is not told") else check(s.at[1] > 20, "she sticks to it: " .. s.at[1]) end
        end
    end
end)

test("swim: she looks where she is told to while something pushes her back", function()
    local w = world(OCEAN, { -9000, 0 })
    local s = swim().new({ 0, 0, -10 }, { 0, 0, 0 }, 0)
    go(s, w, { face = NORTH }, 2, nil, function() s.v = add(s.v, NORTH, -0.4) end)
    check(s.v[2] < -2 and s.way[2] > 0.9 and math.abs(s.yaw) < 0.1, "she turns round")
end)

-- The body --------------------------------------------------------------------------------------

test("she is whole on her legs, without a tail; and in the water with a tail, without legs", function()
    local g = game()
    local n = 0
    for model, want in pairs(BODY) do
        n = n + want
        check(seen(g, model) == want, model .. ": " .. seen(g, model) .. " and not " .. want)
    end
    check(n == 23 and count(g, TAIL) == 0, "a tail on land")
    for _, p in ipairs(places(g, "dr_foot")) do check(p[3] < 0.3 and flat(p, g.pos) < 0.6, "her feet are not on the ground") end
    for _, p in ipairs(places(g, "dr_skull")) do check(p[3] > 1.55 and p[3] < 2, "how tall she is: " .. p[3]) end
    g.run(1)
    quiet(g, "standing")
    g = sea()
    g.run(0.5)
    check(count(g, LEGS) == 0 and count(g, TAIL) == 5, "in the water: " .. count(g, LEGS) .. " legs, " .. count(g, TAIL) .. " of the tail")
    check(g.frozen and not g.solid, "the game still has her")
    fine(g, "in the water")
end)

test("the long and the short change, on land and in the water: she comes out of a shell and opens her jaw", function()
    for how, morph in pairs({ long = "Always", short = "Short" }) do
        for _, wet in ipairs({ false, true }) do
            local g = start({ models = true, bones = "fine", fps = 30, moves = true, boxes = wet and SEA or nil, water = wet and DEEP or nil, stored = { settings = { morph = morph } } })
            g.swims = wet
            into(g, "DERINGA")
            local shell, open, rain, times, was = 0, 0, 0, 0, 0
            g.run(9, function()
                shell, rain = math.max(shell, seen(g, "dr_plate")), math.max(rain, seen(g, "dr_drops"))
                if g.visible[ME] == false and seen(g, "dr_skull") == 1 then
                    local wide = require("@/aliens/deringa_powers").jaw()
                    if wide > 0.45 and was <= 0.45 then times = times + 1 end
                    open, was = math.max(open, wide), wide
                end
            end)
            check(g.heard("deringa/enter") == 1, how .. ": she is not heard")
            check(shell > 10, how .. ": no shell: " .. shell)
            check(open > 0.8, how .. ": her jaw stays shut: " .. open)
            check(times == (how == "long" and not wet and 2 or 1), how .. ": it opens " .. times .. " times")
            check(rain > 0, how .. ": no water runs from her")
            local wide = require("@/aliens/deringa_powers").jaw()
            check(wide < 0.2, how .. ": it stays open")
            if wet then check(g.frozen and count(g, TAIL) == 5, how .. ": she does not swim") else quiet(g, how) end
        end
    end
end)

test("on land the game carries her, and her steps are heard", function()
    local g = game()
    g.hold("W")
    g.run(2)
    check(g.pos[2] > 5 and not g.frozen, "she does not walk")
    check(g.heard("deringa/step") > 1, "nothing is heard")
    g.release("W") g.press("SPACE") g.run(0.3)
    quiet(g, "walking")
end)

-- The water -------------------------------------------------------------------------------------

test("she swims where she looks, 25 metres a second with Shift, down with Ctrl, and her breath never ends", function()
    local g = sea()
    check(g.breath[ME] and g.breath[ME] > 1e5, "she runs out of breath")
    g.run(0.5)
    local from = g.pos[3]
    g.hold("W") g.hold("SHIFT")
    g.pitch = -0.4
    g.run(1.5)
    check(g.pos[2] > 15 and g.pos[3] < from - 4, "she does not dive: " .. g.pos[2] .. " " .. g.pos[3])
    local was = { unpack(g.pos) }
    g.run(1)
    near(len(sub(g.pos, was)), 25, 1, "how fast")
    check(g.filmed, "the camera stays behind")
    local skull, hips, fan = places(g, "dr_skull")[1], places(g, "dr_hips")[1], places(g, "dr_fan")[1]
    check(skull[2] > hips[2] + 0.4 and hips[2] > fan[2] + 0.8 and skull[3] < hips[3] + 0.2, "she does not lie in the water")
    g.release("W") g.release("SHIFT")
    g.run(2)
    was = g.pos[3]
    g.hold("CTRL")
    g.run(0.8)
    check(g.pos[3] < was - 3, "Ctrl does not take her down")
    g.release("CTRL")
    g.pitch = 0
    g.run(1.5)
    was = { unpack(g.pos) }
    g.hold("D")
    g.run(1.5)
    check(g.pos[1] > was[1] + 8, "D does not take her to the right")
    check(math.abs(require("@/swim").EASY - 11) < 1e-6)
    fine(g, "swimming")
end)

test("Space leaps out of the water with a splash and she comes back into it", function()
    local g = sea()
    g.pitch = 0.3
    g.hold("W")
    g.run(3)
    g.sounds, g.puffs = {}, {}
    local top = 0
    g.press("SPACE")
    g.run(3.5, function() top = math.max(top, g.pos[3]) end)
    check(top > 3 + 7 and top < 3 + 9.2, "how high: " .. top)
    check(g.heard("deringa/leap") == 1 and g.heard("deringa/dive") == 1, "it is not heard: " .. g.heard("deringa/leap") .. " " .. g.heard("deringa/dive"))
    check(#g.puffs >= 2, "no splash")
    check(g.pos[3] < 3 and g.frozen)
    fine(g, "leap")
end)

test("from the shore into the water and out again: legs, tail, legs", function()
    local g = game({ boxes = SHORE, water = BAY, gravity = true })
    g.hold("W")
    for _ = 1, 40 do g.run(0.25) if g.frozen then break end end
    check(g.frozen and g.pos[2] > 19, "she does not swim")
    g.run(1.5)
    check(count(g, TAIL) == 5 and count(g, LEGS) == 0, "no tail")
    g.release("W")
    g.run(0.5)
    g.yaw = math.pi
    g.pitch = 0.1
    g.hold("W") g.hold("SHIFT")
    g.run(1.0)
    g.press("SPACE")
    for _ = 1, 60 do g.run(0.1) if not g.frozen then break end end
    check(g.free() and g.pos[2] < 20 and g.pos[3] > 0.8 and g.pos[3] < 1.3, "she does not come out: " .. vim.inspect(g.pos))
    g.release("W") g.release("SHIFT")
    g.run(0.3)
    check(count(g, TAIL) == 0 and count(g, LEGS) == 6, "no legs")
    quiet(g, "out")
end)

test("in water that is not deep she walks", function()
    for _, deep in ipairs({ 0.9, 1.25 }) do
        local g = game({ water = { -900, deep } })
        g.hold("W")
        g.run(1.5)
        check(not g.frozen and g.pos[2] > 4 and count(g, LEGS) == 6, "she swims in a puddle of " .. deep .. " m")
        g.release("W")
    end
end)

-- How often she goes from her legs to swimming or back within `seconds`; `each(t)`: what happens in every frame.
local function changes(g, seconds, each)
    local n, was = 0, g.frozen == true
    for i = 1, math.floor(seconds * 30 + 0.5) do
        if each then each(i / 30) end
        g.run(1 / 30)
        local now = g.frozen == true
        if now ~= was then n, was = n + 1, now end
    end
    return n
end

test("in shallow water she makes up her mind: she does not swim and stand by turns", function()
    -- The game makes people swim in less water than she begins to swim in.
    for _, deep in ipairs({ 0.8, 0.95, 1.05, 1.15, 1.25, 1.34, 1.36, 1.5 }) do
        local g = game({ water = { -900, deep }, swims_from = 0.6 })
        local n = changes(g, 3)
        check(n <= 1, deep .. " m deep, standing: " .. n .. " changes")
        check(g.frozen == (deep > 1.1), deep .. " m deep: she swims: " .. tostring(g.frozen))
        g.hold("W")
        n = changes(g, 3)
        check(n <= 1, deep .. " m deep, going: " .. n .. " changes")
        -- Looking down she swims along the ground.
        g.pitch = -0.7
        n = changes(g, 3)
        g.release("W")
        check(n <= 1, deep .. " m deep, looking down: " .. n .. " changes")
        fine(g, deep .. " m deep")
    end
    -- Waves go up and down round the depth in which she begins.
    local wet = { -900, 1.35 }
    local g = game({ water = wet })
    local n = changes(g, 8, function(t) wet[2] = 1.35 + 0.2 * math.sin(t * 5) end)
    check(n <= 1, "waves: " .. n .. " changes")
    -- And it is over when there is too little of it.
    g.run(0.5)
    check(g.frozen and count(g, TAIL) == 5, "she does not swim in the waves")
    wet[2] = 0.7
    g.run(0.5)
    check(g.free() and count(g, LEGS) == 6 and count(g, TAIL) == 0, "she lies on dry ground")
    quiet(g, "out of the waves")
end)

test("the game puts her elsewhere: she lets go, and swims on if there is water", function()
    local g = sea()
    g.run(0.5)
    g.pos = { 300, 300, 1 }
    g.run(0.2)
    check(flat(g.pos, { 300, 300 }) < 5, "she goes back: " .. vim.inspect(g.pos))
    fine(g, "moved")
end)

test("after 90 seconds on land she dries: told once, slower and slower, never below half; water makes it good", function()
    local opts = { boxes = SHORE, water = { 20, 0.6 }, fps = 12 }
    local g = game(opts)
    check((g.pace or 1) == 1)
    g.run(85)
    check((g.pace or 1) == 1 and not said(g, "drying"), "she dries too early")
    local told = 0
    for _ = 1, 100 do g.run(0.1) if g.heard("deringa/dry") > 0 then break end end
    check(g.heard("deringa/dry") == 1, "it is not heard")
    check(said(g, "drying out"), "it is not said")
    g.run(1 / 12)
    g.run(12)
    local half = g.pace
    check(half < 0.95 and half > 0.6, "how slow half way: " .. tostring(half))
    g.run(30)
    near(g.pace, 0.5, 0.02, "how slow in the end")
    check(g.heard("deringa/dry") == 1, "it is heard again")
    g.pos = { 0, 24, 1 } -- she stands in the water
    g.run(0.3)
    check(g.pace == 1 and g.heard("deringa/wet") == 1, "water does not help: " .. tostring(g.pace))
    g.pos = { 0, 0, 1 }
    g.run(60)
    check(g.pace == 1, "she is dry at once again")
    fine(g, "dry")
end)

test("in the water she does not dry, and it wets her at once", function()
    local g = sea({ fps = 12 })
    g.run(110)
    check(g.heard("deringa/dry") == 0, "she dries in the water")
    g = game({ boxes = { { -900, -900, -60, 900, 20, 0 }, { -900, 20, -60, 900, 1900, -30 } }, water = { 20, 3 }, fps = 12 })
    g.pos = { 0, 18, 1 }
    g.run(95)
    check(g.pace < 1 and g.heard("deringa/dry") == 1)
    g.pos = { 0, 24, 0 }
    g.run(0.6)
    check(g.frozen and g.pace == 1 and g.heard("deringa/wet") == 1, "deep water does not help")
end)

test("her own burst wets her as well, and as a human nobody is slow", function()
    local g = game({ fps = 12 })
    g.run(125)
    near(g.pace, 0.5, 0.02)
    g.press("G")
    g.run(0.2)
    check(g.pace == 1, "the burst does not wet her")
    g.run(125)
    near(g.pace, 0.5, 0.02)
    g.press("T", 0.7)
    g.run(1)
    check(g.pace == 1 and g.breath[ME] == 30, "the human stays slow: " .. tostring(g.pace) .. " " .. tostring(g.breath[ME]))
end)

-- The bite --------------------------------------------------------------------------------------

test("the bite: the jaw shoots forward and shuts, whoever is there is hurt and thrown, nobody else", function()
    local g = game({ others = { a = person(0.2, 2.2), b = person(0, 7), c = person(0, -2) } })
    g.hold("LMB")
    local out, wide = 0, 0
    g.run(0.16, function()
        local o, far = require("@/aliens/deringa_powers").jaw()
        out, wide = math.max(out, far), math.max(wide, o)
    end)
    g.release("LMB")
    check(out > 0.12 and wide > 0.9, "her jaw: " .. out .. " " .. wide)
    g.run(0.3)
    local o, far = require("@/aliens/deringa_powers").jaw()
    check(o < 0.3 and far < 0.05, "it stays out there")
    check(g.others.a.hp < 130 and g.others.a.limp and g.others.a.vel[2] > 4, "she does not bite")
    check(untouched(g.others.b) and untouched(g.others.c), "she bites somebody else")
    check(g.heard("deringa/bite") == 1)
    g.run(1)
    quiet(g, "bite")
end)

test("the bite takes the nearest one, and reaches no further than her jaw", function()
    local g = game({ others = { a = person(0.1, 1.5), b = person(-0.1, 2.6) } })
    g.press("LMB")
    g.run(0.4)
    check(g.others.a.hp < 200 and untouched(g.others.b), "she bites the one behind")
    g = game({ others = { a = person(0, 4.6) } })
    g.press("LMB")
    g.run(0.4)
    check(untouched(g.others.a), "she reaches too far")
end)

test("the bite tears off the door she stands at", function()
    for _, one in ipairs({ { 1.6, 0.2, 0, 0 }, { -1.6, 0.2, 0, 1 }, { 1.6, 1.6, 0, 2 }, { -1.6, 1.6, 0, 3 }, { -1.6, 1.6, 0, 1, true }, { 1.2, 0.3, math.pi, 1 } }) do
        local g = game({ others = { car = car(one[1], one[2], { heading = one[3], two = one[5] }) } })
        g.yaw = math.atan2(-one[1], one[2])
        g.press("LMB")
        g.run(0.4)
        local doors = g.others.car.doors or {}
        check(doors[one[4]] == "off", "door " .. one[4] .. ": " .. vim.inspect(doors))
        local n = 0
        for _ in pairs(doors) do n = n + 1 end
        check(n == 1 and g.heard("deringa/clang") == 1 and len(g.others.car.vel) > 1, "one door, and it is felt")
        fine(g, "door")
    end
end)

test("in the water she bites where she looks, up and down too", function()
    local g = sea({ others = { a = person(0, 2.0, { pos = { 0, 2.0, -0.8 } }) } })
    g.pitch = -0.65
    g.run(0.4)
    g.press("LMB")
    g.run(0.4)
    check(g.others.a.hp < 200, "she does not reach down")
    fine(g, "bite under water")
end)

-- The jet ---------------------------------------------------------------------------------------

test("the jet: from her mouth to the wall, pushes people and vehicles, as long as the key is held", function()
    local g = game({ boxes = { GROUND, { -20, 16, 0, 20, 17, 12 } }, others = { a = person(0, 8), car = car(0.4, 12), b = person(6, 8), c = person(0, 19) }, moves = true })
    g.pitch = -0.02
    g.hold("RMB")
    g.run(0.1)
    check(seen(g, "dr_jet") > 0 and seen(g, "dr_jet") < 9, "it is there at once: " .. seen(g, "dr_jet"))
    g.run(0.6)
    local first = 99
    for _, p in ipairs(places(g, "dr_jet")) do
        check(p[2] < 16, "it goes through the wall")
        first = math.min(first, flat(p, g.pos))
    end
    check(first < 1.7, "it does not begin at her mouth: " .. first)
    check(seen(g, "dr_foam") == 1, "no foam on the wall")
    local a, c = g.others.a, g.others.car
    check(a.limp and a.pos[2] > 9 and a.hp > 100 and a.hp < 200, "somebody stands in it: " .. vim.inspect(a.pos) .. a.hp)
    check(c.pos[2] > 12.3 or c.vel[2] > 1, "the car is not pushed")
    check(untouched(g.others.b) and untouched(g.others.c), "it hits somebody beside it or behind the wall")
    g.release("RMB")
    g.run(0.1)
    check(seen(g, "dr_jet") == 0 and seen(g, "dr_foam") == 0, "it does not end")
    g.run(1.5)
    quiet(g, "jet")
end)

test("the jet goes from the mouth of a swimmer, who looks along it and is pushed back", function()
    local g = sea()
    g.run(0.5)
    g.hold("RMB")
    g.run(1)
    check(seen(g, "dr_jet") > 10, "no jet: " .. seen(g, "dr_jet"))
    check(g.pos[2] < -0.3, "it does not push her")
    local skull, torso = places(g, "dr_skull")[1], places(g, "dr_hips")[1]
    check(skull[2] > torso[2], "she looks the wrong way")
    fine(g, "jet in water")
end)

test("the jet ends when her strength does", function()
    local g = game(nil, { energy = true })
    g.hold("RMB")
    g.run(1)
    check(seen(g, "dr_jet") > 0)
    g.run(9)
    check(seen(g, "dr_jet") == 0, "it never ends")
end)

-- The wave --------------------------------------------------------------------------------------

test("the wave rolls to where she looks, takes people and vehicles along, and is gone after", function()
    local g = game({ others = { a = person(1, 10), b = person(14, 10), c = person(0, -6), car = car(-2, 16) }, moves = true })
    g.press("E")
    local far, most, side = 0, 0, 0
    g.run(1.2, function()
        most = math.max(most, seen(g, "dr_wave"))
        for _, p in ipairs(places(g, "dr_wave")) do far, side = math.max(far, p[2]), math.max(side, math.abs(p[1])) end
    end)
    check(most == 5 and side > 3 and side < 4, "how wide it is: " .. most .. " " .. side)
    check(far > 12 and far < 20, "how fast it is: " .. far)
    local a, c = g.others.a, g.others.car
    check(a.limp and a.pos[2] > far - 3 and a.hp < 200 and a.hp > 100, "it does not take somebody along: " .. vim.inspect(a.pos) .. far)
    check(untouched(g.others.b) and untouched(g.others.c), "it takes somebody beside it")
    g.run(1.8)
    check(c.pos[2] > 30, "the car stays: " .. c.pos[2])
    check(a.pos[2] > 35, "it leaves somebody behind: " .. a.pos[2])
    check(seen(g, "dr_wave") == 0, "it never ends")
    check(g.heard("deringa/wave") == 1 and g.heard("deringa/crash") == 2)
    quiet(g, "wave")
end)

test("the wave goes over steps, breaks at a wall, and ends where the ground does", function()
    local g = game({ boxes = { GROUND, { -30, 10, 0, 30, 900, 0.5 } } })
    g.press("E")
    g.run(1.4)
    for _, p in ipairs(places(g, "dr_wave")) do near(p[3], 0.45, 0.12, "how high it is on the step") end
    check(seen(g, "dr_wave") == 5)
    g = game({ boxes = { GROUND, { -30, 12, 0, 0.4, 13, 9 } } })
    g.press("E")
    g.run(1.6)
    check(seen(g, "dr_wave") > 0 and seen(g, "dr_wave") < 5, "half of it breaks at the wall: " .. seen(g, "dr_wave"))
    for _, p in ipairs(places(g, "dr_wave")) do check(p[1] > 0, "it goes through the wall") end
    g = game({ boxes = { { -900, -900, -10, 900, 12, 0 }, { -900, 12, -60, 900, 900, -40 } } })
    g.press("E")
    g.run(1.6)
    check(seen(g, "dr_wave") == 0, "it goes on over nothing")
    quiet(g, "wave at an edge")
end)

test("the wave rolls over water too", function()
    local g = game({ boxes = { { -900, -900, -10, 900, 8, 0 }, { -900, 8, -60, 900, 900, -20 } }, water = { 8, -0.5 } })
    g.press("E")
    g.run(1.4)
    check(seen(g, "dr_wave") == 5, "it ends at the water")
    for _, p in ipairs(places(g, "dr_wave")) do near(p[3], -0.53, 0.1, "how high it is there") end
end)

-- The whirlpool and the burst -------------------------------------------------------------------

test("the whirlpool draws people and boats round and in, throws them out at the end, and lets her be", function()
    local g = sea({ others = { a = person(0, 24, { pos = { 0, 24, 2.4 }, limp = true }), boat = car(10, 30, { pos = { 10, 30, 2.8 } }), far = person(0, 60, { pos = { 0, 60, 2.4 } }) } })
    g.run(0.4)
    g.pitch = -0.05
    g.hold("G")
    g.run(1 / 30)
    g.release("G")
    -- The harness lets nobody move in the water: here they go as fast as she makes them.
    local mid, least, round = nil, 99, 0
    local function move()
        for _, name in ipairs({ "a", "boat" }) do
            local o = g.others[name]
            o.pos = add(o.pos, o.vel, 1 / 30)
        end
        local p = places(g, "dr_swirl_a")
        if #p == 3 then
            mid = { (p[1][1] + p[2][1] + p[3][1]) / 3, (p[1][2] + p[2][2] + p[3][2]) / 3, 3 }
            least = math.min(least, flat(g.others.a.pos, mid))
            local d, v = sub(g.others.a.pos, mid), g.others.a.vel
            round = math.max(round, math.abs(d[1] * v[2] - d[2] * v[1]) / math.max(0.5, len(d)))
        end
    end
    g.run(1.5, move)
    check(count(g, { "dr_swirl" }) == 13, "how much of it is seen: " .. count(g, { "dr_swirl" }))
    check(mid and mid[2] > 25 and mid[2] < 31, "where it is: " .. vim.inspect(mid))
    g.run(6.3, move)
    check(least < 4 and round > 5, "nobody is drawn in: " .. least .. " " .. round)
    check(untouched(g.others.far), "it reaches too far")
    check(math.abs(g.pos[2]) < 1, "she is drawn in herself")
    g.run(1.5, move)
    check(count(g, { "dr_swirl" }) == 0, "it never ends")
    check(g.others.a.vel[3] > 4, "it does not let go of them")
    fine(g, "whirlpool")
end)

test("no whirlpool where there is no water", function()
    local g = game({ boxes = { { -900, -900, -60, 900, 6, -20 }, { -900, 6, -60, 900, 900, 2 } }, water = { -900, 1.6 } })
    g.run(0.3)
    check(g.frozen)
    g.pitch = -0.1
    g.hold("G")
    g.run(1 / 30)
    check(count(g, { "dr_swirl" }) == 0 and said(g, "Not deep enough"), "a whirlpool on land")
end)

test("the burst on land throws everybody round her, the near ones further", function()
    local g = game({ others = { a = person(2, 1), b = person(-7, 0), c = person(0, 14), car = car(0, -5) } })
    g.press("G")
    g.run(0.2)
    local a, b = g.others.a, g.others.b
    check(a.limp and b.limp and a.vel[1] > 5 and b.vel[1] < -5 and len(a.vel) > len(b.vel) + 1, "how they fly")
    check(a.hp < b.hp and b.hp < 200, "how it hurts")
    check(g.others.car.vel[2] < -5 and untouched(g.others.c))
    check(seen(g, "dr_crown") == 9 and #g.shaken > 0 and g.heard("deringa/burst") == 1, "what is seen of it")
    check(count(g, { "dr_swirl" }) == 0, "a whirlpool on land")
    g.run(2)
    quiet(g, "burst")
end)

-- Ends ------------------------------------------------------------------------------------------

test("unloaded while her body or her water is on its way: nothing of it stays", function()
    for late = 0, 12 do
        for _, wheel in ipairs({ true, false }) do
            local g = start({ models = true, bones = "fine", fps = 30, delay = wheel and 9 or 5, stored = { settings = { morph = "Off" } } })
            if wheel then
                g.press("T")
                for _ = 1, 10 do
                    if g.texts.DERINGA then break end
                    g.press("RIGHT")
                end
            else
                into(g, "DERINGA")
                for _ = 1, 300 do
                    g.run(1 / 30)
                    if g.visible[ME] == false then break end
                end
            end
            g.run((1 + late * 4) / 30)
            g.arrive(99)
            g.unload()
            g.arrive(99)
            check(H.pieces(g, "dr_") == 0, late .. ": " .. H.pieces(g, "dr_") .. " pieces are left")
        end
    end
end)

test("limp or in a car she does nothing, and what she was doing ends", function()
    for _, state in ipairs({ "limp", "riding" }) do
        for _, key in ipairs(KEYS) do
            local g = game()
            g[state] = true
            g.hold(key)
            g.run(0.5)
            check(count(g, POWERS) == 0 and not g.frozen, state .. ": she begins with " .. key)
            fine(g, state)
        end
        local g = game()
        g.hold("RMB")
        g.run(0.4)
        g[state] = true
        g.run(0.1)
        check(seen(g, "dr_jet") == 0, state .. ": the jet goes on")
        fine(g, state)
    end
end)

for _, key in ipairs({ "W", "SPACE", "LMB", "RMB", "E", "G" }) do
    test("human again, unloaded or dead in the middle of what " .. key .. " does: free, and nothing stays", function()
        for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
            for _, wet in ipairs({ false, true }) do
                local g = (wet and sea or game)({ others = { a = person(1, 7) } })
                if wet then g.pitch = 0.2 g.hold("W") g.run(1.5) g.release("W") end
                g.hold(key)
                g.run(how == "T" and 0.2 or 0.45)
                if how == "T" then g.press("T", 0.7) g.run(1)
                elseif how == "unload" then g.unload()
                elseif how == "dead" then g.hp = 0 g.run(0.3)
                else g.events["vise.mods.restore_all"]() g.run(0.1) end
                local why = key .. " " .. how .. (wet and " in the water" or "")
                check(not g.frozen and g.solid and g.visible[ME] ~= false, why .. ": she is held or hidden")
                check(H.pieces(g, "dr_") == 0, why .. ": " .. H.pieces(g, "dr_") .. " pieces are left")
                check(not g.filmed, why .. ": the camera stays")
                check(g.breath[ME] == 30, why .. ": the human's breath: " .. tostring(g.breath[ME]))
                check((g.pace or 1) == 1, why .. ": the human is slow")
                fine(g, why)
            end
        end
    end)
end

for _, fps in ipairs({ 10, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, moves = true, others = { a = person(0, 2.2), b = person(1, 12), car = car(-2, 15) } })
        g.press("LMB")
        g.run(1)
        check(g.others.a.hp < 130, "the bite")
        g.press("E")
        g.run(3)
        check(g.others.b.limp and g.others.b.pos[2] > 15, "the wave: " .. g.others.b.pos[2])
        g.hold("RMB") g.run(0.6) g.release("RMB")
        g.press("G")
        g.run(4)
        quiet(g, fps .. " end")
        g = sea({ fps = fps })
        g.hold("W") g.hold("SHIFT")
        g.run(1.5)
        local was = { unpack(g.pos) }
        g.run(1)
        near(len(sub(g.pos, was)), 25, 1.2, "how fast she swims")
        fine(g, fps .. " swimming")
    end)
end

H.finish()
