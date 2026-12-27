-- Somebody who is in a vehicle as if it were their body: it is driven by the game as always, only that it is quicker,
-- cannot be broken, and jumps. When they leave it everything about it is as the game had it.
-- Call from vise.on_tick or on_unload only.

local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Plating = require("@/plating")
local call = Game.call
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local Merge = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local DRIVER = -1
Merge.FLOWS = 0.70 -- seconds until he is in it
local SITS, LEAVES = 1.2, 3.5 -- seconds the game may take to put him into the seat, and out of it
local PULL, TOP = 13, 68 -- metres a second in a second that are added, less and less until so many metres a second
local JUMP = 8.5 -- metres a second
local RIGHTS, STEADY = 3.2, 0.25 -- how fast it turns wheels down in a jump, times a second; radians it may be off
local RENEW = 1 -- seconds after which the game is told again that nothing hurts it
local PROOF = Game.BULLETS + Game.FIRE + Game.BLAST
local BESIDE = 0.9 -- metres from its side to where he stands afterwards

local m = nil -- { e, way = "flows", "sits", "rides" or "leaves", t, asked, hard, renew, jumped, over, most, plain, before }

local function driver(e)
    local who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", e, DRIVER)
    return who and Game.exists(who) and who or nil
end

local function harden(e, on)
    call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", e, on)
    call("VEHICLE::SET_VEHICLE_STRONG", "h,b->", e, on)
    call("VEHICLE::SET_VEHICLE_TYRES_CAN_BURST", "h,b->", e, not on)
    call("VEHICLE::SET_VEHICLE_CAN_BE_VISIBLY_DAMAGED", "h,b->", e, not on)
end

-- "flows", "sits", "rides", "leaves" or nil.
function Merge.way() return m and m.way end
-- He is in it, and the vehicle listens to him.
function Merge.rides() return m ~= nil and m.way == "rides" end
function Merge.vehicle() return m and m.e end

-- The vehicle the player sits in, or nil.
function Merge.seat(ped)
    local e = Game.riding(ped) and call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    return e and Game.exists(e) and e or nil
end

-- Into the vehicle `e`. Whoever drives it is told to get out.
function Merge.begin(ped, e)
    m = { e = e, way = "flows", t = 0, renew = 0, most = 0, over = 0 }
    local who = driver(e)
    if who and who ~= ped and not Game.dead(who) then
        m.other = who
        call("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", who, 0, 0)
    end
end

-- It is the game's again.
local function soften()
    if m and m.hard and Game.exists(m.e) then harden(m.e, false) end
    if m then m.hard = false end
end

-- Where he can stand beside it.
local function beside(c)
    local flat = norm({ c.x[1], c.x[2], 1e-6 })
    local wide = c.high[1] + BESIDE
    for _, way in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
        local d = add({ flat[1] * way[1] * wide, flat[2] * way[1] * wide, 0 }, { -flat[2], flat[1], 0 }, way[2] * (c.high[2] + BESIDE))
        local p = add(add(c.at, d), UP, 0.4)
        local floor = Game.ray(add(c.at, UP, 0.4), p) == nil and Game.ray(p, add(p, UP, -4))
        if floor then return add(floor, UP, FEET + 0.02) end
    end
    return add(c.at, UP, c.high[3] + FEET + 0.1)
end

-- Out of it, now.
function Merge.leave(ped)
    if m == nil then return end
    local c = Plating.car(m.e)
    if m.way == "rides" or m.way == "sits" then
        Game.log(string.format("in a vehicle for %.0f s: up to %.1f m/s, %d jumps", m.t, m.most, m.jumps or 0))
        soften()
        Game.proof(ped, 0)
        if c then
            Game.place(ped, beside(c))
            Game.set_velocity(m.e, c.v)
        end
        m.way, m.t = "leaves", 0
    else
        m = nil
    end
end

local function drive(ped, c, dt, keys)
    m.renew = m.renew - dt
    if m.renew <= 0 then
        m.renew, m.hard = RENEW, true
        harden(m.e, true)
        Game.proof(ped, PROOF)
    end
    local wheels = call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", m.e) ~= false
    local speed = dot(c.v, c.y)
    m.most = math.max(m.most, math.abs(speed))
    local _, ahead = keys.way()
    local got = nil
    if wheels then
        if m.jumped and m.over > 0.2 then
            got, m.jumped = "land", nil
        end
        m.over = m.jumped and m.over + dt or 0
        if ahead > 0 and speed < TOP then
            c.v = add(c.v, c.y, PULL * (1 - speed / TOP) * dt)
            Game.set_velocity(m.e, c.v)
        end
    else
        m.over = m.over + dt
        -- Whatever it hits, it comes down on its wheels.
        if m.jumped then
            local off = cross(c.z, UP)
            if c.z[3] < 0 and len(off) < 0.2 then off = c.y end
            if len(off) > STEADY then call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", m.e, off[1] * RIGHTS, off[2] * RIGHTS, off[3] * RIGHTS) end
        end
    end
    return got, wheels
end

-- Off the ground, if it stands on it. Returns whether it does.
function Merge.jump(c)
    if not Merge.rides() or m.jumped or call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", m.e) == false then return false end
    m.jumped, m.over, m.jumps = true, 0, (m.jumps or 0) + 1
    Game.set_velocity(m.e, { c.v[1], c.v[2], math.max(0, c.v[3]) + JUMP })
    return true
end

-- Every frame. Returns what has happened: "in", "land", "out" (he stands beside it, or the game has let him out), "gone"
-- (there is no vehicle any more), "shut" (it does not let him in); and the vehicle as Plating.car gives it.
function Merge.tick(ped, dt, keys)
    if m == nil then return nil end
    m.t = m.t + dt
    local c = Plating.car(m.e)
    local riding = Game.riding(ped)
    if c == nil then
        m = nil
        Game.proof(ped, 0)
        return "gone", nil
    end
    if m.way == "flows" then
        if m.t >= Merge.FLOWS then
            -- Whoever has not got out by now is put beside it.
            local who = driver(m.e)
            if who and who ~= ped then
                call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", who, true, false)
                Game.place(who, beside(c))
            end
            if who ~= ped then call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, m.e, DRIVER) end
            m.way, m.t = "sits", 0
        end
    elseif m.way == "sits" then
        if riding then
            m.way, m.t = "rides", 0
            call("VEHICLE::SET_VEHICLE_UNDRIVEABLE", "h,b->", m.e, false)
            call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", m.e, true, true, false)
            return "in", c
        elseif m.t > SITS then
            m = nil
            Game.log("the game does not put the player into this vehicle")
            return "shut", c
        end
    elseif m.way == "rides" then
        if not riding then
            soften()
            Game.proof(ped, 0)
            m = nil
            return "out", c
        end
        return drive(ped, c, dt, keys), c
    elseif m.way == "leaves" then
        if not riding then
            m = nil
            return "out", c
        end
        if not m.asked then
            m.asked = true
            Game.log("the player is still in the vehicle, so they are asked to get out")
            call("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", ped, 0, 0)
        elseif m.t > LEAVES then
            m = nil
            return "stuck", c
        end
    end
    return nil, c
end

-- Everything is as it was, at once. He stays where he sits.
function Merge.stop(ped)
    if m == nil then return end
    soften()
    if ped and Game.exists(ped) then Game.proof(ped, 0) end
    m = nil
end

return Merge
