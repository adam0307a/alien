-- Writes scenes for model/preview.py: the parts exactly where the mod puts them.
-- Run from the project folder: nvim -l tests/pose.lua FOLDER [SCENE ...]; without names: all scenes.

local H = dofile("tests/harness.lua")

local function numbers(p) return string.format("[%.5f,%.5f,%.5f]", p[1], p[2], p[3]) end
local wanted = nil
for i = 2, #arg do wanted = wanted or {} wanted[arg[i]] = true end
local scenes = {}

local function choose(g, name)
    if not require("@/wheel").open then g.press("T") end
    for _ = 1, 10 do
        if g.texts[name] then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- `view`: eye and look from the player, fov; nil: as the mod's own camera sees it, with what it draws on the
-- screen. `play(g)` brings the game to the moment of the picture.
local function scene(name, view, play)
    if wanted and not wanted[name] then return end
    local g = H.start({ models = true, bones = "fine", fps = 60, water = view and view.water, others = view and view.others and view.others() })
    vise.ui.viewport_size = function() return 1280, 800 end -- as large as the pictures
    play(g)
    local Gait, Parts = require("@/gait"), require("@/parts")
    local function bone(name, x, y, z) return { vise.native.call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", g.ped, H.BONE_TAGS[name], x or 0, y or 0, z or 0) } end
    local parts, walls = {}, {}
    for h, o in pairs(g.objects) do
        if o.on then -- it hangs on a bone
            o.pos = bone("SKEL_Spine3")
            local up, ahead = Gait.sub(bone("SKEL_Spine3", 1), o.pos), Gait.sub(bone("SKEL_Spine3", 0, 1), o.pos)
            o.rot = { Parts.angles(up, ahead, Gait.cross(up, ahead)) }
        end
        if g.visible[h] ~= false and o.pos[3] > -5 then table.insert(parts, string.format('{"model":"%s","at":%s,"rot":%s}', o.model, numbers(o.pos), numbers(o.rot or { 0, 0, 0 }))) end
    end
    local p = g.pos
    local size = view and view.half and math.ceil(view.half + 6) or 8
    for i = -size, size - 1 do
        for k = -size, size - 1 do
            local x, y = p[1] + i, p[2] + k
            table.insert(walls, "[" .. table.concat({ numbers({ x, y, 0 }), numbers({ x + 1, y, 0 }), numbers({ x + 1, y + 1, 0 }), numbers({ x, y + 1, 0 }) }, ",") .. "]")
        end
    end
    local bones = {}
    if g.visible[g.ped] ~= false then
        for name in pairs(H.BONE_TAGS) do
            if name:find("^SKEL") then table.insert(bones, string.format('"%s":%s', name, numbers(bone(name)))) end
        end
    end
    local hud = {}
    if view == nil then
        for _, c in ipairs(g.drawn) do if c[1] == "line" or c[1] == "rect" then table.insert(hud, vim.json.encode(c)) end end
        local pitch, yaw = g.cam_rot[1], g.cam_rot[2]
        local far = Gait.len(Gait.sub(g.cam, p))
        local way = { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) }
        view = { eye = Gait.sub(g.cam, p), look = Gait.sub(Gait.add(g.cam, way, far), p), fov = g.cam_fov, half = 5 }
    end
    local lamps, people = {}, {}
    for _, l in ipairs(g.lit_at and g.time - g.lit_at < 0.02 and g.lamps or {}) do
        table.insert(lamps, string.format('{"at":%s,"colour":%s,"range":%.2f,"power":%.2f}', numbers(l.at), numbers(l.colour), l.range, l.power))
    end
    for _, o in pairs(g.others) do table.insert(people, string.format('{"number":%d,"at":%s,"rot":[0,0,%.3f]}', #people, numbers(o.pos), o.heading or 0)) end
    local function near(d) return numbers({ p[1] + d[1], p[2] + d[2], p[3] + d[3] }) end
    table.insert(scenes, string.format('{"name":"%s","eye":%s,"look":%s,"fov":%d,"half":%.1f,"bones":{%s},"hud":[%s],"parts":[%s],"walls":[%s],"people":[%s],"lamps":[%s]}', name, near(view.eye), near(view.look), view.fov or 40, view.half or 2.6,
        table.concat(bones, ","), table.concat(hud, ","), table.concat(parts, ","), table.concat(walls, ","), table.concat(people, ","), view.night and table.concat(lamps, ",") or ""))
end

local function body(name, walks) return function(g)
    require("@/settings").values.morph = "Off"
    choose(g, name)
    g.run(3)
    if walks then g.hold("W") g.run(walks) end
end end

for _, name in ipairs({ "KORZAN" }) do
    local id = name:lower()
    scene(id .. "_front", { eye = { 0.9, 3.9, 0.7 }, look = { 0, 0, 0.12 } }, body(name))
    scene(id .. "_side", { eye = { 4.0, 0.2, 0.5 }, look = { 0, -0.1, 0.12 } }, body(name))
    scene(id .. "_back", { eye = { -1.5, -3.7, 0.9 }, look = { 0, 0, 0.12 } }, body(name))
    scene(id .. "_face", { eye = { 0.45, 1.5, 0.95 }, look = { 0, 0, 0.72 }, fov = 36 }, body(name))
    scene(id .. "_walk", { eye = { 3.4, 1.9, 0.5 }, look = { 0, 0, 0.12 } }, body(name, 1.2))
end

-- KORZAN's powers, `t` seconds after the key went down; `held`: it stays down.
local function power(key, t, held) return function(g)
    body("KORZAN")(g)
    if key ~= "none" then g.hold(key) end
    g.run(held and t or 1 / 60)
    g.release(key ~= "none" and key or "E")
    if not held then g.run(t - 1 / 60) end
end end
local function crowd() return { a = { pos = { 1.2, 6.5, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.6 }, b = { pos = { -1.6, 9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.6 } } end
local BEHIND, SIDE = { eye = { 1.6, -4.6, 1.5 }, look = { 0.2, 3, 0.1 }, fov = 50, half = 9 }, { eye = { 6.5, -1.5, 1.2 }, look = { 0, 1.6, 0.1 }, fov = 46, half = 6 }
local function from(view, more) return vim.tbl_extend("force", view, more or {}) end
for _, night in ipairs({ false, true }) do
    local n = night and "_night" or ""
    scene("throw_ready" .. n, from(SIDE, { eye = { 3.6, 1.2, 0.8 }, look = { 0, 0.3, 0.2 }, half = 3, night = night }), power("LMB", 0.12))
    scene("throw" .. n, from(SIDE, { eye = { 5.4, 0.2, 0.9 }, look = { 0, 1.4, 0.2 }, night = night }), power("LMB", 0.31))
    scene("ball" .. n, from(SIDE, { eye = { 2.6, 5.2, 1.2 }, look = { 0.1, 7.4, 0.7 }, half = 9, night = night }), power("LMB", 0.40))
    scene("blast" .. n, from(BEHIND, { others = crowd, night = night }), function(g)
        g.others.a.pos = { 0.1, 6.5, 1 }
        power("LMB", 0.55)(g)
    end)
    scene("jet" .. n, from(BEHIND, { others = crowd, night = night }), power("RMB", 1.2, true))
    scene("jet_side" .. n, from(SIDE, { eye = { 8.5, 2.0, 1.4 }, look = { 0, 4.0, 0.3 }, half = 9, night = night }), power("RMB", 1.2, true))
    scene("ring_pull" .. n, from(SIDE, { eye = { 2.4, 3.6, 0.8 }, look = { 0, 0, 0.1 }, half = 3, night = night }), power("E", 0.24))
    scene("ring_early" .. n, from(BEHIND, { eye = { 2.5, -8.5, 3.6 }, look = { 0, 0.5, -0.3 }, night = night }), power("E", 0.48))
    scene("ring" .. n, from(BEHIND, { eye = { 2.5, -10.5, 4.2 }, look = { 0, 0.5, -0.3 }, others = crowd, night = night }), power("E", 1.4))
    scene("slam_up" .. n, from(SIDE, { eye = { 3.4, 2.2, 0.6 }, look = { 0, 0, 0.3 }, half = 3, night = night }), power("G", 0.36))
    scene("slam_down" .. n, from(SIDE, { eye = { 4.2, 1.4, 0.6 }, look = { 0, 0.9, -0.3 }, half = 5, night = night }), power("G", 0.60))
    scene("rift" .. n, from(BEHIND, { eye = { 2.8, -4.8, 2.2 }, look = { 0, 5, -0.8 }, others = crowd, half = 13, night = night }), power("G", 1.25))
    scene("rift_cold" .. n, from(BEHIND, { eye = { 2.8, -4.8, 2.2 }, look = { 0, 5, -0.8 }, half = 13, night = night }), power("G", 7.4))
end
scene("wet", { eye = { 0.9, 3.9, 0.7 }, look = { 0, 0, 0.12 }, water = { -100, 0.6 } }, power("none", 0.5))

-- The human with the astrolabe, and the transformation at the times the task asks for.
scene("human", { eye = { 0.7, 2.6, 0.6 }, look = { 0, 0, 0.15 } }, function(g) g.run(2) end)
for _, t in ipairs({ 0.05, 0.3, 0.6, 0.8, 1.0, 1.1, 1.25, 1.4, 1.6, 2.0 }) do
    scene(string.format("morph_%.2f", t), nil, function(g)
        choose(g, "KORZAN")
        for _ = 1, 600 do if require("@/change").running() then break end g.run(1 / 60) end
        g.run(t - 1 / 60)
    end)
end

local file = assert(io.open(arg[1] .. "/scenes.json", "w"))
file:write("[" .. table.concat(scenes, ",\n") .. "]")
file:close()
