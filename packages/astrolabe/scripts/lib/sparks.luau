-- Flames, dust or water in flight: many small objects from a stock (lib/props.luau), each with a way of its own.
-- An object cannot grow or fade, so on its way each goes through several models: small, large, small again.
-- Call from vise.on_tick only.

local Gait = require("@/gait")
local add, dot, len, norm, cross, rotate = Gait.add, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Sparks = {}

-- `drag`: how much of its speed one loses in a second; `rise`: metres a second it gains upwards in a second.
function Sparks.new(stock, drag, rise)
    local Set, all = {}, {}

    -- `v`: metres a second. `life`: seconds. `stages`: names of groups in the stock, each for the same share of its
    -- life. When the stock is empty there is one flame less.
    function Set.add(at, v, life, stages)
        local piece = stock.take(stages[1])
        if piece == nil then return end
        table.insert(all, { at = at, v = v, t = 0, life = life, stages = stages, stage = 1, piece = piece, turn = math.random() * 6.28, spin = (math.random() - 0.5) * 9 })
    end

    -- Moves them all. The z axis of the models points where they go.
    function Set.tick(dt)
        for i = #all, 1, -1 do
            local p = all[i]
            p.t = p.t + dt
            if p.t >= p.life then
                stock.give(p.piece)
                table.remove(all, i)
            else
                p.v = add({ p.v[1] * math.exp(-drag * dt), p.v[2] * math.exp(-drag * dt), p.v[3] * math.exp(-drag * dt) }, { 0, 0, 1 }, rise * dt)
                p.at = add(p.at, p.v, dt)
                local stage = 1 + math.floor(#p.stages * p.t / p.life)
                if stage ~= p.stage then
                    local other = p.stages[stage] ~= p.stages[p.stage] and stock.take(p.stages[stage])
                    if other then
                        stock.give(p.piece)
                        p.piece = other
                    end
                    p.stage = stage
                end
                local z = len(p.v) > 0.05 and norm(p.v) or { 0, 0, 1 }
                local side = math.abs(z[1]) < 0.8 and { 1, 0, 0 } or { 0, 1, 0 }
                local x = rotate(norm(add(side, z, -dot(side, z))), z, p.turn + p.spin * p.t)
                stock.put(p.piece, p.at, x, cross(z, x), z)
            end
        end
    end

    function Set.count() return #all end

    function Set.clear()
        for _, p in ipairs(all) do stock.give(p.piece) end
        all = {}
    end

    return Set
end

return Sparks
