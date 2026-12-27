-- People and vehicles that are held up by something: silk on them, a web under them, dust round them. Everything that
-- holds somebody up is a hold with a name; the strongest one counts, and it is gone by itself a moment after nobody
-- has renewed it. Call from vise.on_tick or on_unload only.

local Gait = require("@/gait")
local Game = require("@/game")
local People = require("@/people")
local call = Game.call

local Mire = {}

local TOP = 24 -- metres a second a vehicle goes at half its pace, twice over: what a share of 1 would be
local BRAKES = 5 -- how fast a vehicle comes down to that, times a second
local STILL = 0.06 -- whoever has less than this left stands still
local LOOK = 1.5 -- seconds after which the log is told what came of it

local held = {} -- handle -> { o, holds = { name -> { share, left } }, stands, at, t }
local told = {}

-- Lets somebody go on with only `share` of their pace for `seconds`; 0: not at all.
function Mire.hold(o, name, share, seconds)
    local h = held[o.e]
    if h == nil then
        h = { o = o, holds = {}, stands = false, at = o.at, t = 0 }
        held[o.e] = h
    end
    h.holds[name] = { share = share, left = seconds }
end

-- How much of their pace somebody has left: 1 when nothing holds them.
function Mire.share(e)
    local least = 1
    for _, one in pairs(held[e] and held[e].holds or {}) do least = math.min(least, one.share) end
    return least
end

local function free(e, h)
    held[e] = nil
    if not Game.exists(e) then return end
    if h.o.car then
        if h.stands then call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, false) end
        return
    end
    Game.pace(e, 1)
    if h.stands then
        People.obey(e, false)
        People.wander(e)
    end
end

local function slow_car(e, h, share, dt)
    local stops = share < STILL
    local v = Game.velocity(e)
    local speed, most = Gait.len(v), TOP * share
    if stops and not h.stands and speed < 0.6 then
        h.stands = true
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, true)
    elseif h.stands and not stops then
        h.stands = false
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, false)
    elseif not h.stands and speed > most then
        local to = most + (speed - most) * math.exp(-BRAKES * dt)
        local k = speed > 0.01 and to / speed or 0
        Game.set_velocity(e, { v[1] * k, v[2] * k, v[3] })
    end
end

local function slow_person(e, h, share)
    Game.pace(e, math.max(0.05, share)) -- the game forgets it with every frame
    if share < STILL and not h.stands then
        h.stands = true
        People.obey(e, true)
        People.stand(e)
    elseif h.stands and share >= STILL then
        h.stands = false
        People.obey(e, false)
        People.wander(e)
    end
end

function Mire.tick(dt)
    for e, h in pairs(held) do
        for name, one in pairs(h.holds) do
            one.left = one.left - dt
            if one.left <= 0 then h.holds[name] = nil end
        end
        if next(h.holds) == nil or not Game.exists(e) or not h.o.car and Game.dead(e) then
            free(e, h)
        else
            local share = Mire.share(e)
            if h.o.car then slow_car(e, h, share, dt) else slow_person(e, h, share) end
            h.t = h.t + dt
            local what = h.o.car and "a vehicle" or "somebody"
            if h.t > LOOK and not told[what] then
                told[what] = true
                local at = Game.coords(e)
                Game.log(string.format("%s with %.2f of the pace went %.1f m in %.1f s", what, share, at and Gait.len(Gait.sub(at, h.at)) or 0, h.t))
            end
        end
    end
end

-- Everybody goes on as before, at once.
function Mire.clear() for e, h in pairs(held) do free(e, h) end end

return Mire
