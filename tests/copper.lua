-- TELVAR's powers in the made-up game: his loose body, the whip, the shield of scrap, the vehicle he flows into with its
-- plates, its jump and its beam, and the horns and lights; and by themselves lib/swarm.luau and lib/plating.luau.
-- Run from the project folder: nvim -l tests/copper.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm
local ME = "ped-1"
local THINGS = { "tv_sheet", "tv_seam", "tv_grille", "tv_iris", "tv_link", "tv_tip", "tv_beam", "tv_scrap", "tv_chip", "tv_glint" } -- what only the powers put into the world
local PLATES = { "tv_sheet", "tv_seam", "tv_grille", "tv_iris" }
local BODY = { tv_head = 1, tv_lid = 1, tv_lamp = 1, tv_chest = 1, tv_core = 1, tv_waist = 1, tv_hips = 1, tv_pauldron = 2, tv_arm = 2, tv_fore = 2, tv_hand = 2, tv_thigh = 2, tv_calf = 2, tv_foot = 2, tv_ribbon = 6, tv_flake = 6 }
local GROUND = { -900, -900, -10, 900, 1900, 0 }
local UP, NORTH = { 0, 0, 1 }, { 0, 1, 0 }

local function into(g, name)
    g.press("T")
    for _ = 1, 10 do
        if g.texts[name] then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as TELVAR, looking north. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    if opts.skin == nil then opts.skin = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into(g, "TELVAR")
    local fps = opts.fps
    opts.fps = 12 -- quicker until he is there
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no TELVAR")
    for _ = 1, 40 do -- his things come after him
        if g.logged("TELVAR's copper ready") and g.time > 4 then break end
        g.run(0.25)
    end
    opts.fps = fps
    g.run(0.1)
    check(g.logged("TELVAR's copper ready"), "his things do not come")
    g.shaken, g.puffs, g.sounds, g.playing = {}, {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function seen(g, model) return H.pieces(g, model, true) end
local function count(g, list)
    local n = 0
    for _, k in ipairs(list) do n = n + seen(g, k) end
    return n
end
local function things(g) return count(g, THINGS) end
local function body(g) return seen(g, "tv_") - things(g) end
local function where(g, model)
    for h, o in pairs(g.objects) do if g.visible[h] ~= false and o.model:sub(1, #model) == model then return o.pos, o.rot, o end end
end
local function fine(g, why)
    local line = g.logged(" failed: ")
    for _, f in ipairs({ "telvar", "swarm", "plating", "merge", "alarm" }) do line = line or g.logged(f .. ".luau") or g.logged(f .. "_powers") end
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function said(g, text) for t in pairs(g.texts) do if t:find(text, 1, true) then return true end end return false end
local function human(g) return g.visible[ME] ~= false end
-- Nothing is left on the vehicle `o`.
local function plain(o, why)
    check(not o.strong and not o.hard_tyres and not o.no_dents, why .. ": the vehicle is not as it was")
end
local function fastened(g)
    local n = 0
    for _, o in pairs(g.objects) do if o.on == "car" then n = n + 1 end end
    return n
end
-- In the vehicle "car", ready to drive.
local function inside(opts, values)
    opts = opts or {}
    opts.moves = true
    opts.others = opts.others or {}
    opts.others.car = opts.others.car or car(0, 7)
    local g = game(opts, values)
    g.press("E")
    g.run(1.6)
    check(g.inside == "car", "he is not in the vehicle")
    return g
end

-- lib/swarm.luau by itself ----------------------------------------------------------------------

local PARTS = { foot = { fast = 16, loose = 0.07, order = 0 }, head = { fast = 20, loose = 0.05, order = 1 }, flap = { fast = 9, loose = 0.1, order = 0.5, rides = true } }
local X, Y, Z = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }
local function swarm() return require("@/swarm").new(PARTS) end

test("swarm: a part is behind while he moves, never further than it may be, and catches up; the same at any frame rate", function()
    start({})
    for _, fps in ipairs({ 15, 30, 120 }) do
        local s = swarm()
        local p = { 0, 0, 0 }
        local at, x, y, z
        for _ = 1, fps do
            p = { 0, p[2] + 6 / fps, 0 }
            s.tick(1 / fps)
            at, x, y, z = s.place("foot", p, X, Y, Z)
            check(len(sub(at, p)) < 0.09, "it is torn off: " .. len(sub(at, p)))
            near(dot(x, y), 0, 1e-6, "its axes") near(dot(y, z), 0, 1e-6, "its axes") near(len(z), 1, 1e-6, "its axes")
            check(dot(z, Z) > 0.98, "it is turned round")
        end
        near(p[2] - at[2], 0.059, 0.012, "how far it is behind at " .. fps)
        for _ = 1, fps do s.tick(1 / fps) at = s.place("foot", p, X, Y, Z) end
        check(len(sub(at, p)) < 0.02, "it does not catch up")
    end
end)

test("swarm: it is never quite still, and a shiver goes through it from the feet up", function()
    start({})
    local s = swarm()
    local far, most, begins, first = 0, {}, 0, {}
    for i = 1, 60 * 12 do
        if s.tick(1 / 60) then begins = begins + 1 end
        for _, name in ipairs({ "foot", "head" }) do
            local at = s.place(name, { 0, 0, 0 }, X, Y, Z)
            local d = len(at)
            if d > 0.008 and i > 200 and not first[name] then first[name] = i end
            most[name] = math.max(most[name] or 0, d)
            far = far + d / 60 / 12 / 2 / 60
        end
    end
    check(far * 60 > 0.0015 and far * 60 < 0.012, "how much it moves: " .. far * 60)
    check(most.foot > 0.008 and most.foot < 0.03 and most.head > 0.008, "no shiver")
    check(begins == 2, "how often it shivers: " .. begins)
    check(first.head and first.foot and first.head > first.foot + 20, "the head shivers before the feet")
end)

test("swarm: it comes together feet first and head last, goes apart the other way round, and is somewhere else at once", function()
    start({})
    local s = swarm()
    s.tick(0.01)
    s.fly("in", function() return { 0, 0, -3 } end, 1)
    check(len(sub(s.place("foot", { 0, 0, 0 }, X, Y, Z), { 0, 0, -3 })) < 0.03, "it does not begin there")
    check(s.there("flap") == 1, "what goes with another part flies by itself")
    for _ = 1, 15 do s.tick(1 / 30) end
    check(s.there("foot") > 0.95 and s.there("head") < 0.05, "feet " .. s.there("foot") .. ", head " .. s.there("head"))
    check(s.flying() == "in", "it says it is whole")
    for _ = 1, 20 do s.tick(1 / 30) end
    check(s.flying() == nil and s.there("head") == 1, "it is not whole")
    check(len(s.place("head", { 0, 0, 0 }, X, Y, Z)) < 0.03, "the head is somewhere else")
    s.fly("out", function() return { 5, 0, 0 } end, 1)
    for _ = 1, 15 do s.tick(1 / 30) end
    check(s.there("head") < 0.05 and s.there("foot") > 0.95, "it goes apart from below")
    for _ = 1, 40 do s.tick(1 / 30) end
    check(s.flying() == "out" and len(sub(s.place("foot", { 0, 0, 0 }, X, Y, Z), { 5, 0, 0 })) < 0.03, "it does not stay there")
    s.reset()
    s.tick(1 / 30)
    s.place("head", { 0, 0, 0 }, X, Y, Z)
    check(len(sub(s.place("head", { 200, 0, 0 }, X, Y, Z), { 200, 0, 0 })) < 0.03, "it crosses the city after somebody who was put elsewhere")
end)

-- His body --------------------------------------------------------------------------------------

test("TELVAR: his whole body, two metres high, a lid over the light, and foil that hangs behind him", function()
    local g = game()
    g.run(1)
    for model, n in pairs(BODY) do check(seen(g, model) == n, model .. ": " .. seen(g, model)) end
    check(things(g) == 0, things(g) .. " things are to be seen")
    local head, lid, foot = where(g, "tv_head"), where(g, "tv_lid"), where(g, "tv_foot")
    check(head[3] > 1.6 and head[3] < 1.85 and foot[3] < 0.15, "how tall he is: " .. head[3])
    check(lid[2] > head[2] + 0.08 and lid[3] > head[3] + 0.1, "the lid is not at his forehead")
    for h, o in pairs(g.objects) do
        if g.visible[h] ~= false then
            check(math.abs(o.pos[1]) < 0.75 and math.abs(o.pos[2]) < 0.75 and o.pos[3] > -0.05 and o.pos[3] < 2.1, o.model .. " is not at him: " .. o.pos[1] .. " " .. o.pos[2] .. " " .. o.pos[3])
            if o.model:find("tv_ribbon") then check(o.pos[2] < -0.05, "the foil hangs through him") end
        end
    end
    fine(g)
end)

test("his parts come after him when he walks, and the foil trails", function()
    local g = game()
    g.run(0.5)
    g.hold("W")
    g.run(2)
    local hand, head = where(g, "tv_hand"), where(g, "tv_head")
    local strip, low = 0, 9
    for h, o in pairs(g.objects) do if o.model:find("tv_ribbon") and g.visible[h] ~= false then strip, low = math.max(strip, g.pos[2] - o.pos[2]), math.min(low, o.pos[3]) end end
    check(strip > 0.45 and low > 1.38, "the foil does not trail: " .. strip .. " " .. low)
    check(g.pos[2] - head[2] < 0.2 and math.abs(g.pos[2] - hand[2]) < 0.8, "he is torn apart")
    check(body(g) == 33, "he has lost something: " .. body(g))
    fine(g)
end)

-- The whip --------------------------------------------------------------------------------------

test("left mouse button: a whip grows out of his arm, sweeps round and hits everybody ahead, once", function()
    local g = game({ moves = true, others = { a = person(0.5, 4), b = person(-1.2, 3.4), far = person(0, 7.5), back = person(0, -3) } })
    g.press("LMB")
    local tip, most, hurt_at, began = nil, 0, nil, g.time
    check(seen(g, "tv_link") < 11, "it does not grow: " .. seen(g, "tv_link"))
    for _ = 1, 24 do
        g.run(1 / 30)
        tip = where(g, "tv_tip")
        most = math.max(most, seen(g, "tv_link"))
        if tip and g.time - began < 0.16 then check(tip[2] < 3.5, "it is there at once") end
        if g.others.a.hp < 200 and not hurt_at then hurt_at = g.time - began check(tip and tip[2] > 3.5, "somebody is hit by nothing") end
    end
    check(most == 11, most .. " links")
    check(hurt_at and hurt_at > 0.15 and hurt_at < 0.45, "when it hits: " .. tostring(hurt_at))
    near(200 - g.others.a.hp, 68, 3, "how much it hurts")
    check(g.others.b.hp < 200 and g.others.far.hp == 200 and g.others.back.hp == 200, "who is hit")
    check(g.others.a.limp and g.others.a.pos[2] > 4.2, "they are not thrown")
    check(g.others.a.pos[1] < 0.45, "the whip comes from the right and throws to the left: " .. g.others.a.pos[1])
    check(g.heard("telvar/whip") == 1 and g.heard("telvar/crack") == 1, "how it sounds")
    g.run(0.8)
    check(things(g) == 0, "something stays")
    check(where(g, "tv_hand_r")[3] < 1.15, "his arm stays up")
    -- Who stands to the side is hit by the end of it all the same.
    g.others.a.hp, g.others.a.pos, g.others.a.vel, g.others.a.limp = 200, { 1.9, 4, 1 }, { 0, 0, 0 }, nil
    g.others.b.pos = { 40, 0, 1 }
    g.press("LMB")
    for _ = 1, 12 do
        g.run(1 / 30)
        if g.others.a.hp < 200 then break end
    end
    tip = where(g, "tv_tip")
    check(g.others.a.hp < 200 and tip[1] > 1.1, "it hits the air beside them: " .. tip[1])
    fine(g)
end)

test("the third blow in a row comes from above and is the strongest; after a pause it begins anew", function()
    local g = game({ others = { a = person(0, 4, { hp = 900 }) } })
    local function blow()
        local was = g.others.a.hp
        g.press("LMB")
        local high, side = 0, 0
        for _ = 1, 9 do
            g.run(1 / 30)
            local tip = where(g, "tv_tip")
            if tip then high, side = math.max(high, tip[3]), math.abs(tip[1]) > math.abs(side) and tip[1] or side end
        end
        g.run(0.32)
        return was - g.others.a.hp, high, side
    end
    local first, h1, s1 = blow()
    local second, h2, s2 = blow()
    local third, h3 = blow()
    check(s1 > 1.0 and s2 < -1.0, "the sides: " .. s1 .. " " .. s2)
    check(h3 > 3 and h1 < 2.8, "the third is not from above: " .. h3 .. " " .. h1)
    check(third > first * 1.4 and math.abs(first - second) < 1, first .. " " .. second .. " " .. third)
    blow()
    g.run(1.5)
    local again, _, side = blow()
    near(again, first, 1, "it does not begin anew")
    check(side > 1.0, "it does not begin from the right")
    fine(g)
end)

test("a car is pushed by the whip; through a house nobody is hit", function()
    local g = game({ moves = true, others = { car = car(0, 4), a = person(0, 4.6) }, boxes = { GROUND, { -5, 2, 0, 5, 2.4, 4 } } })
    g.press("LMB")
    g.run(0.6)
    check(g.others.a.hp == 200 and len(g.others.car.vel) == 0, "through a wall")
    g = game({ moves = true, others = { car = car(0, 4) } })
    g.press("LMB")
    g.run(0.36)
    check(g.others.car.vel[2] > 1, "the car is not pushed")
    fine(g)
end)

-- The shield ------------------------------------------------------------------------------------

test("right mouse button: scrap comes out of the ground and hangs before him for as long as it is held; then it falls", function()
    local g = game()
    g.hold("RMB")
    g.run(0.12)
    local low = 9
    for h, o in pairs(g.objects) do if g.visible[h] ~= false and o.model:find("tv_scrap") then low = math.min(low, o.pos[3]) end end
    check(low < 0.4, "it does not come out of the ground: " .. low)
    g.run(0.9)
    check(seen(g, "tv_scrap") == 14 and seen(g, "tv_sheet_c") == 7, seen(g, "tv_scrap") .. " pieces, " .. seen(g, "tv_sheet_c") .. " of copper")
    for h, o in pairs(g.objects) do
        if g.visible[h] ~= false and (o.model:find("tv_scrap") or o.model:find("tv_sheet")) then
            check(o.pos[2] > 0.7 and o.pos[2] < 1.2 and len({ o.pos[1], o.pos[3] - 1.4, 0 }) < 0.85, "a piece is not in the shield")
        end
    end
    check(g.lamps and #g.lamps > 0, "no light behind it")
    g.release("RMB")
    g.run(0.35)
    check(seen(g, "tv_scrap") > 5 and seen(g, "tv_sheet") == 0, "it is gone at once")
    g.run(1.5)
    check(things(g) == 0, "something stays")
    check(g.heard("telvar/draw") == 1 and g.heard("telvar/drop") == 1 and g.heard("telvar/fling") == 0, "how it sounds")
    fine(g)
end)

test("no bullet does anything to him behind it, and those from ahead ring on it; afterwards they hurt again", function()
    for _, side in ipairs({ 1, -1 }) do
        local g = game({ others = { a = person(0, 12 * side, { shoots = 0.3, heading = side == 1 and math.pi or 0 }) } })
        check(g.shot("a", 5) and g.hp == 195, "he was proof before")
        g.hold("RMB")
        g.run(0.6)
        for _ = 1, 20 do
            g.shot("a", 20)
            g.run(0.1)
        end
        check(g.hp == 195, "he is hurt: " .. g.hp)
        if side == 1 then check(g.heard("telvar/ping") >= 4, "nothing is heard of it: " .. g.heard("telvar/ping")) else check(g.heard("telvar/ping") == 0, "it rings behind him") end
        check(g.others.a.hp == 200, "it sends them back")
        g.release("RMB")
        g.run(1.5)
        check(g.shot("a", 5), "he stays proof against bullets")
        fine(g, tostring(side))
    end
end)

test("the shield falls when his strength is gone", function()
    local g = game({ fps = 12 }, { energy = true })
    g.hold("RMB")
    g.run(3)
    check(seen(g, "tv_scrap") == 14, "it falls at once")
    g.run(18)
    check(seen(g, "tv_sheet_c") == 0, "it never falls")
    fine(g)
end)

test("the left button flings the scrap at whoever is ahead, and it does not run out", function()
    local g = game({ moves = true, others = { a = person(0, 14), b = person(9, 14) } })
    for turn = 1, 3 do
        g.others.a.hp, g.others.a.pos, g.others.a.vel, g.others.a.limp = 900, { 0, 14, 1 }, { 0, 0, 0 }, nil
        g.hold("RMB")
        g.run(0.8)
        check(seen(g, "tv_scrap") == 14, turn .. ": " .. seen(g, "tv_scrap") .. " pieces")
        g.press("LMB")
        g.run(0.7)
        local least = 900 - g.others.a.hp
        check(least >= 80 and least <= 560, turn .. ": how much it hurts: " .. least)
        check(g.others.a.pos[2] > 15, turn .. ": they are not thrown")
        check(seen(g, "tv_link") == 0, "the whip comes as well")
        g.release("RMB")
        g.run(1.6)
        check(things(g) == 0, "something stays")
    end
    check(g.others.b.hp == 200, "somebody else is hit")
    check(g.heard("telvar/fling") == 3, "how it sounds")
    fine(g)
end)

-- In a vehicle ----------------------------------------------------------------------------------

test("E: he flows into the vehicle ahead, copper covers it, and he is nowhere to be seen", function()
    local g = game({ moves = true, others = { car = car(0, 7), other = car(8, 9) } })
    g.press("E")
    g.run(0.1)
    check(count(g, PLATES) < 8, "all of it is there at once")
    g.run(0.25)
    local head = where(g, "tv_head")
    check(head[2] > 2 and body(g) == 33, "his head does not fly ahead")
    check(count(g, PLATES) > 3, "no copper on the vehicle yet")
    g.run(1.3)
    check(g.inside == "car" and human(g) == false, "he is not in it")
    check(body(g) == 0, body(g) .. " of him are to be seen")
    check(count(g, PLATES) == 27, count(g, PLATES) .. " plates")
    check(fastened(g) == 27, fastened(g) .. " are fastened")
    check(g.logged("26 of them by its skin"), "not by its skin")
    for _, o in pairs(g.objects) do
        if o.on == "car" then
            local at = g.fastened(o)
            local d = sub(at, g.others.car.pos)
            check(math.abs(d[1]) < 1.1 and math.abs(d[2]) < 2.4 and d[3] > -0.4 and d[3] < 1.0, o.model .. " is not on it")
            check(o.solid == false, "the plates are in the way")
            check(not o.frozen, "a fastened plate is frozen")
        end
    end
    local c = g.others.car
    check(g.invincible.car and c.strong and c.hard_tyres and c.no_dents, "it is not harder than it was")
    check(g.others.other.strong == nil, "the other one is changed")
    check(said(g, "flows out") and g.texts["Beam"] and g.texts["Flow out"] and g.texts["Jump"], "he is not told")
    check(g.logged("the plates hold on the vehicle"), "it is not looked whether they hold")
    fine(g)
end)

test("the plates face outwards on every side, and the face looks ahead, however the vehicle is turned", function()
    for _, heading in ipairs({ 0, 2.0, -1.1 }) do
        local g = inside({ others = { car = car(0, 7, { heading = heading }) } })
        g.run(0.5)
        local ahead = { -math.sin(heading), math.cos(heading), 0 }
        local n = 0
        for h, o in pairs(g.objects) do
            if o.on == "car" then
                local at, x, y, z = g.fastened(o)
                local d = sub(at, g.others.car.pos)
                check(dot(y, d) > 0.05, o.model .. " looks into the vehicle")
                if o.model == "tv_grille" or o.model == "tv_iris" then
                    n = n + 1
                    check(dot(y, ahead) > 0.9 and dot(d, ahead) > 2 and z[3] > 0.9, "the face is not at the front")
                end
            end
        end
        check(n == 2, "no face")
        fine(g, heading .. "")
    end
end)

test("without rays the plates go by the box; when the game does not fasten them they are put there every frame", function()
    local g = inside({ skin = false })
    g.run(0.5)
    check(g.logged("0 of them by its skin") and count(g, PLATES) == 27, "not by the box")
    for _, o in pairs(g.objects) do
        if o.on == "car" then
            local d = sub(g.fastened(o), g.others.car.pos)
            check(math.abs(d[1]) < 1.0 and math.abs(d[2]) < 2.35 and d[3] > -0.4 and d[3] < 0.9, o.model .. " is not on its box")
        end
    end
    fine(g, "box")
    g = inside({ slips = true })
    check(g.logged("the game does not fasten the plates"), "it is not noticed")
    g.hold("W")
    g.run(1.5)
    local at = where(g, "tv_grille")
    near(at[2] - g.others.car.pos[2], 2.3 + len(g.others.car.vel) / 30, 0.3, "where the face is") -- where it will be in the next picture
    check(g.others.car.pos[2] > 15, "it does not drive")
    fine(g, "slips")
end)

test("a wall close beside it, or a game that tells nonsense about its sides: the plates are on the vehicle all the same", function()
    for name, opts in pairs({ wall = { boxes = { GROUND, { 1.25, 0, 0, 1.35, 20, 3 } } }, nonsense = { normal = { 0, 0, 1 } } }) do
        local g = inside(opts)
        g.run(0.5)
        local sides = 0
        for _, o in pairs(g.objects) do
            if o.on == "car" then
                local at, _, y, z = g.fastened(o)
                check(math.abs(at[1] - g.others.car.pos[1]) < 1.12, name .. ": " .. o.model .. " is beside it")
                if o.model == "tv_sheet_b" then
                    sides = sides + 1
                    check(math.abs(y[1]) > 0.75 and z[3] > 0.75, name .. ": a side is turned")
                end
            end
        end
        check(sides == 8, name .. ": " .. sides .. " on its sides")
        fine(g, name)
    end
end)

test("the plates stay where they are for as long as he drives", function()
    local g = inside()
    g.hold("W")
    g.run(3)
    check(fastened(g) == 27 and count(g, PLATES) == 27, "some are gone")
    check(g.others.car.pos[2] > 40, "it does not drive")
    local calls = 0
    for _, o in pairs(g.objects) do if o.on == "car" then calls = math.max(calls, len(sub(g.fastened(o), g.others.car.pos))) end end
    check(calls < 2.6, "one is not on it")
    fine(g)
end)

test("the vehicle is quicker with him, up to a limit, and only while the key is down and its wheels are on the ground", function()
    local g = inside()
    g.hold("W")
    g.run(2)
    local v = len(g.others.car.vel)
    check(v > 30, "not quicker than the game drives it: " .. v)
    g.run(12)
    check(len(g.others.car.vel) < 69, "no limit: " .. len(g.others.car.vel))
    check(len(g.others.car.vel) > 60, "how fast it gets: " .. len(g.others.car.vel))
    g.release("W")
    g.run(1)
    check(len(g.others.car.vel) < 62, "it does not slow down")
    fine(g)
    g = inside()
    g.others.car.vel = { 0, 15, 0 }
    g.run(1.5)
    check(len(g.others.car.vel) < 7, "it drives by itself: " .. len(g.others.car.vel))
    g.others.car.vel = { 0, 80, 0 }
    g.hold("W")
    g.run(1)
    near(len(g.others.car.vel), 80, 0.5, "it holds back a vehicle that is faster")
    g.release("W")
    g.others.car.tips = true
    g.others.car.vel = { 0, 5, 0 }
    g.hold("W")
    g.run(0.1)
    local on = len(g.others.car.vel)
    check(on < 7, "it is pushed off its wheels: " .. on)
end)

test("Space: it jumps off the ground, lands on its wheels, and does not jump again in the air", function()
    local g = inside()
    g.press("SPACE")
    local high, again = 0, nil
    for i = 1, 90 do
        g.run(1 / 30)
        high = math.max(high, g.others.car.pos[3])
        if i == 12 then again = g.others.car.vel[3] g.press("SPACE") check(g.others.car.vel[3] < again + 0.5, "it jumps in the air") end
    end
    near(high - 0.7, 3.7, 0.7, "how high")
    check(g.others.car.pos[3] < 0.75, "it does not come down")
    check(g.heard("telvar/leap") == 1 and g.heard("telvar/land") == 1, "how it sounds")
    check(#g.puffs >= 4, "no dust")
    g.press("SPACE")
    g.run(0.2)
    check(g.others.car.vel[3] > 2, "only once")
    -- On its side in the air it turns its wheels down.
    g.others.car.rot = { 0, 1.2, 0 }
    g.run(0.05)
    check(g.others.car.spin and g.others.car.spin[2] < -0.5, "it does not turn its wheels down")
    fine(g)
end)

test("springs that let the wheels go late are no landing", function()
    local g = inside({ springs = 1.3 })
    g.press("SPACE")
    g.run(0.4)
    check(g.others.car.pos[3] > 2 and g.heard("telvar/land") == 0, "it lands before it has jumped")
    g.run(2)
    check(g.heard("telvar/land") == 1, "it never lands")
    fine(g)
end)

test("the game's own horn and hand brake are quiet while he is in it", function()
    local g = inside()
    g.run(0.2)
    for _, name in ipairs({ "INPUT_VEH_HANDBRAKE", "INPUT_VEH_HORN" }) do
        local h = vise.joaat(name)
        check((g.stopped[h] or -1) > g.time - 0.1, name .. " is not kept from the game")
    end
    fine(g)
end)

test("left mouse button in the vehicle: a beam from his face as far as the first thing, which burns", function()
    local g = inside({ others = { car = car(0, 7), a = person(0.2, 24, { hp = 400 }), b = person(8, 24), wreck = car(0, 34) } })
    g.others.a.pos = { 0.2, 24, 1 }
    g.pitch = -0.03
    g.hold("LMB")
    g.run(0.8)
    local n = seen(g, "tv_beam")
    check(n >= 6 and n <= 12, n .. " pieces of the beam")
    local far, close = 0, 99
    for h, o in pairs(g.objects) do
        if g.visible[h] ~= false and o.model:find("tv_beam") then far, close = math.max(far, o.pos[2]), math.min(close, o.pos[2]) check(math.abs(o.pos[1]) < 1.2, "it goes past") end
    end
    check(close < 11.5 and far > 28 and far < 34, "from where to where: " .. close .. " " .. far)
    check(g.others.a.hp < 330 and g.others.a.limp, "nobody is burnt: " .. g.others.a.hp)
    check(g.others.b.hp == 200, "somebody beside it is burnt")
    check(len(g.others.wreck.vel) > 0.5, "the other car is not pushed")
    check(g.heard("telvar/burn") >= 1 and #g.playing > 0, "how it sounds")
    g.release("LMB")
    g.run(0.1)
    check(seen(g, "tv_beam") == 0, "it goes on")
    g.run(1)
    check(things(g) == 27, "something stays: " .. things(g))
    fine(g)
end)

test("the beam goes where he looks but not backwards, and its strength runs out", function()
    local g = inside(nil, { energy = true })
    g.yaw = -0.6
    g.hold("LMB")
    g.run(0.4)
    local far, east = 0, 0
    for h, o in pairs(g.objects) do if g.visible[h] ~= false and o.model:find("tv_beam") then far, east = math.max(far, o.pos[2]), math.max(east, o.pos[1]) end end
    check(east > 20 and far > 30, "not where he looks: " .. east .. " " .. far)
    g.yaw = math.pi
    g.run(0.3)
    far = 0
    for h, o in pairs(g.objects) do if g.visible[h] ~= false and o.model:find("tv_beam") then far = math.max(far, o.pos[2]) check(o.pos[2] > 8, "it goes backwards") end end
    check(far > 45, "not straight ahead then")
    g.yaw = 0
    local ends = false
    for _ = 1, 100 do
        g.run(0.1)
        if seen(g, "tv_beam") == 0 then ends = true break end
    end
    check(ends and g.time > 6, "it never ends")
    check(g.others.car.hp == nil or g.others.car.hp == 1000, "his own vehicle is burnt")
    fine(g)
end)

test("E again: he stands beside it, whole, and the vehicle is as it was", function()
    local g = inside()
    g.hold("W")
    g.run(1.5)
    g.release("W")
    local v = len(g.others.car.vel)
    g.press("E")
    g.run(0.15)
    check(g.inside == nil, "he is still in it")
    check(math.abs(g.pos[1] - g.others.car.pos[1]) > 1.2 and math.abs(g.pos[3] - 1) < 0.3, "he is not beside it")
    check(len(g.others.car.vel) > v * 0.8, "the vehicle stops at once")
    local c = g.others.car
    check(g.invincible.car == false and c.strong == false and c.hard_tyres == false and c.no_dents == false, "it is not as it was")
    check((g.proofs[ME] or 0) == 0, "nothing hurts him still")
    check(fastened(g) == 0, "copper stays on it")
    g.run(1.5)
    check(body(g) == 33 and things(g) == 0, "he is not whole: " .. body(g) .. ", things " .. things(g))
    local head = where(g, "tv_head")
    check(math.abs(head[1] - g.pos[1]) < 0.3 and math.abs(head[2] - g.pos[2]) < 0.4, "his head is somewhere else")
    check(g.heard("telvar/flow") == 1 and g.heard("telvar/out") == 1, "how it sounds")
    check(g.logged("in a vehicle for"), "nothing in the log")
    check(g.texts["Copper whip"] and g.texts["In a vehicle: jump"] and not g.texts["Beam"], "the list of the vehicle stays")
    g.press("LMB")
    g.run(0.2)
    check(seen(g, "tv_link") > 3, "no whip afterwards")
    fine(g)
end)

test("beside a wall he gets out on the other side", function()
    local g = inside({ boxes = { GROUND, { -4, 0, 0, -1.3, 20, 4 } } })
    g.press("E")
    g.run(0.15)
    check(g.pos[1] > 1.2, "he is in the wall: " .. g.pos[1])
    fine(g)
end)

test("a game that keeps him in his seat is asked to let him out; one that never does tells him", function()
    local g = inside({ sits_fast = true })
    g.press("E")
    g.run(2)
    check(g.inside == nil and body(g) == 33, "he stays in it")
    check(g.logged("asked to get out"), "nothing in the log")
    fine(g, "asked")
end)

test("whoever sits in it gets out before he is in", function()
    local g = game({ moves = true, others = { car = car(0, 7, { seats = { [-1] = "a" } }), a = person(0, 7, { riding = true, inside = "car" }) } })
    g.press("E")
    g.run(0.15)
    check(g.others.a.leaves, "they are not told to get out")
    g.run(1.55)
    check(g.inside == "car", "he is not in it")
    check(g.others.car.seats[-1] == ME, "somebody else has the wheel")
    check(math.abs(g.others.a.pos[1]) > 1.2 or g.others.a.leaves, "they are still in it")
    fine(g)
end)

test("a vehicle that lets nobody in: he is himself again beside it, and is told", function()
    local g = game({ locked = true, moves = true, others = { car = car(0, 7) } })
    g.press("E")
    g.run(1.2)
    check(body(g) == 0, "his body is to be seen in it: " .. body(g))
    g.run(0.9)
    check(said(g, "does not let him in"), "he is not told")
    g.run(1)
    check(g.inside == nil and body(g) == 33 and fastened(g) == 0 and things(g) == 0, "he is not whole")
    check(not g.others.car.strong, "it is not as it was")
    check(g.logged("does not put the player"), "nothing in the log")
    fine(g)
end)

test("the vehicle vanishes, or the game lets him out: he stands there whole", function()
    for _, how in ipairs({ "gone", "flows", "out" }) do
        local g
        if how == "flows" then
            g = game({ moves = true, others = { car = car(0, 7) } })
            g.press("E")
            g.run(0.3)
        else
            g = inside()
        end
        if how == "out" then g.get_out() else g.others.car, g.inside, g.riding = nil, nil, false end
        g.run(1.6)
        check(body(g) == 33 and things(g) == 0, how .. ": " .. body(g) .. " of him, things " .. things(g))
        check((g.proofs[ME] or 0) == 0, how .. ": nothing hurts him still")
        if how == "out" then check(g.others.car.strong == false, "it is not as it was") end
        fine(g, how)
    end
end)

test("in a vehicle already, E makes it his; without a vehicle he says so", function()
    local g = game({ moves = true, others = { car = car(0, 7) } })
    g.others.car.seats, g.inside, g.riding = { [-1] = ME }, "car", true
    g.run(0.5)
    check(body(g) == 0, "his body sits in it")
    g.press("LMB")
    g.run(0.2)
    check(things(g) == 0 and g.heard("telvar/whip") == 0, "a whip in a vehicle")
    g.press("E")
    g.run(1.6)
    check(fastened(g) == 27 and g.others.car.strong, "it does not become his")
    fine(g, "sits")
    g = game()
    g.press("E")
    g.run(0.1)
    check(said(g, "Look at a vehicle"), "he is not told")
    check(body(g) == 33, "he goes apart for nothing")
    g = game({ others = { car = car(0, 26) } })
    g.press("E")
    g.run(1.5)
    check(g.inside == nil, "as far as that")
    fine(g, "none")
end)

test("a motorcycle has room for less, and it all stays on it", function()
    local g = inside({ skin = false, others = { car = car(0, 7, { model = "bike" }) }, reach = { bike = { { -0.35, -1.1, -0.5 }, { 0.35, 1.1, 0.6 } } } })
    g.run(0.5)
    check(count(g, PLATES) == 9, count(g, PLATES) .. " plates")
    for _, o in pairs(g.objects) do if o.on == "car" then check(math.abs(g.fastened(o)[1] - g.others.car.pos[1]) < 0.5, "one is beside it") end end
    local _, _, face = where(g, "tv_grille")
    g.hold("LMB")
    g.run(0.1)
    local low = { 0, 99, 0 }
    for h, o in pairs(g.objects) do if g.visible[h] ~= false and o.model:find("tv_beam") and o.pos[2] < low[2] then low = o.pos end end
    near(low[3], g.fastened(face)[3], 0.12, "how high the beam comes out") -- not from the middle of the bike
    g.run(1)
    check(len(g.others.car.vel) < 0.5, "he throws his own bike: " .. len(g.others.car.vel))
    fine(g)
end)

test("again and again: no plate, no scrap and no link is lost", function()
    local g = game({ moves = true, others = { car = car(0, 7) } })
    for turn = 1, 4 do
        g.others.car.pos, g.others.car.vel = { g.pos[1], g.pos[2] + 7, 0.7 }, { 0, 0, 0 }
        g.press("E")
        g.run(1.7)
        check(g.inside == "car" and count(g, PLATES) == 27, turn .. ": " .. count(g, PLATES) .. " plates")
        g.press("E")
        g.run(1.2)
        g.hold("RMB")
        g.run(0.7)
        check(seen(g, "tv_scrap") == 14 and seen(g, "tv_sheet_c") == 7, turn .. ": the shield")
        g.release("RMB")
        g.run(4)
    end
    fine(g)
end)

-- Horns and lights ------------------------------------------------------------------------------

test("G: every vehicle round about blinks and blows its horn, and is as before afterwards", function()
    local others = { far = car(0, 80), a = person(0, 9) }
    for i = 1, 9 do others["c" .. i] = car(5 * i - 25, 12 + 3 * i) end
    local g = game({ others = others })
    g.press("G")
    g.run(0.8)
    local on, off = 0, 0
    for i = 1, 9 do check(g.others["c" .. i].switches and g.others["c" .. i].switches >= 1, i .. " does not blink") end
    for _ = 1, 40 do
        g.run(0.05)
        if g.others.c1.beams and g.others.c1.lit and g.others.c1.blinks_l and g.others.c1.blinks_r then on = on + 1 elseif not g.others.c1.beams then off = off + 1 end
    end
    check(on > 12 and off > 12, "how it blinks: " .. on .. " " .. off)
    check(g.others.far.switches == nil, "as far as that")
    check(g.heard("telvar/horn") > 15 and g.heard("telvar/horn") < 45, "how often a horn is blown: " .. g.heard("telvar/horn"))
    check(g.logged("9 vehicles light up"), "nothing in the log")
    g.run(5)
    for i = 1, 9 do
        local c = g.others["c" .. i]
        check(c.beams == false and c.lit == false and c.blinks_l == false and c.blinks_r == false, i .. " is not as it was")
    end
    local n = g.heard("telvar/horn")
    g.run(1)
    check(g.heard("telvar/horn") == n, "the horns go on")
    fine(g)
    g = game()
    g.press("G")
    g.run(0.1)
    check(said(g, "No vehicle near"), "he is not told")
end)

test("a vehicle that vanishes while it blinks does no harm; it works out of a vehicle too", function()
    local g = game({ others = { car = car(0, 12), b = car(4, 14) } })
    g.press("G")
    g.run(1)
    g.others.b = nil
    g.run(6.5)
    check(g.others.car.beams == false, "it is not as it was")
    fine(g, "gone")
    g = inside({ others = { car = car(0, 7), b = car(6, 20) } })
    g.press("G")
    g.run(1)
    check(g.others.b.switches and g.others.b.switches > 1, "not out of a vehicle")
    check(g.inside == "car" and fastened(g) == 27, "he is thrown out")
    fine(g, "inside")
end)

-- What must never go wrong ----------------------------------------------------------------------

test("limp, getting in or in a vehicle of the game: whip and shield are gone, and he comes back", function()
    for _, state in ipairs({ "riding", "limp", "boarding" }) do
        for _, key in ipairs({ "LMB", "RMB" }) do
            local g = game({ others = { a = person(0, 4) } })
            g.hold(key)
            g.run(0.2)
            g[state] = true
            g.run(0.4)
            check(seen(g, "tv_link") == 0 and seen(g, "tv_sheet") == 0, state .. " " .. key .. ": it stays")
            if state == "riding" then check(body(g) == 0, "his body is in the car") end
            g.release(key)
            g[state] = nil
            g.run(2)
            check(body(g) == 33 and things(g) == 0 and (g.proofs[ME] or 0) == 0, state .. " " .. key .. ": he does not come back")
            fine(g, state .. " " .. key)
        end
    end
end)

for _, key in ipairs({ "LMB", "RMB", "E", "G" }) do
    test("human again, unloaded or dead in the middle of what " .. key .. " does: free, and nothing stays", function()
        for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
            for _, after in ipairs({ 0.25, 0.8, 1.9 }) do
                local g = game({ moves = true, others = { a = person(1, 5), car = car(0, 9) } })
                g.hold(key)
                g.run(after)
                if how == "T" then g.press("T", 0.7) g.run(1)
                elseif how == "unload" then g.unload()
                elseif how == "dead" then g.hp = 0 g.run(0.3)
                else g.events["vise.mods.restore_all"]() g.run(0.1) end
                local why = key .. " " .. how .. " " .. after
                check(not g.frozen and g.solid and human(g), why .. ": he is held or hidden")
                check(H.pieces(g, "tv_") == 0, why .. ": " .. H.pieces(g, "tv_") .. " pieces are left")
                check((g.proofs[ME] or 0) == 0, why .. ": nothing hurts the human")
                local c = g.others.car
                check(not g.invincible.car and not c.strong and not c.hard_tyres and not c.no_dents, why .. ": the vehicle is not as it was")
                check(not c.beams and not c.lit and not c.blinks_l and not c.blinks_r, why .. ": its lights stay on")
                fine(g, why)
            end
        end
    end)
end

test("the beam ends with him", function()
    for _, how in ipairs({ "T", "unload", "dead", "out" }) do
        local g = inside()
        g.hold("LMB")
        g.run(0.4)
        check(seen(g, "tv_beam") > 5, "no beam")
        if how == "T" then g.press("T", 0.7) g.run(1) elseif how == "unload" then g.unload() elseif how == "dead" then g.hp = 0 g.run(0.3) else g.press("E") g.run(0.3) end
        check(seen(g, "tv_beam") == 0, how .. ": it stays")
        check(not g.others.car.strong and fastened(g) == 0, how .. ": the vehicle is not as it was")
        if how == "T" then check(g.inside == "car" and human(g), "the human does not sit where he was") end
        fine(g, how)
    end
end)

test("he died in the middle of the beam: as TELVAR again he has all of it, and it waits for the key", function()
    local g = inside()
    g.hold("LMB")
    g.run(0.4)
    g.hp = 0
    g.run(0.5)
    g.release("LMB")
    check(human(g), "he is no human")
    g.get_out()
    g.hp = 200
    g.run(2)
    into(g, "TELVAR")
    g.run(6)
    g.others.car.pos = { g.pos[1], g.pos[2] + 7, 0.7 }
    g.press("E")
    g.run(1.8)
    check(g.inside == "car" and seen(g, "tv_beam") == 0, "it goes on")
    g.pitch = 0.25
    g.hold("LMB")
    g.run(0.5)
    check(seen(g, "tv_beam") == 15, "some of it is lost: " .. seen(g, "tv_beam"))
    fine(g)
end)

test("unloaded while he is still being made: nothing stays", function()
    for _, after in ipairs({ 0.2, 0.5, 0.8, 1.1, 1.4 }) do
        local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND }, stored = { settings = { morph = "Long" } } })
        into(g, "TELVAR")
        for _ = 1, 400 do if require("@/change").running() then break end g.run(1 / 30) end
        g.run(after)
        g.unload()
        check(H.pieces(g, "tv_") == 0 and human(g), after .. ": " .. H.pieces(g, "tv_") .. " pieces are left")
    end
    -- Something the game has made and the mod has not seen yet.
    for _, model in ipairs({ "tv_chip", "tv_foot", "tv_sheet" }) do
        local after = model
        local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND }, stored = { settings = { morph = "Long" } } })
        into(g, "TELVAR")
        local found = false
        for _ = 1, 900 do
            for _, c in ipairs(g.coming) do found = found or c.model:sub(1, #model) == model end
            if found then break end
            g.run(1 / 30)
        end
        check(found, model .. " is never asked for")
        g.arrive(100)
        g.unload()
        check(H.pieces(g, "tv_") == 0 and human(g), after .. ": " .. H.pieces(g, "tv_") .. " pieces are left")
        fine(g, after .. "")
    end
end)

test("without the models of his things nothing fails", function()
    local g = game({ others = { a = person(0, 4), car = car(0, 9) }, moves = true })
    fine(g)
    local list = H.pieces(g, "tv_")
    check(list >= 33, "his models")
    for _, lacks in ipairs({ "tv_link", "tv_sheet", "tv_beam" }) do
        g = start({ models = true, lacks = lacks, bones = "fine", fps = 30, moves = true, boxes = { GROUND }, others = { a = person(0, 4), car = car(0, 9) }, stored = { settings = { morph = "Off" } } })
        into(g, "TELVAR")
        g.run(6)
        check(not human(g), lacks .. ": no TELVAR")
        for _, key in ipairs({ "LMB", "RMB", "G", "E", "LMB", "SPACE", "E" }) do g.hold(key) g.run(1.2) g.release(key) g.run(0.6) end
        fine(g, lacks)
    end
end)

test("the entrance: squares come out of the ground and weave him from the feet up, while the shell opens", function()
    for _, how in ipairs({ "Long", "Short", "Off" }) do
        local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND }, stored = { settings = { morph = how } } })
        into(g, "TELVAR")
        local first, foot, head, chips, open = nil, nil, nil, 0, 0
        for _ = 1, 400 do
            g.run(1 / 30)
            if g.heard("telvar/enter") > 0 and not first then first = g.time end
            if first then
                chips = math.max(chips, seen(g, "tv_chip"))
                local f, h, l = where(g, "tv_foot"), where(g, "tv_head"), where(g, "tv_lid")
                if f and h and l then
                    if not foot and len(sub(f, { f[1] < 0 and -0.12 or 0.12, 0, 0.08 })) < 0.25 then foot = g.time - first end
                    if not head and h[3] > 1.6 and math.abs(h[1]) < 0.12 and math.abs(h[2]) < 0.2 then head = g.time - first end
                    if head then
                        local _, rot = where(g, "tv_lid")
                        open = math.max(open, math.abs(rot[1]))
                    end
                end
                if g.time - first > 2 then break end
            end
        end
        check(first and foot and head, how .. ": he does not come together")
        check(foot < head - 0.25 and head > 0.5 and head < 1.2, how .. ": feet after " .. foot .. ", head after " .. head)
        check(chips > 5, how .. ": no squares")
        check(open > 1, how .. ": his face stays shut")
        g.run(1)
        check(body(g) == 33 and H.pieces(g, "tv_plate", true) == 0, how .. ": the shell stays, or he is not whole: " .. body(g))
        fine(g, how)
    end
end)

for _, fps in ipairs({ 10, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, moves = true, others = { a = person(0, 4), car = car(0, 40) } })
        g.press("LMB")
        g.run(0.7)
        near(200 - g.others.a.hp, 68, 3, "the whip")
        g.others.a.pos, g.others.a.vel = { 60, 0, 1 }, { 0, 0, 0 }
        g.hold("RMB")
        g.run(1)
        check(seen(g, "tv_scrap") == 14, "the shield")
        g.release("RMB")
        g.run(1.5)
        g.others.car.pos = { 0, 7, 0.7 }
        g.press("E")
        g.run(1.8)
        check(g.inside == "car" and fastened(g) == 27, "the vehicle")
        g.hold("W")
        g.run(2)
        near(len(g.others.car.vel), 31, 2, "how fast it is")
        g.press("SPACE")
        local high = 0
        for _ = 1, 20 do g.run(0.1) high = math.max(high, g.others.car.pos[3]) end
        near(high - 0.7, 3.7, 1.0, "how high it jumps")
        g.release("W")
        g.press("E")
        g.run(1.5)
        check(body(g) == 33, "he is not whole")
        fine(g, fps .. "")
    end)
end

H.finish()
