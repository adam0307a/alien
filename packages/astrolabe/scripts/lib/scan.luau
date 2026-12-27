-- What a look round finds: a ring of light runs out over the ground, and whatever it passes gets a mark on the screen
-- that stays with it for a while. Pure math; the caller draws the lines and the words.

local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm

local Scan = {}

Scan.REACH = 40 -- metres
local FAST = 38 -- metres a second the ring grows
local STAYS, FADES = 11, 1.2 -- seconds
local MOST = 30 -- marks
local RING = 40 -- pieces of the ring
local NEAR = 0.15 -- metres before the camera
local AMBER, GREEN, RED, PALE = { 1, 0.85, 0.54 }, { 0.45, 0.80, 0.66 }, { 1, 0.32, 0.22 }, { 0.93, 0.93, 0.90 }

function Scan.new(at) return { at = at, t = 0, marks = {} } end

-- Whether it is over.
function Scan.tick(s, dt)
    s.t = s.t + dt
    for i = #s.marks, 1, -1 do if s.t > s.marks[i].t + STAYS then table.remove(s.marks, i) end end
    return s.t > Scan.REACH / FAST + STAYS
end

function Scan.radius(s) return math.min(Scan.REACH, s.t * FAST) end

-- Something is at `at`; `what`: "car", "person" or "foe". True when the ring has just reached it.
function Scan.pass(s, e, what, at)
    for _, m in ipairs(s.marks) do if m.e == e then return false end end
    local far = len(sub(at, s.at))
    if #s.marks >= MOST or far > Scan.radius(s) or s.t > Scan.REACH / FAST + 0.4 then return false end
    table.insert(s.marks, { e = e, what = what, at = at, t = s.t })
    return true
end

-- Everything that is to be drawn: lines { x1, y1, x2, y2, colour, alpha, thick } and words { x, y, text, colour, alpha }.
-- `view`: lib/film.luau; `from`: where the player is.
function Scan.draw(s, view, from, w, h)
    local f = norm(view.dir)
    local right = norm({ f[2], -f[1], 0 })
    local up = Gait.cross(right, f)
    local scale = h / 2 / math.tan(math.rad(view.fov) / 2)
    local function seen(p)
        local d = sub(p, view.at)
        local z = dot(d, f)
        if z < NEAR then return nil end
        return w / 2 + dot(d, right) / z * scale, h / 2 - dot(d, up) / z * scale, z
    end
    local lines, words = {}, {}
    local function line(x1, y1, x2, y2, c, a, thick) table.insert(lines, { x1, y1, x2, y2, c, a, thick }) end

    local r = s.t * FAST
    if r < Scan.REACH then
        local px, py
        for i = 0, RING do
            local a = i * 2 * math.pi / RING
            local x, y = seen(add(s.at, { math.cos(a) * r, math.sin(a) * r, 0.05 }))
            if x and px then line(px, py, x, y, AMBER, 0.85 * (1 - r / Scan.REACH) + 0.1, h * 0.0028) end
            px, py = x, y
        end
    end
    for _, m in ipairs(s.marks) do
        local x, y, z = seen(m.at)
        if x and x > -w * 0.1 and x < w * 1.1 then
            local age = s.t - m.t
            local a = 0.9 * math.min(1, age / 0.12) * math.min(1, (STAYS - age) / FADES)
            local c = m.what == "foe" and RED or m.what == "car" and AMBER or GREEN
            local big = 1 + 1.2 * math.max(0, 1 - age / 0.25) -- it closes round what it has found
            local half = math.max(h * 0.010, (m.what == "car" and 1.25 or 0.62) * scale / z) * big
            local high = m.what == "car" and half * 0.72 or half * 1.45
            half, high = math.min(half, h * 0.6), math.min(high, h * 0.6)
            local corner, thick = 0.32, h * 0.0024
            for sx = -1, 1, 2 do
                for sy = -1, 1, 2 do
                    local cx, cy = x + sx * half, y + sy * high
                    line(cx, cy, cx - sx * half * corner, cy, c, a, thick)
                    line(cx, cy, cx, cy - sy * high * corner, c, a, thick)
                end
            end
            local far = len(sub(m.at, from))
            table.insert(words, { x, y + high + h * 0.006, (m.note and m.note .. "  " or "") .. string.format("%d m", math.floor(far + 0.5)), m.what == "foe" and RED or PALE, a })
        end
    end
    return lines, words
end

return Scan
