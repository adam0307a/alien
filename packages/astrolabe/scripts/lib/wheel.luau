-- The wheel to choose an alien: the upper half of an astrolabe at the bottom of the screen, a figure
-- in each of its ten places, and the chosen one large in the middle.
-- Wheel.tick runs in vise.on_tick; Wheel.hud only draws.

local Draw = require("@/draw")
local Keys = require("@/keys")
local Roster = require("@/roster")
local Settings = require("@/settings")

local Wheel = {}

local TURN_RATE = 14 -- how fast the pointer follows
local RISE_RATE = 12 -- how fast the wheel comes up
-- Pixels on a screen 1080 high.
local LOW, RING, BAND = 26, 350, 52 -- the centre above the edge; the circle the figures stand on; half the width of their ring
local SMALL, BIG = 74, 172
local BRASS, DARK, NIGHT = { 0.86, 0.62, 0.24 }, { 0.40, 0.29, 0.14 }, { 0.05, 0.04, 0.07 }
local PALE, FAINT = { 0.72, 0.66, 0.54 }, { 0.44, 0.40, 0.36 }

Wheel.open = false
Wheel.at = 1 -- number of the chosen alien
local pointer, risen = nil, 0
local now = nil -- the alien the player is

local function angle_of(i) return math.pi * (1 - (i - 0.5) / #Roster) end

function Wheel.playable(alien) return alien.start ~= nil end

function Wheel.show(on)
    if on and not Wheel.open then pointer, risen = angle_of(Wheel.at), 0 end
    Wheel.open = on
end

-- `worn`: the alien the player is, or nil. Returns the one that was chosen with Enter.
function Wheel.tick(dt, worn)
    now = worn
    if not Wheel.open then return nil end
    Settings.hold_arrows()
    if Keys.pressed.left then Wheel.at = (Wheel.at - 2) % #Roster + 1 end
    if Keys.pressed.right then Wheel.at = Wheel.at % #Roster + 1 end
    pointer = pointer + (angle_of(Wheel.at) - pointer) * (1 - math.exp(-TURN_RATE * dt))
    risen = risen + (1 - risen) * (1 - math.exp(-RISE_RATE * dt))
    return Keys.pressed.enter and Roster[Wheel.at] or nil
end

function Wheel.hud()
    if not Wheel.open then return end
    local w, h = vise.ui.viewport_size()
    local s = h / 1080
    local x, y = w / 2, h - LOW * s + (1 - risen) * (RING + 2 * BAND) * s
    local chosen = Roster[Wheel.at]
    local tint = Draw.colour(chosen.colours[chosen.tint])

    -- The plate, its three rings and the notches on them.
    Draw.dot(x, y, (RING + BAND) * s, NIGHT, 0.88)
    Draw.arc(x, y, (RING + BAND) * s, 0, math.pi, 4 * s, BRASS, 1)
    Draw.arc(x, y, (RING - BAND) * s, 0, math.pi, 3 * s, BRASS, 1)
    Draw.arc(x, y, (RING - BAND - 12) * s, 0, math.pi, 1.5 * s, DARK, 1)
    for i = 0, 60 do
        local t = math.pi * i / 60
        local c, up = math.cos(t), -math.sin(t)
        local from, to = RING + BAND - (i % 6 == 0 and 18 or 9), RING + BAND
        vise.ui.draw_line(x + c * from * s, y + up * from * s, x + c * to * s, y + up * to * s, BRASS[1], BRASS[2], BRASS[3], 0.8, 2 * s)
    end

    -- The pointer: from the inner ring to the place of the chosen one, with an amber stone.
    local c, up = math.cos(pointer), -math.sin(pointer)
    Draw.dot(x + c * RING * s, y + up * RING * s, (BAND - 7) * s, { tint[1] * 0.35, tint[2] * 0.35, tint[3] * 0.35 }, 1)
    local stone = (RING - BAND - 12) * s
    Draw.dot(x + c * stone, y + up * stone, 9 * s, BRASS, 1)
    Draw.dot(x + c * stone, y + up * stone, 6 * s, { 1, 0.55, 0.12 }, 1)

    for i, alien in ipairs(Roster) do
        local t = angle_of(i)
        local own = Draw.colour(alien.colours[alien.tint])
        local colour = i == Wheel.at and own or Wheel.playable(alien) and PALE or FAINT
        Draw.figure(alien.figure, x + math.cos(t) * RING * s, y - math.sin(t) * RING * s + SMALL / 2 * s, SMALL * s, function() return colour end, 1)
    end

    -- The chosen one, first a little larger in its bright colour, so that dark bodies stand out.
    local feet = y - 104 * s
    Draw.figure(chosen.figure, x, feet, BIG * s, function() return tint end, 1, 2.5 * s)
    Draw.figure(chosen.figure, x, feet, BIG * s, function(k) return Draw.colour(chosen.colours[k]) end, 1)
    Draw.text(x, y - 92 * s, chosen.name, 34 * s, tint, 1, "center", true)
    Draw.text(x, y - 54 * s, chosen.line, 17 * s, { 0.94, 0.92, 0.88 }, 1, "center")
    local word = now == chosen and "This is you" or not Wheel.playable(chosen) and "Not in the mod yet"
        or Settings.values.help and "Left / Right: choose   Enter: become   " .. Keys.name("wheel") .. ": close   " .. Keys.name("settings") .. ": settings"
    if word then Draw.text(x, y - 28 * s, word, 15 * s, { 0.72, 0.70, 0.74 }, 1, "center") end
end

return Wheel
