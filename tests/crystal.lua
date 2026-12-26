-- JEODON's powers in the made-up game: the splinters, the two blades, the shield and the bullets, the wall, the ring.
-- Run from the project folder: nvim -l tests/crystal.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local POWERS = { "jd_splinter", "jd_glint", "jd_chip", "jd_pane", "jd_wall", "jd_spike" } -- what only the powers put into the world
local GROUND = { -500, -500, -10, 500, 500, 0 }

local function into_jeodon(g)
    g.press("T")
    g.press("RIGHT")
    g.press("RIGHT")
    g.press("ENTER")
end

-- The player as JEODON, looking north from the middle of the map. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    if opts.moves == nil then opts.moves = true end
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into_jeodon(g)
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no JEODON")
    g.run(4) -- the crystals come after him
    g.shaken, g.puffs, g.shocks = {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function seen(g, model) return H.pieces(g, model, true) end
local function crystals(g)
    local n = 0
    for _, k in ipairs(POWERS) do n = n + seen(g, k) end
    return n
end
local function places(g, model)
    local out = {}
    for h, o in pairs(g.objects) do if g.visible[h] and o.model:sub(1, #model) == model then table.insert(out, o.pos) end end
    return out
end
local function fine(g, why)
    local line = g.logged(" failed: ") or g.logged("jeodon.")
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function untouched(o) return o.hp == 200 and not o.limp and Gait.len(o.vel) == 0 end
local function proof(g) return (g.proofs[ME] or 0) % 2 == 1 end

-- He stands there as if nothing had been: free, solid, no clip, no crystals but his own.
local function quiet(g, why)
    fine(g, why)
    check(crystals(g) == 0, why .. ": " .. crystals(g) .. " crystals are left")
    check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
    check(not g.frozen and g.solid and not proof(g), why .. ": he is held, or proof against bullets")
    local asked = g.calls["PED::GET_PED_NEARBY_PEDS"]
    g.run(1)
    check(g.calls["PED::GET_PED_NEARBY_PEDS"] == asked, why .. ": he still looks who is there")
end

test("the splinters rise from the blade and come down on who he looks at, not on others; then they sink", function()
    local g = game({ others = { a = person(0, 12), back = person(0, -4), side = person(6, 12), before = person(0, 5) } })
    g.pitch = -0.06
    g.press("LMB")
    g.run(0.03)
    check(g.runs(ME) and g.clips[ME].name == "jd_rain" and g.clips[ME].upper and seen(g, "jd_splinter") == 0, "too early, or no clip")
    local most, top = 0, 0
    g.run(0.65, function()
        most = math.max(most, seen(g, "jd_splinter"))
        for _, p in ipairs(places(g, "jd_splinter")) do top = math.max(top, p[3]) end
    end)
    check(most >= 8 and most <= 12, most .. " splinters at once")
    check(top > 2.6 and top < 5, "they rise to " .. top)
    g.run(0.6)
    local a = g.others.a
    check(a.hp < 175 and a.hp > 5 and a.limp, "he is left with " .. a.hp)
    for _, name in ipairs({ "back", "side", "before" }) do check(untouched(g.others[name]), name) end
    local low = 0
    for _, p in ipairs(places(g, "jd_splinter")) do
        near(flat(p, { 0, 12 }), 0, 2.2, "where one is")
        if p[3] < 0.5 and p[3] > -0.2 then low = low + 1 end
    end
    check(low >= 3, low .. " stand in the ground")
    check(g.heard("jeodon/rain") == 1 and g.heard("jeodon/shatter") >= 1 and g.heard("jeodon/shatter") <= 3)
    g.run(3)
    quiet(g, "the rain")
end)

test("he looks into the air: they come down under that place; at a wall they stay in it; under a ceiling they stay low", function()
    local g = game()
    g.pitch = 0.3
    g.press("LMB")
    g.run(1.9)
    local down = places(g, "jd_splinter")
    check(#down >= 8, "nothing comes down: " .. #down)
    for _, p in ipairs(down) do check(p[3] < 0.5 and p[2] > 25, "one is at " .. p[2] .. ", " .. p[3]) end
    g = game({ boxes = { GROUND, { -20, 10, 0, 20, 12, 12 } } })
    g.pitch = 0.2
    g.press("LMB")
    g.run(1)
    local n = 0
    for _, p in ipairs(places(g, "jd_splinter")) do
        check(p[2] < 10.2, "one went through the wall")
        if p[3] > 2 then n = n + 1 near(p[2], 10, 0.35, "from the wall") end
    end
    check(n >= 8, n .. " are in the wall")
    g = game({ boxes = { GROUND, { -20, -20, 3.2, 20, 60, 4 } } })
    g.pitch = -0.1
    local top = 0
    g.press("LMB")
    g.run(1, function() for _, p in ipairs(places(g, "jd_splinter")) do top = math.max(top, p[3]) end end)
    check(top > 1.8 and top < 3.2, "under the ceiling they rise to " .. top)
    -- Over an edge, with nothing under that place: gone, not left hanging in the air.
    g = game({ boxes = { { -500, -500, -10, 500, 3, 0 } } })
    g.press("LMB")
    g.run(2)
    check(seen(g, "jd_splinter") == 0, "some hang in the air")
    fine(g)
end)

test("held down the rain comes again and again, until his energy is gone", function()
    local g = game(nil, { energy = true })
    g.hold("LMB")
    g.run(3)
    local n = g.heard("jeodon/rain")
    check(n >= 4 and n <= 6, n .. " in three seconds")
    g.run(25)
    check(g.heard("jeodon/rain") < 38, "it never ends: " .. g.heard("jeodon/rain"))
    g.release("LMB")
    g.run(3)
    quiet(g, "long rain")
end)

test("somebody near he cuts, from the right and from the left; not through a wall, and nobody behind him", function()
    local g = game({ others = { a = person(0.3, 2.2), back = person(0, -1.5), far = person(0, 4.6), v = car(2.4, 2.4) } })
    g.press("LMB")
    g.run(0.05)
    check(g.clips[ME].name == "jd_cut_r" and g.clips[ME].upper, "no cut")
    g.run(0.4)
    local a = g.others.a
    check(a.limp and a.hp > 90 and a.hp < 130, "he is left with " .. a.hp)
    check(untouched(g.others.back) and untouched(g.others.far), "somebody else is hurt")
    check(g.heard("jeodon/hit") == 1 and g.heard("jeodon/rain") == 0 and g.heard("jeodon/swing") == 1)
    g.run(0.8)
    a.pos, a.vel, a.limp = { 0.3, 2.2, 1 }, { 0, 0, 0 }, false
    g.press("LMB")
    g.run(0.05)
    check(g.clips[ME].name == "jd_cut_l", "the second cut is " .. g.clips[ME].name)
    g.run(0.5)
    check(a.hp < 60, "after two cuts he has " .. a.hp)
    g = game({ boxes = { GROUND, { -5, 1.2, 0, 5, 1.4, 5 } }, others = { a = person(0, 2.2) } })
    g.press("LMB")
    g.run(0.5)
    check(untouched(g.others.a), "through the wall")
    fine(g)
end)

test("Ctrl breaks the sword up and lets an axe grow, and back; the player does not duck", function()
    local g = game()
    check(seen(g, "jd_sword") == 1 and seen(g, "jd_axe") == 0 and g.texts["Splinters"])
    local DUCK = vise.joaat("INPUT_DUCK")
    check(g.stopped[DUCK] and g.stopped[DUCK] > g.time - 0.1, "the game's crouching is not kept away")
    local from = places(g, "jd_sword")[1]
    g.press("CTRL")
    g.run(0.05)
    check(g.clips[ME].name == "jd_change" and seen(g, "jd_sword") == 1)
    g.run(0.12)
    check(seen(g, "jd_sword") == 0 and seen(g, "jd_axe") == 1 and seen(g, "jd_chip") + seen(g, "jd_glint") >= 6, "no axe, or no chips")
    g.run(1)
    check(g.texts["Axe"] and not g.texts["Splinters"] and g.heard("jeodon/change") == 1)
    near(Gait.len(Gait.sub(places(g, "jd_axe")[1], from)), 0, 0.12, "the axe is not where the sword was")
    g.press("CTRL")
    g.run(1.5)
    check(seen(g, "jd_sword") == 1 and seen(g, "jd_axe") == 0 and g.texts["Splinters"])
    quiet(g, "changed twice")
    -- He always comes with the sword, dark, and rested.
    for _ = 1, 2 do
        g.press("T", 0.7)
        g.run(0.5)
        g.press("T")
        g.press("ENTER")
        g.run(3)
        check(g.visible[ME] == false and seen(g, "jd_sword") == 1 and seen(g, "jd_axe") == 0 and seen(g, "jd_head_veins") == 0, "he is not as he was")
    end
    g.press("E")
    g.run(1)
    g.press("CTRL")
    g.run(1)
    g.press("T", 0.7)
    g.run(0.5)
    g.press("T")
    g.press("ENTER")
    g.run(3)
    check(g.visible[ME] == false and seen(g, "jd_axe") == 0 and g.texts["Splinters"], "he comes with the axe")
    g.press("E")
    g.run(1)
    check(seen(g, "jd_wall") == 6 and g.heard("jeodon/wall") == 2, "he still waits")
end)

test("a new blade slides out of the arm", function()
    local g = game({ fps = 60 })
    g.press("CTRL")
    local least, most, last = math.huge, 0, nil
    g.run(0.6, function()
        local p = places(g, "jd_axe")[1]
        if p then least, most, last = math.min(least, p[3]), math.max(most, p[3]), p end
    end)
    check(last ~= nil)
    local back = require("@/aliens/jeodon_powers")
    local kind, inside = back.arm()
    check(kind == "axe" and inside == 0)
    g.press("CTRL")
    local deep = 0
    g.run(0.6, function() local _, k = back.arm() deep = math.max(deep, k) end)
    check(deep > 0.3, "it is there at once")
end)

test("the axe hits everybody where it comes down, harder than the sword; crystals shoot up there", function()
    local g = game({ others = { a = person(0.5, 2.0), b = person(-1.6, 2.4), back = person(0, -2), far = person(0, 6), v = car(0, 4.4) } })
    g.press("CTRL")
    g.run(1)
    g.press("LMB")
    g.run(0.15)
    check(g.clips[ME].name == "jd_chop" and untouched(g.others.a), "too early")
    local most = 0
    g.run(0.6, function() most = math.max(most, seen(g, "jd_spike")) end)
    check(g.others.a.hp < 60 and g.others.b.hp < 60 and g.others.a.limp, "they are left with " .. g.others.a.hp .. ", " .. g.others.b.hp)
    check(Gait.len(g.others.v.vel) > 0 or g.others.v.pos[2] > 4.5, "the car stands")
    check(untouched(g.others.back) and untouched(g.others.far), "somebody else is hurt")
    check(most == 3 and g.heard("jeodon/chop") == 1 and #g.shaken > 0 and #g.puffs > 0, most .. " crystals")
    g.run(3)
    quiet(g, "the axe")
    -- In front of a wall it comes down before the wall, and nobody behind it feels it.
    g = game({ boxes = { GROUND, { -9, 1.5, 0, 9, 1.7, 6 } }, others = { a = person(0, 2.6) } })
    g.press("CTRL")
    g.run(1)
    g.press("LMB")
    g.run(0.5)
    check(untouched(g.others.a), "through the wall")
    for _, p in ipairs(places(g, "jd_spike")) do check(p[2] < 1.7, "crystals behind the wall") end
end)

test("the shield: seven panes ahead of him that follow his look, for as long as the key is down", function()
    local g = game({ fps = 60 })
    g.hold("RMB")
    g.run(0.1)
    check(g.clips[ME].name == "jd_guard" and seen(g, "jd_pane") < 14, "all at once")
    g.run(0.9)
    check(seen(g, "jd_pane") == 14 and seen(g, "jd_pane_rim") == 7, seen(g, "jd_pane") .. " panes")
    local function middle()
        local m = { 0, 0, 0 }
        for _, p in ipairs(places(g, "jd_pane_rim")) do m = Gait.add(m, p, 1 / 7) end
        return m
    end
    near(middle()[1], 0, 0.1)
    check(middle()[2] > 0.7 and middle()[2] < 1.4 and middle()[3] > 1.1 and middle()[3] < 1.8, "its middle is off")
    for i, a in ipairs(places(g, "jd_pane_rim")) do
        for k, b in ipairs(places(g, "jd_pane_rim")) do check(i == k or Gait.len(Gait.sub(a, b)) > 0.45, "two panes in one place") end
    end
    g.yaw = math.pi / 2 -- west
    g.run(1)
    check(middle()[1] < -0.7 and math.abs(middle()[2]) < 0.2, "it does not follow his look")
    near(g.heading, math.pi / 2, 0.4, "he does not turn")
    g.run(1.5)
    check(g.runs(ME) and g.clips[ME].name == "jd_guard", "his arm is down")
    check(g.heard("jeodon/shield") == 1)
    g.press("LMB")
    g.press("E")
    check(g.heard("jeodon/rain") == 0 and seen(g, "jd_wall") == 0, "he does two things at once")
    g.release("RMB")
    g.run(0.1)
    check(seen(g, "jd_pane") == 0 and g.heard("jeodon/drop") == 1)
    g.run(3)
    quiet(g, "the shield")
end)

test("the shield uses up his energy, and is gone when there is none", function()
    local g = game(nil, { energy = true })
    g.hold("RMB")
    g.run(10)
    check(seen(g, "jd_pane") == 14, "it is gone too soon")
    g.run(6)
    check(seen(g, "jd_pane") == 0, "it never ends")
    check(not proof(g))
    g.release("RMB")
    fine(g)
    g = game(nil, { energy = false })
    g.hold("RMB")
    g.run(20)
    check(seen(g, "jd_pane") == 14, "without energy it has to stay")
end)

test("no bullet does anything to him while the shield is up; afterwards they do again", function()
    local g = game({ others = { a = person(0, 11, { attacks = true }) } })
    check(g.shot("a", 5) and g.hp == 195, "he was proof before")
    g.hold("RMB")
    g.run(0.5)
    for _ = 1, 20 do
        g.shot("a", 20)
        g.run(0.1)
    end
    check(g.hp == 195, "he is hurt: " .. g.hp)
    g.release("RMB")
    g.run(0.1)
    check(g.shot("a", 5), "still proof")
    fine(g)
end)

test("who fires at the shield gets it back; who fires from behind him, elsewhere or at somebody else does not", function()
    local g = game({ others = { a = person(1, 14, { shoots = 0.4 }), back = person(0, -9, { shoots = 0.4, heading = 0 }), away = person(-6, 14, { shoots = 0.4, heading = 0 }), calm = person(4, 9) } })
    g.hold("RMB")
    g.run(0.4)
    local flew = 0
    g.run(3, function() flew = math.max(flew, seen(g, "jd_glint_long")) end)
    check(flew >= 1 and g.heard("jeodon/ping") == 3, flew .. " flew, " .. g.heard("jeodon/ping") .. " heard")
    check(g.others.a.hp == 0 and g.others.a.limp, "he is left with " .. g.others.a.hp)
    for _, name in ipairs({ "back", "away", "calm" }) do check(untouched(g.others[name]), name) end
    check(g.logged("fires, looking"), "nothing in the log")
    g.release("RMB")
    g.run(2)
    quiet(g, "bullets")
end)

test("a returned bullet takes its time, and one whose shooter is gone goes with them", function()
    local g = game({ fps = 60, others = { a = person(0, 40, { shoots = 5 }) } })
    g.hold("RMB")
    for _ = 1, 700 do
        g.run(1 / 60)
        if seen(g, "jd_glint_long") == 1 then break end
    end
    local p = places(g, "jd_glint_long")[1]
    check(p and p[2] > 0.8 and p[2] < 4, "it does not begin at the shield")
    g.run(0.2)
    check(g.others.a.hp == 200)
    near(places(g, "jd_glint_long")[1][2] - p[2], 15, 1.5, "how far it is after 0.2 s")
    g.others.a = nil
    g.run(0.1)
    check(seen(g, "jd_glint_long") == 0)
    fine(g)
end)

test("a game that does not tell who fires, or lets bullets through all the same: who hurt him is hit, and he is healed", function()
    local g = game({ quiet_guns = true, others = { a = person(0, 12, { shoots = 0.3 }), back = person(0, -12) } })
    g.hold("RMB")
    g.run(0.5)
    g.hp, g.wounds.a = g.hp - 30, true
    g.run(0.1)
    check(g.hp == 200, "he is left with " .. g.hp)
    g.run(0.5)
    check(g.others.a.hp < 200 and untouched(g.others.back), "it does not go back")
    check(g.logged("covered, and still hurt"))
    -- From behind the shield is no help.
    g.hp, g.wounds.back = g.hp - 30, true
    g.run(0.3)
    check(g.hp == 170, "he is left with " .. g.hp)
    check(untouched(g.others.back))
    check(g.logged("nobody is to blame"))
    -- A deadly one is deadly.
    g.hp, g.wounds.a = 0, true
    g.run(0.1)
    check(g.hp == 0)
end)

test("the wall: six crystals across his look, four metres wide, twelve seconds", function()
    local g = game()
    g.press("E")
    g.run(0.1)
    check(g.clips[ME].name == "jd_wall" and seen(g, "jd_wall") == 0, "too early")
    g.run(0.5)
    local p = places(g, "jd_wall")
    check(#p == 6, #p .. " pieces")
    local least, most = 0, 0
    for _, q in ipairs(p) do
        near(q[2], 2.7, 0.15, "how far off")
        check(q[3] > 0.8 and q[3] < 1.6, "how high the middle of a piece is: " .. q[3])
        least, most = math.min(least, q[1]), math.max(most, q[1])
    end
    near(most - least, 5 * 0.68, 0.25, "how wide")
    g.run(10.5)
    check(seen(g, "jd_wall") == 6, "gone too soon")
    g.run(1.2)
    check(g.heard("jeodon/crumble") == 1, "it does not fall")
    g.run(1)
    quiet(g, "the wall")
    check(g.heard("jeodon/wall") == 1 and #g.shocks > 0)
end)

test("a new wall takes the place of the old one", function()
    local g = game({ fps = 20 }, { energy = false })
    g.press("E")
    g.run(9)
    g.yaw = math.pi
    g.press("E")
    g.run(1.5)
    local p = places(g, "jd_wall")
    check(#p == 6, #p .. " pieces")
    for _, q in ipairs(p) do check(q[2] < -2, "the old one still stands") end
    check(g.heard("jeodon/crumble") == 1)
    g.run(9) -- longer than what was left of the old one
    check(seen(g, "jd_wall") == 6, "the new one went with the old one")
end)

test("the wall stands on the ground that is there, and needs some", function()
    local g = game({ boxes = { GROUND, { 0.2, 0, 0, 9, 9, 0.5 } } })
    g.press("E")
    g.run(0.8)
    local all, pairs_seen = places(g, "jd_wall"), 0
    check(#all == 6, #all .. " pieces")
    for _, a in ipairs(all) do
        for _, b in ipairs(all) do
            if a[1] > 0.2 and math.abs(a[1] + b[1]) < 0.15 then pairs_seen = pairs_seen + 1 near(a[3] - b[3], 0.5, 0.02, "on the step and beside it") end
        end
    end
    check(pairs_seen == 3)
    for why, opts in pairs({ edge = { boxes = { { -500, -500, -10, 500, 1.5, 0 } } }, wall = { boxes = { GROUND, { -20, 1.2, 0, 20, 1.5, 9 } } }, water = { water = { 1.5, 0.8 } } }) do
        g = game(opts)
        g.press("E")
        local said = false
        g.run(0.8, function() said = said or g.texts["No room for a wall here"] end)
        check(said and seen(g, "jd_wall") == 0, why .. ": a wall all the same")
        check(g.heard("jeodon/wall") == 0)
        quiet(g, why)
    end
    -- A slope that is too steep; the made-up world has none, so the rays say so.
    g = game()
    local Game = require("@/game")
    local ray = Game.ray
    Game.ray = function(a, b)
        local p, n = ray(a, b)
        return p, p and n[3] > 0.5 and { 0.9, 0, 0.43 } or n
    end
    g.press("E")
    g.run(0.8)
    check(seen(g, "jd_wall") == 0, "a wall on a steep slope")
end)

test("nobody comes through the wall, from either side; round it they do; and he does", function()
    local g = game({ others = { a = person(0.5, 6), b = person(-0.8, 1.2), c = person(3.4, 6) } })
    g.press("E")
    g.run(0.6)
    check(g.others.a.hp == 200 and g.others.b.hp == 200)
    g.run(3, function()
        local a, b, c = g.others.a, g.others.b, g.others.c
        a.pos = { a.pos[1], a.pos[2] - 1.5 / 30, 1 }
        b.pos = { b.pos[1], b.pos[2] + 1.5 / 30, 1 }
        c.pos = { c.pos[1], c.pos[2] - 1.5 / 30, 1 }
    end)
    check(g.others.a.pos[2] > 2.9 and g.others.a.pos[2] < 3.6, "from ahead he is at " .. g.others.a.pos[2])
    check(g.others.b.pos[2] < 2.5 and g.others.b.pos[2] > 1.8, "from here he is at " .. g.others.b.pos[2])
    check(g.others.c.pos[2] < 2, "beside it he is held")
    g.hold("W")
    g.run(1)
    g.release("W")
    check(g.pos[2] > 4.5, "it holds himself")
    fine(g)
    -- Once it is gone everybody walks on.
    g.run(9)
    local from = g.others.a.pos[2]
    g.run(1, function() g.others.a.pos = { g.others.a.pos[1], g.others.a.pos[2] - 2 / 30, 1 } end)
    near(from - g.others.a.pos[2], 2, 0.1, "he is still held")
end)

test("who stands where the wall comes up is thrown, to the side they are on", function()
    local g = game({ others = { a = person(0, 3.1), b = person(1, 2.4), near = person(0, 4.4) } })
    g.press("E")
    g.run(0.9)
    check(g.others.a.limp and g.others.a.pos[2] > 3.6 and g.others.a.hp < 200, "ahead: " .. g.others.a.pos[2])
    check(g.others.b.limp and g.others.b.pos[2] < 2.2, "on his side: " .. g.others.b.pos[2])
    check(untouched(g.others.near), "somebody beside it is hurt")
end)

test("a car that drives into the wall is thrown back, with a crash; one that drives past is not", function()
    local g = game({ fps = 60, others = { v = car(0.5, 16, { heading = math.pi }), past = car(5.2, 16, { heading = math.pi }) } })
    g.others.v.vel, g.others.past.vel = { 0, -18, 0 }, { 0, -18, 0 }
    g.press("E")
    local least, past = math.huge, math.huge
    g.run(3, function()
        local v = g.others.v
        least, past = math.min(least, v.pos[2]), math.min(past, g.others.past.pos[2])
    end)
    check(least > 4.4 and least < 6.5, "it comes to " .. least)
    check(g.heard("jeodon/crash") == 1, g.heard("jeodon/crash") .. " crashes")
    check(g.others.v.vel[2] >= 0 and past < 0, "the other one came to " .. past)
    fine(g)
end)

test("bullets do not come through the wall, and it sends none back; from the other side they do", function()
    local g = game({ others = { a = person(0, 14, { shoots = 0.4, attacks = true }) } })
    g.press("E")
    g.run(1)
    check(proof(g) and not g.shot("a", 20), "he is hurt behind the wall")
    check(g.heard("jeodon/ping") >= 1, "the wall takes nothing")
    g.run(1)
    check(untouched(g.others.a) and seen(g, "jd_glint_long") == 0, "the wall sends them back")
    g.others.b = person(0, -14, { attacks = true, heading = 0 })
    g.run(0.8)
    check(not proof(g) and g.shot("b", 20), "nobody can hurt him from behind")
    g.others.b = nil
    g.run(0.8)
    check(proof(g))
    g.others.a.attacks = false
    g.run(0.8)
    check(not proof(g), "nobody is out to get him")
    g.others.a.attacks = true
    g.run(0.8)
    check(proof(g))
    g.others.a.pos = { 9, 4, 1 } -- round it
    g.run(0.8)
    check(not proof(g), "round the wall")
    g.others.a.pos = { 0, 14, 1 }
    g.run(12)
    check(not proof(g), "the wall is gone, and he still is")
    quiet(g, "bullets at the wall")
end)

test("the ring: three circles one after the other, thrown outwards and up, once; and then it sinks", function()
    local g = game({ others = { a = person(0, 1.8), b = person(-3.4, 0), c = person(0, -5.4), far = person(0, 8), v = car(5, 0) }, fps = 60 })
    local counts, before = {}, {}
    for k, o in pairs(g.others) do before[k] = { o.pos[1], o.pos[2] } end
    g.press("G")
    g.run(0.35)
    check(g.clips[ME].name == "jd_ring" and not g.clips[ME].upper and seen(g, "jd_spike") == 0, "too early, or no clip")
    g.run(0.45, function() table.insert(counts, seen(g, "jd_spike")) end)
    check(counts[#counts] == 39, counts[#counts] .. " crystals")
    local eight = false
    for _, n in ipairs(counts) do eight = eight or n == 8 end
    check(eight, "all of them at once")
    for _, p in ipairs(places(g, "jd_spike")) do
        local far = flat(p, { 0, 0 })
        check(far > 1.4 and far < 6.4 and p[3] > -0.6 and p[3] < 1.4, "one is " .. far .. " m away, at " .. p[3])
    end
    for _, k in ipairs({ "a", "b", "c" }) do
        local o = g.others[k]
        check(o.limp and o.hp >= 88 and o.hp <= 91, k .. " is left with " .. o.hp)
        check(flat(o.pos, { 0, 0 }) > flat(before[k], { 0, 0 }) + 0.5, k .. " is not thrown outwards")
    end
    check(untouched(g.others.far) and g.others.v.pos[1] > 5.2)
    check(#g.shaken > 0 and g.heard("jeodon/ring") == 1)
    g.run(3)
    quiet(g, "the ring")
end)

test("the ring stays on his side of a wall, on the ground, and hurts nobody behind it", function()
    local g = game({ boxes = { GROUND, { -20, 2.4, 0, 20, 2.8, 9 } }, others = { a = person(0, 4) } })
    g.press("G")
    g.run(0.9)
    local n = 0
    for _, p in ipairs(places(g, "jd_spike")) do
        n = n + 1
        check(p[2] < 2.8, "one is behind the wall at " .. p[2])
    end
    check(n >= 15 and n < 39, n .. " crystals")
    check(untouched(g.others.a), "through the wall")
    g = game()
    g.air = true
    g.press("G")
    g.run(0.8)
    check(seen(g, "jd_spike") == 0 and g.heard("jeodon/ring") == 0, "in the air")
    fine(g)
end)

test("his cracks glow when he comes and when he does great things, and go dark again", function()
    local g = game()
    check(seen(g, "jd_head_veins") == 0 and seen(g, "jd_torso_veins") == 0, "they glow all the time")
    g.press("G")
    g.run(0.8)
    check(seen(g, "jd_head_veins") == 1 and seen(g, "jd_torso_veins") == 1, "they do not glow")
    g.run(3)
    check(seen(g, "jd_head_veins") == 0)
end)

test("five crystals float round his head, and stay there while he runs", function()
    local g = game()
    local function round()
        local head, n = places(g, "jd_head")[1], 0
        for _, k in ipairs({ "jd_jewel_a", "jd_jewel_b" }) do
            for _, p in ipairs(places(g, k)) do
                n = n + 1
                local d = Gait.sub(p, head)
                check(Gait.len(d) < 0.75 and d[3] > 0, "one is " .. Gait.len(d) .. " m off")
            end
        end
        check(n == 5, n .. " crystals")
    end
    round()
    g.hold("W")
    g.run(2)
    round()
    g.release("W")
    check(g.heard("jeodon/step") >= 4, g.heard("jeodon/step") .. " steps")
    for _, name in ipairs({ "Splinters", "Shield", "Crystal wall", "Crystal ring", "Sword or axe" }) do check(g.texts[name], "no " .. name .. " on the screen") end
end)

test("limp or in a car he does nothing, and what he was doing ends", function()
    for _, state in ipairs({ "limp", "riding" }) do
        for _, key in ipairs({ "LMB", "RMB", "E", "G", "CTRL" }) do
            local g = game()
            g[state] = true
            g.hold(key)
            g.run(0.8)
            g.release(key)
            check(crystals(g) == 0 and not (g.clips[ME] and g.runs(ME)), state .. ": he begins with " .. key)
            fine(g, state)
        end
        for _, key in ipairs({ "LMB", "E", "G", "CTRL" }) do
            local g = game()
            g.press(key)
            g.run(0.05)
            g[state] = true
            g.run(1)
            check(crystals(g) == 0 and seen(g, "jd_axe") == 0, state .. ": he goes on with " .. key)
        end
        local g = game()
        g.hold("RMB")
        g.run(0.5)
        g[state] = true
        g.run(0.1)
        check(seen(g, "jd_pane") == 0 and not proof(g), state .. ": the shield stays")
        g[state] = nil
        g.release("RMB")
        g.run(3)
        quiet(g, state)
    end
end)

for _, key in ipairs({ "LMB", "RMB", "E", "G", "CTRL" }) do
    test("human again or unloaded in the middle of what " .. key .. " does: he is free, nothing stays", function()
        for _, late in ipairs({ 0.05, 0.35, 0.8 }) do
            for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
                local g = game({ others = { a = person(1.5, 9, { shoots = 0.2, attacks = true }) } })
                g.hold(key)
                g.run(late)
                if how == "T" then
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
                check(H.pieces(g, "jd_") == 0, why .. ": pieces are left")
                check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
                check(not proof(g), why .. ": bullets still do nothing")
                fine(g, why)
            end
        end
    end)
end

test("unloaded when crystals have come that he has not seen yet: they go too", function()
    for late = 0, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 5, stored = { settings = { morph = "Off" } } })
        into_jeodon(g)
        for _ = 1, 300 do
            g.run(1 / 30)
            if g.visible[ME] == false then break end
        end
        g.run((1 + late * 4) / 30)
        g.arrive(99)
        g.unload()
        check(H.pieces(g, "jd_") == 0, late .. ": " .. H.pieces(g, "jd_") .. " are left")
    end
end)

test("the long and the short change: the shell cracks, he comes and glows", function()
    for how, morph in pairs({ long = "Always", short = "Short" }) do
        local g = start({ models = true, bones = "fine", fps = 60, moves = true, stored = { settings = { morph = morph } } })
        into_jeodon(g)
        local entered, glowed, there, cracked = false, false, nil, nil
        g.run(9, function()
            entered = entered or g.clips[ME] and g.clips[ME].name == "jd_enter"
            glowed = glowed or seen(g, "jd_torso_veins") > 0
            if seen(g, "jd_head") > 0 then there = there or g.time end
            if g.heard("jeodon/crack") > 0 then cracked = cracked or g.time end
        end)
        check((entered or how == "short") and glowed and g.heard("jeodon/enter") == 1 and g.heard("jeodon/crack") == 1, how .. ": he does not come")
        check(there and cracked and math.abs(cracked - there) < 0.7, how .. ": the crack is not heard when he comes")
        check(not g.frozen and g.solid and seen(g, "jd_torso_veins") == 0, how .. ": he is not done")
        fine(g, how)
    end
end)

for _, fps in ipairs({ 8, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, others = { a = person(0, 12) } }, { energy = false })
        g.pitch = -0.06
        g.press("LMB", 0.13)
        g.run(1.5)
        check(g.others.a.hp < 185 and g.others.a.hp > 5, fps .. ": the rain leaves " .. g.others.a.hp)
        g.others.a.limp, g.others.a.pos, g.others.a.shoots, g.others.a.hp = false, { 0, 12, 1 }, 0.4, 200
        g.hold("RMB")
        g.run(2.5)
        g.release("RMB")
        check(g.others.a.hp < 140, fps .. ": the shield leaves " .. g.others.a.hp)
        g.others.a.shoots = false
        g.press("E", 0.13)
        g.run(1.2)
        check(seen(g, "jd_wall") == 6, fps .. ": the wall")
        g.press("G", 0.13)
        g.run(0.9)
        check(seen(g, "jd_spike") >= 30, fps .. ": the ring " .. seen(g, "jd_spike"))
        g.run(0.4)
        g.press("CTRL", 0.13)
        g.run(14)
        check(seen(g, "jd_axe") == 1)
        quiet(g, fps .. " pictures a second")
    end)
end

test("without the crystals, clips, rays, sound or bones he still does what he can, and is never lost", function()
    for why, opts in pairs({ crystals = { lacks_object = "^jd_[cpsw][hlap][ailn][pelik]" }, clips = { clips = "none" }, rays = { no_rays = true }, sound = { no_sound = true }, slots = { slots = 4 } }) do
        opts.others = { a = person(0, 2.2), b = person(1, 13, { shoots = 0.4, attacks = true }), v = car(0.5, 9) }
        local g = game(opts, { energy = false })
        for _, key in ipairs({ "LMB", "RMB", "E", "G", "CTRL", "LMB" }) do
            g.hold(key)
            g.run(1.2)
            g.release(key)
            g.run(0.6)
        end
        g.run(14)
        check(not g.frozen and g.solid and not proof(g), why .. ": he is held")
        check(g.others.a.limp, why .. ": the cut does nothing")
        fine(g, why)
    end
end)

-- The shared modules by themselves ---------------------------------------------------------------

test("growth: comes up fast, a little too far, stands, sinks, and gives the piece back", function()
    local shown, given, born = {}, 0, 0
    local Set = require("@/growth").new({ take = function(name) return name end, give = function() given = given + 1 end, put = function(_, at) table.insert(shown, at[3]) end })
    local g = Set.add({ group = "x", at = { 0, 0, 5 }, x = { 1, 0, 0 }, y = { 0, 1, 0 }, z = { 0, 0, 1 }, high = 2, low = 0.8, delay = 0.1, rise = 0.1, stays = 1, sinks = 0.5, born = function() born = born + 1 end })
    Set.tick(0.05)
    check(#shown == 0 and born == 0 and Set.share(g) == 0, "before its time")
    near(Set.share({ t = 0.0999, rise = 0.1, stays = 1, sinks = 1 }), Set.share({ t = 0.1, rise = 0.1, stays = 1, sinks = 1 }), 0.01, "it jumps")
    local top = 0
    for _ = 1, 40 do
        Set.tick(0.01)
        top = math.max(top, shown[#shown] or 0)
    end
    check(born == 1 and top > 5.9 and top < 6.05, "it comes up to " .. top)
    near(shown[#shown], 5.8, 1e-6, "how high it stands")
    near(shown[1], 3.8, 1.0, "where it begins")
    Set.tick(0.9)
    check(shown[#shown] < 5.8 and given == 0, "it does not sink")
    Set.tick(0.4)
    check(given == 1 and Set.count() == 0 and g.gone)
    local a = Set.add({ group = "x", at = { 0, 0, 0 }, x = { 1, 0, 0 }, y = { 0, 1, 0 }, z = { 0, 0, 1 }, high = 1, low = 0, delay = 0, rise = 0.1, stays = 50, sinks = 0.5 })
    local b = Set.add({ group = "x", at = { 0, 0, 0 }, x = { 1, 0, 0 }, y = { 0, 1, 0 }, z = { 0, 0, 1 }, high = 1, low = 0, delay = 0, rise = 0.1, stays = 50, sinks = 0.5 })
    Set.tick(1)
    Set.fell(a)
    Set.tick(0.6)
    check(a.gone and not b.gone and Set.count() == 1)
    Set.fell()
    Set.tick(0.6)
    check(b.gone)
    Set.add({ group = "x", at = { 0, 0, 0 }, x = { 1, 0, 0 }, y = { 0, 1, 0 }, z = { 0, 0, 1 }, high = 1, low = 0, delay = 0, rise = 0.1, stays = 50, sinks = 0.5 })
    Set.clear()
    check(Set.count() == 0 and given == 4)
end)

test("barrier: where the way between two places goes through it", function()
    local Barrier = require("@/barrier")
    local w = Barrier.new({ 0, 5, 0 }, { 0, 1, 0 }, { 1, 0, 0 }, 2, 2.7, 0.25)
    local p = Barrier.between(w, { 1, 9, 1.5 }, { 1, 1, 1.5 })
    check(p, "straight through")
    near(p[1], 1) near(p[2], 5) near(p[3], 1.5)
    check(Barrier.between(w, { 1, 1, 1.5 }, { 1, 9, 1.5 }), "the other way round")
    check(not Barrier.between(w, { 1, 9, 1.5 }, { 1, 6, 1.5 }), "both ahead of it")
    check(not Barrier.between(w, { 5, 9, 1.5 }, { 5, 1, 1.5 }), "beside it")
    check(not Barrier.between(w, { 1, 9, 6 }, { 1, 1, 6 }), "over it")
    check(not Barrier.between(w, { 1, 9, -4 }, { 1, 1, -4 }), "under it")
end)

H.finish()
