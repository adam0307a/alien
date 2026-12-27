-- The mod's own camera: while somebody transforms (Morph.film says where it goes), and behind an alien that would
-- fill the picture of the game's own. There is one, handed on from the one use to the other without a cut.
-- Call from vise.on_tick or on_unload only; Film.tick last thing in every frame.

local Gait = require("@/gait")
local Game = require("@/game")
local Morph = require("@/morph")
local call = Game.call
local add, sub, dot = Gait.add, Gait.sub, Gait.dot

local Film = {}

local UP = { 0, 0, 1 }
local ROT_ORDER = 2
local EASE = 200 -- ms from one camera to the other
local CLEAR = 0.25 -- metres it stays away from a wall
local CLEAR_FAR, NEAREST = 0.4, 1.5 -- the same behind an alien, and how near it comes then
local BASE = 0.8 -- metres over the middle of the player: what the far camera looks past
local BACK = 6 -- metres a second it goes back again after something was in the way
local CHANGES = 3 -- how fast it gets used to another distance

local camera, failed = nil, false
local used = false -- somebody has moved it in this frame
local place = nil -- where the far camera is: { far, up, room, wide }
local seen_from = nil -- where the picture behind an alien is taken from
local shot = nil -- how the camera stands: { at, pitch, yaw, fov }
local film, before = nil, nil -- the change that is filmed; where the far camera was when it began

local function game_fov()
    local fov = call("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
    return fov and fov >= 15 and fov <= 120 and fov or 55
end

-- Where the game's own camera is, and its vertical field of view in degrees.
function Film.eye()
    local x, y, z = call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    return x and { x, y, z } or nil, game_fov()
end

-- Where the picture behind an alien is taken from; nil when it is the game's own camera or a film.
function Film.seen_from() return seen_from end

-- What the picture shows, by whichever camera: at = where it is taken from, dir = the way it looks, fov = degrees from
-- the top to the bottom. Nil when the game does not tell.
function Film.view()
    local s = shot
    if s == nil then
        local at, fov = Film.eye()
        local pitch, _, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER) -- radians
        if at == nil or pitch == nil then return nil end
        s = { at = at, pitch = pitch, yaw = yaw, fov = fov }
    end
    return { at = s.at, dir = { -math.sin(s.yaw) * math.cos(s.pitch), math.cos(s.yaw) * math.cos(s.pitch), math.sin(s.pitch) }, fov = s.fov }
end

function Film.stop()
    place, seen_from, shot = nil, nil, nil
    if camera == nil then return end
    call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, true, EASE, true, false, 0)
    call("CAMERA::SET_CAM_ACTIVE", "i32,b->", camera, false)
    call("CAMERA::DESTROY_CAM", "i32,b->", camera, false)
    camera = nil
end

-- Last thing in a frame: a camera that nobody has moved is given up.
function Film.tick()
    if not used then Film.stop() end
    used = false
end

-- Puts the camera somewhere and makes it if there is none. False when the game gives none.
local function shoot(at, pitch, yaw, fov)
    if failed then return false end
    if camera == nil then
        local made = call("CAMERA::CREATE_CAMERA_WITH_PARAMS", "u32,v3,v3,f32,b,i32->i32", vise.joaat("DEFAULT_SCRIPTED_CAMERA"),
            at[1], at[2], at[3], pitch, 0, yaw, fov, true, ROT_ORDER)
        if made == nil or made == 0 then
            failed = true
            Game.log("no camera of our own, using the game's")
            return false
        end
        camera = made
        call("CAMERA::SET_CAM_ACTIVE", "i32,b->", camera, true)
        call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, true, EASE, true, false, 0)
    end
    call("CAMERA::SET_CAM_COORD", "i32,v3,b->", camera, at[1], at[2], at[3], false)
    call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", camera, pitch, 0, yaw, ROT_ORDER, false)
    call("CAMERA::SET_CAM_FOV", "i32,f32->", camera, fov)
    used, shot = true, { at = at, pitch = pitch, yaw = yaw, fov = fov }
    return true
end

-- The far camera behind somebody at `at`, turned like the game's own: what it looks past, the way it looks, how far
-- back there is room, and its angles. `spec`: { far = metres back, up = metres over their shoulders; and, if it needs
-- them: at = what it stays behind instead of the player, base = metres over that place it looks past, wide = degrees it
-- sees more than the game's own, near = how near it may come, clear = how far it stays away from a wall, bare = nothing
-- is in its way, for they are in a wall }.
local function behind(at, spec)
    local pitch, _, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER) -- radians
    if pitch == nil then return nil end
    local dir = { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) }
    local over = { math.sin(yaw) * math.sin(pitch), -math.cos(yaw) * math.sin(pitch), math.cos(pitch) }
    local base, clear = add(at, UP, spec.base or BASE), spec.clear or CLEAR_FAR
    local up = spec.up
    local roof = not spec.bare and Game.ray(base, add(base, over, up + clear))
    if roof then up = math.max(0, Gait.len(sub(roof, base)) - clear) end
    local past = add(base, over, up)
    local wall = not spec.bare and Game.ray(past, add(past, dir, -spec.far - clear))
    return past, dir, wall and math.max(spec.near or NEAREST, Gait.len(sub(wall, past)) - clear) or spec.far, pitch, yaw
end

local function spot(at, spec)
    local past, dir, room = behind(at, spec)
    return past and add(past, dir, -room)
end

-- Every frame, after the alien was moved: the picture comes from further back than the game's own. Not while a
-- transformation is filmed.
function Film.follow(ped, spec, dt)
    local at = spec.at or Game.coords(ped)
    if used or at == nil then return end
    place = place or { far = spec.far, up = spec.up, room = spec.far, wide = 0 }
    local k = 1 - math.exp(-CHANGES * dt)
    place.far, place.up = place.far + (spec.far - place.far) * k, place.up + (spec.up - place.up) * k
    place.wide = place.wide + ((spec.wide or 0) - place.wide) * k
    place.near, place.bare, place.base, place.clear = spec.near, spec.bare, spec.base, spec.clear
    local past, dir, room, pitch, yaw = behind(at, place)
    if past == nil then return end
    -- At once nearer when something is in the way, slowly back again.
    place.room = math.min(room, place.room + BACK * dt)
    local from = add(past, dir, -place.room)
    seen_from = shoot(from, pitch, yaw, game_fov() + place.wide) and from or nil
end

-- Every frame of a long change. `frame`: where the soles are and the player's axes. `after`: the far camera of the
-- alien that comes, or nil; `close`: for a very small one, see Morph.film. Returns where the picture is taken from.
function Film.update(s, frame, tall, after, close)
    local from, fov = Film.eye()
    if from == nil or failed then return from end
    if film ~= s then film, before = s, place end
    local spec = before
    if s.t > 1 then spec = after end
    from = spec and spot(add(frame.at, UP, spec.base and 0 or 1), spec) or from
    local d = sub(from, frame.at)
    local at, look = Morph.film(s, { dot(d, frame.x), dot(d, frame.y), dot(d, frame.z) }, tall, close)
    local function out(v) return add(add(add(frame.at, frame.x, v[1]), frame.y, v[2]), frame.z, v[3]) end
    at, look = out(at), out(look)
    -- Nearer when something is in the way.
    local way = sub(at, look)
    local far = Gait.len(way)
    local hit = Game.ray(look, add(at, Gait.norm(way), CLEAR))
    if hit then at = add(look, Gait.norm(way), math.max(close and s.t > 1.2 and 0.2 or 0.8, math.min(far, Gait.len(sub(hit, look)) - CLEAR))) end
    local to = Gait.norm(sub(look, at))
    if not shoot(at, math.asin(math.max(-1, math.min(1, to[3]))), math.atan2(-to[1], to[2]), fov) then return from end
    seen_from, place = nil, nil
    return at
end

return Film
