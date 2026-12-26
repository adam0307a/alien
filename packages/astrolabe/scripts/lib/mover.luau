-- Carries the player when the mod moves them itself: over the ground (lib/run.luau) or through the air
-- (lib/leap.luau). The game would stop them, or throw them up at every kerb.
-- Call from vise.on_tick only.

local Game = require("@/game")
local call = Game.call

local Mover = {}

local ORIGIN = 1.0 -- the player's origin above the soles, metres
local TURNS = 10 -- times a second they turn to where they go

local held = nil -- the ped that is carried

-- Every frame: `feet`: where the soles are to be; `velocity`: they look along it when it is given.
function Mover.hold(ped, feet, velocity, dt)
    held = ped
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", ped, false, false, false)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, true)
    -- The flags stay false: one of them clears people and vehicles out of the way.
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", ped, feet[1], feet[2], feet[3] + ORIGIN, false, false, false, 0)
    if velocity and velocity[1] * velocity[1] + velocity[2] * velocity[2] > 1 then
        local to = math.atan2(-velocity[1], velocity[2])
        local now = call("ENTITY::GET_ENTITY_HEADING", "h->f32", ped) or to
        local off = (to - now + math.pi) % (2 * math.pi) - math.pi
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, now + off * (1 - math.exp(-TURNS * dt)))
    end
end

-- The game has them back. `velocity`: how fast they go on, or nil.
function Mover.free(velocity)
    if held == nil then return end
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", held, true, true, false)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", held, false)
    if velocity then Game.set_velocity(held, velocity) end
    held = nil
end

return Mover
