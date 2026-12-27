-- How often an alien can use its powers, its energy, and the display of both.
-- Powers.new and what it gives run in vise.on_tick; hud only draws.

local Draw = require("@/draw")
local Keys = require("@/keys")
local Settings = require("@/settings")

local Powers = {}

local REST, FILLS = 1.0, 0.10 -- seconds without a power until the energy comes back, and how much of it in a second
local AWAKE = 0.35 -- once it is empty, no power works until there is this much again
local BRASS, STONE, PALE, GREY = { 0.86, 0.62, 0.24 }, { 1, 0.55, 0.12 }, { 0.94, 0.92, 0.88 }, { 0.70, 0.68, 0.66 }
local DARK = { 0.03, 0.03, 0.05 } -- behind the words: the street under them may be as pale as they are
local LOW = 124 -- pixels up from the lower edge, of 1080: the loader writes "Outdated VISE" under that
local ROW, WIDE, KEY = 31, 310, 112 -- pixels: a line of the list, its whole width, the box with the key

-- `list`: { { id = action in lib/keys.luau, name, wait = seconds between two uses, cost = share of the energy,
-- drain = the same for every second it is held, free = true when it works without any energy left }, ... }
function Powers.new(list)
    local P = { list = list }
    local by, waits = {}, {} -- id -> its line, and seconds until it can be used again
    for _, p in ipairs(list) do by[p.id] = p end
    local energy, rested, empty = 1, 0, false

    function P.reset() waits, energy, rested, empty = {}, 1, 0, false end

    function P.energy() return Settings.values.energy and energy or 1 end

    -- Whether it can be used now; if not, a word for the player when there is something to say.
    function P.can(id)
        if Settings.values.energy and not by[id].free and (empty or energy < math.min(by[id].cost or 0, AWAKE)) then return false, "Out of energy, wait a bit" end
        return (waits[id] or 0) <= 0
    end

    local function spend(share)
        energy, rested = math.max(0, energy - share), 0
        empty = empty or energy <= 0
    end

    function P.use(id)
        waits[id] = by[id].wait
        spend(by[id].cost or 0)
    end

    -- For one that is held, every frame. False when there is nothing left for it.
    function P.hold(id, dt)
        spend(by[id].drain * dt)
        return not (Settings.values.energy and empty)
    end

    function P.tick(dt)
        for id, left in pairs(waits) do waits[id] = left > dt and left - dt or nil end
        rested = rested + dt
        if rested > REST then energy = math.min(1, energy + FILLS * dt) end
        empty = empty and energy < AWAKE
    end

    -- The keys and what is on them, at the right edge; the energy as the three rings of the astrolabe.
    function P.hud(tint)
        local w, h = vise.ui.viewport_size()
        local s = h / 1080
        Draw.dot(w / 2, h / 2, 4 * s, { 0, 0, 0 }, 0.35)
        Draw.dot(w / 2, h / 2, 2.5 * s, PALE, 0.8) -- where the powers go
        local x, y = w - 36 * s, h - LOW * s
        if Settings.values.energy then
            local mx, my = x - 34 * s, y - 34 * s
            Draw.dot(mx, my, 50 * s, DARK, 0.6)
            for ring = 1, 3 do
                local full = math.max(0, math.min(1, energy * 3 - (ring - 1)))
                Draw.arc(mx, my, (12 + 10 * ring) * s, 0, 2 * math.pi, 5 * s, BRASS, 0.15 + 0.85 * full)
            end
            Draw.dot(mx, my, 9 * s, empty and GREY or STONE, 1)
            y = y - 100 * s
        end
        local bright = { 0.3 + 0.7 * tint[1], 0.3 + 0.7 * tint[2], 0.3 + 0.7 * tint[3] } -- some tints are dark ones
        local rows = {}
        for _, p in ipairs(list) do
            if Settings.values.help or (waits[p.id] or 0) > 1 then table.insert(rows, p) end
        end
        if #rows == 0 then return end
        local top, left = y - (#rows * ROW + 8) * s, x - (WIDE - 24) * s
        vise.ui.draw_rect(left - 12 * s, top, WIDE * s, (#rows * ROW + 8) * s, DARK[1], DARK[2], DARK[3], 0.6, 8 * s)
        for i, p in ipairs(rows) do
            local wait = waits[p.id] or 0
            local ready = wait <= 0 and not (Settings.values.energy and empty)
            local at = top + (4 + (i - 1) * ROW) * s
            vise.ui.draw_rect(left - 5 * s, at + 3 * s, KEY * s, (ROW - 6) * s, PALE[1], PALE[2], PALE[3], 0.16, 5 * s)
            Draw.text(left + (KEY / 2 - 5) * s, at + 4 * s, wait > 1 and string.format("%d s", math.ceil(wait)) or Keys.name(p.id), 16 * s, PALE, 1, "center", true)
            Draw.text(x, at + 3 * s, p.name, 18 * s, ready and bright or GREY, 1, "right", true)
        end
    end

    return P
end

return Powers
