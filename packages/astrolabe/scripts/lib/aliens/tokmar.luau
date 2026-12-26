-- TOKMAR, the strong alien: a domed shell of stone, a small head between the shoulders, forearms down to the
-- ground with fists like mallets, short legs and a heavy tail. model/tokmar.py makes the models. What he can do is
-- in tokmar_powers.luau.

local Costume = require("@/costume")
local Film = require("@/film")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Might = require("@/aliens/tokmar_powers")
local Shell = require("@/shell")
local Sound = require("@/sound")
local add, norm, cross, rotate = Gait.add, Gait.norm, Gait.cross, Gait.rotate

local FOLDER, BUILD = "tokmar", "build 1" -- a new number for every change of the models

-- How he is built, metres and radians: lib/giant.luau.
local SHAPE = { legs = 1.05, hips = 0.21, back = 1.16, stoop = math.rad(36), shoulder = { 0.60, 0.02, -0.12 }, head = { 0, 0.40, 0.22 },
    upper = 0.80, fore = 0.74, fist = 0.46, round = { { 0, -0.20, -0.30, 0.80 }, { 0, 0, -1.16, 0.38 }, { 0, 0.40, 0, 0.20 } } }

-- Small models first. `off`: right, ahead and up from the neck.
local SPEC = { { model = "tk_eyes", part = "head" }, { model = "tk_seams", part = "chest", off = { 0, -0.24, -0.27 } } }
for k, name in ipairs({ "a", "b", "c" }) do table.insert(SPEC, { model = "tk_tail_" .. name, part = "tail" .. k }) end
local function both(models, part)
    for _, s in ipairs({ "L", "R" }) do
        for _, model in ipairs(models) do table.insert(SPEC, { model = model, part = part .. s }) end
    end
end
for k = 1, 6 do table.insert(SPEC, { model = "tk_shell_" .. k, part = "chest", off = { 0, -0.24, -0.27 } }) end
for k = 1, 3 do table.insert(SPEC, { model = "tk_trunk_" .. k, part = "chest", off = { 0, 0, -0.56 } }) end
for k = 1, 2 do
    table.insert(SPEC, { model = "tk_head_" .. k, part = "head" })
    table.insert(SPEC, { model = "tk_hips_" .. k, part = "hips" })
end
both({ "tk_upper_1", "tk_upper_2" }, "arm")
both({ "tk_fore_1", "tk_fore_2" }, "fore")
both({ "tk_thigh" }, "thigh")
both({ "tk_calf" }, "calf")
both({ "tk_foot" }, "foot")
table.insert(SPEC, { model = "tk_fist_l", part = "handL" })
table.insert(SPEC, { model = "tk_fist_r", part = "handR" })

local Body = Costume.new("TOKMAR", "tokmar, " .. BUILD, FOLDER, SPEC, SHAPE)
local Plates = Shell.new("TOKMAR's shell", "tokmar shell, " .. BUILD, FOLDER, { { "tk_plate_a", "tk_rim_a" }, { "tk_plate_b", "tk_rim_b" } },
    { radius = 1.12, high = 3.1, rows = 4 })

-- The tail: from the hips to its root; how long each piece is and how far it hangs down, radians.
local ROOT = { 0, -0.24, 0.02 }
local TAIL = { { long = 0.44, down = 0.90 }, { long = 0.38, down = 0.72 }, { long = 0.42, down = 0.12 } }
local sway, bend, facing = 0, 0, nil -- how far it has waved; how far it hangs behind in a turn, radians

local function wag(ped, dt)
    local f = Body.frame("hips")
    if f == nil then return end
    local flat = norm({ f.y[1], f.y[2], 1e-6 })
    local yaw = math.atan2(-flat[1], flat[2])
    local turned = facing and (yaw - facing + math.pi) % (2 * math.pi) - math.pi or 0
    facing = yaw
    bend = math.max(-0.5, math.min(0.5, bend * math.exp(-4 * dt) - 0.7 * turned))
    local v = Game.velocity(ped)
    local speed = math.sqrt(v[1] * v[1] + v[2] * v[2])
    sway = sway + dt * (1.6 + 1.1 * math.min(5, speed))
    local at = add(add(add(f.at, f.x, ROOT[1]), f.y, ROOT[2]), f.z, ROOT[3])
    for k, t in ipairs(TAIL) do
        local side = bend * k * 0.6 + (0.07 + 0.02 * math.min(5, speed)) * math.sin(sway - k * 0.8)
        local back = rotate({ -flat[1], -flat[2], 0 }, { 0, 0, 1 }, side)
        local right = norm(cross(back, { 0, 0, 1 }))
        local y = add({ back[1] * math.cos(t.down), back[2] * math.cos(t.down), 0 }, { 0, 0, -1 }, math.sin(t.down))
        Body.put("tail" .. k, at, right, y, cross(right, y))
        at = add(at, y, t.long)
    end
end

return {
    id = "tokmar", name = "TOKMAR", prefix = "tk_",
    line = "Strength: punches, throws cars, shakes the ground",
    colours = { "1F6F6B", "C98A2B", "F0E2C0" }, tint = 2,
    size = 1.55, shell = Plates, pose = "tk_enter", camera = Might.CAMERA,
    figure = {
        { 1, 0.1, 0.26, 0.36, 0.1, 0.055 }, { 1, 0.36, 0.1, 0.47, 0.07, 0.035 }, { 2, -0.14, 0.66, 0.14, 0.66, 0.27 },
        { 3, -0.24, 0.83, 0.24, 0.83, 0.01 }, { 3, -0.37, 0.7, 0.37, 0.7, 0.01 }, { 1, -0.12, 0.28, -0.13, 0.07, 0.07 },
        { 1, 0.12, 0.28, 0.13, 0.07, 0.07 }, { 1, -0.09, 0.44, 0.09, 0.44, 0.17 }, { 1, -0.3, 0.6, -0.4, 0.44, 0.07 },
        { 1, 0.3, 0.6, 0.4, 0.44, 0.07 }, { 1, -0.42, 0.4, -0.43, 0.13, 0.115 }, { 1, 0.42, 0.4, 0.43, 0.13, 0.115 },
        { 1, 0, 0.67, 0, 0.63, 0.095 }, { 3, -0.038, 0.67, -0.038, 0.67, 0.016 }, { 3, 0.038, 0.67, 0.038, 0.67, 0.016 },
    },

    want = function(at) Body.want(at) end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function(ped)
        Body.start()
        Might.start()
        sway, bend, facing = 0, 0, nil
        local at = Game.coords(ped)
        if at then Sound.play("tokmar/enter", at) end
    end,
    update = function(ped, dt)
        local human, why = Body.update(ped, dt)
        wag(ped, dt)
        if not Game.riding(ped) then Film.follow(ped, Might.camera(), dt) end
        return human, why
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Might.want(at) end
        return Might.tick(ped, dt, keys, Body)
    end,
    hud = function(tint) Might.powers.hud(tint) end,
    stop = function(ped)
        Might.stop(ped, Body)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Might.care(dt)
    end,
    unload = function()
        Body.unload()
        Might.unload()
    end,
    enter = function(ped, long) Might.enter(ped, long) end,
}
