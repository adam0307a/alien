-- A camera of the mod's own while somebody transforms; Morph.film says where it goes.
-- Call from vise.on_tick or on_unload only.

local Gait = require("@/gait")
local Game = require("@/game")
local Morph = require("@/morph")
local call = Game.call
local add, sub, dot = Gait.add, Gait.sub, Gait.dot

local Film = {}

local ROT_ORDER = 2
local EASE = 200 -- ms from one camera to the other
local CLEAR = 0.25 -- metres it stays away from a wall

local camera, failed = nil, false

-- Where the game's own camera is, and its vertical field of view in degrees.
function Film.eye()
    local x, y, z = call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    local fov = call("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
    if fov == nil or not (fov >= 15 and fov <= 120) then fov = 55 end
    return x and { x, y, z } or nil, fov
end

function Film.stop()
    if camera == nil then return end
    call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, true, EASE, true, false, 0)
    call("CAMERA::SET_CAM_ACTIVE", "i32,b->", camera, false)
    call("CAMERA::DESTROY_CAM", "i32,b->", camera, false)
    camera = nil
end

-- Every frame of a long change. `frame`: where the soles are and the player's axes. Returns where the
-- picture is taken from.
function Film.update(s, frame, tall)
    local from, fov = Film.eye()
    if from == nil or failed then return from end
    local d = sub(from, frame.at)
    local at, look = Morph.film(s, { dot(d, frame.x), dot(d, frame.y), dot(d, frame.z) }, tall)
    local function out(v) return add(add(add(frame.at, frame.x, v[1]), frame.y, v[2]), frame.z, v[3]) end
    at, look = out(at), out(look)
    -- Nearer when something is in the way.
    local way = sub(at, look)
    local far = Gait.len(way)
    local hit = Game.ray(look, add(at, Gait.norm(way), CLEAR))
    if hit then at = add(look, Gait.norm(way), math.max(0.8, math.min(far, Gait.len(sub(hit, look)) - CLEAR))) end
    local to = Gait.norm(sub(look, at))
    local pitch, yaw = math.asin(math.max(-1, math.min(1, to[3]))), math.atan2(-to[1], to[2])
    if camera == nil then
        local made = call("CAMERA::CREATE_CAMERA_WITH_PARAMS", "u32,v3,v3,f32,b,i32->i32", vise.joaat("DEFAULT_SCRIPTED_CAMERA"),
            at[1], at[2], at[3], pitch, 0, yaw, fov, true, ROT_ORDER)
        if made == nil or made == 0 then
            failed = true
            Game.log("no camera for the transformation, using the game's own")
            return from
        end
        camera = made
        call("CAMERA::SET_CAM_ACTIVE", "i32,b->", camera, true)
        call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, true, EASE, true, false, 0)
    end
    call("CAMERA::SET_CAM_COORD", "i32,v3,b->", camera, at[1], at[2], at[3], false)
    call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", camera, pitch, 0, yaw, ROT_ORDER, false)
    call("CAMERA::SET_CAM_FOV", "i32,f32->", camera, fov)
    return at
end

return Film
