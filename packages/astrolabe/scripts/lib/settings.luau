-- The settings, the menu that changes them, and their file.
-- Settings.tick runs in vise.on_tick; Settings.hud only draws.

local Game = require("@/game")
local Keys = require("@/keys")
local Draw = require("@/draw")

local Settings = {}

local STORE = "settings"
-- What the arrow keys do in the game itself: phone, map size, character wheel, headlights...
local ARROW_CONTROLS = { 0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xE8342FF2, 0x580C4473, 0xF1301666 }
-- And, for those who have put it on them, walking: to the right, and back. W walks with the same two.
local WALK_CONTROLS = { 0x4D8FB4C1, 0xFDA83190 }

local function percent(v) return string.format("%d%%", v) end
local function on_off(v) return v and "On" or "Off" end

-- Switches have neither `step` nor `choices`; rows with `step` go from `lo` to `hi`.
local ROWS = {
    { id = "morph", label = "Transformation", default = "Auto", choices = { "Auto", "Long", "Short", "Off" },
        show = function(v) return v == "Auto" and "First one long" or v end },
    { id = "energy", label = "Energy runs out", default = false, show = on_off },
    { id = "volume", label = "Volume", default = 80, lo = 0, hi = 100, step = 10, show = percent },
    { id = "help", label = "Help text", default = true, show = on_off },
}
for _, a in ipairs(Keys.ACTIONS) do table.insert(ROWS, { key = a.id, label = a.label }) end
table.insert(ROWS, { label = "Reset everything", reset = true })

Settings.values = {}
Settings.open = false
local row = 1
local word = nil -- why a key cannot be had

local function number_of(list, v)
    for i, x in ipairs(list) do if x == v then return i end end
end

local function set_defaults()
    for _, r in ipairs(ROWS) do
        if r.id then Settings.values[r.id] = r.default end
    end
end

local function save() pcall(vise.storage.set, STORE, Settings.values) end

local function fits(r, v)
    if type(v) ~= type(r.default) then return false end
    if r.choices then return number_of(r.choices, v) ~= nil end
    return r.step == nil or v >= r.lo and v <= r.hi
end

-- Takes over what was saved, except values that make no sense.
function Settings.load()
    set_defaults()
    Keys.load()
    local ok, saved = pcall(vise.storage.get, STORE)
    if not ok or type(saved) ~= "table" then return end
    for _, r in ipairs(ROWS) do
        if r.id and fits(r, saved[r.id]) then Settings.values[r.id] = saved[r.id] end
    end
end

local function change(r, way)
    if r.reset then
        if way < 0 then return end
        set_defaults()
        Keys.reset()
        Keys.save()
    elseif r.key then
        if way > 0 then Keys.capture(r.key) end
        return
    elseif r.choices then
        local at = number_of(r.choices, Settings.values[r.id])
        Settings.values[r.id] = r.choices[(at - 1 + way) % #r.choices + 1]
    elseif r.step then
        Settings.values[r.id] = math.max(r.lo, math.min(r.hi, Settings.values[r.id] + way * r.step))
    else
        Settings.values[r.id] = not Settings.values[r.id]
    end
    save()
end

-- Keeps the arrow keys from the game for this frame. W goes on walking until an arrow is down.
function Settings.hold_arrows()
    for _, controls in ipairs({ ARROW_CONTROLS, Keys.arrow() and WALK_CONTROLS or {} }) do
        for _, control in ipairs(controls) do Game.call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, true) end
    end
end

-- The arrow keys walk like W, A, S and D, whatever the game itself has on them.
function Settings.walk_arrows()
    if not Keys.arrow() then return end
    for _, control in ipairs(ARROW_CONTROLS) do Game.call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, true) end
    local right, back = Keys.steer()
    for i, value in ipairs({ right, back }) do
        if value ~= 0 then Game.call("PAD::SET_CONTROL_VALUE_NEXT_FRAME", "i32,u32,f32->b", 0, WALK_CONTROLS[i], value) end
    end
end

function Settings.show(on)
    Settings.open, word = on, nil
    if not on then Keys.waiting = nil end
end

-- `problem`: what Keys.read answered.
function Settings.tick(problem)
    if not Settings.open then return end
    Settings.hold_arrows()
    if Keys.waiting then
        word = problem or word
        return
    end
    local pressed = Keys.pressed
    if pressed.up then row = (row - 2) % #ROWS + 1 end
    if pressed.down then row = row % #ROWS + 1 end
    if pressed.up or pressed.down then word = nil end
    if pressed.left then change(ROWS[row], -1) elseif pressed.right or pressed.enter then change(ROWS[row], 1) end
    if Keys.waiting then word = nil end
end

function Settings.hud()
    if not Settings.open then return end
    local w, h = vise.ui.viewport_size()
    local s = h / 1080
    local width, line = 430 * s, 30 * s
    local x, y = w - width - 40 * s, h * 0.16
    vise.ui.draw_rect(x, y, width, line * (#ROWS + 3) + 16 * s, 0.05, 0.04, 0.07, 0.90, 10 * s)
    vise.ui.draw_rect(x, y, width, 4 * s, 0.86, 0.62, 0.24, 1, 2 * s)
    Draw.text(x + 18 * s, y + 14 * s, "ASTROLABE SETTINGS", 19 * s, { 1, 0.86, 0.56 }, 1, "left", true)
    for i, r in ipairs(ROWS) do
        local at = y + 18 * s + line * i
        if i == row then vise.ui.draw_rect(x + 8 * s, at - 4 * s, width - 16 * s, line - 2 * s, 0.42, 0.28, 0.62, 0.70, 5 * s) end
        Draw.text(x + 18 * s, at, r.label, 17 * s, { 1, 1, 1 }, 1)
        local value = r.id and "< " .. r.show(Settings.values[r.id]) .. " >"
            or r.key and (Keys.waiting == r.key and "press a key..." or Keys.name(r.key))
        if value then Draw.text(x + width - 18 * s, at, value, 17 * s, { 1, 0.86, 0.56 }, 1, "right") end
    end
    local below = y + 22 * s + line * (#ROWS + 1)
    Draw.text(x + 18 * s, below, word or Keys.waiting and "Press the new key" or "Up / Down: choose  |  Left / Right: change", 15 * s, { 0.75, 0.75, 0.80 }, 1)
    Draw.text(x + 18 * s, below + 24 * s, Keys.waiting and "Esc: leave it as it is" or Keys.name("settings") .. ": close", 15 * s, { 0.75, 0.75, 0.80 }, 1)
end

return Settings
