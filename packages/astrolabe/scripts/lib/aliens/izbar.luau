-- IZBAR, the predator: the shoulders of a hyena and the head of a lynx, on four legs. Slabs of mossy stone along the spine
-- that can stand up, long thin ears, feelers with a light at their tips, amber eyes, a forked tail.
-- lib/beast.luau says how he moves, model/izbar.py makes the models. What he can do is in izbar_powers.luau.

local Beast = require("@/beast")
local Climb = require("@/climb")
local Film = require("@/film")
local Game = require("@/game")
local Gait = require("@/gait")
local Hunt = require("@/aliens/izbar_powers")
local Keys = require("@/keys")
local Parts = require("@/parts")
local Shell = require("@/shell")

local FOLDER, BUILD = "izbar", "build 1" -- a new number for every change of the models

-- Small models first. `on`: what of him it is, the names of Beast.update; `i`: which one of a list.
local SPEC = {}
local function part(model, on, i, eyes) table.insert(SPEC, { model = model, on = on, i = i, eyes = eyes }) end
part("iz_eyes", "head", nil, true)
part("iz_feelers", "feelers")
part("iz_tips", "feelers")
for k = 1, 2 do
    part("iz_ear", "ear", k)
    part("iz_hock", "hock", k)
end
part("iz_tail_b", "tail_b")
part("iz_tail_a", "tail_a")
for k = 1, 2 do
    part("iz_fore", "fore", k)
    part("iz_shank", "shank", k)
    part("iz_toes", "toes", k)
end
part("iz_jaw", "jaw")
part("iz_fork", "fork")
for k = 1, 2 do
    part("iz_arm", "arm", k)
    part("iz_thigh", "thigh", k)
    part("iz_paw", "paw", k)
end
part("iz_loin", "loin")
part("iz_hips", "hips")
part("iz_neck", "neck")
part("iz_head_1", "head")
part("iz_head_2", "head")
part("iz_chest", "chest")
for i, size in ipairs({ "a", "a", "b", "b", "b", "c" }) do part("iz_ridge_" .. size, "ridge", i) end

local Body = Parts.new("IZBAR", "izbar, " .. BUILD, FOLDER, SPEC)
-- Slabs of stone with moss on them.
local Plates = Shell.new("IZBAR's shell", "izbar shell, " .. BUILD, FOLDER, { { "iz_plate_a", "iz_rim_a" }, { "iz_plate_b", "iz_rim_b" } },
    { radius = 0.92, high = 1.75, rows = 3 })

local beast = nil -- lib/beast.luau
local probe = Climb.probe(Game.ray_cars)

local function draw(to, mood, dt)
    beast = beast or Beast.new(to.at, to.n, to.f, probe)
    local pose = Beast.update(beast, dt, to, mood, probe)
    Hunt.drawn(pose, beast.walk.steps, Gait.len(to.velocity))
    for i, p in ipairs(SPEC) do
        local f = p.i and pose[p.on][p.i] or pose[p.on]
        Body.place(i, f.at, f.x, f.y, f.z)
        Body.show_piece(i, not (p.eyes and pose.blinks))
    end
end

return {
    id = "izbar", name = "IZBAR", prefix = "iz_",
    line = "Predator: claws, pounces, follows scents",
    colours = { "2F3B2E", "8C8A6A", "F2B33D" }, tint = 3,
    size = 1.0, shell = Plates,
    figure = {
        { 1, -0.4, 0.5, -0.54, 0.64, 0.024 }, { 1, -0.54, 0.64, -0.67, 0.64, 0.015 }, { 1, -0.54, 0.64, -0.59, 0.78, 0.015 },
        { 1, -0.2, 0.42, -0.22, 0.24, 0.046 }, { 1, -0.22, 0.24, -0.16, 0.05, 0.034 }, { 1, 0.06, 0.5, 0.08, 0.26, 0.046 },
        { 1, 0.08, 0.26, 0.06, 0.05, 0.034 }, { 2, -0.3, 0.58, -0.33, 0.66, 0.034 }, { 2, -0.15, 0.64, -0.18, 0.73, 0.04 },
        { 2, 0, 0.71, -0.03, 0.81, 0.044 }, { 2, 0.14, 0.77, 0.12, 0.87, 0.04 }, { 1, -0.29, 0.46, 0.14, 0.6, 0.125 },
        { 1, 0.13, 0.61, 0.13, 0.61, 0.165 }, { 1, 0.2, 0.66, 0.36, 0.72, 0.095 }, { 1, 0.36, 0.69, 0.49, 0.64, 0.05 },
        { 1, 0.31, 0.78, 0.22, 0.98, 0.021 }, { 1, 0.37, 0.79, 0.33, 1, 0.019 }, { 1, 0.18, 0.5, 0.22, 0.26, 0.05 },
        { 1, 0.22, 0.26, 0.22, 0.05, 0.038 }, { 1, -0.3, 0.44, -0.36, 0.24, 0.056 }, { 1, -0.36, 0.24, -0.3, 0.05, 0.038 },
        { 3, 0.38, 0.735, 0.4, 0.73, 0.013 }, { 3, 0.46, 0.65, 0.55, 0.5, 0.007 }, { 3, 0.55, 0.5, 0.55, 0.5, 0.017 },
    },

    want = function(at)
        Body.want(at)
        Hunt.early(at)
    end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready"
    end,
    start = function()
        Body.show(false)
        beast = nil
        Hunt.start()
    end,
    update = function(ped, dt)
        if Body.stage() == "failed" then return nil, Body.problem end
        local at = Game.coords(ped)
        if at then Body.want(at) end
        local to, mood = Hunt.shape(ped)
        if not Body.ready(dt) then return to == nil end
        if to then
            draw(to, mood, dt)
            Film.follow(ped, Hunt.camera(), dt)
        else
            Body.show(false)
            beast = nil
        end
        return to == nil
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Hunt.want(at) end
        return Hunt.tick(ped, dt, keys)
    end,
    aloft = Hunt.aloft,
    hud = function(tint) Hunt.hud(tint) end,
    stop = function(ped)
        Hunt.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Hunt.care(dt)
    end,
    unload = function()
        Body.unload()
        Hunt.unload()
    end,
    enter = function(ped, long) Hunt.enter(ped, long) end,
}
