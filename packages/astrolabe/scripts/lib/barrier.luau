-- A wall made of objects nobody can bump into: people and vehicles are kept on their side of it by hand.
-- Call from vise.on_tick only.

local Around = require("@/around")
local Gait = require("@/gait")
local Game = require("@/game")
local add, sub, dot = Gait.add, Gait.sub, Gait.dot

local Barrier = {}

local BODY = 0.35 -- metres somebody reaches to each side of their middle
local LONG, WIDE = 2.3, 0.95 -- the same for a vehicle, ahead and to the side
local BOUNCE = 0.25 -- how much of its speed a vehicle keeps, back the other way
local HARD = 4 -- metres a second: from here on it is a crash

-- `at`: the middle of its foot; `out`: the way across it; `side`: the way along it, both level; `half`: metres from the
-- middle to its ends; `high`, `thick`: metres, thick to each side.
function Barrier.new(at, out, side, half, high, thick)
    return { at = at, out = out, side = side, half = half, high = high, thick = thick, on = {} }
end

-- Where the way from `a` to `b` goes through it, or nil.
function Barrier.between(w, a, b)
    local da, db = dot(sub(a, w.at), w.out), dot(sub(b, w.at), w.out)
    if da * db >= 0 then return nil end
    local p = add(a, sub(b, a), da / (da - db))
    local d = sub(p, w.at)
    if math.abs(dot(d, w.side)) > w.half or d[3] < -0.5 or d[3] > w.high then return nil end
    return p
end

-- Every frame. `crash(o, speed)`: a vehicle has run into it.
function Barrier.tick(w, dt, crash)
    for _, o in ipairs(Around.near(add(w.at, { 0, 0, 1 }, 1), w.half + 3)) do
        local d = sub(o.at, w.at)
        local far, along, over = dot(d, w.out), dot(d, w.side), d[3]
        -- Which side somebody is on is settled when they come near, not while they are in the middle of it.
        w.on[o.e] = w.on[o.e] or (far < 0 and -1 or 1)
        local s = w.on[o.e]
        if over < w.high + 0.8 and over > -1 then
            local v = Game.velocity(o.e)
            local closing = -dot(v, w.out) * s
            if o.car then
                local yaw = Game.heading(o.e) or 0
                local ahead, right = { -math.sin(yaw), math.cos(yaw), 0 }, { math.cos(yaw), math.sin(yaw), 0 }
                local reach = math.abs(dot(ahead, w.out)) * LONG + math.abs(dot(right, w.out)) * WIDE + w.thick
                local wide = math.abs(dot(ahead, w.side)) * LONG + math.abs(dot(right, w.side)) * WIDE + w.half
                if math.abs(along) < wide and closing > 0.2 and far * s - reach < closing * dt * 1.5 then
                    Game.set_velocity(o.e, add(v, w.out, s * closing * (1 + BOUNCE)))
                    if closing > HARD then crash(o, closing) end
                elseif math.abs(along) >= wide then
                    w.on[o.e] = far < 0 and -1 or 1
                end
            elseif math.abs(along) < w.half + BODY then
                local less = w.thick + BODY - far * s
                if less > 0 and Game.limp(o.e) then
                    if closing > 0 then Game.set_velocity(o.e, add(v, w.out, s * closing * (1 + BOUNCE))) end
                elseif less > 0 then
                    Game.place(o.e, add(o.at, w.out, s * less))
                end
            else
                w.on[o.e] = far < 0 and -1 or 1
            end
        end
    end
end

return Barrier
