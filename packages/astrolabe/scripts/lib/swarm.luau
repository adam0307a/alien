-- A body that is made of many loose bits: every part of it hangs behind where it belongs and catches up, the ones far
-- from the middle later than those near it; it is never quite still; and it can come apart, or together, one part after
-- the other. lib/costume.luau asks for every part where it is to be (`loose` of a shape).
-- Pure math, no game calls. Written in the subset shared by Luau and Lua 5.1 so the tests can run outside the game.

local Gait = require("@/gait")
local add, sub, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Swarm = {}

local UP = { 0, 0, 1 }
local FAR = 3 -- metres: whoever is moved further in one frame was put elsewhere
local WANDERS, TILTS = 0.004, 0.020 -- metres and radians every part moves about its place all the time
local SHIVERS, SHIVER, WILDER = 5.5, 0.55, 3.0 -- seconds from one shiver to the next, that go through him from his feet up; how long one takes; how much more he moves in it
local ONE = 0.5 -- of a flight: how long one part is on its way, the rest is the wait of the last one
local BOW, SPINS = 0.45, 6 -- metres a part flies past the straight way; radians it turns

local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- `parts`: name -> { fast = how fast it catches up, times a second; loose = metres it is behind at most; order = 0 for
-- the feet to 1 for the head; rides = true for one that goes with another part and does not fly by itself }
function Swarm.new(parts)
    local S = {}
    local where, seeds = {}, {}
    local age, step, flight = 0, 0, nil
    for name in pairs(parts) do
        local n = 0
        for i = 1, #name do n = (n * 7 + name:byte(i)) % 1009 end
        seeds[name] = n
    end

    function S.reset() where, flight = {}, nil end

    -- Every frame. True when a shiver begins.
    function S.tick(dt)
        local n = math.floor(age / SHIVERS)
        age, step = age + dt, dt
        if flight then flight.t = flight.t + dt end
        return math.floor(age / SHIVERS) ~= n
    end

    -- They come together ("in") from where `place(seed)` says, or go there ("out"), within `seconds`.
    function S.fly(way, place, seconds) flight = { way = way, place = place, seconds = seconds, t = 0 } end

    -- "in", "out" or nil, and how much of the way is behind them, 0 to 1. One that went out stays there.
    function S.flying()
        if flight == nil or flight.way == "in" and flight.t >= flight.seconds then return nil end
        return flight.way, math.min(1, flight.t / flight.seconds)
    end

    -- How much of a part is at its place, 0 to 1.
    function S.there(name)
        if flight == nil or parts[name].rides then return 1 end
        local order = parts[name].order
        if flight.way == "out" then order = 1 - order end
        local k = smooth((flight.t / flight.seconds - order * (1 - ONE)) / ONE)
        return flight.way == "in" and k or 1 - k
    end

    -- Where a part is that belongs at `at` with the axes x, y, z.
    function S.place(name, at, x, y, z)
        local p, seed = parts[name], seeds[name]
        local was = where[name]
        if was == nil or len(sub(at, was)) > FAR then was = at end
        was = mix(was, at, 1 - math.exp(-p.fast * step))
        where[name] = was
        local behind = sub(was, at)
        local to = add(at, behind, p.loose / (p.loose + len(behind)))

        local wild = (age % SHIVERS) / SHIVER - 1.4 * p.order
        wild = 1 + (wild > 0 and wild < 1 and WILDER * math.sin(wild * math.pi) or 0)
        to = add(add(to, x, WANDERS * wild * math.sin(age * 7.1 + seed)), z, WANDERS * wild * math.sin(age * 5.9 + seed * 1.7))
        local a, b = TILTS * wild * math.sin(age * 6.3 + seed * 2.3), TILTS * wild * math.sin(age * 8.7 + seed * 0.9)

        local k = S.there(name)
        if k < 1 then
            local round = { math.cos(seed), math.sin(seed), 0 }
            local bow = math.sin(k * math.pi)
            to = add(add(mix(flight.place(seed), to, k), round, BOW * bow), UP, 0.5 * BOW * bow)
            local axis = norm({ math.cos(seed), math.sin(seed), 0.4 })
            x, y = rotate(x, axis, (1 - k) * SPINS), rotate(y, axis, (1 - k) * SPINS)
        end
        x, y = rotate(x, z, a), rotate(y, z, a)
        y = rotate(y, x, b)
        return to, x, y, cross(x, y)
    end

    return S
end

return Swarm
