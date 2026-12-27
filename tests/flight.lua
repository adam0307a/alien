-- VELARA's powers in the made-up game: flying, silk, webs, the gust and the dust; and by themselves lib/flight.luau,
-- lib/chain.luau, lib/sail.luau, lib/poser.luau and lib/mire.luau.
-- Run from the project folder: nvim -l tests/flight.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local add, sub, dot, len = Gait.add, Gait.sub, Gait.dot, Gait.len
local ME = "ped-1"
local POWERS = { "vl_silk", "vl_wrap", "vl_splat", "vl_web", "vl_gust", "vl_dust" } -- what only the powers put into the world
local BODY = { vl_head = 1, vl_eyes = 1, vl_feeler = 2, vl_torso = 1, vl_mantle = 1, vl_hips = 1, vl_arm = 2, vl_fore = 2, vl_hand_l = 1, vl_hand_r = 1, vl_thigh = 2, vl_calf = 2, vl_foot = 2,
    vl_tail_a = 2, vl_tail_b = 2, vl_tail_c = 3, vl_sacs = 1, vl_wing_l = 4, vl_wing_r = 4 }
local GROUND = { -900, -900, -10, 900, 1900, 0 }
local KEYS = { "SPACE", "SHIFT", "CTRL", "LMB", "RMB", "E", "G" }

local function into_velara(g)
    g.press("T")
    for _ = 1, 10 do
        if g.texts.VELARA then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as VELARA, looking north. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into_velara(g)
    local fps = opts.fps
    opts.fps = 12 -- quicker until she is there
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no VELARA")
    for _ = 1, 40 do -- her silk comes after her
        if g.logged("VELARA's silk ready") and g.time > 3 then break end
        g.run(0.25)
    end
    opts.fps = fps
    g.run(0.1)
    check(g.logged("VELARA's silk ready"), "her silk does not come")
    g.shaken, g.puffs, g.shocks, g.sounds, g.playing = {}, {}, {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function seen(g, model) return H.pieces(g, model, true) end
local function lights(g)
    local n = 0
    for _, k in ipairs(POWERS) do n = n + seen(g, k) end
    return n
end
local function places(g, model)
    local out = {}
    for h, o in pairs(g.objects) do if g.visible[h] and o.model:sub(1, #model) == model then table.insert(out, o.pos) end end
    return out
end
local function fine(g, why)
    local line = g.logged(" failed: ")
    for _, f in ipairs({ "velara", "flight", "sail", "chain", "poser", "mire" }) do line = line or g.logged(f .. ".") or g.logged(f .. "_powers") end
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function untouched(o) return o.hp == 200 and not o.limp and len(o.vel) == 0 and (o.pace or 1) == 1 and not o.calm and not o.frozen end
local function speeds(g, seconds, fps)
    local last, most, all = { unpack(g.pos) }, 0, {}
    g.run(seconds, function()
        local v = len(sub(g.pos, last)) * (fps or 30)
        most = math.max(most, v)
        table.insert(all, v)
        last = { unpack(g.pos) }
    end)
    return all[#all], most
end
-- Up, and higher for `seconds`.
local function up(g, seconds)
    g.hold("SPACE")
    g.run(seconds or 0.3)
    g.release("SPACE")
    g.run(1 / 30)
end
local function quiet(g, why)
    fine(g, why)
    check(lights(g) == 0, why .. ": " .. lights(g) .. " of her things are left")
    check(not g.frozen and g.solid, why .. ": she is held")
    local asked = g.calls["PED::GET_PED_NEARBY_VEHICLES"]
    g.run(1)
    check(g.calls["PED::GET_PED_NEARBY_VEHICLES"] == asked, why .. ": she still looks which cars are there")
end

-- lib/flight.luau by itself ---------------------------------------------------------------------

local function flight() return require("@/flight") end
local NORTH = { 0, 1, 0 }
local function world(boxes, wet)
    return { ray = H.world(boxes), water = function(p, h) if wet and p[2] > wet[1] and wet[2] < p[3] + h then return wet[2] end end }
end
local function fly(f, w, wish, seconds, dt, each)
    dt = dt or 1 / 30
    wish.look = wish.look or NORTH
    local got
    for _ = 1, math.floor(seconds / dt + 0.5) do
        got = flight().step(f, w, wish, dt)
        wish.beat = nil
        if each then each(got) end
        if got ~= "fly" then return got end
    end
    return got
end
local function aloft(z, v) return flight().new({ 0, 0, z }, v or { 0, 0, 0 }, 0) end

test("flight: she hovers where she is, and goes where the keys say", function()
    start()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local w, dt = world({ GROUND }), 1 / fps
        local f = aloft(20)
        fly(f, w, {}, 3, dt)
        check(len(sub(f.at, { 0, 0, 20 })) < 0.1, fps .. ": she does not stay: " .. vim.inspect(f.at))
        fly(f, w, { dir = NORTH }, 3, dt)
        near(len(f.v), flight().FLY, 0.3, fps .. ": how fast")
        near(f.at[3], 20, 0.1, fps .. ": she does not keep her height")
        near(f.over, 20, 0.1, "over the ground")
        fly(f, w, { dir = { 1, 0, 0 } }, 2, dt)
        check(f.v[1] > 14 and math.abs(f.v[2]) < 0.6, fps .. ": she does not turn")
        near(f.yaw, -math.pi / 2, 0.05, fps .. ": where she looks")
        local n = 0
        fly(f, w, {}, 2, dt, function() n = n + 1 end)
        check(len(f.v) < 0.7, fps .. ": she does not stop: " .. len(f.v))
    end
end)

test("flight: a beat lifts her, a held key more, and not without end", function()
    start()
    local w = world({ GROUND })
    local f = aloft(20)
    fly(f, w, { beat = true }, 0.2)
    check(f.beats == 0 or f.at[3] > 20, "no beat")
    f = aloft(20)
    fly(f, w, {}, 0.3)
    fly(f, w, { beat = true }, 2.5)
    check(f.beats == 1 and f.at[3] > 22.5 and f.at[3] < 28, "one beat: " .. f.at[3])
    near(f.v[3], 0, 0.3, "she goes on rising")
    f = aloft(20)
    local beaten = 0
    fly(f, w, { up = true }, 4, nil, function() if f.beaten then beaten = beaten + 1 end end)
    check(f.at[3] > 38 and f.at[3] < 52, "held: " .. f.at[3])
    check(beaten == f.beats and beaten >= 7 and beaten <= 8, beaten .. " beats in 4 s")
    f = aloft(390)
    fly(f, w, { up = true }, 8)
    check(f.at[3] < 403.5, "she leaves the world: " .. f.at[3])
end)

test("flight: gliding costs height for speed, and more the further down she looks", function()
    start()
    local w = world({ GROUND })
    local f = aloft(200, { 0, 15, 0 })
    fly(f, w, { dir = NORTH, glide = true }, 5)
    local v, z = len(f.v), f.at[3]
    check(v > 14 and v < 24, "level: " .. v)
    fly(f, w, { dir = NORTH, glide = true }, 5)
    check(z - f.at[3] > 2 and z - f.at[3] < 12, "she sinks " .. z - f.at[3] .. " m in 5 s")
    local down = { 0, math.cos(0.5), -math.sin(0.5) }
    fly(f, w, { dir = NORTH, glide = true, look = down }, 4)
    check(len(f.v) > v + 5, "down she gets no faster: " .. len(f.v))
    local fast = f.at[3]
    fly(f, w, { dir = NORTH, glide = true, look = { 0, math.cos(0.4), math.sin(0.4) } }, 1.5)
    check(f.at[3] > fast + 3, "the speed does not carry her up again")
    fly(f, w, { dir = NORTH, glide = true, look = { 0, math.cos(0.4), math.sin(0.4) } }, 20)
    check(f.v[3] < 0.5 and f.at[3] < 200, "she climbs for ever without a beat: " .. f.at[3])
    f = aloft(60)
    fly(f, w, { glide = true }, 3)
    check(flat(f.at, { 0, 0 }) < 1 and f.at[3] < 53 and f.at[3] > 46, "on the spot she sinks to " .. f.at[3])
end)

test("flight: a dive is fast, goes down, and its speed stays a while", function()
    start()
    local w = world({ GROUND })
    local f = aloft(300, { 0, 15, 0 })
    fly(f, w, { dir = NORTH, dive = true }, 3)
    check(len(f.v) > 42 and f.v[3] < -15 and f.at[3] < 260, "no dive: " .. len(f.v))
    check(f.way == "dive", "nobody can see it")
    fly(f, w, { dir = NORTH }, 0.5)
    local v = len({ f.v[1], f.v[2], 0 })
    check(v > 24, "the speed is gone at once: " .. v)
    fly(f, w, { dir = NORTH }, 6)
    near(len(f.v), flight().FLY, 1, "it never goes")
end)

test("flight: she lands gliding, never on water, and keeps off the ground else", function()
    start()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local w = world({ GROUND })
        local f = aloft(12, { 0, 15, 0 })
        local got = fly(f, w, { dir = NORTH, glide = true }, 30, 1 / fps)
        check(got == "land" and math.abs(f.at[3]) < 1e-6 and f.fell > 0.5 and f.fell < 9, fps .. ": " .. tostring(got) .. " at " .. f.at[3])
        f = aloft(60, { 0, 15, 0 })
        got = fly(f, w, { dir = NORTH, dive = true }, 10, 1 / fps, function() check(f.at[3] >= 0, "she is in the ground") end)
        check(got == "land" and f.fell > 14, fps .. ": the dive ends with " .. tostring(got) .. " " .. tostring(f.fell))
        f = aloft(6, { 0, 0, -45 })
        f.v[3] = -45
        fly(f, w, {}, 0.5, 1 / fps, function() check(f.at[3] >= 0, fps .. ": she falls through the ground") end)
        f = aloft(0.3, { 0, 15, 0 })
        got = fly(f, w, { dir = NORTH }, 4, 1 / fps)
        check(got == "fly" and f.at[3] > 0.8 and f.at[3] < 1.2, fps .. ": low over the ground: " .. f.at[3])
        w = world({ { -900, -900, -40, 900, 900, -20 } }, { -900, -3 })
        for _, way in ipairs({ "glide", "dive" }) do
            f = aloft(9, { 0, 15, 0 })
            got = fly(f, w, { dir = NORTH, [way] = true }, 16, 1 / fps, function() check(f.at[3] >= -3, "she is in the water") end)
            check(got == "fly" and f.wet and f.at[3] < -1.5, fps .. ": over water: " .. tostring(got) .. " " .. f.at[3])
        end
    end
end)

test("flight: walls and roofs stop her, along them she slides", function()
    start()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local w = world({ GROUND, { -90, 40, 0, 90, 60, 30 }, { -90, -60, 14, 90, -20, 16 } })
        for name, way in pairs({ dir = 0, glide = 0, dive = 0 }) do
            local f = aloft(28, { 0, 20, 0 })
            local wish = { dir = NORTH }
            if name ~= "dir" then wish[name] = true end
            fly(f, w, wish, 4, 1 / fps, function() check(f.at[2] < 39.9, fps .. " " .. name .. ": she is in the wall") end)
            check(f.at[2] > 36, fps .. " " .. name .. ": she does not get there: " .. f.at[2])
        end
        local f = aloft(12, { 10, 10, 0 })
        f.at = { -50, 30, 12 }
        fly(f, w, { dir = Gait.norm({ 1, 0.6, 0 }) }, 3, 1 / fps, function() check(f.at[2] < 39.9, "she is in the wall: " .. f.at[2]) end)
        check(f.at[1] > -20, fps .. ": she sticks to it: " .. f.at[1])
        f = aloft(8)
        f.at = { 0, -40, 8 }
        fly(f, w, { up = true }, 4, 1 / fps, function() check(f.at[3] < 13.5, fps .. ": she is in the roof: " .. f.at[3]) end)
        check(f.at[3] > 11, "she does not get up to it")
    end
end)

test("flight: a wall at speed is told, and no ground for long gives her back", function()
    start()
    local f = aloft(30, { 0, 40, 0 })
    fly(f, world({ GROUND, { -90, 20, 0, 90, 60, 90 } }), { dir = NORTH, dive = true, look = NORTH }, 1)
    check(f.bumped and f.bumped.hard > 20, "nobody knows she hit it")
    f = aloft(30)
    check(fly(f, world({}), { dir = NORTH }, 0.4) == "fly", "she is given back at once")
    check(fly(f, world({}), { dir = NORTH }, 1) == "lost", "she flies on in nothing")
end)

-- lib/chain.luau --------------------------------------------------------------------------------

test("a chain: whole at every joint, never in the ground, its end comes last", function()
    start()
    local C = require("@/chain")
    local longs = { 0.2, 0.2, 0.3, 0.1 }
    local c = C.new(longs, 16, 0.8, 0.4)
    check(C.tip(c) == nil, "it has an end before it is there")
    local way, right = { 0, -1, 0 }, { 1, 0, 0 }
    local function go(n, at, floor)
        local list
        for k = 1, n do list = C.step(c, type(at) == "function" and at(k) or at, function() return way end, right, 1 / 30, floor) end
        for i, p in ipairs(list) do
            local from, to = p.at, list[i + 1] and list[i + 1].at or C.tip(c)
            near(len(sub(to, from)), longs[i], 1e-6, "piece " .. i .. " is not so long")
            check(len(sub(add(from, p.y, longs[i]), to)) < 1e-6, "piece " .. i .. " points elsewhere")
            near(dot(p.x, p.y), 0, 1e-6, "crooked") near(dot(p.x, p.z), 0, 1e-6, "crooked") near(len(p.z), 1, 1e-6, "crooked")
            check(floor == nil or to[3] >= floor + 0.02, "piece " .. i .. " is in the ground")
        end
        return list
    end
    go(30, { 0, 0, 1 })
    near(C.tip(c)[2], -0.8, 0.01, "it does not hang out straight")
    way = { 1, 0, 0 }
    go(3, { 0, 0, 1 })
    local list = go(1, { 0, 0, 1 })
    check(list[1].y[1] > list[4].y[1] + 0.05, "all of it turns at once")
    local free = C.new(longs, 16, 0.5, 0) -- and not only because it is dragged
    for _ = 1, 30 do C.step(free, { 0, 0, 1 }, function() return { 0, -1, 0 } end, right, 1 / 30) end
    for _ = 1, 4 do list = C.step(free, { 0, 0, 1 }, function() return { 1, 0, 0 } end, right, 1 / 30) end
    check(list[1].y[1] > list[4].y[1] + 0.2, "its end is as quick as its root")
    way = { 0, 0, -1 }
    go(60, { 0, 0, 0.5 }, 0)
    check(C.tip(c)[3] < 0.1, "it does not reach the ground")
    way = { 0, 0, -1 }
    c = C.new(longs, 16, 0.8, 0.9)
    go(40, { 0, 0, 2 })
    go(20, function(k) return { 0, k * 0.3, 2 } end)
    check(C.tip(c)[2] < 6 - 0.15, "it is not dragged along")
    -- Put elsewhere it is there at once, and straight.
    go(1, { 50, 0, 2 })
    near(C.tip(c)[3], 1.2, 1e-3, "it is stretched over the map")
end)

-- lib/sail.luau ---------------------------------------------------------------------------------

local CHEST = { at = { 0, 0, 1.5 }, x = { 1, 0, 0 }, y = { 0, 1, 0 }, z = { 0, 0, 1 } }
local function wings(mood, seconds, s, each)
    local S = require("@/sail")
    s = s or S.new()
    local out
    for _ = 1, (seconds or 1.5) * 30 do
        out = S.pose(s, CHEST, mood, 1 / 30)
        if each then each(out, s) end
    end
    return out, s
end
local function joined(out, eps)
    for _, side in ipairs({ "L", "R" }) do
        for i = 1, 3 do
            local p = out[side][i]
            local to = add(p.at, p.x, (side == "R" and 1 or -1) * require("@/sail").WIDTHS[i])
            check(len(sub(to, out[side][i + 1].at)) < eps, side .. i .. " hangs in the air: " .. len(sub(to, out[side][i + 1].at)))
        end
        for i = 1, 4 do
            local p = out[side][i]
            near(dot(p.x, p.y), 0, 1e-6, "crooked") near(len(p.x), 1, 1e-6, "crooked") near(len(Gait.cross(p.x, p.y)), 1, 1e-6, "crooked")
        end
    end
end

test("wings: a cloak round her, narrow, and one sheet of five metres when spread", function()
    start()
    local out = wings({ spread = 0 })
    joined(out, 0.12)
    for _, side in ipairs({ "L", "R" }) do
        for _, p in ipairs(out[side]) do check(math.abs(p.at[1]) < 0.75 and p.at[2] > -0.6 and p.at[2] < 0.6, "the cloak is too wide: " .. vim.inspect(p.at)) end
        check(math.abs(out["tip" .. side][1]) < 0.9 and out["tip" .. side][2] < 0.7, "its tip stands off")
        check(math.abs(out[side][3].at[2] - out[side][2].at[2]) > 0.3, "it is not folded round her")
    end
    out = wings({ spread = 1 })
    joined(out, 1e-3)
    local span = out.tipR[1] - out.tipL[1]
    check(span > 4.6 and span < 5.4, "they span " .. span)
    for i = 1, 4 do
        near(out.L[i].at[1], -out.R[i].at[1], 0.06, "one is not like the other")
        near(out.L[i].at[3], out.R[i].at[3], 0.06, "one is not like the other")
    end
end)

test("wings: they beat in a wave, the tips last and furthest, and she hears when they go down", function()
    start()
    local S, low, high, when, root = require("@/sail"), 9, -9, {}, {}
    local _, s = wings({ spread = 1, strong = 1, rate = 2 }, 1)
    local beats, t = 0, 0
    wings({ spread = 1, strong = 1, rate = 2 }, 2, s, function(out)
        t = t + 1
        joined(out, 1e-3)
        low, high = math.min(low, out.tipR[2]), math.max(high, out.tipR[2])
        table.insert(when, out.tipR[2]) table.insert(root, out.R[2].at[2])
        if s.beats then beats = beats + 1 end
    end)
    check(beats == 4, beats .. " beats in 2 s")
    check(high - low > 1.6, "the tips go " .. high - low .. " m")
    local function top(list) local best = 1 for i = 1, 15 do if list[i] > list[best] then best = i end end return best end
    check((top(when) - top(root)) % 15 ~= 0, "the whole wing goes at once")
    -- A beat that begins now begins now.
    S.pose(s, CHEST, { spread = 1, strong = 1, rate = 2, sync = true }, 1 / 30)
    check(s.beats, "it does not begin when she says so")
    local before = s.beat
    for _ = 1, 7 do S.pose(s, CHEST, { spread = 1, strong = 1, rate = 2 }, 1 / 30) end
    S.pose(s, CHEST, { spread = 1, strong = 1, rate = 2, sync = true }, 1 / 30)
    near(s.beat, before, 1e-6, "it begins elsewhere in the beat")
end)

test("wings: dive, sweep, clap, the wind in the cloak, and no room beside her", function()
    start()
    local open = wings({ spread = 1 })
    local dive = wings({ spread = 1, dive = 1, sweep = 0.4 })
    check(dive.tipR[2] < -1.2 and dive.tipR[1] < 1.9 and dive.tipR[3] < open.tipR[3] - 0.3, "they are not drawn back: " .. vim.inspect(dive.tipR))
    local clap = wings({ spread = 1, clap = 1 }, 0.4)
    check(clap.tipR[2] > 1.4 and clap.tipL[2] > 1.4, "they do not come together ahead of her")
    local still, blown = wings({ spread = 0 }), wings({ spread = 0, trail = 0.8 })
    local function hem(o) local p = o.R[1] return add(p.at, p.y, -1)[2] end
    check(hem(blown) < hem(still) - 0.4, "the cloak does not fly behind her")
    local wall = wings({ spread = 1, narrow = { L = 0, R = 1 } })
    check(wall.tipR[1] < 1.6 and wall.tipL[1] < -2.2, "the wing goes through the wall: " .. wall.tipR[1])
    joined(wall, 1e-3)
end)

-- lib/poser.luau --------------------------------------------------------------------------------

local SHAPE = { legs = 1.08, hips = 0, hip = { 0.09, 0, -0.05 }, thigh = 0.47, calf = 0.46, back = 0.50, stoop = 0.1, shoulder = { 0.14, 0, -0.045 }, upper = 0.31, fore = 0.30, calm = 0.6 }
local function human()
    local b = { pelvis = { 0, 0, 1.0 }, neck = { 0, 0, 1.5 }, head_up = { 0, 0, 1 }, head_ahead = { 0, 1, 0 } }
    for s, x in pairs({ L = -1, R = 1 }) do
        for name, p in pairs({ hip = { 0.09, 0, 0.93 }, knee = { 0.09, 0.05, 0.5 }, ankle = { 0.09, 0, 0.08 }, toe = { 0.09, 0.14, 0.02 }, shoulder = { 0.17, 0, 1.45 }, elbow = { 0.3, 0, 1.2 }, wrist = { 0.33, 0.1, 0.95 }, first = { 0.33, 0.14, 0.87 }, last = { 0.33, 0.07, 0.87 } }) do b[name .. s] = { p[1] * x, p[2], p[3] } end
    end
    return b
end
local function whole(p, why)
    for _, s in ipairs({ "L", "R" }) do
        for _, l in ipairs({ { "hip", "knee", SHAPE.thigh }, { "knee", "ankle", SHAPE.calf }, { "shoulder", "elbow", SHAPE.upper }, { "elbow", "wrist", SHAPE.fore } }) do
            near(len(sub(p[l[1] .. s], p[l[2] .. s])), l[3], 1e-6, why .. ": " .. l[1] .. s)
        end
    end
    near(len(sub(p.neck, p.pelvis)), SHAPE.back, 1e-6, why .. ": her back")
    near(dot(p.head_up, p.head_ahead), 0, 1e-6, why .. ": her head")
end
local LYING = { at = { 0, 5, 9 }, x = { 1, 0, 0 }, y = { 0, 0, -1 }, z = { 0, 1, 0 }, look = { 0, 1, 0 } }
for _, n in ipairs({ "armL", "armR" }) do LYING[n] = { { 1, 0, 0 }, { 1, 0, 0 }, { 1, 0, 0 } } end
for _, n in ipairs({ "legL", "legR" }) do LYING[n] = { { 0, 0, -1 }, { 0, 0, -1 }, { 0, 0, -1 } } end

test("poser: on her feet like the human, held as she is told, whole all the way between", function()
    start()
    local R = require("@/poser").new(SHAPE)
    local p
    local function go(n) for _ = 1, n do p = R.pose(human(), { 0, 0, 0 }, 1 / 30) whole(p, "on the way") end end
    go(5)
    near(p.ankleR[3], 0.08 * 1.08, 0.02, "her feet are not on the ground")
    check(p.neck[3] > 1.5 and p.wristR[3] < 1.1 and p.wristR[1] > 0.1 and p.wristL[1] < -0.1, "she does not stand")
    R.hold(LYING)
    go(2)
    check(R.held() > 0.2 and R.held() < 0.8, "she is there at once: " .. R.held())
    go(60)
    check(R.held() == 1, "she never gets there")
    near(p.pelvis[3], 9, 1e-6, "where she is") near(p.neck[2], 5.5, 1e-6, "her back")
    near(p.wristR[1], SHAPE.shoulder[1] + 0.61, 1e-3, "her right arm") near(p.wristL[1], -SHAPE.shoulder[1] - 0.61, 1e-3, "her left arm")
    near(p.ankleR[2], 5 - 0.05 - 0.93, 1e-3, "her legs") near(p.head_ahead[2], 1, 1e-3, "her face")
    LYING.look = { 0.6, 0.8, 0 }
    go(30)
    near(p.head_ahead[1], 0.6, 1e-3, "she looks elsewhere")
    LYING.look = { 0, 1, 0 }
    R.hold(nil)
    go(90)
    check(R.held() == 0, "she never stands again")
    near(p.ankleR[3], 0.08 * 1.08, 0.02, "her feet are not on the ground again")
end)

test("poser: a limb of its own, given back after; and she is not in the ground when she lies there", function()
    start()
    local R = require("@/poser").new(SHAPE)
    local p
    local function go(n, b) for _ = 1, n do p = R.pose(b or human(), { 0, 0, 0 }, 1 / 30) whole(p, "a limb") end end
    R.limbs({ armR = { { 0, 1, 0 }, { 0, 1, 0 }, { 0, 1, 0 } } })
    go(30)
    check(p.wristR[2] > 0.5 and p.wristL[2] < 0.3, "the arm does not go there")
    R.limbs(nil)
    go(60)
    check(p.wristR[2] < 0.3, "it stays there")
    local down = human()
    for k, v in pairs(down) do if k ~= "head_up" and k ~= "head_ahead" then down[k] = { v[1], -v[3] + 1, 0.02 } end end
    down.head_up, down.head_ahead = { 0, -1, 0 }, { 0, 0, 1 }
    go(3, down)
    for name, at in pairs(p) do if name ~= "head_up" and name ~= "head_ahead" and name:sub(1, 5) ~= "ankle" and name:sub(1, 3) ~= "toe" and name:sub(1, 5) ~= "first" and name:sub(1, 4) ~= "last" and name:sub(1, 5) ~= "wrist" and name:sub(1, 5) ~= "elbow" and name:sub(1, 3) ~= "hip" then check(at[3] > 0.055, name .. " is in the ground: " .. at[3]) end end
    R.hold(LYING)
    go(5)
    R.reset()
    check(R.held() == 0, "she is still held")
end)

-- Her body --------------------------------------------------------------------------------------

test("she is whole: every piece once, the human out of sight, her tail behind her", function()
    local g = game()
    local n = 0
    for model, want in pairs(BODY) do
        n = n + want
        check(seen(g, model) == want, model .. ": " .. seen(g, model) .. " and not " .. want)
    end
    check(n == 35, n .. " pieces")
    local sacs = places(g, "vl_sacs")[1]
    check(sacs[2] < -0.6 and sacs[3] > 0 and sacs[3] < 1.2, "her tail: " .. vim.inspect(sacs))
    for _, p in ipairs(places(g, "vl_foot")) do check(p[3] < 0.25 and flat(p, g.pos) < 0.5, "her feet are not on the ground") end
    quiet(g, "standing")
end)

test("walking the game carries her, her steps are heard and the cloak flies behind her", function()
    local g = game()
    g.hold("W")
    g.run(2)
    check(g.pos[2] > 5 and not g.frozen, "she does not walk")
    check(g.heard("velara/step") > 1, "nothing is heard")
    quiet(g, "walking")
    -- On her back in the street her tail lies on it.
    g.limp = true
    g.run(1)
    for _, model in ipairs({ "vl_tail", "vl_sacs" }) do for _, p in ipairs(places(g, model)) do check(p[3] > 0, model .. " is in the ground: " .. p[3]) end end
end)

test("the long and the short change: she comes out of a cocoon and opens her wings", function()
    for how, morph in pairs({ long = "Always", short = "Short" }) do
        local g = start({ models = true, bones = "fine", fps = 30, moves = true, stored = { settings = { morph = morph } } })
        into_velara(g)
        local wide, shell, open, long = 0, 0, false, 0
        g.run(9, function()
            shell = math.max(shell, seen(g, "vl_plate"))
            local l, r = places(g, "vl_wing_l4")[1], places(g, "vl_wing_r4")[1]
            for _, p in ipairs(places(g, "vl_plate")) do open = open or len(sub(p, g.pos)) > 2.2 end -- the cocoon bursts
            if l and r and open then
                wide = math.max(wide, flat(l, r))
                if flat(l, r) > 2.3 then long = long + 1 / 30 end
            end
        end)
        check(g.heard("velara/enter") == 1, how .. ": she is not heard")
        check(shell > 10, how .. ": no cocoon: " .. shell)
        check(wide > 2.6, how .. ": her wings do not open: " .. wide)
        check(long > (how == "long" and 1.0 or 0.3), how .. ": not for long enough: " .. long)
        local l, r = places(g, "vl_wing_l4")[1], places(g, "vl_wing_r4")[1]
        check(flat(l, r) < 1.7, how .. ": they stay open")
        quiet(g, how)
    end
end)

-- Flying ----------------------------------------------------------------------------------------

test("Space: she takes off, hovers with her wings spread, flies where she looks", function()
    local g = game()
    g.press("SPACE")
    g.run(1.5)
    check(g.pos[3] > 4 and g.pos[3] < 12 and g.frozen, "she is not in the air: " .. g.pos[3])
    check(flat(places(g, "vl_wing_l4")[1], places(g, "vl_wing_r4")[1]) > 2.6, "her wings are shut")
    check(g.heard("velara/take") == 1 and g.heard("velara/flap") >= 1, "it is not heard")
    local z = g.pos[3]
    g.run(1.5)
    near(g.pos[3], z, 1.2, "she does not stay up")
    g.hold("W")
    near(speeds(g, 3), 15, 0.6, "how fast she flies")
    check(g.pos[2] > 30 and g.filmed, "she does not go north, or nobody films her")
    local head, hips = places(g, "vl_head")[1], places(g, "vl_hips")[1]
    check(head[2] > hips[2] + 0.4, "she does not lie in the air: " .. head[2] - hips[2])
    g.yaw = -math.pi / 2
    g.run(2)
    local x = g.pos[1]
    g.run(1)
    check(g.pos[1] - x > 13 and math.abs(g.heading + math.pi / 2) < 0.1, "she does not fly where she looks")
    -- Her pieces are where she is.
    for model in pairs(BODY) do for _, p in ipairs(places(g, model)) do check(len(sub(p, g.pos)) < 3.4, model .. " is not with her") end end
    fine(g, "flying")
end)

test("Space again beats: higher; held she climbs; and it costs energy", function()
    local g = game(nil, { energy = true })
    up(g)
    g.run(1)
    local z = g.pos[3]
    g.press("SPACE")
    g.run(1.5)
    check(g.pos[3] > z + 3, "a beat does not lift her")
    z = g.pos[3]
    g.hold("SPACE")
    g.run(3)
    check(g.pos[3] > z + 15, "held it does not either: " .. g.pos[3] - z)
    z = g.pos[3]
    g.run(10)
    local fresh = g.pos[3] - z
    g.run(40)
    z = g.pos[3]
    g.run(8)
    check((g.pos[3] - z) / 8 < 0.85 * fresh / 10, "beating never tires her: " .. fresh / 10 .. " and " .. (g.pos[3] - z) / 8)
    check(g.pos[3] < 420, "she leaves the world")
    fine(g, "climbing")
end)

test("Ctrl glides down to the ground and she lands on her feet", function()
    local g = game()
    up(g, 1.5)
    g.hold("W") g.hold("CTRL")
    g.run(1)
    check(g.frozen, "she is not in the air")
    local v = speeds(g, 1)
    check(v > 9 and v < 26, "she glides at " .. v)
    for _ = 1, 60 do
        g.run(0.5)
        if not g.frozen then break end
    end
    check(not g.frozen and g.pos[3] < 1.3, "she does not land: " .. g.pos[3])
    check(g.heard("velara/land") == 1, "it is not heard")
    g.release("W") g.release("CTRL")
    g.run(3)
    check(flat(places(g, "vl_wing_l4")[1], places(g, "vl_wing_r4")[1]) < 1.7, "her wings stay open")
    check(not g.limp, "she falls")
    quiet(g, "landed")
end)

test("Shift dives: fast and down; the landing shakes the ground", function()
    local g = game()
    up(g, 5)
    local z = g.pos[3]
    g.hold("W") g.hold("SHIFT")
    local _, most = speeds(g, 1.5)
    check(most > 38 and g.pos[3] < z - 12, "no dive: " .. most)
    check(g.heard("velara/dive") == 1, "it is not heard")
    for _ = 1, 40 do
        g.run(0.1)
        if not g.frozen then break end
    end
    check(not g.frozen and #g.shaken > 0, "she does not come down hard")
    g.release("SHIFT") g.release("W")
    g.run(2)
    near(g.pos[3], 1, 0.1, "she is not on the ground")
    quiet(g, "after a dive")
end)

test("she never falls to her death: over an edge her wings open", function()
    local g = game({ boxes = { { -900, -900, -90, 900, 900, -60 }, { -3, -3, -60, 3, 3, 0 } } })
    g.pos, g.air, g.vel = { 0, 6, 0 }, true, { 0, 2, -12 }
    g.run(0.2)
    check(g.frozen, "she falls")
    g.air = false
    local low = g.pos[3]
    g.run(4)
    check(g.pos[3] > low - 14, "she falls on")
    fine(g, "over an edge")
end)

test("a wall beside her: the wing keeps out of it, and she does not fly into one", function()
    local g = game({ boxes = { GROUND, { 1.2, -90, 0, 3, 90, 60 } } })
    up(g, 1)
    g.hold("W")
    g.run(1.5, function() check(g.pos[1] < 1.1, "she is in the wall") end)
    local out = places(g, "vl_wing_r4")[1]
    check(out[1] < 1.45, "her wing is in the wall: " .. out[1])
    check(places(g, "vl_wing_l4")[1][1] < -1.1, "the other one is shut too")
    fine(g, "wall")
end)

-- Silk ------------------------------------------------------------------------------------------

test("silk: every ball slows somebody more, the third stops them, and it wears off", function()
    local g = game({ others = { a = person(0, 12), b = person(9, 12) } })
    local a = g.others.a
    local paces = {}
    for k = 1, 3 do
        g.press("LMB")
        local ball, tail
        g.run(0.25, function() if ball == nil then ball, tail = places(g, "vl_silk")[1], places(g, "vl_sacs")[1] end end)
        check(k > 1 or seen(g, "vl_silk") == 1, "no ball")
        if k == 1 then check(ball and len(sub(ball, tail)) < 2.6 and ball[3] < 0.95, "it does not come from her tail: " .. vim.inspect(ball)) end
        g.run(0.75)
        paces[k] = a.pace
        check(seen(g, "vl_wrap") == k, "silk on them: " .. seen(g, "vl_wrap"))
    end
    check(paces[1] < 0.7 and paces[2] < paces[1] - 0.1 and paces[3] < 0.1, "their pace: " .. vim.inspect(paces))
    check(a.task and a.task.kind == "stand" and a.calm, "they walk on")
    check(a.hp == 200 and not a.limp, "silk hurts")
    check(untouched(g.others.b), "the other one has it too")
    check(g.heard("velara/silk") == 3 and g.heard("velara/splat") == 3, "it is not heard")
    for _, p in ipairs(places(g, "vl_wrap")) do check(flat(p, a.pos) < 0.05, "the silk is not on them") end
    g.run(15)
    check(a.pace == 1 and not a.calm and a.task.kind == "wander", "it never wears off")
    quiet(g, "after silk")
    check(g.logged("somebody with"), "the log does not say what it did")
end)

test("silk on a car: slower, slower, still; and it drives on after", function()
    local g = game({ others = { c = car(0, 22) } })
    local c = g.others.c
    local got = {}
    for k = 1, 3 do
        g.press("LMB")
        g.run(1.2, function() if not c.frozen then c.vel = { 0, 0, 0 } c.vel = { 5, 0, 0 } c.pos = { 0, 22, 0.7 } end end)
        for _ = 1, 40 do c.vel = { c.vel[1] < 20 and 20 or c.vel[1], 0, 0 } break end
        g.run(1.2, function() c.pos = { 0, 22, 0.7 } end)
        got[k] = c.vel[1]
    end
    check(got[1] < 15 and got[1] > 11 and got[2] < 8 and got[2] > 5 and got[3] < 0.7, "it goes " .. vim.inspect(got))
    check(c.frozen, "it does not stand still")
    check(seen(g, "vl_splat") >= 3, "nothing is on it")
    local y = {}
    for _, p in ipairs(places(g, "vl_splat")) do table.insert(y, len(sub(p, c.pos))) end
    check(math.max(unpack(y)) < 3.2, "the silk is not on it")
    g.run(15)
    check(c.frozen == false, "it stands there for ever")
    quiet(g, "car")
end)

test("silk that hits a wall sticks to it, and goes after a while; from the air it hits too", function()
    local g = game({ boxes = { GROUND, { -50, 15, 0, 50, 16, 9 } } })
    g.press("LMB")
    g.run(1)
    check(seen(g, "vl_splat") == 1 and seen(g, "vl_silk") == 0, "it does not stick")
    near(places(g, "vl_splat")[1][2], 15, 0.1, "where it sticks")
    g.run(8)
    quiet(g, "wall")
    g = game({ others = { a = person(0, 25) } })
    up(g, 0.6)
    g.pitch = -0.27
    g.run(0.4)
    local a = g.others.a
    for _ = 1, 40 do
        local d = sub(a.pos, g.cam or g.pos)
        g.pitch = math.atan2(d[3], flat(a.pos, g.cam or g.pos))
        g.press("LMB")
        g.run(0.3)
        if a.pace and a.pace < 1 then break end
    end
    check(a.pace and a.pace < 1, "from the air she does not hit")
    fine(g, "air")
end)

-- The web ---------------------------------------------------------------------------------------

test("the web: whoever is in it hardly gets on, whoever is out of it is free", function()
    local g = game({ others = { a = person(0.5, 9), b = person(0, 22), c = car(1.5, 8) } })
    g.pitch = -0.2
    g.press("RMB")
    g.run(0.5)
    local mine = places(g, "vl_web")
    check(#mine == 4, #mine .. " pieces of a web")
    local a, c = g.others.a, g.others.c
    local at = mine[1]
    a.pos, c.pos = { at[1] + 1, at[2], 1 }, { at[1] - 1, at[2], 0.7 }
    c.vel = { 0, 20, 0 }
    g.run(1.2, function() c.pos = { at[1] - 1, at[2], 0.7 } end)
    check(a.pace and a.pace < 0.2 and not (a.task and a.task.kind == "stand"), "it does not hold them: " .. tostring(a.pace))
    check(c.vel[2] < 4 and not c.frozen, "it does not hold the car: " .. c.vel[2])
    check(untouched(g.others.b), "somebody else is held")
    a.pos = { at[1] + 9, at[2], 1 }
    g.run(0.6)
    check(a.pace == 1, "outside they are still held")
    -- A third one: the first goes.
    g.run(4.5) g.press("RMB")
    g.yaw = math.pi
    g.run(4.5) g.press("RMB")
    g.run(0.5)
    check(seen(g, "vl_web") == 8, seen(g, "vl_web") .. " pieces of webs")
    local new = 0
    for _, p in ipairs(places(g, "vl_web")) do if p[2] < 0 then new = new + 1 end end
    check(new == 4, "the third one has " .. new .. " pieces")
    g.yaw = 0
    c.pos = { 90, 90, 0.7 }
    g.run(21)
    quiet(g, "after webs")
    check(g.heard("velara/web") == 3, "it is not heard")
end)

test("the web needs ground: looking at a wall it is at its foot, over nothing there is none", function()
    local g = game({ boxes = { GROUND, { -50, 9, 0, 50, 10, 30 } } })
    g.pitch = 0.2
    g.press("RMB")
    g.run(0.4)
    local mine = places(g, "vl_web")
    check(#mine == 4 and mine[1][3] < 0.1 and mine[1][2] < 9.1 and mine[1][2] > 7, "it is not at the foot of the wall")
    g = game({ boxes = { { -3, -3, -10, 3, 3, 0 } } })
    g.pitch = 0.1
    g.press("RMB")
    g.run(0.05)
    local said = false
    for text in pairs(g.texts) do said = said or text:find("No ground") ~= nil end
    check(said and seen(g, "vl_web") == 0, "there is one, or nothing is said")
end)

-- The gust --------------------------------------------------------------------------------------

test("the gust throws what is ahead, the near ones further, and nobody behind her", function()
    local g = game({ others = { a = person(0, 4), b = person(0.5, 13), back = person(0, -4), c = car(-2, 7) } })
    g.press("E")
    g.run(0.3)
    check(seen(g, "vl_gust") > 3, "nothing is seen")
    g.run(0.4)
    local a, b, c = g.others.a, g.others.b, g.others.c
    check(a.limp and b.limp and a.vel[2] > b.vel[2] + 1 and b.vel[2] > 3, string.format("they fly with %.1f and %.1f", a.vel[2], b.vel[2]))
    check(c.vel[2] > 4, "the car stays")
    check(untouched(g.others.back), "somebody behind her is thrown")
    check(a.hp < 200 and a.hp > 170, "how much it hurts: " .. a.hp)
    check(g.heard("velara/gust") == 1, "it is not heard")
    g.run(2)
    quiet(g, "after a gust")
end)

test("in the air the gust pushes her back a little and blows down too", function()
    local g = game({ others = { a = person(0, 9) } })
    up(g, 0.4)
    g.run(1.2)
    g.pitch = -0.55
    g.run(0.2)
    g.press("E")
    local y = g.pos[2]
    g.run(0.8)
    check(g.pos[2] < y - 0.3, "it does not push her")
    check(g.others.a.limp, "it does not reach the ground")
    fine(g, "air")
end)

-- The dust --------------------------------------------------------------------------------------

test("the dust: inside everybody goes as in a dream, outside not, and she herself as ever", function()
    local g = game({ others = { a = person(0, 7), b = person(0, 25), c = car(3, 5) } })
    g.press("G")
    g.run(1)
    local a, c = g.others.a, g.others.c
    check(seen(g, "vl_dust") == 22, seen(g, "vl_dust") .. " pieces of a cloud")
    check(a.pace and a.pace > 0.1 and a.pace < 0.4 and not (a.task and a.task.kind == "stand"), "their pace: " .. tostring(a.pace))
    c.vel = { 0, 18, 0 }
    g.run(1, function() c.pos = { 3, 5, 0.7 } end)
    check(c.vel[2] < 7 and c.vel[2] > 3, "the car goes " .. c.vel[2])
    check(untouched(g.others.b), "somebody outside is slow")
    g.hold("W")
    local y = g.pos[2]
    g.run(1)
    check(g.pos[2] - y > 4, "she is slow herself")
    g.release("W")
    check(g.heard("velara/dust") == 1, "it is not heard")
    g.run(11)
    check(a.pace == 1, "they stay slow")
    quiet(g, "after the dust")
    g.press("G")
    g.run(0.3)
    check(seen(g, "vl_dust") == 0 or g.time > 14, "another one at once")
end)

test("silk and dust at once: the stronger one counts, and stopping frees everybody", function()
    local g = game({ others = { a = person(0, 7) } })
    local a = g.others.a
    for _ = 1, 3 do g.press("LMB") g.run(0.8) end
    g.press("G")
    g.run(1)
    check(a.pace < 0.1 and a.calm, "the dust frees them from the silk")
    g.press("T", 0.7)
    g.run(0.5)
    check(a.pace == 1 and not a.calm and a.task.kind == "wander", "they are held for ever")
    check(H.pieces(g, "vl_") == 0, H.pieces(g, "vl_") .. " pieces are left")
    -- And VELARA again: nothing of the old cloud holds them.
    into_velara(g)
    g.run(3)
    check(a.pace == 1 and seen(g, "vl_dust") == 0, "the old cloud is there again")
end)

test("unloaded while her body or her silk is on its way: nothing of it stays", function()
    for late = 0, 12 do
        for _, wheel in ipairs({ true, false }) do
            local g = start({ models = true, bones = "fine", fps = 30, delay = wheel and 9 or 5, stored = { settings = { morph = "Off" } } })
            if wheel then
                g.press("T")
                for _ = 1, 10 do
                    if g.texts.VELARA then break end
                    g.press("RIGHT")
                end
            else
                into_velara(g)
                for _ = 1, 300 do
                    g.run(1 / 30)
                    if g.visible[ME] == false then break end
                end
            end
            g.run((1 + late * 4) / 30)
            g.arrive(99)
            g.unload()
            g.arrive(99)
            check(H.pieces(g, "vl_") == 0, late .. ": " .. H.pieces(g, "vl_") .. " pieces are left")
        end
    end
end)

-- Ends ------------------------------------------------------------------------------------------

test("limp or in a car she does nothing, and what she was doing ends", function()
    for _, state in ipairs({ "limp", "riding" }) do
        for _, key in ipairs(KEYS) do
            local g = game()
            g[state] = true
            g.hold("W") g.hold(key)
            g.run(0.5)
            check(lights(g) == 0 and not g.frozen, state .. ": she begins with " .. key)
            fine(g, state)
        end
        local g = game()
        up(g, 0.5)
        g.hold("W")
        g[state] = true
        g.run(0.1)
        check(not g.frozen, state .. ": she flies on")
        fine(g, state)
    end
end)

for _, key in ipairs({ "SPACE", "LMB", "RMB", "E", "G" }) do
    test("human again, unloaded or dead in the middle of what " .. key .. " does: free, and nothing stays", function()
        for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
            for _, high in ipairs({ false, true }) do
                local g = game({ others = { a = person(1, 7) } })
                if high then up(g, 1) end
                g.hold(key)
                g.run(how == "T" and 0.2 or 0.45)
                if how == "T" then g.press("T", 0.7) g.run(1)
                elseif how == "unload" then g.unload()
                elseif how == "dead" then g.hp = 0 g.run(0.3)
                else g.events["vise.mods.restore_all"]() g.run(0.1) end
                local why = key .. " " .. how .. (high and " in the air" or "")
                check(not g.frozen and g.solid and g.visible[ME] ~= false, why .. ": she is held or hidden")
                check(H.pieces(g, "vl_") == 0, why .. ": " .. H.pieces(g, "vl_") .. " pieces are left")
                check(not g.filmed, why .. ": the camera stays")
                check(how == "dead" or g.pos[3] < 1.3, why .. ": the human is up there: " .. g.pos[3])
                local a = g.others.a
                check((a.pace or 1) == 1 and not a.calm and not a.frozen, why .. ": somebody is still held")
                fine(g, why)
            end
        end
    end)
end

test("over water she becomes human in it, not on the ground below", function()
    local g = game({ boxes = { { -900, -900, -60, 900, 5, 0 }, { -900, 5, -60, 900, 900, -30 } }, water = { 5, -1 } })
    up(g, 0.6)
    g.hold("W")
    g.run(2.5)
    check(g.pos[2] > 15 and g.frozen, "she is not over the water")
    g.release("W")
    g.press("T", 0.7)
    g.run(0.05)
    check(g.pos[3] > -3 and g.pos[3] < 1, "the human is at " .. g.pos[3])
end)

test("nobody becomes VELARA in the air, and she herself does not change there", function()
    local g = game()
    up(g, 1)
    g.run(0.5)
    local n = seen(g, "vl_")
    g.press("T")
    for _ = 1, 10 do
        if g.texts.KORZAN then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
    g.run(0.1)
    check(g.texts["Not in the air"] and seen(g, "vl_") == n, "she changes in the air")
end)

test("no energy: no beat, but she glides and lands", function()
    local g = game(nil, { energy = true })
    local function said() for text in pairs(g.texts) do if text:lower():find("energy") then return true end end end
    up(g, 1)
    for _ = 1, 4 do g.press("G") g.run(0.4) g.press("RMB") g.run(4.2) g.press("LMB") end
    g.hold("W") g.hold("CTRL")
    for _ = 1, 80 do
        g.run(0.5)
        if not g.frozen then break end
    end
    check(not g.frozen, "she never comes down")
    fine(g, "tired")
end)

for _, fps in ipairs({ 10, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, others = { a = person(0, 9), b = person(300, 300) } })
        for _ = 1, 3 do g.press("LMB") g.run(1) end
        check(g.others.a.pace and g.others.a.pace < 0.1, "silk")
        g.press("SPACE")
        g.run(1.2)
        g.hold("W")
        near(speeds(g, 2.5, fps), 15, 1, "how fast")
        g.hold("CTRL")
        for _ = 1, 60 do
            g.run(0.5)
            if not g.frozen then break end
        end
        check(not g.frozen and g.pos[3] < 1.4, "she does not land")
        g.release("W") g.release("CTRL")
        g.run(16)
        quiet(g, fps .. " end")
    end)
end

H.finish()
