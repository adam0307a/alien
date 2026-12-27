-- DERINGA, the one from the water, between an armoured fish of long ago and a mantis shrimp: a broad skull with an edge
-- of bone instead of teeth, a lower jaw on a hinge that shoots forward, plates in layers on her breast, a coral belly and
-- paddles folded along her lower arms. On land two legs; in the water they close to one tail of armoured rings with a fan
-- at its end. model/deringa.py makes the models. What she can do is in deringa_powers.luau.

local Aim = require("@/aim")
local Chain = require("@/chain")
local Costume = require("@/costume")
local Film = require("@/film")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Poser = require("@/poser")
local Shell = require("@/shell")
local Sound = require("@/sound")
local Tide = require("@/aliens/deringa_powers")
local add, len, norm, cross, rotate = Gait.add, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local FOLDER, BUILD = "deringa", "build 1" -- a new number for every change of the models
-- 2.2 m. The lengths are those in model/deringa.py.
local SHAPE = { kind = Poser, legs = 1.17, hips = 0.020, hip = { 0.075, 0, -0.10 }, thigh = 0.52, calf = 0.50, back = 0.58, stoop = 0.12, shoulder = { 0.262, 0.000, -0.055 }, upper = 0.36, fore = 0.34, calm = 0.45 }
local RINGS, RING, FAN = { "a", "b", "c", "d" }, 0.27, 0.42 -- the tail; metres of a ring, and of the fan
local ROOT = { 0, -0.010, -0.150 } -- where the tail begins, from her hips: right, ahead, up
local HINGE = { 0, 0.000, 0.080 } -- of the jaw, from the skull
local OPENS = 0.62 -- radians at most
local PIN = 0.95 -- how far along the lower arm the paddle turns
local FOLDED, SPREAD = 0.10, 1.35 -- radians it is turned out
local MOUTH = { 0, 0.34, 0.075 } -- where a jet comes out, from the skull

-- Small models first. A part the skeleton does not have is placed here: jaw, paddles, tail.
local SPEC = { { model = "dr_eyes", part = "head" }, { model = "dr_lights", part = "chest" }, { model = "dr_foot", part = "footL" }, { model = "dr_foot", part = "footR" }, { model = "dr_hand_l", part = "handL" }, { model = "dr_hand_r", part = "handR" },
    { model = "dr_jaw", part = "jaw" }, { model = "dr_paddle_l", part = "paddleL" }, { model = "dr_paddle_r", part = "paddleR" }, { model = "dr_fan", part = "fan" } }
for i, kind in ipairs(RINGS) do table.insert(SPEC, { model = "dr_ring_" .. kind, part = "ring" .. i }) end
for _, p in ipairs({ { "dr_arm_l", "armL" }, { "dr_arm_r", "armR" }, { "dr_fore_l", "foreL" }, { "dr_fore_r", "foreR" }, { "dr_calf", "calfL" }, { "dr_calf", "calfR" }, { "dr_thigh", "thighL" }, { "dr_thigh", "thighR" },
    { "dr_fin", "chest" }, { "dr_crest", "head" }, { "dr_hips", "hips" }, { "dr_breast", "chest" }, { "dr_torso", "chest" }, { "dr_skull", "head" } }) do
    table.insert(SPEC, { model = p[1], part = p[2] })
end
local LEGS = { "thighL", "thighR", "calfL", "calfR", "footL", "footR" }

local Body = Costume.new("DERINGA", "deringa, " .. BUILD, FOLDER, SPEC, SHAPE)
-- Large scutes grown together.
local Plates = Shell.new("DERINGA's shell", "deringa shell, " .. BUILD, FOLDER, { { "dr_plate_a", "dr_rim_a" }, { "dr_plate_b", "dr_rim_b" } },
    { radius = 0.62, high = 2.6, rows = 4 })

local tail = nil
local spread, age = 0, 0 -- how far the paddles are open, 0 to 1
local mouth = nil -- where it is

local function spot(f, v) return add(add(add(f.at, f.x, v[1]), f.y, v[2]), f.z, v[3]) end

-- The tail beats up and down; at rest it hangs and sways.
local function tick_tail(hips, dt)
    tail = tail or Chain.new({ RING, RING, RING, RING, FAN }, 22, 0.90, 0.25)
    local speed = len(Tide.velocity(nil) or { 0, 0, 0 })
    local beat = 0.16 + 0.34 * math.min(1, speed / 12)
    local stroke = Tide.stroke()
    local down = { -hips.z[1], -hips.z[2], -hips.z[3] }
    local list = Chain.step(tail, spot(hips, ROOT), function(k)
        return rotate(down, hips.x, beat * (0.25 + 1.3 * k) * math.sin(stroke - k * 2.6))
    end, hips.x, dt, Tide.bed())
    for i = 1, #RINGS do Body.put("ring" .. i, list[i].at, list[i].x, list[i].y, list[i].z) end
    local fan = list[#list]
    Body.put("fan", fan.at, fan.x, fan.y, fan.z)
end

local function dress(ped, dt)
    local head, hips = Body.frame("head"), Body.frame("hips")
    if head == nil or hips == nil then return end
    age = age + dt
    local swims = Tide.swims()
    for _, part in ipairs(LEGS) do Body.show_part(part, not swims) end
    for i = 1, #RINGS do Body.show_part("ring" .. i, swims) end
    Body.show_part("fan", swims)
    if swims then tick_tail(hips, dt) else tail = nil end

    local open, out = Tide.jaw()
    local a = -OPENS * open
    local y, z = rotate(head.y, head.x, a), rotate(head.z, head.x, a)
    Body.put("jaw", add(add(spot(head, HINGE), head.y, out), head.z, -0.25 * out), head.x, y, z)
    mouth = spot(head, MOUTH)

    -- The paddles open when she is slow in the water, and lie close to her when she is fast.
    local want = swims and 1 - 0.75 * math.min(1, len(Tide.velocity(nil)) / 14) or 0.04 + 0.03 * math.sin(age * 1.3)
    spread = spread + (want - spread) * (1 - math.exp(-6 * dt))
    for name, side in pairs({ L = 1, R = -1 }) do
        local f = Body.frame("fore" .. name)
        if f then
            -- Its outer side: +z of the left arm, -z of the right one.
            local outer = { f.z[1] * side, f.z[2] * side, f.z[3] * side }
            local turn = FOLDED + (SPREAD - FOLDED) * spread
            local along = rotate(f.y, outer, side * -turn)
            local x = cross(along, outer)
            Body.put("paddle" .. name, add(add(f.at, f.y, PIN * SHAPE.fore), outer, 0.062), x, along, outer)
        end
    end
end

return {
    id = "deringa", name = "DERINGA", prefix = "dr_",
    line = "Water: swims, bites, waves and whirlpools",
    colours = { "0F3D4C", "E9785B", "BFF3E6" }, tint = 3,
    size = 1.18, shell = Plates,
    swims = true, -- she can change in the water
    figure = {
        { 3, -0.35, 0.6, -0.43, 0.28, 0.024 }, { 3, 0.35, 0.6, 0.43, 0.28, 0.024 }, { 1, -0.1, 0.4, -0.13, 0.06, 0.055 },
        { 1, 0.1, 0.4, 0.13, 0.06, 0.055 }, { 1, -0.13, 0.045, -0.18, 0.035, 0.03 }, { 1, 0.13, 0.045, 0.18, 0.035, 0.03 },
        { 2, 0, 0.94, 0, 1, 0.022 }, { 1, -0.1, 0.66, 0.1, 0.66, 0.15 }, { 1, -0.06, 0.48, 0.06, 0.48, 0.115 },
        { 2, 0, 0.6, 0, 0.44, 0.055 }, { 3, -0.21, 0.73, 0.21, 0.73, 0.007 }, { 3, -0.2, 0.63, 0.2, 0.63, 0.007 },
        { 3, -0.15, 0.52, 0.15, 0.52, 0.007 }, { 1, -0.24, 0.68, -0.32, 0.53, 0.044 }, { 1, 0.24, 0.68, 0.32, 0.53, 0.044 },
        { 1, -0.32, 0.51, -0.31, 0.3, 0.055 }, { 1, 0.32, 0.51, 0.31, 0.3, 0.055 }, { 2, -0.085, 0.785, 0.085, 0.785, 0.04 },
        { 3, -0.07, 0.815, 0.07, 0.815, 0.01 }, { 1, -0.05, 0.89, 0.05, 0.89, 0.085 }, { 3, -0.085, 0.915, -0.085, 0.915, 0.017 },
        { 3, 0.085, 0.915, 0.085, 0.915, 0.017 },
    },

    want = function(at)
        Body.want(at)
        Tide.want_drops(at)
    end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function(ped)
        Body.start()
        Tide.start()
        tail, spread, mouth = nil, 0, nil
        local at = Game.coords(ped)
        if at then Sound.play("deringa/enter", at) end
    end,
    update = function(ped, dt)
        local _, look = Aim.look()
        local pose, limbs = Tide.posture(look)
        Body.shape().hold(pose)
        Body.shape().limbs(limbs)
        local human, why = Body.update(ped, dt)
        if Body.seen() then dress(ped, dt) end
        local camera = Tide.camera()
        if camera then Film.follow(ped, camera, dt) end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while she comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Tide.want(at) end
        return Tide.tick(ped, dt, keys, Body, mouth)
    end,
    aloft = Tide.aloft,
    hud = function(tint) Tide.hud(tint) end,
    stop = function(ped)
        Tide.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Tide.care(dt)
    end,
    unload = function()
        Body.unload()
        Tide.unload()
    end,
    enter = function(ped, long) Tide.enter(ped, long) end,
}
