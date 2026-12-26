-- Light and dust. Call from vise.on_tick only.

local Game = require("@/game")

local Fx = {}

-- The game takes the number of a name as a signed one here.
local function signed(name)
    local h = vise.joaat(name)
    return h >= 2147483648 and h - 4294967296 or h
end

-- A lamp for this frame. `colour`: 0 to 255 each. `range` in metres.
function Fx.light(at, colour, range, power)
    if power <= 0 then return end
    Game.call("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", at[1], at[2], at[3],
        math.floor(colour[1] + 0.5), math.floor(colour[2] + 0.5), math.floor(colour[3] + 0.5), range, power)
end

-- A puff of one of the effects that the game always has loaded ("core").
function Fx.puff(effect, at, size)
    Game.call("GRAPHICS::USE_PARTICLE_FX_ASSET", "i32->", signed("core"))
    Game.call("GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD", "i32,v3,v3,f32,b,b,b,b,i32->i32", signed(effect),
        at[1], at[2], at[3], 0, 0, 0, size, false, false, false, true, 0)
end

-- People within `radius` metres see that something odd happens, look and step back.
function Fx.startle(at, radius)
    Game.call("EVENT::ADD_SHOCKING_EVENT_AT_POSITION", "i32,v3,f32,f32,f32,f32,f32,f32,f32,v3,f32,i32,i32->i32", 200, at[1], at[2], at[3],
        -1, radius, radius, -1, -1, -1, -1, 0, 0, 0, -1, -1, -1)
end

return Fx
