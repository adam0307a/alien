-- JEODON, the crystal alien: rough stone outside, a geode inside. Chest, back and one temple have split open; the
-- left arm is a boulder, the right one is crystal and ends in a sword or an axe; five crystals float round the head.
-- model/jeodon.py makes the models. What he can do is in jeodon_powers.luau.

local Costume = require("@/costume")
local Crystal = require("@/aliens/jeodon_powers")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Shell = require("@/shell")
local Sound = require("@/sound")
local add, norm, cross, rotate = Gait.add, Gait.norm, Gait.cross, Gait.rotate

local FOLDER, BUILD = "jeodon", "build 1" -- a new number for every change of the models
local SIZE = 1.26 -- times human size: 2.3 m
local HONEY = { 255, 170, 70 }

-- Small models first. A part the skeleton does not have is placed here: the crown, the cracks, what the arm ends in.
local SPEC = { { model = "jd_eyes", part = "head" } }
for i = 1, 5 do table.insert(SPEC, { model = i % 2 == 1 and "jd_jewel_a" or "jd_jewel_b", part = "crown" .. i }) end
for _, p in ipairs({ { "jd_heart", "chest" }, { "jd_fist", "handL" }, { "jd_temple", "head" }, { "jd_shoulder", "chest" }, { "jd_sword", "sword" }, { "jd_axe", "axe" }, { "jd_arm_r", "armR" },
    { "jd_fore_r", "foreR" }, { "jd_foot", "footL" }, { "jd_foot", "footR" }, { "jd_arm_l", "armL" }, { "jd_fore_l", "foreL" }, { "jd_calf_l", "calfL" }, { "jd_calf_r", "calfR" },
    { "jd_thigh", "thighL" }, { "jd_thigh", "thighR" }, { "jd_hips", "hips" }, { "jd_breast", "chest" }, { "jd_spine", "chest" }, { "jd_head", "head" }, { "jd_torso_1", "chest" }, { "jd_torso_2", "chest" } }) do
    table.insert(SPEC, { model = p[1], part = p[2] })
end
-- The cracks in the stone, seen only while they glow, and what each of them lies on.
local VEINS = { { "jd_head_veins", "head" }, { "jd_torso_veins", "chest" }, { "jd_hips_veins", "hips" }, { "jd_arm_veins", "armL" }, { "jd_fore_veins", "foreL" },
    { "jd_thigh_veins", "thighL" }, { "jd_thigh_veins", "thighR" }, { "jd_calf_veins", "calfL" }, { "jd_calf_veins", "calfR" } }
for i, v in ipairs(VEINS) do table.insert(SPEC, { model = v[1], part = "vein" .. i }) end

local Body = Costume.new("JEODON", "jeodon, " .. BUILD, FOLDER, SPEC, SIZE)
-- Slabs of rough stone, with crystal inside.
local Plates = Shell.new("JEODON's shell", "jeodon shell, " .. BUILD, FOLDER, { { "jd_plate_a", "jd_rim_a" }, { "jd_plate_b", "jd_rim_b" } },
    { radius = 0.68, high = 2.65, rows = 4 })

local HEART = { -0.03, 0.10, -0.19 } -- the middle of the split in the chest, from the neck
local CROWN, CROWN_HIGH, CROWN_LEAN = 0.235, 0.262, math.rad(24) -- metres from the middle of the head, and over its bottom; how far the crystals lean out

local age, turn = 0, 0 -- seconds; how far the crown has gone round
local drift = { 0, 0, 0 } -- his velocity, smoothed: the crown hangs behind
local cracked = nil -- whether the cracks are to be seen
local worn = nil -- what the arm ends in

local function dress(ped, dt)
    local head, chest, fore = Body.frame("head"), Body.frame("chest"), Body.frame("foreR")
    if head == nil or fore == nil then return end
    age, turn = age + dt, turn + dt * (0.5 + 2.5 * Crystal.glow())
    drift = add(drift, Gait.sub(Game.velocity(ped), drift), 1 - math.exp(-5 * dt))
    local middle = add(add(add(head.at, head.z, CROWN_HIGH), head.y, -0.02), drift, -0.014)
    for i = 1, 5 do
        local out = rotate(head.x, head.z, turn + i * 2 * math.pi / 5)
        local side = cross(head.z, out)
        local lean = CROWN_LEAN + 0.10 * math.sin(age * 1.3 + i * 2)
        local z = norm(add({ head.z[1] * math.cos(lean), head.z[2] * math.cos(lean), head.z[3] * math.cos(lean) }, out, math.sin(lean)))
        local at = add(add(middle, out, CROWN + 0.10 * Crystal.glow()), head.z, 0.022 * math.sin(age * 1.9 + i * 1.7) + (i == 1 and 0.035 or 0))
        Body.put("crown" .. i, at, cross(side, z), side, z)
    end

    local arm, back = Crystal.arm()
    if arm ~= worn then
        worn = arm
        Body.show_part("sword", arm == "sword")
        Body.show_part("axe", arm == "axe")
    end
    Body.put(arm, add(fore.at, fore.y, -back), fore.x, fore.y, fore.z)

    local glow = Crystal.glow()
    local on = glow > 0.35 or glow > 0 and math.sin(age * 34) > 0.6 - 2 * glow
    if on ~= cracked then
        cracked = on
        for i in ipairs(VEINS) do Body.show_part("vein" .. i, on) end
    end
    if on then
        for i, v in ipairs(VEINS) do
            local f = Body.frame(v[2])
            Body.put("vein" .. i, f.at, f.x, f.y, f.z)
        end
    end
    local heart = add(add(add(chest.at, chest.x, HEART[1]), chest.y, HEART[2] + 0.12), chest.z, HEART[3])
    Fx.light(heart, HONEY, 4 + 4 * glow, 7 + 1.5 * math.sin(age * 2.1) + 45 * glow)
end

return {
    id = "jeodon", name = "JEODON", prefix = "jd_",
    line = "Crystal: splinters, a shield, a wall",
    colours = { "5B5750", "E8A33D", "5A3A5E" }, tint = 2,
    size = SIZE, shell = Plates, pose = "jd_enter",
    figure = {
        { 1, -0.09, 0.42, -0.11, 0.06, 0.058 }, { 1, 0.09, 0.42, 0.11, 0.06, 0.058 }, { 1, -0.09, 0.66, 0.09, 0.66, 0.125 },
        { 1, -0.04, 0.5, 0.04, 0.5, 0.105 }, { 3, -0.07, 0.74, 0.03, 0.55, 0.052 }, { 2, -0.06, 0.73, 0.02, 0.56, 0.03 },
        { 1, 0.23, 0.7, 0.28, 0.52, 0.052 }, { 1, 0.28, 0.52, 0.27, 0.35, 0.06 }, { 2, -0.22, 0.7, -0.28, 0.53, 0.048 },
        { 2, -0.28, 0.53, -0.37, 0.24, 0.034 }, { 2, -0.37, 0.24, -0.43, 0.06, 0.015 }, { 1, 0, 0.86, 0, 0.83, 0.062 },
        { 2, -0.028, 0.86, 0.028, 0.86, 0.011 }, { 2, -0.135, 0.88, -0.165, 0.89, 0.012 }, { 2, -0.095, 0.95, -0.118, 0.975, 0.012 },
        { 2, 0, 0.975, 0, 1.01, 0.012 }, { 2, 0.095, 0.95, 0.118, 0.975, 0.012 }, { 2, 0.135, 0.88, 0.165, 0.89, 0.012 },
    },

    want = function(at) Body.want(at) end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function(ped)
        Body.start()
        Crystal.start()
        drift, cracked, worn = { 0, 0, 0 }, nil, nil
        local at = Game.coords(ped)
        if at then Sound.play("jeodon/enter", at) end
    end,
    update = function(ped, dt)
        local human, why = Body.update(ped, dt)
        if Body.seen() then dress(ped, dt) end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Crystal.want(at) end
        return Crystal.tick(ped, dt, keys, Body)
    end,
    hud = function(tint) Crystal.powers.hud(tint) end,
    stop = function(ped)
        Crystal.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Crystal.care(dt)
    end,
    unload = function()
        Body.unload()
        Crystal.unload()
    end,
    enter = function(ped, long) Crystal.enter(ped, long) end,
}
