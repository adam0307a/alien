-- SISVEL, the ghost: layers of cloth that float like a jellyfish, no legs, two long hands that are joined to nothing,
-- and in the dark of the hood no face, only three slits of light.
-- lib/veil.luau says how the layers move, model/sisvel.py makes the models. What he can do is in sisvel_powers.luau.

local Film = require("@/film")
local Gait = require("@/gait")
local Game = require("@/game")
local Haunt = require("@/aliens/sisvel_powers")
local Keys = require("@/keys")
local Parts = require("@/parts")
local Shell = require("@/shell")
local Veil = require("@/veil")
local add = Gait.add

local FOLDER, BUILD = "sisvel", "build 1" -- a new number for every change of the models
local HEAD = 21030 -- what the game calls the bone SKEL_Head
local TRACE = 0.55 -- how much of the line round the hood and of the hems is seen while he is out of sight

-- Small models first. `on`: what of him it is, the names of Veil.pose; `trace`: it is what is left of him when he is
-- out of sight.
local SPEC = {}
local function part(model, on, i, more)
    local p = { model = model, on = on, i = i }
    for k, v in pairs(more or {}) do p[k] = v end
    table.insert(SPEC, p)
end
for i, name in ipairs({ "a", "b", "c" }) do part("sv_slit_" .. name, "hood", nil, { slit = i }) end
for i, name in ipairs({ "a", "b", "c" }) do part("sv_gape_" .. name, "hood", nil, { gape = i }) end
part("sv_lip", "hood", nil, { trace = true })
for i = 1, Veil.RIBBONS do part("sv_tail", "tails", i) end
for i = 1, Veil.RIBBONS do part("sv_frill", "frills", i) end
for i, name in ipairs({ "a", "b", "c" }) do part("sv_hem_" .. name, "bells", i, { trace = true }) end
for _, side in ipairs({ "L", "R" }) do
    part("sv_hand_" .. side:lower(), "hands", side, { claw = false })
    part("sv_claw_" .. side:lower(), "hands", side, { claw = true })
end
part("sv_inside", "hood")
part("sv_hood", "hood")
for i, name in ipairs({ "a", "b", "c" }) do part("sv_bell_" .. name, "bells", i) end
for i, name in ipairs({ "a", "b", "c" }) do
    for k = 1, Veil.LOOSE do part("sv_veil_" .. name, "loose", (i - 1) * Veil.LOOSE + k) end
end
-- One after the other they go out of sight, the lowest first, also when the game does not fade them.
local ORDER = { tails = 0.10, frills = 0.22, bells = 0.80, hands = 0.55, hood = 0.95 }
for _, p in ipairs(SPEC) do p.goes = p.on == "loose" and 0.35 + 0.05 * ((15 - p.i) % 15) * 0.8 or ORDER[p.on] end

local Body = Parts.new("SISVEL", "sisvel, " .. BUILD, FOLDER, SPEC)
-- Rags that have grown stiff.
local Plates = Shell.new("SISVEL's shell", "sisvel shell, " .. BUILD, FOLDER, { { "sv_plate_a", "sv_rim_a" }, { "sv_plate_b", "sv_rim_b" } },
    { radius = 0.58, high = 2.5, rows = 4 })

local veil = nil -- lib/veil.luau
local beats = 0
local faint = 0 -- what the game was told last
local told = false

-- Tells the game how much of him is seen, when that has changed.
local function fade(to)
    if to == faint then return end
    faint = to
    for i, p in ipairs(SPEC) do
        local h = Body.handle(i)
        if h then Game.fade(h, 1 - to * (p.trace and 1 - TRACE or 1)) end
    end
    if not told and to > 0.4 and to < 1 and Body.handle(#SPEC) then
        told = true
        Game.log(string.format("fading: asked for %d of 255, the game says %s", math.floor(255 * (1 - to) + 0.5), tostring(Game.faded(Body.handle(#SPEC)))))
    end
end

-- Whether a piece is to be seen in the shape `s`; `claws`: his fingers are spread.
local function seen(p, s, claws)
    if p.slit then return p.slit <= s.slits and not s.gape end
    if p.gape then return p.gape <= s.slits and s.gape == true end
    if p.trace then return s.trace end
    return s.body and s.faint < p.goes and (p.claw == nil or p.claw == claws)
end

-- In front of the face of the one he is in: there his slits float.
local function before_face(face)
    local at = Game.bone(face.e, HEAD)
    if at == nil then return nil end
    local ahead = { -math.sin(face.yaw), math.cos(face.yaw), 0 }
    return { at = add(add(at, { 0, 0, 1 }, -0.200), ahead, 0.035), x = { math.cos(face.yaw), math.sin(face.yaw), 0 }, y = ahead, z = { 0, 0, 1 } }
end

local function draw(s, dt)
    veil = veil or Veil.new(s.feet, s.yaw)
    local pose = Veil.pose(veil, s.feet, s.v, s.yaw, s.mood, dt)
    local n = math.floor(veil.beat / (2 * math.pi))
    if n ~= beats then
        beats = n
        Haunt.beats()
    end
    local face = s.face and before_face(s.face)
    fade(s.faint)
    for i, p in ipairs(SPEC) do
        local on = seen(p, s, pose.claws) and (s.face == nil or face ~= nil)
        if on then
            local f = face or pose[p.on]
            if face == nil and p.i then f = f[p.i] end
            Body.place(i, f.at, f.x, f.y, f.z)
        end
        Body.show_piece(i, on)
    end
end

return {
    id = "sisvel", name = "SISVEL", prefix = "sv_",
    line = "Ghost: through walls, unseen, a scream, takes people over",
    colours = { "2A2350", "FF7A66", "B9C6FF" }, tint = 2,
    size = 1.33, shell = Plates, swims = true,
    figure = {
        { 3, -0.12, 0.66, -0.245, 0.13, 0.074 }, { 3, 0.12, 0.66, 0.245, 0.13, 0.074 }, { 3, 0, 0.66, 0, 0.07, 0.08 },
        { 1, -0.12, 0.66, -0.235, 0.16, 0.066 }, { 1, 0.12, 0.66, 0.235, 0.16, 0.066 }, { 1, 0, 0.66, 0, 0.11, 0.072 },
        { 1, -0.07, 0.6, -0.12, 0.22, 0.07 }, { 1, 0.07, 0.6, 0.12, 0.22, 0.07 }, { 3, -0.05, 0.8, 0.05, 0.8, 0.172 },
        { 1, -0.05, 0.79, 0.05, 0.79, 0.162 }, { 2, -0.06, 0.87, 0.06, 0.87, 0.013 }, { 2, -0.075, 0.82, 0.075, 0.82, 0.013 },
        { 2, -0.06, 0.77, 0.06, 0.77, 0.013 }, { 3, -0.34, 0.58, -0.39, 0.44, 0.018 }, { 3, 0.34, 0.58, 0.39, 0.44, 0.018 },
        { 3, -0.39, 0.44, -0.37, 0.36, 0.01 }, { 3, 0.39, 0.44, 0.37, 0.36, 0.01 }, { 3, -0.39, 0.44, -0.41, 0.36, 0.01 },
        { 3, 0.39, 0.44, 0.41, 0.36, 0.01 },
    },

    want = function(at)
        Body.want(at)
        Haunt.early(at)
    end,
    ready = function()
        if Body.stage() == "failed" then return false, Body.problem end
        return Body.stage() == "ready" and not Haunt.waits()
    end,
    start = function(ped)
        Body.show(false)
        veil, beats, faint = nil, 0, 0
        Haunt.start(ped)
    end,
    update = function(ped, dt)
        if Body.stage() == "failed" then return nil, Body.problem end
        local at = Game.coords(ped)
        if at then Body.want(at) end
        local shape = Haunt.shape()
        if not Body.ready(dt) then
            faint = 0
            return shape == nil
        end
        if shape then
            draw(shape, dt)
            local camera = Haunt.camera()
            if camera then Film.follow(ped, camera, dt) end
        else
            Body.show(false)
        end
        return shape == nil
    end,
    powers = function(ped, dt, keys)
        -- Not while he comes out of the shell: that is enough for the game to do.
        local at = keys ~= Keys.NONE and Game.coords(ped)
        if at then Haunt.want(at) end
        return Haunt.tick(ped, dt, keys)
    end,
    aloft = Haunt.aloft,
    hud = function(tint) Haunt.hud(tint) end,
    stop = function(ped)
        Haunt.stop(ped)
        Body.remove()
        Body.retry()
    end,
    tick = function(dt)
        Body.tick(dt)
        Haunt.care(dt)
    end,
    unload = function()
        Body.unload()
        Haunt.unload()
    end,
    enter = function(ped, long) Haunt.enter(ped, long) end,
}
