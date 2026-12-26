-- Bullets that do not reach the player, because something is in the way that the game knows nothing about: a shield,
-- a wall. The game does not tell where a bullet is. So it is asked who fires, and who has hurt the player.
-- Call from vise.on_tick only.
--
-- It is not known yet whether the game tells who fires at the player: vise.log says what it answered.

local Around = require("@/around")
local Gait = require("@/gait")
local Game = require("@/game")
local sub, len = Gait.sub, Gait.len

local Guns = {}

local FAR = 60 -- metres
local FACES = math.rad(35) -- somebody who fires at the player looks no further past them than this
local AGAIN = 0.28 -- seconds until the next shot of the same one counts
local LOOK_EVERY = 0.2 -- seconds between looks at who is out to get the player
local PROOF_AGAIN = 0.5 -- seconds after which the game is told once more

local rest = {} -- handle -> seconds until their next shot counts
local before = nil -- the player's health in the frame before
local proof, proof_in, look_in, safe = false, 0, 0, false
local told = {}

local function tell(name, text)
    if told[name] then return end
    told[name] = true
    Game.log(text)
end

local function set_proof(ped, on, dt)
    proof_in = proof_in - dt
    if on == proof and (not on or proof_in > 0) then return end
    proof, proof_in = on, PROOF_AGAIN
    Game.proof(ped, on and Game.BULLETS or 0)
end

-- How far past the player somebody looks, radians.
local function off(o, at)
    local d = sub(at, o.at)
    local yaw = Game.heading(o.e) or 0
    return math.abs((yaw - math.atan2(-d[1], d[2]) + math.pi) % (2 * math.pi) - math.pi)
end

-- Every frame while something is in the way. `always`: bullets do nothing to the player at all, else only while
-- everybody who is out to get them is behind it. `cover(o)`: where the way from somebody to the player is blocked, or
-- nil; `stopped(o, place)`: a bullet of theirs has been stopped there.
function Guns.tick(ped, at, dt, always, cover, stopped)
    for e, left in pairs(rest) do rest[e] = left > dt and left - dt or nil end
    look_in = look_in - dt
    local look = look_in <= 0
    if look then look_in = LOOK_EVERY end
    local now = Game.health(ped)
    local hurt = before ~= nil and now ~= nil and now > 0 and now < before
    local behind, open, back = 0, 0, false
    for _, o in ipairs(Around.all()) do
        local far = len(sub(o.at, at))
        if not o.car and far < FAR then
            local fires = Game.shoots(o.e)
            local place = (fires or hurt or look) and cover(o) or nil
            if look and not always and Game.attacks(o.e, ped) then
                if place then behind = behind + 1 else open = open + 1 end
            end
            local turned = fires and off(o, at) or 0
            if fires then tell("fires", string.format("somebody %.0f m away fires, looking %.0f degrees past the player, %s", far, math.deg(turned), place and "covered" or "not covered")) end
            local wounds = hurt and place ~= nil and Game.wounded(o.e, ped)
            if wounds then
                tell("wounds", string.format("covered, and still hurt by somebody %.0f m away: %d of %d, given back", far, before - now, before))
                back = true
            end
            if place and (wounds or fires and turned < FACES) and not rest[o.e] then
                rest[o.e] = AGAIN
                stopped(o, place)
            end
        end
    end
    if hurt then
        if back then
            Game.heal(ped, before)
            now = before
        else
            tell("nobody", string.format("hurt behind cover, %d of %d, and nobody is to blame", before - now, before))
        end
        Game.forget_wounds(ped)
    end
    before = now
    if look then safe = behind > 0 and open == 0 end
    set_proof(ped, always or safe, dt)
end

-- Nothing is in the way any more.
function Guns.stop(ped)
    if proof and ped then Game.proof(ped, 0) end
    rest, before, proof, proof_in, look_in, safe = {}, nil, false, 0, 0, false
end

return Guns
