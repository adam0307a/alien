-- IZBAR's powers in the made-up game: running on all fours, leaps, walls, claws, the pounce, scents and the roar.
-- Run from the project folder: nvim -l tests/hunt.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local POWERS = { "iz_slash", "iz_arc", "iz_chip" } -- what only the powers put into the world
local BODY = { iz_eyes = 1, iz_tips = 1, iz_feelers = 1, iz_ear = 2, iz_jaw = 1, iz_head = 2, iz_neck = 1, iz_chest = 1, iz_loin = 1, iz_hips = 1, iz_arm = 2, iz_fore = 2, iz_paw = 2,
    iz_thigh = 2, iz_shank = 2, iz_hock = 2, iz_toes = 2, iz_tail_a = 1, iz_tail_b = 1, iz_fork = 1, iz_ridge = 6 }
local GROUND = { -500, -500, -10, 500, 900, 0 }
local HOUSE = { -10, 20, 0, 10, 40, 9 }
local KEYS = { "SHIFT", "SPACE", "LMB", "RMB", "E", "G" }

local function into_izbar(g)
    g.press("T")
    for _ = 1, 10 do
        if g.texts.IZBAR then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as IZBAR, looking north. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    if opts.moves == nil then opts.moves = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into_izbar(g)
    local fps = opts.fps
    opts.fps = 12 -- quicker until he is there
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no IZBAR")
    for _ = 1, 40 do -- his things come after him, and he shakes himself first
        if g.logged("IZBAR's things ready") and g.logged("IZBAR's crumbs ready") and g.time > 4 then break end
        g.run(0.25)
    end
    opts.fps = fps
    g.run(0.1)
    check(opts.lacks_object or g.logged("IZBAR's things ready"), "his things do not come")
    g.shaken, g.puffs, g.shocks, g.sounds, g.playing = {}, {}, {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function seen(g, model) return H.pieces(g, model, true) end
local function lights(g)
    local n = 0
    for _, k in ipairs(POWERS) do n = n + seen(g, k) end
    return n
end
local function place(g, model)
    for h, o in pairs(g.objects) do if g.visible[h] and o.model:sub(1, #model) == model then return o.pos end end
end
local function fine(g, why)
    local line = g.logged(" failed: ") or g.logged("izbar.") or g.logged("izbar_powers") or g.logged("beast.") or g.logged("prowl.") or g.logged("scent.")
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function untouched(o) return o.hp == 200 and not o.limp and Gait.len(o.vel) == 0 end
local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
-- How fast he goes at most in so many seconds, and how high his soles come.
local function speeds(g, seconds, fps)
    local last, most, high = { unpack(g.pos) }, 0, -99
    g.run(seconds, function()
        most, high = math.max(most, flat(g.pos, last) * (fps or 30)), math.max(high, g.pos[3] - 1)
        last = { unpack(g.pos) }
    end)
    return most, high
end
local function lines(g)
    local out = {}
    for _, d in ipairs(g.drawn) do if d[1] == "line" and d[10] and d[2] - d[2] == 0 then table.insert(out, d) end end
    return out
end

local function quiet(g, why)
    fine(g, why)
    check(lights(g) == 0, why .. ": " .. lights(g) .. " lights are left")
    check(not g.frozen and g.solid, why .. ": he is held")
    local asked = g.calls["PED::GET_PED_NEARBY_VEHICLES"]
    g.run(1)
    check(g.calls["PED::GET_PED_NEARBY_VEHICLES"] == asked, why .. ": he still looks which cars are there")
end

-- His body --------------------------------------------------------------------------------------

test("he is whole: every piece once, the human out of sight, the feet on the ground", function()
    local g = game()
    local n = 0
    for model, want in pairs(BODY) do
        n = n + want
        check(H.pieces(g, model) >= want and (model == "iz_eyes" or seen(g, model) == want), model .. ": " .. seen(g, model) .. " and not " .. want)
    end
    check(n == 35, n .. " pieces")
    check(flat(place(g, "iz_chest"), g.pos) < 0.9 and place(g, "iz_chest")[2] > place(g, "iz_hips")[2] + 0.5, "he does not stand where the player is, or looks elsewhere")
    local slabs = {}
    for h, o in pairs(g.objects) do
        if g.visible[h] and o.model:sub(1, 8) == "iz_ridge" then
            for _, p in ipairs(slabs) do check(Gait.len(Gait.sub(p, o.pos)) > 0.08, "two slabs are in one place") end
            table.insert(slabs, { unpack(o.pos) })
        end
    end
    for _, k in ipairs({ "iz_paw", "iz_toes" }) do check(place(g, k)[3] < 0.25, k .. " is not on the ground: " .. place(g, k)[3]) end
    quiet(g, "standing")
end)

test("walking the game carries him: his legs go, his paws are heard, no key is needed", function()
    local g = game()
    g.hold("W")
    local least, most = 9, -9
    g.run(2, function()
        local d = place(g, "iz_toes")[2] - g.pos[2]
        least, most = math.min(least, d), math.max(most, d)
        check(not g.frozen, "he is carried")
    end)
    check(most - least > 0.5, "his legs stand still: " .. most - least)
    check(g.heard("izbar/step") >= 8, "his paws are not heard: " .. g.heard("izbar/step"))
    local before = g.heard("izbar/step")
    g.release("W")
    g.run(1)
    before = g.heard("izbar/step")
    g.run(2)
    check(g.heard("izbar/step") == before, "he treads on the spot")
    quiet(g, "walked")
end)

test("he blinks", function()
    local g, shut, n = game({ fps = 20 }), 0, 0
    g.run(10, function() n = n + 1 if seen(g, "iz_eyes") == 0 then shut = shut + 1 end end)
    check(shut >= 2 and shut < n * 0.1, "his eyes are shut in " .. shut .. " of " .. n .. " pictures")
end)

test("he turns his head to where the camera looks", function()
    local g = game()
    local function nose() return place(g, "iz_feelers")[1] - place(g, "iz_neck")[1] end
    g.yaw = 0.9
    g.run(0.8)
    local left = nose()
    g.yaw = -0.9
    g.run(0.8)
    check(left < -0.15 and nose() > 0.15, "he looks ahead only: " .. left .. ", " .. nose())
end)

-- Running and leaping ---------------------------------------------------------------------------

test("Shift: 22 m/s on all fours, by WASD and the arrows; then he walks on and is free", function()
    for _, key in ipairs({ "W", "UP" }) do
        local g = game()
        g.hold(key) g.hold("SHIFT")
        g.run(1)
        near(speeds(g, 1), 22, 0.5, key .. ": his speed")
        check(g.frozen, "the game runs, not he")
        check(#g.puffs > 0, "no dust")
        g.release("SHIFT") g.release(key)
        g.run(1.5)
        check(g.free(), key .. ": he is not given back")
        quiet(g, "run")
    end
end)

test("he runs where the keys say, seen from the camera", function()
    for key, way in pairs({ A = { -1, 0 }, D = { 1, 0 }, S = { 0, -1 } }) do
        local g = game()
        g.hold(key) g.hold("SHIFT")
        g.run(1.5)
        check(g.pos[1] * way[1] + g.pos[2] * way[2] > 10, key .. ": he is at " .. g.pos[1] .. ", " .. g.pos[2])
        fine(g, key)
    end
end)

test("running costs energy, and tired he only walks", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 4000, 0 } } }, { energy = true })
    g.hold("W") g.hold("SHIFT")
    g.run(35)
    check(speeds(g, 0.4) < 12, "he runs for ever")
    g.hold("LMB")
    g.run(0.2)
    check(g.texts["Out of energy, wait a bit"], "nobody tells the player")
    g.run(3)
    check(not g.texts["Out of energy, wait a bit"], "that never ends while the key is down")
    fine(g, "tired")
end)

test("the picture comes from further back while he runs, and is given back", function()
    local g = game()
    g.run(1)
    check(g.filmed, "no camera of his own")
    near(flat(g.cam, g.pos), 5.1, 0.5, "how far it is while he stands")
    g.hold("W") g.hold("SHIFT")
    g.run(2)
    check(flat(g.cam, g.pos) > 5.4 and g.cam_fov > 55, "it does not go further back: " .. flat(g.cam, g.pos) .. ", " .. g.cam_fov)
    g.release("W") g.release("SHIFT")
    g.press("T", 0.7)
    g.run(2)
    check(not g.filmed, "the camera stays")
end)

test("Space: twelve metres far, two and a half high, and he lands and is free", function()
    for _, fps in ipairs({ 24, 60 }) do
        local g = game({ fps = fps })
        g.press("SPACE", 1 / fps)
        local _, high = speeds(g, 2.2, fps)
        near(g.pos[2], 12.3, 1.3, fps .. ": how far") near(high, 2.5, 0.4, fps .. ": how high")
        near(g.pos[3], 1, 0.05, "not on the ground")
        check(g.heard("izbar/leap") == 1 and g.heard("izbar/land") == 1, "not heard")
        quiet(g, "leapt")
    end
end)

test("the game does not jump, too", function()
    local g = game()
    g.press("SPACE")
    check(g.stopped[vise.joaat("INPUT_JUMP")] ~= nil, "it does")
end)

test("a leap out of a run keeps its speed", function()
    local g = game()
    g.hold("W") g.hold("SHIFT")
    g.run(1.5)
    local y = g.pos[2]
    g.press("SPACE")
    g.run(1)
    check(g.pos[2] - y > 21, "he slows down: " .. g.pos[2] - y)
end)

test("he falls off a roof onto his feet", function()
    local g = game({ gravity = true, pos = { 0, 0, 13 }, boxes = { GROUND, { -5, -5, 0, 5, 5, 12 } } })
    g.hold("W")
    g.run(3)
    g.release("W")
    g.run(1.5)
    near(g.pos[3], 1, 0.1, "not down")
    check(g.heard("izbar/land") >= 1, "the game lets him fall")
    check(g.hp == 200, "hurt")
    quiet(g, "fallen")
end)

test("over deep water he is given back to the game", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 20, 0 }, { -500, 20, -30, 500, 900, -10 } }, water = { 20, -0.5 } })
    g.hold("W") g.hold("SHIFT")
    g.run(3)
    check(g.free(), "he is held in the water")
    fine(g, "water")
end)

-- Walls -----------------------------------------------------------------------------------------

local function at_wall(opts, values)
    local g = game(vim.tbl_extend("force", { boxes = { GROUND, HOUSE } }, opts or {}), values)
    g.pos = { 0, 13, 1 }
    g.run(0.2)
    g.hold("W")
    g.press("SPACE")
    for _ = 1, 40 do
        g.run(1 / 30)
        if g.heard("izbar/grip") > 0 then break end
    end
    check(g.heard("izbar/grip") > 0 and g.frozen, "he does not hold on")
    return g
end

test("he leaps at a wall, holds on, climbs up and is on the roof", function()
    local g = at_wall()
    check(g.pos[2] < 19.6, "he is in the wall: " .. g.pos[2])
    g.release("W")
    g.run(0.8)
    local z, chest = g.pos[3], place(g, "iz_chest")
    check(chest[2] > 19.05 and chest[2] < 19.6, "his body is not close to the wall: " .. chest[2])
    check(place(g, "iz_chest")[3] > place(g, "iz_hips")[3] + 0.4, "he does not look up")
    g.run(1)
    near(g.pos[3], z, 0.02, "he slides down")
    g.hold("W")
    g.run(3)
    g.release("W")
    g.run(1)
    near(g.pos[3], 10, 0.1, "not on the roof") check(g.pos[2] > 20, "not over the edge")
    quiet(g, "roof")
end)

test("he runs up a wall that is in his way", function()
    local g = game({ boxes = { GROUND, { -10, 30, 0, 10, 50, 40 } } })
    g.hold("W") g.hold("SHIFT")
    local high = 0
    g.run(3, function() high = math.max(high, g.pos[3]) end)
    check(high > 10, "he does not: " .. high)
    check(g.heard("izbar/clang") == 0, "he runs into it")
    fine(g, "up")
end)

test("Ctrl lets go of the wall, Space leaps off it", function()
    local g = at_wall()
    g.release("W")
    g.press("CTRL")
    g.run(2.5)
    near(g.pos[3], 1, 0.05, "he does not come down") check(g.pos[2] < 20, "through the wall")
    quiet(g, "let go")
    local h = at_wall()
    h.release("W")
    h.yaw = math.pi
    h.run(0.2)
    h.press("SPACE")
    h.run(2.5)
    check(h.pos[2] < 12, "he does not leap off: " .. h.pos[2])
    quiet(h, "leapt off")
end)

test("he does not leap off a wall at once when he has just leapt at it", function()
    local g = game({ boxes = { GROUND, HOUSE } })
    g.pos = { 0, 18.2, 1 }
    g.run(0.2)
    g.press("SPACE", 1 / 30)
    g.run(3 / 30)
    check(g.heard("izbar/grip") == 1, "he does not hold on")
    g.press("SPACE", 1 / 30)
    g.run(0.1)
    check(g.heard("izbar/leap") == 1 and g.pos[2] > 19, "he is off again")
end)

test("human again on a wall: he stands on the ground under it", function()
    local g = at_wall()
    g.release("W")
    g.press("T", 0.7)
    g.run(1.5)
    check(g.visible[ME] ~= false and g.free(), "not human, or held")
    near(g.pos[3], 1, 0.1, "he hangs in the air") check(g.pos[2] < 20, "he is in the house")
    check(H.pieces(g, "iz_") == 0, "pieces are left")
end)

test("in the air and on a wall he cannot become somebody else", function()
    local g = at_wall()
    g.release("W")
    g.press("T")
    for _ = 1, 10 do
        if g.texts.KORZAN then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
    local told = false
    g.run(4, function() told = told or g.texts["Not in the air"] end)
    check(told and seen(g, "kz_") == 0 and seen(g, "iz_chest") == 1, "he does")
    fine(g, "wheel")
end)

-- Claws -----------------------------------------------------------------------------------------

test("the claws: whoever stands before him is hurt and thrown, nobody beside or behind him", function()
    local g = game({ others = { a = person(0.3, 2.2), side = person(4, 0.5), back = person(0, -2) } })
    g.press("LMB")
    check(untouched(g.others.a), "at once")
    g.run(0.1)
    local lit, ahead = 0, 0
    g.run(0.3, function()
        lit = math.max(lit, seen(g, "iz_slash"))
        for h, o in pairs(g.objects) do if g.visible[h] and o.model == "iz_paw" then ahead = math.max(ahead, o.pos[2] - g.pos[2]) end end
    end)
    check(ahead > 1.1, "no paw goes out: " .. ahead)
    check(g.others.a.hp < 150 and g.others.a.hp > 90 and g.others.a.limp, "not hurt: " .. g.others.a.hp)
    check(untouched(g.others.side) and untouched(g.others.back), "somebody beside him")
    check(lit == 1, "the lines in the air")
    check(g.heard("izbar/claw") == 1 and g.heard("izbar/hit") == 1, "not heard")
    g.run(1)
    quiet(g, "claw")
end)

test("he goes for somebody a few metres away, and stands before them", function()
    local g = game({ others = { a = person(1, 4.6) } })
    g.press("LMB", 1 / 30)
    local fast = speeds(g, 0.8)
    check(fast > 14 and fast < 19, "how fast he goes for them: " .. fast)
    check(g.others.a.hp < 150, "he does not reach them")
    check(g.pos[2] > 1.5 and g.pos[2] < 4.4, "where he is: " .. g.pos[2])
    quiet(g, "lunge")
    local far = game({ others = { a = person(0, 9) } })
    far.press("LMB")
    far.run(0.8)
    check(untouched(far.others.a) and flat(far.pos, { 0, 0 }) < 0.3, "at somebody far away")
end)

test("he does not lunge through a wall", function()
    local g = game({ boxes = { GROUND, { -5, 2, 0, 5, 2.4, 3 } }, others = { a = person(0, 4.4) } })
    g.press("LMB")
    g.run(1)
    check(g.pos[2] < 1.9, "he is through it: " .. g.pos[2])
    fine(g, "wall")
end)

test("one paw after the other while the key is down", function()
    local g = game({ others = { a = person(0, 2.2, { needed = true }) } })
    local sides, lit = {}, false
    g.hold("LMB")
    g.run(1.7, function()
        local now = false
        for h, o in pairs(g.objects) do
            if g.visible[h] and o.model == "iz_slash" then
                now = true
                if not lit then table.insert(sides, o.rot[2] > 0 and 1 or -1) end
            end
        end
        lit = now
    end)
    g.release("LMB")
    g.run(0.5)
    local n = g.heard("izbar/claw")
    check(n >= 4 and n <= 5 and #sides >= 4, n .. " strikes in 1.7 s, " .. #sides .. " seen")
    for i = 2, #sides do check(sides[i] == -sides[i - 1], "the same paw twice") end
end)

test("a car is pushed and dented, a window breaks; at last it blows up", function()
    local g = game({ others = { c = car(0, 3) } })
    g.press("LMB")
    g.run(0.3)
    check(g.others.c.pos[2] > 3.05, "it does not move")
    check(count(g.others.c.broken) == 1 and g.heard("izbar/clang") == 1, "no window")
    for _ = 1, 12 do
        g.others.c.pos, g.others.c.vel = { g.pos[1], g.pos[2] + 3, 0.7 }, { 0, 0, 0 }
        g.press("LMB")
        g.run(0.5)
    end
    check(g.exploded.c == 1, "it stands everything")
    fine(g, "car")
end)

test("he strikes in passing, too", function()
    -- Wherever they stand: also between two strikes.
    for far = 36, 45, 1.5 do
        local g = game({ others = { a = person(0.8, far) } })
        g.hold("W") g.hold("SHIFT")
        g.run(1)
        g.hold("LMB")
        local last, least = g.pos[2], 99
        g.run(1.8, function()
            if g.pos[2] ~= last then least = math.min(least, (g.pos[2] - last) * 30) end
            last = g.pos[2]
        end)
        check(g.others.a.hp < 150 and g.others.a.hp > 90, far .. ": he runs past, or strikes twice: " .. g.others.a.hp)
        check(count(g.others) == 1 and g.pos[2] > 46 and least > 20, far .. ": he slows down for it: " .. g.pos[2] .. ", " .. least)
        fine(g, "passing")
    end
end)

-- The pounce ------------------------------------------------------------------------------------

test("the pounce: he flies at whoever he looks at and brings them down", function()
    for _, fps in ipairs({ 20, 60 }) do
        for _, far in ipairs({ 4, 10, 17 }) do
            local g = game({ fps = fps, others = { a = person(1, far), b = person(-9, far) } })
            local y = g.pos[2]
            g.press("RMB", 1 / fps)
            local _, high = speeds(g, 1.6, fps)
            local why = fps .. ", " .. far .. " m"
            check(g.others.a.hp <= 100 and g.others.a.hp > 0 and g.others.a.limp, why .. ": they stand: " .. g.others.a.hp)
            check(untouched(g.others.b), why .. ": somebody else falls")
            check(high > 0.25 and high < 3.5, why .. ": he does not fly: " .. high)
            check(math.abs(g.pos[2] - y - far) < 4, why .. ": he is elsewhere: " .. g.pos[2] - y)
            check(g.heard("izbar/pounce") == 1 and g.heard("izbar/maul") == 1, why .. ": not heard")
            g.run(1)
            quiet(g, why)
        end
    end
end)

test("the pounce: at a human and not at the car that is nearer, straight at them, and he comes down there", function()
    local g = game({ others = { a = person(2, 9), c = car(-1, 13) } })
    g.press("RMB", 1 / 30)
    near(g.pos[1] / g.pos[2], 2 / 9, 0.08, "where he leaps")
    g.run(1.6)
    check(g.others.a.hp <= 100 and flat(g.others.c.pos, { -1, 13 }) < 0.01, "he is at the car")
    local h, struck = game({ others = { a = person(0, 12) } }), nil
    h.press("RMB", 1 / 30)
    h.run(1.6, function() if not struck and h.others.a.hp <= 100 then struck = h.pos[2] end end)
    check(struck and h.pos[2] - struck < 2, "he flies on for " .. h.pos[2] - (struck or 0) .. " m")
end)

test("the pounce: whoever he brushes on the way falls, and he flies on to the one he looks at", function()
    local g = game({ others = { a = person(0, 13), b = person(1.1, 11) } })
    g.press("RMB")
    g.run(1.6)
    check(g.others.b.hp <= 100, "he flies past somebody")
    check(g.others.a.hp <= 100, "he stops at somebody else")
end)

test("the pounce at somebody before a wall: he does not hang on the wall", function()
    local g = game({ boxes = { GROUND, HOUSE }, others = { a = person(0, 19.3) } })
    g.pos = { 0, 7, 1 }
    g.run(0.2)
    g.press("RMB")
    g.run(1.5)
    check(g.others.a.hp <= 100, "they stand")
    check(g.heard("izbar/grip") == 0, "he hangs on it")
    near(g.pos[3], 1, 0.1, "he is not down")
end)

test("out of a pounce he runs on, and strikes again", function()
    local g = game()
    g.hold("W") g.hold("SHIFT")
    g.run(1)
    g.press("RMB")
    g.run(1.5)
    g.press("LMB")
    g.run(0.3)
    check(g.heard("izbar/claw") == 1, "the pounce never ends")
end)

test("the pounce finds somebody who walks on", function()
    local g = game({ others = { a = person(0, 14) } })
    g.press("RMB")
    g.run(1.2, function() if not g.others.a.limp then g.others.a.pos[1] = g.others.a.pos[1] + 4 / 30 end end)
    check(g.others.a.hp <= 100, "he lands where they were")
end)

test("the pounce with nobody there is a leap; a car in his way is hit", function()
    local g = game()
    g.press("RMB")
    g.run(1.4)
    near(g.pos[2], 9, 1.6, "how far")
    quiet(g, "nobody")
    local h = game({ others = { c = car(0, 7) } })
    h.press("RMB")
    h.run(1.4)
    check(h.others.c.pos[2] > 7.3 and h.heard("izbar/clang") >= 1, "the car stands: " .. h.others.c.pos[2])
    fine(h, "car")
end)

test("the pounce reaches somebody on a roof, and somebody below", function()
    local g = game({ boxes = { GROUND, { -10, 8, 0, 10, 20, 3 } }, others = { a = person(0, 11, { pos = { 0, 11, 4 } }) } })
    g.press("RMB")
    g.run(1.5)
    check(g.others.a.hp <= 100, "not on the roof")
    near(g.pos[3], 4, 0.3, "he is not on the roof")
    local h = game({ pos = { 0, 0, 4 }, boxes = { GROUND, { -10, -10, 0, 10, 4, 3 } }, others = { a = person(0, 10) } })
    h.press("RMB")
    h.run(1.8)
    check(h.others.a.hp <= 100, "not from the roof")
    near(h.pos[3], 1, 0.3, "he is not down")
end)

test("from a wall he pounces, too", function()
    local g = at_wall({ others = { a = person(0, 8) } })
    g.release("W")
    g.yaw = math.pi
    g.run(0.3)
    g.press("RMB")
    g.run(1.8)
    check(g.others.a.hp <= 100, "they stand")
    near(g.pos[3], 1, 0.1, "he is not down")
    fine(g, "from a wall")
end)

-- The roar --------------------------------------------------------------------------------------

test("the roar: everybody runs, the near ones fall, windows break; far ones do not care", function()
    local g = game({ others = { near = person(2, 5), mid = person(-10, 25), back = person(0, -30), far = person(0, 60), c = car(6, 12), d = car(0, 60), e = car(3, 36), close = car(-5, 1) } })
    g.press("G")
    check(g.others.mid.task == nil and g.others.c.broken == nil, "before he has drawn breath")
    g.run(0.6)
    local o = g.others
    for _, k in ipairs({ "near", "mid", "back" }) do check(o[k].task and o[k].task.kind == "flee", k .. " does not run") end
    check(o.near.limp and not o.mid.limp, "who falls")
    check(untouched(o.far) and o.far.task == nil, "somebody 60 m away runs")
    check(count(o.c.broken) == 8 and count(o.close.broken) == 8 and o.d.broken == nil and o.e.broken == nil, "windows: " .. count(o.c.broken))
    check(o.close.pos[1] < -5 and flat(o.c.pos, { 6, 12 }) < 0.01, "cars")
    check((o.mid.yells or 0) + (o.near.yells or 0) + (o.back.yells or 0) == 3, "nobody screams")
    check(g.heard("izbar/roar") == 1 and g.heard("izbar/glass") == 1 and #g.shaken > 0 and #g.shocks > 0, "not heard, not felt")
    near(o.near.hp, 200, 0, "a roar hurts nobody")
    g.run(3)
    o.near.limp = false
    o.near.task = nil
    g.run(1)
    quiet(g, "roar")
end)

test("whoever fell down runs when they are up again", function()
    local g = game({ others = { a = person(2, 5) } })
    g.press("G")
    g.run(1.5)
    g.others.a.limp, g.others.a.task, g.others.a.vel = false, nil, { 0, 0, 0 }
    g.run(2)
    check(g.others.a.task and g.others.a.task.kind == "flee", "they stand there")
    check(g.logged("somebody who heard the roar"), "the log says nothing about it")
end)

test("rings fly out of his mouth and are gone again; every one is whole", function()
    local g = game()
    g.press("G")
    local most = { a = 0, b = 0, c = 0 }
    g.run(1.4, function() for k in pairs(most) do most[k] = math.max(most[k], seen(g, "iz_arc_" .. k)) end end)
    check(most.a >= 7 and most.b >= 8 and most.c >= 11, "rings: " .. most.a .. " " .. most.b .. " " .. most.c)
    g.run(0.5)
    check(seen(g, "iz_arc") == 0, "they stay")
end)

test("no ring lacks a piece, at any number of pictures", function()
    for _, fps in ipairs({ 24, 37, 90 }) do
        local g = game({ fps = fps })
        g.press("G", 1 / fps)
        g.run(1.4, function()
            local a, b, c = seen(g, "iz_arc_a"), seen(g, "iz_arc_b"), seen(g, "iz_arc_c")
            check(a % 7 == 0 and b % 8 == 0 and c % 11 == 0, fps .. ": a broken ring: " .. a .. " " .. b .. " " .. c)
        end)
    end
end)

test("he has to wait before he roars again", function()
    local g = game()
    g.press("G")
    g.run(3)
    g.press("G")
    g.run(1)
    check(g.heard("izbar/roar") == 1, "twice")
    g.run(11)
    g.press("G")
    g.run(1)
    check(g.heard("izbar/roar") == 2, "never again")
end)

-- Scents ----------------------------------------------------------------------------------------

local function stroller(x, y, more) return person(x, y, vim.tbl_extend("force", { vel = { 1.5, 0, 0 } }, more or {})) end
local function stroll(g, seconds)
    g.run(seconds, function() for _, o in pairs(g.others) do if o.vel[1] == 1.5 then o.pos[1] = o.pos[1] + 1.5 / 30 end end end)
end

test("E: the way somebody has come is a line on the screen, from before he looked, too; E again: gone", function()
    local g = game({ others = { a = stroller(-6, 20) } })
    stroll(g, 5)
    check(#lines(g) == 0, "lines without the key")
    local plain = g.lines
    g.press("E")
    stroll(g, 0.3)
    local some = lines(g)
    check(g.lines - plain >= 8, "no trail: " .. g.lines - plain)
    check(g.heard("izbar/sniff") == 1 and #some > 0, "not heard")
    g.press("E")
    g.run(0.2)
    check(g.lines == plain, "it stays")
    check(g.heard("izbar/lose") == 1, "not heard")
    quiet(g, "scent")
end)

test("the lines are where the trail is in the picture, by his camera and by the game's", function()
    for _, own in ipairs({ true, false }) do
        local g = game({ others = { a = stroller(-9, 20) } })
        g.yaw, g.pitch = 0.35, -0.12
        g.press("E")
        stroll(g, 1.5)
        if not own then
            require("@/film").stop()
            g.others.a.pos[1] = g.others.a.pos[1] + 0.3
        end
        local view = require("@/film").view()
        local eye, yaw, pitch = own and g.cam or { g.pos[1], g.pos[2] - 4, g.pos[3] + 1 }, own and g.cam_rot[2] or g.yaw, own and g.cam_rot[1] or g.pitch
        near(Gait.len(Gait.sub(view.at, eye)), 0, 0.01, "from where")
        near(Gait.len(Gait.sub(view.dir, { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) })), 0, 0.01, "which way")
        near(view.fov, own and g.cam_fov or 50, 1, "how wide")
        if own then
            local x, y, least = {}, {}, 999
            vise.native.call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", g.others.a.pos[1], g.others.a.pos[2], 0.12, x, y)
            for _, d in ipairs(lines(g)) do
                for k = 2, 4, 2 do least = math.min(least, flat({ d[k], d[k + 1] }, { x[0] * 1920, y[0] * 1080 })) end
            end
            check(least < 8, "the trail ends " .. least .. " pixels from their feet")
        end
    end
end)

test("somebody who has just come is smelt where they came from, but not through a wall", function()
    local free = game({ others = { a = stroller(0, 20) } })
    free.press("E")
    stroll(free, 0.2)
    local walled = game({ boxes = { GROUND, { -2, 10, 0, -1.5, 30, 3 } }, others = { a = stroller(0, 20) } })
    walled.press("E")
    stroll(walled, 0.2)
    check(free.lines > walled.lines and free.lines >= 4, "from where: " .. free.lines .. ", " .. walled.lines)
end)

test("nobody further than eighty metres, nobody in a car, nobody dead", function()
    local g = game({ others = { a = stroller(0, 95), b = stroller(0, 20, { riding = true }), c = stroller(3, 20, { hp = 0 }) } })
    local plain = g.lines
    g.press("E")
    stroll(g, 2)
    check(g.lines == plain, "he smells them: " .. g.lines - plain)
end)

test("those who are after him are red", function()
    local function reds(g)
        local n = 0
        for _, l in ipairs(lines(g)) do if l[6] == 1 and l[7] < 0.3 and l[8] < 0.2 then n = n + 1 end end
        return n
    end
    local g = game({ others = { a = stroller(-3, 20, { attacks = true }) } })
    g.press("E")
    stroll(g, 2)
    local h = game({ others = { a = stroller(-3, 20) } })
    h.press("E")
    stroll(h, 2)
    check(reds(g) > 3 and reds(h) == 0, "red: " .. reds(g) .. ", " .. reds(h))
end)

test("following scents costs energy and ends when there is none", function()
    local g = game({ others = { a = person(0, 20) } }, { energy = true })
    g.press("E")
    g.run(20)
    check(g.heard("izbar/lose") == 0, "it ends too soon")
    g.run(25)
    check(g.heard("izbar/lose") == 1, "it never ends")
    fine(g, "tired")
end)

-- Coming ----------------------------------------------------------------------------------------

test("the long and the short change: he shakes himself, his slabs come up, he growls", function()
    for how, morph in pairs({ long = "Always", short = "Short" }) do
        local g = start({ models = true, bones = "fine", fps = 30, moves = true, stored = { settings = { morph = morph } } })
        into_izbar(g)
        local chips, low, high = 0, 9, -9
        local began, ended = nil, nil -- when he begins to shake himself, and when he growls
        g.run(10, function()
            if g.heard("izbar/enter") > 0 then began = began or g.time end
            if g.heard("izbar/growl") > 0 then ended = ended or g.time end
            chips = math.max(chips, seen(g, "iz_chip"))
            if seen(g, "iz_chest") == 1 and seen(g, "iz_plate") == 0 then
                local z = place(g, "iz_head")[3]
                low, high = math.min(low, z), math.max(high, z)
            end
        end)
        check(g.heard("izbar/enter") == 1 and g.heard("izbar/growl") == 1, how .. ": he is not heard")
        near(ended - began, how == "long" and 0.85 or 0.30, 0.07, how .. ": how long he shakes himself")
        check(chips >= 2, how .. ": nothing flies off him: " .. chips)
        check(high - low > 0.12, how .. ": he does not lift his head: " .. high - low)
        check(H.pieces(g, "iz_plate") == 0 or seen(g, "iz_plate") == 0, how .. ": the shell stays")
        quiet(g, how)
    end
end)

test("his things that do not come keep nobody from becoming IZBAR, and he can do all the same", function()
    local g = game({ lacks_object = "iz_[acs][rhl][cia][_ps]", others = { a = person(0, 2.2), b = person(10, 20) } })
    g.press("LMB")
    g.run(0.6)
    check(g.others.a.hp < 150, "no claws")
    g.press("G")
    g.run(0.6)
    check(g.others.b.task and g.others.b.task.kind == "flee", "no roar")
    fine(g, "without them")
end)

test("unloaded in the wheel while his body is on its way: nothing of it stays", function()
    for late = 0, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 9 })
        g.press("T")
        for _ = 1, 10 do
            if g.texts.IZBAR then break end
            g.press("RIGHT")
        end
        g.run(late * 3 / 30)
        g.arrive(99)
        g.unload()
        g.arrive(99)
        check(H.pieces(g, "iz_") == 0, late .. ": " .. H.pieces(g, "iz_") .. " pieces are left")
    end
end)

test("unloaded when things have come that he has not seen yet: they go too", function()
    for late = 0, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 5, stored = { settings = { morph = "Off" } } })
        into_izbar(g)
        for _ = 1, 300 do
            g.run(1 / 30)
            if g.visible[ME] == false then break end
        end
        g.run((1 + late * 4) / 30)
        g.arrive(99)
        g.unload()
        check(H.pieces(g, "iz_") == 0, late .. ": " .. H.pieces(g, "iz_") .. " are left")
    end
end)

-- Ends ------------------------------------------------------------------------------------------

test("the game puts the player somewhere else: he goes on there", function()
    local g = game()
    g.hold("W") g.hold("SHIFT")
    g.run(1)
    g.pos = { 100, 50, 1 }
    g.run(0.1)
    check(g.pos[1] > 99, "pulled back")
    g.release("W") g.release("SHIFT")
    g.run(1.5)
    check(flat(place(g, "iz_chest"), g.pos) < 0.9, "his body stays behind")
    quiet(g, "elsewhere")
end)

test("limp or in a car he does nothing, and what he was doing ends", function()
    for _, state in ipairs({ "limp", "riding" }) do
        for _, key in ipairs(KEYS) do
            local g = game({ others = { a = person(0, 5) } })
            g[state] = true
            g.hold("W")
            g.hold(key)
            g.run(0.8)
            check(lights(g) == 0 and not g.frozen and untouched(g.others.a) and g.others.a.task == nil, state .. ": he begins with " .. key)
            fine(g, state)
        end
        for _, key in ipairs(KEYS) do
            local g = game()
            g.hold("W")
            g.hold(key)
            g.run(0.4)
            g[state] = true
            g.run(0.1)
            check(not g.frozen, state .. ": he goes on with " .. key)
            g.release("W") g.release(key)
            g.run(2)
            if state == "riding" then
                check(g.visible[ME] ~= false and seen(g, "iz_chest") == 0, "he is seen in the car")
            end
            g[state] = nil
            g.run(1.5)
            check(seen(g, "iz_chest") == 1 and g.visible[ME] == false, state .. ": he does not come back")
            if key ~= "E" then quiet(g, state .. " " .. key) end
        end
    end
end)

for _, key in ipairs(KEYS) do
    test("human again or unloaded in the middle of what " .. key .. " does: he is free, nothing stays", function()
        for _, late in ipairs({ 0.05, 0.35, 1.2 }) do
            for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
                local g = game({ others = { a = person(1.5, 9) } })
                g.hold("W")
                g.hold(key)
                g.run(late)
                if how == "T" then
                    g.release("W")
                    g.press("T", 0.7)
                    g.run(1)
                elseif how == "unload" then
                    g.unload()
                elseif how == "dead" then
                    g.hp = 0
                    g.run(0.3)
                else
                    g.events["vise.mods.restore_all"]()
                    g.run(0.1)
                end
                local why = key .. " " .. late .. " " .. how
                check(not g.frozen and g.solid and g.visible[ME] ~= false, why .. ": he is held or hidden")
                check(H.pieces(g, "iz_") == 0, why .. ": " .. H.pieces(g, "iz_") .. " pieces are left")
                check(not g.filmed, why .. ": the camera stays")
                check(g.pos[3] < 4, why .. ": he hangs in the air: " .. g.pos[3])
                for _, s in pairs(g.playing) do check(s.name ~= "izbar/roar" or s.ends <= g.time, why .. ": the roar is still heard") end
                fine(g, why)
            end
        end
    end)
end

test("in a car he follows no scent, nor when he gets out", function()
    local g = game({ others = { a = stroller(-6, 20) } })
    local plain = g.lines
    g.press("E")
    stroll(g, 2)
    check(g.lines > plain, "no trail")
    g.riding = true
    stroll(g, 0.3)
    check(#lines(g) == 0 and #vim.tbl_filter(function(d) return d[1] == "line" and d[10] end, g.drawn) == 0, "he smells people from the car")
    g.riding = nil
    stroll(g, 1.5)
    check(g.lines == plain, "he goes on by himself")
end)

test("he comes back with every power ready", function()
    local g = game()
    g.press("G")
    g.run(2)
    g.press("T", 0.7)
    g.run(1)
    into_izbar(g)
    g.run(1.5)
    g.press("G")
    g.run(0.5)
    check(g.heard("izbar/roar") == 2, "he has to wait")
end)

test("a crumb of stone that is lost is made again", function()
    local g = game()
    for h, o in pairs(g.objects) do if o.model:sub(1, 7) == "iz_chip" then g.objects[h] = nil break end end
    g.run(4)
    check(g.logged("a piece of the IZBAR's crumbs is gone"), "nobody sees that it is gone")
    fine(g, "lost")
end)

test("stop alone gives everything back, and he comes back rested", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 4000, 0 } } }, { energy = true })
    g.hold("W") g.hold("SHIFT")
    g.run(33)
    require("@/aliens/izbar_powers").stop(ME)
    check(g.free(), "he is still held")
    g.release("W") g.release("SHIFT")
    g.press("T", 0.7)
    g.run(2)
    into_izbar(g)
    g.run(1)
    g.hold("W") g.hold("SHIFT")
    g.run(1)
    check(speeds(g, 0.5) > 20, "he comes back tired")
    fine(g, "rested")
end)

for _, fps in ipairs({ 10, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, others = { a = person(0, 200), b = person(300, 300) } })
        g.hold("W") g.hold("SHIFT")
        g.run(1)
        near(speeds(g, 1, fps), 22, 0.6, "his speed")
        g.release("W") g.release("SHIFT")
        g.run(2)
        quiet(g, fps .. " run")
        local y = g.pos[2]
        g.others.a = person(0, y + 9)
        g.press("RMB", 1 / fps)
        g.run(1.5)
        check(g.others.a.hp <= 100, "the pounce")
        g.others.a = person(0, g.pos[2] + 2.2)
        g.run(0.5)
        g.press("LMB", 1 / fps)
        g.run(0.5)
        check(g.others.a.hp < 150, "the claws")
        g.others.a = person(4, g.pos[2] + 20)
        g.press("G", 1 / fps)
        g.run(1)
        check(g.others.a.task and g.others.a.task.kind == "flee", "the roar")
        g.run(2)
        quiet(g, fps .. " end")
    end)
end

H.finish()
