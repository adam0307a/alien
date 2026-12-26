-- What shoots up out of the ground, stands there and sinks again: crystals, ice, roots. The pieces come from a stock
-- (lib/props.luau).
-- Call from vise.on_tick only.

local Gait = require("@/gait")
local add = Gait.add

local Growth = {}

local OVER = 0.10 -- of its height a piece comes up too far at first

function Growth.new(stock)
    local Set, all = {}, {}

    -- `g`: group (in the stock), at (where the ground is), x, y, z (its axes; it grows along z), high (metres that
    -- stand over the ground), low (metres from there to the middle of the model), delay, rise, stays, sinks (seconds),
    -- born (optional: called with `g` when it breaks through).
    function Set.add(g)
        g.t = -g.delay
        table.insert(all, g)
        return g
    end

    -- Lets one, or all, sink now.
    function Set.fell(g)
        for _, one in ipairs(g and { g } or all) do
            one.t = math.max(one.t, one.rise + one.stays)
        end
    end

    -- How much of it stands over the ground, 0 to 1 (a little more when it has just come up).
    function Set.share(g)
        if g.t <= 0 then return 0 end
        if g.t < g.rise then
            local k = g.t / g.rise
            return (1 - (1 - k) ^ 3) * (1 + OVER)
        end
        local up = 1 + OVER * math.max(0, 1 - (g.t - g.rise) / 0.08)
        return up * (1 - math.max(0, (g.t - g.rise - g.stays) / g.sinks) ^ 2)
    end

    function Set.tick(dt)
        for i = #all, 1, -1 do
            local g = all[i]
            g.t = g.t + dt
            if g.t >= g.rise + g.stays + g.sinks then
                stock.give(g.piece)
                g.gone = true
                table.remove(all, i)
            elseif g.t > 0 then
                if not g.up then
                    g.up, g.piece = true, stock.take(g.group)
                    if g.born then g.born(g) end
                end
                stock.put(g.piece, add(g.at, g.z, g.low - g.high * (1 - Set.share(g))), g.x, g.y, g.z)
            end
        end
    end

    function Set.count() return #all end
    function Set.all() return all end

    function Set.clear()
        for _, g in ipairs(all) do
            stock.give(g.piece)
            g.gone = true
        end
        all = {}
    end

    return Set
end

return Growth
