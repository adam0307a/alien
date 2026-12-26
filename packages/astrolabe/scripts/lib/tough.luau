-- Somebody whom blows hurt less. The game has no command for that that is known to work, so what is lost is
-- given back in part in the same frame. A single blow that kills a human kills them all the same.
-- Call from vise.on_tick only.

local Game = require("@/game")

local Tough = {}

local last = nil -- health in the frame before
local told = false

function Tough.start() last = nil end

-- Every frame. `share`: how much of every loss is given back, 0 to 1.
function Tough.tick(ped, share)
    local now = Game.health(ped)
    if now == nil or now <= 0 then
        last = nil
        return
    end
    if last then
        local back = math.floor((last - now) * share + 0.5)
        if back > 0 then
            Game.heal(ped, now + back)
            if not told then Game.log(string.format("a blow took %d of %d, %d given back", last - now, last, back)) end
            told, now = true, now + back
        end
    end
    last = now
end

return Tough
