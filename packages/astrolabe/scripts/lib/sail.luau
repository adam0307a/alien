-- Two wings, each one sheet with four ribs: the pieces hang on each other along the ribs like the leaves of a folding
-- screen. Spread they are one sheet that beats in a wave from her back to the tip; shut they lie in folds round her like
-- a cloak. Pure math, no game calls. The widths are those in model/velara.py.
--
-- How a wing lies is told by which way each of its pieces points, seen from above her head: 0 straight out to the side,
-- a quarter turn ahead of her, and less than nothing behind her.

local Gait = require("@/gait")
local add, dot, norm, cross, mix, rotate = Gait.add, Gait.dot, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Sail = {}

Sail.WIDTHS = { 0.40, 0.62, 0.72, 0.73 }
local ROOT = { 0.045, -0.115, -0.020 } -- from the neck to the first rib: out, ahead, up along her back
local CLOAK = { -0.52, 1.80, -1.35, 1.63 } -- how the pieces lie when she stands there
local DROPS, FLARE = { 0, 0.020, 0.050, 0.080 }, 0.085 -- metres each lies lower then; how far the hem stands off
local HANGS = { 0.42, 0.20, 0.12, 0.06 } -- radians its upper edge falls away from her neck then
local DIVE = { -0.55, -0.80, -0.95, -1.05 } -- held together over her back
local BEAT, LAG = { 0.46, 0.60, 0.74, 0.90 }, 0.55 -- radians each piece beats up and down; how much later the next one does
local FOLLOWS = { 17, 14, 11, 9 } -- how fast each comes after what it is told, times a second
local DOWN = 1.5 * math.pi -- where in a beat they begin to go down
local UP = { 0, 0, 1 }

function Sail.new() return { now = { L = { unpack(CLOAK) }, R = { unpack(CLOAK) } }, beat = 0, t = 0, spread = 0, trail = 0, sweep = 0 } end

local function closer(from, to, rate, dt) return from + (to - from) * (1 - math.exp(-rate * dt)) end

-- Every frame. `chest`: her neck and its axes, { at, x, y, z }. `mood`: { spread = 0 folded to 1 open, rate = beats a second,
-- strong = 0 to 1: how far they beat, sync = a beat begins now, dive = 0 to 1, up = radians they are held up, sweep = radians they are drawn back,
-- trail = radians the cloak is blown back, clap = 0 to 1: how far they have beaten together ahead of her, or nil,
-- narrow = { L, R }: 0 to 1, what is beside her leaves no room }.
-- s.beats is true in a frame in which they begin to go down. Returns { L = four pieces, R = four pieces }, each { at, x, y, z }.
function Sail.pose(s, chest, mood, dt)
    s.t = s.t + dt
    local before = s.beat
    s.beat = mood.sync and DOWN or (s.beat + 2 * math.pi * (mood.rate or 0) * dt) % (2 * math.pi)
    s.beats = mood.sync == true or before < DOWN and s.beat >= DOWN
    s.spread = closer(s.spread, mood.spread or 0, 7, dt)
    s.trail, s.sweep = closer(s.trail, mood.trail or 0, 6, dt), closer(s.sweep, mood.sweep or 0, 8, dt)
    s.strong = closer(s.strong or 0, mood.strong or 0, 6, dt)
    local shut = 1 - s.spread
    -- A cloak hangs down, however she leans; spread they lie along her back.
    local up = norm(add(mix(chest.z, UP, 0.85 * shut * math.max(0, chest.z[3])), chest.z, 1e-3)) -- not while she lies there
    local right = norm(add(chest.x, up, -dot(chest.x, up)))
    up = rotate(up, right, -s.trail * shut)
    local back = cross(right, up)
    local out = {}
    for _, name in ipairs({ "L", "R" }) do
        local side = name == "R" and 1 or -1
        local now, tight = s.now[name], mood.narrow and mood.narrow[name] or 0
        local x, y = rotate(right, back, -side * s.sweep), rotate(up, back, -side * s.sweep)
        local at = add(add(add(chest.at, chest.x, ROOT[1] * side), chest.y, ROOT[2]), chest.z, ROOT[3])
        local list = {}
        for i, wide in ipairs(Sail.WIDTHS) do
            local wave = s.strong * BEAT[i] * (math.sin(s.beat - LAG * (i - 1)) + 0.12)
            local open = wave - (mood.up or 0) + 0.02 * math.sin(s.t * 3.1 + i * 1.7 + side)
            if mood.dive then open = open + (DIVE[i] - open) * mood.dive end
            if mood.clap then open = open + (-0.75 + 2.05 * mood.clap - 0.06 * i - open) end
            open = open + (CLOAK[i] * 0.9 - open) * tight
            local folded = CLOAK[i] + 0.035 * math.sin(s.t * 1.3 + i * 2 + side) + 0.10 * s.trail * math.sin(s.t * 9 - i)
            local want = folded + (open - folded) * (mood.spread or 0)
            now[i] = closer(now[i], want, mood.clap and 2.2 * FOLLOWS[i] or FOLLOWS[i], dt)
            local d = add(add({ 0, 0, 0 }, x, side * math.cos(now[i])), back, -math.sin(now[i]))
            local py = y
            if shut > 0.01 then
                local a = HANGS[i] * shut
                d, py = add(mix({ 0, 0, 0 }, d, math.cos(a)), y, -math.sin(a)), add(mix({ 0, 0, 0 }, y, math.cos(a)), d, math.sin(a))
            end
            local px = { d[1] * side, d[2] * side, d[3] * side }
            if shut > 0.01 then
                py = norm(add(py, x, -side * FLARE * shut * (i > 1 and 1 or 0)))
                px = norm(add(px, py, -dot(px, py)))
            end
            list[i] = { at = add(at, up, -DROPS[i] * shut), x = px, y = py, z = cross(px, py) }
            at = add(at, d, wide)
        end
        out[name] = list
        out["tip" .. name] = at
    end
    return out
end

return Sail
