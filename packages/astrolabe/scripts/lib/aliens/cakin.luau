-- CAKIN, the fast alien: as lean as a greyhound, leaning ahead, with a curved blade for each leg below the knee, a red
-- fin from the head down to the waist that never stands still, and one thin slit of light for eyes.
-- model/cakin.py makes the models. What he can do is in cakin_powers.luau.

local Costume = require("@/costume")
local Film = require("@/film")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Racer = require("@/racer")
local Rush = require("@/aliens/cakin_powers")
local Shell = require("@/shell")
local Sound = require("@/sound")
local add, sub, dot, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.norm, Gait.cross, Gait.rotate

local FOLDER, BUILD = "cakin", "build 1" -- a new number for every change of the models
-- 2.0 m, leaning. The lengths are those in model/cakin.py.
local SHAPE = { kind = Racer, legs = 1.15, hips = 0, thigh = 0.53, blade = 0.645, back = 0.60, stoop = 0.56, shoulder = { 0.165, 0.005, -0.052 }, upper = 0.335, fore = 0.33 }

-- Where the fin grows out of him, from the brow down to the waist: { part, right, ahead, up }. A leaf stands between
-- each two of them.
local ROOTS = { { "head", 0, 0.058, 0.176 }, { "head", 0, -0.034, 0.182 }, { "head", 0, -0.118, 0.142 }, { "neck", 0, 0.085, 0.046 }, { "chest", 0, -0.080, -0.012 },
    { "chest", 0, -0.108, -0.118 }, { "chest", 0, -0.112, -0.222 }, { "chest", 0, -0.094, -0.325 }, { "chest", 0, -0.082, -0.425 }, { "chest", 0, -0.082, -0.520 }, { "hips", 0, -0.082, 0.010 } }
local LEAVES = { "b", "a", "a", "a", "a", "b", "b", "b", "c", "c" }

-- Small models first. A part the skeleton does not have is placed here: the neck and the fin.
local SPEC = { { model = "ck_eyes", part = "head" }, { model = "ck_edge", part = "calfL" }, { model = "ck_edge", part = "calfR" } }
for _, p in ipairs({ { "ck_hand_l", "handL" }, { "ck_hand_r", "handR" }, { "ck_shoulder", "armL" }, { "ck_shoulder", "armR" } }) do table.insert(SPEC, { model = p[1], part = p[2] }) end
for i, kind in ipairs(LEAVES) do table.insert(SPEC, { model = "ck_leaf_" .. kind, part = "leaf" .. i }) end
for _, p in ipairs({ { "ck_arm", "armL" }, { "ck_arm", "armR" }, { "ck_neck", "neck" }, { "ck_hips", "hips" }, { "ck_fore", "foreL" }, { "ck_fore", "foreR" }, { "ck_torso", "chest" },
    { "ck_blade", "calfL" }, { "ck_blade", "calfR" }, { "ck_thigh", "thighL" }, { "ck_thigh", "thighR" }, { "ck_head", "head" }, { "ck_mantle", "chest" } }) do
    table.insert(SPEC, { model = p[1], part = p[2] })
end

local Body = Costume.new("CAKIN", "cakin, " .. BUILD, FOLDER, SPEC, SHAPE)
-- Long plates that the wind has bent.
local Plates = Shell.new("CAKIN's shell", "cakin shell, " .. BUILD, FOLDER, { { "ck_plate_a", "ck_rim_a" }, { "ck_plate_b", "ck_rim_b" } },
    { radius = 0.56, high = 2.35, rows = 4 })

local age = 0 -- seconds
local drift = { 0, 0, 0 } -- his velocity, smoothed: the fin lies back in the wind
local up = 0 -- 0 to 1: how far the fin has opened

local function dress(dt)
    local head, chest = Body.frame("head"), Body.frame("chest")
    if head == nil or chest == nil then return end
    age = age + dt
    drift = add(drift, sub(Rush.velocity(), drift), 1 - math.exp(-7 * dt))
    up = up + ((Rush.opens() and 1.25 or 1) - up) * (1 - math.exp(-9 * dt))

    -- The neck, from the chest into the skull.
    local to = add(add(head.at, head.z, 0.050), head.y, -0.040)
    local y = norm(sub(to, chest.at))
    local x = norm(add(chest.x, y, -dot(chest.x, y)))
    local z = cross(x, y)
    Body.put("neck", chest.at, x, y, z)

    local frames = { head = head, chest = chest, hips = Body.frame("hips"), neck = { at = chest.at, x = x, y = y, z = z } }
    local spots = {}
    for i, r in ipairs(ROOTS) do
        local f = frames[r[1]]
        spots[i] = add(add(add(f.at, f.x, r[2]), f.y, r[3]), f.z, r[4])
    end
    -- A wave runs down the fin, faster and flatter the faster he is.
    local wind = math.min(1, Gait.len(drift) / 25)
    for i in ipairs(LEAVES) do
        local a, b = spots[i], spots[i + 1]
        local along = norm(sub(a, b))
        -- They stand up on the head and turn towards his back on the way down.
        local back = Gait.mix(add(head.z, head.y, -0.15), { -chest.y[1], -chest.y[2], -chest.y[3] }, math.min(1, (i - 1) / 5))
        local out = norm(add(back, along, -dot(back, along)))
        local side = cross(along, out)
        local wave = (0.10 + 0.07 * wind + 0.10 * Rush.trembles()) * math.sin(age * (17 + 15 * wind) - i * 0.85) + 0.05 * math.sin(age * 29 - i * 2.1)
        out = rotate(out, along, wave)
        side = cross(along, out)
        local lies = 0.42 * wind + 0.75 * (1 - math.min(1, up)) - 0.30 * math.max(0, up - 1) + 0.05 * math.sin(age * 5.3 - i * 0.7)
        out, along = rotate(out, side, -lies), rotate(along, side, -lies)
        Body.put("leaf" .. i, Gait.mix(a, b, 0.5), side, along, out)
    end
end

return {
    id = "cakin", name = "CAKIN", prefix = "ck_",
    line = "Speed: 60 m/s, slows time, whirlwinds",
    colours = { "F4E3B0", "E0482E", "2B2B33" }, tint = 2,
    size = 1.12, shell = Plates, pose = "ck_enter",
    figure = {
        { 2, 0.2, 0.93, -0.02, 0.87, 0.024 }, { 2, -0.02, 0.87, -0.17, 0.7, 0.034 }, { 2, -0.17, 0.7, -0.22, 0.52, 0.02 },
        { 1, 0.08, 0.68, -0.1, 0.56, 0.024 }, { 1, -0.1, 0.56, -0.2, 0.62, 0.018 }, { 1, -0.08, 0.5, -0.24, 0.36, 0.046 },
        { 3, -0.24, 0.36, -0.42, 0.3, 0.022 }, { 3, -0.42, 0.3, -0.47, 0.12, 0.016 }, { 1, -0.08, 0.52, 0.13, 0.73, 0.062 },
        { 1, 0.13, 0.75, 0.2, 0.84, 0.034 }, { 1, 0.2, 0.86, 0.27, 0.87, 0.05 }, { 1, 0.27, 0.865, 0.41, 0.85, 0.022 },
        { 3, 0.24, 0.885, 0.35, 0.875, 0.009 }, { 1, -0.05, 0.49, 0.19, 0.4, 0.05 }, { 3, 0.19, 0.4, 0.1, 0.21, 0.024 },
        { 3, 0.1, 0.21, 0.19, 0.03, 0.02 }, { 3, 0.19, 0.03, 0.31, 0.04, 0.013 }, { 1, 0.13, 0.7, 0.27, 0.58, 0.024 },
        { 1, 0.27, 0.58, 0.37, 0.66, 0.018 },
    },

    want = function(at)
        Body.want(at)
        Rush.early(at)
    end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready" and not Rush.waits()
    end,
    start = function(ped)
        Body.start()
        Rush.start()
        drift, up = { 0, 0, 0 }, 0
        local at = Game.coords(ped)
        if at then Sound.play("cakin/enter", at) end
    end,
    update = function(ped, dt)
        Body.shape().run(Rush.state())
        Body.shape().shiver(0.016 * Rush.trembles())
        local human, why = Body.update(ped, dt)
        if Body.seen() then dress(dt) end
        local camera = Rush.camera()
        if camera then Film.follow(ped, camera, dt) end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Rush.want(at) end
        return Rush.tick(ped, dt, keys, Body)
    end,
    hud = function(tint) Rush.hud(tint) end,
    stop = function(ped)
        Rush.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Rush.care(dt)
    end,
    unload = function()
        Body.unload()
        Rush.unload()
    end,
    enter = function(ped, long) Rush.enter(ped, long) end,
}
