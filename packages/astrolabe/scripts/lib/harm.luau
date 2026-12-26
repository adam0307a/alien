-- What powers do to others: people are hurt, burn and are thrown; vehicles get hot, are pushed, and explode.
-- Call from vise.on_tick only. Takes what lib/around.luau gives: { e, at, car }.

local Gait = require("@/gait")
local Game = require("@/game")
local call = Game.call
local add, sub, len = Gait.add, Gait.sub, Gait.len

local Harm = {}

local BURN_AGAIN = 4 -- seconds until somebody is set on fire anew
local LIMP_SECONDS = 0.5 -- the longest wait until somebody has gone limp and can be thrown
local COOLS = 0.05 -- of its heat a vehicle loses in a second; at 1 it explodes
local LOOK = 1 -- seconds after which the log is told what came of it

local burnt, heat, flying = {}, {}, {} -- handle -> seconds left; 0 to 1; { v, left }
local watch, told = {}, {} -- { what, e, at, t }

local function tell(what, e, at)
    if told[what] then return end
    told[what] = true
    table.insert(watch, { what = what, e = e, at = at, t = 0 })
end

function Harm.burn(o)
    if o.car or burnt[o.e] then return end
    burnt[o.e] = BURN_AGAIN
    call("FIRE::START_ENTITY_FIRE", "h,f32,i32,i32->", o.e, 100, -1, 0)
    tell("burns", o.e, o.at)
end

-- Takes `share` of somebody's full health, or of what a vehicle stands.
function Harm.hurt(o, share)
    if not o.car then return Game.hurt(o.e, share) end
    heat[o.e] = (heat[o.e] or 0) + share
    if heat[o.e] >= 1 then
        heat[o.e] = -math.huge -- once is enough
        call("VEHICLE::EXPLODE_VEHICLE", "h,b,b,h->", o.e, true, false, Game.owner)
        Game.log("a vehicle got too hot")
    end
end

-- Throws somebody, or pushes a vehicle, metres a second. People have to be limp first: the game moves those who
-- stand.
function Harm.throw(o, v)
    if o.car then
        Game.set_velocity(o.e, add(Game.velocity(o.e), v))
    elseif flying[o.e] == nil then
        Game.go_limp(o.e)
        flying[o.e] = { v = v, left = LIMP_SECONDS }
        tell("flies", o.e, o.at)
    end
end

function Harm.tick(dt)
    for e, left in pairs(burnt) do burnt[e] = left > dt and left - dt or nil end
    for e, h in pairs(heat) do heat[e] = h > COOLS * dt and h - COOLS * dt or h < 0 and h or nil end
    for e, f in pairs(flying) do
        f.left = f.left - dt
        if f.left <= 0 or not Game.exists(e) then
            flying[e] = nil
        elseif Game.limp(e) then
            Game.set_velocity(e, f.v)
            flying[e] = nil
        end
    end
    for i = #watch, 1, -1 do
        local w = watch[i]
        w.t = w.t + dt
        if w.t > LOOK then
            table.remove(watch, i)
            local at = Game.exists(w.e) and Game.coords(w.e)
            if at and w.what == "burns" then
                Game.log("somebody who was set on fire burns: " .. tostring(call("FIRE::IS_ENTITY_ON_FIRE", "h->b", w.e)))
            elseif at then
                Game.log(string.format("somebody who was thrown is %.1f m away after %.1f s", len(sub(at, w.at)), w.t))
            end
        end
    end
end

function Harm.clear() burnt, heat, flying, watch = {}, {}, {}, {} end

return Harm
