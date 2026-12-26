-- Which key does what, and which keys went down in this frame.
-- Keys.read runs in vise.on_tick, first thing.
--
-- Every script has its own view of the keyboard, so reading a key here takes it from nobody.

local Game = require("@/game")

local Keys = {}

local STORE = "keys"

-- The keys that cannot be changed.
local FIXED = { left = 0x25, up = 0x26, right = 0x27, down = 0x28, enter = 0x0D, escape = 0x1B }

-- What can be put on another key, in the order the settings show it.
Keys.ACTIONS = {
    { id = "wheel", label = "Wheel, held: human", default = 0x54 },
    { id = "settings", label = "Settings", default = 0x59 },
    { id = "power1", label = "Power 1", default = 0x01 },
    { id = "power2", label = "Power 2", default = 0x02 },
    { id = "power3", label = "Power 3", default = 0x45 },
    { id = "ultimate", label = "Great power", default = 0x47 },
    { id = "jump", label = "Up, leap", default = 0x20 },
    { id = "sprint", label = "Fast", default = 0x10 },
    { id = "dive", label = "Down, glide", default = 0x11 },
}

-- The keys that may be used, and what they are called.
local NAMES = {
    [0x01] = "Left mouse", [0x02] = "Right mouse", [0x05] = "Mouse 4", [0x06] = "Mouse 5",
    [0x08] = "Backspace", [0x09] = "Tab", [0x10] = "Shift", [0x11] = "Ctrl", [0x12] = "Alt", [0x14] = "Caps Lock", [0x20] = "Space",
    [0x21] = "Page Up", [0x22] = "Page Down", [0x23] = "End", [0x24] = "Home", [0x2D] = "Insert", [0x2E] = "Delete",
}
for _, c in ipairs({ "B", "C", "E", "F", "G", "H", "I", "J", "K", "L", "N", "O", "Q", "R", "T", "U", "V", "X", "Y", "4", "6", "7", "8", "9", "0" }) do
    NAMES[c:byte()] = c
end

-- The keys that already mean something else, and to whom.
local TAKEN = {}
local function taken(keys, who) for _, vk in ipairs(keys) do TAKEN[vk] = who end end
taken({ 0x70, 0x71, 0x72 }, "the spider mod uses it") -- F1 to F3
taken({ 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7A }, "the program that runs the game uses it") -- F5 to F11
taken({ 0x04, 0x50, 0x31, 0x32, 0x33, 0x35, 0x4D, 0x5A }, "the superman mod uses it") -- middle mouse, P, 1, 2, 3, 5, M, Z
taken({ 0x57, 0x41, 0x53, 0x44, FIXED.left, FIXED.up, FIXED.right, FIXED.down }, "it is for walking")
taken({ FIXED.enter }, "it is for choosing")

-- Always looked at in the same order, so that two keys pressed at once give the same answer.
local ALL = {}
for vk = 1, 255 do if NAMES[vk] or TAKEN[vk] then table.insert(ALL, vk) end end

Keys.pressed = {} -- action or fixed key -> went down in this frame
Keys.NONE = { pressed = {}, held = function() return false end, way = function() return 0, 0 end } -- for a frame in which no key may do anything
Keys.waiting = nil -- the action that gets the next key
local bound = {} -- action -> key

function Keys.reset()
    for _, a in ipairs(Keys.ACTIONS) do bound[a.id] = a.default end
end

local function save() pcall(vise.storage.set, STORE, bound) end
Keys.save = save

-- Takes over what was saved, unless something in it makes no sense.
function Keys.load()
    Keys.reset()
    local ok, saved = pcall(vise.storage.get, STORE)
    if not ok or type(saved) ~= "table" then return end
    local seen = {}
    for _, a in ipairs(Keys.ACTIONS) do
        local vk = saved[a.id]
        if NAMES[vk or 0] == nil or seen[vk] then
            Game.log("the saved keys make no sense, using the usual ones")
            return
        end
        seen[vk] = true
    end
    for _, a in ipairs(Keys.ACTIONS) do bound[a.id] = saved[a.id] end
end

function Keys.name(id) return NAMES[bound[id]] end
function Keys.held(id) return vise.input.is_down(bound[id]) == true end

-- Whether an arrow key is down.
function Keys.arrow()
    for _, id in ipairs({ "left", "right", "up", "down" }) do
        if vise.input.is_down(FIXED[id]) then return true end
    end
    return false
end

-- What the game itself does with the keys of the powers: fists, weapons, cover, talking to people.
local FISTS = { "INPUT_ATTACK", "INPUT_ATTACK2", "INPUT_AIM", "INPUT_MELEE_ATTACK", "INPUT_MELEE_ATTACK_LIGHT", "INPUT_MELEE_ATTACK_HEAVY", "INPUT_MELEE_ATTACK_ALTERNATE",
    "INPUT_MELEE_ATTACK1", "INPUT_MELEE_ATTACK2", "INPUT_MELEE_BLOCK", "INPUT_RELOAD", "INPUT_COVER", "INPUT_CONTEXT", "INPUT_CONTEXT_SECONDARY",
    "INPUT_OPEN_WHEEL_MENU", "INPUT_NEXT_WEAPON", "INPUT_PREV_WEAPON" }
local fists = nil

-- Keeps those from the game for this frame.
function Keys.hold_fists()
    if fists == nil then
        fists = {}
        for i, name in ipairs(FISTS) do fists[i] = vise.joaat(name) end
    end
    for _, control in ipairs(fists) do Game.call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, true) end
end

-- Keeps one more of the game's actions from it for this frame.
function Keys.keep(control) Game.call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(control), true) end

-- Where W, A, S, D and the arrow keys point: right and ahead, -1 to 1.
function Keys.way()
    local function down(letter, id) return (vise.input.is_down(letter:byte()) or vise.input.is_down(FIXED[id])) and 1 or 0 end
    return down("D", "right") - down("A", "left"), down("W", "up") - down("S", "down")
end

-- Where the arrow keys point: right and back, -1 to 1.
function Keys.steer()
    local function down(id) return vise.input.is_down(FIXED[id]) and 1 or 0 end
    return down("right") - down("left"), down("down") - down("up")
end

-- Gives an action another key. One that had this key already gets the old one instead.
local function bind(id, vk)
    for other, had in pairs(bound) do if had == vk then bound[other] = bound[id] end end
    bound[id] = vk
    save()
    Game.log(id .. " is now on " .. NAMES[vk])
end

-- Waits for a key for this action.
function Keys.capture(id)
    -- A key that is asked about for the first time counts as pressed when it is held down.
    for _, vk in ipairs(ALL) do vise.input.just_pressed(vk) end
    Keys.waiting = id
end

-- Returns why the key that was pressed cannot be had, or nil.
local function wait()
    if vise.input.just_pressed(FIXED.escape) then
        Keys.waiting = nil
        return nil
    end
    for _, vk in ipairs(ALL) do
        if vise.input.just_pressed(vk) then
            if TAKEN[vk] then return "Choose another key: " .. TAKEN[vk] end
            bind(Keys.waiting, vk)
            Keys.waiting = nil
            return nil
        end
    end
    return nil
end

-- Every frame, also as a human. While a key is waited for, no key does what it usually does.
function Keys.read()
    Keys.pressed = {}
    if Keys.waiting then return wait() end
    for id, vk in pairs(FIXED) do Keys.pressed[id] = vise.input.just_pressed(vk) == true end
    for id, vk in pairs(bound) do Keys.pressed[id] = vise.input.just_pressed(vk) == true end
    return nil
end

return Keys
