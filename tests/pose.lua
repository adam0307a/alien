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
    local g = H.start({ models = true, bones = "fine", fps = 60 })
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
    for i = -8, 7 do
        for k = -8, 7 do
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
    local function near(d) return numbers({ p[1] + d[1], p[2] + d[2], p[3] + d[3] }) end
    table.insert(scenes, string.format('{"name":"%s","eye":%s,"look":%s,"fov":%d,"half":%.1f,"bones":{%s},"hud":[%s],"parts":[%s],"walls":[%s]}', name, near(view.eye), near(view.look), view.fov or 40, view.half or 2.6,
        table.concat(bones, ","), table.concat(hud, ","), table.concat(parts, ","), table.concat(walls, ",")))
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
