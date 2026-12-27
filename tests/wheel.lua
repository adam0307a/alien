-- The keys, the wheel and the settings, against a made-up game.
-- Run from the project folder: nvim -l tests/wheel.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local KEY = H.KEY

local function wheel() return require("@/wheel") end
local function settings() return require("@/settings") end
local function keys() return require("@/keys") end
local ORDER = { "KORZAN", "TOKMAR", "JEODON", "SISVEL", "MINZU", "TELVAR", "VELARA", "CAKIN", "IZBAR", "DERINGA" }
-- What does something to the player or to the game's own keys.
local MEDDLING = { "PAD::DISABLE_CONTROL_ACTION", "ENTITY::SET_ENTITY_VISIBLE", "ENTITY::SET_ENTITY_INVINCIBLE", "ENTITY::SET_ENTITY_COLLISION",
    "ENTITY::FREEZE_ENTITY_POSITION", "PED::SET_PED_CAN_RAGDOLL", "PED::SET_PED_MOVE_RATE_OVERRIDE", "WEAPON::SET_CURRENT_PED_WEAPON", "VISE::_CREATE_OBJECT" }

-- Goes down to a line of the settings.
local function line(g, label)
    for _ = 1, 40 do
        for _, d in ipairs(g.drawn) do
            -- The bar behind the chosen line, and the text on it.
            if d[1] == "rect" and math.abs(d[6] - 0.42) < 1e-6 then
                for _, t in ipairs(g.drawn) do
                    if t[1] == "text_px" and t[4] == label and t[3] >= d[3] and t[3] <= d[3] + d[5] then return end
                end
            end
        end
        g.press("DOWN")
    end
    error("no line " .. label)
end

test("as a human nothing happens on any key but T: nothing drawn, nothing done to the player or the keys", function()
    local g = start()
    for _, k in pairs(KEY) do if k ~= KEY.T then g.press(k, 0.1) end end
    g.run(1)
    check(#g.drawn == 0, "something is drawn")
    for _, name in ipairs(MEDDLING) do check(g.calls[name] == nil, name .. " was called") end
    check(not wheel().open and not settings().open)
    g.press("T")
    check(wheel().open and #g.drawn > 0, "T does not open the wheel")
end)

test("T opens and closes; held down as a human it does nothing more", function()
    local g = start()
    g.press("T")
    check(wheel().open)
    g.press("T")
    check(not wheel().open and #g.drawn == 0)
    g.press("T", 2)
    check(wheel().open, "holding closed it again")
end)

test("the arrows go through all ten in order and round, and only while it is open they are kept from the game", function()
    local g = start()
    g.press("T")
    for round = 1, 2 do
        for i, name in ipairs(ORDER) do
            check(g.texts[name], "not " .. name .. " in place " .. i)
            for _, other in ipairs(ORDER) do check(other == name or not g.texts[other], other .. " too") end
            g.press("RIGHT")
        end
    end
    check(g.texts.KORZAN)
    g.press("LEFT")
    check(g.texts.DERINGA, "does not go round to the left")
    check(g.calls["PAD::DISABLE_CONTROL_ACTION"] > 0, "the game sees the arrows")
    g.press("T")
    g.run(0.1)
    local before = g.calls["PAD::DISABLE_CONTROL_ACTION"]
    g.press("LEFT")
    g.run(0.5)
    check(g.calls["PAD::DISABLE_CONTROL_ACTION"] == before, "kept from the game although it is closed")
    g.press("T")
    check(g.texts.DERINGA, "does not remember the place")
end)

test("holding an arrow moves one place, not one a frame", function()
    local g = start()
    g.press("T")
    g.press("RIGHT", 1)
    check(g.texts.TOKMAR)
end)

test("W walks while the wheel is open, the arrows do not", function()
    local g = start({ arrows = true })
    g.press("T")
    g.hold("UP")
    g.run(1)
    -- The frame in which the arrow goes down is over before the mod can hold it back.
    near(g.pos[2], 0, 5 / 60 + 1e-6, "the arrow walks")
    g = start()
    g.press("T")
    g.hold("W")
    g.run(1)
    check(g.pos[2] > 4, "W does not walk")
end)

test("Enter on an alien that is not made yet says so and changes nothing", function()
    local g = start({ before = function(roster) for _, a in ipairs(roster) do if a.name == "TELVAR" or a.name == "IZBAR" then a.start = nil end end end }) -- all are made, so two are taken away
    g.press("T")
    for _, name in ipairs(ORDER) do
        if name == "TELVAR" or name == "IZBAR" then
            g.press("ENTER")
            check(g.texts[name .. " is not in the mod yet"], "no word about " .. name)
        end
        g.press("RIGHT")
    end
    g.run(3)
    check(g.calls["ENTITY::SET_ENTITY_VISIBLE"] == nil and g.calls["WEAPON::SET_CURRENT_PED_WEAPON"] == nil and g.free())
end)

test("ten different figures, each inside its box, in colours that exist", function()
    start()
    local seen, prefixes = {}, {}
    local file = assert(io.open("model/build.py"))
    local build = file:read("*a")
    file:close()
    local roster = require("@/roster")
    check(#roster == 10)
    for i, a in ipairs(roster) do
        check(a.name == ORDER[i] and a.id == a.name:lower() and #a.colours == 3 and a.colours[a.tint], a.id)
        check(#a.line <= 62, a.id .. ": the line is too long for the wheel")
        check(a.prefix:match("^%l%l_$") and not prefixes[a.prefix], a.id .. ": prefix")
        for _, other in ipairs({ "gs", "zf", "pw", "kv", "mh", "bl", "sw", "mn", "wb", "tn" }) do check(a.prefix ~= other .. "_", a.id .. " has a prefix of the spider mod") end
        prefixes[a.prefix] = true
        check(build:match("PREFIXES = %b()"):find("'" .. a.prefix .. "'", 1, true), a.prefix .. " is not in model/build.py")
        for _, c in ipairs(a.colours) do check(c:match("^%x%x%x%x%x%x$"), a.id .. ": " .. c) end
        local text = {}
        for _, s in ipairs(a.figure) do
            check(a.colours[s[1]] and s[6] > 0 and #s >= 6, a.id .. ": a bad stroke")
            check(math.max(math.abs(s[2]), math.abs(s[4])) + s[6] <= 0.72 and math.min(s[3], s[5]) - s[6] >= -0.02 and math.max(s[3], s[5]) + s[6] <= 1.04, a.id .. ": out of its box")
            table.insert(text, table.concat({ s[2], s[3], s[4], s[5] }, " "))
        end
        local all = table.concat(text, ",")
        check(not seen[all], a.id .. " looks like another one")
        seen[all] = true
    end
end)

test("everything on the screen stays on it, on every screen; also with the loader's plain letters", function()
    for _, plain in ipairs({ false, true }) do
        for _, size in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 3840, 2160 }, { 2560, 1080 }, { 1536, 864 } }) do
            local g = start({ plain_text = plain })
            vise.ui.viewport_size = function() return size[1], size[2] end
            local function texts(least)
                local n = 0
                for _, d in ipairs(g.drawn) do
                    if d[1] == "text_px" or d[1] == "text" then
                        n = n + 1
                        check(d[2] >= 0 and d[2] <= size[1] and d[3] >= 0 and d[3] <= size[2] - 12, tostring(d[4]) .. " is off the screen")
                    end
                end
                check(n >= least, "only " .. n .. " texts")
            end
            g.press("T")
            g.run(1)
            texts(3)
            g.press("Y")
            texts(20)
        end
    end
end)

test("Y opens the settings from the wheel, closes them, and T takes over from them", function()
    local g = start()
    g.press("T")
    g.press("Y")
    check(settings().open and not wheel().open)
    g.press("Y")
    check(not settings().open and #g.drawn == 0)
    g.press("T")
    g.press("Y")
    g.press("T")
    check(wheel().open and not settings().open)
end)

test("settings: every line can be reached and changed, stops or goes round, and is kept", function()
    local g = start()
    g.press("T")
    g.press("Y")
    local v = settings().values
    check(v.morph == "Auto" and v.energy == false and v.volume == 80 and v.help == true, "the first values")
    line(g, "Transformation")
    for _, want in ipairs({ "Long", "Short", "Off", "Auto", "Long" }) do g.press("RIGHT") check(v.morph == want, "not " .. want) end
    g.press("LEFT")
    check(v.morph == "Auto")
    g.press("LEFT")
    check(v.morph == "Off")
    line(g, "Energy runs out")
    g.press("RIGHT")
    check(v.energy == true)
    line(g, "Volume")
    for _ = 1, 5 do g.press("RIGHT") end
    check(v.volume == 100)
    for _ = 1, 15 do g.press("LEFT") end
    check(v.volume == 0)
    line(g, "Help text")
    g.press("ENTER")
    check(v.help == false)

    local again = start({ stored = g.stored })
    v = settings().values
    check(v.morph == "Off" and v.energy == true and v.volume == 0 and v.help == false, "not kept")
    again.press("T")
    again.press("Y")
    line(again, "Reset everything")
    again.press("LEFT")
    check(v.volume == 0, "left resets")
    again.press("RIGHT")
    check(v.morph == "Auto" and v.energy == false and v.volume == 80 and v.help == true, "not reset")
    start({ stored = again.stored })
    check(settings().values.volume == 80, "the reset is not kept")
end)

test("nonsense in the saved file is not used", function()
    start({ stored = { settings = { morph = "Huge", energy = 3, volume = 900, help = "yes" }, keys = { wheel = "T" } } })
    local v = settings().values
    check(v.morph == "Auto" and v.energy == false and v.volume == 80 and v.help == true)
    check(keys().name("wheel") == "T" and keys().name("power1") == "Left mouse")
    start({ stored = { settings = 5, keys = 7 } })
    check(settings().values.volume == 80 and keys().name("settings") == "Y")
    -- Two actions on one key.
    local two = {}
    start()
    for _, a in ipairs(keys().ACTIONS) do two[a.id] = a.default end
    two.power1 = two.wheel
    start({ stored = { keys = two } })
    check(keys().name("power1") == "Left mouse", "two on one key")
end)

test("another key for the wheel: the new one works, the old one does not, and it is kept", function()
    local g = start()
    g.press("T")
    g.press("Y")
    line(g, "Wheel, held: human")
    g.press("RIGHT")
    check(g.texts["press a key..."], "does not ask for a key")
    g.run(0.5)
    g.press("B")
    check(keys().name("wheel") == "B" and settings().open, "not on B")
    g.press("Y")
    g.press("T")
    check(not wheel().open, "T still opens it")
    g.press("B")
    check(wheel().open, "B does not open it")
    g = start({ stored = g.stored })
    g.press("B")
    check(wheel().open, "not kept")
end)

test("a key that belongs to another mod, the program or walking is refused with the reason; Esc leaves it", function()
    local g = start()
    g.press("T")
    g.press("Y")
    line(g, "Power 1")
    g.press("ENTER")
    for _, case in ipairs({ { "F3", "spider" }, { "F8", "program" }, { "M", "superman" }, { "W", "walking" }, { "UP", "walking" }, { "ENTER", "choosing" } }) do
        g.press(case[1])
        local said = false
        for text in pairs(g.texts) do said = said or text:find(case[2], 1, true) and text:find("Choose another key", 1, true) end
        check(said and keys().waiting == "power1", case[1] .. " is not refused")
        check(g.texts["Esc: leave it as it is"] and not g.texts["Y: close"], "says that Y closes, but Y would be taken")
    end
    g.press("ESC")
    check(keys().waiting == nil and keys().name("power1") == "Left mouse" and settings().open)
    -- Left while a key is waited for: nothing goes on waiting.
    g.press("ENTER")
    check(keys().waiting == "power1")
    settings().show(false)
    g.run(0.1)
    g.press("T")
    check(wheel().open, "the keys are dead")
end)

test("a key that is in use changes places; no key is ever on two actions", function()
    local g = start()
    g.press("T")
    g.press("Y")
    line(g, "Power 3")
    g.press("ENTER")
    g.press("G")
    check(keys().name("power3") == "G" and keys().name("ultimate") == "E")
    -- The key of the menu itself, too.
    line(g, "Great power")
    g.press("ENTER")
    g.press("Y")
    check(keys().name("ultimate") == "Y" and keys().name("settings") == "E" and settings().open)
    g.press("E")
    check(not settings().open)
    local seen = {}
    for _, a in ipairs(keys().ACTIONS) do
        local name = keys().name(a.id)
        check(name and not seen[name], "two on " .. tostring(name))
        seen[name] = true
    end
end)

test("a key that is held down while another one is asked for is not taken", function()
    local g = start()
    g.press("T")
    g.press("Y")
    line(g, "Power 1")
    g.hold("W") -- walking on
    g.hold("B") -- never asked about before
    g.press("ENTER")
    g.run(0.3)
    check(keys().waiting == "power1" and keys().name("power1") == "Left mouse", "took a key that was down already")
end)

H.finish()
