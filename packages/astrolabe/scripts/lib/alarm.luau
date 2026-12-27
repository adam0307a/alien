-- Every vehicle round about lights up and blows its horn at the same time.
-- Call from vise.on_tick or on_unload only.
--
-- There is no command known that makes a horn sound, so the mod plays horns of its own where the vehicles are.

local Around = require("@/around")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Sound = require("@/sound")
local call = Game.call
local add, sub, len = Gait.add, Gait.sub, Gait.len

local Alarm = {}

Alarm.FAR, Alarm.LASTS = 60, 6.5 -- metres; seconds
local SPREADS = 90 -- metres a second it goes from vehicle to vehicle
local BLINK = 0.24 -- seconds the lights are on, and off
local HONKS, HONK_MOST = 0.62, 7 -- seconds from one blow of a horn to the next, about; so many horns, the nearest ones
local LAMPS = 6 -- so many throw light on the street as well
local WHITE = { 255, 236, 200 }

local alarm = nil -- { t, cars = { { e, wait, on, honk, nose }, ... } }

local function lights(e, on)
    call("VEHICLE::SET_VEHICLE_FULLBEAM", "h,b->", e, on)
    call("VEHICLE::_SET_VEHICLE_ALL_LIGHTS_ON", "h,b->", e, on)
    call("VEHICLE::SET_VEHICLE_INDICATOR_LIGHTS", "h,b,b->", e, true, on)
    call("VEHICLE::SET_VEHICLE_INDICATOR_LIGHTS", "h,b,b->", e, false, on)
end

-- Whether it is on.
function Alarm.on() return alarm ~= nil end

function Alarm.stop()
    if alarm == nil then return end
    for _, c in ipairs(alarm.cars) do
        if c.on ~= nil and Game.exists(c.e) then lights(c.e, false) end
    end
    alarm = nil
end

-- From `at` on; `sound`: the name of the horns. Returns how many vehicles there are.
function Alarm.start(at, sound)
    Alarm.stop()
    local cars = {}
    for _, o in ipairs(Around.all()) do
        local far = len(sub(o.at, at))
        if o.car and far < Alarm.FAR then table.insert(cars, { e = o.e, far = far }) end
    end
    if #cars == 0 then return 0 end
    table.sort(cars, function(a, b) return a.far < b.far end)
    for i, c in ipairs(cars) do
        local _, high = Game.reach(c.e)
        c.nose, c.wait, c.honk = high and high[2] or 2, c.far / SPREADS, i <= HONK_MOST and (i * 0.37) % 0.3 or nil
        c.lamp = i <= LAMPS
    end
    alarm = { t = 0, cars = cars, sound = sound, startle = 0 }
    Game.log(#cars .. " vehicles light up and blow their horns")
    return #cars
end

function Alarm.tick(dt, at)
    local a = alarm
    if a == nil then return end
    a.t, a.startle = a.t + dt, a.startle - dt
    if a.t > Alarm.LASTS then return Alarm.stop() end
    if a.startle <= 0 then
        a.startle = 2
        Fx.startle(at, Alarm.FAR * 0.6)
    end
    for _, c in ipairs(a.cars) do
        local t = a.t - c.wait
        local place = t > 0 and Game.exists(c.e) and Game.coords(c.e)
        if place then
            local on = math.floor(t / BLINK) % 2 == 0
            if on ~= c.on then
                c.on = on
                lights(c.e, on)
            end
            if on and c.lamp then
                local ahead = Game.axes(c.e)
                Fx.light(add(add(place, ahead, c.nose + 0.5), { 0, 0, 0.3 }), WHITE, 9, 22)
            end
            if c.honk then
                c.honk = c.honk - dt
                if c.honk <= 0 then
                    c.honk = HONKS * (0.75 + 0.6 * math.random())
                    Sound.play(a.sound, place, 0.9)
                end
            end
        end
    end
end

return Alarm
