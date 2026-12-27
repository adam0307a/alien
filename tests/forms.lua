-- Becoming an alien and human again, with an alien made up for the tests (tests/fake.lua) and the
-- transformation switched off: that has tests of its own (tests/change.lua).
-- Run from the project folder: nvim -l tests/forms.lua

local H = dofile("tests/harness.lua")
local Fake = dofile("tests/fake.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"

local function wheel() return require("@/wheel") end

local function game(opts)
    opts = opts or {}
    opts.models, opts.bones, opts.fps = opts.models ~= false or nil, opts.bones or "fine", opts.fps or 25
    opts.before = opts.before or Fake.into("korzan")
    opts.stored = opts.stored or {}
    opts.stored.settings = { morph = "Off" }
    return start(opts)
end

local function calls(id, name) return #Fake.calls[id][name] end

-- Chooses the alien in this place of the wheel.
local function choose(g, place)
    if not wheel().open then g.press("T") end -- it stays open when somebody was refused
    while wheel().at ~= place do g.press("RIGHT") end
    g.press("ENTER")
end

-- Opens the wheel, chooses, and waits until the body is there.
local function become(g, place)
    choose(g, place or 1)
    g.run(3)
end

local function in_sight(g)
    return H.pieces(g, nil, true)
end

local function human(g, why)
    check(g.visible[ME] ~= false, why .. ": not seen")
    check(g.free(), why .. ": held or without collision")
    check(g.invincible[ME] ~= true, why .. ": cannot be hurt")
    check(H.pieces(g) == 0, why .. ": " .. H.pieces(g) .. " pieces left over")
end

local function alien(g, why)
    check(g.visible[ME] == false, why .. ": the human is seen")
    check(in_sight(g) == Fake.PIECES, why .. ": " .. in_sight(g) .. " pieces in sight")
end

test("Enter: the human stays in sight until the body is there, then the alien is seen instead", function()
    local g = game()
    choose(g, 1)
    check(not wheel().open)
    g.run(4, function() check((g.visible[ME] ~= false) ~= (in_sight(g) == Fake.PIECES), "nobody, or both") end)
    alien(g, "after 4 s")
    check(calls("korzan", "start") == 1 and calls("korzan", "powers") > 10 and g.logged("becomes KORZAN"))
    check(Fake.calls.korzan.powers[1][3] == require("@/keys"), "the powers get no keys")
    check(g.weapon == 77, "still armed")
end)

test("holding T for 0.6 s gives the human back; a shorter press opens the wheel instead", function()
    local g = game()
    become(g)
    g.press("T", 0.4)
    alien(g, "after a short press")
    check(wheel().open, "a short press does not open the wheel")
    g.press("T", 0.4)
    check(not wheel().open)
    g.press("T", 0.7)
    human(g, "after holding")
    check(not wheel().open and calls("korzan", "stop") == 1)
    g.run(1)
    check(not wheel().open, "letting go opened the wheel")
    become(g)
    alien(g, "the second time")
end)

test("another key for the wheel is also the one to hold", function()
    local g = game({ stored = { keys = { wheel = 0x42, settings = 0x59, power1 = 1, power2 = 2, power3 = 0x45, ultimate = 0x47, jump = 0x20, sprint = 0x10, dive = 0x11 } } })
    g.press("B")
    g.press("ENTER")
    g.run(3)
    alien(g, "with B")
    g.press("T", 1)
    alien(g, "T does nothing")
    g.press("B", 0.7)
    human(g, "B held")
end)

test("the wheel loads the alien it stands on ahead, and lets go of it when it moves on", function()
    local g = game()
    g.press("T")
    check(calls("korzan", "want") == 0, "at once: then every one passed over would be loaded")
    g.run(3)
    check(calls("korzan", "want") > 0 and H.pieces(g) == Fake.PIECES and in_sight(g) == 0, "not loaded ahead")
    g.press("ENTER")
    g.run(0.1)
    alien(g, "at once when it was loaded ahead")
    local one = Fake.into("korzan")
    g = game({ before = function(r) one(r) for _, a in ipairs(r) do if a.name == "DERINGA" then a.start = nil end end end })
    g.press("T")
    g.run(3)
    g.press("LEFT") -- to one that is not made
    g.run(1)
    check(H.pieces(g) == 0 and calls("korzan", "stop") == 1, "kept for nothing")
    g.press("RIGHT")
    g.run(3)
    g.press("T")
    g.run(1)
    check(H.pieces(g) == 0, "kept although the wheel is closed")
    human(g, "never chosen")
end)

test("from one alien straight to another: somebody is seen all the time, nothing is left over", function()
    local one, two = Fake.into("korzan"), Fake.into("tokmar")
    local g = game({ before = function(r) one(r) two(r) end })
    become(g, 1)
    alien(g, "KORZAN")
    choose(g, 2)
    g.run(4, function() check(g.visible[ME] ~= false or in_sight(g) >= Fake.PIECES, "nobody in sight") end)
    alien(g, "TOKMAR")
    for _, o in pairs(g.objects) do check(o.model:find("tokmar") or o.model:find("^as_"), "left over: " .. o.model) end
    check(calls("korzan", "stop") == 1 and calls("tokmar", "start") == 1)
    g.press("T")
    g.press("ENTER")
    g.run(0.5)
    alien(g, "the same one again")
    check(calls("tokmar", "start") == 1 and not wheel().open)
end)

test("not in a vehicle, on the way into one, dead, in the air or in the water; the reason is on the screen", function()
    for _, case in ipairs({ { "riding", "vehicle" }, { "boarding", "vehicle" }, { "dead", "Not now" }, { "air", "air" }, { "swims", "water" } }) do
        local g = game()
        if case[1] == "dead" then g.hp = 0 else g[case[1]] = true end
        choose(g, 1)
        local said = false
        for text in pairs(g.texts) do said = said or text:find(case[2], 1, true) ~= nil end
        check(said, case[1] .. ": no reason")
        g.run(3)
        check(calls("korzan", "start") == 0, case[1] .. ": started")
        check(g.visible[ME] ~= false and g.free() and g.weapon == nil, case[1] .. ": the player was changed")
    end
    -- One who swims may.
    local g = game({ before = Fake.into("deringa", function(a) a.swims = true end) })
    g.swims = true
    become(g, 10)
    alien(g, "a swimmer in the water")
end)

test("stepping into a car while the models are on the way calls it off", function()
    local g = game({ delay = 20 })
    choose(g, 1)
    g.run(0.2)
    g.riding = true
    g.run(5)
    check(calls("korzan", "start") == 0)
    human(g, "in the car")
    check(g.logged("KORZAN does not come"))
end)

test("without the model files nothing starts, the reason is on the screen, and it can be tried again", function()
    local g = game({ models = false })
    choose(g, 1)
    local said = false
    g.run(8, function()
        for text in pairs(g.texts) do said = said or text:find("KORZAN cannot come: the game does not know them", 1, true) ~= nil end
        check(g.visible[ME] ~= false, "hidden")
    end)
    check(said and calls("korzan", "start") == 0)
    human(g, "without models")
    choose(g, 1)
    g.run(1)
    check(calls("korzan", "ready") > 2)
end)

test("death, another player, restore, unload: the human is back every time and nothing is left over", function()
    for _, how in ipairs({ "dead", "switch", "gone", "restore", "unload" }) do
        for _, when in ipairs({ "transformed", "coming" }) do
            local g = game({ delay = when == "coming" and 40 or nil })
            choose(g, 1)
            g.run(when == "coming" and 0.3 or 3)
            if when == "transformed" then alien(g, how) end
            if how == "dead" then g.hp = 0
            elseif how == "switch" then g.ped = "ped-2"
            elseif how == "gone" then g.ped = nil
            elseif how == "restore" then g.events["vise.mods.restore_all"]()
            else g.unload() end
            if how ~= "unload" then g.run(when == "coming" and 6 or 0.2) end
            if when == "transformed" or how ~= "switch" then human(g, how .. " while " .. when) end
            if how ~= "unload" then g.unload() end
            check(H.count(g.objects) == 0, how .. ": left after unload")
            check(calls("korzan", "unload") == 1, how .. ": the alien was not told that the mod goes")
        end
    end
end)

test("chosen while its models are still on the way: they are not let go and asked for again", function()
    local g = game({ delay = 40 })
    g.press("T")
    g.run(0.6)
    check(calls("korzan", "want") > 0 and calls("korzan", "start") == 0)
    g.press("ENTER")
    g.run(6)
    alien(g, "after waiting")
    check(calls("korzan", "stop") == 0, "let go of what was on the way")
end)

test("whatever an alien did to the player, they are free afterwards, also when its own cleaning up fails", function()
    for _, fails in ipairs({ false, true }) do
        local g = game({ before = Fake.into("korzan", function(a)
            local start_, stop = a.start, a.stop
            a.start = function(ped)
                local call = require("@/game").call
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, true)
                call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", ped, false, false, false)
                call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
                return start_(ped)
            end
            a.stop = function(...)
                stop(...)
                if fails then error("broken") end
            end
        end) })
        become(g)
        check(g.frozen and not g.solid and g.invincible[ME], "the fake alien does not hold the player")
        g.press("T", 0.7)
        human(g, fails and "after a failure" or "after holding")
    end
end)

test("a mistake in an alien's file gives the human back, with one line in the log", function()
    for _, name in ipairs({ "start", "update", "powers", "stop", "tick", "ready", "want" }) do
        local g = game({ before = Fake.into("korzan", function(a)
            local good = a[name]
            local n = 0
            a[name] = function(...)
                n = n + 1
                if name == "stop" then good(...) end
                if n > (name == "update" and 5 or 0) then error("broken " .. name) end
                return good(...)
            end
        end) })
        choose(g, 1)
        g.run(3)
        if name ~= "powers" then
            if name == "stop" then g.press("T", 0.7) end
            check(g.visible[ME] ~= false and g.free() and g.invincible[ME] ~= true, name .. ": the player stays hidden")
        end
        local lines = 0
        for _, m in ipairs(g.log) do if m:find("broken " .. name, 1, true) then lines = lines + 1 end end
        check(lines == 1, name .. ": " .. lines .. " lines in the log")
    end
end)

test("an alien that cannot go on gives the human back and says why", function()
    local g = game({ bones = "none" })
    become(g)
    human(g, "no bones")
    check(g.logged("human again (the game does not tell where the bones are)"))
end)

test("in a car the alien hides and the human drives; on foot it is back", function()
    local g = game()
    become(g)
    g.riding = true
    g.run(0.2)
    check(g.visible[ME] == true and in_sight(g) == 0, "in the car")
    g.riding = nil
    g.run(0.2)
    alien(g, "on foot again")
end)

test("two mods at once: not while another one hides or carries the player, and its body is left alone", function()
    for _, how in ipairs({ "hides", "carries" }) do
        local g = game()
        g.objects["spider-1"] = { model = "gs_head_1", pos = { 0, 0, 1 }, frozen = true }
        g.visible["spider-1"] = true
        if how == "hides" then g.visible[ME] = false else g.carried = true end
        choose(g, 1)
        g.run(3)
        check(calls("korzan", "start") == 0 and g.objects["spider-1"], how .. ": started")
        check(how == "carries" or g.visible[ME] == false, "showed the player the other mod had hidden")
        g.visible[ME], g.carried = true, nil
        become(g)
        check(g.visible[ME] == false and in_sight(g) == Fake.PIECES + 1, "not when the other one has let go")
        g.press("T", 0.7)
        g.run(0.5)
        check(g.objects["spider-1"] and H.pieces(g) == 1, "took a piece of the other mod")
    end
end)

test("the other mod shows the player again every frame: the alien stays whole and the human hidden", function()
    local g = game()
    become(g)
    g.run(1, function() g.visible[ME] = true end)
    alien(g, "after the other one's tries")
end)

test("the settings: powers rest while they are open, and Y works as an alien without the wheel", function()
    local g = game()
    become(g)
    g.press("Y")
    check(require("@/settings").open)
    local before = calls("korzan", "powers")
    g.run(0.5)
    local function keys() return Fake.calls.korzan.powers[calls("korzan", "powers")][3] end
    check(keys() == require("@/keys").NONE and calls("korzan", "update") > before and calls("korzan", "powers") > before, "keys for the powers while one is chosen")
    g.press("Y")
    g.run(0.2)
    check(keys() == require("@/keys"))
    g.riding = true
    g.run(0.2)
    check(keys() == require("@/keys").NONE, "keys for the powers in a car")
    g.riding = false
    g.run(0.2)
    check(keys() == require("@/keys"), "none after it")
end)

test("the body is as tall as the alien, stands on the ground, and its limbs meet", function()
    for _, size in ipairs({ 0.9, 1.15, 1.6 }) do
        local g = game({ before = function(r)
            local Costume = require("@/costume")
            local new = Costume.new
            Costume.new = function(label, note, folder, spec) return new(label, note, folder, spec, size) end
            Fake.into("korzan")(r)
        end })
        become(g)
        local at = {}
        for _, o in pairs(g.objects) do at[o.model:match("^fake.*_(%a+)$") or "other"] = o end
        near(at.head.pos[3], 1.62 * size, 0.03 * size, "head")
        near(at.footL.pos[3], 0.09 * size, 0.04 * size, "ankle")
        for _, s in ipairs({ "L", "R" }) do
            for _, j in ipairs({ { "arm", "fore", 0.28 }, { "fore", "hand", 0.26 }, { "thigh", "calf", 0.42 }, { "calf", "foot", 0.41 } }) do
                near(Gait.len(Gait.sub(at[j[1] .. s].pos, at[j[2] .. s].pos)), j[3] * size, 0.02 * size, j[1] .. s .. " at " .. size)
            end
        end
    end
end)

H.finish()
