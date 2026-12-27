-- The game commands the mod uses, in one place. Call from vise.on_tick or on_unload only.

local Gait = require("@/gait")

local Game = {}

local SOLID = 1 + 16 + 64 -- what rays hit: the map and objects, not people or vehicles
local VEHICLES = 2
local DEEP = 0.7 -- water this far over the feet is swum in
local LIST_MOST = 64
local RAGDOLL = 0x4349E22B -- kind of ragdoll request: goes limp

Game.owner = nil -- the ped rays pass through: the player

-- Every line of ours in vise.log starts the same, so that it can be found there.
function Game.log(text) vise.log("astrolabe: " .. text) end

local warned = {}

-- Calls a native; nil when it fails. Each failing native is logged once.
function Game.call(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok then return a, b, c end
    if not warned[name] then
        warned[name] = true
        Game.log(name .. " failed: " .. tostring(a))
    end
    return nil
end
local call = Game.call

-- The number of a name, signed as most commands take it.
function Game.signed(name)
    local h = vise.joaat(name)
    return h >= 2147483648 and h - 4294967296 or h
end

function Game.player()
    local ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil or not vise.native.handle_valid(ped) then return nil end
    return ped
end

function Game.exists(e)
    return e ~= nil and vise.native.handle_valid(e) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true
end

function Game.coords(e)
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
    if x == nil then return nil end
    return { x, y, z }
end

function Game.velocity(e)
    local x, y, z = call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", e, -1) -- -1: the root
    return { x or 0, y or 0, z or 0 }
end

function Game.set_velocity(e, v)
    call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e, v[1], v[2], v[3])
end

local hit_out, at_out = buffer.create(16), buffer.create(16)
local normal_out, entity_out = buffer.create(16), buffer.create(16)

-- First solid thing between two points: where, and its normal, facing back along the ray.
local function ray(a, b, what)
    local id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
        a[1], a[2], a[3], b[1], b[2], b[3], what, Game.owner, 4)
    if id == nil or id == 0 then return nil end
    buffer.fill(hit_out, 0, 0)
    local state = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32",
        id, hit_out, at_out, normal_out, entity_out, true)
    if state ~= 2 or buffer.readi32(hit_out, 0) == 0 then return nil end
    local p = { buffer.readf32(at_out, 0), buffer.readf32(at_out, 4), buffer.readf32(at_out, 8) }
    local n = { buffer.readf32(normal_out, 0), buffer.readf32(normal_out, 4), buffer.readf32(normal_out, 8) }
    local size = Gait.len(n)
    -- Also false for NaN.
    if not (size > 0.9 and size < 1.1 and Gait.len(Gait.sub(p, a)) <= Gait.len(Gait.sub(b, a)) + 0.5) then return nil end
    if Gait.dot(n, Gait.sub(b, a)) > 0 then n = { -n[1], -n[2], -n[3] } end
    return p, Gait.norm(n)
end

function Game.ray(a, b) return ray(a, b, SOLID) end
function Game.ray_cars(a, b) return ray(a, b, SOLID + VEHICLES) end

local water_out = buffer.create(16)

-- How high the water stands at the place `p`; nil when there is none. It is looked for from `up` metres over it.
function Game.water_level(p, up)
    if call("WATER::GET_WATER_HEIGHT", "v3,buf->b", p[1], p[2], p[3] + up, water_out) ~= true then return nil end
    return buffer.readf32(water_out, 0)
end

-- Whether the place `p` is under water.
function Game.water(p, up)
    local level = Game.water_level(p, up)
    return level ~= nil and level > p[3]
end

-- Whether somebody standing at `feet` would have to swim.
function Game.deep(feet) return Game.water({ feet[1], feet[2], feet[3] + DEEP }, 3 - DEEP) end

-- The game answers with the place of a list in its memory: the count at 8, the size of an
-- entry at 16, the entries (handles) from 40 on.
local function read_list(out)
    local at = buffer.readu32(out, 0) + buffer.readu32(out, 4) * 4294967296
    if at == 0 then return {} end
    local head = vise.memory.read(at, 40)
    if not head or buffer.readu32(head, 16) ~= 16 then return {} end
    local n = math.min(buffer.readu32(head, 8), LIST_MOST)
    local body = n > 0 and vise.memory.read(at + 40, n * 16)
    local list = {}
    if body then
        for i = 0, n - 1 do
            local e = buffer.readstring(body, i * 16, 16)
            if vise.native.handle_valid(e) then table.insert(list, e) end
        end
    end
    return list
end

local list_out = buffer.create(64)

local function nearby(name, sig, ...)
    buffer.fill(list_out, 0, 0)
    call(name, sig, Game.owner, list_out, ...)
    local ok, list = pcall(read_list, list_out)
    return ok and list or {}
end

function Game.vehicles() return nearby("PED::GET_PED_NEARBY_VEHICLES", "h,buf->") end

function Game.peds()
    local list = {}
    for _, e in ipairs(nearby("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", -1)) do
        if e ~= Game.owner then table.insert(list, e) end
    end
    return list
end

function Game.dead(ped) return call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true) == true end

function Game.riding(ped) return call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false) == true end

-- On the way into a vehicle, from the first step to the seat; and pulled out of one by somebody.
function Game.boarding(ped) return call("PED::IS_PED_GETTING_INTO_A_VEHICLE", "h->b", ped) == true end
function Game.jacked(ped) return call("PED::IS_PED_BEING_JACKED", "h->b", ped) == true end

function Game.airborne(ped) return call("ENTITY::IS_ENTITY_IN_AIR", "h->b", ped) == true end
function Game.swimming(ped) return call("PED::IS_PED_SWIMMING", "h->b", ped) == true end

-- Another mod (web shooters, flight) carries the player.
function Game.carried(ped) return call("ENTITY::IS_ENTITY_ATTACHED", "h->b", ped) == true end

-- Hidden by another mod, for one: it has turned the player into something of its own.
function Game.hidden(ped) return call("ENTITY::IS_ENTITY_VISIBLE", "h->b", ped) == false end

-- Whatever was done to the player, they are seen, walk and can be hurt again.
function Game.free(ped)
    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, true)
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", ped, true, true, false)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, false)
    call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, false)
    call("PED::SET_PED_CAN_RAGDOLL", "h,b->", ped, true)
    Game.proof(ped, 0)
    Game.pace(ped, 1)
end

Game.BULLETS, Game.FIRE, Game.BLAST = 1, 2, 4
-- What cannot hurt somebody: Game.FIRE + Game.BLAST, 0 for nothing.
function Game.proof(ped, what) call("ENTITY::SET_ENTITY_PROOFS", "h,i32,b->", ped, what, what ~= 0) end

function Game.limp(ped) return call("PED::IS_PED_RAGDOLL", "h->b", ped) == true end

local request = buffer.create(256)
function Game.go_limp(ped)
    call("PED::SET_PED_CAN_RAGDOLL", "h,b->", ped, true)
    buffer.fill(request, 0, 0)
    buffer.writeu32(request, 0, RAGDOLL)
    buffer.writei32(request, 4, 1500) -- shortest and longest time, ms
    buffer.writei32(request, 8, 20000)
    call("PED::_REQUEST_RAGDOLL_FOR_PED", "h,buf->b", ped, request)
end

-- Takes `share` (0..1) of the full health; the player is the one to blame.
function Game.hurt(ped, share)
    local full = call("PED::GET_PED_MAX_HEALTH", "h->i32", ped) or 0
    local now = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped) or 0
    if full <= 0 or now <= 0 then return end
    local left = math.floor(now - full * share)
    if left < full * 0.08 then left = 0 end
    call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", ped, left, Game.owner, false, false)
end

function Game.health(ped) return call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped) end

-- Gives health back.
function Game.heal(ped, to) call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", ped, to, ped, false, false) end

local low_out, high_out = buffer.create(16), buffer.create(16)

-- How far something reaches from its middle: the lowest and the highest { right, ahead, up }, metres. Nil when the
-- game gives no answer that makes sense.
function Game.reach(e)
    local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
    if model == nil then return nil end
    buffer.fill(low_out, 0, 0)
    buffer.fill(high_out, 0, 0)
    call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, low_out, high_out)
    local low, high = {}, {}
    for i = 1, 3 do
        low[i], high[i] = buffer.readf32(low_out, i * 4 - 4), buffer.readf32(high_out, i * 4 - 4)
        local long = high[i] - low[i]
        if not (long > 0.3 and long < 40) then return nil end -- also for NaN
    end
    return low, high
end

-- Whether somebody fires a gun at this moment; is out to get `other`; has hurt `other` since Game.forget_wounds.
function Game.shoots(ped) return call("PED::IS_PED_SHOOTING", "h->b", ped) == true end
function Game.attacks(ped, other) return call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, other) == true end
function Game.wounded(ped, other) return call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", other, ped, false, false) == true end
function Game.forget_wounds(other) call("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", other) end

-- Where a bone of somebody is; `tag`: the number the game has for it. Nil when it does not tell.
function Game.bone(e, tag)
    local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", e, tag, 0, 0, 0)
    if x == nil or x ~= x or (x == 0 and y == 0 and z == 0) then return nil end
    return { x, y, z }
end

-- Which way somebody or something points, radians.
function Game.heading(e) return call("ENTITY::GET_ENTITY_HEADING", "h->f32", e) end

-- Which way a vehicle goes ahead, and what is up for it.
function Game.axes(e)
    local pitch, roll, yaw = call("ENTITY::GET_ENTITY_ROTATION", "h,i32->v3", e, 2) -- radians
    if pitch == nil then pitch, roll, yaw = 0, 0, Game.heading(e) or 0 end
    local ahead = { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) }
    local u = { math.sin(roll), -math.cos(roll) * math.sin(pitch), math.cos(roll) * math.cos(pitch) }
    return ahead, { u[1] * math.cos(yaw) - u[2] * math.sin(yaw), u[1] * math.sin(yaw) + u[2] * math.cos(yaw), u[3] }
end

-- Puts somebody's middle at a place; they stay turned as they are.
function Game.place(e, p) call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, p[1], p[2], p[3], false, false, false, 0) end

-- How much of somebody or something is seen, 0 to 1. The game says how much it is, from 0 to 255, or nil.
function Game.fade(e, share)
    if share >= 1 then call("ENTITY::RESET_ENTITY_ALPHA", "h->", e) else call("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", e, math.floor(255 * share + 0.5), false) end
end
function Game.faded(e) return call("ENTITY::GET_ENTITY_ALPHA", "h->i32", e) end

function Game.pace(ped, rate) call("PED::SET_PED_MOVE_RATE_OVERRIDE", "h,f32->", ped, rate) end

-- Puts the player's weapon away, so that a power does not fire it.
function Game.empty_hands(ped)
    local fists = call("WEAPON::_GET_DEFAULT_UNARMED_WEAPON_HASH", "h->u32", ped)
    if fists == nil or fists == 0 then return end
    call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, fists, true, 0, false, false, 0)
end

return Game
