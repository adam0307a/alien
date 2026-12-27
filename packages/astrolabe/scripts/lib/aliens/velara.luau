-- VELARA, the flyer, between a ray and a moth: a slender dark body with a collar of pale fur, a narrow face with two
-- pearls for eyes and two feathered feelers, two wings of one sheet each that hang from her like a cloak, and a long
-- tail with sacs of silk at its end. model/velara.py makes the models. What she can do is in velara_powers.luau.

local Chain = require("@/chain")
local Costume = require("@/costume")
local Film = require("@/film")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Poser = require("@/poser")
local Sail = require("@/sail")
local Shell = require("@/shell")
local Sound = require("@/sound")
local Wings = require("@/aliens/velara_powers")
local Aim = require("@/aim")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local FOLDER, BUILD = "velara", "build 1" -- a new number for every change of the models
local UP = { 0, 0, 1 }
-- 1.9 m. The lengths are those in model/velara.py.
local SHAPE = { kind = Poser, legs = 1.08, hips = -0.005, hip = { 0.088, 0, -0.045 }, thigh = 0.47, calf = 0.46, back = 0.50, stoop = 0.10, shoulder = { 0.142, 0.000, -0.045 }, upper = 0.31, fore = 0.30, calm = 0.65 }
local TAIL = { "a", "a", "b", "b", "c", "c", "c" }
local LINK = 0.21 -- metres of each piece of it
local SPINNERET = 0.20 -- metres of the sacs, up to where the silk comes out
local ROOT = { 0, -0.040, -0.135 } -- where the tail grows from her hips: right, ahead, up
local FEELER = { 0.030, 0.026, 0.232 } -- where a feeler grows from her head: out, ahead, up

-- Small models first. A part the skeleton does not have is placed here: wings, tail, feelers.
local SPEC = { { model = "vl_eyes", part = "head" }, { model = "vl_foot", part = "footL" }, { model = "vl_foot", part = "footR" }, { model = "vl_hand_l", part = "handL" }, { model = "vl_hand_r", part = "handR" },
    { model = "vl_feeler", part = "feelerL" }, { model = "vl_feeler", part = "feelerR" } }
for i, kind in ipairs(TAIL) do table.insert(SPEC, { model = "vl_tail_" .. kind, part = "tail" .. i }) end
for _, p in ipairs({ { "vl_arm", "armL" }, { "vl_arm", "armR" }, { "vl_sacs", "sacs" }, { "vl_fore", "foreL" }, { "vl_fore", "foreR" }, { "vl_thigh", "thighL" }, { "vl_thigh", "thighR" }, { "vl_calf", "calfL" }, { "vl_calf", "calfR" },
    { "vl_head", "head" }, { "vl_hips", "hips" }, { "vl_mantle", "chest" }, { "vl_torso", "chest" } }) do
    table.insert(SPEC, { model = p[1], part = p[2] })
end
for i = 4, 1, -1 do
    table.insert(SPEC, { model = "vl_wing_l" .. i, part = "wingL" .. i })
    table.insert(SPEC, { model = "vl_wing_r" .. i, part = "wingR" .. i })
end

local Body = Costume.new("VELARA", "velara, " .. BUILD, FOLDER, SPEC, SHAPE)
-- A cocoon of felted silk.
local Plates = Shell.new("VELARA's shell", "velara shell, " .. BUILD, FOLDER, { { "vl_plate_a", "vl_rim_a" }, { "vl_plate_b", "vl_rim_b" } },
    { radius = 0.56, high = 2.3, rows = 4 })

local sail, tail = Sail.new(), nil
local spots = {} -- where the end of her tail is
local age = 0

local function put(part, p) Body.put(part, p.at, p.x, p.y, p.z) end

-- The tail trails over the ground behind her, or lies in the wind behind her; when she throws it comes round her side.
local function tick_tail(hips, v, dt, ground)
    tail = tail or Chain.new({ LINK, LINK, LINK, LINK, LINK, LINK, LINK, SPINNERET }, 16, 0.86, 0.35)
    local root = add(add(add(hips.at, hips.x, ROOT[1]), hips.y, ROOT[2]), hips.z, ROOT[3])
    local speed = len(v)
    local flying = Wings.flying()
    local to, share = Wings.aims()
    local aim = to and norm(sub(to, add(root, UP, 0.3)))
    local back = flying and speed > 1 and norm(add(v, UP, 0.02)) or hips.y
    back = { -back[1], -back[2], -back[3] }
    local list = Chain.step(tail, root, function(k)
        local way
        local swing = (flying and 0.16 or 0.10) * math.sin(age * (flying and 5 or 1.6) - k * 4)
        if flying then
            way = add(add(back, hips.x, swing), UP, -0.30 * (1 - math.min(1, speed / 9)) + 0.16 * math.sin(age * 4 - k * 5) * k)
        else
            -- Down first, then away over the ground, and up again at its end.
            local low = 1 - math.min(1, speed / 5) * 0.55
            way = add(add(add({ 0, 0, 0 }, back, 0.35 + 1.5 * k), hips.x, swing * (1 + 2 * k)), UP, low * (-1.45 * (1 - k) ^ 1.5 + 1.15 * k * k))
        end
        if aim and share > 0 then
            local round = add(add({ 0, 0, 0 }, hips.x, 0.9), UP, -0.55)
            local a = (1 - k) * (1 - k)
            local bow = add(add(add({ 0, 0, 0 }, hips.z, -a * 0.8), round, 2.4 * k * (1 - k)), aim, k * k * 1.6)
            way = mix(norm(way), norm(bow), share)
        end
        return way
    end, hips.x, dt * (aim and 2.2 or 1), ground)
    for i = 1, #TAIL do put("tail" .. i, list[i]) end
    put("sacs", list[#TAIL + 1])
    spots.tail = Chain.tip(tail)
end

local function dress(ped, dt)
    local head, chest, hips = Body.frame("head"), Body.frame("chest"), Body.frame("hips")
    if head == nil or chest == nil or hips == nil then return end
    age = age + dt
    local v = Wings.velocity(ped)
    local wings = Sail.pose(sail, chest, Wings.moves(), dt)
    if sail.beats then Wings.beats(chest.at, sail.strong) end
    for _, side in ipairs({ "L", "R" }) do
        for i = 1, 4 do put("wing" .. side .. i, wings[side][i]) end
    end
    local at = Game.coords(ped)
    tick_tail(hips, v, dt, not Wings.flying() and at and at[3] - 1 or nil)
    -- The feelers stand up and out, tremble, and lie back in the wind.
    local wind = math.min(1, len(v) / 22)
    for name, side in pairs({ L = -1, R = 1 }) do
        local from = add(add(add(head.at, head.x, FEELER[1] * side), head.y, FEELER[2]), head.z, FEELER[3])
        local twitch = 0.05 * math.sin(age * 2.1 + side) + 0.10 * math.max(0, math.sin(age * 0.7 + side * 1.3)) ^ 16 * math.sin(age * 31)
        local out = side * (0.46 + twitch)
        local z = rotate(rotate(head.z, head.y, out), head.x, 0.10 + 0.95 * wind + 0.04 * math.sin(age * 1.7))
        local x = norm(add(rotate(head.x, head.y, out), z, 0))
        x = norm(add(x, z, -dot(x, z)))
        Body.put("feeler" .. name, from, x, cross(z, x), z)
    end
end

return {
    id = "velara", name = "VELARA", prefix = "vl_",
    line = "Flight: sticky silk, gusts, slowing dust",
    colours = { "F3D9CF", "D8574A", "3A2A3F" }, tint = 1,
    size = 1.06, shell = Plates,
    figure = {
        { 2, -0.1, 0.74, -0.53, 0.86, 0.06 }, { 2, 0.1, 0.74, 0.53, 0.86, 0.06 }, { 2, -0.52, 0.7, -0.52, 0.7, 0.06 },
        { 2, 0.52, 0.7, 0.52, 0.7, 0.06 }, { 2, -0.45, 0.55, -0.45, 0.55, 0.055 }, { 2, 0.45, 0.55, 0.45, 0.55, 0.055 },
        { 2, -0.34, 0.43, -0.34, 0.43, 0.05 }, { 2, 0.34, 0.43, 0.34, 0.43, 0.05 }, { 1, -0.06, 0.72, -0.5, 0.84, 0.058 },
        { 1, 0.06, 0.72, 0.5, 0.84, 0.058 }, { 1, -0.06, 0.64, -0.47, 0.7, 0.075 }, { 1, 0.06, 0.64, 0.47, 0.7, 0.075 },
        { 1, -0.06, 0.56, -0.39, 0.56, 0.075 }, { 1, 0.06, 0.56, 0.39, 0.56, 0.075 }, { 1, -0.05, 0.48, -0.28, 0.44, 0.065 },
        { 1, 0.05, 0.48, 0.28, 0.44, 0.065 }, { 2, -0.16, 0.68, -0.38, 0.74, 0.018 }, { 2, 0.16, 0.68, 0.38, 0.74, 0.018 },
        { 2, -0.3, 0.6, -0.3, 0.6, 0.03 }, { 2, 0.3, 0.6, 0.3, 0.6, 0.03 }, { 3, 0, 0.34, 0.05, 0.14, 0.02 },
        { 3, 0.05, 0.14, 0.02, 0.02, 0.014 }, { 2, 0.02, 0.03, 0.02, 0.03, 0.032 }, { 3, -0.035, 0.36, -0.07, 0.12, 0.02 },
        { 3, 0.035, 0.36, 0.07, 0.12, 0.02 }, { 3, 0, 0.76, 0, 0.38, 0.05 }, { 3, 0, 0.86, 0, 0.84, 0.048 },
        { 1, -0.022, 0.865, -0.022, 0.865, 0.012 }, { 1, 0.022, 0.865, 0.022, 0.865, 0.012 }, { 3, -0.02, 0.9, -0.11, 0.99, 0.012 },
        { 3, 0.02, 0.9, 0.11, 0.99, 0.012 },
    },

    want = function(at) Body.want(at) end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function(ped)
        Body.start()
        Wings.start()
        sail, tail = Sail.new(), nil
        local at = Game.coords(ped)
        if at then Sound.play("velara/enter", at) end
    end,
    update = function(ped, dt)
        local _, look = Aim.look()
        local pose, limbs = Wings.posture(look)
        Body.shape().hold(pose)
        Body.shape().limbs(limbs)
        local human, why = Body.update(ped, dt)
        if Body.seen() then dress(ped, dt) end
        local camera = Wings.camera()
        if camera then Film.follow(ped, camera, dt) end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while she comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Wings.want(at) end
        return Wings.tick(ped, dt, keys, Body, spots.tail)
    end,
    aloft = Wings.aloft,
    hud = function(tint) Wings.hud(tint) end,
    stop = function(ped)
        Wings.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Wings.care(dt)
    end,
    unload = function()
        Body.unload()
        Wings.unload()
    end,
    enter = function(ped, long) Wings.enter(ped, long) end,
}
