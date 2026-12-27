-- The whole transformation in the made-up game, with KORZAN as he is.
-- Run from the project folder: nvim -l tests/change.lua

local H = dofile("tests/harness.lua")
local Fake = dofile("tests/fake.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local PLATES, PENDANT, LOOSE = 24, 5, 8 -- of the shell, twice; of the astrolabe on the chest, in the hands

local function wheel() return require("@/wheel") end
local function change() return require("@/change") end

-- `morph`: the setting.
local function game(opts, morph)
    opts = opts or {}
    opts.models, opts.bones, opts.fps = opts.models ~= false or nil, opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = { morph = morph } }
    return start(opts)
end

local function choose(g, place)
    if not wheel().open then g.press("T") end
    while wheel().at ~= place do g.press("RIGHT") end
    g.press("ENTER")
end

-- KORZAN's own pieces, without the plates and what his powers throw about.
local function korzan(g, seen)
    local n = H.pieces(g, "kz_", seen)
    for _, kind in ipairs({ "plate", "rim", "spark", "jet", "ball", "wall", "crack", "splinters" }) do n = n - H.pieces(g, "kz_" .. kind, seen) end
    return n
end
local function plates(g) return H.pieces(g, "kz_plate", true), H.pieces(g, "kz_rim", true) end

-- Runs until the change begins, and then for `t` seconds more. `each(t)` after every picture of it.
local function into(g, t, each)
    for _ = 1, 600 do
        if change().running() then break end
        g.run(1 / 30)
    end
    check(change().running(), "it does not begin")
    local from = g.time
    while g.time - from < t - 1e-6 do
        g.run(1 / 60)
        if each then each(g.time - from) end
    end
    return from
end

-- What the made-up game did not like was caught by the mod and written down.
local function fine(g, why)
    local line = g.logged(" failed: ") or g.logged("korzan.")
    check(line == nil, why .. ": " .. tostring(line))
end

local function restored(g, why)
    fine(g, why)
    check(g.visible[ME] ~= false, why .. ": not seen")
    check(g.free(), why .. ": held")
    check(g.invincible[ME] ~= true, why .. ": cannot be hurt")
    check(g.scale == 1, why .. ": the world is still slow")
    check(not g.filmed and g.cams == 0, why .. ": the camera stays")
    check(not g.runs(ME), why .. ": still in the clip")
    check(plates(g) == 0, why .. ": plates in the air")
end

local function human(g, why)
    restored(g, why)
    check(korzan(g, true) == 0, why .. ": the alien is seen")
end

local function alien(g, why)
    fine(g, why)
    check(g.visible[ME] == false, why .. ": the human is seen")
    check(korzan(g, true) == korzan(g) and korzan(g) > 35, why .. ": " .. korzan(g, true) .. " of " .. korzan(g) .. " pieces in sight")
    check(g.free() and g.scale == 1 and not g.filmed and g.cams == 0 and plates(g) == 0, why .. ": not finished")
end

test("the long one: raised, wrapped in light and plates, swapped in one picture, burst, shown, and all put back", function()
    local g = game({ fps = 60 })
    choose(g, 1)
    local swap, slow, most, lines, flash, before = nil, 0, 0, 0, 0, nil
    into(g, 2.05, function(t)
        local seen, his = g.visible[ME] ~= false, korzan(g, true)
        check(seen ~= (his > 0), string.format("at %.2f s: nobody or both", t))
        check(his == 0 or his == korzan(g), "only a part of him")
        if his > 0 and not swap then
            swap = t
            check(plates(g) == PLATES, "the shell is not closed at the swap: " .. plates(g))
            local flat = 0
            for _, d in ipairs(g.drawn) do if d[1] == "rect" and d[4] == 1920 and d[5] == 1080 then flat = d[9] end end
            check(flat > 0.4, "no flash hides the swap")
        end
        if g.scale < 1 then slow = slow + 1 / 60 end
        most = math.max(most, (plates(g)))
        for _, d in ipairs(g.drawn) do if d[1] == "line" and t > 0.5 and t < 1 then lines = lines + 1 end end
        check(g.frozen or before ~= seen, string.format("at %.2f s: the player can walk away", t))
        check(g.filmed and g.cams == 1, "no camera")
        before = seen
        if t < 0.4 then check(plates(g) == 0, "plates too early") end
        if t > 0.1 and t < 1.05 then check(g.clips[ME].name == "as_raise" and g.runs(ME), "he does not raise it") end
        if t > 1.3 then check(g.clips[ME].name == "kz_enter" and g.runs(ME), "he does not show himself") end
        if t > 1.75 then check(plates(g) == 0, "plates are left") end
    end)
    near(swap, 1.12, 0.05, "the swap")
    near(slow, 0.3, 0.05, "the slow moment")
    check(most == PLATES and lines > 100)
    check(#g.puffs == 10 and #g.shocks == 1, "dust or people")
    for _, p in ipairs(g.puffs) do near(p.at[3], 0.05, 0.01, "the dust is not on the ground") end
    check(g.heard("rise") == 1 and g.heard("burst") == 1, "sounds")
    g.run(0.3)
    alien(g, "afterwards")
    check(g.logged("KORZAN, long: ") and not g.logged("broken off"), "no line about the pictures")
end)

test("only the first one is long; the settings can have all long, all short or none at all", function()
    local function times(morph)
        local g = game(nil, morph)
        local out = {}
        for _ = 1, 3 do
            choose(g, 1)
            for _ = 1, 600 do if change().running() or korzan(g, true) > 0 then break end g.run(1 / 30) end
            local from = g.time
            local filmed = false
            while change().running() do g.run(1 / 60) filmed = filmed or g.filmed end
            table.insert(out, (g.time - from < 0.1 and "off" or g.time - from < 1.2 and "short" or "long") .. (filmed and "+" or ""))
            alien(g, tostring(morph))
            g.press("T", 0.65)
            g.run(1.5)
            human(g, tostring(morph))
        end
        return table.concat(out, " ")
    end
    for morph, want in pairs({ Auto = "long+ short short", Long = "long+ long+ long+", Short = "short short short", Off = "off off off" }) do
        local got = times(morph)
        check(got == want, morph .. ": " .. got)
    end
end)

test("the short one: the player walks on, the game keeps its camera and its time", function()
    local g = game(nil, "Short")
    choose(g, 1)
    g.hold("W")
    local y = g.pos[2]
    local from = into(g, 0.85, function()
        check(not g.frozen and not g.filmed and g.scale == 1 and g.cams == 0, "held")
        check((g.visible[ME] ~= false) ~= (korzan(g, true) > 0), "nobody or both")
        check(H.pieces(g, "as_", true) == (g.visible[ME] ~= false and PENDANT or 0), "the astrolabe is not with the human")
    end)
    check(g.pos[2] - y > 4, "he does not get on")
    g.run(0.2)
    alien(g, "after the short one")
    check(from and g.heard("wind") == 1 and g.heard("burst") == 1)
end)

test("human again: the plates close, the human stands there, the astrolabe hangs on the chest, all pieces are gone", function()
    local g = game(nil, "Short")
    choose(g, 1)
    into(g, 1.2)
    check(H.pieces(g, "as_", true) == 0, "he wears the astrolabe")
    g.press("T", 0.65)
    check(change().running(), "at once")
    local swap
    into(g, 0.75, function(t)
        local his = korzan(g, true)
        check((g.visible[ME] ~= false) ~= (his > 0), "nobody or both")
        check(H.pieces(g, "as_", true) == (his == 0 and PENDANT or 0), "the astrolabe is not with the human")
        if his == 0 and not swap then
            swap = t
            check(plates(g) == PLATES, "the shell is not closed")
        end
        if swap and t < 0.5 then check(plates(g) > PLATES / 2, "the shell is gone at once") end
    end)
    check(swap and swap < 0.45, "too late")
    g.run(1)
    human(g, "afterwards")
    check(H.pieces(g) == 0, H.pieces(g) .. " pieces left")
    check(H.pieces(g, "as_", true) == PENDANT and #g.shocks == 1, "the astrolabe, or people are startled twice")
    check(g.heard("back") == 1 and g.logged("human again (the key was held)"))
end)

test("from one alien straight into another and back: somebody is seen in every picture", function()
    local g = game({ before = Fake.into("tokmar") }, "Auto")
    choose(g, 1)
    into(g, 2.3)
    alien(g, "KORZAN")
    choose(g, 2)
    g.run(5, function() check((g.visible[ME] ~= false) ~= (korzan(g, true) + H.pieces(g, "fake_", true) > 0), "nobody or both") end)
    check(H.pieces(g, "fake_", true) == Fake.PIECES and korzan(g) == 0 and H.pieces(g, "kz_") == 0, "TOKMAR, and nothing of KORZAN")
    choose(g, 1)
    g.run(5, function() check((g.visible[ME] ~= false) ~= (korzan(g, true) + H.pieces(g, "fake_", true) > 0), "nobody or both") end)
    alien(g, "KORZAN again")
    check(H.pieces(g, "fake_") == 0)
end)

test("from one alien into another the long way: held still all the time, and no astrolabe on either", function()
    local g = game({ before = Fake.into("tokmar") }, "Off")
    choose(g, 2)
    g.run(3)
    require("@/settings").values.morph = "Long"
    choose(g, 1)
    into(g, 2.0, function(t)
        check(g.frozen or t > 1.08 and t < 1.17, string.format("not held at %.2f s", t))
        check(H.pieces(g, "as_pendant", true) == 0, "the astrolabe hangs on an alien")
    end)
    g.run(0.3)
    alien(g, "KORZAN")
end)

test("plates that come later than he does are waited for", function()
    local g = game({ late = "kz_plate" }, "Short")
    choose(g, 1)
    g.run(1.5)
    check(korzan(g) > 35 and not change().running(), "it begins without them")
    into(g, 0.40)
    check(plates(g) == PLATES, "they are not there")
end)

test("a mistake or trouble in the middle of it: the human is back at once and nothing goes on", function()
    for _, t in ipairs({ 1.15, 1.4, 1.9 }) do
        local opts = {}
        local g = game(opts, "Long")
        choose(g, 1)
        into(g, t)
        opts.bones = "none"
        g.run(0.1)
        human(g, "no bones at " .. t)
        check(not change().running() and g.logged("human again (the game does not tell where the bones are)"))
    end
end)

test("broken off at any moment by death, another player, restore or unload: the human is back at once", function()
    for _, kind in ipairs({ "Long", "Short", "back" }) do
        for _, when in ipairs(kind == "Long" and { 0.1, 0.8, 1.08, 1.3, 1.9 } or { 0.1, 0.38, 0.6 }) do
            for _, how in ipairs({ "dead", "switch", "gone", "restore", "unload" }) do
                local why = kind .. " " .. when .. " " .. how
                local g = game(nil, kind == "back" and "Short" or kind)
                choose(g, 1)
                into(g, kind == "back" and 1.2 or when)
                if kind == "back" then
                    g.press("T", 0.62)
                    into(g, when)
                end
                check(change().running(), why .. ": over already")
                if how == "dead" then g.hp = 0
                elseif how == "switch" then g.ped = "ped-2"
                elseif how == "gone" then g.ped = nil
                elseif how == "restore" then g.events["vise.mods.restore_all"]()
                else g.unload() end
                if how ~= "unload" then g.run(0.05) end
                human(g, why)
                check(not change().running(), why .. ": goes on")
                if how ~= "unload" then
                    g.run(3)
                    human(g, why .. ", later")
                    check(H.pieces(g) == 0, why .. ": pieces left over")
                    g.unload()
                end
                check(H.count(g.objects) == 0, why .. ": " .. H.count(g.objects) .. " left after unload")
            end
        end
    end
end)

test("getting into a car breaks it off: before the swap he does not come, after it he stays, on the way back the human drives", function()
    local g = game(nil, "Short")
    choose(g, 1)
    into(g, 0.2)
    g.riding = true
    g.run(0.1)
    restored(g, "before the swap")
    check(g.texts["Get out of the vehicle first"] and g.logged("KORZAN does not come"))
    g.run(3)
    human(g, "in the car")
    g.riding = nil
    choose(g, 1)
    into(g, 0.6)
    g.riding = true
    g.run(0.1)
    check(not change().running() and plates(g) == 0 and g.visible[ME] == true, "after the swap")
    g.riding = nil
    g.run(0.3)
    alien(g, "out of the car")
    g.press("T", 0.65)
    g.riding = true
    g.run(0.1)
    human(g, "on the way back")
    g.riding = nil
    g.run(2)
    human(g, "on the way back, later")
    check(H.pieces(g) == 0)
end)

test("in the car the key gives the human back without a show", function()
    local g = game(nil, "Short")
    choose(g, 1)
    into(g, 1.2)
    g.riding = true
    g.run(0.1)
    g.press("T", 0.65)
    g.run(0.1)
    human(g, "in the car")
    g.press("T")
    g.run(0.2)
    check(not change().running() and g.heard("back") == 0, "it is heard")
end)

test("not in a car, dead, in the air or in the water: nothing begins, and the player is not touched", function()
    for _, case in ipairs({ "riding", "boarding", "dead", "air", "swims" }) do
        local g = game()
        if case == "dead" then g.hp = 0 else g[case] = true end
        choose(g, 1)
        g.run(3)
        check(not change().running() and g.cams == 0 and g.scales == nil and #g.sounds == 0 and #g.puffs == 0, case .. ": it began")
        human(g, case)
    end
end)

test("one who swims changes the short way in the water, without dust", function()
    local g = game({ before = function(r) r[1].swims = true end }, "Long")
    g.swims = true
    choose(g, 1)
    into(g, 0.8, function() check(not g.frozen and not g.filmed) end)
    check(#g.puffs == 0 and #g.shocks == 0)
end)

test("without his models nothing begins and the reason is on the screen", function()
    for _, lacks in ipairs({ "kz_eyes", "kz_foot" }) do
        local g = game({ lacks = lacks })
        choose(g, 1)
        local said, waits = false, false
        g.run(14, function()
            for text in pairs(g.texts) do
                said = said or text:find("KORZAN cannot come: the models did not load", 1, true) ~= nil
                waits = waits or text == "KORZAN is coming..."
            end
            check(not change().running() and g.visible[ME] ~= false, "it began")
        end)
        check(said and waits, lacks .. ": no word")
        human(g, lacks)
    end
end)

test("without the plates, the clips, the astrolabe or a camera he comes all the same", function()
    for name, opts in pairs({ plates = { lacks = "kz_plate" }, clips = { clips = "none" }, astrolabe = { lacks = "as_" }, camera = { no_camera = true }, old = { old_host = true }, sound = { no_sound = true } }) do
        local g = game(opts, "Long")
        choose(g, 1)
        for _ = 1, 600 do if change().running() then break end g.run(1 / 30) end
        into(g, 2.3)
        alien(g, "without " .. name)
        g.press("T", 0.65)
        g.run(1.5)
        human(g, "without " .. name)
    end
end)

test("at 8 pictures a second, and when one takes three seconds, it still ends well", function()
    local g = game({ fps = 8 }, "Long")
    choose(g, 1)
    g.run(8)
    alien(g, "at 8 a second")
    g = game(nil, "Long")
    choose(g, 1)
    into(g, 0.5)
    for _ = 1, 40 do
        g.time = g.time + 3
        g.tick(3)
    end
    alien(g, "after the long pictures")
end)

test("the wheel, the settings key and T have no say while it goes on", function()
    local g = game(nil, "Long")
    choose(g, 1)
    into(g, 0.3)
    g.press("T", 0.2)
    check(not wheel().open)
    g.press("T", 1.0)
    check(not wheel().open)
    g.run(1.5)
    check(not wheel().open, "opened afterwards")
    alien(g, "after it")
end)

test("the astrolabe: fastened to the chest of the human, in both hands while it is raised, nowhere on an alien", function()
    local g = game(nil, "Long")
    g.run(2)
    check(H.pieces(g, "as_", true) == PENDANT and H.pieces(g, "as_pendant", true) == PENDANT)
    for h, o in pairs(g.objects) do check(not g.visible[h] or o.on == ME, "not fastened") end
    check(g.logged("the astrolabe hangs on the chest"))
    choose(g, 1)
    into(g, 1.05, function(t)
        check(H.pieces(g, "as_", true) == LOOSE and H.pieces(g, "as_pendant", true) == 0, "in the hands")
        if t > 0.55 then
            for h, o in pairs(g.objects) do
                if g.visible[h] and o.model:find("^as_") then
                    near(o.pos[3] - (g.pos[3] - 1), 2.05, 0.08, "not over the head")
                    check(math.abs(o.pos[1] - g.pos[1]) < 0.03 and math.abs(o.pos[2] - g.pos[2] - 0.1) < 0.1, "not between the hands")
                end
            end
        end
    end)
    g.run(1.5)
    check(H.pieces(g, "as_", true) == 0, "on the alien")
    -- Another player gets it too; another mod's body does not.
    g.press("T", 0.65)
    g.run(2)
    g.ped = "ped-2"
    g.others["ped-1"], g.others["ped-2"] = { pos = { 50, 50, 1 }, vel = { 0, 0, 0 } }, nil
    g.run(1)
    for h, o in pairs(g.objects) do check(not g.visible[h] or o.on == "ped-2", "still on the one before") end
    g.visible["ped-2"] = false
    g.run(0.1)
    check(H.pieces(g, "as_", true) == 0, "it hangs in the air")
end)

test("when the game does not fasten it, it is put on the chest in every picture", function()
    for _, opts in ipairs({ { slips = true }, { boneless = true } }) do
        local g = game(opts)
        g.run(2)
        g.hold("W")
        g.run(1)
        check(H.pieces(g, "as_", true) == PENDANT)
        fine(g, "not fastened")
        for h, o in pairs(g.objects) do
            if g.visible[h] then
                near(o.pos[2], g.pos[2] + 0.01, 0.02, "left behind")
                near(o.pos[3], g.pos[3] + 0.27, 0.02, "height")
            end
        end
    end
end)

test("two mods at once: while another one hides the player nothing begins and the astrolabe is not seen", function()
    local g = game()
    g.objects["spider-1"] = { model = "gs_head_1", pos = { 0, 0, 1 }, frozen = true }
    g.visible["spider-1"] = true
    g.run(2)
    g.visible[ME] = false
    choose(g, 1)
    g.run(3)
    check(not change().running() and korzan(g, true) == 0 and H.pieces(g, "as_", true) == 0 and g.visible[ME] == false)
    g.visible[ME] = true
    choose(g, 1)
    into(g, 2.3)
    check(g.visible[ME] == false and g.objects["spider-1"].pos[3] == 1 and g.visible["spider-1"], "its body was touched")
end)

test("the camera stays on this side of a wall", function()
    local g = game({ boxes = { H.GROUND, { -9, 2.0, 0, 9, 2.4, 6 } } }, "Long")
    choose(g, 1)
    into(g, 1.9, function(t) if t > 0.05 then check(g.cam[2] < 2.0, string.format("in the wall at %.2f s", t)) end end)
end)

test("KORZAN: 2.1 m tall, his limbs meet, the flame is in his chest, the mane on his back, and he lights the street", function()
    local g = game(nil, "Off")
    choose(g, 1)
    g.run(3)
    alien(g, "standing")
    local at = {}
    for _, o in pairs(g.objects) do
        at[o.model] = at[o.model] or {}
        table.insert(at[o.model], o.pos)
    end
    near(at.kz_head[1][3] + 0.32, 2.15, 0.12, "tall")
    for _, model in ipairs({ "kz_core", "kz_flame_a", "kz_flame_b" }) do
        local d = Gait.sub(at[model][1], at.kz_chest_1[1])
        check(math.abs(d[1]) < 0.03 and math.abs(d[2]) < 0.06 and d[3] < -0.15 and d[3] > -0.30, model .. " is not in the chest")
    end
    check(#at.kz_mane_a == 2 and #at.kz_mane_b == 2 and #at.kz_smoke_a == 2 and #at.kz_smoke_b == 2)
    for _, model in ipairs({ "kz_mane_a", "kz_mane_b" }) do
        for _, p in ipairs(at[model]) do check(p[2] < at.kz_chest_1[1][2] - 0.03 and p[3] > 1.2, "the mane is not on the back") end
    end
    check(#at.kz_arm == 2 and #at.kz_arm_ember == 2 and #at.kz_hand_l == 1)
    check(g.lit_at == g.time or g.time - g.lit_at < 0.1, "no light")
end)

test("the flame shoots up when he shows himself and calms down again; walking does not make it jump", function()
    local g = game({ fps = 60 }, "Long")
    choose(g, 1)
    local most, turned, before = 0, 0, nil
    into(g, 2.05, function(t)
        if korzan(g, true) == 0 then return end
        for _, l in ipairs(g.lamps) do if l.range < 9 then most = math.max(most, l.power) end end
        for _, o in pairs(g.objects) do
            if o.model == "kz_flame_a" then
                if before then
                    local d = (o.rot[3] - before + math.pi) % (2 * math.pi) - math.pi
                    turned = math.max(turned, math.abs(d))
                end
                before = o.rot[3]
            end
        end
    end)
    check(most > 45, "no flare: " .. most)
    check(turned < 0.3, "the flame jumps: " .. turned)
    g.run(6)
    for _, l in ipairs(g.lamps) do check(l.power < 25, "it does not calm down") end
    -- The same later on: the longer he burns, the more a wrong angle would show.
    before, turned = nil, 0
    require("@/roster")[1].enter()
    for _ = 1, 120 do
        g.run(1 / 60)
        for _, o in pairs(g.objects) do
            if o.model == "kz_flame_a" then
                turned = before and math.max(turned, math.abs((o.rot[3] - before + math.pi) % (2 * math.pi) - math.pi)) or 0
                before = o.rot[3]
            end
        end
    end
    check(turned > 0.02 and turned < 0.3, "the flame jumps later: " .. turned)
end)

test("as an alien the arrows walk like W and S, but not while the wheel or the settings are open", function()
    local g = game(nil, "Off")
    choose(g, 1)
    g.run(3)
    for _, case in ipairs({ { "W", 1 }, { "UP", 1 }, { "DOWN", -1 } }) do
        local y = g.pos[2]
        g.hold(case[1])
        g.run(1)
        g.release(case[1])
        g.run(0.1)
        near(g.pos[2] - y, case[2] * 5, 0.4, case[1])
    end
    g.press("Y")
    local y = g.pos[2]
    g.hold("UP")
    g.run(0.5)
    near(g.pos[2], y, 0.01, "walks while the settings are open")
    g.release("UP")
    g.press("Y")
    g.press("T", 0.65)
    g.run(2)
    y = g.pos[2]
    g.hold("UP")
    g.run(0.5)
    near(g.pos[2], y, 0.01, "the mod walks the human")
end)

test("the wheel ticks when it turns, and a sound that has waited too long is left out", function()
    local g = game({ fps = 10 })
    g.press("T")
    g.press("RIGHT")
    g.press("LEFT")
    check(g.heard("tick") == 2)
    for _ = 1, 6 do require("@/sound").play("tick", { 0, 0, 1 }) end
    g.run(2)
    check(#g.sounds >= 4 and #g.sounds <= 5, #g.sounds - 2 .. " of six at once are played")
end)

test("every sound file there is gets played, and none is asked for that is not there", function()
    local g = game()
    local Sound = require("@/sound")
    g.press("T")
    local files = vim.fn.glob("scripts/astrolabe_sounds/**/*.wav", true, true)
    local names = {}
    for i, path in ipairs(files) do
        files[i] = path:gsub("\\", "/"):match("sounds/(.+)$")
        names[files[i]:match("^([%a/]+)[_%d]*%.wav$")] = true
    end
    check(H.count(names) >= 14, "where are the sounds")
    for name in pairs(names) do
        for _ = 1, 45 do -- takes are drawn by lot: with fewer one is missed now and then
            Sound.play(name, { 0, 0, 1 })
            g.run(1 / 30)
        end
        check(g.heard(name) == 45, name .. " is heard " .. g.heard(name) .. " times")
    end
    check(not g.logged("no sound"), g.logged("no sound"))
    for _, file in ipairs(files) do check(g.files[file], file .. " is never played") end
end)

test("the package is small enough for the loader, which skips one of more than 256 files or 32 MB", function()
    local files, bytes = 0, 0
    for _, path in ipairs(vim.fn.glob("packages/astrolabe/**", true, true)) do
        if vim.fn.isdirectory(path) == 0 then files, bytes = files + 1, bytes + vim.fn.getfsize(path) end
    end
    check(files >= 50, "only " .. files .. " files: where is the package")
    check(files <= 256, files .. " files")
    check(bytes <= 32 * 1024 * 1024, bytes .. " bytes")
end)

H.finish()
