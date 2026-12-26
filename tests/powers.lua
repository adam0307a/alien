-- KORZAN's powers in the made-up game: what they hit, what is seen of them, and that nothing stays behind.
-- Run from the project folder: nvim -l tests/powers.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local KINDS = { "spark", "jet", "ball", "wall", "crack", "splinters" }

local function fire() return require("@/aliens/korzan_powers") end

-- The player as KORZAN, looking north from the middle of the map. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    g.press("T")
    g.press("ENTER")
    for _ = 1, 40 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no KORZAN")
    g.run(2) -- his fire comes after him
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200 }, more or {}) end
local function car(x, y) return { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true } end

-- Pieces of fire in sight, of one kind or all.
local function seen(g, kind)
    local n = 0
    for _, k in ipairs(kind and { kind } or KINDS) do n = n + H.pieces(g, "kz_" .. k, true) end
    return n
end
local function places(g, model)
    local out = {}
    for h, o in pairs(g.objects) do if g.visible[h] and o.model:sub(1, #model) == model then table.insert(out, o.pos) end end
    return out
end

local function fine(g, why)
    local line = g.logged(" failed: ") or g.logged("korzan.")
    check(line == nil, (why or "") .. ": " .. tostring(line))
end

-- Whether somebody was hit: burns, is hurt, and flies.
local function hit(o) return o.burns ~= nil and o.hp < 200 and o.limp == true and Gait.len(o.vel) > 1 end
local function untouched(o) return o.burns == nil and o.hp == 200 and not o.limp and Gait.len(o.vel) == 0 end

local function quiet(g, why)
    fine(g, why)
    check(seen(g) == 0, why .. ": " .. seen(g) .. " flames are left")
    check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
    for _, s in pairs(g.playing) do check(s.name ~= "korzan/jet" or s.ends < g.time, why .. ": the jet is still heard") end
end

test("a fireball flies where he looks, bursts on somebody, and hurts those beside them, not those farther off", function()
    local g = game({ others = { a = person(0.2, 20), b = person(1.7, 20.5), c = person(6, 20), d = person(0, 30) } })
    g.press("LMB")
    g.run(0.05)
    check(g.runs(ME) and g.clips[ME].name == "kz_throw" and g.clips[ME].upper, "he does not throw")
    local flown, last = 0, nil
    for _ = 1, 40 do
        g.run(1 / 30)
        local balls = places(g, "kz_ball_heart")
        check(#balls <= 1 and #places(g, "kz_ball") == 2 * #balls, "more than one ball")
        if balls[1] then
            if last and last[2] > 0.8 then check(balls[1][2] > last[2], "it does not fly on") end
            last, flown = balls[1], flown + 1
            check(math.abs(balls[1][1]) < 0.8 and balls[1][3] > 0.5 and balls[1][3] < 2.6, "it flies somewhere else")
        end
    end
    check(flown > 8 and last[2] > 17, "it was seen in " .. flown .. " pictures")
    check(hit(g.others.a) and hit(g.others.b), "those who were hit")
    check(g.others.a.vel[3] > 0 and g.others.b.vel[1] > 0, "they fly the wrong way")
    check(g.others.a.hp < g.others.b.hp, "the one in the middle is hurt more")
    check(untouched(g.others.c) and untouched(g.others.d), "somebody farther off is hurt")
    check(g.heard("korzan/throw") == 1 and g.heard("korzan/blast") == 1 and #g.shocks >= 1, "sounds and people")
    g.run(1.5)
    quiet(g, "afterwards")
end)

test("a fireball bursts on a wall and does not reach through it", function()
    local g = game({ boxes = { H.GROUND, { -9, 12, 0, 9, 12.3, 6 } }, others = { a = person(0, 13), b = person(0.4, 11) } })
    g.press("LMB")
    g.run(1.5)
    check(g.heard("korzan/blast") == 1 and untouched(g.others.a) and hit(g.others.b))
    -- Nothing in the way: it goes out in the air, without a bang.
    g = game()
    g.pitch = 0.6
    g.press("LMB")
    g.run(3)
    check(g.heard("korzan/blast") == 0 and g.heard("korzan/throw") == 1)
    quiet(g, "into the sky")
end)

test("a fireball goes to somebody who stands about where he looks, the first of them, and bursts at the end of a long vehicle", function()
    local g = game({ others = { a = person(1.1, 20), b = person(1.2, 30) } })
    g.press("LMB")
    g.run(1.2)
    check(hit(g.others.a) and untouched(g.others.b), "it goes past")
    -- Not to somebody who is dead already.
    g = game({ others = { d = person(0, 8, { hp = 0 }), a = person(0, 14) } })
    g.press("LMB")
    g.run(1)
    check(hit(g.others.a) and g.others.d.burns == nil, "it stops at a dead one")
    -- At 8 pictures a second it flies 4 m from one to the next, past two of them.
    for i = 0, 9 do
        for _, names in ipairs({ { "a", "b" }, { "b", "a" } }) do
            local y = 10 + i * 0.5
            g = game({ fps = 8, others = { [names[1]] = person(0, y), [names[2]] = person(0, y + 3) } })
            g.press("LMB")
            g.run(1.2)
            check(hit(g.others[names[1]]) and untouched(g.others[names[2]]), "the one behind is hit")
        end
    end
    g = game({ others = { v = car(0, 20), a = person(1.9, 13), r = person(0.5, 20, { riding = true }) }, cars = { { -1.2, 13, 0, 1.2, 27, 3 } } })
    g.press("LMB")
    g.run(1.2)
    check(hit(g.others.a), "it flies into the vehicle")
    -- Who sits in a vehicle has it round them.
    g = game({ others = { v = car(0, 10), r = person(0, 10, { riding = true }) }, cars = { { -1, 8, 0, 1, 12, 1.6 } } })
    g.press("LMB")
    g.run(1.2)
    check(g.others.v.vel[2] > 0 and untouched(g.others.r), "the driver")
end)

test("a vehicle stands two fireballs and explodes with the third or fourth, once", function()
    local g = game({ others = { v = car(0, 15) }, cars = { { -1, 13, 0, 1, 17, 1.6 } } })
    g.pitch = -0.08
    for _ = 1, 2 do g.press("LMB") g.run(1) end
    check(g.heard("korzan/blast") == 2 and not g.exploded.v and g.others.v.burns == nil)
    for _ = 1, 8 do g.press("LMB") g.run(1) end
    check(g.exploded.v == 1, "it exploded " .. tostring(g.exploded.v) .. " times")
    fine(g)
end)

test("held down the balls follow each other, no faster than one in 0.45 s, and there are always enough of them", function()
    for _, fps in ipairs({ 8, 25, 60 }) do
        local g = game({ fps = fps })
        g.pitch = 0.3
        g.hold("LMB")
        g.run(5)
        g.release("LMB")
        local n = g.heard("korzan/throw")
        check(n >= 7 and n <= 11, fps .. " pictures a second: " .. n .. " balls in 5 s")
        check(seen(g, "ball") > 0)
        g.run(3)
        quiet(g, "after many")
    end
end)

test("the jet reaches 8 m, as long as the button is held, and people beside it stay cool", function()
    local g = game({ others = { near = person(0, 4), far = person(0.3, 7.6), away = person(0, 11), side = person(2.2, 6), close = person(1.35, 2), behind = person(0, -3) } })
    g.hold("RMB")
    g.run(1.2)
    check(g.runs(ME) and g.clips[ME].name == "kz_jet" and g.clips[ME].upper)
    for name, o in pairs(g.others) do
        local burns = name == "near" or name == "far"
        check((o.burns ~= nil) == burns and (o.hp < 200) == burns and not o.limp, name)
    end
    check(g.others.near.burns == 1, "set on fire again and again")
    check(seen(g, "spark") > 15 and seen(g, "jet") == 5, "only " .. seen(g) .. " flames")
    local most = 0
    for _, p in ipairs(places(g, "kz_")) do if p[2] > most then most = p[2] end end
    check(most > 6 and most < 11, "they reach " .. most .. " m")
    -- Two clips' time: he keeps his hands up, and it is heard all the time.
    for _ = 1, 160 do
        g.run(1 / 30)
        check(g.runs(ME) and g.time - g.clips[ME].at > 0.1, "his hands drop")
        local heard = false
        for _, s in pairs(g.playing) do heard = heard or s.name == "korzan/jet" and s.ends >= g.time - 0.05 end
        check(heard, "it is not heard")
    end
    check(#g.shocks < 60 and (g.handled[ME] or 0) == 0, "he is turned or moved")
    g.release("RMB")
    g.run(0.1)
    for _, s in pairs(g.playing) do check(s.name ~= "korzan/jet" or s.ends < g.time, "still heard") end
    check(g.heard("korzan/gutter") == 1)
    g.run(1)
    quiet(g, "let go")
    local hp = g.others.near.hp
    g.run(1)
    check(g.others.near.hp == hp)
end)

test("the jet stops at a wall, blows up a vehicle after a while, and he can walk with it", function()
    local g = game({ boxes = { H.GROUND, { -9, 5, 0, 9, 5.3, 6 } }, others = { a = person(0, 6.8) } })
    g.hold("RMB")
    g.run(1.5)
    check(untouched(g.others.a), "through the wall")
    for _, p in ipairs(places(g, "kz_spark")) do check(p[2] < 6.2, "a flame flies through the wall: " .. p[2]) end
    check(#places(g, "kz_jet") == 4)
    for _, p in ipairs(places(g, "kz_jet")) do check(p[2] < 4.5, "the jet goes through the wall") end
    g = game({ others = { v = car(0, 5) }, cars = { { -1, 3, 0, 1, 7, 1.6 } } })
    g.pitch = -0.15
    g.hold("RMB")
    g.run(1.5)
    check(not g.exploded.v)
    g.run(4)
    check(g.exploded.v == 1, "no explosion")
    g = game()
    g.hold("RMB")
    g.hold("W")
    g.run(2)
    near(g.pos[2], 10, 0.5, "he does not walk")
    check(seen(g) > 10)
    local most = 0
    for _ = 1, 30 do
        g.run(1 / 30)
        for _, p in ipairs(places(g, "kz_spark")) do most = math.max(most, p[2] - g.pos[2]) end
    end
    check(most > 7.5, "the flames stay behind him: " .. most)
    fine(g)
end)

test("he turns to where he looks once when a power begins, and not while he walks unless it is behind him", function()
    local turned
    local function counted(yaw, walks)
        local g = game()
        g.yaw, turned = yaw, 0
        if walks then g.hold("W") g.run(0.5) end
        local before, last = g.calls["ENTITY::SET_ENTITY_HEADING"] or 0, g.heading
        g.hold("RMB")
        g.run(1.5)
        return (g.calls["ENTITY::SET_ENTITY_HEADING"] or 0) - before, g.heading
    end
    local n, heading = counted(1.2)
    check(n == 1, "turned " .. n .. " times")
    near(heading, 1.2, 1e-6)
    check(counted(0.1) == 0, "for nothing")
    check(counted(1.2, true) == 0, "while he walks")
    check(counted(2.9, true) == 1, "it goes through his back")
end)

test("the ring spreads to 5 m, throws everybody outwards, and burns those who walk into it", function()
    local others = { out = person(9, 0), v = car(3, -3) }
    for i = 1, 8 do others["p" .. i] = person(3.2 * math.cos(i / 8 * 6.283), 3.2 * math.sin(i / 8 * 6.283)) end
    local g = game({ others = others })
    g.press("E")
    check(g.clips[ME].name == "kz_ring" and seen(g, "wall") == 0, "too early")
    g.run(0.45)
    local r = 0
    for _, p in ipairs(places(g, "kz_wall_a")) do r = math.max(r, math.sqrt(p[1] ^ 2 + p[2] ^ 2)) end
    check(r > 0.8 and r < 4.9, "it is " .. r .. " m wide already")
    g.run(1)
    for i = 1, 8 do
        local o = g.others["p" .. i]
        check(hit(o) and o.vel[1] * o.pos[1] + o.vel[2] * o.pos[2] > 0, "one inside is not thrown out")
        near(o.hp, 136, 1, "hurt more than once")
    end
    check(untouched(g.others.out) and g.others.v.vel[1] > 0 and not g.exploded.v)
    check(seen(g, "wall") == 36, seen(g, "wall") .. " pieces")
    for _, p in ipairs(places(g, "kz_wall")) do
        near(math.sqrt(p[1] ^ 2 + p[2] ^ 2), 5, 0.02, "the ring")
        near(p[3], 0.65, 0.08, "its height")
    end
    g.others.out.pos = { 5.2, 0, 1 }
    g.run(0.8)
    check(g.others.out.burns == 1 and g.others.out.hp < 200, "it does not burn")
    g.hold("W")
    g.run(0.5)
    for _, p in ipairs(places(g, "kz_wall_a")) do near(math.sqrt(p[1] ^ 2 + p[2] ^ 2), 5, 0.02, "it goes along with him") end
    g.release("W")
    g.run(2.5)
    quiet(g, "burnt down")
end)

test("the ring stands on the ground also where that is lower or higher", function()
    local g = game({ boxes = { { -500, -500, -10, 2, 500, 0 }, { 2, -500, -10, 500, 500, -0.6 }, { -500, -500, 0, -3, 500, 0.5 } } })
    g.press("E")
    g.run(1.3)
    check(seen(g, "wall") == 36)
    for _, p in ipairs(places(g, "kz_wall")) do near(p[3], 0.65 + (p[1] > 2 and -0.6 or p[1] < -3 and 0.5 or 0), 0.08, "at " .. p[1]) end
end)

test("the ring ends at walls and has gaps over an edge and in the water; people behind the wall are safe", function()
    local g = game({ boxes = { { -500, -3, -10, 500, 500, 0 }, { 2, -9, 0, 2.3, 9, 6 } }, others = { a = person(3.2, 0), b = person(-3, 0) } })
    g.press("E")
    g.run(1.3)
    check(untouched(g.others.a) and hit(g.others.b))
    for _, p in ipairs(places(g, "kz_wall")) do check(p[1] < 2 and p[2] > -3.05, "in the wall or in the air") end
    local n = seen(g, "wall")
    check(n >= 20 and n < 36, n .. " pieces")
    fine(g)
    g = game({ water = { 3, 0.4 } })
    g.press("E")
    g.run(1.3)
    for _, p in ipairs(places(g, "kz_wall")) do check(p[2] < 3, "it burns in the water") end
    check(seen(g, "wall") > 10 and #g.puffs > 2)
end)

test("the rift runs 12 m ahead, opens piece by piece, throws up who stands on it, and goes cold", function()
    local g = game({ others = { a = person(0.5, 3), b = person(-0.4, 8), c = person(0, 11.6), past = person(0, 15.5), side = person(3.5, 6), v = car(0.4, 6) } })
    g.press("G")
    check(g.clips[ME].name == "kz_slam" and not g.clips[ME].upper)
    g.run(0.38)
    check(seen(g) == 0 and untouched(g.others.a), "before his fists are down")
    g.run(0.27)
    local some = seen(g, "crack")
    check(some > 0 and some < 8, some .. " pieces at once")
    g.run(1.5)
    check(seen(g, "crack") == 10 and seen(g, "splinters") == 10, seen(g, "crack") .. " pieces")
    for _, name in ipairs({ "a", "b", "c" }) do
        local o = g.others[name]
        check(hit(o) and o.vel[3] > 4 and o.vel[2] > 2, name .. " is not thrown up")
        near(o.hp, 100, 1, name .. " is hurt more than once")
    end
    check(untouched(g.others.past) and untouched(g.others.side) and g.others.v.vel[3] > 2, "wrong ones")
    local far, wide = 0, 0
    for _, p in ipairs(places(g, "kz_crack")) do
        far, wide = math.max(far, p[2]), math.max(wide, math.abs(p[1]))
        near(p[3], 0.02, 0.03, "not on the ground")
    end
    check(far > 11 and far < 12.6 and wide < 0.3, "it runs " .. far .. " m")
    check(g.heard("korzan/slam") == 1 and #g.shaken >= 1)
    g.run(4.9)
    check(seen(g, "crack") < 10 and seen(g, "splinters") == 10, "it does not go cold")
    g.run(2.5)
    quiet(g, "closed")
end)

test("the rift follows the ground, and ends at a wall, at a drop and at the water, where it steams", function()
    local g = game({ boxes = { H.GROUND, { -9, 5, 0, 9, 9, 0.8 } } })
    g.press("G")
    g.run(1.5)
    check(seen(g, "crack") == 10)
    for _, p in ipairs(places(g, "kz_crack")) do near(p[3], (p[2] > 5 and p[2] < 9 and 0.8 or 0) + 0.02, 0.03, "at " .. p[2]) end
    for _, case in ipairs({ { boxes = { H.GROUND, { -9, 6, 0, 9, 6.3, 6 } } }, { boxes = { { -500, -500, -10, 500, 6, 0 } } }, { water = { 6, 0.3 } } }) do
        g = game(case)
        g.press("G")
        g.run(1.5)
        local n = seen(g, "crack")
        check(n >= 3 and n <= 5, n .. " pieces up to 6 m")
        if case.water then check(g.heard("korzan/hiss") == 1) end
        fine(g)
    end
end)

test("ring and rift need time until the next one, which the screen shows, and the rift needs ground", function()
    local g = game({ others = {} })
    g.press("G")
    g.run(1.5)
    check(g.texts["11 s"] or g.texts["10 s"], "no seconds on the screen")
    g.press("G")
    g.run(1)
    check(g.heard("korzan/slam") == 1)
    g.run(10)
    g.press("G")
    g.run(1)
    check(g.heard("korzan/slam") == 2, "never again")
    g.press("E")
    g.run(2)
    g.press("E")
    g.run(1)
    check(g.heard("korzan/ring") == 1)
    g.run(2.5)
    g.press("E")
    g.run(1)
    check(g.heard("korzan/ring") == 2)
    g = game()
    g.air = true
    g.press("G")
    g.run(1)
    check(g.heard("korzan/slam") == 0, "in the air")
end)

test("in the water his fire goes out with steam and no power works; on land it comes back after three seconds", function()
    local opts = { water = { 5, 0.9 }, others = { a = person(0, 30) } }
    local g = game(opts)
    check(H.pieces(g, "kz_flame", true) == 2 and H.pieces(g, "kz_mane", true) == 4)
    g.hold("RMB")
    g.hold("W")
    g.run(0.8)
    check(seen(g) > 5)
    g.run(0.9)
    g.release("W")
    check(g.pos[2] > 5 and fire().out(), "he burns in the water")
    check(H.pieces(g, "kz_flame", true) == 0 and H.pieces(g, "kz_mane", true) == 0 and H.pieces(g, "kz_core", true) == 0 and H.pieces(g, "kz_chest", true) > 2, "his own flames")
    check(#g.puffs >= 3 and g.heard("korzan/hiss") >= 1, "no steam")
    g.run(1)
    check(seen(g) == 0 and not g.runs(ME) and g.heard("korzan/gutter") == 0, "the jet goes on under water")
    for _, s in pairs(g.playing) do check(s.name ~= "korzan/jet" or s.ends < g.time, "the jet is still heard") end
    g.release("RMB")
    g.run(1)
    quiet(g, "under water")
    local before = #g.sounds
    for _, key in ipairs({ "LMB", "RMB", "E", "G" }) do
        g.press(key, 0.2)
        check(g.texts["The water has put out his fire"], key .. ": no word on the screen")
        g.run(1)
        check(seen(g) == 0 and not g.runs(ME), key .. " works in the water")
    end
    check(untouched(g.others.a))
    g.hold("S")
    g.run(1.2)
    g.release("S")
    check(g.pos[2] < 5 and fire().out(), "dry at once")
    g.run(3.5)
    check(not fire().out() and H.pieces(g, "kz_flame", true) == 2 and H.pieces(g, "kz_mane", true) == 4, "it does not come back")
    g.press("LMB")
    g.run(0.4)
    check(g.heard("korzan/throw") == 1)
    -- Up to the ankles does nothing.
    g = game({ water = { -100, 0.2 } })
    check(not fire().out())
end)

test("a fireball that falls into the water hisses and hurts nobody", function()
    local g = game({ water = { 8, 0.5 }, others = { a = person(0, 14) } })
    g.pitch = -0.16
    g.press("LMB")
    g.run(2)
    check(g.heard("korzan/hiss") == 1 and g.heard("korzan/blast") == 0 and untouched(g.others.a))
    quiet(g, "in the water")
end)

test("fire and explosions do not hurt him, whatever another mod says, and they do again as a human", function()
    local g = game()
    check(g.proofs[ME] == 6, "not safe from fire")
    g.proofs[ME] = 0
    g.run(0.6)
    check(g.proofs[ME] == 6, "only once")
    g.press("T", 0.7)
    g.run(1)
    check(g.visible[ME] ~= false and g.proofs[ME] == 0, "the human stays safe")
    check(not g.invincible[ME])
    -- He is not set on fire or hurt by his own: the made-up game would complain.
    g = game()
    for _, key in ipairs({ "E", "G", "LMB" }) do g.press(key) g.run(1.2) end
    fine(g)
end)

test("energy: endless as it comes; switched on it runs out, tells, and fills up again", function()
    local g = game()
    g.hold("RMB")
    g.run(15)
    check(seen(g) > 10, "it ends")
    g = game(nil, { energy = true })
    g.hold("RMB")
    g.run(4)
    check(seen(g) > 10)
    g.run(4)
    check(seen(g) == 0 and not g.runs(ME), "it never runs out")
    g.release("RMB")
    g.press("LMB")
    check(g.texts["Out of energy, wait a bit"], "no word")
    check(g.visible[ME] == false, "he is human")
    g.run(1)
    check(g.heard("korzan/throw") == 0)
    g.run(0.8)
    g.press("LMB")
    g.run(0.4)
    check(g.heard("korzan/throw") == 0, "at once with the first drop of it")
    g.run(4)
    g.press("LMB")
    g.run(0.5)
    check(g.heard("korzan/throw") == 1, "it does not come back")
    -- The great one costs half of it: two do not follow each other without a rest.
    local P = fire().powers
    g.run(15)
    near(P.energy(), 1, 1e-6)
    g.press("G")
    near(P.energy(), 0.5, 0.01)
    g.run(1.2)
    g.press("E")
    near(P.energy(), 0.27, 0.05)
end)

test("the screen: the powers with their keys, the point they go to, three rings for the energy", function()
    local g = game()
    for _, word in ipairs({ "Fireball", "Fire jet", "Ring of fire", "Ember rift", "Left mouse", "Right mouse", "E", "G" }) do check(g.texts[word], "no " .. word) end
    local lines = g.lines
    g = game(nil, { energy = true })
    check(g.lines > lines + 60, "no rings")
    g = game(nil, { help = false })
    check(not g.texts["Fireball"])
    g.press("G")
    g.run(0.1)
    check(g.texts["Ember rift"] and not g.texts["Fireball"], "what one waits for is shown all the same")
    g.press("T")
    check(not g.texts["Ember rift"], "over the wheel")
    g.press("T")
    g.press("T", 0.7)
    g.run(1)
    check(not g.texts["Ember rift"], "as a human")
end)

test("the list can be read whatever is behind it: a dark plate, bright words, nothing where the loader writes", function()
    local g = game(nil, { help = true })
    g.run(0.1)
    local plate, words = nil, {}
    for _, c in ipairs(g.drawn) do
        if c[1] == "rect" and c[4] > 250 and c[5] > 60 then plate = c end
        if c[1] == "text_px" then table.insert(words, c) end
    end
    check(plate and math.max(plate[6], plate[7], plate[8]) < 0.1 and plate[9] >= 0.5, "no dark plate")
    check(#words >= 8, "words: " .. #words)
    for _, c in ipairs(words) do
        check(math.max(c[6], c[7], c[8]) > 0.9 and math.min(c[6], c[7], c[8]) > 0.25 and c[9] == 1 and c[5] >= 16, "pale: " .. c[4])
        check(c[2] > plate[2] and c[2] <= plate[2] + plate[4] and c[3] > plate[3] and c[3] + c[5] < plate[3] + plate[5], "not on the plate: " .. c[4])
    end
    check(plate[2] > 1500 and plate[2] + plate[4] < 1920 and plate[3] + plate[5] <= 1080 - 110, "at the wrong place")
end)

test("the wheel and the settings keep the keys to themselves, but what flies flies on", function()
    for _, key in ipairs({ "T", "Y" }) do
        local g = game({ others = { a = person(0, 25) } })
        g.press("LMB")
        g.run(0.3)
        g.press(key)
        g.run(1.5)
        check(hit(g.others.a), "it hangs in the air")
        for _, power in ipairs({ "LMB", "RMB", "E", "G" }) do g.press(power, 0.3) end
        check(g.heard("korzan/throw") == 1 and not g.runs(ME) and seen(g) == 0, "a power while the wheel is open")
        g.press(key)
        g.run(0.1)
        g.hold("RMB")
        g.run(0.5)
        check(seen(g) > 5)
        g.press(key)
        g.run(1)
        quiet(g, "opened in the middle of the jet")
    end
end)

test("fists, weapons and talking are kept from the game while he is KORZAN on foot, and only then", function()
    local attack
    local g = game()
    attack = vise.joaat("INPUT_ATTACK")
    check(g.time - (g.stopped[attack] or -1) < 0.05, "he hits with his fists")
    for _, name in ipairs({ "INPUT_AIM", "INPUT_MELEE_ATTACK", "INPUT_CONTEXT", "INPUT_COVER" }) do check(g.stopped[vise.joaat(name)], name) end
    check(g.stopped[vise.joaat("INPUT_ENTER")] == nil and g.stopped[vise.joaat("INPUT_JUMP")] == nil, "he cannot get into a car or jump")
    g.riding = true
    g.run(0.5)
    local at = g.stopped[attack]
    g.press("LMB")
    g.press("G")
    g.run(1)
    check(g.stopped[attack] == at, "in a car")
    check(seen(g) == 0 and g.heard("korzan/throw") == 0 and not g.runs(ME), "powers in a car")
    fine(g)
    g.riding = false
    g.press("T", 0.7)
    g.run(1)
    at = g.stopped[attack]
    g.run(0.5)
    check(g.stopped[attack] == at, "as a human")
end)

test("human and KORZAN again: every power works as at first, and nothing has to be waited for", function()
    local g = game({ others = { a = person(0, 6) } }, { energy = true })
    g.press("G")
    g.run(1)
    g.press("T", 0.7)
    g.run(1)
    check(g.visible[ME] ~= false and H.pieces(g, "kz_") == 0)
    g.others.a = person(0, 6)
    g.press("T")
    g.press("ENTER")
    g.run(5)
    check(fire().powers.energy() == 1, "energy is missing")
    g.press("G")
    g.run(1)
    check(hit(g.others.a) and seen(g, "crack") == 10, "no rift")
    g.run(1)
    g.press("LMB")
    g.run(0.4)
    check(g.heard("korzan/throw") == 1 and seen(g) > 0)
    fine(g)
    -- A ball that flew when he became human does not fly on later.
    g = game()
    g.pitch = 0.3
    g.press("LMB")
    g.run(0.3)
    g.press("T", 0.7)
    g.run(1)
    g.press("T")
    g.press("ENTER")
    for _ = 1, 100 do
        g.run(1 / 30)
        check(seen(g) == 0, "an old flame")
    end
end)

test("unloaded while his fire is still on the way: nothing of it comes later", function()
    for i = 1, 14 do
        local g = start({ models = true, bones = "fine", fps = 30, stored = { settings = { morph = "Off" } } })
        g.press("T")
        g.press("ENTER")
        g.run(i * 0.15)
        g.arrive(99) -- here, but the mod has not seen it yet
        g.unload()
        check(H.pieces(g, "kz_") == 0, H.pieces(g, "kz_") .. " pieces are left after " .. i * 0.15 .. " s")
    end
end)

test("somebody who falls over or gets into a car in the middle of a power stops it", function()
    for _, key in ipairs({ "LMB", "RMB", "E", "G" }) do
        for _, what in ipairs({ "limp", "riding" }) do
            local g = game()
            g.hold(key)
            g.run(0.15)
            g[what] = true
            g.run(0.1)
            g.release(key)
            g.run(2.5)
            for _, name in ipairs({ "throw", "ring", "slam" }) do check(g.heard("korzan/" .. name) == 0, key .. " goes on") end
            check(seen(g) == 0)
            fine(g)
        end
    end
    for _, what in ipairs({ "limp", "riding" }) do
        local g = game()
        g.hold("RMB")
        g.run(1)
        g[what] = true
        g.run(1.5)
        check(g.heard("korzan/gutter") == 1 and seen(g) == 0 and not g.runs(ME), what .. ": the jet goes on, or begins again and again")
        g[what] = false
        g.run(0.5)
        check(seen(g) > 5, "not after he has got up")
        fine(g)
    end
end)

test("without the models of the fire, the clips or the sounds the powers work all the same", function()
    for _, opts in ipairs({ { lacks = "kz_wall" }, { lacks_object = "kz_spark" }, { clips = "none" }, { old_host = true }, { no_sound = true } }) do
        opts.others = { a = person(0, 5), b = person(0, 20) }
        local g = game(opts)
        g.press("LMB")
        g.run(1)
        g.hold("RMB")
        g.run(1)
        g.release("RMB")
        check(hit(g.others.a), "nobody is hit without " .. vim.inspect(opts.lacks or opts.lacks_object or opts))
        g.press("E")
        g.run(1)
        g.press("G")
        g.run(2)
        fine(g)
        check(g.visible[ME] == false, "he is gone")
    end
end)

test("his steps are heard when his feet come down, and only then", function()
    for _, fps in ipairs({ 25, 60 }) do
        local g = game({ fps = fps })
        local before = g.heard("korzan/step")
        g.run(3)
        check(g.heard("korzan/step") == before, "he steps on the spot")
        g.hold("W")
        g.run(4)
        local n = g.heard("korzan/step") - before
        -- A foot of the made-up walk is a pendulum: down twice in its 0.7 s, so 5.7 times a second for both.
        check(n >= 20 and n <= 25, n .. " steps in 4 s at " .. fps .. " pictures a second")
        -- Not before the foot is down.
        local low, high = math.huge, -math.huge
        for _ = 1, 3 * fps do
            n = g.heard("korzan/step")
            local was = { L = g.ankle("L"), R = g.ankle("R") }
            g.run(1 / fps)
            low = math.min(low, g.ankle("L"), g.ankle("R"))
            if g.heard("korzan/step") > n then
                local side = g.playing[#g.sounds].at[1] > g.pos[1] and "R" or "L"
                high = math.max(high, math.min(was[side], g.ankle(side)))
            end
        end
        check(high - low < 0.05, string.format("heard while the foot is %.2f m up", high - low))
    end
end)

test("two mods at once: people and objects of the other one are left alone, and it can take the player back", function()
    local g = game({ others = { a = person(0, 10) } })
    g.objects["spider-1"] = { model = "gs_head_1", pos = { 1, 3, 0 }, frozen = true }
    g.visible["spider-1"] = true
    for _, key in ipairs({ "LMB", "E", "G" }) do g.press(key) g.run(1.3) end
    local o = g.objects["spider-1"]
    check(o and o.pos[1] == 1 and o.pos[2] == 3 and g.visible["spider-1"] and o.frozen, "its body was touched")
    fine(g)
end)

test("the log says once whether somebody burns and flies", function()
    local g = game({ others = { a = person(0, 10), b = person(0.5, 10) } })
    g.press("LMB")
    g.run(3)
    g.press("LMB")
    g.run(3)
    local n = 0
    for _, m in ipairs(g.log) do if m:find("somebody who was", 1, true) then n = n + 1 end end
    check(n == 2 and g.logged("burns: true"), n .. " lines")
end)

test("the astrolabe comes also when the game is slow to start, and is asked for again when it does not come", function()
    local g = start({ models = true, bones = "fine", fps = 30, shy = true, slow = 1.1 })
    g.run(20)
    check(H.pieces(g, "as_", true) == 5, "each model takes a second: " .. (g.logged("no astrolabe") or g.log[#g.log]))
    g = start({ models = true, bones = "fine", fps = 30, shy = true, arrives = 15 })
    g.run(10)
    check(H.pieces(g, "as_") == 0 and g.logged("no astrolabe"))
    g.run(20)
    check(H.pieces(g, "as_", true) == 5, "it is not asked for again")
    -- But not for ever, and not when the game has stopped over it.
    g = start({ models = true, bones = "fine", fps = 30, lacks = "as_" })
    g.run(400)
    local n = 0
    for _, m in ipairs(g.log) do if m:find("no astrolabe", 1, true) then n = n + 1 end end
    check(n == 5, n .. " times")
    g = start({ models = true, bones = "fine", fps = 30, stored = { ["astrolabe, build 1"] = "trying" } })
    g.run(60)
    check(H.pieces(g, "as_") == 0, "it was tried again after the game had stopped over it")
    n = 0
    for _, m in ipairs(g.log) do if m:find("no astrolabe", 1, true) then n = n + 1 end end
    check(n == 1, "told " .. n .. " times")
end)

-- These take the longest, so they are the last.
for _, key in ipairs({ "LMB", "RMB", "E", "G" }) do
    test("broken off at any moment by death, another player, restore, unload or the key: nothing is left of " .. key, function()
        for _, t in ipairs({ 0.1, 0.35, 0.7, 1.6 }) do
            for _, how in ipairs({ "dead", "swap", "restore", "unload", "key" }) do
                local g = game({ others = { a = person(0, 6), ["ped-2"] = nil } })
                g.hold(key)
                g.run(t)
                if how == "dead" then g.hp = 0
                elseif how == "swap" then g.ped, g.others["ped-2"] = "ped-2", person(0, 0) g.others["ped-1"] = nil
                elseif how == "restore" then g.events["vise.mods.restore_all"]()
                elseif how == "unload" then g.unload()
                else g.hold("T") g.run(0.62) end
                if how ~= "unload" then g.run(how == "key" and 0.1 or 0.05) end
                g.release(key)
                local why = key .. " after " .. t .. " s, " .. how
                quiet(g, why)
                check(g.proofs[ME] == 0 and g.visible[ME] ~= false and g.free(), why .. ": not as before")
                if how ~= "unload" then
                    g.release("T")
                    g.run(3)
                    check(H.pieces(g, "kz_") == 0, why .. ": " .. H.pieces(g, "kz_") .. " objects are left")
                end
            end
        end
    end)
end

H.finish()
