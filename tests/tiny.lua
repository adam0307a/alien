-- MINZU's powers in the made-up game: crawling, opening and driving vehicles, breaking them, tickling, looking round,
-- and what a single blow does; and by themselves lib/crawl.luau, lib/scuttle.luau, lib/remote.luau and lib/scan.luau.
-- Run from the project folder: nvim -l tests/tiny.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross
local ME = "ped-1"
local THINGS = { "mz_signal", "mz_screw", "mz_cog", "mz_spring" } -- what only the powers put into the world
local BODY = { mz_belly = 1, mz_case = 1, mz_window = 1, mz_wheel = 3, mz_crown = 1, mz_thorax = 1, mz_head = 1, mz_barrel = 2, mz_halo = 2, mz_jaw = 2, mz_feeler = 2, mz_driver = 1, mz_spanner = 1, mz_thigh = 6, mz_shank = 6 }
local GROUND = { -900, -900, -10, 900, 1900, 0 }
local KEYS = { "LMB", "RMB", "E", "G" }
local UP, NORTH, EAST = { 0, 0, 1 }, { 0, 1, 0 }, { 1, 0, 0 }

local function into(g, name)
    g.press("T")
    for _ = 1, 10 do
        if g.texts[name] then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as MINZU, looking north. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into(g, "MINZU")
    local fps = opts.fps
    opts.fps = 12 -- quicker until he is there
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no MINZU")
    for _ = 1, 40 do -- his things come after him
        if g.logged("MINZU's things ready") and g.time > 3 then break end
        g.run(0.25)
    end
    opts.fps = fps
    g.run(0.1)
    check(g.logged("MINZU's things ready"), "his things do not come")
    g.shaken, g.puffs, g.sounds, g.playing = {}, {}, {}, {}
    return g
end

local function person(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 1 }, vel = { 0, 0, 0 }, hp = 200, heading = math.pi }, more or {}) end
local function car(x, y, more) return vim.tbl_extend("force", { pos = { x, y, 0.7 }, vel = { 0, 0, 0 }, car = true, heading = 0 }, more or {}) end
local function flat(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function seen(g, model) return H.pieces(g, model, true) end
local function things(g)
    local n = 0
    for _, k in ipairs(THINGS) do n = n + seen(g, k) end
    return n
end
local function where(g, model)
    for h, o in pairs(g.objects) do if g.visible[h] ~= false and o.model:sub(1, #model) == model then return o.pos, o.rot end end
end
local function fine(g, why)
    local line = g.logged(" failed: ")
    for _, f in ipairs({ "minzu", "crawl", "scuttle", "remote", "scan" }) do line = line or g.logged(f .. ".luau") or g.logged(f .. "_powers") end
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function said(g, text) for t in pairs(g.texts) do if t:find(text, 1, true) then return true end end return false end
local function human(g) return g.visible[ME] ~= false end

-- lib/crawl.luau by itself ----------------------------------------------------------------------

local function crawl() return require("@/crawl") end
local function place(boxes, wet)
    return { ray = H.world(boxes), water = function(p) if wet and p[2] > wet[1] then return wet[2] end end }
end
local function keys(more) return vim.tbl_extend("force", { look = NORTH, side = EAST, aim = NORTH, yaw = 0, ahead = 0, right = 0 }, more or {}) end
local function go(c, k, seconds, dt, each)
    local got = {}
    for _ = 1, math.floor(seconds / dt + 0.5) do
        local e = crawl().step(c, k, dt)
        k.jump, k.down = false, false
        if e then table.insert(got, e) got[e] = (got[e] or 0) + 1 end
        if each then each(e) end
    end
    return got
end
local FLAT = { { -90, -90, -10, 90, 90, 0 } }

test("crawl: as fast as it should at any frame rate, in every direction, on the ground", function()
    for _, fps in ipairs({ 10, 30, 120 }) do
        for _, one in ipairs({ { { ahead = 1 }, NORTH, 1.5 }, { { ahead = -1 }, { 0, -1, 0 }, 1.5 }, { { right = 1 }, EAST, 1.5 }, { { ahead = 1, fast = true }, NORTH, 5 } }) do
            local c = crawl().new(place(FLAT))
            crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
            check(c.on == "floor", "not on the ground")
            go(c, keys(one[1]), 1, 1 / fps)
            local from = c.at
            go(c, keys(one[1]), 1, 1 / fps)
            local d = sub(c.at, from)
            near(len(d), one[3], one[3] * 0.06, fps .. ": how far")
            check(dot(norm(d), one[2]) > 0.99, fps .. ": the wrong way")
            near(c.at[3], 0, 0.01, "off the ground")
            near(crawl().feet(c)[3], 0, 0.02, "where the player stands")
        end
    end
end)

test("crawl: up a wall, over its edge onto the roof, and down on the other side", function()
    local house = { { -90, -90, -10, 90, 90, 0 }, { -3, 1, 0, 3, 2, 1.2 } }
    for _, fps in ipairs({ 12, 30, 90 }) do
        local c = crawl().new(place(house))
        crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
        local wall, roof, beyond
        go(c, keys({ ahead = 1 }), 4.6, 1 / fps, function()
            local p = c.at
            check(not (p[2] > 1.03 and p[2] < 1.97 and p[3] < 1.17 and p[3] > 0.03), fps .. ": inside the wall: " .. vim.inspect(p))
            if c.on == "wall" and c.n[2] < -0.9 then wall = true near(p[2], 1, 0.03, "off the wall") end
            if wall and c.on == "floor" and p[3] > 1.15 then roof = true end
            if roof and (c.n[2] > 0.9 or p[2] > 2.02) then beyond = true end
        end)
        check(wall and roof and beyond, fps .. string.format(": wall %s roof %s beyond %s at %.2f %.2f %.2f", tostring(wall), tostring(roof), tostring(beyond), c.at[1], c.at[2], c.at[3]))
    end
end)

test("crawl: along a ceiling, and through a hole as high as a hand", function()
    local room = { { -90, -90, -10, 90, 90, 0 }, { -3, 1, 0, 3, 1.5, 3 }, { -3, -3, 2, 3, 1, 2.4 } }
    local c = crawl().new(place(room))
    crawl().start(c, { 0, 0.6, 0 }, { 0, 0, 0 }, NORTH)
    local over
    go(c, keys({ ahead = 1 }), 3.2, 1 / 30, function() if c.n[3] < -0.9 then over = true near(c.at[3], 2, 0.03, "off the ceiling") check(crawl().feet(c)[3] < 0.1, "the human is in the ceiling") end end)
    check(over, "never on the ceiling: " .. vim.inspect({ c.at, c.n }))
    local events = go(c, keys({ down = true }), 1.5, 1 / 30)
    check(events.off == 1 and events.land == 1 and c.on == "floor", "it does not let go")
    local hole = { { -90, -90, -10, 90, 90, 0 }, { -3, 1, 0.22, 3, 3, 3 }, { 0.3, 1, 0, 3, 3, 3 }, { -3, 1, 0, -0.3, 3, 3 } }
    c = crawl().new(place(hole))
    crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
    go(c, keys({ ahead = 1 }), 3, 1 / 30, function() check(c.on == "floor" and c.at[3] < 0.05, "it does not stay on the ground") end)
    check(c.at[2] > 3.5, "it does not come through: " .. c.at[2])
end)

test("crawl: a leap goes up and along, a fall from anywhere ends well, and a leap at a wall ends on it", function()
    for _, fps in ipairs({ 12, 30, 90 }) do
        local c = crawl().new(place(FLAT))
        crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
        go(c, keys({ ahead = 1, fast = true }), 0.6, 1 / fps)
        local top, from = 0, c.at[2]
        local got = go(c, keys({ ahead = 1, fast = true, jump = true }), 1.2, 1 / fps, function() top = math.max(top, c.at[3]) end)
        check(got.leap == 1 and got.land == 1 and c.on == "floor", fps .. ": " .. vim.inspect(got))
        near(top, 0.88, 0.18, fps .. ": how high")
        check(c.at[2] - from > 4, "it does not get on")
        near(c.fell, 4.6, 1.2, "how hard it lands")
        c = crawl().new(place({ FLAT[1], { -3, 2, 0, 3, 5, 5 } }))
        crawl().start(c, { 0, 0.8, 0 }, { 0, 0, 0 }, NORTH)
        go(c, keys({ ahead = 1 }), 0.2, 1 / fps)
        got = go(c, keys({ ahead = 1, jump = true }), 0.7, 1 / fps)
        check(got.grip == 1 and c.on == "wall" and c.at[3] > 0.3, fps .. ": not on the wall: " .. vim.inspect(got))
        c = crawl().new(place({ { -90, -90, -200, 90, 90, -190 } }))
        crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
        check(c.on == "air", "it stands on nothing")
        got = go(c, keys(), 9, 1 / fps)
        check(got.land == 1 and c.on == "floor" and not got.lost, fps .. ": the fall: " .. vim.inspect(got))
        check(c.fell < 39, "too fast for something so small")
        c = crawl().new(place({}))
        crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
        check(go(c, keys(), 13, 1 / fps).lost, "it falls for ever")
        -- Off a wall it goes away from it and a little up.
        c = crawl().new(place({ FLAT[1], { -3, 1, 0, 3, 5, 9 } }))
        crawl().start(c, { 0, 0.5, 0 }, { 0, 0, 0 }, NORTH)
        go(c, keys({ ahead = 1 }), 2.5, 1 / fps)
        local high, most = c.at[3], 0
        check(c.on == "wall" and high > 1.5)
        near(crawl().feet(c)[2], 0.4, 0.02, "how far from the wall the human is kept")
        got = go(c, keys({ jump = true }), 0.4, 1 / fps, function() most = math.max(most, c.at[3] - high) end)
        check(got.leap == 1 and c.at[2] < 0.1 and most > 0.12, fps .. string.format(": off the wall: %.2f away, %.2f up", 1 - c.at[2], most))
    end
end)

test("crawl: it does not walk into water, and falls into it with a splash", function()
    local shore = { { -90, -90, -10, 90, 2, 0 }, { -90, 2, -10, 90, 90, -0.4 } }
    local c = crawl().new(place(shore, { 2, -0.1 }))
    crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
    local got = go(c, keys({ ahead = 1 }), 3, 1 / 30)
    check(got.wet and not got.splash and c.on ~= "air" and c.at[3] > -0.17, "it goes in: " .. vim.inspect(c.at))
    c = crawl().new(place(shore, { 2, -0.1 }))
    crawl().start(c, { 0, 1, 0 }, { 0, 0, 0 }, NORTH)
    got = go(c, keys({ ahead = 1, fast = true, jump = true }), 1.5, 1 / 30)
    check(got.splash, "no splash: " .. vim.inspect(got))
end)

test("crawl: where a human can stand is found under a low roof, on a wall and on a ceiling", function()
    local low = { { -90, -90, -10, 90, 90, 0 }, { -1, -1, 0.3, 1, 1, 0.8 } }
    local c = crawl().new(place(low))
    crawl().start(c, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
    local p = crawl().room(c)
    check(math.max(math.abs(p[1]), math.abs(p[2])) > 1.3, "under the car: " .. vim.inspect(p))
    near(p[3], 0, 0.01)
    c = crawl().new(place(FLAT))
    crawl().start(c, { 2, 3, 0 }, { 0, 0, 0 }, NORTH)
    near(len(sub(crawl().room(c), { 2, 3, 0 })), 0, 0.05, "he is moved for nothing")
    local house = { FLAT[1], { -3, 1, 0, 3, 5, 6 } }
    c = crawl().new(place(house))
    crawl().start(c, { 0, 0.5, 0 }, { 0, 0, 0 }, NORTH)
    go(c, keys({ ahead = 1 }), 2, 1 / 30)
    check(c.on == "wall" and c.at[3] > 1)
    p = crawl().room(c)
    check(p[2] < 0.66 and p[3] < 0.01, "in the wall or in the air: " .. vim.inspect(p))
end)

-- lib/scuttle.luau by itself --------------------------------------------------------------------

local function scuttle() return require("@/scuttle") end
local function square(f, why)
    near(len(f.x), 1, 1e-3, why) near(len(f.y), 1, 1e-3, why) near(len(f.z), 1, 1e-3, why)
    near(dot(f.x, f.y), 0, 1e-3, why) near(dot(f.y, f.z), 0, 1e-3, why) near(dot(f.x, f.z), 0, 1e-3, why)
end
local function mirrored(f) return dot(cross(f.x, f.y), f.z) < 0 end

test("scuttle: every part is whole, no leg is torn off, whatever he does", function()
    local s = scuttle()
    local function run(to, mood, seconds, fps, each)
        local b = s.new(to)
        for _ = 1, seconds * fps do
            to.at = add(to.at, to.velocity, 1 / fps)
            local p = s.update(b, 1 / fps, to, mood)
            for name, f in pairs(p) do
                for i, one in pairs(name ~= "foot" and name ~= "shut" and name ~= "eye" and name ~= "back" and (f.at and { f } or f) or {}) do
                    square(one, name)
                    check(not mirrored(one), name .. " is turned inside out")
                end
            end
            for i = 1, s.LEGS do
                near(len(sub(p.shank[i].at, p.thigh[i].at)), 0.054, 0.0005, "a thigh")
                near(len(sub(p.foot[i], p.shank[i].at)), 0.082, 0.0005, "a shank")
                check(dot(sub(p.shank[i].at, p.thigh[i].at), to.n) > -0.03, "a knee points down")
            end
            if each then each(p, b) end
        end
        return b
    end
    for _, fps in ipairs({ 12, 30, 120 }) do
        for _, v in ipairs({ { 0, 0, 0 }, { 0, 1.5, 0 }, { 0, 5, 0 }, { 1.5, 0, 0 }, { 0, -1.5, 0 } }) do
            local b = run({ at = { 0, 0, 0 }, n = UP, f = NORTH, velocity = v }, {}, 2, fps, function(p, b)
                local down = 0
                for i = 1, s.LEGS do
                    check(p.foot[i][3] > -0.002, "a foot in the ground: " .. p.foot[i][3])
                    if p.foot[i][3] < 0.004 then down = down + 1 end
                end
                check(down >= 3 or b.t < 0.3, "he stands on " .. down)
            end)
            if len(v) == 0 then check(b.steps == 0, "steps while he stands") else check(b.steps > 8 and b.steps <= 34, "his steps: " .. b.steps) end
        end
        run({ at = { 0, 0, 0 }, n = { 0, -1, 0 }, f = UP, velocity = { 0, 0, 1.5 } }, {}, 1, fps)
        run({ at = { 0, 0, 0 }, n = { 0, 0, -1 }, f = NORTH, velocity = { 0, 1.5, 0 } }, {}, 1, fps)
        run({ at = { 0, 0, 0 }, n = UP, f = NORTH, velocity = { 0, 4, 0 }, air = true }, {}, 1, fps)
        run({ at = { 0, 0, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } }, { work = 1, look = 0.9, nod = 0.6, crouch = 1, slide = { 1, 0 } }, 1, fps)
        run({ at = { 0, 0, 0 }, n = { 1, 0, 0 }, f = NORTH, velocity = { 0, 0, 0 } }, { hold = true }, 1, fps)
    end
end)

test("scuttle: a foot that is on the ground stays where it is, and he turns onto another surface softly", function()
    local s = scuttle()
    local to = { at = { 0, 0, 0 }, n = UP, f = NORTH, velocity = { 0, 0.4, 0 } }
    local b, last, slid, stood = s.new(to), nil, 0, 0
    for k = 1, 240 do
        to.at = add(to.at, to.velocity, 1 / 120)
        local p = s.update(b, 1 / 120, to, {})
        for i = 1, s.LEGS do
            if last and k > 60 and p.foot[i][3] < 0.001 and last[i][3] < 0.001 then stood, slid = stood + 1, slid + math.abs(p.foot[i][2] - last[i][2]) end
        end
        last = p.foot
    end
    check(stood > 300 and slid / stood < 0.4 / 120 * 0.3, string.format("his feet slide %.5f in a frame", slid / stood))
    b = s.new({ at = { 0, 0, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } })
    local before = s.update(b, 1 / 60, { at = { 0, 0, 0 }, n = UP, f = NORTH, velocity = { 0, 0, 0 } }, {}).belly.at
    for _ = 1, 40 do
        local p = s.update(b, 1 / 60, { at = { 0, 0.1, 0.05 }, n = { 0, -1, 0 }, f = UP, velocity = { 0, 0, 0 } }, {})
        check(len(sub(p.belly.at, before)) < 0.05, "he jumps round the corner: " .. len(sub(p.belly.at, before)))
        before = p.belly.at
    end
    check(dot(b.n, { 0, -1, 0 }) > 0.99 and dot(b.f, UP) > 0.99, "he does not lie on the wall")
end)

-- lib/remote.luau by itself ---------------------------------------------------------------------

local function remote() return require("@/remote") end

test("remote: a vehicle gets faster, stops, goes back and turns, the same at any frame rate", function()
    local R = remote()
    for _, fps in ipairs({ 12, 30, 120 }) do
        local r, v, w = R.new(0), 0, 0
        local function run(k, seconds)
            local turned = 0
            k.ahead, k.right = k.ahead or 0, k.right or 0
            for _ = 1, seconds * fps + 0.5 do
                v, w = R.step(r, k, v, true, 1 / fps)
                turned = turned + w / fps
            end
            return turned
        end
        run({ ahead = 1 }, 1)
        near(v, 7.8, 0.9, fps .. ": after a second")
        run({ ahead = 1 }, 8)
        near(v, R.TOP, 0.5, fps .. ": as fast as it goes")
        run({ ahead = 1, fast = true }, 7)
        near(v, R.TOP_FAST, 1, fps .. ": with Shift")
        run({ brake = true }, 1.7)
        near(v, 0, 0.01, fps .. ": the hand brake")
        check(run({}, 1) == 0 and v == 0, "it moves by itself")
        run({ ahead = -1 }, 3)
        near(v, -R.BACK, 0.5, fps .. ": back")
        check(run({ ahead = -1, right = 1 }, 1) > 0.5, fps .. ": back and to the right it turns to the left")
        run({ ahead = 1 }, 3)
        local turned = run({ ahead = 1, right = 1 }, 1)
        check(turned < -0.4 and turned > -1.6, fps .. ": to the right: " .. turned)
        check(run({ ahead = 1, right = -1 }, 2) > 0.5, "to the left")
        check(math.abs(w * v) <= 9.6, "it would slide")
    end
end)

test("remote: a wall stops it, in the air it cannot be steered", function()
    local R = remote()
    local r, v = R.new(0), 0
    for _ = 1, 90 do v = R.step(r, { ahead = 1, right = 0 }, v, true, 1 / 30) end
    check(v > 14)
    local next_ = R.step(r, { ahead = 1, right = 0 }, 0.5, true, 1 / 30)
    check(next_ < 1.5 and r.hit and r.hit > 13, "it goes on through the wall")
    R.step(r, { ahead = 1, right = 0 }, 0.8, true, 1 / 30)
    check(r.hit == nil, "it hits the wall twice")
    check(R.step(r, { ahead = 1, right = 1 }, 12, false, 1 / 30) == nil and r.speed == 12, "it is steered in the air")
end)

-- lib/scan.luau by itself -----------------------------------------------------------------------

test("scan: the ring finds what it passes, once, as far as forty metres; the marks stay a while", function()
    local S = require("@/scan")
    local s = S.new({ 0, 0, 0 })
    local found = {}
    local list = { near = { 0, 5, 1 }, far = { 0, 39, 1 }, away = { 0, 44, 1 } }
    local over
    for k = 1, 60 * 13 do
        over = S.tick(s, 1 / 60) or over
        for e, at in pairs(list) do if S.pass(s, e, e == "far" and "foe" or "car", at) then found[e] = k / 60 end end
        if k == 90 then
            check(#s.marks == 2 and not over)
            local view = { at = { 0, -2, 1 }, dir = NORTH, fov = 50 }
            local lines, words = S.draw(s, view, { 0, 0, 0 }, 1920, 1080)
            check(#lines == 16 and #words == 2, #lines .. " lines")
            for _, w in ipairs(words) do near(w[1], 960, 1, "it is not where the thing is") end
            check(words[1][3] == "5 m" and words[2][3] == "39 m", words[1][3] .. " " .. words[2][3])
            check(words[2][4][1] == 1 and words[2][4][2] < 0.5 and lines[9][5][2] < 0.5, "a foe is not red")
            local none = S.draw(s, { at = { 0, 60, 1 }, dir = NORTH, fov = 50 }, { 0, 0, 0 }, 1920, 1080)
            check(#none == 0, "it draws what is behind the camera")
        end
    end
    near(found.near, 5 / 38, 0.05) near(found.far, 39 / 38, 0.05)
    check(found.away == nil, "it finds what is too far away")
    check(over and #s.marks == 0, "the marks stay")
end)

-- His body --------------------------------------------------------------------------------------

test("MINZU: his whole body, eighteen centimetres on the ground, and nobody sees him", function()
    local g = game()
    for model, n in pairs(BODY) do check(seen(g, model) == n, model .. ": " .. seen(g, model)) end
    check(seen(g, "mz_lid") == 0 or seen(g, "mz_lid") == 2, "a lid that hangs about")
    local low, high, wide = 9, -9, 0
    for h, o in pairs(g.objects) do
        if g.visible[h] ~= false and o.model:sub(1, 3) == "mz_" then
            low, high = math.min(low, o.pos[3]), math.max(high, o.pos[3])
            wide = math.max(wide, flat(o.pos, g.pos))
        end
    end
    check(low > 0 and high < 0.20 and wide < 0.18, string.format("%.3f to %.3f, %.3f wide", low, high, wide))
    check(g.frozen and not g.solid, "the human is in the way")
    check(g.ignored == true and g.free_of_police == true, "people see him")
    g.ignored, g.free_of_police = false, false -- somebody else changes it
    g.run(1.2)
    check(g.ignored and g.free_of_police, "people see him again")
    check(g.filmed, "no camera of his own")
    local eye = len(sub(g.cam, { g.pos[1], g.pos[2], 0.06 }))
    near(eye, 0.83, 0.12, "how near the camera is")
    check(g.cam[3] < 0.45, "the camera is not near the ground: " .. g.cam[3])
    fine(g)
    g.press("T", 0.7) g.run(1)
    check(human(g) and not g.frozen and g.solid and not g.filmed and H.pieces(g, "mz_") == 0, "not human again")
    check(g.ignored == false and g.free_of_police == false, "nobody sees the human")
    near(g.pos[3], 1, 0.05, "where the human stands")
end)

test("he blinks: both lids for a moment, and each stays shut over its own lens", function()
    local g = game()
    local most = 0
    for _ = 1, 170 do
        g.run(1 / 30)
        most = math.max(most, seen(g, "mz_lid"))
    end
    check(most == 2, "he never blinks")
    check(seen(g, "mz_lid") == 0 or most == 2)
end)

for _, arrows in ipairs({ false, true }) do
    test("he walks and runs with " .. (arrows and "the arrows" or "W"), function()
        local g = game({ arrows = arrows })
        local key = arrows and "UP" or "W"
        g.hold(key)
        g.run(0.6)
        local from = { unpack(g.pos) }
        g.run(1)
        near(g.pos[2] - from[2], 1.5, 0.1, "how fast he walks")
        g.hold("SHIFT")
        g.run(0.6)
        from = { unpack(g.pos) }
        g.run(1)
        near(g.pos[2] - from[2], 5, 0.3, "how fast he runs")
        check(g.heard("minzu/step") >= 6 and g.heard("minzu/step") < 30, "his steps: " .. g.heard("minzu/step"))
        local belly = where(g, "mz_belly")
        near(flat(belly, g.pos), 0, 0.20, "his body is not where the player is")
        g.release(key) g.release("SHIFT")
        g.run(0.5)
        from = { unpack(g.pos) }
        g.run(0.5)
        near(len(sub(g.pos, from)), 0, 0.001, "he slides on")
        fine(g)
    end)
end

test("up a wall and along it: his body lies on it, his camera is outside, and he lets go", function()
    local g = game({ boxes = { GROUND, { -4, 2, 0, 4, 8, 9 } } })
    g.hold("W")
    g.run(3)
    local belly = where(g, "mz_belly")
    check(belly[3] > 0.8 and belly[2] < 2 and belly[2] > 1.88, "he is not on the wall: " .. vim.inspect(belly))
    check(g.logged("on a wall"), "nothing in the log")
    check(g.cam[2] < 1.95, "the camera is in the wall")
    g.release("W")
    g.run(0.5)
    near(where(g, "mz_belly")[3], belly[3], 0.25, "he slides down")
    g.press("CTRL")
    g.run(1.5)
    check(where(g, "mz_belly")[3] < 0.1 and g.heard("minzu/land") > 0, "he does not let go: " .. where(g, "mz_belly")[3])
    g.press("SPACE")
    g.run(0.25)
    check(where(g, "mz_belly")[3] > 0.5 and g.heard("minzu/leap") == 1, "he does not leap")
    fine(g)
    -- Human again on the wall: on the ground, not in the wall.
    g.run(1) g.hold("W") g.run(2.2) g.release("W")
    check(where(g, "mz_belly")[3] > 0.4)
    g.press("T", 0.7) g.run(0.6)
    check(human(g) and g.pos[2] < 1.75 and g.pos[3] < 1.1, "the human is in the wall or in the air: " .. vim.inspect(g.pos))
end)

test("under something low he goes on, and the human comes out beside it", function()
    local g = game({ boxes = { GROUND, { -1, 1, 0.25, 1, 5, 1.4 } } })
    g.hold("W")
    g.run(2.2)
    g.release("W")
    local belly = where(g, "mz_belly")
    check(belly[2] > 2 and belly[2] < 4.5 and belly[3] < 0.2, "he is not under it: " .. vim.inspect(belly))
    check(g.cam[3] < 0.22 and g.cam[3] > 0.13, "the camera is in what is over him, or in the ground: " .. g.cam[3])
    g.press("T", 0.7) g.run(0.6)
    check(human(g) and (math.abs(g.pos[1]) > 1.2 or g.pos[2] < 0.8 or g.pos[2] > 5.2), "the human is stuck: " .. vim.inspect(g.pos))
    near(g.pos[3], 1, 0.06)
end)

-- Machines --------------------------------------------------------------------------------------

local function garage(more, opts) return game(vim.tbl_extend("force", { moves = true, others = { car = car(0, 9, vim.tbl_extend("force", { locked = true }, more or {})) } }, opts or {})) end

test("E: a signal flies to the vehicle, its door opens, its engine starts, and the keys drive it", function()
    local g = garage()
    g.press("E")
    check(g.heard("minzu/signal") == 1, "no signal")
    g.run(0.1)
    check(seen(g, "mz_signal") > 0 and g.others.car.locked, "it flies too fast or not at all")
    g.run(0.35)
    local o = g.others.car
    check(o.locked == false and o.doors and o.doors[0] == "open" and o.engine == true, "it is not open: " .. vim.inspect(o))
    check(g.heard("minzu/unlock") == 1)
    g.run(1)
    check(o.doors[0] == "shut" and said(g, "You drive it"), "it is not his")
    check(seen(g, "mz_signal") == 0, "the signals stay")
    local me = { unpack(g.pos) }
    g.hold("W")
    g.run(2)
    check(o.vel[2] > 10 and o.pos[2] > 17, "it does not go: " .. o.vel[2])
    check(len(sub(g.cam, o.pos)) < 10, "the camera is not with it")
    check(said(g, "km/h"), "no word how fast")
    near(len(sub(g.pos, me)), 0, 0.01, "he walks at the same time")
    g.hold("D")
    g.run(1)
    check(o.heading < -0.4 and o.steers < -0.5, "it does not turn to the right: " .. o.heading)
    g.release("D")
    g.hold("A")
    g.run(1)
    check(o.steers > 0.5, "the wheels do not turn to the left")
    g.release("A") g.release("W")
    g.hold("SPACE")
    g.run(1.5)
    near(len(o.vel), 0, 0.3, "the hand brake")
    g.release("SPACE")
    g.press("E")
    g.run(0.3)
    check(o.steers == 0, "the wheels stay turned")
    g.hold("W")
    g.run(1)
    check(len(o.vel) < 0.5 and g.pos[2] > me[2] + 0.8, "the keys are not his again")
    check(g.logged("drove a vehicle from outside"), "nothing in the log")
    check(len(sub(g.cam, g.pos)) < 2.2, "the camera does not come back")
    fine(g)
end)

test("Shift drives faster, S goes back, and in the air it is left alone", function()
    local g = garage({ heading = math.pi / 2 })
    g.press("E") g.run(1.6)
    local o = g.others.car
    g.hold("W") g.hold("SHIFT")
    g.run(4)
    check(o.vel[1] < -25, "with Shift: " .. o.vel[1])
    g.release("W") g.release("SHIFT")
    g.hold("S")
    g.run(4)
    check(o.vel[1] > 5, "it does not go back: " .. o.vel[1])
    o.tips = true
    local asked = g.calls["VEHICLE::SET_VEHICLE_FORWARD_SPEED"]
    g.run(0.5)
    check(g.calls["VEHICLE::SET_VEHICLE_FORWARD_SPEED"] == asked, "it is pushed through the air")
    fine(g)
end)

test("whoever sits in it gets out before it goes", function()
    local g = garage({ seats = { [-1] = "driver", [0] = "friend" } }, { others = { car = car(0, 9, { seats = { [-1] = "driver", [0] = "friend" } }), driver = person(0, 9, { riding = true }), friend = person(0, 9, { riding = true }) } })
    g.press("E")
    g.run(1.35)
    check(g.others.driver.leaves and g.others.friend.leaves, "nobody gets out")
    g.run(0.8)
    check(said(g, "You drive it") and not g.others.driver.riding, "he does not get it")
    -- One who will not get out: after a while it goes with them.
    g = garage(nil, { others = { car = car(0, 9, { seats = { [-1] = "driver" } }), driver = person(0, 9, { riding = true }) } })
    g.press("E")
    for _ = 1, 100 do g.others.driver.leaves = nil g.run(1 / 30) end
    check(not said(g, "You drive it"), "with somebody at the wheel")
    for _ = 1, 40 do g.others.driver.leaves = nil g.run(1 / 30) if said(g, "You drive it") then break end end
    check(said(g, "You drive it"), "he waits for ever")
    fine(g)
end)

test("too far away the signal is lost; a vehicle that is gone is let go; without one he says so", function()
    local g = garage()
    g.press("E") g.run(1.6)
    g.hold("W") g.run(0.5)
    g.others.car.pos = { 0, 200, 0.7 }
    g.run(0.1)
    check(said(g, "no signal") and g.heard("minzu/lose") == 1, "he still has it")
    g.release("W")
    g = garage()
    g.press("E") g.run(1.6)
    g.others.car = nil
    g.run(0.2)
    check(said(g, "It is gone"), "he drives what is not there")
    fine(g)
    g = game({ others = { a = person(0, 6) } })
    for _, key in ipairs({ "E", "RMB" }) do
        g.press(key)
        check(said(g, "Look at a vehicle"), key .. ": no word")
        g.run(0.2)
        check(things(g) == 0)
    end
end)

test("right mouse button: the engine stops, comes to pieces and stays off; E puts it right again", function()
    local g = garage({ engine = true, vel = { 0, 0, 0 } })
    local o = g.others.car
    g.press("RMB")
    check(o.engine, "before the signal is there")
    g.run(0.45)
    check(o.engine == false and o.wrecked and o.health == 0.25, "it still runs: " .. vim.inspect(o))
    check(#g.puffs > 0 and g.heard("minzu/smash") == 1 and seen(g, "mz_screw") + seen(g, "mz_cog") + seen(g, "mz_spring") >= 8, "nothing flies out")
    local n = o.switched
    g.run(3.2)
    check(o.switched >= n + 2 and o.switched <= n + 4, "nobody looks after it, or without an end")
    check(things(g) == 0, things(g) .. " bits are left")
    g.press("E")
    g.run(0.5)
    check(o.engine and not o.wrecked and o.health == 1 and g.heard("minzu/mend") == 1, "it is not put right")
    n = o.switched
    g.run(3)
    check(o.engine, "it stops again")
    fine(g)
end)

test("signals do not run out, and bits of the last engine do not come back with him", function()
    local g = game({ moves = true, others = { car = car(0, 9) } })
    for k = 1, 4 do
        g.press("RMB")
        g.run(0.1)
        check(seen(g, "mz_signal") > 0, "no signal, time " .. k)
        g.run(1.3)
    end
    g.run(4) -- for the energy
    g.press("RMB")
    g.run(0.5)
    check(things(g) > 5)
    g.press("T", 0.7)
    g.run(0.5)
    check(human(g))
    g.run(12)
    into(g, "MINZU")
    for _ = 1, 200 do
        g.run(1 / 30)
        check(things(g) == 0, "bits from before")
    end
    check(not human(g))
    fine(g)
end)

test("the one he looks at, not the nearest", function()
    local g = game({ moves = true, others = { left = car(0.9, 8), right = car(4, 14), behind = car(0, -5) } })
    g.yaw = -math.atan2(4, 14)
    g.run(0.2)
    g.press("RMB")
    g.run(0.8)
    check(g.others.right.wrecked and not g.others.left.wrecked and not g.others.behind.wrecked, "the wrong one")
    fine(g)
end)

-- Tickling --------------------------------------------------------------------------------------

test("left mouse button: he leaps at somebody and tickles them, their weapon falls, then they run", function()
    local g = game({ others = { a = person(0, 5, { armed = true, attacks = true }) } })
    local a = g.others.a
    g.press("LMB")
    g.run(0.15)
    check(where(g, "mz_belly")[3] > 0.2 and a.armed, "he does not leap")
    g.run(0.6)
    check(not a.armed and a.weapon, "the weapon stays in their hand")
    check(g.runs("a") and g.clips.a.name == "mz_tickled", "they do not mind")
    check(a.calm == true, "they do something else")
    check(g.heard("minzu/laugh") == 0 and g.heard("minzu/tickle") >= 1 and g.heard("minzu/drop") == 1, "somebody laughs, or it is not heard")
    local sides, low, high = {}, 9, -9
    for _ = 1, 50 do
        g.run(1 / 30)
        local p = where(g, "mz_belly")
        check(flat(p, a.pos) < 0.42 and p[3] > 0.8 and p[3] < 1.8, "he is not on them: " .. vim.inspect(p))
        sides[(p[1] > a.pos[1] and "e" or "w") .. (p[2] > a.pos[2] and "n" or "s")] = true
        low, high = math.min(low, p[3]), math.max(high, p[3])
    end
    check(H.count(sides) == 4, "he does not run round them")
    check(high - low > 0.2, "always at the same height")
    g.run(1.2)
    check(a.task and a.task.kind == "flee", "they do not run")
    check(not g.runs("a") and a.calm == false, "they still squirm")
    g.run(1)
    check(where(g, "mz_belly")[3] < 0.1, "he is not on the ground again")
    check(a.hp == 200, "they are hurt")
    check(g.logged("their weapon falls: true"), "nothing in the log")
    fine(g)
end)

test("when the command for the weapon does nothing their hands are emptied all the same; nobody near: he says so", function()
    local g = game({ others = { a = person(0, 4) } })
    g.press("LMB")
    g.run(0.7)
    check(g.others.a.weapon and g.heard("minzu/drop") == 0, "their hands")
    check(g.logged("their weapon falls: false"))
    fine(g)
    g = game({ others = { a = person(0, 15) } })
    g.press("LMB")
    check(said(g, "Nobody near enough"), "no word")
    g.run(0.5)
    near(where(g, "mz_belly")[2], 0, 0.1, "he leaps at nobody")
end)

test("they die, vanish or get into a car while he is on them: he is on the ground again, and nothing goes on", function()
    for _, what in ipairs({ "dead", "gone", "riding" }) do
        local g = game({ others = { a = person(0, 4) } })
        g.press("LMB")
        g.run(1)
        if what == "dead" then g.others.a.hp = 0 elseif what == "gone" then g.others.a = nil else g.others.a.riding = true end
        g.run(0.2)
        check(what == "gone" or not g.runs("a"), what .. ": they still squirm")
        g.run(1.3)
        check(where(g, "mz_belly")[3] < 0.1, what .. ": he hangs in the air")
        check(not human(g), what .. ": he is human")
        local n = g.heard("minzu/tickle")
        g.run(0.6)
        check(g.heard("minzu/tickle") == n, what .. ": he goes on")
        fine(g, what)
    end
end)

-- Looking round ---------------------------------------------------------------------------------

test("G: marks on people and vehicles as far as forty metres, red for those who attack, and they go again", function()
    local g = game({ others = { car = car(3, 20), a = person(-3, 12), foe = person(2, 9, { attacks = true }), far = person(0, 60) } })
    local bare = g.lines
    g.press("G")
    g.run(0.2)
    check(g.lines > bare + 20, "no ring")
    g.run(1.2)
    check(g.heard("minzu/scan") == 1 and g.heard("minzu/found") >= 2, "no sounds")
    check(said(g, "9 m") and said(g, "12 m") and said(g, "20 m") and not said(g, "60 m"), vim.inspect(g.texts))
    local red = 0
    for _, d in ipairs(g.drawn) do if d[1] == "line" and d[6] > 0.9 and d[7] < 0.4 then red = red + 1 end end
    check(red == 8, red .. " red lines")
    g.others.a.pos = { -3, 25, 1 }
    g.run(0.1)
    check(said(g, "25 m"), "the mark stays behind")
    g.others.a = nil
    g.run(0.1)
    check(not said(g, "25 m"), "a mark on nobody")
    g.run(11.5)
    check(g.lines == bare, "the marks stay")
    fine(g)
end)

test("the marks say which vehicle is broken and which is his", function()
    local g = game({ moves = true, others = { car = car(0, 12), other = car(7, 16) } })
    g.press("G") g.run(0.5)
    g.press("RMB") g.run(0.6)
    check(said(g, "BROKEN"), "it does not say so")
    g.press("E") g.run(1.7)
    check(not said(g, "BROKEN") and said(g, "YOURS"), "nor that it is his")
    fine(g)
end)

-- Blows -----------------------------------------------------------------------------------------

test("a single blow makes him human", function()
    local g = game()
    g.hp = g.hp - 5
    g.run(0.2)
    check(human(g) and H.pieces(g, "mz_") == 0 and said(g, "one hit"), "he is still small")
    check(not g.frozen and g.solid and not g.filmed)
    fine(g)
    -- And he can be small again.
    g.run(12)
    into(g, "MINZU")
    g.run(3)
    check(not human(g), "never again")
    g.hp = g.hp + 5
    g.run(0.3)
    check(not human(g), "getting well is no blow")
end)

test("a wheel that goes over him is a blow; between the wheels, beside them and under a standing car he is safe", function()
    for _, one in ipairs({ { 0.8, 10, true }, { -0.8, 10, true }, { 0, 10, false }, { 1.5, 10, false }, { 0.8, 0, false } }) do
        local g = game({ others = { car = car(one[1], one[2] == 0 and 0 or 14, { heading = math.pi }) } })
        local o = g.others.car
        for _ = 1, 80 do
            o.vel = { 0, -one[2], 0 }
            o.pos[2] = o.pos[2] - one[2] / 30
            g.run(1 / 30)
        end
        check(human(g) == one[3], string.format("%.1f m beside him at %d m/s: human %s", one[1], one[2], tostring(human(g))))
        if one[3] then check(said(g, "wheel"), "it does not say why") end
        fine(g)
    end
end)

test("a leap into deep water makes him human", function()
    local g = game({ boxes = { { -900, -900, -60, 900, 3, 0 }, { -900, 3, -60, 900, 1900, -12 } }, water = { 3, -0.4 } })
    g.hold("W")
    g.run(3)
    check(not human(g), "he walks into it")
    g.press("SPACE")
    g.run(1.5)
    check(human(g) and said(g, "water"), "he swims")
    fine(g)
end)

-- Ends ------------------------------------------------------------------------------------------

test("in a vehicle, limp or getting in he is not held, and comes back afterwards", function()
    for _, state in ipairs({ "riding", "limp", "boarding" }) do
        for _, key in ipairs({ "none", "E", "LMB", "G" }) do
            local g = game({ moves = true, others = { car = car(0, 9), a = person(1, 5) } })
            if key ~= "none" then g.press(key) g.run(0.8) end
            g[state] = true
            g.run(0.3)
            check(not g.frozen, state .. " " .. key .. ": he is held")
            if state == "riding" then check(seen(g, "mz_") == 0, state .. ": his body is in the car") end
            g[state] = nil
            g.run(0.5)
            check(g.frozen and seen(g, "mz_belly") == 1, state .. " " .. key .. ": he does not come back")
            fine(g, state .. " " .. key)
        end
    end
end)

for _, key in ipairs({ "W", "SPACE", "LMB", "RMB", "E", "G" }) do
    test("human again, unloaded or dead in the middle of what " .. key .. " does: free, and nothing stays", function()
        for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
            for _, after in ipairs({ 0.2, 1.7 }) do
                local g = game({ moves = true, others = { a = person(1, 5), car = car(0, 9) } })
                if key == "W" or key == "SPACE" then g.hold(key) else g.press(key) end
                g.run(after)
                if how == "T" then g.press("T", 0.7) g.run(1)
                elseif how == "unload" then g.unload()
                elseif how == "dead" then g.hp = 0 g.run(0.3)
                else g.events["vise.mods.restore_all"]() g.run(0.1) end
                local why = key .. " " .. how .. " " .. after
                check(not g.frozen and g.solid and human(g), why .. ": he is held or hidden")
                check(H.pieces(g, "mz_") == 0, why .. ": " .. H.pieces(g, "mz_") .. " pieces are left")
                check(not g.filmed, why .. ": the camera stays")
                check(g.ignored == false and g.free_of_police == false, why .. ": nobody sees the human")
                check(not g.runs("a"), why .. ": somebody still squirms")
                check((g.others.car.steers or 0) == 0, why .. ": the wheels of the car stay turned")
                fine(g, why)
            end
        end
    end)
end

test("the entrance: the lids open and the lenses come out one after the other", function()
    for _, how in ipairs({ "Long", "Short" }) do
        local g = start({ models = true, bones = "fine", fps = 30, boxes = { GROUND }, stored = { settings = { morph = how } } })
        into(g, "MINZU")
        local first, heard, most, close = nil, nil, 0, 99
        for _ = 1, 400 do
            g.run(1 / 30)
            if g.heard("minzu/enter") > 0 and not first then first = g.time end
            if first then most = math.max(most, seen(g, "mz_lid")) end
            if require("@/change").running() then close = math.min(close, len(sub(g.cam or { 0, 0, 99 }, { g.pos[1], g.pos[2], 0.06 }))) end
            if g.heard("minzu/focus") >= 2 and not heard then heard = g.time break end
        end
        check(first and heard, how .. ": he does not set his lenses")
        near(heard - first, how == "Long" and 0.95 or 0.53, 0.12, how .. ": how long it takes")
        check(most == 2 or most == 1, how .. ": the lids are never shut")
        g.run(1.2)
        check(seen(g, "mz_lid") == 0 and not human(g), how .. ": they stay shut")
        check(H.pieces(g, "mz_plate", true) == 0, how .. ": the shell stays")
        if how == "Long" then near(close, 0.66, 0.12, "how near the picture of him is") check(len(sub(g.cam, g.pos)) < 1.6, "the camera is not near him: " .. len(sub(g.cam, g.pos))) end
        fine(g, how)
    end
end)

for _, fps in ipairs({ 10, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, moves = true, others = { a = person(0, 5, { armed = true }), car = car(2, 12) } })
        g.press("LMB")
        g.run(1.5)
        check(not g.others.a.armed and g.runs("a"), "the tickling")
        g.run(3.2)
        g.others.a.pos = { 40, 0, 1 }
        g.yaw = -math.atan2(2 - g.pos[1], 12 - g.pos[2])
        g.run(0.2)
        g.press("E") g.run(1.7)
        g.hold("W")
        g.run(2)
        check(len(g.others.car.vel) > 9, "the driving: " .. len(g.others.car.vel))
        g.release("W")
        g.press("E")
        g.run(0.3)
        g.press("G")
        g.run(1)
        check(said(g, " m"), "the look round")
        g.hold("W") g.hold("SHIFT")
        g.run(0.8)
        local was = { unpack(g.pos) }
        g.run(1)
        near(len(sub(g.pos, was)), 5, 0.4, "how fast he runs")
        fine(g, fps .. "")
    end)
end

H.finish()
