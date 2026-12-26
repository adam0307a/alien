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
    local g = H.start({ models = true, bones = "fine", fps = 60, water = view and view.water, others = view and view.others and view.others(), moves = view and view.moves, boxes = view and view.boxes })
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
for _, one in ipairs({ { "KORZAN", 1, 0.72 }, { "TOKMAR", 1.45, 0.92 }, { "JEODON", 1.1, 0.885 }, { "CAKIN", 1, 0.80 }, { "SISVEL", 1.16, 1.06 } }) do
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

-- The human with the astrolabe, and the transformations at the times the task asks for.
scene("human", { eye = { 0.7, 2.6, 0.6 }, look = { 0, 0, 0.15 } }, function(g) g.run(2) end)
for _, one in ipairs({ { "KORZAN", "morph" }, { "TOKMAR", "tk_morph" }, { "JEODON", "jd_morph" }, { "CAKIN", "ck_morph" }, { "SISVEL", "sv_morph" } }) do
    for _, t in ipairs({ 0.05, 0.3, 0.6, 0.8, 1.0, 1.1, 1.25, 1.4, 1.5, 1.6, 1.75, 2.0 }) do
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
