-- TELVAR, who flows into machines: hundreds of small squares of copper and strips of folded foil that hang together
-- loosely, so that every part of him comes a little after he does. His face is one square lid, and behind it is a tunnel
-- of turquoise light. model/telvar.py makes the models. What he can do is in telvar_powers.luau.

local Chain = require("@/chain")
local Copper = require("@/aliens/telvar_powers")
local Costume = require("@/costume")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Poser = require("@/poser")
local Shell = require("@/shell")
local Swarm = require("@/swarm")
local add, dot, len, norm, cross, mix, rotate = Gait.add, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local FOLDER, BUILD = "telvar", "build 1" -- a new number for every change of the models
local UP = { 0, 0, 1 }
local HINGE = { 0, 0.134, 0.188 } -- of the lid, from the bottom of his skull: right, ahead, up; as in model/telvar.py
local OPENS = 1.95 -- radians
local LAMP = { 0, 0.20, 0.112 } -- the light in his face
local SHOULDER = { 0.232, 0, -0.062 } -- from his neck
local FLAPS = { 0.27, 0.27, 0.27 } -- metres of the pieces of a strip of foil on his back

-- How the parts hang together: lib/swarm.luau.
local LOOSE = {
    footL = { fast = 16, loose = 0.07, order = 0 }, footR = { fast = 16, loose = 0.07, order = 0 }, calfL = { fast = 18, loose = 0.07, order = 0.12 }, calfR = { fast = 18, loose = 0.07, order = 0.12 },
    thighL = { fast = 24, loose = 0.05, order = 0.28 }, thighR = { fast = 24, loose = 0.05, order = 0.28 }, hips = { fast = 34, loose = 0.03, order = 0.42 }, chest = { fast = 40, loose = 0.03, order = 0.58 },
    armL = { fast = 22, loose = 0.05, order = 0.68 }, armR = { fast = 22, loose = 0.05, order = 0.68 }, foreL = { fast = 15, loose = 0.09, order = 0.76 }, foreR = { fast = 15, loose = 0.09, order = 0.76 },
    handL = { fast = 10, loose = 0.13, order = 0.84 }, handR = { fast = 10, loose = 0.13, order = 0.84 }, head = { fast = 20, loose = 0.05, order = 1 },
    pauldronL = { fast = 14, loose = 0.06, order = 0.7, rides = true }, pauldronR = { fast = 14, loose = 0.06, order = 0.7, rides = true },
}
-- Bits that hover beside him, and go round him slowly: { model, metres out, metres over his middle, radians, radians a second }.
local FLAKES = { { "a", 0.44, 0.52, 0.4, 0.31 }, { "b", 0.38, 0.05, 2.2, -0.42 }, { "c", 0.47, 0.30, 3.6, 0.25 }, { "a", 0.36, -0.42, 4.6, -0.36 }, { "b", 0.50, 0.78, 5.4, 0.38 }, { "c", 0.34, -0.66, 1.2, 0.47 } }
for i = 1, #FLAKES do LOOSE["flake" .. i] = { fast = 5 - 0.4 * i, loose = 0.42, order = 0.15 * i } end

local swarm = Swarm.new(LOOSE)
Copper.body(swarm)

-- 2.0 m. The lengths are those in model/telvar.py.
local SHAPE = { kind = Poser, legs = 1.12, hips = 0.022, hip = { 0.115, 0, -0.05 }, thigh = 0.48, calf = 0.47, back = 0.525, stoop = 0.05, shoulder = SHOULDER, upper = 0.32, fore = 0.30, calm = 0.35, loose = swarm.place }

-- Small models first. A part the skeleton does not have is placed here: lid, pauldrons, waist, foil, flakes.
local SPEC = { { model = "tv_lamp", part = "head" } }
for i, f in ipairs(FLAKES) do table.insert(SPEC, { model = "tv_flake_" .. f[1], part = "flake" .. i }) end
for _, s in ipairs({ "L", "R" }) do
    for i, kind in ipairs({ "a", "b", "c" }) do table.insert(SPEC, { model = "tv_ribbon_" .. kind, part = "strip" .. s .. i }) end
end
for _, p in ipairs({ { "tv_pauldron", "pauldronL" }, { "tv_pauldron", "pauldronR" }, { "tv_lid", "lid" }, { "tv_foot", "footL" }, { "tv_foot", "footR" }, { "tv_core", "chest" }, { "tv_hand_l", "handL" }, { "tv_hand_r", "handR" },
    { "tv_arm", "armL" }, { "tv_arm", "armR" }, { "tv_fore", "foreL" }, { "tv_fore", "foreR" }, { "tv_waist", "chest" }, { "tv_calf", "calfL" }, { "tv_calf", "calfR" }, { "tv_thigh", "thighL" }, { "tv_thigh", "thighR" },
    { "tv_hips", "hips" }, { "tv_chest", "chest" }, { "tv_head", "head" } }) do
    table.insert(SPEC, { model = p[1], part = p[2] })
end

local Body = Costume.new("TELVAR", "telvar, " .. BUILD, FOLDER, SPEC, SHAPE)
-- Two layers of plates of small squares.
local Plates = Shell.new("TELVAR's shell", "telvar shell, " .. BUILD, FOLDER, { { "tv_plate_a", "tv_rim_a" }, { "tv_plate_b", "tv_rim_b" } },
    { radius = 0.56, high = 2.3, rows = 4 })

local strips = {} -- "L", "R" -> lib/chain.luau
local age = 0

local function put(part, at, x, y, z) Body.put(part, at, x, y, z) end
local function on(f, p, side) return add(add(add(f.at, f.x, p[1] * (side or 1)), f.y, p[2]), f.z, p[3]) end

-- Two strips of foil hang from his shoulder blades and trail behind him.
local function tick_strips(chest, v, ground, dt)
    local wind = math.min(1, len(v) / 7)
    for name, side in pairs({ L = -1, R = 1 }) do
        strips[name] = strips[name] or Chain.new(FLAPS, 9, 0.80, 0.5)
        local list = Chain.step(strips[name], on(chest, { 0.085, -0.125, -0.085 }, side), function(k)
            local swing = 0.16 * math.sin(age * (1.7 + 5 * wind) - k * 3 + side)
            return add(add(add({ 0, 0, 0 }, UP, -1 + 0.80 * wind), chest.y, -0.42 - 1.0 * wind + 0.4 * k), chest.x, side * (0.24 + 0.10 * k) + swing)
        end, chest.x, dt, ground)
        for i, p in ipairs(list) do put("strip" .. name .. i, p.at, p.x, p.y, p.z) end
    end
end

local function dress(ped, open, dt)
    local head, chest = Body.frame("head"), Body.frame("chest")
    local at = Game.coords(ped)
    if head == nil or chest == nil or at == nil then return end
    age = age + dt
    local a = open * OPENS + 0.02 * math.sin(age * 13) * open
    put("lid", on(head, HINGE), head.x, rotate(head.y, head.x, a), rotate(head.z, head.x, a))
    Fx.light(on(head, LAMP), { 64, 220, 206 }, 2.4 + 2 * open, 2.2 + 0.5 * math.sin(age * 3.1) + 8 * open)

    for name, side in pairs({ L = -1, R = 1 }) do
        local arm = Body.frame("arm" .. name)
        -- They go half of the way when an arm is raised.
        local z = norm(mix(chest.z, { -arm.y[1], -arm.y[2], -arm.y[3] }, 0.35))
        local x = add({ 0, 0, 0 }, chest.x, side)
        x = norm(add(x, z, -dot(x, z)))
        put("pauldron" .. name, swarm.place("pauldron" .. name, add(on(chest, SHOULDER, side), z, 0.020), x, cross(z, x), z))
    end
    tick_strips(chest, Game.velocity(ped), at[3] - 1, dt)

    for i, f in ipairs(FLAKES) do
        local b = f[4] + f[5] * age
        local out = { math.cos(b), math.sin(b), 0 }
        local to = add(add(at, out, f[2] + 0.05 * math.sin(age * 0.9 + i)), UP, f[3] + 0.08 * math.sin(age * 0.7 + i * 2))
        local y = norm(add(out, UP, 0.5 * math.sin(age * 0.8 + i * 1.3)))
        local x = norm(cross(y, UP))
        x = rotate(x, y, age * 0.6 * (i % 2 == 0 and 1 or -1))
        put("flake" .. i, swarm.place("flake" .. i, to, x, y, cross(x, y)))
    end
end

return {
    id = "telvar", name = "TELVAR", prefix = "tv_",
    line = "Machines: flows into cars, copper whip, shield",
    colours = { "B5602F", "F2C9A0", "35D0C6" }, tint = 1,
    size = 1.12, shell = Plates, rides = true,
    -- Plates that do not touch: the square ones have `true` at the end.
    figure = {
        { 1, -0.21, 0.74, -0.21, 0.74, 0.029, true }, { 1, -0.14, 0.74, -0.14, 0.74, 0.029, true }, { 2, -0.07, 0.74, -0.07, 0.74, 0.029, true },
        { 1, 0, 0.74, 0, 0.74, 0.029, true }, { 1, 0.07, 0.74, 0.07, 0.74, 0.029, true }, { 1, 0.14, 0.74, 0.14, 0.74, 0.029, true },
        { 2, 0.21, 0.74, 0.21, 0.74, 0.029, true }, { 1, -0.17, 0.67, -0.17, 0.67, 0.029, true }, { 2, -0.102, 0.67, -0.102, 0.67, 0.029, true },
        { 1, -0.034, 0.67, -0.034, 0.67, 0.029, true }, { 1, 0.034, 0.67, 0.034, 0.67, 0.029, true }, { 1, 0.102, 0.67, 0.102, 0.67, 0.029, true },
        { 2, 0.17, 0.67, 0.17, 0.67, 0.029, true }, { 2, -0.14, 0.6, -0.14, 0.6, 0.029, true }, { 1, -0.07, 0.6, -0.07, 0.6, 0.029, true },
        { 1, 0, 0.6, 0, 0.6, 0.029, true }, { 1, 0.07, 0.6, 0.07, 0.6, 0.029, true }, { 2, 0.14, 0.6, 0.14, 0.6, 0.029, true },
        { 1, -0.11, 0.53, -0.11, 0.53, 0.029, true }, { 1, -0.037, 0.53, -0.037, 0.53, 0.029, true }, { 1, 0.037, 0.53, 0.037, 0.53, 0.029, true },
        { 2, 0.11, 0.53, 0.11, 0.53, 0.029, true }, { 1, -0.11, 0.46, -0.11, 0.46, 0.029, true }, { 1, -0.037, 0.46, -0.037, 0.46, 0.029, true },
        { 2, 0.037, 0.46, 0.037, 0.46, 0.029, true }, { 1, 0.11, 0.46, 0.11, 0.46, 0.029, true }, { 1, -0.27, 0.68, -0.27, 0.68, 0.029, true },
        { 1, -0.3, 0.61, -0.3, 0.61, 0.029, true }, { 2, -0.31, 0.54, -0.31, 0.54, 0.029, true }, { 1, -0.32, 0.47, -0.32, 0.47, 0.029, true },
        { 1, -0.32, 0.4, -0.32, 0.4, 0.029, true }, { 1, -0.09, 0.38, -0.09, 0.38, 0.029, true }, { 2, -0.1, 0.31, -0.1, 0.31, 0.029, true },
        { 1, -0.11, 0.24, -0.11, 0.24, 0.029, true }, { 1, -0.11, 0.17, -0.11, 0.17, 0.029, true }, { 1, -0.12, 0.1, -0.12, 0.1, 0.029, true },
        { 2, -0.13, 0.03, -0.13, 0.03, 0.029, true }, { 1, 0.27, 0.68, 0.27, 0.68, 0.029, true }, { 1, 0.3, 0.61, 0.3, 0.61, 0.029, true },
        { 2, 0.31, 0.54, 0.31, 0.54, 0.029, true }, { 1, 0.32, 0.47, 0.32, 0.47, 0.029, true }, { 1, 0.32, 0.4, 0.32, 0.4, 0.029, true },
        { 1, 0.09, 0.38, 0.09, 0.38, 0.029, true }, { 2, 0.1, 0.31, 0.1, 0.31, 0.029, true }, { 1, 0.11, 0.24, 0.11, 0.24, 0.029, true },
        { 1, 0.11, 0.17, 0.11, 0.17, 0.029, true }, { 1, 0.12, 0.1, 0.12, 0.1, 0.029, true }, { 2, 0.13, 0.03, 0.13, 0.03, 0.029, true },
        { 1, -0.4, 0.76, -0.4, 0.76, 0.014, true }, { 1, 0.42, 0.62, 0.42, 0.62, 0.014, true }, { 1, -0.44, 0.5, -0.44, 0.5, 0.014, true },
        { 1, 0.24, 0.86, 0.24, 0.86, 0.014, true }, { 1, -0.25, 0.93, -0.25, 0.93, 0.014, true }, { 1, 0.4, 0.3, 0.4, 0.3, 0.014, true },
        { 1, 0, 0.9, 0, 0.9, 0.085, true }, { 3, 0, 0.9, 0, 0.9, 0.052, true }, { 2, 0, 0.9, 0, 0.9, 0.02, true },
    },

    want = function(at)
        Body.want(at)
        if Body.stage() == "ready" then Copper.squares(at) end
    end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function(ped)
        Body.start()
        swarm.reset()
        strips = {}
        Copper.start(Game.coords(ped) or { 0, 0, 0 })
    end,
    update = function(ped, dt)
        Copper.breathe(dt, Game.coords(ped), Body.seen() and Body.frame("head") or nil)
        local open, limbs = Copper.mood(dt)
        Body.shape().limbs(limbs)
        local hidden = Copper.hidden()
        Body.veil(hidden)
        local human, why = Body.update(ped, dt)
        if Body.seen() then dress(ped, open, dt) end
        if hidden and human ~= nil then return false end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then
            Copper.squares(at)
            Copper.want(at)
        end
        return Copper.tick(ped, dt, keys, Body)
    end,
    hud = function(tint) Copper.hud(tint) end,
    stop = function(ped)
        Copper.stop(ped)
        Body.veil(false)
        Body.remove()
        Body.retry()
        swarm.reset()
    end,
    tick = function(dt)
        Body.tick(dt)
        Copper.care(dt)
    end,
    unload = function()
        Body.unload()
        Copper.unload()
    end,
}
