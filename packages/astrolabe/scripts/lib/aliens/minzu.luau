-- MINZU, the tiny genius: a beetle of brass, eighteen centimetres long, that mends watches. Half of its head are two big
-- lenses, its feelers carry a screwdriver and a spanner, wheels turn under a glass on its back.
-- lib/scuttle.luau says how it moves, model/minzu.py makes the models. What it can do is in minzu_powers.luau.

local Film = require("@/film")
local Game = require("@/game")
local Gait = require("@/gait")
local Keys = require("@/keys")
local Parts = require("@/parts")
local Scuttle = require("@/scuttle")
local Shell = require("@/shell")
local Tinker = require("@/aliens/minzu_powers")

local FOLDER, BUILD = "minzu", "build 1" -- a new number for every change of the models

-- Small models first. `on`: what of him it is, the names of Scuttle.update; `i`: which one of a list.
local SPEC = {}
local function part(model, on, i, lid) table.insert(SPEC, { model = model, on = on, i = i, lid = lid }) end
for i = 1, 2 do
    part("mz_halo", "barrel", i)
    part("mz_lid", "barrel", i, true)
    part("mz_jaw", "jaw", i)
end
part("mz_driver", "tool", 1)
part("mz_spanner", "tool", 2)
for i, size in ipairs({ "a", "b", "c" }) do part("mz_wheel_" .. size, "wheel", i) end
part("mz_crown", "crown")
for i = 1, 2 do part("mz_feeler", "feeler", i) end
for i = 1, Scuttle.LEGS do
    part("mz_thigh", "thigh", i)
    part("mz_shank", "shank", i)
end
for i = 1, 2 do part("mz_barrel", "barrel", i) end
part("mz_head", "head")
part("mz_window", "belly")
part("mz_belly", "belly")
part("mz_thorax", "chest")
part("mz_case", "belly")

local Body = Parts.new("MINZU", "minzu, " .. BUILD, FOLDER, SPEC)
-- Pieces of the case of a watch, as large as a human needs them.
local Plates = Shell.new("MINZU's shell", "minzu shell, " .. BUILD, FOLDER, { { "mz_plate_a", "mz_rim_a" }, { "mz_plate_b", "mz_rim_b" } },
    { radius = 0.80, high = 1.95, rows = 3 })

local beetle = nil -- lib/scuttle.luau

local function draw(to, mood, dt)
    beetle = beetle or Scuttle.new(to)
    local pose = Scuttle.update(beetle, dt, to, mood)
    Tinker.drawn(pose, beetle.steps, Gait.len(to.velocity))
    for i, p in ipairs(SPEC) do
        local f = p.i and pose[p.on][p.i] or pose[p.on]
        Body.place(i, f.at, f.x, f.y, f.z)
        Body.show_piece(i, not p.lid or pose.shut[p.i])
    end
end

return {
    id = "minzu", name = "MINZU", prefix = "mz_",
    line = "Tiny genius: opens, drives and breaks machines",
    colours = { "B8893B", "2E4A3F", "FFD98A" }, tint = 1,
    size = 0.1, shell = Plates, camera = Tinker.CLOSE,
    close = { far = 0.62, high = 0.26, look = 0.075 }, -- the long transformation ends as near to him as this
    figure = {
        { 2, -0.16, 0.46, -0.36, 0.55, 0.02 }, { 2, 0.16, 0.46, 0.36, 0.55, 0.02 }, { 2, -0.36, 0.55, -0.45, 0.4, 0.015 },
        { 2, 0.36, 0.55, 0.45, 0.4, 0.015 }, { 2, -0.18, 0.32, -0.41, 0.34, 0.02 }, { 2, 0.18, 0.32, 0.41, 0.34, 0.02 },
        { 2, -0.41, 0.34, -0.48, 0.18, 0.015 }, { 2, 0.41, 0.34, 0.48, 0.18, 0.015 }, { 2, -0.14, 0.2, -0.34, 0.18, 0.02 },
        { 2, 0.14, 0.2, 0.34, 0.18, 0.02 }, { 2, -0.34, 0.18, -0.42, 0.02, 0.015 }, { 2, 0.34, 0.18, 0.42, 0.02, 0.015 },
        { 1, 0, 0.27, 0, 0.42, 0.215 }, { 3, 0, 0.36, 0, 0.36, 0.125 }, { 2, 0, 0.36, 0, 0.36, 0.07 },
        { 1, 0, 0.36, 0, 0.36, 0.028 }, { 1, -0.03, 0.66, 0.03, 0.66, 0.115 }, { 1, -0.115, 0.72, -0.115, 0.72, 0.105 },
        { 1, 0.115, 0.72, 0.115, 0.72, 0.105 }, { 3, -0.115, 0.72, -0.115, 0.72, 0.082 }, { 3, 0.115, 0.72, 0.115, 0.72, 0.082 },
        { 2, -0.115, 0.72, -0.115, 0.72, 0.034 }, { 2, 0.115, 0.72, 0.115, 0.72, 0.034 }, { 1, -0.05, 0.8, -0.16, 0.96, 0.012 },
        { 1, 0.05, 0.8, 0.16, 0.96, 0.012 }, { 3, -0.16, 0.96, -0.16, 0.96, 0.024 }, { 3, 0.16, 0.96, 0.16, 0.96, 0.024 },
    },

    want = function(at) Body.want(at) end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function()
        Body.show(false)
        beetle = nil
        Tinker.start()
    end,
    update = function(ped, dt)
        if Body.stage() == "failed" then return nil, Body.problem end
        if Tinker.over() then return nil, Tinker.over() end
        local at = Game.coords(ped)
        if at then Body.want(at) end
        local to, mood = Tinker.shape(ped)
        if not Body.ready(dt) then return to == nil end
        if to then
            draw(to, mood, dt)
            Film.follow(ped, Tinker.camera(), dt)
        else
            Body.show(false)
            beetle = nil
        end
        return to == nil
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Tinker.want(at) end
        return Tinker.tick(ped, dt, keys)
    end,
    aloft = Tinker.aloft,
    hud = function(tint) Tinker.hud(tint) end,
    stop = function(ped)
        Tinker.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Tinker.care(dt)
    end,
    unload = function()
        Body.unload()
        Tinker.unload()
    end,
    enter = function(ped, long) Tinker.enter(ped, long) end,
}
