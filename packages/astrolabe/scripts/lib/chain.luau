-- A row of pieces, each hanging from the end of the one before: a tail, a whip. Every piece turns towards the way it is
-- given, the later ones more slowly, and is pulled along by what is before it.
-- Pure math, no game calls. Written in the subset shared by Luau and Lua 5.1 so the tests can run outside the game.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross, mix = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix

local Chain = {}

local FAR = 3 -- metres: whoever is moved further in one frame was put elsewhere
local ROUND = 0.03 -- metres a piece stays over the ground

-- `longs`: how long each piece is, metres. `fast`: how fast the first one turns, times a second; `slower`: what the
-- next one has of that. `loose`: 0 to 1, how much of it is dragged behind.
function Chain.new(longs, fast, slower, loose) return { longs = longs, fast = fast, slower = slower, loose = loose, joints = nil } end

function Chain.reset(c) c.joints = nil end

-- `at`: where it grows out; `way(k)`: which way the piece points that is `k` of the way to the end, 0 to 1. `right`: a
-- way across it. `floor`: how high the ground is, or nil. Returns { at, x, y, z } for every piece, y along it.
function Chain.step(c, at, way, right, dt, floor)
    local n = #c.longs
    if c.joints and len(sub(at, c.joints[1])) > FAR then c.joints = nil end
    local old, joints, out = c.joints, { at }, {}
    for i, long in ipairs(c.longs) do
        local want = norm(way(n > 1 and (i - 1) / (n - 1) or 0))
        local d = want
        if old then
            local rate = c.fast * c.slower ^ (i - 1)
            -- Where it pointed, and where it points when its end stays behind.
            local was, dragged = norm(sub(old[i + 1], old[i])), norm(sub(old[i + 1], joints[i]))
            d = norm(add(mix(mix(was, dragged, c.loose), want, 1 - math.exp(-rate * dt)), want, 1e-3))
        end
        local to = add(joints[i], d, long)
        if floor and to[3] < floor + ROUND then
            local down = math.max(-1, math.min(1, (floor + ROUND - joints[i][3]) / long))
            local flat = norm({ d[1], d[2], 1e-6 })
            local wide = math.sqrt(1 - down * down)
            d = { flat[1] * wide, flat[2] * wide, down }
            to = add(joints[i], d, long)
        end
        joints[i + 1] = to
        local x = add(right, d, -dot(right, d))
        x = len(x) > 0.05 and norm(x) or norm(cross(d, math.abs(d[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }))
        out[i] = { at = joints[i], x = x, y = d, z = cross(x, d) }
    end
    c.joints = joints
    return out
end

-- Where its end is; nil before the first step.
function Chain.tip(c) return c.joints and c.joints[#c.joints] end

return Chain
