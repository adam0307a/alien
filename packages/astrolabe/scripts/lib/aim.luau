-- Where the player looks, and what a power that goes there would meet.
-- Call from vise.on_tick only.

local Around = require("@/around")
local Film = require("@/film")
local Gait = require("@/gait")
local Game = require("@/game")
local call = Game.call
local add, sub, dot, len = Gait.add, Gait.sub, Gait.dot, Gait.len

local Aim = {}

local ROT_ORDER = 2
local HELP, HELP_MORE = 0.6, 0.035 -- metres somebody may be off the middle of the screen, and so much more for every metre

-- Where the picture is taken from, and the way it looks.
function Aim.look()
    local x, y, z = call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    local pitch, _, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER) -- radians
    if x == nil or pitch == nil then return nil end
    return Film.seen_from() or { x, y, z }, { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) }
end

-- The place in the middle of the screen, `far` metres away at most: somebody who stands about there, else the
-- first solid thing, else the air. `at`: where the player is; what is between them and the camera does not count.
-- Returns the place and the way the camera looks, or nil.
function Aim.target(at, far)
    local eye, dir = Aim.look()
    if eye == nil then return nil end
    local from = add(eye, dir, math.max(0, dot(sub(at, eye), dir)))
    local target = Game.ray_cars(from, add(from, dir, far)) or add(from, dir, far)
    local reach, best = len(sub(target, from)), math.huge
    for _, o in ipairs(Around.all()) do
        if not o.car then
            local along = dot(sub(o.at, from), dir)
            local off = len(sub(o.at, add(from, dir, along)))
            if along > 1 and along < reach + 0.5 and off < HELP + HELP_MORE * along and off < best then target, best = o.at, off end
        end
    end
    return target, dir
end

-- The vehicle that is nearest to the middle of the screen, up to `reach` metres from the camera and `wide` metres to the
-- side there; nil when there is none.
function Aim.vehicle(reach, wide)
    local from, dir = Aim.look()
    if from == nil or dir == nil then return nil end
    local best, least = nil, math.huge
    for _, o in ipairs(Around.cone(from, dir, reach, wide)) do
        local d = sub(o.at, from)
        local off = len(add(d, dir, -dot(d, dir))) / math.max(2, len(d)) + 0.004 * o.far
        if o.car and off < least then best, least = o, off end
    end
    return best
end

-- Turns the player that way if they look more than `least` radians past it. Once, when a power begins: somebody who
-- is turned in every frame trembles.
function Aim.face(ped, dir, least)
    local to = math.atan2(-dir[1], dir[2])
    local off = to - (call("ENTITY::GET_ENTITY_HEADING", "h->f32", ped) or to)
    if math.abs((off + math.pi) % (2 * math.pi) - math.pi) > least then call("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, to) end
end

return Aim
