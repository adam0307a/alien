-- KORZAN, the fire alien: plates of volcanic glass with ember between them, a flame in a chest like a
-- lantern, and a smoking mane. model/korzan.py makes the models. What he can do is in korzan_powers.luau.

local Costume = require("@/costume")
local Fire = require("@/aliens/korzan_powers")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Shell = require("@/shell")
local Sound = require("@/sound")
local add, sub, norm, cross, rotate = Gait.add, Gait.sub, Gait.norm, Gait.cross, Gait.rotate

local FOLDER, BUILD = "korzan", "build 1" -- a new number for every change of the models
local SIZE = 1.15 -- times human size: 2.1 m
local VIOLET = { 138, 91, 255 }

-- Small models first. A part the skeleton does not have is placed by `burn`.
local SPEC = { { model = "kz_eyes", part = "head" }, { model = "kz_core", part = "core" }, { model = "kz_flame_a", part = "flame_a" }, { model = "kz_flame_b", part = "flame_b" } }
local function both(model, part)
    for _, s in ipairs({ "L", "R" }) do table.insert(SPEC, { model = model, part = part .. s }) end
end
for _, limb in ipairs({ "arm", "fore", "thigh", "calf" }) do
    both("kz_" .. limb .. "_ember", limb)
    both("kz_" .. limb, limb)
end
for _, part in ipairs({ "head", "chest", "hips" }) do table.insert(SPEC, { model = "kz_" .. part .. "_ember", part = part }) end
for _, p in ipairs({ { "kz_head", "head" }, { "kz_chest_1", "chest" }, { "kz_chest_2", "chest" }, { "kz_chest_3", "chest" }, { "kz_hips", "hips" },
    { "kz_hand_l", "handL" }, { "kz_hand_r", "handR" } }) do table.insert(SPEC, { model = p[1], part = p[2] }) end
both("kz_foot", "foot")
-- The mane: four tufts down the spine, each of fire and of smoke. Right, ahead and up from the neck.
local MANE = { { 0, -0.055, 0.035 }, { 0, -0.115, -0.060 }, { 0, -0.128, -0.170 }, { 0, -0.120, -0.280 } }
for i in ipairs(MANE) do
    local kind = i <= 2 and "a" or "b"
    table.insert(SPEC, { model = "kz_mane_" .. kind, part = "mane" .. i })
    table.insert(SPEC, { model = "kz_smoke_" .. kind, part = "smoke" .. i })
end
local HEARTH = { 0, 0.004, -0.225 } -- the middle of the flame, from the neck

local Body = Costume.new("KORZAN", "korzan, " .. BUILD, FOLDER, SPEC, SIZE)

-- Broken glass with the heat still behind it, wide enough for the mane.
local Plates = Shell.new("KORZAN's shell", "korzan shell, " .. BUILD, FOLDER, { { "kz_plate_a", "kz_rim_a" }, { "kz_plate_b", "kz_rim_b" } },
    { radius = 0.56, high = 2.45, rows = 4 })

local FLARE_UP, FLARE_DOWN = 0.45, 1.1 -- seconds the flame takes to shoot up, and to calm down again
local PROOF_SECONDS = 0.5
local proof_in = 0 -- seconds until the game is told again that fire does not hurt him
local BURNING = { "core", "flame_a", "flame_b", "mane1", "mane2", "mane3", "mane4" } -- what the water puts out
local out = false -- whether it has
local age, turn, sway = 0, 0, 0 -- seconds; how far the flame has turned and the mane has waved, radians
local flare, flares = 0, false -- 0 to 1: the flame shoots up and the mane waves; whether it is on the way up
local drift = { 0, 0, 0 } -- his velocity, smoothed: the fire hangs behind

local function burn(ped, dt)
    local f = Body.frame("chest")
    if f == nil then return end
    if flares then flare = math.min(1, flare + dt / FLARE_UP) else flare = math.max(0, flare - dt / FLARE_DOWN) end
    flares = flares and flare < 1
    age, turn, sway = age + dt, turn + dt * (2.6 + 5 * flare), sway + dt * (3.1 + 5 * flare)
    drift = add(drift, sub(Game.velocity(ped), drift), 1 - math.exp(-6 * dt))
    local function spot(p) return add(add(add(f.at, f.x, p[1]), f.y, p[2]), f.z, p[3]) end

    -- The flame stands up whatever he does, and leans away from where he goes.
    local up = norm(add(add({ 0, 0, 1 }, f.z, 0.8), drift, -0.07))
    local x = norm(cross(f.y, up))
    local y = cross(up, x)
    local hearth = spot(HEARTH)
    local lift = 0.008 * math.sin(age * 9.1) + 0.005 * math.sin(age * 15.7) + 0.03 * flare
    local function fire(part, angle, high)
        local r = rotate(x, up, angle)
        Body.put(part, add(hearth, up, high), r, cross(up, r), up)
    end
    fire("core", turn * 0.5, lift * 0.5)
    fire("flame_a", turn, lift)
    fire("flame_b", -turn * 1.4, 0.012 - lift)
    if out ~= Fire.out() then
        out = not out
        flares = not out
    end
    for _, part in ipairs(BURNING) do Body.show_part(part, not out) end
    if not out then Fx.light(hearth, VIOLET, 5 + 3 * flare, 16 + 3 * math.sin(age * 11) * math.sin(age * 7.3) + 40 * flare) end

    -- Every tuft sways a little later than the one over it, and lies back when he runs.
    local back = Gait.dot(drift, f.y)
    for i, at in ipairs(MANE) do
        local wave = (0.10 + 0.22 * flare) * math.sin(sway - i * 0.9) + 0.04 * math.sin(age * 7.7 - i * 1.7)
        local tilt = wave - 0.28 * flare + math.max(-0.35, math.min(0.75, back * 0.11))
        local side = (0.09 + 0.12 * flare) * math.sin(age * 2.3 - i * 1.1) - 0.05 * Gait.dot(drift, f.x)
        for k, part in ipairs({ "mane", "smoke" }) do
            local a, s = tilt + (k - 1) * 0.10 * math.sin(age * 4.3 - i), side * (k == 1 and 1 or -0.6)
            local r, u = rotate(f.x, f.z, s), rotate(f.z, f.x, a)
            local ahead = norm(cross(u, r))
            Body.put(part .. i, spot(at), norm(cross(ahead, u)), ahead, u)
        end
    end
end

return {
    id = "korzan", name = "KORZAN", prefix = "kz_",
    line = "Fire: fireballs, a jet of flame, a ring of fire",
    colours = { "12141F", "8A5BFF", "FFF1D6" }, tint = 2,
    size = SIZE, shell = Plates, pose = "kz_enter",
    figure = {
        { 2, -0.05, 0.86, -0.17, 0.93, 0.034 }, { 2, -0.17, 0.93, -0.29, 0.88, 0.02 }, { 2, -0.06, 0.79, -0.21, 0.81, 0.032 },
        { 2, -0.21, 0.81, -0.33, 0.73, 0.017 }, { 2, -0.08, 0.72, -0.22, 0.68, 0.024 }, { 1, -0.06, 0.47, -0.09, 0.24, 0.038 },
        { 1, 0.06, 0.47, 0.09, 0.24, 0.038 }, { 1, -0.09, 0.24, -0.08, 0.03, 0.03 }, { 1, 0.09, 0.24, 0.08, 0.03, 0.03 },
        { 1, -0.075, 0.7, -0.05, 0.5, 0.055 }, { 1, 0.075, 0.7, 0.05, 0.5, 0.055 }, { 1, -0.14, 0.74, -0.19, 0.54, 0.028 },
        { 1, 0.14, 0.74, 0.19, 0.54, 0.028 }, { 1, -0.19, 0.54, -0.17, 0.35, 0.022 }, { 1, 0.19, 0.54, 0.17, 0.35, 0.022 },
        { 2, 0, 0.69, 0, 0.58, 0.052 }, { 3, 0, 0.66, 0, 0.61, 0.026 }, { 1, 0, 0.8, 0.01, 0.95, 0.045 },
        { 3, -0.016, 0.92, -0.016, 0.88, 0.008 }, { 3, 0.016, 0.92, 0.016, 0.88, 0.008 },
    },

    want = function(at) Body.want(at) end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function(ped)
        Body.start()
        Fire.start()
        flare, flares, drift, out, proof_in = 0, false, { 0, 0, 0 }, false, 0
        local at = Game.coords(ped)
        if at then Sound.play("korzan/enter", at) end
    end,
    update = function(ped, dt)
        local human, why = Body.update(ped, dt)
        if Body.seen() then burn(ped, dt) end
        proof_in = proof_in - dt
        if proof_in <= 0 then
            proof_in = PROOF_SECONDS
            Game.proof(ped, Game.FIRE + Game.BLAST)
        end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Fire.want(at) end
        return Fire.tick(ped, dt, keys, Body)
    end,
    hud = function(tint) Fire.powers.hud(tint) end,
    stop = function(ped)
        Fire.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Fire.care(dt)
    end,
    unload = function()
        Body.unload()
        Fire.unload()
    end,
    enter = function() flares = true end,
}
