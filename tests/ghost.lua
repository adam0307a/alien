-- SISVEL in the made-up game: floating, through walls and ceilings, out of sight, the scream, somebody else's body;
-- and lib/drift.luau by itself.
-- Run from the project folder: nvim -l tests/ghost.lua

local H = dofile("tests/harness.lua")
local test, check, start = H.test, H.check, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local GROUND = { -500, -500, -10, 500, 900, 0 }
local WALL = { -30, 10, 0, 30, 10.3, 8 } -- a garden wall, 30 cm thick
local BLOCK = { -30, 10, 0, 30, 22, 8 } -- 12 m of rock
local MOUNTAIN = { -500, 10, 0, 500, 900, 300 }
-- A house that is hollow: walls of 20 cm, a ceiling at 3 m, a flat roof, a room above.
local HOUSE = { GROUND, { -8, 10, 0, 8, 10.2, 6.4 }, { -8, 20, 0, 8, 20.2, 6.4 }, { -8, 10, 0, -7.8, 20.2, 6.4 }, { 7.8, 10, 0, 8, 20.2, 6.4 },
    { -8, 10, 3, 8, 20.2, 3.2 }, { -8, 10, 6.2, 8, 20.2, 6.4 } }
local function near(a, b, eps) return math.abs(a - b) <= eps end
local KEYS = { "SHIFT", "LMB", "E", "G", "SPACE", "CTRL" }

local function into_sisvel(g)
    g.press("T")
    for _ = 1, 10 do
        if g.texts.SISVEL then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as SISVEL, looking north from the middle of the map. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into_sisvel(g)
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no SISVEL")
    if not opts.lacks_object then
        for _ = 1, 40 do -- his rings come after him
            if g.logged("SISVEL's rings ready") then break end
            g.run(0.25)
        end
        check(g.logged("SISVEL's rings ready"), "his rings do not come")
    end
    g.run(1)
    g.shaken, g.puffs, g.shocks, g.sounds = {}, {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function seen(g, model) return H.pieces(g, model, true) end
local function place(g, model)
    for h, o in pairs(g.objects) do if g.visible[h] and o.model == model then return o.pos, o end end
end
local function feet(g) return g.pos[3] - 1 end
local function fine(g, why)
    local line = g.logged(" failed: ") or g.logged("sisvel.") or g.logged("sisvel_powers") or g.logged("a mistake")
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
-- Nothing of him is left, and everybody is as before.
local function clean(g, why)
    why = why or "?"
    fine(g, why)
    g.run(1.5)
    check(H.pieces(g, "sv_") == 0, why .. ": pieces are left: " .. H.pieces(g, "sv_"))
    check(g.free() and g.visible[ME] ~= false, why .. ": the player is not free")
    check(g.ignored ~= true and g.free_of_police ~= true, why .. ": nobody sees the player any more")
    check((g.proofs[ME] or 0) == 0, why .. ": the player cannot be hurt")
    for e, o in pairs(g.others) do check(o.calm ~= true and (o.task == nil or o.task.kind ~= "stand" and o.task.kind ~= "go"), why .. ": " .. e .. " is not free") end
end
-- What one frame moves him at most, in a run.
local function steps(g, seconds, each)
    local last, most = { g.pos[1], g.pos[2], g.pos[3] }, 0
    g.run(seconds, function()
        if each then each() end
        most = math.max(most, Gait.len(Gait.sub(g.pos, last)))
        last = { g.pos[1], g.pos[2], g.pos[3] }
    end)
    return most
end

-- Floating ----------------------------------------------------------------------------------------

test("he is whole: every layer once, the human out of sight", function()
    local g = game()
    for model, n in pairs({ sv_hood = 1, sv_inside = 1, sv_lip = 1, sv_slit_a = 1, sv_slit_b = 1, sv_slit_c = 1, sv_bell_a = 1, sv_bell_b = 1, sv_bell_c = 1, sv_hem_a = 1, sv_hem_b = 1, sv_hem_c = 1,
        sv_veil_a = 5, sv_veil_b = 5, sv_veil_c = 5, sv_frill = 3, sv_tail = 3, sv_hand_l = 1, sv_hand_r = 1, sv_claw = 0, sv_gape = 0, sv_wave = 0, sv_mist = 0 }) do
        check(seen(g, model) == n, model .. " " .. seen(g, model))
    end
    check(H.pieces(g, "sv_", true) <= 35, "too many pieces at once")
    local hood = place(g, "sv_hood")
    check(near(hood[3], 1.8, 0.1) and flat(hood, g.pos) < 0.2, "the hood is not over the place")
    check(near(place(g, "sv_bell_a")[3], 1.8, 0.1) and near(place(g, "sv_bell_b")[3], 1.5, 0.1) and near(place(g, "sv_bell_c")[3], 1.08, 0.1), "the bells do not hang one under the other")
    fine(g)
end)

test("he floats at 8 m/s over the ground, at any number of pictures, and stops softly", function()
    local ways = {}
    for _, fps in ipairs({ 22, 37, 60 }) do
        local g = game({ fps = fps })
        g.hold("W")
        local most = steps(g, 3)
        check(most < 8.3 / fps, "a jump of " .. most)
        check(math.abs(feet(g)) < 0.02, "not over the ground: " .. feet(g))
        table.insert(ways, g.pos[2])
        g.release("W")
        g.run(2)
        check(g.pos[2] > ways[#ways] + 0.8 and g.pos[2] < ways[#ways] + 3.5, "stops badly: " .. g.pos[2] - ways[#ways])
        local at = g.pos[2]
        g.run(1)
        check(near(g.pos[2], at, 0.02), "does not stand still")
        fine(g)
    end
    check(ways[1] > 20 and ways[1] < 24 and math.abs(ways[1] - ways[3]) < 0.6, table.concat(ways, " "))
end)

test("on the way his layers trail behind him, the lowest most", function()
    local g = game()
    g.hold("W")
    g.run(2)
    local hood, middle, low = place(g, "sv_hood"), place(g, "sv_bell_b"), place(g, "sv_bell_c")
    check(hood[2] - low[2] > 0.15 and middle[2] > low[2] and hood[2] > middle[2], "stiff: " .. hood[2] - low[2])
end)

test("the arrows steer too, and the sides", function()
    local g = game()
    g.hold("LEFT")
    g.run(1)
    g.release("LEFT")
    check(g.pos[1] < -4 and math.abs(g.pos[2]) < 0.3, "left")
    check(near(g.heading, math.pi / 2, 0.15), "the player is not turned like him: " .. g.heading)
    g.hold("DOWN")
    g.run(1)
    check(g.pos[2] < -4, "back")
end)

test("up and down: he stays where he is let go, and is never under the ground", function()
    local g = game()
    g.hold("SPACE")
    g.run(3)
    g.release("SPACE")
    g.run(1)
    local high = feet(g)
    check(high > 14 and high < 20, "up " .. high)
    g.run(2)
    check(near(feet(g), high, 0.05), "does not stay")
    g.hold("CTRL")
    local lowest = 99
    g.run(5, function() lowest = math.min(lowest, feet(g)) end)
    check(lowest > -0.05 and near(feet(g), 0, 0.05), "down " .. feet(g) .. ", lowest " .. lowest)
    g.release("CTRL")
    fine(g)
end)

test("he cannot rise into space", function()
    local g = game()
    g.hold("SPACE")
    g.run(30)
    check(feet(g) > 100 and feet(g) < 125, "at " .. feet(g))
end)

test("he follows the ground over a step, and goes round nothing that is low", function()
    local g = game({ boxes = { GROUND, { -30, 6, 0, 30, 40, 0.9 } } })
    g.hold("W")
    local most = steps(g, 2)
    check(near(feet(g), 0.9, 0.03) and g.pos[2] > 10, "at " .. feet(g))
    check(most < 0.6, "a jump of " .. most)
    g.release("W")
    g.hold("S")
    g.run(3)
    check(near(feet(g), 0, 0.03) and g.pos[2] < 3, "back at " .. feet(g))
end)

test("a cliff: he keeps his height and does not fall", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 10, 0 }, { -500, 10, -60, 500, 900, -40 } } })
    g.hold("W")
    g.run(4)
    check(g.pos[2] > 20 and near(feet(g), 0, 0.1), "at " .. feet(g))
end)

test("over water he floats too", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 10, 0 }, { -500, 10, -30, 500, 900, -20 } }, water = { 10, -0.5 } })
    g.hold("W")
    g.run(4)
    g.release("W")
    g.run(1)
    check(g.pos[2] > 20 and near(feet(g), -0.5, 0.05), "at " .. feet(g))
end)

test("a wall stops him, and he slides along it", function()
    local g = game({ boxes = { GROUND, WALL } })
    g.hold("W")
    g.run(3)
    check(g.pos[2] > 9 and g.pos[2] < 9.6, "at " .. g.pos[2])
    g.hold("D")
    g.run(1)
    check(g.pos[1] > 4.3 and g.pos[2] < 9.6, "does not slide: " .. g.pos[1] .. ", " .. g.pos[2])
    g.release("D")
    g.run(1)
    g.release("W")
    g.hold("S")
    local from = g.pos[2]
    g.run(0.4)
    check(from - g.pos[2] > 1.2, "he still pushes against the wall: " .. from - g.pos[2])
    g.release("S")
    check(g.heard("sisvel/bump") == 0 and g.heard("sisvel/pass") == 0, "makes a noise")
end)

test("he fits through a door", function()
    local g = game({ boxes = { GROUND, { -30, 10, 0, -0.1, 10.3, 8 }, { 0.8, 10, 0, 30, 10.3, 8 }, { -0.1, 10, 2.1, 0.8, 10.3, 8 } } })
    g.hold("W")
    g.run(3)
    check(g.pos[2] > 15 and g.pos[1] > 0.02 and g.pos[1] < 0.55, "at " .. g.pos[1] .. ", " .. g.pos[2])
end)

test("a ceiling stops him", function()
    local g = game({ boxes = { GROUND, { -30, -30, 5, 30, 30, 5.4 } } })
    g.hold("SPACE")
    g.run(3)
    check(feet(g) > 2.2 and feet(g) < 2.7, "at " .. feet(g))
end)

test("the camera is behind him, and never in a wall at his back", function()
    local g = game({ boxes = { GROUND, { -30, -2, 0, 30, -1.8, 9 } } })
    check(g.filmed and g.cam[2] > -1.8, "the camera is in the wall: " .. g.cam[2])
    g.hold("W")
    g.run(2)
    check(g.pos[2] - g.cam[2] > 4, "it does not go back: " .. g.pos[2] - g.cam[2])
end)

test("his bells make a sound, fewer when he stands than on the way", function()
    local g = game()
    g.run(6)
    local still = g.heard("sisvel/glide")
    g.hold("W")
    g.run(6)
    local fast = g.heard("sisvel/glide") - still
    check(still >= 2 and still <= 5 and fast >= 6 and fast <= 9, still .. " and " .. fast)
end)

-- Through walls -------------------------------------------------------------------------------------

test("Shift: through a wall, camera and all", function()
    local g = game({ boxes = { GROUND, WALL } })
    g.run(0.1)
    g.hold("SHIFT")
    g.hold("W")
    local most = steps(g, 1.4)
    check(g.pos[2] > 10.8, "still before it: " .. g.pos[2])
    check(most < 12.5 / 30, "a jump of " .. most)
    check(g.heard("sisvel/pass") == 1 and g.heard("sisvel/out") == 1, "no sound")
    check(g.cam[2] > 10.3, "the camera is left behind: " .. g.cam[2])
    g.release("SHIFT")
    g.run(1)
    check(g.pos[2] > 17 and math.abs(feet(g)) < 0.05, "does not go on")
    check(g.logged("through a wall"), "no word in the log")
    fine(g)
end)

test("in the wall the picture stays far behind, and right after it is on his side", function()
    local g = game({ boxes = { GROUND, WALL }, fps = 60 })
    g.hold("SHIFT")
    g.hold("W")
    local inside, after = 99, nil
    g.run(1.2, function()
        if g.pos[2] > 10.4 and g.pos[2] < 10.8 then inside = math.min(inside, g.pos[2] - g.cam[2]) end
        if g.pos[2] > 11 and g.pos[2] < 11.6 then after = math.min(after or 99, g.cam[2]) end
    end)
    check(inside > 3.5, "too near in the wall: " .. inside)
    check(after and after > 10.3, "it is in the wall: " .. tostring(after))
end)

test("rings spread where he goes in and where he comes out, and are gone again", function()
    local g = game({ boxes = { GROUND, WALL } })
    g.hold("SHIFT")
    g.hold("W")
    local most, spots = 0, {}
    g.run(1.2, function()
        most = math.max(most, seen(g, "sv_wave_a"))
        for h, o in pairs(g.objects) do if g.visible[h] and o.model == "sv_wave_a" then spots[string.format("%.1f", o.pos[2])] = true end end
    end)
    check(most >= 6, "no rings")
    check(spots["10.0"] and (spots["10.3"] or spots["10.4"]), "not on the wall: " .. table.concat(vim.tbl_keys(spots), " "))
    g.release("SHIFT")
    g.release("W")
    g.run(1)
    check(seen(g, "sv_wave") == 0, "rings are left")
end)

test("through 12 m of rock; the key let go: out on the nearer side", function()
    for _, k in ipairs({ { 0.25, false }, { 0.75, true } }) do
        local g = game({ boxes = { GROUND, BLOCK } })
        g.hold("SHIFT")
        g.hold("W")
        for _ = 1, 90 do
            g.run(1 / 30)
            if g.pos[2] > 10 + 12 * k[1] then break end
        end
        check(g.pos[2] > 10 and g.pos[2] < 22, "not in it")
        g.release("SHIFT")
        g.release("W")
        local most = steps(g, 1.5)
        check((g.pos[2] > 22.4) == k[2] and (g.pos[2] < 9.6) ~= k[2], "out at " .. g.pos[2])
        check(most < 0.6, "a jump of " .. most)
    end
end)

test("he can turn round in a wall", function()
    local g = game({ boxes = { GROUND, BLOCK } })
    g.hold("SHIFT")
    g.hold("W")
    for _ = 1, 90 do
        g.run(1 / 30)
        if g.pos[2] > 18 then break end
    end
    g.release("W")
    g.hold("S")
    g.run(1.5)
    check(g.pos[2] < 9.6, "at " .. g.pos[2])
end)

test("a mountain has no other side: he stays, and is told so", function()
    local g = game({ boxes = { GROUND, MOUNTAIN } })
    g.hold("SHIFT")
    g.hold("W")
    local said = false
    g.run(2, function() said = said or g.texts["Too thick to go through here"] end)
    check(g.pos[2] < 9.6 and said, "at " .. g.pos[2])
    local before = g.calls["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"]
    g.run(2)
    local rays = (g.calls["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] - before) / 60
    check(rays < 20, "looks for the other side too often: " .. rays .. " rays a frame")
    check(g.heard("sisvel/bump") >= 1 and g.heard("sisvel/bump") <= 5 and g.heard("sisvel/pass") == 0, "sounds " .. g.heard("sisvel/bump"))
end)

test("into a house, up through the ceiling and out on the roof", function()
    local g = game({ boxes = HOUSE })
    g.hold("SHIFT")
    g.hold("W")
    for _ = 1, 60 do
        g.run(1 / 30)
        if g.pos[2] > 12 then break end
    end
    g.release("W")
    g.run(0.5)
    check(g.pos[2] > 10.7 and g.pos[2] < 19.5 and near(feet(g), 0, 0.1), "not in the house: " .. g.pos[2] .. " " .. feet(g))
    g.hold("SPACE")
    g.run(1)
    check(feet(g) > 3.1, "not on the upper floor: " .. feet(g))
    g.run(2)
    check(feet(g) > 6.3, "not on the roof: " .. feet(g))
    g.release("SPACE")
    g.release("SHIFT")
    fine(g)
end)

test("without Shift the ceiling of a room stops him", function()
    local g = game({ boxes = HOUSE, pos = { 0, 15, 1 } })
    g.hold("SPACE")
    g.run(2)
    check(feet(g) > 0.3 and feet(g) < 0.7, "at " .. feet(g))
end)

test("tired: walls are walls again, and he is slower", function()
    local g = game(nil, { energy = true })
    g.hold("SHIFT")
    g.hold("W")
    g.run(3)
    check(steps(g, 0.5) > 11.5 / 30, "not fast")
    g.run(16)
    local slow = false
    g.run(8, function() slow = slow or Gait.len({ g.pos[1] - (g.was or g.pos)[1], g.pos[2] - (g.was or g.pos)[2], 0 }) < 8.5 / 30 and g.was ~= nil g.was = g.pos end)
    check(slow, "never tired")
end)

test("tired: he comes out of the wall by himself", function()
    local g = game({ boxes = { GROUND, BLOCK } }, { energy = true })
    g.hold("SHIFT")
    g.hold("W")
    g.run(25)
    g.release("W")
    g.release("SHIFT")
    g.run(1)
    check(g.pos[2] < 10 or g.pos[2] > 22, "stuck")
end)

-- Human again wherever he is ------------------------------------------------------------------------

test("human again in a wall, high up and over water: on the ground, never in anything", function()
    for name, k in pairs({ wall = { { GROUND, BLOCK }, 12 }, high = { { GROUND }, 0 } }) do
        local g = game({ boxes = k[1] })
        if name == "high" then
            g.hold("SPACE")
            g.run(4)
            g.release("SPACE")
            g.hold("W")
            g.run(3)
        else
            g.hold("SHIFT")
            g.hold("W")
            for _ = 1, 90 do
                g.run(1 / 30)
                if g.pos[2] > k[2] then break end
            end
            check(g.pos[2] > 10.2 and g.pos[2] < 21.8, "not in it")
        end
        g.hold("T")
        g.run(0.7)
        g.release("T")
        for _, key in ipairs(KEYS) do g.release(key) end
        g.release("W")
        check(near(g.pos[3], 1, 0.06), name .. ": at " .. g.pos[3])
        if name == "high" then check(g.pos[2] > 15, "far from where he was: " .. g.pos[2])
        else check(g.pos[2] > 8.5 and g.pos[2] < 9.8 or g.pos[2] > 22.2 and g.pos[2] < 24, name .. ": in the rock or far from it, " .. g.pos[2]) end
        clean(g, name)
    end
end)

test("human again over an abyss: back where one could stand last", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 10, 0 } } })
    g.hold("W")
    g.run(3)
    g.release("W")
    check(g.pos[2] > 15, "not over it")
    g.hold("T")
    g.run(0.7)
    g.release("T")
    check(g.pos[2] < 10 and g.pos[2] > 3 and near(g.pos[3], 1, 0.05), "at " .. g.pos[2] .. ", " .. g.pos[3])
    clean(g, "abyss")
end)

test("in the air he cannot become somebody else; on the ground he can, though the game takes him for flying", function()
    local g = game()
    g.air = true
    g.hold("SPACE")
    g.run(1.5)
    g.release("SPACE")
    g.press("T")
    g.press("LEFT")
    local said = false
    g.press("ENTER")
    g.run(0.3, function() said = said or g.texts["Not in the air"] end)
    g.run(3)
    check(said and not g.logged("human again"), "becomes another one in the air")
    g.press("T") -- closes the wheel
    g.hold("CTRL")
    g.run(2)
    g.release("CTRL")
    g.press("T")
    g.press("LEFT")
    g.press("ENTER")
    g.run(6)
    check(g.logged("human again (becomes"), "does not become another one on the ground")
    check(H.pieces(g, "sv_") == 0, "both at once")
end)

test("over water he cannot become somebody else, who would fall in", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 10, 0 }, { -500, 10, -30, 500, 900, -20 } }, water = { 10, -0.5 } })
    g.hold("W")
    g.run(3)
    g.release("W")
    g.run(1)
    g.press("T")
    g.press("LEFT")
    local said = false
    g.press("ENTER")
    g.run(0.3, function() said = said or g.texts["Not in the air"] end)
    check(said, "becomes another one over water")
end)

test("he can be chosen in the water, and rises out of it", function()
    local g = start({ models = true, bones = "fine", fps = 30, boxes = { { -500, -500, -30, 500, 900, -20 } }, water = { -500, 0.4 }, stored = { settings = { morph = "Off" } } })
    g.swims = true
    g.pos = { 0, 0, 0.3 }
    into_sisvel(g)
    g.run(8)
    check(g.visible[ME] == false and near(feet(g), 0.4, 0.05), "at " .. feet(g))
end)

test("human and SISVEL again: nothing of before is left", function()
    local g = game({ others = { bob = person(0, 6) } })
    g.press("G")
    g.run(1)
    g.press("G")
    g.run(0.5)
    g.press("LMB")
    g.run(0.3)
    g.press("E")
    g.run(1)
    g.press("E")
    g.run(1)
    g.hold("T")
    g.run(0.7)
    g.release("T")
    g.run(1)
    check(g.visible[ME] ~= false, "not human")
    into_sisvel(g)
    for _ = 1, 40 do
        g.run(0.1)
        if g.visible[ME] == false then break end
    end
    g.run(1.8)
    check(H.pieces(g, "sv_", true) == 35 and g.ignored ~= true, "still out of sight: " .. H.pieces(g, "sv_", true))
    local before = g.heard("sisvel/scream")
    g.press("LMB")
    g.run(0.3)
    check(g.heard("sisvel/scream") == before + 1, "no scream")
    g.run(1)
    g.others.bob = nil
    g.others.eve = person(g.pos[1], g.pos[2] + 5)
    g.run(0.5)
    g.press("G")
    g.run(0.8)
    check(g.others.eve.calm == true, "he has to wait for the power of before")
end)

-- Out of sight --------------------------------------------------------------------------------------

test("E: he fades, only a trace is left, and nobody sees him; E again: he is back", function()
    local g = game()
    g.press("E")
    g.run(0.15)
    local _, hood = place(g, "sv_hood")
    check(hood and hood.alpha and hood.alpha > 40 and hood.alpha < 220, "does not fade: " .. tostring(hood and hood.alpha))
    check(g.ignored == true and g.free_of_police == true, "they still see him")
    g.run(0.6)
    check(H.pieces(g, "sv_", true) == 4 and seen(g, "sv_lip") == 1 and seen(g, "sv_hem") == 3, "seen: " .. H.pieces(g, "sv_", true))
    local _, lip = place(g, "sv_lip")
    check(lip.alpha and lip.alpha > 80 and lip.alpha < 180, "the trace is not pale: " .. tostring(lip.alpha))
    check(g.heard("sisvel/hide") == 1, "no sound")
    check(g.visible[ME] == false, "the human is seen")
    check(g.logged("fading: asked for"), "nothing in the log about fading")
    local ignores = g.ignores
    g.run(3)
    check(g.ignores >= ignores + 2, "told only once")
    g.press("E")
    g.run(0.6)
    check(H.pieces(g, "sv_", true) == 35, "not back: " .. H.pieces(g, "sv_", true))
    check(g.ignored == false and g.free_of_police == false, "nobody sees him any more")
    for _, o in pairs(g.objects) do check(o.alpha == nil, o.model .. " stays faint") end
    check(g.heard("sisvel/show") == 1, "no sound")
    fine(g)
end)

test("E in the middle of it: he comes back from where he is", function()
    local g = game({ fps = 60 })
    g.press("E")
    g.run(0.10)
    local least = 255
    g.press("E")
    g.run(0.5, function()
        local _, hood = place(g, "sv_hood")
        least = math.min(least, hood and hood.alpha or hood and 255 or 0)
    end)
    check(least > 100, "he is gone in between: " .. least)
end)

test("where the game fades nothing he goes piece by piece", function()
    local g = game({ solid_things = true, fps = 60 })
    g.press("E")
    local counts = {}
    g.run(0.4, function() counts[H.pieces(g, "sv_", true)] = true end)
    check(vim.tbl_count(counts) >= 6, "at once")
    check(H.pieces(g, "sv_", true) == 4, "seen: " .. H.pieces(g, "sv_", true))
    check(g.logged("fading: asked for") and g.logged("the game says 255"), "not in the log")
end)

test("out of sight until he is tired, and only then", function()
    local g = game(nil, { energy = true })
    g.press("E")
    g.run(10)
    check(g.ignored == true, "seen too early")
    g.run(16)
    check(g.ignored == false and seen(g, "sv_hood") == 1, "never tired")
    local g2 = game()
    g2.press("E")
    g2.run(40)
    check(g2.ignored == true, "tired although nobody is")
end)

-- The scream ----------------------------------------------------------------------------------------

test("the scream: everybody runs, those before him fall, far ones and cars do not care", function()
    local g = game({ moves = true, others = { near = person(0, 3), side = person(9, 2), behind = person(0, -3), far = person(0, 40), car = car(4, 4) } })
    g.press("LMB")
    g.run(0.3)
    check(seen(g, "sv_gape") == 3 and seen(g, "sv_slit") == 0 and seen(g, "sv_claw") == 2 and seen(g, "sv_hand") == 0, "his face does not tear open")
    check(seen(g, "sv_wave") >= 8, "no waves: " .. seen(g, "sv_wave"))
    check(g.others.near.limp and not g.others.side.limp and not g.others.behind.limp, "who falls")
    for _, name in ipairs({ "near", "side", "behind" }) do check(g.others[name].task and g.others[name].task.kind == "flee" and g.others[name].hp == 200, name .. " does not run") end
    check(g.others.far.task == nil and Gait.len(g.others.car.vel) == 0, "too far")
    check((g.others.near.yells or 0) == 1, "nobody cries")
    check(#g.shocks == 1 and #g.shaken >= 1 and g.heard("sisvel/scream") == 1, "nothing else happens")
    g.run(1.5)
    check(seen(g, "sv_wave") == 0 and seen(g, "sv_gape") == 0 and seen(g, "sv_slit") == 3 and seen(g, "sv_claw") == 0, "it does not end")
    g.others.near.limp = false
    g.run(3)
    check(flat(g.others.near.pos, { 0, 0 }) > 8 and flat(g.others.side.pos, { 0, 0 }) > 14, "they do not get far")
    fine(g)
end)

test("the third wave is whole", function()
    local g = game()
    g.press("LMB")
    local rings = {}
    g.run(1.2, function()
        for _, m in ipairs({ "sv_wave_a", "sv_wave_b", "sv_wave_c" }) do check(seen(g, m) % 8 == 0, "a broken ring of " .. m .. ": " .. seen(g, m)) end
        rings[seen(g, "sv_wave")] = true
    end)
    check(rings[24], "never three at once")
end)

test("the waves end where the scream does, and his veils fly open", function()
    local g = game()
    local function widest()
        local most = 0
        for h, o in pairs(g.objects) do
            -- How far a veil is turned out of the upright.
            if g.visible[h] and o.model == "sv_veil_b" then most = math.max(most, math.acos(math.max(-1, math.min(1, math.cos(o.rot[1]) * math.cos(o.rot[2]))))) end
        end
        return most
    end
    local rest = widest()
    g.press("LMB")
    local far, open = 0, 0
    g.run(1.2, function()
        open = math.max(open, widest())
        for h, o in pairs(g.objects) do if g.visible[h] and o.model:find("^sv_wave") then far = math.max(far, flat(o.pos, g.pos)) end end
    end)
    check(far > 7 and far < 9.8, "as far as " .. far)
    check(open - rest > 0.3, "his veils do not move: " .. rest .. " " .. open)
end)

test("he has to wait before he screams again", function()
    local g = game()
    g.hold("LMB")
    g.run(0.1)
    g.release("LMB")
    g.run(1.2)
    g.press("LMB")
    g.run(0.5)
    check(g.heard("sisvel/scream") == 1, "at once")
    g.run(1)
    g.press("LMB")
    g.run(0.5)
    check(g.heard("sisvel/scream") == 2, "never again")
end)

test("a scream gives him away", function()
    local g = game()
    g.press("E")
    g.run(1)
    g.press("LMB")
    g.run(0.8)
    check(g.ignored == false and seen(g, "sv_hood") == 1, "still out of sight")
end)

-- Somebody else -------------------------------------------------------------------------------------

local function ridden(opts, values)
    opts = opts or {}
    opts.others = opts.others or { bob = person(0.5, 8) }
    local g = game(opts, values)
    g.press("G")
    g.run(0.8)
    return g, g.others.bob
end

test("G: he flies into somebody, who then goes where the player wants", function()
    local g, bob = ridden()
    check(bob.calm == true and bob.task.kind == "stand", "nobody is taken over")
    check(flat(g.pos, bob.pos) < 0.1 and g.visible[ME] == false, "he is not in them")
    check(H.pieces(g, "sv_", true) >= 3 and seen(g, "sv_slit") == 3 and seen(g, "sv_hood") == 0 and seen(g, "sv_veil") == 0, "seen: " .. H.pieces(g, "sv_", true))
    local slit = place(g, "sv_slit_b")
    check(slit[3] > bob.pos[3] + 0.3 and slit[3] < bob.pos[3] + 0.6 and flat(slit, bob.pos) < 0.3, "the slits are not at their head")
    check(g.ignored == true, "they look for him")
    check(g.heard("sisvel/seize") == 1 and bob.yells == 1, "no sound")
    local from = { bob.pos[1], bob.pos[2] }
    g.hold("W")
    g.run(3)
    check(bob.pos[2] - from[2] > 3.5 and math.abs(bob.pos[1] - from[1]) < 0.4, "does not walk: " .. bob.pos[2] - from[2])
    check(bob.orders <= 6, "told too often: " .. bob.orders)
    check(flat(g.pos, bob.pos) < 0.3, "he is left behind")
    local walked = bob.pos[2]
    g.hold("SHIFT")
    g.run(3)
    check(bob.pos[2] - walked > 8, "does not run")
    g.release("SHIFT")
    g.release("W")
    g.hold("A")
    g.run(1.5)
    check(bob.pos[1] < from[1] - 1, "does not turn")
    g.release("A")
    g.run(0.3)
    check(bob.task.kind == "stand", "does not stop")
    check(g.logged("went") and not g.logged("driven"), "nothing in the log")
    fine(g)
end)

test("he stays in them as long as he likes; then he is out behind them, and they fall down and run", function()
    local g, bob = ridden()
    g.run(90)
    check(bob.calm == true and seen(g, "sv_hood") == 0, "out of them by himself")
    g.press("G")
    g.run(0.5)
    check(bob.calm == false and bob.limp == true, "still in them")
    check(seen(g, "sv_hood") == 1 and g.ignored == false, "he is not back")
    check(flat(g.pos, bob.pos) > 0.6 and flat(g.pos, bob.pos) < 1.3 and near(feet(g), 0, 0.1), "comes out at the wrong place")
    check(g.heard("sisvel/leave") == 1 and g.logged("out of them after 9"), "no word")
    bob.limp = false
    g.run(4)
    check(bob.task.kind == "flee", "does not run")
    fine(g)
end)

test("G once more: out of them at once", function()
    local g, bob = ridden()
    g.press("G")
    g.run(0.5)
    check(bob.calm == false and seen(g, "sv_hood") == 1, "still in them")
    -- And in again as often as he likes, with no strength left, too.
    for i = 1, 6 do
        bob.limp = false
        g.run(0.5)
        g.press("G")
        g.run(0.8)
        check(bob.calm == true and seen(g, "sv_hood") == 0, "not in them again, time " .. i)
        g.press("G")
        g.run(0.3)
        check(bob.calm == false and seen(g, "sv_hood") == 1, "not out again, time " .. i)
    end
    fine(g)
end)

test("tired he can go into somebody all the same, and human and back again he is rested", function()
    local g = game({ others = { bob = person(0.5, 8) } }, { energy = true })
    local function tire()
        g.press("E")
        for _ = 1, 160 do
            g.run(0.25)
            if g.ignored == false then return end
        end
        error("never tired")
    end
    g.run(0.1)
    tire()
    g.press("LMB")
    g.run(0.3)
    check(g.heard("sisvel/scream") == 0, "he screams with nothing left")
    g.press("G")
    g.run(0.8)
    check(g.others.bob.calm == true, "he is too tired for somebody else")
    g.press("G")
    g.run(8)
    tire()
    g.press("T", 0.7)
    g.run(2)
    into_sisvel(g)
    g.run(1.5)
    g.press("LMB")
    g.run(0.3)
    check(g.heard("sisvel/scream") == 1, "he comes back tired")
    fine(g)
end)

test("left mouse: they go for somebody else, and the keys call them off", function()
    local g, bob = ridden({ others = { bob = person(0.5, 8), eve = person(1, 14), car = car(0.5, 11) } })
    g.press("LMB")
    g.run(0.2)
    check(bob.task.kind == "fight" and bob.task.foe == "eve", "does not strike")
    check(g.heard("sisvel/scream") == 0, "screams instead")
    g.run(1)
    g.hold("S")
    g.run(0.3)
    check(bob.task.kind == "go", "does not listen")
    g.release("S")
    g.run(0.2)
    g.others.eve = nil
    g.run(0.6)
    local said = false
    g.press("LMB")
    g.run(0.2, function() said = said or g.texts["Nobody to strike"] end)
    check(said and bob.task.kind ~= "fight", "strikes nobody")
    fine(g)
end)

test("a strike on the way: they do it first, and do not go for themselves", function()
    local g, bob = ridden({ others = { bob = person(0.5, 8), eve = person(1, 16) } })
    g.hold("W")
    g.run(0.5)
    g.press("LMB")
    g.run(0.3)
    check(bob.task.kind == "fight", "walks on")
    g.run(1)
    check(bob.task.kind == "go", "never walks again")
    g.release("W")
    g.others.eve = nil
    g.run(1)
    g.hold("S")
    for _ = 1, 8 do
        g.run(0.35)
        g.press("LMB")
    end
    fine(g)
end)

-- He is in bob, who goes for eve; `more`: who else is there.
local function assault(more, opts)
    local others = { bob = person(0.5, 8), eve = person(1, 13) }
    for e, o in pairs(more or {}) do others[e] = o end
    opts = opts or {}
    opts.others = others
    local g, bob = ridden(opts)
    check(bob.calm == true and g.ignored == true, "he is not hidden in them")
    g.press("LMB")
    return g, bob, others.eve
end
-- Runs until `what` is so; returns after how many seconds, or nil.
local function wait(g, most, what)
    for i = 1, math.floor(most * 30) do
        g.run(1 / 30)
        if what() then return i / 30 end
    end
end

test("somebody is struck: who sees it calls the police, and there is a star when the call gets through", function()
    local g = assault({ wit = person(-3, 30), near = person(3, 14), far = person(0, 75) })
    local wit, said = g.others.wit, false
    g.shocks = {}
    check(wait(g, 6, function() said = said or g.texts["Somebody is calling the police"] return wit.borrowed end), "nobody calls")
    check(g.ignored == false and g.free_of_police == false, "everybody still looks away")
    check(#g.shocks >= 1, "nobody is startled")
    check(wit.calm == true and wit.task.kind == "stand" and wit.borrowed:find("pullout"), "they do not stand and call")
    check(not g.others.near.borrowed and not g.others.far.borrowed, "the wrong one calls")
    g.run(3, function() said = said or g.texts["Somebody is calling the police"] end)
    check(said, "the player is not told")
    check(wit.borrowed:find("base") and g.stars == nil, "the call is over at once")
    local after = wait(g, 6, function() return g.stars end)
    check(after and after > 2.5 and after < 5, "the call takes " .. tostring(after))
    check(g.stars == 1 and g.logged("the call got through"), "stars: " .. tostring(g.stars))
    g.run(0.2)
    check(wit.borrowed == nil and wit.calm == false and wit.task.kind == "flee", "they never stop calling")
    check(g.spotted == nil, "the police know where he is, from nobody")
    g.run(12)
    check(g.stars == 1, "one blow is reported twice")
    -- The next one who is struck is one more.
    g.others.eve = nil
    g.others.ann = person(g.others.bob.pos[1] + 1, g.others.bob.pos[2] + 3)
    g.others.wit = person(0, g.others.bob.pos[2] + 20)
    g.run(0.5)
    g.press("LMB")
    check(wait(g, 16, function() return g.stars == 2 end), "the second one does not count")
    check(g.ignored == false, "they look away again")
    fine(g)
end)

test("he only walks about in somebody: nobody looks, nobody calls", function()
    local g = ridden({ others = { bob = person(0.5, 8), eve = person(1, 13), wit = person(-3, 20) } })
    g.hold("W")
    g.run(5)
    g.release("W")
    check(g.ignored == true and g.stars == nil and not g.others.wit.borrowed and not g.others.eve.borrowed, "somebody calls for nothing")
end)

test("the one who calls is stopped: the call does not get through, and the next one tries", function()
    local g = assault({ wit = person(-3, 25), two = person(2, 38) })
    local wit, two = g.others.wit, g.others.two
    check(wait(g, 6, function() return wit.borrowed end), "nobody calls")
    g.run(2)
    wit.limp = true
    g.run(0.5)
    check(wit.borrowed == nil and wit.calm == false and g.logged("was stopped"), "they go on calling")
    check(wait(g, 3, function() return two.borrowed end), "nobody else calls")
    check(g.stars == nil, "it got through all the same")
    wit.limp = false
    two.hp = 0
    -- Now there is only eve herself.
    check(wait(g, 4, function() return g.others.eve.borrowed end), "she does not call herself")
    check(not wit.borrowed, "the same one tries again")
    g.others.eve = nil
    g.others.brute = person(-3, 30, { fights = "bob" }) -- fights back, and does not call
    check(wait(g, 4, function() return g.logged("nobody is there who could call") end), "somebody else calls")
    g.run(8)
    check(g.stars == nil, "a call out of nowhere")
    fine(g)
end)

test("police who see it need no call", function()
    local g = assault({ wit = person(-3, 25), cop = person(-6, 30, { law = true }) })
    local after = wait(g, 8, function() return g.stars end)
    check(after and after < 5 and g.stars == 1 and g.spotted == 1, "they do nothing: " .. tostring(after))
    check(not g.others.wit.borrowed and not g.others.cop.borrowed, "somebody calls all the same")
    -- And they end a call that is on its way.
    g = assault({ wit = person(-3, 25) })
    check(wait(g, 6, function() return g.others.wit.borrowed end), "nobody calls")
    g.others.cop = person(-6, 30, { law = true })
    check(wait(g, 1, function() return g.stars == 1 end), "they do not see it")
    check(not g.others.wit.borrowed and not g.others.wit.calm, "the call goes on")
    fine(g)
end)

test("he leaves them before the call gets through: nobody looks for him", function()
    local g, bob = assault({ wit = person(-3, 25) })
    check(wait(g, 6, function() return g.others.wit.borrowed end), "nobody calls")
    g.press("G")
    g.run(0.5)
    check(bob.calm == false and not g.others.wit.borrowed and not g.others.wit.calm, "they go on calling")
    g.run(10)
    check(g.stars == nil and g.ignored == false, "stars for a ghost")
    -- In the next one he is hidden again.
    bob.limp = false
    g.others = { ann = person(g.pos[1], g.pos[2] + 5) }
    g.run(0.5)
    g.press("G")
    g.run(1)
    check(g.others.ann.calm == true and g.ignored == true, "he is not hidden in the next one")
    fine(g)
end)

test("human again while somebody calls: they are let go", function()
    local g = assault({ wit = person(-3, 25) })
    check(wait(g, 6, function() return g.others.wit.borrowed end), "nobody calls")
    g.press("T", 0.7)
    clean(g, "human in a call")
    check(not g.others.wit.borrowed and g.stars == nil, "they go on calling")
end)

test("a death is worth two stars, and there are never fewer than before, nor more than three", function()
    local g, bob, eve = assault({ wit = person(-3, 30) })
    check(wait(g, 6, function() return g.others.wit.borrowed end), "nobody calls")
    eve.hp = 0
    check(wait(g, 9, function() return g.stars end) and g.stars == 2, "stars: " .. tostring(g.stars))
    for _, had in ipairs({ 3, 4 }) do
        g, bob, eve = assault({ wit = person(-3, 30) })
        g.stars = had
        check(wait(g, 16, function() return g.logged("the call got through") end), "no call")
        check(g.stars == had, had .. " stars became " .. g.stars)
    end
end)

test("the game says who was struck: it counts at once, and only what this one did", function()
    local g, bob, eve = assault({ wit = person(-3, 30) }, { others = nil })
    eve.pos = { 1, 19, 1 }
    g.run(0.1)
    eve.struck = "wit"
    g.run(0.3)
    check(g.ignored == true, "it counts what somebody else did")
    eve.struck = "bob"
    g.run(0.2)
    check(g.ignored == false, "it does not count")
    -- The one who was struck is nearer, but somebody else calls.
    g.run(0.8)
    eve.pos = { bob.pos[1], bob.pos[2] - 9, 1 }
    check(wait(g, 4, function() return g.others.wit.borrowed or eve.borrowed end) and not eve.borrowed, "the one who was struck calls")
    -- Whoever is too far away sees nothing.
    g, bob, eve = assault({ far = person(0, 75) })
    eve.struck, eve.hp = "bob", 0
    check(wait(g, 5, function() return g.logged("nobody is there who could call") end) and not g.others.far.borrowed, "somebody far away calls")
    -- What was before he came does not.
    g = ridden({ others = { bob = person(0.5, 8), eve = person(1, 18, { struck = "bob" }), wit = person(-3, 30) } })
    g.press("LMB")
    g.run(0.4)
    check(g.ignored == true, "an old blow counts")
    fine(g)
end)

test("somebody with their back to a wall: he comes out on their side of it", function()
    local g, bob = ridden({ boxes = { GROUND, { -30, 7.0, 0, 30, 7.4, 6 } }, others = { bob = person(0.2, 7.8) } })
    check(bob.calm == true, "not in them")
    g.press("G")
    g.run(0.1)
    check(g.pos[2] > 7.4, "in the wall: " .. g.pos[2])
end)

test("the player is put into a car while he is in somebody: they have themselves back", function()
    local g, bob = ridden()
    g.boarding = true
    g.run(0.3)
    check(bob.calm == false and g.free() and g.visible[ME] ~= false and g.ignored == false, "not free")
end)

test("nobody near: he is told so, and nothing is used up", function()
    local g = game({ others = { far = person(0, 60), behind = person(0, -5), car = car(0, 6) } })
    local said = false
    g.press("G")
    g.run(0.3, function() said = said or g.texts["Nobody here to go into"] end)
    check(said, "no word")
    g.others.bob = person(0, 6)
    g.run(0.1)
    g.press("G")
    g.run(1)
    check(g.others.bob.calm == true, "he has to wait although nothing happened")
end)

test("they die, vanish or get into a car: he is out, whole and free", function()
    for name, what in pairs({ dead = function(g, o) o.hp = 0 end, gone = function(g) g.others.bob = nil end, car = function(g, o) o.riding = true end }) do
        local g, bob = ridden()
        g.hold("W")
        g.run(1)
        what(g, bob)
        g.run(1)
        g.release("W")
        check(seen(g, "sv_hood") == 1, name .. ": he is not back")
        check(g.ignored == false, name .. ": nobody sees him")
        fine(g, name)
    end
end)

test("they vanish while he flies there: he goes on floating", function()
    local g = game({ others = { bob = person(0, 12) } })
    g.press("G")
    g.run(0.1)
    g.others.bob = nil
    g.run(1)
    check(seen(g, "sv_hood") == 1 and g.ignored ~= true and near(feet(g), 0, 0.3), "lost")
    local at = g.pos[2]
    g.hold("W")
    g.run(1)
    check(g.pos[2] > at + 4, "he cannot move any more")
    fine(g)
end)

test("where the game sends nobody to a place they are driven on, and the log says so", function()
    local g, bob = ridden({ stubborn = true })
    g.hold("W")
    g.run(5)
    check(bob.pos[2] > 11, "does not move: " .. bob.pos[2])
    check(bob.task.kind == "flee" and g.logged("driven"), "not driven")
    fine(g)
end)

test("human again while he is in somebody", function()
    local g, bob = ridden()
    g.hold("T")
    g.run(0.7)
    g.release("T")
    check(flat(g.pos, bob.pos) > 0.5 and near(g.pos[3], 1, 0.06), "in the same place")
    clean(g, "ride")
    check(not bob.limp, "they fall")
end)

test("the list of what he can do changes while he is in somebody", function()
    local g = ridden()
    check(g.texts["Out of them"] and g.texts.Strike and not g.texts.Scream, "the wrong list")
    g.press("G")
    g.run(0.3)
    check(g.texts.Scream and g.texts["Through walls"] and g.texts.Unseen and g.texts["Take over"] and not g.texts.Strike, "not back")
end)

-- The end of it all ---------------------------------------------------------------------------------

test("whatever he does, he can be stopped: dead, restore_all, another ped, unloaded", function()
    local ways = {
        dead = function(g) g.hp = 0 end,
        restore = function(g) g.events["vise.mods.restore_all"]() end,
        held = function(g) g.hold("T") end,
    }
    local doing = {
        scream = function(g) g.press("LMB") g.run(0.2) end,
        unseen = function(g) g.press("E") g.run(0.6) end,
        flight = function(g) g.press("G") g.run(0.15) end,
        ride = function(g) g.press("G") g.run(1) end,
        wall = function(g) g.hold("SHIFT") g.hold("W") g.run(1.1) end,
    }
    for what, begin in pairs(doing) do
        for how, stop in pairs(ways) do
            local g = game({ boxes = { GROUND, BLOCK }, others = { bob = person(0.5, 6) } })
            begin(g)
            stop(g)
            g.run(0.8)
            for _, key in ipairs(KEYS) do g.release(key) end
            g.release("W")
            g.release("T")
            clean(g, what .. ", " .. how)
        end
        local g = game({ boxes = { GROUND, BLOCK }, others = { bob = person(0.5, 6) } })
        begin(g)
        g.unload()
        check(H.pieces(g, "sv_") == 0 and g.free() and g.visible[ME] ~= false and g.ignored ~= true and g.cams == 0, what .. ", unloaded")
        check(g.others.bob.calm ~= true, what .. ", unloaded: they are not free")
        check(near(g.pos[3], 1, 0.1) and (g.pos[2] < 10 or g.pos[2] > 22), what .. ", unloaded: at " .. g.pos[2])
    end
end)

test("the player gets into a car: the human is seen, and he comes back afterwards", function()
    local g = game()
    g.press("E")
    g.run(1)
    g.boarding = true
    g.run(0.2)
    check(g.visible[ME] ~= false and g.free() and g.ignored == false, "not free on the way in")
    g.boarding, g.riding = nil, true
    g.run(1)
    check(H.pieces(g, "sv_", true) == 0 and g.visible[ME] ~= false, "seen in the car")
    g.riding = nil
    g.run(1.5)
    check(seen(g, "sv_hood") == 1 and g.visible[ME] == false, "not back")
    fine(g)
end)

test("the game puts the player somewhere else: he goes on there", function()
    local g = game()
    g.pos = { 100, 50, 1 }
    local off = 0
    g.run(0.5, function()
        local hood, hand = place(g, "sv_hood"), place(g, "sv_hand_l")
        if hood then off = math.max(off, Gait.len(Gait.sub(hood, hand))) end
    end)
    check(off < 2, "his hands fly about: " .. off)
    check(flat(g.pos, { 100, 50 }) < 0.2 and flat(place(g, "sv_hood"), g.pos) < 0.4, "pulled back")
    fine(g)
end)

test("without his rings he can do all the same", function()
    local g = game({ lacks_object = "sv_wave", others = { bob = person(0, 6) } })
    g.press("LMB")
    g.run(0.5)
    check(g.others.bob.task.kind == "flee", "no scream")
    check(g.logged("sisvel%.") == nil, "a mistake")
end)

test("bullets go through him", function()
    local g = game({ others = { bob = person(0, 6) } })
    check(g.shot("bob", 30) == false and g.hp == 200, "hit")
end)

-- Coming --------------------------------------------------------------------------------------------

test("he rises out of the ground, and his slits light up one after the other", function()
    local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND }, stored = { settings = { morph = "Long" } } })
    into_sisvel(g)
    local lit, first, highest, lowest, mists = {}, nil, -9, 9, 0
    local human_after = 0
    for _ = 1, 400 do
        g.run(1 / 30)
        local slits = seen(g, "sv_slit")
        if g.logged("becomes SISVEL") then
            first = first or g.time
            lit[slits] = lit[slits] or g.time - first
            local hood = place(g, "sv_hood")
            if hood then highest, lowest = math.max(highest, hood[3]), math.min(lowest, hood[3]) end
            mists = math.max(mists, seen(g, "sv_mist"))
            if g.visible[ME] ~= false and g.time - first > 0.1 then human_after = human_after + 1 end
            if g.time - first > 3 then break end
        end
    end
    check(first, "does not come")
    check(human_after == 0, "the human is seen")
    check(lit[1] and lit[2] and lit[3] and lit[1] < lit[2] and lit[2] < lit[3], "the slits: " .. vim.inspect(lit))
    check(near(highest, 1.8, 0.15) and lowest < 0, "the hood is at " .. lowest .. " to " .. highest)
    check(mists >= 9, "little mist: " .. mists)
    check(g.heard("sisvel/one") == 1 and g.heard("sisvel/two") == 1 and g.heard("sisvel/three") == 1 and g.heard("sisvel/enter") == 1, "no sound")
    check(g.logged("SISVEL's mist ready"), "no mist")
    fine(g)
end)

test("mist rises round him and is gone again", function()
    local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND }, late = "sv_mist", stored = { settings = { morph = "Short" } } })
    into_sisvel(g)
    local most = 0
    g.run(14, function() most = math.max(most, seen(g, "sv_mist")) end)
    check(most >= 5, "no mist: " .. most)
    check(seen(g, "sv_mist") == 0 and seen(g, "sv_slit") == 3 and seen(g, "sv_plate") == 0, "it stays")
    fine(g)
end)

test("unloaded while he is still on the way: nothing of him comes later", function()
    for i = 1, 14 do
        local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND } })
        into_sisvel(g)
        g.run(i * 0.15)
        g.arrive(99) -- here, but the mod has not seen it yet
        g.unload()
        check(H.pieces(g, "sv_") == 0, H.pieces(g, "sv_") .. " pieces are left after " .. i * 0.15 .. " s")
    end
    -- The same while the wheel only stands on him.
    for i = 1, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 6, boxes = { GROUND } })
        g.press("T")
        for _ = 1, 10 do
            if g.texts.SISVEL then break end
            g.press("RIGHT")
        end
        g.run(0.3 + i * 0.1)
        g.arrive(99)
        g.unload()
        check(H.pieces(g, "sv_") == 0, H.pieces(g, "sv_") .. " pieces are left in the wheel, " .. i)
    end
end)

-- lib/drift.luau by itself --------------------------------------------------------------------------

test("the other side of a wall has to be a place for him", function()
    local Drift = require("@/drift")
    local FIRST = { -20, 10, 0, 20, 10.3, 20 }
    local function out(...)
        local at = Drift.find({ ray = H.world({ GROUND, FIRST, ... }), water = function() return nil end }, { 0, 10, 1.3 }, { 0, 1, 0 })
        return at and at[2]
    end
    check(near(out(), 10.85, 0.02), "a thin wall: " .. tostring(out()))
    check(out({ -20, 10.3, 0, -0.3, 14, 8 }, { 0.3, 10.3, 0, 20, 14, 8 }) > 14, "in a slot")
    check(out({ -20, 10.3, 1.6, 20, 14, 8 }) > 14, "under something low")
    check(out({ -20, 10.3, 0, 20, 14, 1.2 }) > 14, "in a bench")
    -- A house that is only a shell: right through it, but into it when it is too long.
    local function hall(long) return { -20, 10 + long, 0, 20, 10.3 + long, 20 }, { -20, 10, 19.7, 20, 10.3 + long, 20 } end
    check(out(hall(12)) > 22.3, "in a house that is empty")
    check(out(hall(70)) > 10.3 and out(hall(70)) < 60, "not into a long one")
end)

test("wherever he goes through, there is always room for him", function()
    local Drift = require("@/drift")
    math.randomseed(5)
    for round = 1, 40 do
        local boxes = { GROUND }
        for _ = 1, 14 do
            local x, y = math.random(-25, 25), math.random(4, 50)
            table.insert(boxes, { x, y, 0, x + math.random() * 9 + 0.1, y + math.random() * 9 + 0.1, math.random() * 7 + 1.5 })
        end
        local ray = H.world(boxes)
        local s = Drift.new({ 0, 0, 0 }, { 0, 0, 0 }, 0)
        local world = { ray = ray, water = function() return nil end }
        local function inside(p, margin)
            for _, b in ipairs(boxes) do
                if p[1] > b[1] - margin and p[1] < b[4] + margin and p[2] > b[2] - margin and p[2] < b[5] + margin and p[3] > b[3] + 0.01 and p[3] < b[6] - 0.01 then return true end
            end
            return false
        end
        local turn = 0
        for i = 1, 400 do
            if i % 40 == 0 then turn = (math.random() - 0.5) * 2 end
            local through = math.random() < 0.97
            Drift.step(s, world, { dir = { math.sin(turn), math.cos(turn), 0 }, up = 0, through = through }, 1 / 30)
            if s.pass == nil then
                check(not inside(Gait.add(s.feet, { 0, 0, 1 }, 1.3), -0.02), "in a wall, round " .. round .. ", step " .. i)
            end
            check(s.feet[3] > -0.4, "under the ground")
        end
        local at = Drift.land(s, world)
        check(not inside(Gait.add(at, { 0, 0, 1 }, 0.9), 0) and at[3] >= -0.01, "no place for the human, round " .. round)
    end
end)

H.finish()
