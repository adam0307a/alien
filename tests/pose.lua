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
    local g = H.start({ skin = view and view.skin, models = true, bones = "fine", fps = 60, water = view and view.water, others = view and view.others and view.others(), moves = view and view.moves, boxes = view and view.boxes })
    vise.ui.viewport_size = function() return 1280, 800 end -- as large as the pictures
    play(g)
    local Gait, Parts = require("@/gait"), require("@/parts")
    local function bone(name, x, y, z) return { vise.native.call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", g.ped, H.BONE_TAGS[name], x or 0, y or 0, z or 0) } end
    local low = view and view.boxes and view.boxes[1][6] or 0 -- where the ground is drawn
    local parts, walls = {}, {}
    for h, o in pairs(g.objects) do
        if o.on and o.turn and g.others[o.on] then -- or is fastened to a vehicle
            local at, x, y, z = g.fastened(o)
            o.pos, o.rot = at, { Parts.angles(x, y, z) }
        elseif o.on then -- it hangs on a bone
            o.pos = bone("SKEL_Spine3")
            local up, ahead = Gait.sub(bone("SKEL_Spine3", 1), o.pos), Gait.sub(bone("SKEL_Spine3", 0, 1), o.pos)
            o.rot = { Parts.angles(up, ahead, Gait.cross(up, ahead)) }
        end
        if g.visible[h] ~= false and o.pos[3] > low - 5 and o.model ~= "weapon" then table.insert(parts, string.format('{"model":"%s","at":%s,"rot":%s}', o.model, numbers(o.pos), numbers(o.rot or { 0, 0, 0 }))) end
    end
    local p = view and view.at or g.pos -- `at`: the picture is taken from here, wherever the player is
    local size = view and view.half and math.ceil(view.half + 6) or 8
    for i = -size, size - 1 do
        for k = -size, size - 1 do
            local x, y = p[1] + i, p[2] + k
            table.insert(walls, "[" .. table.concat({ numbers({ x, y, low }), numbers({ x + 1, y, low }), numbers({ x + 1, y + 1, low }), numbers({ x, y + 1, low }) }, ",") .. "]")
        end
    end
    -- The sides of the houses.
    for i = 2, #(view and view.boxes or {}) do
        local a, b, c, d, e, f = unpack(view.boxes[i])
        for _, q in ipairs({ { { a, b, c }, { d, b, c }, { d, b, f }, { a, b, f } }, { { a, e, c }, { d, e, c }, { d, e, f }, { a, e, f } }, { { a, b, c }, { a, e, c }, { a, e, f }, { a, b, f } }, { { d, b, c }, { d, e, c }, { d, e, f }, { d, b, f } } }) do
            table.insert(walls, "[" .. numbers(q[1]) .. "," .. numbers(q[2]) .. "," .. numbers(q[3]) .. "," .. numbers(q[4]) .. "]")
        end
    end
    local bones = {}
    if g.visible[g.ped] ~= false then
        for name in pairs(H.BONE_TAGS) do
            if name:find("^SKEL") then table.insert(bones, string.format('"%s":%s', name, numbers(bone(name)))) end
        end
    end
    local hud = {}
    if view == nil or view.film then -- through the mod's own camera
        for _, c in ipairs(g.drawn) do if c[1] == "line" or c[1] == "rect" then table.insert(hud, vim.json.encode(c)) end end
        local pitch, yaw = g.cam_rot[1], g.cam_rot[2]
        local far = Gait.len(Gait.sub(g.cam, p))
        local way = { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) }
        view = { eye = Gait.sub(g.cam, p), look = Gait.sub(Gait.add(g.cam, way, far), p), fov = g.cam_fov, half = view and view.half or 5 }
    end
    local lamps, people, cars = {}, {}, {}
    for _, l in ipairs(g.lit_at and g.time - g.lit_at < 0.02 and g.lamps or {}) do
        table.insert(lamps, string.format('{"at":%s,"colour":%s,"range":%.2f,"power":%.2f}', numbers(l.at), numbers(l.colour), l.range, l.power))
    end
    for _, o in pairs(g.others) do
        local list = o.car and cars or people
        table.insert(list, string.format('{"number":%d,"at":%s,"rot":%s}', #list, numbers(o.pos), numbers(o.rot or { o.limp and 1.2 or 0, 0, o.heading or 0 })))
    end
    local function near(d) return numbers({ p[1] + d[1], p[2] + d[2], p[3] + d[3] }) end
    table.insert(scenes, string.format('{"name":"%s","eye":%s,"look":%s,"fov":%d,"half":%.1f,"bones":{%s},"hud":[%s],"parts":[%s],"walls":[%s],"people":[%s],"cars":[%s],"lamps":[%s]}', name, near(view.eye), near(view.look), view.fov or 40, view.half or 2.6,
        table.concat(bones, ","), table.concat(hud, ","), table.concat(parts, ","), table.concat(walls, ","), table.concat(people, ","), table.concat(cars, ","), view.night and table.concat(lamps, ",") or ""))
end

local function body(name, walks) return function(g)
    require("@/settings").values.morph = "Off"
    choose(g, name)
    g.run(3)
    if walks then g.hold("W") g.run(walks) end
end end

-- `k`: how much further off the picture is taken; `face`: metres the face is over the middle of the player.
for _, one in ipairs({ { "KORZAN", 1, 0.72 }, { "TOKMAR", 1.45, 0.92 }, { "JEODON", 1.1, 0.885 }, { "CAKIN", 1, 0.80 }, { "SISVEL", 1.16, 1.06 }, { "IZBAR", 1, 0.36 }, { "VELARA", 1, 0.78 }, { "DERINGA", 1.12, 1.02 }, { "TELVAR", 1.1, 0.86 } }) do
    local name, k, face = one[1], one[2], one[3]
    local id, mid = name:lower(), k * 1.12 - 1
    local function view(x, y, z) return { eye = { x * k, y * k, mid + z * k }, look = { 0, 0, mid }, half = 2.6 * k } end
    scene(id .. "_front", view(0.9, 3.9, 0.58), body(name))
    scene(id .. "_side", view(4.0, 0.2, 0.38), body(name))
    scene(id .. "_back", view(-1.5, -3.7, 0.78), body(name))
    scene(id .. "_face", { eye = { 0.45 * k, 1.5 * k, face + 0.23 }, look = { 0, 0, face }, fov = 36 }, body(name))
    scene(id .. "_walk", view(3.4, 1.9, 0.38), body(name, 1.2))
    scene(id .. "_walk2", view(3.4, 1.9, 0.38), body(name, 1.36))
    scene(id .. "_walk3", view(3.4, 1.9, 0.38), body(name, 1.5))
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

-- TOKMAR's powers. `play(g)`: after he is there.
local function strong(play) return function(g)
    body("TOKMAR")(g)
    play(g)
end end
local function key(k, t) return strong(function(g) g.press(k) g.run(t - 2 / 60) end) end
local function street() return { a = { pos = { 0.3, 2.2, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -2.6, 4.5, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 }, c = { pos = { 3.4, 3.2, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.1 } } end
local function parked() return { car = { pos = { 0.2, 3.0, 0.65 }, vel = { 0, 0, 0 }, car = true, heading = 1.4 }, b = { pos = { -3.4, 6.5, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 } } end
local NEAR, WIDE, OVER = { eye = { 5.6, 2.2, 1.0 }, look = { 0, 0.7, 0.3 }, fov = 44, half = 4.5 }, { eye = { 7.0, -5.5, 2.6 }, look = { 0, 1.0, 0.1 }, fov = 50, half = 9 }, { eye = { 3.0, -9.5, 5.0 }, look = { 0, 1.2, -0.4 }, fov = 50, half = 10 }
scene("tk_enter_up", NEAR, strong(function(g) require("@/anim").want("tk_enter") g.run(0.5) g.frozen = true require("@/anim").play(g.ped, "tk_enter", 0.1) g.run(0.20) end))
scene("tk_enter_down", NEAR, strong(function(g) require("@/anim").want("tk_enter") g.run(0.5) g.frozen = true require("@/aliens/tokmar_powers").enter(g.ped, true) require("@/anim").play(g.ped, "tk_enter", 0.1) g.run(0.45) end))
scene("tk_punch_wind", NEAR, key("LMB", 0.10))
scene("tk_punch", from(NEAR, { others = street, moves = true }), key("LMB", 0.19))
scene("tk_punch_front", from(NEAR, { eye = { 1.8, 6.0, 0.8 } }), key("LMB", 0.19))
scene("tk_fly", from(WIDE, { others = street, moves = true }), key("LMB", 0.65))
scene("tk_lift", from(WIDE, { others = parked, moves = true }), key("RMB", 0.38))
scene("tk_hold", from(WIDE, { others = parked, moves = true, eye = { 6.5, 5.5, 1.6 }, look = { 0, 0.3, 0.9 } }), key("RMB", 1.3))
scene("tk_hold_back", from(WIDE, { others = parked, moves = true, eye = { 0.6, -8, 4.2 }, look = { 0, 4, 2.2 } }), key("RMB", 1.3))
scene("tk_hurl", from(WIDE, { others = parked, moves = true, eye = { 8, -1.5, 1.8 }, look = { 0, 1.6, 1.0 } }), strong(function(g) g.press("RMB") g.run(1.2) g.press("RMB") g.run(0.28) end))
scene("tk_slam_up", NEAR, key("E", 0.36))
scene("tk_slam", from(WIDE, { others = street, moves = true }), key("E", 0.60))
scene("tk_quake", from(OVER, { others = street, moves = true }), key("E", 0.85))
scene("tk_quake_late", OVER, key("E", 3.0))
scene("tk_curl", NEAR, key("G", 0.29))
scene("tk_roll", from(WIDE, { others = street, moves = true, eye = { 7, 1.5, 1.4 }, look = { 0, 4.6, 0 } }), key("G", 0.68))
scene("tk_roll_back", from(WIDE, { eye = { 1.2, -6.0, 2.4 }, look = { 0, 3.0, 0 } }), strong(function(g) g.press("G") g.run(1.1) g.pos = { g.pos[1], g.pos[2], g.pos[3] } end))
scene("tk_leap_low", NEAR, key("SPACE", 0.11))
scene("tk_leap", from(WIDE, { look = { 0, 0, -1.5 }, half = 12 }), key("SPACE", 0.75))
scene("tk_land", from(WIDE, { others = street, moves = true }), key("SPACE", 1.95))
scene("tk_lie", from(NEAR, { look = { 0, 0, -0.2 } }), strong(function(g) g.limp = true g.run(0.4) end))

-- As the player sees him: through the mod's far camera.
scene("tk_game", nil, strong(function(g) g.run(1) end))
scene("tk_game_down", nil, strong(function(g) g.pitch = -0.45 g.run(1) end))
scene("tk_game_lift", { film = true, half = 9, others = parked, moves = true }, key("RMB", 1.6))
scene("tk_game_roll", { film = true, half = 9, others = street, moves = true }, key("G", 1.0))

-- JEODON's powers. `t` seconds after the key went down; `held`: it stays down; `first`: something before that.
local function stone(k, t, held, first) return function(g)
    body("JEODON")(g)
    if first then first(g) end
    if k then g.hold(k) end
    g.run(held and t or 2 / 60)
    if k and not held then g.release(k) g.run(t - 2 / 60) end
end end
local function axe(g) g.press("CTRL") g.run(1) end
local function down(g) g.pitch = -0.067 end
local function far_street() return { a = { pos = { 0.4, 11, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -1.2, 12, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.4 }, c = { pos = { 1.6, 13, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.8 } } end
local function shooters() return { a = { pos = { 0.4, 11, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi, shoots = true }, b = { pos = { -3.5, 9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = -2.78, shoots = true } } end
local function near_street() return { a = { pos = { 0.3, 2.2, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -1.3, 2.4, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 } } end
local function driven() return { car = { pos = { 0.6, 11.5, 0.65 }, vel = { 0, -16, 0 }, car = true, heading = math.pi } } end
local CLOSE = { eye = { 4.6, 2.2, 0.8 }, look = { 0, 0.7, 0.25 }, fov = 44, half = 4.5 }
local OVER_HIM = { eye = { 1.6, -4.6, 1.7 }, look = { 0.2, 5, 0.0 }, fov = 50, half = 13 }
for _, night in ipairs({ false, true }) do
    local n = night and "_night" or ""
    scene("jd_rain_up" .. n, from(CLOSE, { night = night }), stone("LMB", 0.11))
    scene("jd_rain_go" .. n, from(CLOSE, { eye = { 6.5, 1.0, 1.4 }, look = { 0, 2.2, 0.8 }, half = 8, night = night }), stone("LMB", 0.30))
    scene("jd_rain_fall" .. n, from(OVER_HIM, { others = far_street, moves = true, night = night }), stone("LMB", 0.52, false, down))
    scene("jd_rain_down" .. n, from(CLOSE, { others = far_street, moves = true, eye = { 5.5, 8.5, 1.3 }, look = { 0, 11.6, -0.2 }, half = 9, night = night }), stone("LMB", 0.80, false, down))
    scene("jd_shield" .. n, from(CLOSE, { eye = { 3.4, 3.6, 0.7 }, look = { 0, 0.5, 0.3 }, night = night }), stone("RMB", 1.0, true))
    scene("jd_shield_side" .. n, from(CLOSE, { eye = { 4.6, 0.6, 0.6 }, night = night }), stone("RMB", 1.0, true))
    scene("jd_shield_back" .. n, from(OVER_HIM, { others = shooters, moves = true, night = night }), stone("RMB", 1.05, true))
    scene("jd_wall" .. n, from(OVER_HIM, { eye = { 5.8, -2.6, 2.0 }, look = { 0, 2.6, 0.1 }, half = 8, night = night }), stone("E", 0.9))
    scene("jd_ring" .. n, from(OVER_HIM, { others = street, moves = true, eye = { 6.5, -8.0, 4.4 }, look = { 0, 0.4, -0.2 }, half = 9, night = night }), stone("G", 0.80))
end
scene("jd_enter_shut", CLOSE, stone(nil, 0, false, function(g) require("@/anim").want("jd_enter") g.run(0.5) g.frozen = true require("@/aliens/jeodon_powers").enter(g.ped, true) require("@/anim").play(g.ped, "jd_enter", 0.1) g.run(0.35) end))
scene("jd_enter_wide", from(CLOSE, { eye = { 2.6, 4.4, 0.6 } }), stone(nil, 0, false, function(g) require("@/anim").want("jd_enter") g.run(0.5) g.frozen = true require("@/aliens/jeodon_powers").enter(g.ped, true) require("@/anim").play(g.ped, "jd_enter", 0.1) g.run(0.66) end))
scene("jd_cut_wind", CLOSE, stone("LMB", 0.09, false, function(g) g.others.x = { pos = { 0.3, 2.2, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 } end))
scene("jd_cut", from(CLOSE, { others = near_street, moves = true, eye = { 3.2, 4.6, 1.0 } }), stone("LMB", 0.17))
scene("jd_cut_after", from(CLOSE, { others = near_street, moves = true }), stone("LMB", 0.40))
scene("jd_cut_back", from(CLOSE, { others = near_street, moves = true, eye = { 3.2, 4.6, 1.0 } }), stone("LMB", 0.17, false, function(g) g.press("LMB") g.run(0.65) for _, o in pairs(g.others) do o.pos = { o.pos[1], 2.3, 1 } end end))
scene("jd_axe", from(CLOSE, { eye = { 4.4, 0.6, 0.4 }, look = { 0, 0, 0.1 } }), stone(nil, 0, false, axe))
scene("jd_axe_front", from(CLOSE, { eye = { 1.6, 4.2, 0.5 }, look = { 0, 0, 0.1 } }), stone(nil, 0, false, axe))
scene("jd_change", from(CLOSE, { eye = { 3.4, 2.6, 0.6 }, look = { 0.3, 0.3, 0.2 } }), stone("CTRL", 0.20))
scene("jd_chop_up", CLOSE, stone("LMB", 0.23, false, axe))
scene("jd_chop", from(CLOSE, { others = near_street, moves = true, eye = { 5.6, 0.6, 1.2 }, look = { 0, 1.2, 0 } }), stone("LMB", 0.40, false, axe))
scene("jd_wall_pull", CLOSE, stone("E", 0.14))
scene("jd_wall_rise", from(CLOSE, { eye = { 5.8, -2.6, 2.0 }, look = { 0, 2.0, 0.1 }, half = 8 }), stone("E", 0.34))
scene("jd_wall_front", from(CLOSE, { eye = { 2.0, 9.5, 1.2 }, look = { 0, 2.7, 0.2 }, half = 8 }), stone("E", 1.2))
scene("jd_wall_car", from(CLOSE, { others = driven, moves = true, eye = { 8.5, 3.0, 2.4 }, look = { 0, 3.6, 0 }, half = 10 }), stone("E", 0.72))
scene("jd_ring_up", CLOSE, stone("G", 0.33))
scene("jd_ring_down", from(CLOSE, { eye = { 5.2, 2.2, 1.0 }, look = { 0, 0.4, 0 }, half = 8 }), stone("G", 0.52))
-- As the game shows him: from behind, over the shoulder.
local GAME = { eye = { 0.7, -4.6, 1.3 }, look = { 0.3, 6, 0.2 }, fov = 50, half = 10 }
scene("jd_game", GAME, stone(nil, 0, false, function(g) g.run(1) end))
scene("jd_game_shield", from(GAME, { others = shooters, moves = true }), stone("RMB", 1.0, true))
scene("jd_game_wall", GAME, stone("E", 1.2))

-- CAKIN's powers. `play(g)`: after he is there. The picture is taken from the player's place, wherever he is by then.
local function fast(play) return function(g)
    body("CAKIN")(g)
    play(g)
end end
local function tap(k, t) return fast(function(g) g.press(k) g.run(t - 2 / 60) end) end
local function runs(t, more, after) return fast(function(g)
    g.hold("SHIFT") g.hold("W")
    g.run(t)
    if more then g.press(more) g.run((after or 0.1) - 2 / 60) end
end) end
local function whirled() return { a = { pos = { 1.6, 9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -4.2, 11, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 }, car = { pos = { 4.0, 13.0, 0.65 }, vel = { 0, 0, 0 }, car = true, heading = 1.4 } } end
local PASSING, WHOLE = { eye = { 5.4, 1.6, 0.4 }, look = { 0, -0.6, -0.05 }, fov = 44, half = 6 }, { eye = { 9.5, -2.0, 2.4 }, look = { 0, -3.0, 0 }, fov = 48, half = 12 }
for _, night in ipairs({ false, true }) do
    local n = night and "_night" or ""
    scene("ck_run" .. n, from(PASSING, { night = night }), runs(2.0))
    scene("ck_lines" .. n, from(WHOLE, { night = night }), runs(2.0))
    scene("ck_dash" .. n, from(WHOLE, { night = night }), tap("E", 0.13))
    scene("ck_whirl" .. n, from(WHOLE, { others = whirled, moves = true, eye = { 13, -5.0, 4.6 }, look = { 0, 7.0, 1.6 }, half = 16, night = night }), tap("G", 2.4))
end
for k = 0, 5 do scene("ck_stride" .. k, PASSING, runs(2.0 + k * 0.05)) end
scene("ck_run_front", from(PASSING, { eye = { 1.4, 5.0, 0.6 } }), runs(2.1))
scene("ck_run_back", from(PASSING, { eye = { -1.6, -4.4, 1.0 } }), runs(2.1))
scene("ck_jog", from(PASSING, { eye = { 4.4, 1.2, 0.4 }, look = { 0, 0, 0 }, half = 4 }), runs(0.35))
scene("ck_water", from(WHOLE, { eye = { 6.5, 2.0, 1.2 }, look = { 0, -1.4, 0 }, water = { 10, 0.6 } }), runs(2.0))
scene("ck_brake", PASSING, fast(function(g) g.hold("SHIFT") g.hold("W") g.run(2) g.release("SHIFT") g.release("W") g.run(0.25) end))
scene("ck_strike", from(PASSING, { eye = { 3.6, 3.4, 0.7 }, look = { 0, 0.2, 0.1 } }), runs(1.8, "LMB", 0.16))
scene("ck_strike_stand", from(WHOLE, { others = near_street, moves = true, eye = { 5.6, 3.6, 1.2 }, look = { 0, 1.0, 0 }, half = 6 }), tap("LMB", 0.14))
scene("ck_strike_arm", from(PASSING, { eye = { 2.4, 3.6, 0.7 }, look = { 0, 0, 0.1 }, half = 4 }), tap("LMB", 0.16))
scene("ck_slow_hand", from(PASSING, { eye = { 2.6, 3.4, 0.6 }, look = { 0, 0, 0.1 }, half = 4 }), tap("RMB", 0.30))
scene("ck_circle", from(WHOLE, { others = whirled, moves = true, eye = { 9, 7, 3.4 }, look = { 0, 0, 0 }, half = 14 }), tap("G", 0.75))
scene("ck_circle_far", from(WHOLE, { others = whirled, moves = true, eye = { 13, -9.0, 4.6 }, look = { 0, 0, 1.0 }, half = 16 }), tap("G", 1.5))
scene("ck_enter", from(PASSING, { eye = { 2.6, 4.4, 0.9 }, look = { 0, -0.2, 0 }, half = 5 }), fast(function(g) require("@/anim").want("ck_enter") g.run(0.5) g.frozen = true require("@/aliens/cakin_powers").enter(g.ped, true) require("@/anim").play(g.ped, "ck_enter", 0.1) g.run(0.30) end))
scene("ck_enter_up", from(PASSING, { eye = { 2.6, 4.4, 0.9 }, look = { 0, -0.2, 0 }, half = 5 }), fast(function(g) require("@/anim").want("ck_enter") g.run(0.5) g.frozen = true require("@/aliens/cakin_powers").enter(g.ped, true) require("@/anim").play(g.ped, "ck_enter", 0.1) g.run(0.58) end))
-- As the player sees him.
scene("ck_game_run", { film = true, half = 16 }, runs(2.0))
scene("ck_game_dash", { film = true, half = 16 }, tap("E", 0.16))
scene("ck_game_whirl", { film = true, half = 20, others = whirled, moves = true }, tap("G", 1.8))
scene("ck_game_slow", nil, fast(function(g) g.hold("RMB") g.hold("W") g.run(0.8) end))

-- SISVEL's powers.
local function ghost(play) return function(g)
    body("SISVEL")(g)
    play(g)
end end
local function haunts(k, t) return ghost(function(g) g.press(k) g.run(t - 2 / 60) end) end
local function crowded() return { a = { pos = { 0.6, 4.2, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -4.2, 5, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 }, c = { pos = { 5.0, 1.5, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 1.6 } } end
local function one_man() return { a = { pos = { 0.5, 5.0, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 } } end
local FLOATS, FARTHER = { eye = { 4.6, 2.2, 0.7 }, look = { 0, 0, 0.25 }, fov = 42, half = 5 }, { eye = { 8.5, 5.5, 3.4 }, look = { 0, 0.4, 0.4 }, fov = 50, half = 12 }
local GARDEN = { { -500, -500, -10, 500, 900, 0 }, { -6, 4, 0, 6, 4.3, 3.2 } }
for _, night in ipairs({ false, true }) do
    local n = night and "_night" or ""
    scene("sv_scream" .. n, from(FLOATS, { eye = { 1.4, 4.6, 0.9 }, look = { 0, 0, 0.4 }, night = night }), haunts("LMB", 0.32))
    scene("sv_waves" .. n, from(FARTHER, { others = crowded, moves = true, night = night }), haunts("LMB", 0.50))
    scene("sv_unseen" .. n, from(FLOATS, { eye = { 1.2, 4.2, 0.7 }, night = night }), haunts("E", 1.0))
    scene("sv_in_them" .. n, from(FLOATS, { others = one_man, eye = { 1.0, 3.0, 0.9 }, look = { 0, 0, 0.3 }, night = night }), haunts("G", 1.2))
    scene("sv_face_of_them" .. n, from(FLOATS, { others = one_man, eye = { 0.1, 1.5, 0.85 }, look = { 0, 0, 0.55 }, fov = 34, night = night }), haunts("G", 1.2))
end
scene("sv_fades", from(FLOATS, { eye = { 1.2, 4.2, 0.7 } }), haunts("E", 0.25))
scene("sv_fast", FLOATS, ghost(function(g) g.hold("SHIFT") g.hold("W") g.run(1.5) end))
scene("sv_rises", FLOATS, ghost(function(g) g.hold("SPACE") g.run(0.7) end))
scene("sv_sinks", FLOATS, ghost(function(g) g.hold("SPACE") g.run(1.5) g.release("SPACE") g.run(0.6) g.hold("CTRL") g.run(0.6) end))
scene("sv_turns", FLOATS, ghost(function(g) g.hold("W") g.run(1) g.release("W") g.hold("D") g.run(0.35) end))
scene("sv_grabs", from(FARTHER, { others = one_man, eye = { 6.0, 1.5, 1.0 }, look = { 0, 1.0, 0.2 } }), haunts("G", 0.22))
scene("sv_into_wall", from(FARTHER, { boxes = GARDEN, eye = { 6.5, -3.0, 1.6 }, look = { 0, 0.6, 0.3 } }), ghost(function(g) g.hold("SHIFT") g.hold("W") for _ = 1, 90 do g.run(1 / 60) if g.pos[2] > 3.6 then break end end end))
scene("sv_out_of_wall", from(FARTHER, { boxes = GARDEN, eye = { 6.0, 5.0, 1.6 }, look = { 0, 0, 0.3 } }), ghost(function(g) g.hold("SHIFT") g.hold("W") for _ = 1, 90 do g.run(1 / 60) if g.pos[2] > 5.0 then break end end end))
for _, t in ipairs({ 0.15, 0.35, 0.55, 0.75, 1.0 }) do
    scene(string.format("sv_enter_%.2f", t), from(FLOATS, { eye = { 1.2, 4.4, 0.8 } }), ghost(function(g) require("@/aliens/sisvel_powers").start(g.ped) require("@/aliens/sisvel_powers").enter(g.ped, true) g.run(t) end))
end
-- As the player sees him, and through him.
scene("sv_game", nil, ghost(function(g) g.run(1) end))
scene("sv_game_fast", { film = true, half = 12 }, ghost(function(g) g.hold("SHIFT") g.hold("W") g.run(1.5) end))
scene("sv_game_unseen", { film = true, half = 12, others = one_man }, haunts("E", 1.5))
scene("sv_game_ride", { film = true, half = 12, others = crowded }, haunts("G", 1.5))
scene("sv_game_scream", { film = true, half = 12, others = crowded, moves = true }, haunts("LMB", 0.40))
scene("sv_game_wall", { film = true, half = 12, boxes = GARDEN }, ghost(function(g) g.hold("SHIFT") g.hold("W") for _ = 1, 90 do g.run(1 / 60) if g.pos[2] > 5.0 then break end end end))

-- IZBAR's powers.
local function beast(play) return function(g)
    body("IZBAR")(g)
    play(g)
end end
local function paws(k, t) return beast(function(g) g.press(k) g.run(t - 2 / 60) end) end
local function gallops(t, more, after) return beast(function(g)
    g.hold("SHIFT") g.hold("W")
    g.run(t)
    if more then g.press(more) g.run((after or 0.1) - 2 / 60) end
end) end
local function victim() return { a = { pos = { 0.3, 2.3, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 } } end
local function prey() return { a = { pos = { 0.4, 9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -4.2, 11, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 } } end
local function square() return { a = { pos = { 1.6, 5, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -4.2, 9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 }, car = { pos = { 5.0, 9.0, 0.65 }, vel = { 0, 0, 0 }, car = true, heading = 1.4 } } end
local TOWER = { { -500, -500, -10, 500, 900, 0 }, { -6, 9, 0, 6, 18, 14 } }
local function climbs(play) return beast(function(g)
    g.hold("W")
    g.press("SPACE")
    for _ = 1, 90 do g.run(1 / 60) if g.heard("izbar/grip") > 0 then break end end
    play(g)
end) end
local BESIDE, ABOUT = { eye = { 4.4, 1.4, 0.4 }, look = { 0, 0.1, -0.1 }, fov = 44, half = 5 }, { eye = { 9.0, -4.0, 3.2 }, look = { 0, 3.0, 0 }, fov = 50, half = 14 }
for _, night in ipairs({ false, true }) do
    local n = night and "_night" or ""
    scene("iz_roar" .. n, from(BESIDE, { eye = { 2.6, 4.2, 0.6 }, look = { 0, 0.4, 0.1 }, night = night }), paws("G", 0.42))
    scene("iz_rings" .. n, from(ABOUT, { others = square, moves = true, night = night }), paws("G", 0.62))
    scene("iz_claw" .. n, from(BESIDE, { others = victim, moves = true, eye = { 4.2, 3.4, 0.9 }, look = { 0, 1.0, 0 }, night = night }), paws("LMB", 0.18))
    scene("iz_stand" .. n, from(BESIDE, { eye = { 2.2, 3.4, 0.5 }, look = { 0, 0.1, 0 }, night = night }), beast(function(g) g.run(0.5) end))
end
scene("iz_face", from(BESIDE, { eye = { 0.75, 2.6, 0.55 }, look = { 0, 0.85, 0.28 }, fov = 34 }), beast(function(g) g.run(0.5) end)) -- his head is far in front of the player
for k = 0, 5 do scene("iz_run" .. k, BESIDE, gallops(1.6 + k * 0.05)) end
scene("iz_run_front", from(BESIDE, { eye = { 1.4, 4.6, 0.5 } }), gallops(1.7))
scene("iz_claw_wind", from(BESIDE, { eye = { 2.6, 3.6, 0.6 } }), paws("LMB", 0.09))
scene("iz_claw_front", from(BESIDE, { eye = { 1.6, 4.6, 0.6 } }), paws("LMB", 0.20))
scene("iz_leap_up", BESIDE, paws("SPACE", 0.20))
scene("iz_leap_down", BESIDE, paws("SPACE", 0.85))
scene("iz_land", BESIDE, paws("SPACE", 1.12))
scene("iz_pounce", from(BESIDE, { others = prey, moves = true, eye = { 6.0, 2.0, 0.6 }, look = { 0, 1.4, 0 }, half = 8 }), paws("RMB", 0.48))
scene("iz_maul", from(BESIDE, { others = prey, moves = true, eye = { 3.4, 3.0, 0.8 }, look = { 0, 0.5, -0.3 } }), paws("RMB", 0.95))
scene("iz_wall", from(ABOUT, { boxes = TOWER, eye = { 5.0, -4.0, 1.4 }, look = { 0, 0.4, 0.2 } }), climbs(function(g) g.run(0.6) end))
scene("iz_wall_side", from(ABOUT, { boxes = TOWER, eye = { 4.6, -0.6, 0.2 }, look = { 0, 0.4, 0.2 } }), climbs(function(g) g.release("W") g.run(0.8) end))
scene("iz_wall_along", from(ABOUT, { boxes = TOWER, eye = { 1.0, -5.0, 1.2 }, look = { 0, 0.4, 0 } }), climbs(function(g) g.release("W") g.hold("D") g.run(0.5) end))
for _, t in ipairs({ 0.15, 0.40, 0.70, 1.05, 1.40, 1.75 }) do
    scene(string.format("iz_enter_%.2f", t), from(BESIDE, { eye = { 2.6, 3.8, 0.7 } }), beast(function(g) local p = require("@/aliens/izbar_powers") p.start(g.ped) require("@/settings").values.morph = "Long" p.start(g.ped) p.enter(g.ped, true) g.run(t) end))
end
-- As the player sees him; the trails are lines on the screen.
local function strollers()
    local out = {}
    for i, q in ipairs({ { -7, 12, 1.3, 0.2 }, { 6, 16, -1.2, -0.5 }, { -2, 30, 0.6, -1.2 }, { 12, 40, -1.4, 0.1 }, { 3, 9, 0.2, 1.3 } }) do out["p" .. i] = { pos = { q[1], q[2], 1 }, vel = { q[3], q[4], 0 }, hp = 200, heading = math.atan2(-q[3], q[4]), attacks = i == 2 } end
    return out
end
scene("iz_game", { film = true, half = 12 }, beast(function(g) g.run(1) end))
scene("iz_game_run", { film = true, half = 16 }, gallops(1.6))
scene("iz_game_wall", { film = true, half = 16, boxes = TOWER }, climbs(function(g) g.run(0.6) end))
scene("iz_game_roar", { film = true, half = 16, others = square, moves = true }, paws("G", 0.6))
scene("iz_game_scent", { film = true, half = 40, others = strollers }, beast(function(g)
    g.press("E")
    g.run(9, function() for _, o in pairs(g.others) do o.pos = { o.pos[1] + o.vel[1] / 60, o.pos[2] + o.vel[2] / 60, 1 } end end)
end))

-- VELARA, `t` seconds after the key went down; `first`: something before that.
local function moth(play) return function(g)
    body("VELARA")(g)
    play(g)
end end
local function silk(k, t, first) return moth(function(g)
    if first then first(g) end
    g.press(k)
    g.run(t - 2 / 60)
end) end
local function up(g) g.press("SPACE") g.run(0.8) end
local ALOFT = { eye = { 5.2, 4.6, 1.2 }, look = { 0, 0, 0 }, fov = 46, half = 4 }
local function town() return { a = { pos = { 1.0, 7, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.6 }, b = { pos = { -1.4, 9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.6 }, car = { pos = { 3.4, 11, 0.65 }, vel = { 0, 0, 0 }, car = true, heading = 1.2 } } end
scene("vl_spread", from(ALOFT, { eye = { 1.5, 6.2, 0.9 }, look = { 0, 0, 0.2 } }), moth(function(g) local p = require("@/aliens/velara_powers") p.start() p.enter(g.ped, true) g.run(0.9) end))
scene("vl_opens", from(ALOFT, { eye = { 1.5, 6.2, 0.9 }, look = { 0, 0, 0.2 } }), moth(function(g) local p = require("@/aliens/velara_powers") p.start() p.enter(g.ped, true) g.run(0.36) end))
scene("vl_hover", ALOFT, moth(up))
scene("vl_hover_back", from(ALOFT, { eye = { -2.5, -6.0, 1.6 } }), moth(up))
for k, t in ipairs({ 0.9, 1.05, 1.2, 1.35, 1.5 }) do
    scene("vl_fly" .. k, from(ALOFT, { eye = { 6.0, 2.6, 0.9 } }), moth(function(g) up(g) g.hold("W") g.run(t) end))
end
scene("vl_fly_top", from(ALOFT, { eye = { 0.1, -2.2, 7.2 } }), moth(function(g) up(g) g.hold("W") g.run(1.6) end))
scene("vl_glide", from(ALOFT, { eye = { 3.6, 5.8, 1.6 } }), moth(function(g) up(g) g.hold("SPACE") g.run(3) g.release("SPACE") g.hold("W") g.hold("CTRL") g.run(1.6) end))
scene("vl_glide_under", from(ALOFT, { eye = { 1.6, 5.4, -3.4 } }), moth(function(g) up(g) g.hold("SPACE") g.run(3) g.release("SPACE") g.hold("W") g.hold("CTRL") g.run(1.6) end))
scene("vl_dive", from(ALOFT, { eye = { 6.0, 1.6, 0.9 } }), moth(function(g) up(g) g.hold("SPACE") g.run(4) g.release("SPACE") g.hold("W") g.hold("SHIFT") g.run(0.9) end))
scene("vl_bank", from(ALOFT, { eye = { 1.5, 6.4, 0.6 } }), moth(function(g) up(g) g.hold("W") g.run(1) g.yaw = 1.2 g.run(0.35) end))
scene("vl_run", from(ALOFT, { eye = { 4.6, 1.4, 0.5 }, look = { 0, 0, 0 } }), moth(function(g) g.hold("SHIFT") g.hold("W") g.run(1.3) end))
scene("vl_throw", from(ALOFT, { eye = { 4.4, 3.4, 0.6 }, look = { 0, 0.4, 0 } }), silk("LMB", 0.15))
scene("vl_throw_air", from(ALOFT, { eye = { 4.4, 3.4, 0.6 }, look = { 0, 0.4, 0 } }), silk("LMB", 0.15, up))
scene("vl_ball", from(ALOFT, { eye = { 3.0, 1.0, 0.8 }, look = { 0, 3.4, 0 }, others = town, moves = true }), silk("LMB", 0.23))
scene("vl_wrapped", from(ALOFT, { eye = { 2.6, 2.6, 1.0 }, look = { 0.6, 8, -0.1 }, others = town, moves = true, half = 10 }), moth(function(g) for _, q in ipairs({ { 1.0, 7 }, { -1.4, 9 }, { 3.4, 11 } }) do g.yaw = math.atan2(-q[1], q[2]) g.pitch = q[1] == 3.4 and -0.12 or -0.06 for _ = 1, 3 do g.press("LMB") g.run(0.75) end end end))
scene("vl_web", from(ALOFT, { eye = { 3.4, -4.6, 2.6 }, look = { 0, 4.5, -0.8 }, others = town, moves = true, half = 11 }), silk("RMB", 0.6, function(g) g.pitch = -0.33 end))
scene("vl_gust_wind", from(ALOFT, { eye = { 2.4, 6.0, 0.9 } }), silk("E", 0.11))
scene("vl_gust", from(ALOFT, { eye = { 6.8, -3.4, 2.0 }, look = { 0, 3.6, 0.2 }, others = town, moves = true, half = 10 }), silk("E", 0.30))
scene("vl_dust", from(ALOFT, { eye = { 6.0, -9.0, 3.6 }, look = { 0, 3.2, 0 }, others = town, moves = true, half = 13 }), silk("G", 1.6))
scene("vl_dust_night", from(ALOFT, { eye = { 6.0, -9.0, 3.6 }, look = { 0, 3.2, 0 }, others = town, moves = true, half = 13, night = true }), silk("G", 1.6))
scene("vl_night", from(ALOFT, { eye = { 0.6, 1.9, 0.9 }, look = { 0, 0, 0.7 }, night = true }), moth(function(g) g.run(0.5) end))
scene("vl_game", { film = true, half = 12 }, moth(function(g) up(g) g.hold("W") g.run(2) end))
scene("vl_game_dive", { film = true, half = 30 }, moth(function(g) up(g) g.hold("SPACE") g.run(4) g.release("SPACE") g.pitch = -0.6 g.hold("W") g.hold("SHIFT") g.run(1.2) end))
scene("vl_game_dust", { film = true, half = 16, others = town, moves = true }, silk("G", 1.6, up))

-- DERINGA, `t` seconds after the key went down; `first`: something before that.
local function fish(play) return function(g)
    body("DERINGA")(g)
    play(g)
end end
local function tide(k, t, first, held) return fish(function(g)
    if first then first(g) end
    if held then g.hold(k) g.run(t) else g.press(k) g.run(t - 2 / 60) end
end) end
local SEA, LAKE = { { -500, -500, -40, 500, 900, -14 } }, { -500, 2 } -- deep water everywhere, up to here
local WAVES = { eye = { 5.2, 3.6, 1.4 }, look = { 0, 0, 0.1 }, fov = 46, half = 5 }
local DIVES = { eye = { 5.0, 2.8, 0.8 }, look = { 0, -0.6, 0 }, fov = 46, half = 4, boxes = SEA, water = LAKE }
local function down(g) g.hold("CTRL") g.run(1.6) g.release("CTRL") g.run(0.8) end
scene("dr_stand", from(WAVES, { eye = { 2.0, 4.2, 0.7 } }), fish(function(g) g.run(0.4) end))
scene("dr_bite", from(WAVES, { eye = { 3.6, 2.0, 1.1 }, look = { 0, 0.5, 0.6 } }), tide("LMB", 0.14))
scene("dr_bite_front", from(WAVES, { eye = { 1.6, 3.4, 1.1 }, look = { 0, 0.2, 0.7 } }), tide("LMB", 0.13))
scene("dr_bite_car", from(WAVES, { others = function() return { car = { pos = { 1.0, 2.6, 0.65 }, vel = { 0, 0, 0 }, car = true, heading = 1.2 } } end, moves = true }), tide("LMB", 0.17))
scene("dr_jet", from(WAVES, { eye = { 7.0, -3.4, 1.8 }, look = { 0, 4, 0.2 }, others = town, moves = true, half = 10 }), tide("RMB", 0.8, nil, true))
scene("dr_jet_close", from(WAVES, { eye = { 3.0, 2.6, 1.0 }, look = { 0, 0.8, 0.6 } }), tide("RMB", 0.8, nil, true))
scene("dr_wave", from(WAVES, { eye = { 9.0, -4.0, 3.0 }, look = { 0, 6, 0 }, others = town, moves = true, half = 13 }), tide("E", 0.62))
scene("dr_wave_front", from(WAVES, { eye = { 3.0, 16.0, 2.0 }, look = { 0, 4, 0.2 }, half = 13 }), tide("E", 0.6))
scene("dr_burst", from(WAVES, { eye = { 7.0, 6.0, 3.2 }, look = { 0, 0, 0 }, others = town, moves = true, half = 9 }), tide("G", 0.28))
scene("dr_float", DIVES, fish(function(g) down(g) end))
scene("dr_float_front", from(DIVES, { eye = { 1.2, 5.6, 0.6 } }), fish(function(g) down(g) end))
for k = 1, 4 do scene("dr_swim" .. k, from(DIVES, { eye = { 5.6, 1.2, 0.8 }, look = { 0, -0.9, 0 } }), fish(function(g) down(g) g.hold("W") g.run(1.4 + 0.16 * k) end)) end
scene("dr_swim_top", from(DIVES, { eye = { 0.1, -1.6, 6.4 }, look = { 0, -0.9, 0 } }), fish(function(g) down(g) g.hold("W") g.hold("SHIFT") g.run(1.6) end))
scene("dr_swim_under", from(DIVES, { eye = { 1.6, 3.6, -4.2 }, look = { 0, -0.8, 0 } }), fish(function(g) down(g) g.hold("W") g.run(1.6) end))
scene("dr_swim_jet", from(DIVES, { eye = { 6.4, 1.6, 1.4 }, look = { 0, 1.2, 0 }, half = 8 }), fish(function(g) down(g) g.hold("RMB") g.run(0.7) end))
scene("dr_leap", from(DIVES, { eye = { 6.4, 2.2, 0.6 }, look = { 0, -0.6, 0 } }), fish(function(g) g.hold("W") g.hold("SHIFT") g.run(1.6) g.press("SPACE") g.run(0.8) end))
scene("dr_pool", from(DIVES, { eye = { 9, 12, 11 }, look = { 0, 27, 0 }, half = 30 }), fish(function(g) g.pitch = -0.04 g.press("G") g.run(3) end))
for _, t in ipairs({ 0.2, 0.5, 0.9, 1.3 }) do scene(string.format("dr_enter_%.1f", t), from(WAVES, { eye = { 1.6, 3.6, 1.0 }, look = { 0, 0, 0.4 } }), fish(function(g) local p = require("@/aliens/deringa_powers") p.start() p.enter(g.ped, true) g.run(t) end)) end
scene("dr_night", from(WAVES, { eye = { 0.8, 2.4, 1.1 }, look = { 0, 0, 0.8 }, night = true }), fish(function(g) g.run(0.5) end))
scene("dr_game_swim", { film = true, half = 20, boxes = SEA, water = LAKE }, fish(function(g) down(g) g.hold("W") g.hold("SHIFT") g.run(2) end))

-- MINZU, eighteen centimetres long: places from the player's middle, which is a metre over the ground.
local function tiny(play) return function(g)
    body("MINZU")(g)
    play(g)
end end
local function small(x, y, z, more) return from({ eye = { x, y, z - 1 }, look = { 0, 0.01, -0.945 }, fov = 34, half = 0.45 }, more) end
local function still(g) g.run(0.4) end
scene("minzu_front", small(0.10, 0.48, 0.12), tiny(still))
scene("minzu_side", small(0.50, 0.04, 0.10), tiny(still))
scene("minzu_back", small(-0.20, -0.42, 0.20), tiny(still))
scene("minzu_top", small(0.10, -0.10, 0.52), tiny(still))
scene("minzu_face", small(0.05, 0.30, 0.10, { look = { 0, 0.05, -0.93 }, fov = 30 }), tiny(still))
scene("minzu_under", small(0.30, 0.30, 0.03), tiny(still))
for k = 0, 3 do scene("minzu_walk" .. k, small(0.42, 0.24, 0.12), tiny(function(g) g.hold("W") g.run(0.8 + k * 0.05) end)) end
scene("minzu_run", small(0.42, 0.24, 0.12), tiny(function(g) g.hold("W") g.hold("SHIFT") g.run(1.0) end))
for _, t in ipairs({ 0.1, 0.4, 0.8, 1.1, 1.5 }) do scene(string.format("mz_enter_%.1f", t), small(0.10, 0.34, 0.11), tiny(function(g) local p = require("@/aliens/minzu_powers") p.start() p.enter(g.ped, true) g.run(t) end)) end
scene("mz_leap", small(0.50, 0.14, 0.02, { look = { 0, 0, -0.95 } }), tiny(function(g) g.hold("W") g.press("SPACE") g.run(0.25) end))
local SHED = { { -500, -500, -10, 500, 500, 0 }, { -3, 2, 0, 3, 5, 3 } }
scene("mz_wall", { eye = { 0.45, -0.75, 0.2 }, look = { 0, 0.55, 0 }, fov = 34, half = 1.2, boxes = SHED }, tiny(function(g) g.hold("W") g.run(2.4) end))
scene("mz_roof", { eye = { 0.35, -0.42, 0.72 }, look = { 0, 0.0, 0.94 }, fov = 34, half = 1.2, boxes = { { -500, -500, -10, 500, 500, 0 }, { -3, 1, 0, 3, 1.3, 3 }, { -3, -3, 2.0, 3, 1, 2.3 } } }, tiny(function(g) g.hold("W") g.run(2.8) end))
local function workshop() return { car = { pos = { 0.6, 8, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0.9 }, a = { pos = { -1.0, 4, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9, armed = true, attacks = true }, b = { pos = { -4, 13, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2 } } end
scene("mz_signal", { eye = { 1.6, -1.5, 0.3 }, look = { 0.2, 3.0, -0.3 }, fov = 46, half = 9, others = workshop }, tiny(function(g) g.yaw = -0.08 g.press("E") g.run(0.13) end))
scene("mz_work", small(0.10, 0.36, 0.12), tiny(function(g) g.others.car = workshop().car g.yaw = -0.08 g.run(0.4) g.press("E") g.run(0.5) end))
scene("mz_smash", { eye = { -4.4, 5.2, 0.8 }, look = { -0.6, 8.6, 0.3 }, fov = 44, half = 9, others = workshop, moves = true }, tiny(function(g) g.yaw = -0.08 g.press("RMB") g.run(0.52) end))
scene("mz_tickle_leap", { at = { -1, 4, 1 }, eye = { 3.0, -1.2, 0.5 }, look = { 0, -0.8, 0.2 }, fov = 40, half = 5, others = workshop }, tiny(function(g) g.yaw = 0.25 g.press("LMB") g.run(0.2) end))
for _, t in ipairs({ 0.9, 1.2 }) do scene(string.format("mz_tickle_%.1f", t), { at = { -1, 4, 1 }, eye = { 1.1, -1.7, 0.6 }, look = { 0, 0, 0.35 }, fov = 34, half = 3, others = workshop }, tiny(function(g) g.yaw = 0.25 g.press("LMB") g.run(t) end)) end
scene("mz_game", { film = true, half = 12, others = workshop }, tiny(function(g) g.run(1) end))
scene("mz_game_run", { film = true, half = 12, others = workshop }, tiny(function(g) g.hold("W") g.hold("SHIFT") g.run(0.5) end))
scene("mz_game_scan", { film = true, half = 16, others = workshop }, tiny(function(g) g.press("G") g.run(0.9) end))
scene("mz_game_wall", { film = true, half = 12, boxes = SHED }, tiny(function(g) g.pitch = 0.25 g.hold("W") g.run(2.4) end))
scene("mz_game_drive", { film = true, half = 16, others = workshop, moves = true }, tiny(function(g) g.yaw = -0.08 g.press("E") g.run(1.9) g.hold("W") g.run(1.0) end))
scene("mz_night", small(0.10, 0.34, 0.11, { night = true }), tiny(still))

-- TELVAR's powers. `play(g)`: after he is there.
local function copper(play) return function(g)
    body("TELVAR")(g)
    for _ = 1, 40 do if g.logged("TELVAR's copper ready") then break end g.run(0.1) end
    play(g)
end end
local function parked_ahead() return { car = { pos = { 0.4, 6.5, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0.5 } } end
local function garage() return { car = { pos = { 0.4, 6.5, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, two = { pos = { -6, 22, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 1.2 }, three = { pos = { 7, 20, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 2.6 }, a = { pos = { -1.4, 24, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.0 } } end
local function group() return { a = { pos = { 0.4, 3.9, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 2.9 }, b = { pos = { -1.6, 3.6, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = 3.9 } } end
local LASHING, GUARDING = { eye = { 5.2, 0.4, 1.5 }, look = { 0, 1.9, 0.3 }, fov = 46, half = 7 }, { eye = { 3.0, 3.6, 0.8 }, look = { 0, 0.5, 0.3 }, fov = 44, half = 5 }
for _, t in ipairs({ 0.10, 0.20, 0.30, 0.42 }) do scene(string.format("tv_whip_%.2f", t), from(LASHING, { others = group, moves = true }), copper(function(g) g.press("LMB") g.run(t - 2 / 60) end)) end
scene("tv_whip_left", from(LASHING, { eye = { -4.4, -1.6, 1.8 } }), copper(function(g) g.press("LMB") g.run(0.55) g.press("LMB") g.run(0.24) end))
scene("tv_whip_over", from(LASHING, { half = 8 }), copper(function(g) for _ = 1, 2 do g.press("LMB") g.run(0.55) end g.press("LMB") g.run(0.17) end))
scene("tv_whip_down", from(LASHING, { half = 8 }), copper(function(g) for _ = 1, 2 do g.press("LMB") g.run(0.55) end g.press("LMB") g.run(0.27) end))
scene("tv_draw", from(GUARDING, { eye = { 5.0, 3.6, 1.6 }, half = 8 }), copper(function(g) g.hold("RMB") g.run(0.22) end))
scene("tv_shield", GUARDING, copper(function(g) g.hold("RMB") g.run(1.0) end))
scene("tv_shield_side", from(GUARDING, { eye = { 4.4, 0.2, 0.5 } }), copper(function(g) g.hold("RMB") g.run(1.0) end))
scene("tv_shield_back", { eye = { 1.2, -4.6, 1.4 }, look = { 0.2, 5, 0.1 }, fov = 50, half = 13, others = shooters, moves = true }, copper(function(g) g.hold("RMB") g.run(1.05) end))
scene("tv_fling", { eye = { 6.0, 0.5, 1.4 }, look = { 0, 3.6, 0.3 }, fov = 48, half = 9, others = far_street, moves = true }, copper(function(g) g.hold("RMB") g.run(1.0) g.press("LMB") g.run(0.16) end))
for _, t in ipairs({ 0.25, 0.45, 0.65 }) do scene(string.format("tv_flow_%.2f", t), { eye = { 7.2, 0.8, 1.7 }, look = { 0.2, 3.6, 0 }, fov = 46, half = 9, others = parked_ahead, moves = true, skin = true }, copper(function(g) g.press("E") g.run(t - 2 / 60) end)) end
local AT_CAR = { at = { 0.4, 6.5, 0.7 }, fov = 44, half = 8, others = parked_ahead, moves = true, skin = true, look = { 0, 0, 0.1 } }
for name, eye in pairs({ front = { 3.2, 4.6, 1.5 }, side = { 6.2, -1.6, 1.2 }, back = { -2.4, -5.6, 2.0 }, top = { 1.5, -3.6, 6.0 } }) do
    scene("tv_car_" .. name, from(AT_CAR, { eye = eye }), copper(function(g) g.others.car.heading = 0 g.press("E") g.run(2.4) end))
    scene("tv_car_night_" .. name, from(AT_CAR, { eye = eye, night = true }), copper(function(g) g.others.car.heading = 0 g.press("E") g.run(2.4) end))
end
scene("tv_out", { at = { 0.4, 6.5, 0.7 }, eye = { -5.4, 2.6, 1.6 }, look = { -1.2, 0, 0.3 }, fov = 44, half = 8, others = parked_ahead, moves = true, skin = true }, copper(function(g) g.others.car.heading = 0 g.press("E") g.run(2.4) g.press("E") g.run(0.42) end))
scene("tv_beam", { eye = { 5.0, -7.0, 3.4 }, look = { 0, 7, 0 }, fov = 50, half = 26, others = garage, moves = true, skin = true }, copper(function(g) g.press("E") g.run(2.0) g.yaw = 0.05 g.hold("LMB") g.run(0.5) end))
scene("tv_beam_side", { at = { 0.4, 6.5, 0.7 }, eye = { 9.0, 6.0, 1.6 }, look = { 0, 6.0, 0 }, fov = 50, half = 16, others = garage, moves = true, skin = true }, copper(function(g) g.press("E") g.run(2.0) g.hold("LMB") g.run(0.5) end))
scene("tv_jump", { at = { 0.4, 6.5, 0.7 }, eye = { 9.5, -1.0, 1.6 }, look = { 0, 1.0, 1.6 }, fov = 50, half = 14, others = parked_ahead, moves = true, skin = true }, copper(function(g) g.others.car.heading = 0 g.press("E") g.run(2.0) g.press("SPACE") g.run(0.55) end))
scene("tv_call", { eye = { 3.4, 5.6, 1.2 }, look = { 0, 0, 0.3 }, fov = 44, half = 6 }, copper(function(g) g.others.car = garage().two g.press("G") g.run(0.5) end))
scene("tv_call_all", { eye = { 0.8, -6.5, 2.4 }, look = { 0, 8, 0 }, fov = 54, half = 26, others = garage, moves = true, skin = true, night = true }, copper(function(g) g.press("G") g.run(0.55) end))
scene("tv_lid", { eye = { 0.35, 1.5, 0.9 }, look = { 0, 0, 0.88 }, fov = 34 }, copper(function(g) g.others.car = garage().two g.press("G") g.run(0.4) end))
scene("tv_night", { eye = { 1.4, 3.6, 0.6 }, look = { 0, 0, 0.15 }, night = true, half = 5 }, copper(function(g) g.run(0.5) end))
scene("tv_game", { eye = { 0.7, -4.6, 1.3 }, look = { 0.3, 6, 0.2 }, fov = 50, half = 10 }, copper(function(g) g.run(1) end))
for _, t in ipairs({ 0.2, 0.45, 0.7 }) do scene(string.format("tv_weave_%.2f", t), { eye = { 1.8, 4.2, 0.6 }, look = { 0, 0, 0 }, half = 5 }, function(g)
    require("@/settings").values.morph = "Off"
    choose(g, "TELVAR")
    for _ = 1, 600 do if g.logged("telvar, build") or H.pieces(g, "tv_", true) > 20 then break end g.run(1 / 60) end
    g.run(t)
end) end

-- The human with the astrolabe, and the transformations at the times the task asks for.
scene("human", { eye = { 0.7, 2.6, 0.6 }, look = { 0, 0, 0.15 } }, function(g) g.run(2) end)
for _, one in ipairs({ { "KORZAN", "morph" }, { "TOKMAR", "tk_morph" }, { "JEODON", "jd_morph" }, { "CAKIN", "ck_morph" }, { "SISVEL", "sv_morph" }, { "IZBAR", "iz_morph" }, { "VELARA", "vl_morph" }, { "DERINGA", "dr_morph" }, { "MINZU", "mz_morph" }, { "TELVAR", "tv_morph" } }) do
    for _, t in ipairs({ 0.05, 0.3, 0.6, 0.7, 0.8, 0.9, 1.0, 1.1, 1.25, 1.4, 1.5, 1.6, 1.75, 2.0 }) do
        scene(string.format("%s_%.2f", one[2], t), nil, function(g)
            choose(g, one[1])
            for _ = 1, 600 do if require("@/change").running() then break end g.run(1 / 60) end
            g.run(t - 1 / 60)
        end)
    end
end

local file = assert(io.open(arg[1] .. "/scenes.json", "w"))
file:write("[" .. table.concat(scenes, ",\n") .. "]")
file:close()
