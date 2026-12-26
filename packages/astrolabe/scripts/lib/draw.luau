-- Drawing on the screen, for vise.ui.on_hud only.

local Draw = {}

local ALIGN = { left = 0, center = 1, right = 2 }
local PLAIN_HIGH = 13 -- pixels: the size of the letters the loader draws when it cannot do others

local colours = {} -- those worked out already: the wheel asks for a hundred in every frame

-- "8A5BFF" to { red, green, blue } from 0 to 1. The same table every time: not to be changed.
function Draw.colour(hex)
    local c = colours[hex]
    if c == nil then
        c = {}
        for k = 1, 3 do c[k] = tonumber(hex:sub(k * 2 - 1, k * 2), 16) / 255 end
        colours[hex] = c
    end
    return c
end

-- The letters are ASCII only: the loader's plain letters have no others.
function Draw.text(x, y, text, size, c, a, align, bold)
    align = align or "left"
    if vise.ui.draw_text_px and vise.ui.draw_text_px(x, y, text, size, c[1], c[2], c[3], a, bold and 2 or 0, ALIGN[align]) then return end
    local wide = vise.ui.measure_text(text)
    if align == "center" then x = x - wide / 2 elseif align == "right" then x = x - wide end
    vise.ui.draw_text(x, y + (size - PLAIN_HIGH) / 2, text, c[1], c[2], c[3], a)
end

function Draw.dot(x, y, r, c, a) vise.ui.draw_rect(x - r, y - r, 2 * r, 2 * r, c[1], c[2], c[3], a, r) end

-- Part of a circle; angles in radians, 0 to the right, pi / 2 up.
function Draw.arc(x, y, r, from, to, thick, c, a)
    local pieces = math.max(2, math.ceil(math.abs(to - from) / 0.09))
    local px, py = x + math.cos(from) * r, y - math.sin(from) * r
    for i = 1, pieces do
        local t = from + (to - from) * i / pieces
        local qx, qy = x + math.cos(t) * r, y - math.sin(t) * r
        vise.ui.draw_line(px, py, qx, qy, c[1], c[2], c[3], a, thick)
        px, py = qx, qy
    end
end

-- A figure made of strokes with round ends: { colour, x1, y1, x2, y2, r }, in a box one unit high,
-- x from its middle, y up from its feet; with `true` behind them a square instead, 2 r wide.
-- `paint(colour number)` gives the colour; `more`: pixels added round every stroke.
function Draw.figure(strokes, x, y, high, paint, a, more)
    for _, s in ipairs(strokes) do
        local c = paint(s[1])
        local r = s[6] * high + (more or 0)
        local x1, y1, x2, y2 = x + s[2] * high, y - s[3] * high, x + s[4] * high, y - s[5] * high
        if s[7] then
            vise.ui.draw_rect(x1 - r, y1 - r, 2 * r, 2 * r, c[1], c[2], c[3], a, 0)
        elseif x1 == x2 and y1 == y2 then
            Draw.dot(x1, y1, r, c, a)
        else
            vise.ui.draw_line(x1, y1, x2, y2, c[1], c[2], c[3], a, 2 * r)
            Draw.dot(x1, y1, r, c, a)
            Draw.dot(x2, y2, r, c, a)
        end
    end
end

return Draw
