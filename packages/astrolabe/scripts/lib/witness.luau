-- Somebody whom the mod sends strikes others, and whoever sees it calls the police. The game holds nobody to account for
-- that by itself: it was not the player who struck. So the report is made here: a call takes some seconds, and does not
-- get through when the one who makes it is stopped; police who are near need no call.
-- Call from vise.on_tick or on_unload only.

local Anim = require("@/anim")
local Around = require("@/around")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local People = require("@/people")
local sub, len = Gait.sub, Gait.len

local Witness = {}

Witness.CALLS = 7 -- seconds a call takes
local SEES, FRIGHT = 45, 20 -- metres from which somebody still sees it; metres round it where people are startled
local BESIDE = 5 -- metres: who is nearer than this gets away first, and does not call if there is somebody else
local NOTICES = 1.2 -- seconds until somebody does something about it
local TRIES = 4 -- so many try to call, one after the other
local CLOSE, BLOWS = 1.7, 1.0 -- metres and seconds: after so long so near in a fight they were struck, whatever the game says
local STARS = 3 -- the reports alone never bring more
local LAW = 0xA49E591C -- what the game calls the police
local PHONE, TAKES_OUT = "ambient@iteminteraction@cellphone@rh@voicecallurgent", 1.6 -- clips of the game's own; seconds of the first

local case = nil -- { by, foe, foes = { [e] = { near, worth } }, open, t, who, talks, tried, tries, law }

local function able(e) return Game.exists(e) and not Game.dead(e) and not Game.limp(e) and not Game.riding(e) end

-- `by` goes for `foe`.
function Witness.accuse(by, foe)
    case = case or { by = by, foes = {}, t = 0, tried = {}, tries = 0, law = {} }
    case.foe = foe
    if case.foes[foe] == nil then
        Game.forget_wounds(foe)
        case.foes[foe] = { near = 0, worth = 0 }
    end
    Anim.want(PHONE)
end

-- Whether they have struck somebody: from then on nobody looks away.
function Witness.known() return case ~= nil and case.known == true end

local function hang_up(c, at)
    local e = c.who
    c.who = nil
    if e == nil or not Game.exists(e) then return end
    Anim.give_back(e, PHONE, c.talks and "base" or "pullout")
    People.obey(e, false)
    if not Game.dead(e) and not Game.riding(e) then People.flee(e, at) end
end

-- What has been done since the last time: 1 when somebody was struck, 2 when they died of it, or 0.
local function done(c, at, fights, dt)
    local worst = 0
    for e, f in pairs(c.foes) do
        local there = Game.exists(e) and Game.coords(e)
        if not there then
            c.foes[e] = nil
        elseif f.worth == 0 then
            if fights and e == c.foe and len(sub(there, at)) < CLOSE then f.near = f.near + dt end
            if f.near > BLOWS or Game.wounded(c.by, e) then f.worth = 1 end
            worst = math.max(worst, f.worth)
        elseif f.worth == 1 and Game.dead(e) then
            f.worth, worst = 2, 2
        end
    end
    return worst
end

local function police(c, at)
    for _, o in ipairs(Around.near(at, SEES)) do
        if not o.car and o.e ~= c.by then
            if c.law[o.e] == nil then c.law[o.e] = Game.call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", o.e) == LAW end
            if c.law[o.e] and able(o.e) then return true end
        end
    end
    return false
end

-- Who calls: the nearest one who is not right beside them; those only when there is nobody else, and the one who was
-- struck last of all.
local function somebody(c, at)
    local best, least = nil, math.huge
    for _, o in ipairs(Around.near(at, SEES)) do
        local rank = o.far + (o.far < BESIDE and 100 or 0) + (c.foes[o.e] and 200 or 0)
        if not o.car and o.e ~= c.by and not c.tried[o.e] and rank < least and able(o.e) and not Game.attacks(o.e, c.by) then best, least = o.e, rank end
    end
    return best
end

local function report(c, ped, why)
    local stars = Game.call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped) or 0
    local to = math.min(STARS, math.max(stars + 1, c.open))
    if to > stars then Game.call("PLAYER::SET_PLAYER_WANTED_LEVEL", "h,i32->", ped, to) end
    Game.log(string.format("%s, stars: %d, before: %d", why, math.max(to, stars), stars))
    c.open, c.tried, c.tries = nil, {}, 0
end

-- Every frame while the one who strikes is the player's to send. `at`: where they are; `fights`: whether they fight now.
-- Returns what the player is to be told, or nil.
function Witness.tick(ped, at, fights, dt)
    local c = case
    if c == nil then return nil end
    c.t = c.t - dt
    local worst = done(c, at, fights, dt)
    if worst > 0 then
        Fx.startle(at, FRIGHT)
        if c.open == nil then c.t = NOTICES end
        c.known, c.open = true, math.max(c.open or 0, worst)
    end
    if c.open == nil then return nil end
    if (c.who or c.t <= 0) and police(c, at) then
        hang_up(c, at)
        report(c, ped, "the police saw it")
        Game.call("PLAYER::REPORT_POLICE_SPOTTED_PLAYER", "h,i32->", ped, 0)
        return nil
    end
    if c.who then
        if not able(c.who) then
            hang_up(c, at)
            c.t = NOTICES
            Game.log("the one who called the police was stopped")
        elseif c.t <= 0 then
            hang_up(c, at)
            report(c, ped, "the call got through")
        elseif not c.talks and c.t < Witness.CALLS - TAKES_OUT then
            c.talks = true
            Anim.borrow(c.who, PHONE, "base", true)
        end
        return nil
    end
    if c.t > 0 then return nil end
    local who = c.tries < TRIES and somebody(c, at) or nil
    if who == nil then
        c.open, c.tried, c.tries = nil, {}, 0
        Game.log("nobody is there who could call the police")
        return nil
    end
    c.who, c.t, c.talks, c.tried[who], c.tries = who, Witness.CALLS, false, true, c.tries + 1
    People.obey(who, true)
    People.stand(who)
    Anim.borrow(who, PHONE, "pullout", false)
    Game.log("somebody who saw it calls the police")
    return "Somebody is calling the police"
end

-- The one who struck is their own master again: what is not reported by now never is.
function Witness.stop(at)
    if case == nil then return end
    hang_up(case, at)
    case = nil
end

return Witness
