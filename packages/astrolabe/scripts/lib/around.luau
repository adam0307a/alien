-- The people and vehicles near the player: whom a power could hit.
-- Call from vise.on_tick only.

local Gait = require("@/gait")
local Game = require("@/game")
local add, sub, dot, len = Gait.add, Gait.sub, Gait.dot, Gait.len

local Around = {}

local LOOK_EVERY = 0.25 -- seconds between looks at who is there
local CAR = 1.5 -- metres from the middle of a vehicle to where it begins, about
local PAST, PAST_CAR = 0.4, 2.6 -- metres the middle of somebody, or of a vehicle, may be past the end of a cone
local TALL = 0.7 -- metres somebody reaches up and down from their middle

local list, look_in = {}, 0 -- { e, at, car }: alive and on foot, or a vehicle

-- Every frame. `busy`: whether anybody has to be known.
function Around.tick(dt, busy)
    if not busy then
        list, look_in = {}, 0
        return
    end
    look_in = look_in - dt
    if look_in <= 0 then
        look_in, list = LOOK_EVERY, {}
        for _, e in ipairs(Game.peds()) do
            if Game.exists(e) and not Game.riding(e) then table.insert(list, { e = e }) end
        end
        for _, e in ipairs(Game.vehicles()) do table.insert(list, { e = e, car = true }) end
    end
    for i = #list, 1, -1 do
        local o = list[i]
        o.at = Game.exists(o.e) and (o.car or not Game.dead(o.e)) and Game.coords(o.e) or nil
        if o.at == nil then table.remove(list, i) end
    end
end

function Around.all() return list end

-- How far something is from a place: people are upright, vehicles are big.
local function off(o, p)
    local d = sub(o.at, p)
    d[3] = o.car and d[3] or math.max(0, math.abs(d[3]) - TALL)
    return math.max(0, len(d) - (o.car and CAR or 0))
end

-- Everybody nearer than `radius` to a place: { e, at, car, far }.
function Around.near(p, radius)
    local out = {}
    for _, o in ipairs(list) do
        local far = off(o, p)
        if far < radius then table.insert(out, { e = o.e, at = o.at, car = o.car, far = far }) end
    end
    return out
end

-- The first one that is nearer than `radius` to the way from `a` to `b`, and where on it.
function Around.on_way(a, b, radius)
    local d, best, where = sub(b, a), nil, 2
    for _, o in ipairs(list) do
        local k = math.max(0, math.min(1, dot(sub(o.at, a), d) / math.max(1e-6, dot(d, d))))
        if k < where and off(o, add(a, d, k)) < radius then best, where = o, k end
    end
    return best, best and add(a, d, where)
end

-- Everybody nearer than `radius` to the way from `a` to `b`.
function Around.passed(a, b, radius)
    local d, out = sub(b, a), {}
    for _, o in ipairs(list) do
        local k = math.max(0, math.min(1, dot(sub(o.at, a), d) / math.max(1e-6, dot(d, d))))
        if off(o, add(a, d, k)) < radius then table.insert(out, o) end
    end
    return out
end

-- Everybody in a cone: up to `reach` metres from `from` along `dir`, `wide` metres to the side at its end.
function Around.cone(from, dir, reach, wide)
    local out = {}
    for _, o in ipairs(list) do
        local deep = dot(sub(o.at, from), dir)
        local along = math.min(reach, deep)
        local far = off(o, add(from, dir, along))
        if along > 0 and deep < reach + (o.car and PAST_CAR or PAST) and far < 0.4 + wide * along / reach then table.insert(out, { e = o.e, at = o.at, car = o.car, far = along }) end
    end
    return out
end

return Around
