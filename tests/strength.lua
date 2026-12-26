-- TOKMAR's powers in the made-up game: what they hit, how far it flies, and that nothing stays behind.
-- Run from the project folder: nvim -l tests/strength.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local ROAD = { "tk_slab", "tk_crack", "tk_stone" }

local function might() return require("@/aliens/tokmar_powers") end

-- The player as TOKMAR, looking north from the middle of the map. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    if opts.moves == nil then opts.moves = true end
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    g.press("T")
    g.press("RIGHT")
    g.press("ENTER")
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no TOKMAR")
    g.run(3) -- the pieces of road come after him
    g.shaken, g.puffs, g.shocks = {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200 }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end

local function road(g)
    local n = 0
    for _, k in ipairs(ROAD) do n = n + H.pieces(g, k, true) end
    return n
end
local function ball(g) return H.pieces(g, "tk_ball", true) end
local function places(g, model)
    local out = {}
    for h, o in pairs(g.objects) do if g.visible[h] and o.model:sub(1, #model) == model then table.insert(out, o.pos) end end
    return out
end

local function fine(g, why)
    local line = g.logged(" failed: ") or g.logged("tokmar.")
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function untouched(o) return o.hp == 200 and not o.limp and Gait.len(o.vel) == 0 end

-- He stands there as if nothing had been: free, solid, no clip, no pieces of road.
local function quiet(g, why)
    fine(g, why)
    check(road(g) == 0 and ball(g) == 0, why .. ": " .. road(g) + ball(g) .. " pieces are left")
    check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
    check(not g.frozen and g.solid, why .. ": he is held")
    for _, s in pairs(g.playing) do check(s.name ~= "tokmar/roll" or s.ends < g.time, why .. ": the roll is still heard") end
end

test("a punch throws a human about ten metres and a car about six, and hurts nobody behind him or out of reach", function()
    local g = game({ others = { a = person(0, 2), back = person(0, -2), far = person(0, 5), side = person(2.6, 1) } })
    g.press("LMB")
    g.run(0.03)
    check(g.runs(ME) and g.clips[ME].name == "tk_punch_r" and g.clips[ME].upper and untouched(g.others.a), "too early, or no clip")
    local top = 0
    g.run(3, function() top = math.max(top, g.others.a.pos[3]) end)
    local a = g.others.a
    check(a.limp and a.hp < 120 and a.hp > 60, "he is hurt by " .. 200 - a.hp)
    near(flat(a.pos, { 0, 2 }), 10, 2, "how far he flies")
    check(top > 2 and top < 4, "how high he flies: " .. top)
    for _, name in ipairs({ "back", "far", "side" }) do check(untouched(g.others[name]), name) end
    check(g.heard("tokmar/swing") == 1 and g.heard("tokmar/hit") == 1 and #g.shocks >= 1 and #g.shaken >= 1)
    quiet(g, "after a punch")
    g = game({ others = { v = car(0, 3.4) } })
    g.press("LMB")
    g.run(3)
    near(flat(g.others.v.pos, { 0, 3.4 }), 6, 1.5, "how far a car slides")
    check(g.heard("tokmar/clang") == 1 and not g.exploded.v)
end)

test("left and right take turns, held down no faster than one in 0.36 s, and he turns to where he looks", function()
    local g = game()
    local names = {}
    g.yaw = 1.2
    g.hold("LMB")
    g.run(3, function()
        local c = g.clips[ME]
        if c and c.name ~= names[#names] then table.insert(names, c.name) end
    end)
    g.release("LMB")
    near(g.heading, 1.2, 1e-6, "he looks past it")
    check(names[1] == "tk_punch_r" and names[2] == "tk_punch_l" and names[3] == "tk_punch_r")
    local n = g.heard("tokmar/swing")
    check(n >= 7 and n <= 9, n .. " punches in 3 s")
    check(g.heard("tokmar/hit") == 0 and #g.shaken == 0, "something was hit in the empty air")
    g.run(1)
    quiet(g, "after many")
end)

test("a punch on a wall throws dust, and does not go through it", function()
    local g = game({ boxes = { H.GROUND, { -9, 1.6, 0, 9, 1.8, 6 } }, others = { a = person(0, 2.4) } })
    g.press("LMB")
    g.run(0.6)
    check(untouched(g.others.a) and g.heard("tokmar/hit") == 1 and #g.puffs >= 2)
    fine(g)
end)

test("he lifts the nearest car over his head, across his hands, and holds it there while he walks", function()
    local g = game({ others = { v = car(0.3, 3.2, { heading = 1.2 }), w = car(1.4, 4.4), a = person(0, 6) } })
    g.press("RMB")
    g.run(0.3)
    local v = g.others.v
    check(v.frozen and v.solid == false and not g.others.w.frozen, "the wrong car, or none")
    check(g.clips[ME].name == "tk_lift" and g.clips[ME].upper and g.heard("tokmar/lift") == 1)
    g.run(1)
    local function over(why)
        local under = v.pos[3] - 0.65 - (g.pos[3] - 1)
        check(under > 2.9 and under < 4.2, why .. ": its underside is " .. under .. " m up")
        check(flat(v.pos, g.pos) < 0.7, why .. ": it is not over him")
    end
    over("standing")
    -- Its long side lies across: a quarter turn from where he looks.
    near(math.abs(math.cos(v.rot[3] - g.heading)), 0, 0.02, "across")
    -- Never through him on the way up.
    g.hold("W")
    for _ = 1, 180 do
        g.run(1 / 30)
        over("walking")
        check(g.runs(ME) and g.time - g.clips[ME].at < 2.3, "his arms drop")
    end
    check(g.pos[2] > 25 and v.frozen, "he does not walk with it")
    fine(g)
end)

test("a lifted car goes round his head, not through it, and is turned the shorter way", function()
    for _, heading in ipairs({ -3, -1.4, 0, 0.8, 2.9 }) do
        local g = game({ others = { v = car(0, 3, { heading = heading }) }, fps = 60 })
        g.press("RMB")
        local last = heading
        g.run(1.2, function()
            local v = g.others.v
            if v.rot then
                check(math.abs(v.rot[3] - last) < 0.25 or math.abs(v.rot[3] - last) > 6, "it jumps round")
                last = v.rot[3]
                local up = v.pos[3] - 0.65
                check(up > 2.55 or flat(v.pos, g.pos) > 1.2, string.format("through his head at %.2f, %.2f m away", up, flat(v.pos, g.pos)))
            end
        end)
        check(math.abs(last - heading) < math.pi / 2 + 0.1, "it goes the long way round")
        fine(g)
    end
end)

test("pressed again he throws it where he looks: it hurts who is in its way, and breaks at the wall", function()
    local g = game({ boxes = { H.GROUND, { -9, 30, 0, 9, 30.4, 9 } }, others = { v = car(0, 3), a = person(0.2, 22), b = person(5, 15) } })
    g.press("RMB")
    g.run(1)
    check(g.others.v.frozen)
    g.press("RMB")
    g.run(0.05)
    check(g.clips[ME].name == "tk_hurl" and g.others.v.frozen, "too early")
    g.run(0.3)
    local v = g.others.v
    check(not v.frozen and v.solid and v.vel[2] > 18 and v.spin and v.passes, "it is not thrown")
    check(g.heard("tokmar/hurl") == 1)
    local a = g.others.a
    a.pos[2] = 28.6
    g.run(3)
    check(a.limp and a.hp < 200, "it flies past him")
    check(untouched(g.others.b))
    check(g.heard("tokmar/crash") == 1 and #g.shocks >= 2, "no crash: " .. g.heard("tokmar/crash"))
    check(g.time - v.passes > 1, "it goes through him for ever")
    quiet(g, "thrown")
    -- With the other button too.
    g = game({ others = { v = car(0, 3) } })
    g.press("RMB")
    g.run(1)
    g.press("LMB")
    g.run(0.5)
    check(not g.others.v.frozen and g.heard("tokmar/hurl") == 1 and g.heard("tokmar/swing") == 0)
    -- Somebody in its way where there is no wall for it to break at.
    g = game({ others = { v = car(0, 3), a = person(0.3, 26), b = person(4, 26) } })
    g.press("RMB")
    g.run(1)
    g.press("RMB")
    g.run(3)
    check(g.others.a.limp and g.others.a.hp < 100 and g.heard("tokmar/crash") == 0, "it flies through him")
    check(untouched(g.others.b) and g.time - g.others.v.passes > 2, "it goes through him for ever")
end)

test("he aims a thrown car: at the ground near by it comes down there, up it flies far", function()
    local far = {}
    for i, pitch in ipairs({ -0.35, 0, 0.35 }) do
        local g = game({ others = { v = car(0, 3) } })
        g.press("RMB")
        g.run(1)
        g.pitch = pitch
        g.press("RMB")
        local v, down = g.others.v, nil
        g.run(3.5, function() if not down and not v.frozen and v.pos[3] < 0.75 and v.vel[2] ~= 0 then down = v.pos[2] end end)
        far[i] = down or 0
    end
    check(far[1] > 5 and far[1] < 20 and far[2] > far[1] + 5 and far[3] > far[2] + 5, table.concat(far, ", "))
end)

test("no car, one that is too long, and one that is gone while he holds it", function()
    local g = game({ others = { a = person(0, 2) } })
    g.press("RMB")
    g.run(0.4)
    check(g.texts["No car near enough"] and not g.runs(ME) and untouched(g.others.a))
    g.others.v = car(0, 3)
    g.run(0.5)
    g.press("RMB")
    g.run(1)
    check(g.others.v.frozen, "the first try has cost him the second")
    g.others.v = nil
    g.run(0.2)
    g.press("LMB")
    g.run(0.5)
    check(g.heard("tokmar/swing") == 1, "his hands are not free")
    fine(g, "gone")
    g = game({ reach = { bus = { { -1.3, -6, -1.5 }, { 1.3, 6, 1.6 } } }, others = { v = car(0, 3, { model = "bus" }) } })
    g.press("RMB")
    g.run(0.6)
    check(g.texts["Too heavy, even for him"] and not g.others.v.frozen and g.others.v.solid ~= false)
    -- No answer about its size: it is taken for a car like others.
    g = game({ reach = { odd = false }, others = { v = car(0, 3, { model = "odd" }) } })
    g.press("RMB")
    g.run(1.5)
    check(g.others.v.frozen and g.others.v.pos[3] > 3.4 and g.others.v.pos[3] < 5)
    fine(g, "odd")
end)

test("the car goes back to the world whatever happens to him: limp, human again, dead, the mod unloaded", function()
    for why, how in pairs({
        limp = function(g) g.limp = true end,
        human = function(g) g.press("T", 0.7) end,
        dead = function(g) g.hp = 0 g.dead = true end,
        unload = function(g) g.unload() end,
        restore = function(g) g.events["vise.mods.restore_all"]() end,
    }) do
        local g = game({ others = { v = car(0, 3) } })
        g.press("RMB")
        g.run(1)
        check(g.others.v.frozen)
        how(g)
        if why ~= "unload" then g.run(0.5) end
        local v = g.others.v
        check(not v.frozen and v.solid, why .. ": the car hangs in the air")
        check(v.pos[2] > 0.1 or v.vel[2] > 0, why .. ": it falls on his head")
        fine(g, why)
    end
end)

test("the slam heaves the ground in rings up to 9 m: the near ones first, thrown up and outwards, once", function()
    local others = { out = person(11, 0), v = car(-4, 2) }
    for i = 1, 8 do others["p" .. i] = person((1.5 + i * 0.8) * math.cos(i / 8 * 6.283), 0.9 + (1.5 + i * 0.8) * math.sin(i / 8 * 6.283)) end
    local g = game({ others = others })
    g.press("E")
    check(g.clips[ME].name == "tk_slam" and not g.clips[ME].upper and g.frozen, "he does not stand")
    g.run(0.4)
    check(road(g) == 0 and untouched(g.others.p1), "before his fists are down")
    g.run(0.2)
    check(g.others.p1.limp and not g.others.p8.limp, "everywhere at once")
    local some = road(g)
    g.run(0.7)
    check(some > 0 and some < road(g) and road(g) >= 25, some .. ", then " .. road(g) .. " pieces")
    for i = 1, 8 do
        local o = g.others["p" .. i]
        check(o.limp and o.hp < 200 and o.hp > 90, i .. " has " .. o.hp)
        check(o.vel[1] * o.pos[1] + o.vel[2] * (o.pos[2] - 0.9) >= 0, "thrown inwards")
    end
    check(g.others.p1.hp < g.others.p8.hp, "the same everywhere")
    check(untouched(g.others.out) and g.others.v.pos[1] < -4.3 and not g.exploded.v)
    for _, p in ipairs(places(g, "tk_slab")) do check(flat(p, { 0, 0.9 }) < 8.5 and p[3] > -0.6 and p[3] < 1.2, "a slab at " .. p[3]) end
    local hp = g.others.p3.hp
    check(g.heard("tokmar/slam") == 1 and #g.shaken >= 1 and #g.puffs >= 10)
    g.run(1)
    check(not g.frozen and g.solid, "he is held for ever")
    check(g.others.p3.hp == hp, "hurt again")
    g.run(1.8)
    check(road(g) >= 20, "it does not lie there")
    g.run(3)
    quiet(g, "sunk")
end)

test("the slam: no pieces over an edge, in the water or in a wall's top; who is behind a wall or a floor up is safe", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 4, 0 }, { 3, -9, 0, 3.3, 9, 6 } }, others = { wall = person(5, 1), up = person(-3, 0, { pos = { -3, 0, 6 } }), near = person(-3, -1) } })
    g.press("E")
    g.run(1.2)
    for _, k in ipairs({ "tk_slab", "tk_crack" }) do
        for _, p in ipairs(places(g, k)) do check(p[2] < 4.01 and p[3] < 1.2, "in the air") end
    end
    check(untouched(g.others.wall) and untouched(g.others.up) and g.others.near.limp)
    fine(g)
    g = game({ water = { 3, 0.4 } })
    g.press("E")
    g.run(1.2)
    check(#places(g, "tk_slab") > 5)
    for _, p in ipairs(places(g, "tk_slab")) do check(p[2] < 3.01, "in the water") end
end)

test("he rolls: some 16 m a second, for five seconds, turning like a ball, and is carried with it", function()
    local g = game({ fps = 60 })
    g.press("G")
    check(g.clips[ME].name == "tk_curl" and ball(g) == 0 and g.frozen)
    g.run(0.4)
    check(ball(g) == 12 and H.pieces(g, "tk_shell", true) == 0 and H.pieces(g, "tk_head", true) == 0, "ball and body: " .. ball(g))
    check(g.solid == false and g.frozen and g.heard("tokmar/roll") == 1)
    g.run(1.6)
    local from, at = g.pos[2], g.time
    local turned, last = 0, {}
    g.run(1, function()
        local middle, n = { 0, 0, 0 }, 0
        for _, p in ipairs(places(g, "tk_ball")) do middle, n = Gait.add(middle, p), n + 1 end
        middle = { middle[1] / n, middle[2] / n, middle[3] / n }
        near(middle[3], 0.98, 0.02, "it is not on the ground")
        near(middle[2], g.pos[2], 0.6, "it is not where he is")
        -- Four of the six go round, the two at the sides stay where they are.
        for h, o in pairs(g.objects) do
            if o.model == "tk_ball" then
                local d = Gait.sub(o.pos, middle)
                near(Gait.len(d), 0.86, 0.01, "a piece is loose")
                if last[h] then turned = turned + math.acos(math.max(-1, math.min(1, Gait.dot(d, last[h]) / 0.86 ^ 2))) / 4 end
                last[h] = d
            end
        end
    end)
    local fast = (g.pos[2] - from) / (g.time - at)
    near(fast, 16.5, 1.2, "how fast")
    check(turned > fast / 0.95 * 0.9 and turned < fast / 0.95 * 1.05, "it turns " .. turned)
    near(g.pos[3], 1, 0.05, "he is not on the ground")
    g.run(2.6)
    check(ball(g) == 0 and H.pieces(g, "tk_shell", true) >= 1, "it never ends")
    check(g.pos[2] > 55 and g.pos[2] < 90, "he came " .. g.pos[2] .. " m")
    g.run(1.5)
    quiet(g, "unrolled")
end)

test("the ball goes where the keys point, seen from the camera, and only when the keys say so", function()
    for _, one in ipairs({ { "D", 1 }, { "A", -1 }, { "RIGHT", 1 }, { "LEFT", -1 } }) do
        local g = game()
        g.press("G")
        g.run(0.5)
        g.hold(one[1])
        g.run(2)
        check(g.pos[1] * one[2] > 12, one[1] .. " leads to " .. g.pos[1])
        fine(g)
    end
    local g = game()
    g.yaw = math.pi / 2 -- looks west
    g.run(0.1)
    g.press("G")
    g.run(1)
    g.hold("W")
    g.run(1)
    check(g.pos[1] < -14 and math.abs(g.pos[2]) < 2, "not where he looks")
    g.release("W")
    g.yaw = 0
    g.run(1)
    check(math.abs(g.pos[2]) < 3, "it turns with the camera although no key is held")
end)

test("the ball crushes who is in its way and pushes cars, each once in a while", function()
    local g = game({ others = { a = person(0.3, 14), b = person(-0.5, 24), v = car(0.4, 34), side = person(4, 14) } })
    g.press("G")
    g.run(1.1)
    check(g.others.a.limp or g.pos[2] < 13, "he rolls through him")
    g.run(1.5)
    for _, name in ipairs({ "a", "b" }) do
        local o = g.others[name]
        check(o.limp and o.hp < 100 and o.hp > 0, name .. " has " .. o.hp)
        check(flat(o.pos, { 0, name == "a" and 14 or 24 }) > 3, name .. " is not thrown")
    end
    check(untouched(g.others.side) and g.others.v.pos[2] > 36 and not g.exploded.v)
    check(g.heard("tokmar/hit") >= 2 and g.heard("tokmar/clang") >= 1)
    fine(g)
end)

test("the ball stops hard at a wall, soft on the second press, in deep water, and falls over an edge and rolls on", function()
    local g = game({ boxes = { H.GROUND, { -30, 20, 0, 30, 20.5, 9 } } })
    g.press("G")
    g.run(2.4)
    check(ball(g) == 0 and g.heard("tokmar/crash") == 1 and #g.shaken >= 1, "it goes on at the wall")
    check(g.pos[2] > 17.5 and g.pos[2] < 19.6, "he stopped at " .. g.pos[2])
    g.run(1)
    quiet(g, "at the wall")
    g = game()
    g.press("G")
    g.run(1.5)
    g.press("G")
    check(ball(g) == 0 and g.solid, "the second press does nothing")
    g.run(1)
    quiet(g, "second press")
    g = game({ water = { 18, 0.9 } })
    g.press("G")
    g.run(2)
    check(ball(g) == 0 and g.pos[2] > 17 and g.pos[2] < 21, "it rolls under water")
    g = game({ boxes = { { -500, -500, -10, 500, 15, 0 }, { -500, 15, -20, 500, 500, -6 } } })
    g.press("G")
    local lowest, falls = 0, 0
    g.run(2.9, function() if g.pos[3] < 0.5 and g.pos[3] > -4.5 then falls = falls + 1 end lowest = math.min(lowest, g.pos[3]) end)
    check(falls > 5 and ball(g) == 12, "it does not fall: " .. falls)
    near(lowest, -5, 0.05, "it lands")
    check(g.pos[2] > 30 and g.heard("tokmar/land") == 1, "it does not roll on")
    g.run(4)
    fine(g)
    check(ball(g) == 0 and not g.frozen)
end)

test("the ball rolls along a wall it meets at a slant, and is not in it", function()
    for _, fps in ipairs({ 23, 60 }) do
        local g = game({ fps = fps, boxes = { H.GROUND, { 3, -50, 0, 3.4, 300, 6 } } })
        g.yaw = -0.25
        g.run(0.1)
        g.press("G")
        local most = 0
        g.run(4, function() if ball(g) > 0 then most = math.max(most, g.pos[1]) end end)
        check(most > 1.5 and most < 2.15, fps .. ": its middle comes to " .. 3 - most .. " m from the wall")
        check(g.pos[2] > 35 and g.heard("tokmar/crash") == 0, fps .. ": it stops there")
        fine(g)
    end
end)

test("he leaps some six metres high and ten far, lands hard, and the ground shakes there", function()
    local g = game({ fps = 60, others = { a = person(1, 15), b = person(0, 30) } })
    g.hold("W")
    g.press("SPACE", 0.05)
    check(g.clips[ME].name == "tk_leap")
    local top, land = 0, nil
    g.run(2.2, function()
        top = math.max(top, g.pos[3] - 1)
        if land == nil and g.heard("tokmar/land") > 0 then land = g.pos[2] g.release("W") end
    end)
    check(top > 5 and top < 7.5, "he comes " .. top .. " m high")
    check(land and land > 12 and land < 20, "he lands at " .. tostring(land))
    check(g.heard("tokmar/leap") == 1, g.heard("tokmar/leap") .. " leaps")
    check(g.others.a.limp, "who stands there")
    check(untouched(g.others.b), "who stands far off")
    near(g.pos[3], 1, 0.02, "on the ground")
    check(road(g) > 10 and road(g) < 60, road(g) .. " pieces")
    g.run(6)
    quiet(g, "landed")
    -- Without a key: straight up and down again.
    g = game({ fps = 60 })
    g.press("SPACE", 0.05)
    g.run(2.2)
    check(flat(g.pos, { 0, 0 }) < 0.5 and g.heard("tokmar/land") == 1)
end)

test("a leap ends on a roof, under a ceiling and at a wall, never inside; and in deep water he swims", function()
    local g = game({ fps = 60, boxes = { H.GROUND, { -9, 8, 0, 9, 60, 3 } } })
    g.hold("W")
    g.press("SPACE", 0.05)
    g.run(2.2, function() if g.pos[3] > 3.9 then g.release("W") end end)
    near(g.pos[3], 4, 0.05, "on the roof")
    g = game({ fps = 60, boxes = { H.GROUND, { -9, 4, 0, 9, 5, 20 } } })
    g.hold("W")
    g.press("SPACE", 0.05)
    g.run(1.9, function() check(g.pos[2] < 3.6, "in the wall: " .. g.pos[2]) end)
    g = game({ fps = 60, boxes = { H.GROUND, { -9, -9, 4, 9, 9, 5 } } })
    g.press("SPACE", 0.05)
    g.run(1.5, function() check(g.pos[3] < 3.4, "in the ceiling: " .. g.pos[3]) end)
    check(g.heard("tokmar/land") == 1 and g.pos[3] < 1.1, "he hangs there")
    g = game({ fps = 60, water = { 6, 1.6 } })
    g.hold("W")
    g.press("SPACE", 0.05)
    g.run(2.5, function() if not g.frozen and g.pos[2] > 8 then g.release("W") end end)
    check(not g.frozen and g.solid and g.heard("tokmar/land") == 0, "he lands on the ground of the sea")
end)

test("a long fall becomes one of his own and ends on his feet; a short one does not", function()
    local g = game({ fps = 60, gravity = true, boxes = { H.GROUND, { -5, -5, 0, 5, 5, 20 } }, pos = { 0, 0, 21 } })
    g.hold("W")
    g.run(0.1)
    g.pos = { 0, 6, 21 }
    g.run(3)
    g.release("W")
    check(g.heard("tokmar/land") == 1 and not g.limp and g.hp == 200, "he falls like a human")
    near(g.pos[3], 1, 0.05)
    g.run(6)
    quiet(g, "after the fall")
    g = game({ fps = 60, gravity = true, boxes = { H.GROUND, { -5, -5, 0, 5, 5, 1.5 } }, pos = { 0, 0, 2.5 } })
    g.pos = { 0, 6, 2.5 }
    g.run(2)
    check(g.heard("tokmar/land") == 0)
end)

test("four fifths of every blow are given back, in the same frame; a deadly one is deadly", function()
    local g = game()
    g.hp = 150
    g.run(1 / 30)
    check(g.hp == 190, "he has " .. g.hp)
    g.run(1)
    check(g.hp == 190, "it goes on: " .. g.hp)
    for _ = 1, 5 do
        g.hp = g.hp - 10
        g.run(1 / 30)
    end
    check(g.hp == 180, "five small ones: " .. g.hp)
    g.hp = 195 -- something has healed him
    g.run(1 / 30)
    check(g.hp == 195)
    g.hp, g.dead = 0, true
    g.run(1)
    check(g.hp == 0, "back from the dead")
    fine(g)
    -- As a human all of it counts, and nothing is given back for what he lost before.
    g = game()
    g.press("T", 0.7)
    g.run(1)
    g.hp = 100
    g.run(1)
    check(g.hp == 100)
    g.press("T")
    g.press("ENTER")
    g.run(4)
    check(g.visible[ME] == false and g.hp == 100, "he has " .. g.hp)
end)

test("the game's own jump is his while he is on foot, and the driver's own in a vehicle", function()
    local g = game()
    local jump = vise.joaat("INPUT_JUMP")
    g.run(0.1)
    check(g.stopped[jump] and g.stopped[jump] > g.time - 0.05)
    g.riding = true
    g.run(0.5)
    check(g.stopped[jump] < g.time - 0.3, "no handbrake")
    for _, key in ipairs({ "LMB", "RMB", "E", "G", "SPACE" }) do
        g.press(key)
        g.run(0.6)
        check(not g.frozen and not g.runs(ME) and road(g) == 0 and ball(g) == 0, key .. " in a vehicle")
    end
    fine(g)
end)

test("limp, in the air and in the water he does nothing that needs his feet; what he was doing ends", function()
    for _, state in ipairs({ "limp", "air", "swims" }) do
        local g = game()
        g[state] = true
        for _, key in ipairs({ "E", "G", "SPACE", state == "limp" and "LMB" or nil }) do
            g.press(key)
            check(not g.runs(ME) and not g.frozen and g.clips[ME] == nil, state .. ": he begins with " .. key)
            g.run(0.7)
            check(ball(g) == 0 and road(g) == 0 and not g.frozen and g.heard("tokmar/leap") == 0, state .. ": " .. key)
        end
        fine(g, state)
    end
    for _, key in ipairs({ "E", "G", "SPACE", "RMB" }) do
        local g = game({ others = { v = car(0, 3) } })
        g.press(key)
        g.run(0.35)
        g.limp = true
        g.run(0.1)
        check(not g.frozen and g.solid and ball(g) == 0, key .. ": limp, but held")
        check(not g.others.v.frozen)
        g.limp = false
        g.run(7)
        quiet(g, key)
    end
end)

for _, key in ipairs({ "LMB", "RMB", "E", "G", "SPACE" }) do
    test("human again or unloaded in the middle of what " .. key .. " does: he is free, nothing stays", function()
        for _, late in ipairs({ 0.05, 0.45, 0.9 }) do
            for _, how in ipairs({ "T", "unload", "restore" }) do
                local g = game({ others = { v = car(0, 3), a = person(1.5, 2) } })
                g.press(key)
                g.run(late)
                if how == "T" then
                    g.press("T", 0.7)
                    g.run(1)
                elseif how == "unload" then
                    g.unload()
                else
                    g.events["vise.mods.restore_all"]()
                    g.run(0.1)
                end
                local why = key .. " " .. late .. " " .. how
                check(not g.frozen and g.solid and g.visible[ME] ~= false, why .. ": he is held or hidden")
                check(H.pieces(g, "tk_") == 0, why .. ": pieces are left")
                check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
                check(not g.others.v.frozen and g.others.v.solid ~= false, why .. ": the car")
                check(g.cams == 0 and not g.filmed, why .. ": the camera")
                fine(g, why)
            end
        end
    end)
end

test("unloaded when pieces of road have come that he has not seen yet: they go too", function()
    for late = 0, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 5, stored = { settings = { morph = "Off" } } })
        g.press("T")
        g.press("RIGHT")
        g.press("ENTER")
        for _ = 1, 300 do
            g.run(1 / 30)
            if g.visible[ME] == false then break end
        end
        g.run((1 + late * 3) / 30)
        g.arrive(99)
        g.unload()
        check(H.pieces(g, "tk_") == 0, late .. ": " .. H.pieces(g, "tk_") .. " are left")
    end
end)

test("the camera stands further back than the game's, higher with a car, nearer at a wall, and goes with him", function()
    local g = game({ others = { v = car(0, 3) } })
    local function back() return flat(g.cam, g.pos), g.cam[3] - g.pos[3] end
    local far, high = back()
    check(g.filmed and g.cams == 1)
    near(far, 7.4, 0.1, "far")
    near(high, 2.4, 0.1, "high")
    near(g.cam_rot[2], g.yaw, 1e-6)
    g.yaw, g.pitch = 1, -0.3
    g.run(0.1)
    near(g.cam_rot[2], 1, 1e-6, "it does not turn at once")
    near(g.cam_rot[1], -0.3, 1e-6)
    check(g.cam[3] - g.pos[3] > 4, "it does not come up when he looks down")
    g.yaw, g.pitch = 0, 0
    g.press("RMB")
    g.run(2)
    far, high = back()
    check(far > 9 and high > 4, "it is in the car")
    -- A wall behind him.
    g = game({ boxes = { H.GROUND, { -9, -4, 0, 9, -3.6, 9 } } })
    check(g.cam[2] > -3.4 and g.cam[2] < -2.6, "in or behind the wall: " .. g.cam[2])
    g = game({ boxes = { H.GROUND, { -9, -9, 3, 9, 9, 3.4 } } })
    check(g.cam[3] < 2.8, "over the ceiling")
    -- Human again the game's own is back; and so in a vehicle.
    g = game()
    g.riding = true
    g.run(0.2)
    check(g.cams == 0 and not g.filmed)
    g.riding = false
    g.run(0.2)
    check(g.cams == 1)
    g.press("T", 0.7)
    g.run(1)
    check(g.cams == 0 and not g.filmed, "it stays")
end)

test("what he looks at is what the far camera sees in the middle", function()
    -- From the far camera, lower and further back, this one is in the middle; from the game's own he would not be.
    local g = game({ others = { v = car(0, 3) } })
    g.press("RMB")
    g.run(2)
    g.pitch = -0.25
    g.run(1)
    local eye = { g.cam[1], g.cam[2], g.cam[3] }
    local _, dir = require("@/aim").look()
    local seen = require("@/aim").look()
    near(flat(seen, eye), 0, 0.01)
    near(seen[3], eye[3], 0.01)
    near(dir[3], math.sin(-0.25), 1e-6)
end)

test("the long change: the film goes over into the far camera without a jump, and he comes with both fists", function()
    local g = game({ fps = 60 }, { morph = "Always" })
    check(g.cams == 1)
    g = start({ models = true, bones = "fine", fps = 60, moves = true, stored = { settings = { morph = "Always" } } })
    g.press("T")
    g.press("RIGHT")
    g.press("ENTER")
    local last, jumps, made, entered = nil, 0, 0, false
    g.run(7, function()
        if g.cams == 1 and g.cam then
            if last and Gait.len(Gait.sub(g.cam, last)) > 1.0 then jumps = jumps + 1 end
            last = g.cam
        elseif last then
            made = made + 1
        end
        entered = entered or g.clips[ME] and g.clips[ME].name == "tk_enter"
    end)
    check(entered and g.heard("tokmar/enter") == 1 and g.heard("tokmar/land") == 1, "he does not come")
    check(jumps == 0 and made == 0, jumps .. " jumps, without a camera " .. made)
    check(#g.puffs >= 10 and not g.frozen)
    fine(g)
end)

test("the short change: he shakes the ground as soon as he is there", function()
    local g = start({ models = true, bones = "fine", fps = 60, stored = { settings = { morph = "Short" } } })
    g.press("T")
    g.press("RIGHT")
    g.press("ENTER")
    local there, shook = nil, nil
    g.run(5, function()
        if H.pieces(g, "tk_shell", true) > 0 then there = there or g.time end
        if g.heard("tokmar/land") > 0 then shook = shook or g.time end
    end)
    check(there and shook and shook - there < 0.2, "after " .. tostring(shook and there and shook - there))
    fine(g)
end)

test("limp he lies on the ground that is there, not a metre under his middle; and he comes back with his fists down", function()
    local g = game({ others = { v = car(0, 3) } })
    g.limp, g.pos = true, { 0, 0, -0.4 } -- somebody who lies has the middle low
    g.run(0.3)
    local hips = places(g, "tk_hips")
    check(#hips > 0 and hips[1][3] > 0.2, "his hips are at " .. (hips[1] and hips[1][3] or "nowhere"))
    g.limp, g.pos = false, { 0, 0, 1 }
    g.run(0.5)
    g.press("RMB")
    g.run(1)
    g.press("T", 0.7)
    g.run(0.5)
    check(g.visible[ME] ~= false)
    g.press("T")
    g.press("ENTER")
    for _ = 1, 200 do
        if H.pieces(g, "tk_fist", true) == 2 then break end
        g.run(1 / 30)
    end
    local first = places(g, "tk_fist_l")[1]
    g.run(1)
    near(Gait.len(Gait.sub(first, places(g, "tk_fist_l")[1])), 0, 0.05, "how far the left fist was from its place")
end)

test("he walks on his knuckles, heavily: dust and a sound at every step, and his powers are on the screen", function()
    local g = game()
    g.hold("W")
    g.run(3)
    g.release("W")
    local n = g.heard("tokmar/step")
    check(n >= 4 and n <= 18 and #g.puffs >= n, n .. " steps")
    for _, name in ipairs({ "Punch", "Lift, throw", "Ground slam", "Shell roll", "Leap" }) do check(g.texts[name], "no " .. name .. " on the screen") end
    g.press("E")
    g.run(1.5)
    check(g.texts["4 s"] or g.texts["5 s"])
    g.press("E")
    g.run(1)
    check(g.heard("tokmar/slam") == 1, "again at once")
    -- He comes back rested.
    g.press("T", 0.7)
    g.run(0.5)
    g.press("T")
    g.press("ENTER")
    g.run(2)
    check(g.visible[ME] == false)
    g.press("E")
    g.run(1)
    check(g.heard("tokmar/slam") == 2, "he still waits")
    -- As soon as he can go again no clip holds his legs.
    g.hold("W")
    g.run(1.5, function() check(g.frozen or not g.runs(ME) or g.clips[ME].upper, "he slides over the ground in " .. (g.clips[ME] and g.clips[ME].name or "")) end)
end)

for _, fps in ipairs({ 8, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, others = { a = person(0, 2) } })
        g.press("LMB", 0.13)
        g.run(3)
        near(flat(g.others.a.pos, { 0, 2 }), 10, 2.5, fps .. ": the punch")
        g.press("SPACE", 0.13)
        local top = 0
        g.run(2.5, function() top = math.max(top, g.pos[3] - 1) end)
        check(top > 4.3 and top < 7.5 and math.abs(g.pos[3] - 1) < 0.05, fps .. ": the leap " .. top)
        g.press("G", 0.13)
        g.run(4)
        check(g.pos[2] > 40 and g.pos[2] < 75, fps .. ": the roll " .. g.pos[2])
        g.run(8)
        quiet(g, fps .. " pictures a second")
    end)
end

test("without the pieces of road, without clips and without rays he still does what he can, and is never lost", function()
    for why, opts in pairs({ road = { lacks_object = "^tk_[sbc][lrat][aol][bncl]" }, clips = { clips = "none" }, rays = { no_rays = true }, sound = { no_sound = true }, camera = { no_camera = true } }) do
        opts.others = { a = person(0, 2), v = car(0.5, 5) }
        local g = game(opts)
        for _, key in ipairs({ "LMB", "E", "SPACE", "G", "RMB" }) do
            g.press(key)
            g.run(2.6)
        end
        g.run(7)
        check(not g.frozen and g.solid, why .. ": he is held")
        check(g.others.a.limp, why .. ": the punch does nothing")
        near(g.pos[3], 1, 0.1, why .. ": where he is")
        fine(g, why)
    end
end)

H.finish()
