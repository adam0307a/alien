-- Somebody else's body, for a while: they go where the player wants, and strike whom he looks at. They are told so
-- again and again, as the game tells people of its own; nobody becomes the player.
-- Call from vise.on_tick or on_unload only.

local Around = require("@/around")
local Gait = require("@/gait")
local Game = require("@/game")
local People = require("@/people")
local add, sub, dot, len = Gait.add, Gait.sub, Gait.dot, Gait.len

local Ride = {}

Ride.SECONDS = 15
local AHEAD = 8 -- metres: the place they are sent to is always so far in front of them
local AGAIN, TURNS = 0.8, 0.97 -- seconds after which they are told once more; cosine of a turn that needs a new word
local REACH, WIDE = 12, 5 -- metres to somebody they go for, and beside the way the player looks
local FIGHTS, PARRIES = 3.5, 0.8 -- seconds they fight at most; seconds before the keys can call them off
local WATCH, WENT = 2, 0.7 -- after so many seconds of walking they must have come so many metres

local stubborn = false -- the game does not let them walk to a place: they are driven instead

function Ride.new(e)
    People.obey(e, true)
    People.stand(e)
    People.scream(e)
    return { e = e, t = 0, again = 0, fights = 0, walked = 0 }
end

-- Whether what they are told comes to anything; decided once for each of them.
local function watch(r, at, dt)
    if r.watched then return end
    if r.walked == 0 then r.from = at end
    r.walked = r.walked + dt
    if r.walked < WATCH then return end
    r.watched = true
    local went = len(sub(at, r.from))
    Game.log(string.format("the one he has taken over went %.1f m in %.1f s%s", went, r.walked, stubborn and ", driven" or ""))
    if went < WENT and not stubborn then
        stubborn = true
        r.told, r.watched, r.walked = nil, nil, 0
    end
end

local function fight(r, at, look)
    local best, far = nil, math.huge
    for _, o in ipairs(Around.cone(at, look, REACH, WIDE)) do
        if not o.car and o.far < far then best, far = o, o.far end
    end
    if best == nil then return false end
    People.fight(r.e, best.e)
    r.fights, r.told = FIGHTS, nil
    return true
end

-- Every frame. `way`: where the keys point, level, or nil; `look`: where the player looks, level; `strike`: the key for
-- it went down. Returns why it is over, or nil; and whether there was nobody to strike.
function Ride.step(r, dt, way, run, look, strike)
    r.t = r.t + dt
    if not Game.exists(r.e) then return "gone" end
    if Game.dead(r.e) then return "dead" end
    if Game.riding(r.e) then return "in a vehicle" end
    if r.t >= Ride.SECONDS then return "over" end
    local at = Game.coords(r.e)
    r.at, r.again, r.fights = at, r.again - dt, math.max(0, r.fights - dt)
    if Game.limp(r.e) then -- they have to get up first
        r.told = nil
        return nil
    end
    if strike and not fight(r, at, look) then return nil, true end
    if r.fights > 0 and not (way and r.fights < FIGHTS - PARRIES) then return nil end
    r.fights = 0
    if way then
        if r.told == nil or r.again <= 0 or dot(way, r.told) < TURNS or run ~= r.run then
            r.told, r.run, r.again = way, run, AGAIN
            if stubborn then People.flee(r.e, add(at, way, -3)) else People.walk(r.e, add(at, way, AHEAD), run and People.RUN or People.WALK) end
        end
        watch(r, at, dt)
    elseif r.told then
        r.told = nil
        People.stand(r.e)
    end
    return nil
end

-- They have themselves back, and fall down. `gently`: they only stand there.
function Ride.over(r, gently)
    if not Game.exists(r.e) then return end
    People.obey(r.e, false)
    if Game.dead(r.e) then return end
    People.wander(r.e)
    if not gently then Game.go_limp(r.e) end
end

return Ride
