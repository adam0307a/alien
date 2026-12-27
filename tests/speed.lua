-- CAKIN's powers in the made-up game: running, on water too, slow time, the strike in passing, the dash, the
-- whirlwind; and lib/sprint.luau by itself.
-- Run from the project folder: nvim -l tests/speed.lua

local H = dofile("tests/harness.lua")
local test, check, near, start = H.test, H.check, H.near, H.start
local Gait = require("@/gait")
local ME = "ped-1"
local POWERS = { "ck_trail", "ck_pale", "ck_ghost", "ck_dash", "ck_gust", "ck_glow_gust", "ck_flash", "ck_spark" } -- what only the powers put into the world
local GROUND = { -500, -500, -10, 500, 900, 0 }
local KEYS = { "SHIFT", "LMB", "RMB", "E", "G" }

local function into_cakin(g)
    g.press("T")
    for _ = 1, 10 do
        if g.texts.CAKIN then break end
        g.press("RIGHT")
    end
    g.press("ENTER")
end

-- The player as CAKIN, looking north from the middle of the map. `values`: settings.
local function game(opts, values)
    opts = opts or {}
    if opts.models == nil then opts.models = true end
    if opts.moves == nil then opts.moves = true end
    opts.boxes = opts.boxes or { GROUND }
    opts.bones, opts.fps = opts.bones or "fine", opts.fps or 30
    opts.stored = { settings = vim.tbl_extend("force", { morph = "Off" }, values or {}) }
    local g = start(opts)
    into_cakin(g)
    for _ = 1, 60 do
        g.run(0.25)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false, "no CAKIN")
    for _ = 1, 40 do -- the lights come after him
        if g.logged("CAKIN's lights ready") then break end
        g.run(0.25)
    end
    check(g.logged("CAKIN's lights ready"), "his lights do not come")
    g.shaken, g.puffs, g.shocks = {}, {}, {}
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
    local line = g.logged(" failed: ") or g.logged("cakin.") or g.logged("cakin_powers")
    check(line == nil, (why or "") .. ": " .. tostring(line))
end
local function untouched(o) return o.hp == 200 and not o.limp and Gait.len(o.vel) == 0 end
local function proof(g) return (g.proofs[ME] or 0) % 2 == 1 end
local function speeds(g, seconds, fps)
    local last, most, all = { g.pos[1], g.pos[2], g.pos[3] }, 0, {}
    g.run(seconds, function()
        local v = flat(g.pos, last) * (fps or 30)
        most = math.max(most, v)
        table.insert(all, v)
        last = { g.pos[1], g.pos[2], g.pos[3] }
    end)
    return most, all
end

-- He stands there as if nothing had been.
local function quiet(g, why)
    fine(g, why)
    check(lights(g) == 0, why .. ": " .. lights(g) .. " lights are left")
    check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
    check(not g.frozen and g.solid and not proof(g), why .. ": he is held, or proof against bullets")
    check((g.scale or 1) == 1, why .. ": the world still creeps")
    local asked = g.calls["PED::GET_PED_NEARBY_PEDS"]
    g.run(1)
    check(g.calls["PED::GET_PED_NEARBY_PEDS"] == asked, why .. ": he still looks who is there")
end

-- lib/sprint.luau by itself ---------------------------------------------------------------------

local function sprint() return require("@/sprint") end
-- `wet`: { from y, level }: water there.
local function ground(boxes, wet)
    local cast = H.world(boxes)
    return function(a, b)
        local p, n = cast(a, b)
        if wet and b[2] > wet[1] and a[3] - b[3] > 0.1 and a[3] > wet[2] and wet[2] > (p and p[3] or b[3]) then return { b[1], b[2], wet[2] }, { 0, 0, 1 }, true end
        return p, n
    end
end
local NORTH, EAST, SOUTH = { 0, 1, 0 }, { 1, 0, 0 }, { 0, -1, 0 }

test("sprint: fast in a moment, never faster than asked, and he stops soon", function()
    start()
    for _, fps in ipairs({ 12, 25, 120 }) do
        local ray, dt = ground({ GROUND }), 1 / fps
        local s = sprint().new(ray, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
        local t = 0
        while s.speed < 59.9 and t < 5 do
            check(sprint().step(s, ray, NORTH, 60, dt) == "run", "he does not run")
            t = t + dt
        end
        check(t > 0.9 and t < 1.6, fps .. ": " .. t .. " s to the top")
        local y = s.at[2]
        for _ = 1, fps do sprint().step(s, ray, NORTH, 60, dt) end
        near(s.at[2] - y, 60, 0.2, fps .. ": metres in a second")
        local n, from = 0, s.at[2]
        repeat n = n + 1 until sprint().step(s, ray, nil, 60, dt) == "stop" or n > 500
        check(n * dt > 0.5 and n * dt < 1.1 and s.at[2] - from < 40, fps .. ": he stops after " .. n * dt .. " s")
        check(s.brake > 0.5 or fps == 12, "it is not seen that he brakes")
        near(s.at[3], 0, 1e-6, "he leaves the ground")
    end
end)

test("sprint: he turns on the spot when slow, in a bow when fast, and brakes to go back", function()
    start()
    local ray, dt = ground({ GROUND }), 1 / 30
    local slow = sprint().new(ray, { 0, 0, 0 }, { 0, 5, 0 }, NORTH)
    for _ = 1, 9 do sprint().step(slow, ray, EAST, 6, dt) end
    check(slow.way[1] > 0.98, "slow, he does not turn")
    local s = sprint().new(ray, { 0, 0, 0 }, { 0, 60, 0 }, NORTH)
    for _ = 1, 6 do sprint().step(s, ray, EAST, 60, dt) end
    check(s.way[1] > 0.2 and s.way[1] < 0.8 and s.speed > 55, "fast, he turns at once: " .. s.way[1])
    for _ = 1, 30 do sprint().step(s, ray, EAST, 60, dt) end
    check(s.way[1] > 0.99, "he does not get round")
    local b, least = sprint().new(ray, { 0, 0, 0 }, { 0, 60, 0 }, NORTH), 99
    for _ = 1, 60 do
        sprint().step(b, ray, SOUTH, 60, dt)
        least = math.min(least, b.speed)
    end
    check(least < 30 and b.way[2] < -0.95 and b.speed > 50 and b.at[1] < 15 and b.at[2] < -40, "he goes back in a wide bow")
end)

test("sprint: head on into a wall is a crash, along it he slides, and he is never inside", function()
    start()
    local ray, dt = ground({ GROUND, { -50, 40, 0, 50, 45, 8 } }), 1 / 30
    local s = sprint().new(ray, { 0, 0, 0 }, { 0, 60, 0 }, NORTH)
    local got
    for _ = 1, 40 do
        got = sprint().step(s, ray, NORTH, 60, dt)
        check(s.at[2] < 39.95, "he is in the wall")
        if got ~= "run" then break end
    end
    check(got == "crash" and s.at[2] > 38, tostring(got) .. " at " .. s.at[2])
    -- Slowly he just stands there.
    local w = sprint().new(ray, { 0, 38, 0 }, { 0, 6, 0 }, NORTH)
    for _ = 1, 20 do check(sprint().step(w, ray, NORTH, 6, dt) ~= "crash", "he crashes at a walk") end
    -- At an angle he goes on along it.
    local a = sprint().new(ray, { -40, 30, 0 }, { 50, 20, 0 }, NORTH)
    local way = Gait.norm({ 1, 0.4, 0 })
    for _ = 1, 30 do
        got = sprint().step(a, ray, way, 60, dt)
        check(got == "run" and a.at[2] < 39.95, tostring(got))
    end
    check(a.at[1] > -5, "he does not get along the wall: " .. a.at[1])
end)

test("sprint: up a kerb without a jolt, over an edge he flies and runs on", function()
    start()
    local ray, dt = ground({ { -50, -50, -10, 50, 20, 0 }, { -50, 20, -10, 50, 60, 0.3 }, { -50, 60, -10, 50, 400, -4 } }), 1 / 30
    local s = sprint().new(ray, { 0, 0, 0 }, { 0, 40, 0 }, NORTH)
    local last, jump, air, land = 0, 0, 0, nil
    for _ = 1, 120 do
        local state = sprint().step(s, ray, NORTH, 40, dt)
        local high = s.at[3] + s.lift
        if s.at[2] < 58 then jump = math.max(jump, math.abs(high - last)) end
        last = high
        if state == "air" then air = air + 1 end
        if state == "land" then land = s.at[2] end
        check(state ~= "crash" and state ~= "lost" and state ~= "stop", state)
    end
    check(jump < 0.15, "he jumps up by " .. jump)
    check(air > 15 and land and land > 85, "he does not fly: " .. air .. " " .. tostring(land))
    near(s.at[3], -4, 0.01, "he is not down")
    check(s.speed > 38 and s.fell > 5, "he loses his speed in the air: " .. s.speed)
end)

test("sprint: water carries him while he is fast", function()
    start()
    local ray, dt = ground({ { -50, -50, -10, 50, 20, 0 }, { -50, 20, -20, 50, 900, -8 } }, { 20, -0.4 }), 1 / 30
    local s = sprint().new(ray, { 0, 0, 0 }, { 0, 50, 0 }, NORTH)
    for _ = 1, 60 do
        check(sprint().step(s, ray, NORTH, 50, dt) == "run", "he does not run on")
    end
    check(s.wet and s.at[2] > 90, "he is not on the water")
    near(s.at[3], -0.4, 0.01, "how deep")
    local n, state = 0, nil
    repeat n, state = n + 1, sprint().step(s, ray, nil, 50, dt) until state == "stop" or n > 100
    check(state == "stop" and s.speed > 8 and s.speed < sprint().FLOATS, "he goes under at " .. s.speed)
end)

test("sprint: a dash is as long as it was asked for, ends at a wall, and works in the air", function()
    start()
    for _, fps in ipairs({ 10, 25, 144 }) do
        local ray, dt = ground({ GROUND, { -50, 40, 0, 50, 45, 8 } }), 1 / fps
        local s = sprint().new(ray, { 0, 0, 0 }, { 0, 0, 0 }, NORTH)
        sprint().burst(s, NORTH, 10)
        local n = 0
        while s.burst and n < 100 do sprint().step(s, ray, nil, 6, dt) n = n + 1 end
        near(s.at[2], 10, 0.1, fps .. ": metres")
        check(n * dt < 0.13 + dt, fps .. ": it takes " .. n * dt)
        check(s.speed < 1, "he comes out of it with " .. s.speed)
        -- On the run he keeps his speed.
        s = sprint().new(ray, { 0, 0, 0 }, { 30, 0, 0 }, NORTH)
        sprint().burst(s, NORTH, 10)
        while s.burst do sprint().step(s, ray, NORTH, 60, dt) end
        near(s.speed, 30, 0.1, "the speed he had")
        check(s.way[2] > 0.99, "he does not go where he dashed")
        s = sprint().new(ray, { 0, 35, 0 }, { 0, 0, 0 }, NORTH)
        sprint().burst(s, NORTH, 10)
        for _ = 1, 30 do if s.burst then sprint().step(s, ray, nil, 6, dt) end end
        check(s.burst == nil and s.at[2] < 39.95 and s.at[2] > 38.5, fps .. ": at the wall he is at " .. s.at[2])
        local f = sprint().fly({ 0, 0, 20 }, { 0, 0, -5 }, NORTH)
        sprint().burst(f, NORTH, 10)
        n = 0
        while f.burst and n < 100 do check(sprint().step(f, ray, nil, 6, dt) == "air", "not in the air") n = n + 1 end
        near(f.at[2], 10, 0.1, fps .. ": metres in the air")
        near(f.at[3], 20, 0.01, "he falls in a dash")
        f = sprint().fly({ 0, 35, 4 }, { 0, 0, 0 }, NORTH)
        sprint().burst(f, NORTH, 10)
        for _ = 1, 40 do if f.burst then sprint().step(f, ray, nil, 6, dt) end end
        check(f.at[2] < 39.95, fps .. ": in the air he goes into the wall")
        local state, k = nil, 0
        repeat state, k = sprint().step(f, ray, nil, 6, dt), k + 1 until state == "land" or k > 400
        check(state == "land", "he never lands")
    end
end)

-- lib/racer.luau by itself ----------------------------------------------------------------------

local SHAPE = { legs = 1.15, hips = 0, thigh = 0.53, blade = 0.645, back = 0.60, stoop = 0.5, shoulder = { 0.165, 0, -0.05 }, upper = 0.335, fore = 0.33 }
-- A human who stands, or lies on the back.
local function bones(lies)
    local b = { pelvis = { 0, 0, 0.95 }, neck = { 0, 0.02, 1.48 }, head = { 0, 0.05, 1.6 }, head_up = { 0, 0, 1 }, head_ahead = { 0, 1, 0 } }
    for n, x in pairs({ L = -1, R = 1 }) do
        b["shoulder" .. n], b["elbow" .. n], b["wrist" .. n] = { x * 0.18, 0, 1.43 }, { x * 0.24, 0, 1.13 }, { x * 0.26, 0.08, 0.87 }
        b["first" .. n], b["last" .. n] = { x * 0.26, 0.13, 0.79 }, { x * 0.26, 0.06, 0.79 }
        b["hip" .. n], b["knee" .. n], b["ankle" .. n], b["toe" .. n] = { x * 0.09, 0, 0.9 }, { x * 0.1, 0.02, 0.5 }, { x * 0.1, 0, 0.1 }, { x * 0.1, 0.13, 0.035 }
    end
    if lies then
        for name, at in pairs(b) do if not name:find("head_") then b[name] = { at[1], at[3] - 0.95, 0.15 - at[2] } end end
        b.head_up, b.head_ahead = { 0, 1, 0 }, { 0, 0, 1 }
    end
    return b
end
local function whole(p, why)
    local function apart(a, b, far) near(Gait.len(Gait.sub(p[a], p[b])), far, 1e-4, why .. ": from " .. a .. " to " .. b) end
    apart("pelvis", "neck", 0.60)
    for _, n in ipairs({ "L", "R" }) do
        apart("hip" .. n, "knee" .. n, 0.53)
        apart("knee" .. n, "ankle" .. n, 0.645)
        apart("shoulder" .. n, "elbow" .. n, 0.335)
        apart("elbow" .. n, "wrist" .. n, 0.33)
    end
    for name, at in pairs(p) do for k = 1, 3 do check(at[k] == at[k], why .. ": " .. name .. " is nowhere") end end
end
local function posed(state, seconds, lies, shiver)
    local r, p = require("@/racer").new(SHAPE), nil
    r.reset()
    if shiver then r.shiver(shiver) end
    for _ = 1, math.max(1, (seconds or 1) * 30) do
        r.run(state)
        p = r.pose(bones(lies), { 0, 0, 0 }, 1 / 30)
    end
    return p, r
end
local function running(more) return vim.tbl_extend("force", { feet = { 0, 0, 0 }, way = { 0, 1, 0 }, speed = 60, phase = 0, brake = 0, air = false, strike = 0 }, more or {}) end

test("racer: he stands on his blades, leaning ahead, knees in front, and looks ahead", function()
    start()
    local p = posed(nil)
    whole(p, "standing")
    for _, n in ipairs({ "L", "R" }) do
        near(p["ankle" .. n][3], 0, 0.02, "a blade is not on the ground")
        check(p["knee" .. n][2] > p["ankle" .. n][2] + 0.05, "a knee is not in front")
    end
    check(p.neck[2] > p.pelvis[2] + 0.2, "he does not lean")
    check(p.neck[3] > 1.3 and p.neck[3] < 1.75, "he is " .. p.neck[3] .. " high")
    local low = bones() -- a foot that hangs over a kerb
    low.ankleL[3], low.toeL[3] = -0.10, -0.17
    check(require("@/racer").new(SHAPE).pose(low, { 0, 0, 0 }, 1 / 30).ankleL[3] > -0.02, "a blade is in the ground")
    local lying = posed(nil, 1, true)
    for name, at in pairs(lying) do if not name:find("head_") then check(at[3] > -0.02 and at[3] < 0.75, "lying, " .. name .. " is at " .. at[3]) end end
end)

test("racer: running his bones keep their length, one blade after the other is on the ground, none is in it", function()
    start()
    for _, speed in ipairs({ 6, 20, 60 }) do
        local down, up, ahead, behind = { L = 9, R = 9 }, { L = 0, R = 0 }, 0, 0
        for k = 0, 23 do
            local p = posed(running({ phase = k / 24, speed = speed }))
            whole(p, speed .. " at " .. k)
            for _, n in ipairs({ "L", "R" }) do
                local at = p["ankle" .. n]
                down[n], up[n] = math.min(down[n], at[3]), math.max(up[n], at[3])
                ahead, behind = math.max(ahead, at[2]), math.min(behind, at[2])
            end
            check(math.min(p.ankleL[3], p.ankleR[3]) < 0.12, "both are in the air")
        end
        for _, n in ipairs({ "L", "R" }) do check(down[n] > -0.03 and down[n] < 0.05 and up[n] > 0.2, speed .. ": a blade goes from " .. down[n] .. " to " .. up[n]) end
        check(ahead > 0.3 and behind < -0.3, "his steps are short")
    end
    local slow, fast = posed(running({ speed = 6 })), posed(running())
    check(fast.neck[3] < slow.neck[3] - 0.1 and fast.neck[2] - fast.pelvis[2] > 0.45, "fast he does not lie in the wind")
    check(fast.head_ahead[2] > 0.9, "he looks at the ground")
    check(fast.wristL[2] < fast.shoulderL[2] - 0.4 and fast.wristR[2] < fast.shoulderR[2] - 0.4, "his arms do not lie back")
end)

test("racer: he goes where he is told to be, not where the human's bones are; an arm strikes; he brakes and flies", function()
    start()
    local p = posed(running({ feet = { 10, 20, 3 }, way = { 1, 0, 0 } }))
    whole(p, "elsewhere")
    check(math.abs(p.pelvis[2] - 20) < 0.3 and math.abs(p.pelvis[1] - 10) < 0.5 and p.pelvis[3] > 3.7 and p.neck[1] > p.pelvis[1] + 0.4, "he is somewhere else")
    local hit = posed(running({ strike = 1 }))
    whole(hit, "strike")
    check(hit.wristR[2] > hit.shoulderR[2] + 0.25 and hit.wristR[1] > 0.4, "the right arm is not out")
    check(hit.wristL[2] < hit.shoulderL[2], "the left arm is out too")
    local left = posed(running({ strike = -1 }))
    check(left.wristL[2] > left.shoulderL[2] + 0.25, "the left arm is not out")
    local stops = posed(running({ brake = 1 }))
    whole(stops, "brakes")
    check(stops.neck[2] < stops.pelvis[2] + 0.15 and stops.ankleL[2] > 0.2 and stops.ankleR[2] > 0.2, "he does not lean back")
    local flies = posed(running({ air = true }))
    whole(flies, "flies")
    check(flies.ankleL[3] > 0.3 and flies.ankleR[3] > 0.3, "his blades hang down")
    -- Back to standing, without a jolt.
    local ran, r = posed(running())
    local last, most = ran.neck, 0
    for _ = 1, 60 do
        r.run(nil)
        local q = r.pose(bones(), { 0, 0, 0 }, 1 / 30)
        whole(q, "goes over")
        most = math.max(most, Gait.len(Gait.sub(q.neck, last)))
        last = q.neck
    end
    check(most < 0.16 and math.abs(last[1]) < 0.02, "he jumps by " .. most)
    local a, b = posed(nil, 1, false, 0.03), posed(nil, 1)
    check(Gait.len(Gait.sub(a.pelvis, b.pelvis)) > 0.001 and Gait.len(Gait.sub(a.pelvis, b.pelvis)) < 0.05, "he does not tremble")
end)

-- Running ---------------------------------------------------------------------------------------

test("Shift and a way: sixty metres a second, his blades go, lines stay behind him; then he walks again", function()
    local g = game()
    g.hold("W")
    g.run(0.5)
    check(not g.frozen and lights(g) == 0, "he is carried although he only walks")
    g.hold("SHIFT")
    local most, all = speeds(g, 2.5)
    near(most, 60, 0.7, "his speed")
    for i = 4, #all do check(all[i] < all[i - 1] + 3, "he jumps ahead: " .. all[i - 1] .. " " .. all[i]) end
    near(g.pos[3], 1, 0.02, "he is not on the ground")
    check(g.frozen, "the game moves him too")
    check(g.heard("cakin/step") >= 5 and g.heard("cakin/start") == 1 and g.heard("cakin/run") >= 1, "it is not heard")
    -- The lines: behind him, not in front, on both sides, near his way.
    check(seen(g, "ck_trail") >= 3 and seen(g, "ck_pale") >= 3, "no lines: " .. seen(g, "ck_trail"))
    for _, p in ipairs(places(g, "ck_trail")) do check(p[2] < g.pos[2] and p[2] > g.pos[2] - 32 and math.abs(p[1] - g.pos[1]) < 0.4, "a line is not behind him") end
    -- They begin at his body as it is drawn, not a frame before or behind it.
    local first, body = -math.huge, places(g, "ck_hips")[1]
    for _, p in ipairs(places(g, "ck_trail")) do first = math.max(first, p[2] + 2.85 / 2) end
    check(body and first < body[2] + 0.4 and first > body[2] - 1.2, "the lines begin " .. first - (body and body[2] or 0) .. " m ahead of him")
    for _, p in ipairs(places(g, "ck_head")) do near(flat(p, g.pos), 0, 3, "his head is somewhere else") end
    -- He lies in the wind, his arms behind him.
    local hips = places(g, "ck_hips")[1]
    check(places(g, "ck_head")[1][2] > hips[2] + 0.55 and places(g, "ck_hand_l")[1][2] < hips[2], "he runs like a human")
    for h, o in pairs(g.objects) do
        if g.visible[h] and o.model == "ck_head" then near(o.rot[1], -0.1, 0.03, "his head does not look where he runs") end
    end
    g.release("SHIFT")
    g.run(1.5)
    check(not g.frozen, "he is still carried when he walks")
    for _, one in pairs(g.playing) do check(one.name ~= "cakin/run" or one.ends <= g.time, "the wind is still heard when he walks") end
    near(speeds(g, 0.5), 5, 0.1, "he does not walk by himself")
    g.release("W")
    g.run(1.5)
    quiet(g, "after a run")
end)

test("the keys that are let go stop him within a second, and he stands where he stopped", function()
    local g = game()
    g.hold("W") g.hold("SHIFT")
    g.run(2)
    g.release("W")
    g.run(1.2)
    check(not g.frozen and Gait.len(g.vel) < 0.1, "he goes on")
    check(g.heard("cakin/skid") >= 1, "it is not heard that he brakes")
    g.release("SHIFT")
    g.run(1)
    quiet(g, "after stopping")
    -- Shift alone does nothing.
    g.hold("SHIFT")
    g.run(1)
    check(not g.frozen, "Shift alone holds him")
end)

test("the arrows run as well as WASD", function()
    local g = game({ arrows = true })
    g.hold("UP") g.hold("SHIFT")
    near(speeds(g, 2), 60, 0.7, "his speed")
    check(g.pos[2] > 40 and math.abs(g.pos[1]) < 0.5, "he does not go north")
    fine(g, "arrows")
end)

test("he runs where the camera looks, and turns with it", function()
    local g = game()
    g.yaw = -math.pi / 2 -- east
    g.hold("W") g.hold("SHIFT")
    g.run(1.5)
    check(g.pos[1] > 30 and math.abs(g.pos[2]) < 3, "he does not go east")
    g.yaw = 0
    local x = g.pos[1]
    g.run(1.5)
    check(g.pos[2] > 40, "he does not turn north")
    check(g.pos[1] < x + 60, "the bow is too wide")
    fine(g, "turning")
end)

test("over water he runs while he is fast, with spray; when he stops the water has him", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 20, 0 }, { -500, 20, -30, 500, 900, -9 } }, water = { 20, -0.5 } })
    g.hold("W") g.hold("SHIFT")
    local lowest = 9
    g.run(3, function() if g.pos[2] > 25 then lowest = math.min(lowest, g.pos[3]) end end)
    check(g.pos[2] > 100 and lowest > 0.45, "he goes under: " .. lowest .. " at " .. g.pos[2])
    check(g.heard("cakin/splash") >= 3, "it is not heard")
    g.release("W")
    g.run(1.5)
    check(not g.frozen, "he stands on the water")
    fine(g, "water")
end)

-- Land to y = 20, then deep water, half a metre lower than the land; `far`: land again from there on.
local function sea(far, more)
    local boxes = { { -500, -500, -10, 500, 20, 0 }, { -500, 20, -30, 500, far or 900, -9 } }
    if far then table.insert(boxes, { -500, far, -30, 500, 900, 0 }) end
    return game(vim.tbl_extend("force", { boxes = boxes, water = { 20, -0.5 }, swims_from = 0.9 }, more or {}))
end
-- He is put into it, with his head out of it.
local function swims(g, x, y) g.pos, g.vel = { x or 0, y or 40, -0.7 }, { 0, 0, 0 } end

test("over water he goes without Shift too, and on over land as ever", function()
    local g = sea(60, { gravity = true })
    g.pos = { 0, 15, 1 }
    g.hold("W")
    local lowest, wet = 9, 0
    g.run(3, function()
        if g.pos[2] < 24 or g.pos[2] > 58 then return end
        lowest, wet = math.min(lowest, g.pos[3]), wet + 1
        check(g.frozen, "the water has him at " .. g.pos[2])
    end)
    check(wet > 20 and lowest > 0.3, "he goes under: " .. lowest .. ", " .. wet .. " frames")
    check(g.heard("cakin/splash") >= 3, "it is not heard")
    g.run(3)
    check(g.pos[2] > 62 and not g.frozen, "he is still carried on land, at " .. g.pos[2])
    near(g.pos[3], 1, 0.05, "how high he stands")
    g.release("W")
    g.run(1)
    quiet(g, "on the other side")
    -- And when he stops as soon as he is out of it: on the ground, not in it.
    for _, y in ipairs({ 60, 60.3, 60.8, 61.5 }) do
        g = sea(60)
        swims(g, 0, 50)
        g.hold("W")
        for _ = 1, 90 do
            g.run(1 / 30)
            if g.pos[2] >= y then break end
        end
        g.release("W")
        g.run(1)
        check(not g.frozen and g.pos[2] > 60, "he is still carried")
        near(g.pos[3], 1, 0.04, "how high he stands after stopping at " .. y)
    end
end)

test("out of the water he comes up onto it when he wants to go, and goes under when he stands", function()
    local g = sea()
    swims(g)
    g.run(0.5)
    check(not g.frozen, "he is carried although he does not go anywhere")
    g.press("E")
    g.run(0.4)
    check(not g.frozen and g.heard("cakin/dash") == 0, "he dashes under water")
    swims(g)
    g.hold("W")
    local last, most, held = g.pos[3], 0, false
    g.run(1, function()
        most, last = math.max(most, math.abs(g.pos[3] - last)), g.pos[3]
        check(g.frozen or not held, "the water has him again")
        held = held or g.frozen
    end)
    check(g.frozen, "he swims on")
    near(g.pos[3], 0.5, 0.05, "how high he is")
    check(most < 0.6, "he jumps up by " .. most .. " m")
    near(speeds(g, 1), 9, 0.3, "his speed")
    g.hold("SHIFT")
    near(speeds(g, 2), 60, 0.7, "his speed with Shift")
    g.release("SHIFT")
    g.run(2)
    near(speeds(g, 0.5), 9, 0.3, "his speed after it")
    check(g.frozen, "he goes under when he gets slower")
    g.release("W")
    g.run(1)
    check(not g.frozen, "he stands on the water")
    fine(g, "up and down")
end)

test("from one key to the next he does not go under", function()
    local g = sea()
    swims(g)
    g.hold("W")
    g.run(1)
    for _, k in ipairs({ "D", "S", "A", "W" }) do
        for _, other in ipairs({ "W", "D", "S", "A" }) do g.release(other) end
        g.run(0.15, function() check(g.frozen, "he goes under before " .. k) end)
        g.hold(k)
        g.run(0.6, function() check(g.frozen, "he goes under with " .. k) end)
    end
    fine(g, "the keys")
end)

test("at a wall in the water he stays on top of it, and does not go under and come up by turns", function()
    for _, yaw in ipairs({ 0, 0.15, 0.6, 1.2 }) do
        local g = sea(nil, { boxes = { { -500, -500, -30, 500, 900, -9 }, { -500, 50, -30, 500, 52, 6 } }, water = { -900, -0.5 } })
        swims(g)
        g.yaw = yaw
        g.hold("W")
        g.run(0.3)
        g.run(4, function() check(g.frozen, "the water has him at the wall, looking " .. yaw .. " aside, at " .. g.pos[2]) end)
        check(g.pos[2] < 50, "he is in the wall")
        near(g.pos[3], 0.5, 0.05, "how high he is")
        g.release("W")
        g.run(1)
        check(not g.frozen, "he stands on the water")
        fine(g, "the wall")
    end
end)

test("in a puddle, under a deck, in a boat and far down he does not get up onto the water", function()
    local g = game({ water = { -900, 0.3 } })
    g.hold("W")
    g.run(1)
    check(not g.frozen, "he is carried through a puddle")
    g = sea(nil, { boxes = { { -500, -500, -30, 500, 900, -9 }, { -20, 30, 0.4, 20, 60, 1 } }, water = { -900, -0.5 } })
    swims(g)
    g.hold("W")
    g.run(0.3)
    check(not g.frozen, "he is in the deck")
    g = sea()
    g.pos, g.vel = { 0, 40, -4 }, { 0, 0, 0 }
    g.hold("W")
    g.run(0.3)
    check(not g.frozen, "he comes up from far down")
    g = sea(nil, { cars = { { -2, 36, -2.2, 2, 44, -1.7 } } })
    swims(g)
    g.hold("W")
    g.run(0.1)
    check(not g.frozen, "he leaves the boat")
    fine(g, "the boat")
end)

test("on the water he dashes and slows time, too", function()
    local g = sea()
    swims(g)
    g.hold("W")
    g.run(0.5)
    local y = g.pos[2]
    g.press("E")
    g.run(0.4)
    check(g.pos[2] > y + 10 and g.frozen, "no dash: " .. g.pos[2] - y)
    near(g.pos[3], 0.5, 0.05, "how high he is")
    fine(g, "the dash")
end)

test("a wall stops him with a crash; he is on this side of it and free", function()
    local g = game({ boxes = { GROUND, { -50, 80, 0, 50, 85, 9 } } })
    g.hold("W") g.hold("SHIFT")
    local free, there = nil, 0 -- how many frames he is at the wall before he is let go
    g.run(2.2, function()
        check(g.pos[2] < 79.9, "he is in the wall")
        if g.pos[2] > 79.4 and free == nil then
            there = there + 1
            if not g.frozen then free = there end
        end
    end)
    check(free and free <= 2, "the crash does not end his run: " .. tostring(free))
    check(g.heard("cakin/crash") == 1 and #g.shaken > 0, "no crash")
    check(g.hp == 200 or g.hp == nil or g.hp > 0, "it kills him")
    g.release("W") g.release("SHIFT")
    g.run(1.5)
    quiet(g, "after a crash")
end)

test("off a roof he flies on and lands on his feet", function()
    local g = game({ gravity = false, boxes = { { -50, -500, -10, 50, 30, 0 }, { -500, 30, -30, 500, 900, -12 } } })
    g.hold("W") g.hold("SHIFT")
    local far, low = 0, 9
    g.run(4, function()
        if g.pos[3] < 0.5 and g.pos[3] > -10.5 then far = math.max(far, g.pos[2]) end
        low = math.min(low, g.pos[3])
    end)
    near(low, -11, 0.05, "he does not land")
    check(far > 50, "he drops like a stone: " .. far)
    check(g.frozen and not g.limp, "he does not run on")
    fine(g, "roof")
end)

test("no bullet finds him while he is fast; slow or standing it does", function()
    local g = game()
    check(g.shot("x", 10), "standing nothing hurts him")
    g.hold("W") g.hold("SHIFT")
    g.run(1.5)
    check(not g.shot("x", 10), "running he is hit")
    g.release("W") g.release("SHIFT")
    g.run(1.5)
    check(g.shot("x", 10), "afterwards nothing hurts him")
    local steps = g.heard("cakin/step")
    g.hold("W")
    g.run(1)
    check(g.shot("x", 10), "walking nothing hurts him")
    check(g.heard("cakin/step") > steps, "his steps are not heard")
    g.hold("RMB")
    g.run(1.5)
    check(g.shot("x", 10), "at eleven metres a second nothing hurts him")
    g.release("RMB")
    g.run(0.3)
    -- The game may forget it: it is told again.
    g.hold("SHIFT")
    g.run(1.5)
    g.proofs[ME] = 0
    g.run(0.7)
    check(proof(g), "it is told only once")
end)

test("the picture comes from a camera of its own while he runs, further off and wider, and is given back", function()
    local g = game()
    check(not g.filmed, "standing there is a camera")
    g.hold("W") g.hold("SHIFT")
    g.run(0.7)
    check(g.filmed, "no camera")
    local before = g.cam_fov
    g.run(1.8)
    check(g.cam_fov > before + 5 and g.cam_fov < 75, "it is not wider: " .. g.cam_fov)
    local d = g.pos[2] - g.cam[2]
    check(d > 4 and d < 12, "it is " .. d .. " m behind him")
    g.release("W") g.release("SHIFT")
    g.run(1.5)
    check(not g.filmed, "it stays")
end)

test("the energy: running uses it up, and then he walks", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 4000, 0 } } }, { energy = true }) -- so far that he does not come to the end of the map
    g.hold("W") g.hold("SHIFT")
    g.run(16)
    near(speeds(g, 0.3), 60, 0.7, "after 16 s")
    g.run(5.5)
    check(speeds(g, 0.3) < 10, "he never gets tired")
    fine(g, "energy")
end)

-- The strike ------------------------------------------------------------------------------------

local function run_past(speed_seconds, x, more, values)
    local g = game({ others = { a = person(300, 300), far = person(300, 340) } }, values)
    g.hold("W") g.hold("SHIFT")
    g.run(speed_seconds)
    local v = speeds(g, 0.1)
    g.others.a.pos = { g.pos[1] + x, g.pos[2] + v * 0.45, 1 }
    for k, o in pairs(more or {}) do g.others[k] = o end
    g.run(0.3)
    g.hold("LMB")
    g.run(0.6)
    g.release("LMB")
    return g, v
end

test("the strike in passing: the faster the harder, and only whoever is near his way", function()
    local slow, v1 = run_past(0.35, 0.9)
    local fast, v2 = run_past(2.5, 0.9)
    check(v1 < 30 and v2 > 58, v1 .. " " .. v2)
    local a, b = slow.others.a, fast.others.a
    check(a.hp < 200 and a.hp > 0, "slowly: " .. a.hp)
    check(b.hp <= 0, "fast: " .. b.hp)
    check(b.pos[2] - a.pos[2] > 5, "fast does not throw further")
    check(fast.heard("cakin/hit") == 1 and #fast.shaken > 0, "it is not heard once")
    check(untouched(fast.others.far), "somebody else is hit")
    local by = run_past(2.5, 3.6)
    check(untouched(by.others.a), "he hits somebody 3.6 m away")
    fine(fast, "strike")
end)

test("without the key he runs past without a scratch", function()
    local g = game({ others = { a = person(0.8, 60) } })
    g.hold("W") g.hold("SHIFT")
    g.run(2.5)
    check(g.pos[2] > 70 and untouched(g.others.a), "he hits by himself")
end)

test("a strike finds whoever he passes between two frames, too", function()
    for k = 0, 3 do
        local g = game({ fps = 15, others = { a = person(300, 300) } })
        g.hold("W") g.hold("SHIFT")
        g.run(2)
        g.others.a.pos = { g.pos[1] + 1.5, g.pos[2] + 10 + k, 1 }
        g.press("LMB")
        g.run(0.6)
        check(g.others.a.hp < 60, k .. ": he goes past them")
    end
end)

test("a car beside his way is thrown and dented, once for a strike", function()
    local g = game({ others = { c = car(300, 300) } })
    g.hold("W") g.hold("SHIFT")
    g.run(2)
    local c = g.others.c
    c.pos = { g.pos[1] + 2.4, g.pos[2] + 27, 0.7 }
    local y, whole = c.pos[2], c.hp
    g.run(0.3)
    g.press("LMB")
    g.run(0.5)
    check(g.heard("cakin/clang") == 1 and g.calls["VEHICLE::SET_VEHICLE_DAMAGE"] == nil, "heard " .. g.heard("cakin/clang"))
    check(c.pos[2] > y + 4, "it stands")
    check(whole == nil or c.hp < whole, "it is as good as new")
    fine(g, "car")
end)

test("he runs over a car and into a lorry, but with his arm out he goes on and it flies", function()
    local top = 0
    local g = game({ cars = { { -1, 78.4, 0, 1, 81.6, 1.5 } } })
    g.hold("W") g.hold("SHIFT")
    g.run(2.4, function() top = math.max(top, g.pos[3]) end)
    check(g.heard("cakin/crash") == 0 and g.pos[2] > 90 and top > 1.5 and top < 2.6, "not over the car: " .. top)
    local box = { { -1.3, 78, 0, 1.3, 84, 3.2 } }
    g = game({ cars = box })
    local inside = false -- afterwards he runs round it
    g.hold("W") g.hold("SHIFT")
    g.run(2.4, function() inside = inside or math.abs(g.pos[1]) < 1.3 and g.pos[2] > 78 and g.pos[2] < 84 end)
    check(g.heard("cakin/crash") == 1 and not inside, "the lorry is not in his way")
    g = game({ cars = box, others = { c = car(0, 80) } })
    g.hold("W") g.hold("SHIFT") g.hold("LMB")
    g.run(2.4)
    check(g.heard("cakin/crash") == 0 and g.pos[2] > 90, "he stops at it: " .. g.pos[2])
    check(g.others.c.pos[2] > 85, "it does not fly")
    fine(g, "head on")
end)

test("standing he is with whoever stands in front of him at once; the one behind is left alone", function()
    for _, y in ipairs({ 1.5, 3, 5 }) do
        local g = game({ others = { a = person(0.4, y), back = person(0, -2.5) } })
        g.press("LMB")
        g.run(0.5)
        check(g.others.a.hp < 150 and g.others.a.limp, y .. ": he is not hit: " .. g.others.a.hp)
        check(g.pos[2] <= y and g.pos[2] > y - 2, y .. ": he stands at " .. g.pos[2])
        check(untouched(g.others.back), "the one behind is hit")
        g.run(2)
        quiet(g, "after a strike at " .. y)
    end
    -- Somebody not straight ahead: he turns to them.
    local aside = game({ others = { a = person(2, 4.5) } })
    aside.press("LMB")
    aside.run(0.5)
    check(aside.others.a.hp < 150 and aside.pos[1] > 0.8, "he goes past them: " .. aside.pos[1])
    -- Nobody there: a step, and the air is hit. He is not let go before his arm is back.
    local g = game()
    g.press("LMB")
    g.run(0.2)
    check(g.frozen, "he is let go in the middle of the blow")
    g.run(0.8)
    check(g.pos[2] > 1 and g.pos[2] < 2.2 and g.heard("cakin/strike") == 1 and g.heard("cakin/hit") == 0, "in the empty air: " .. g.pos[2])
    quiet(g, "after the air")
end)

-- Slow time -------------------------------------------------------------------------------------

test("slow time: the world creeps while the key is down, and he goes on as ever", function()
    for _, world_time in ipairs({ false, true }) do
        local g = game({ world_time = world_time })
        g.hold("RMB")
        g.run(0.3)
        check(g.scale and g.scale < 0.4 and g.scale >= 0.05, "the world does not creep: " .. tostring(g.scale))
        check(g.runs(ME) and g.clips[ME].name == "ck_slow" and g.clips[ME].upper, "no clip")
        g.hold("W")
        g.run(0.7)
        local y = g.pos[2]
        g.run(1)
        check(g.pos[2] - y > 9 and g.pos[2] - y < 13, tostring(world_time) .. ": he goes " .. g.pos[2] - y .. " m in a second")
        check(g.logged("slow time: a frame says"), "the log does not say how time runs")
        g.release("RMB")
        g.run(0.1)
        check(g.scale == 1, "it goes on creeping")
        check(g.heard("cakin/slow") == 1 and g.heard("cakin/normal") == 1, "it is not heard")
        g.release("W")
        g.run(2)
        quiet(g, "after slow time")
        local n = g.scales
        g.run(1)
        check(g.scales == n, "the game is still told")
    end
end)

test("slow time: with Shift he is as fast as ever, and the rim is seen", function()
    local g = game()
    g.hold("RMB") g.hold("W") g.hold("SHIFT")
    near(speeds(g, 2), 60, 0.7, "his speed")
    local rims = 0
    for _, d in ipairs(g.drawn) do if d[1] == "rect" and d[4] == 1920 then rims = rims + 1 end end
    g.release("RMB")
    g.run(0.2)
    local after = 0
    for _, d in ipairs(g.drawn) do if d[1] == "rect" and d[4] == 1920 then after = after + 1 end end
    check(rims == 12 and after == 0, "the rim: " .. rims .. " and " .. after)
end)

test("slow time costs energy and ends when there is none", function()
    local g = game(nil, { energy = true })
    g.hold("RMB")
    g.run(5)
    check(g.scale < 1, "it ends too soon")
    g.run(5)
    check(g.scale == 1, "it never ends")
    local n = g.scales
    g.run(10)
    check(g.scales == n, "it comes again by itself, and goes")
    g.release("RMB")
    g.run(0.1)
    g.hold("RMB")
    g.run(0.3)
    check(g.scale < 1, "it does not come again")
    fine(g, "slow")
end)

-- The dash --------------------------------------------------------------------------------------

test("the dash: ten metres in a moment, copies of him stay a moment", function()
    local g = game()
    local most = 0
    g.press("E")
    g.run(0.25, function() most = math.max(most, seen(g, "ck_dash")) end)
    near(g.pos[2], 10, 0.15, "how far")
    check(most == 3, most .. " copies")
    check(g.heard("cakin/dash") == 1, "it is not heard")
    g.run(1.5)
    near(g.pos[2], 10, 0.15, "he slides on")
    quiet(g, "after a dash")
    -- Where the keys say, else where he looks.
    g.hold("S")
    g.press("E")
    g.release("S")
    g.run(0.4)
    check(g.pos[2] < 1.5, "back: he is at " .. g.pos[2])
    g.run(2)
    g.yaw = -math.pi / 2
    local x = g.pos[1]
    g.press("E")
    g.run(0.4)
    near(g.pos[1] - x, 10, 0.2, "where he looks")
end)

test("the dash ends at a wall and does not go through one; the copies are on this side", function()
    local g = game({ boxes = { GROUND, { -50, 5, 0, 50, 5.4, 9 } } })
    g.press("E")
    g.run(0.3, function()
        check(g.pos[2] < 4.9, "he is in the wall")
        for _, p in ipairs(places(g, "ck_dash")) do check(p[2] < 4.9, "a copy is in the wall") end
    end)
    check(g.pos[2] > 3.8, "he does not get to it: " .. g.pos[2])
    g.run(2)
    quiet(g, "after the wall")
end)

test("the dash in the air: ten metres, then he comes down", function()
    local g = game({ boxes = { { -500, -500, -40, 500, 900, -20 }, { -3, -3, -20, 3, 3, 0 } } })
    g.pos, g.air = { 0, 6, 0 }, true
    g.press("E")
    g.run(0.2)
    check(g.pos[2] > 15.5 and g.pos[3] > -2, "in the air: " .. g.pos[2] .. " " .. g.pos[3])
    g.air = false
    g.run(4)
    near(g.pos[3], -19, 0.05, "he does not come down")
    check(not g.frozen and not g.limp, "he is not free")
    fine(g, "air")
end)

-- The whirlwind ---------------------------------------------------------------------------------

test("the whirlwind: he runs round them, they go up and round, and are flung away", function()
    local g = game({ others = { a = person(0.8, 9), b = person(-2, 11), far = person(0, 40), c = car(3, 12) } })
    g.press("G")
    local top, near_him, turned, low, dizzy, camera = {}, 99, 0, 0, nil, false
    local last, away, swings = nil, false, 0
    local function look() away = away or seen(g, "ck_gust") == 25 and flat(g.others.a.pos, { 0.8, 9 }) > 9 end
    g.run(4, function()
        look()
        for k, o in pairs(g.others) do top[k] = math.max(top[k] or 0, o.pos[3]) end
        camera = camera or g.filmed
        if g.frozen and seen(g, "ck_gust") > 5 then
            swings = math.max(swings, math.abs(g.cam[1] - 0.4))
            local a = math.atan2(g.pos[2] - 9, g.pos[1])
            if last then turned = turned + math.abs((a - last + math.pi) % (2 * math.pi) - math.pi) end
            last = a
            low = math.max(low, math.abs(g.pos[3] - 1))
        end
    end)
    check(turned > 4 * 2 * math.pi, "he goes round " .. turned / 2 / math.pi .. " times")
    check(low < 0.1 and camera, "he leaves the ground, or nobody films him")
    check(swings < 1.5, "the camera goes round with him: " .. swings)
    check(top.a > 3 and top.b > 3 and top.c > 1.7, string.format("they go up to %.1f %.1f %.1f", top.a, top.b, top.c))
    check(untouched(g.others.far), "somebody 40 m away is caught")
    check(not g.frozen, "he goes on running")
    check(seen(g, "ck_gust") == 25 and seen(g, "ck_glow_gust") == 5, "the air: " .. seen(g, "ck_gust"))
    check(flat(g.pos, { 0.8, 9 }) > 2.6 and g.pos[2] < 9, "he is inside it: " .. g.pos[1] .. " " .. g.pos[2])
    local fewer = false
    g.run(6, function()
        look()
        fewer = fewer or seen(g, "ck_gust") > 2 and seen(g, "ck_gust") < 20
    end)
    check(away, "it keeps them until it ends")
    check(fewer, "it is gone in one moment")
    for _, k in ipairs({ "a", "b" }) do check(g.others[k].hp < 120 and g.others[k].limp, k .. " is not hurt: " .. g.others[k].hp) end
    check(flat(g.others.a.pos, { 0.8, 9 }) > 7, "they are not flung away")
    check(g.others.c.hp == nil or g.others.c.hp > 0, "the car")
    quiet(g, "after the whirlwind")
    check(g.heard("cakin/whirl") == 1, "it is not heard")
    -- Not again so soon.
    g.press("G")
    g.run(0.5)
    check(lights(g) == 0 and g.heard("cakin/whirl") == 1, "it comes again at once")
end)

test("the whirlwind: without room there is none, and the player is told", function()
    local g = game({ boxes = { GROUND, { -50, 2.5, 0, 50, 3, 9 } } })
    g.press("G")
    g.run(0.05)
    check(lights(g) == 0 and not g.frozen, "there is one")
    local said = false
    for text in pairs(g.texts) do said = said or text:find("No room") ~= nil end
    check(said, "nothing is said")
    -- With a wall further off it is on this side, and he too.
    g = game({ boxes = { GROUND, { -50, 11, 0, 50, 12, 9 } } })
    g.press("G")
    g.run(3, function() check(g.pos[2] < 10.9, "he runs through the wall") end)
    check(seen(g, "ck_gust") == 25, "there is none")
    -- It wanders on, but not through the wall.
    local furthest = 0
    g.run(2.4, function()
        local sum, all = 0, places(g, "ck_gust")
        for _, p in ipairs(all) do sum = sum + p[2] / #all end
        furthest = math.max(furthest, sum)
    end)
    check(furthest > 5 and furthest < 10.5, "its middle comes to " .. furthest)
    fine(g, "wall")
end)

test("the whirlwind: a wall beside it is not run through", function()
    local g = game({ boxes = { GROUND, { 2, 0, 0, 2.5, 30, 9 } }, others = { a = person(0, 9) } })
    g.press("G")
    g.run(3, function() check(g.pos[1] < 1.95, "he is in the wall: " .. g.pos[1]) end)
    fine(g, "beside")
end)

-- He comes --------------------------------------------------------------------------------------

test("the long and the short change: he trembles, and three of him are to be seen for a moment", function()
    for how, morph in pairs({ long = "Always", short = "Short" }) do
        local g = start({ models = true, bones = "fine", fps = 60, moves = true, stored = { settings = { morph = morph } } })
        into_cakin(g)
        local entered, most, there, copies, shakes, last = false, 0, nil, nil, 0, nil
        g.run(9, function()
            entered = entered or g.clips[ME] and g.clips[ME].name == "ck_enter"
            most = math.max(most, seen(g, "ck_ghost"))
            if seen(g, "ck_head") > 0 then
                there = there or g.time
                local p = places(g, "ck_mantle")[1]
                if last and g.time - there < 0.5 then shakes = shakes + math.abs(p[1] - last[1]) end
                last = p
            end
            if most > 0 then copies = copies or g.time end
        end)
        check((entered or how == "short") and g.heard("cakin/enter") == 1, how .. ": he does not come")
        check(most == 3, how .. ": " .. most .. " copies")
        check(there and copies and copies - there < 0.6, how .. ": they come too late")
        check(shakes > 0.05, how .. ": he does not tremble: " .. shakes)
        check(not g.frozen and g.solid, how .. ": he is not done")
        quiet(g, how)
    end
end)

test("he does not come before his copies are there", function()
    local g = start({ models = true, bones = "fine", fps = 30, late = "ck_ghost", stored = { settings = { morph = "Off" } } })
    into_cakin(g)
    for _ = 1, 300 do
        g.run(1 / 30)
        if g.visible[ME] == false then break end
    end
    check(g.visible[ME] == false and H.pieces(g, "ck_ghost") >= 3, "without them: " .. H.pieces(g, "ck_ghost"))
end)

test("unloaded in the wheel while his body is on its way: nothing of it stays", function()
    for late = 0, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 9 })
        g.press("T")
        for _ = 1, 10 do
            if g.texts.CAKIN then break end
            g.press("RIGHT")
        end
        g.run(late * 3 / 30)
        g.arrive(99)
        g.unload()
        g.arrive(99)
        check(H.pieces(g, "ck_") == 0, late .. ": " .. H.pieces(g, "ck_") .. " pieces are left")
    end
end)

test("stop alone gives everything back, whatever is done after it", function()
    local g = game()
    g.hold("W") g.hold("SHIFT")
    g.run(2)
    check(g.frozen and proof(g), "he does not run")
    require("@/aliens/cakin_powers").stop(ME)
    check(not g.frozen and g.solid and not proof(g), "he is still held, or proof against bullets")
    check(Gait.len(g.vel or { 0, 0, 0 }) < 0.01, "he is thrown")
end)

test("he comes back rested, and no key without a way makes him run", function()
    local g = game({ boxes = { { -500, -500, -10, 500, 4000, 0 } } }, { energy = true })
    g.hold("W") g.hold("SHIFT")
    g.run(21.5)
    check(speeds(g, 0.3) < 10, "he runs for ever")
    g.release("W") g.release("SHIFT")
    g.press("T", 0.7)
    g.run(2)
    into_cakin(g)
    g.hold("W") g.hold("SHIFT")
    g.run(1.5)
    check(speeds(g, 0.5) > 40, "he comes back tired")
    g.release("W")
    g.run(2.5)
    local held = g.calls["ENTITY::FREEZE_ENTITY_POSITION"]
    g.run(1)
    check(g.calls["ENTITY::FREEZE_ENTITY_POSITION"] == held, "standing with Shift down he is carried")
    fine(g, "rested")
end)

test("the copies that do not come keep nobody from becoming CAKIN", function()
    local g = start({ models = true, bones = "fine", fps = 30, stored = { settings = { morph = "Off" }, ["cakin ghosts, build 1"] = "trying" } })
    into_cakin(g)
    g.run(6)
    check(g.visible[ME] == false, "he does not come")
    fine(g, "no copies")
end)

-- Ends ------------------------------------------------------------------------------------------

test("limp or in a car he does nothing, and what he was doing ends", function()
    for _, state in ipairs({ "limp", "riding" }) do
        for _, key in ipairs(KEYS) do
            local g = game()
            g[state] = true
            g.hold("W")
            g.hold(key)
            g.run(0.8)
            check(lights(g) == 0 and not (g.clips[ME] and g.runs(ME)) and not g.frozen and (g.scale or 1) == 1, state .. ": he begins with " .. key)
            fine(g, state)
        end
        for _, key in ipairs(KEYS) do
            local g = game()
            g.hold("W")
            g.hold(key)
            g.run(0.6)
            g[state] = true
            g.run(0.1)
            check(not g.frozen and (g.scale or 1) == 1 and not proof(g), state .. ": he goes on with " .. key)
            g.release("W") g.release(key)
            g.run(8)
            g[state] = nil
            g.run(0.5)
            quiet(g, state .. " " .. key)
        end
    end
end)

for _, key in ipairs(KEYS) do
    test("human again or unloaded in the middle of what " .. key .. " does: he is free, nothing stays", function()
        for _, late in ipairs({ 0.05, 0.35, 1.2 }) do
            for _, how in ipairs({ "T", "unload", "restore", "dead" }) do
                local g = game({ others = { a = person(1.5, 9) } })
                g.hold("W")
                g.hold(key)
                g.run(late)
                if how == "T" then
                    g.release("W")
                    g.press("T", 0.7)
                    g.run(1)
                elseif how == "unload" then
                    g.unload()
                elseif how == "dead" then
                    g.hp = 0
                    g.run(0.3)
                else
                    g.events["vise.mods.restore_all"]()
                    g.run(0.1)
                end
                local why = key .. " " .. late .. " " .. how
                check(not g.frozen and g.solid and g.visible[ME] ~= false, why .. ": he is held or hidden")
                check((g.scale or 1) == 1, why .. ": the world creeps")
                check(H.pieces(g, "ck_") == 0, why .. ": " .. H.pieces(g, "ck_") .. " pieces are left")
                check(not g.runs(ME), why .. ": he still plays " .. (g.clips[ME] and g.clips[ME].name or ""))
                check(not proof(g), why .. ": bullets still do nothing")
                check(not g.filmed, why .. ": the camera stays")
                local still = 0
                for _, s in pairs(g.playing) do if (s.name == "cakin/run" or s.name == "cakin/whirl") and s.ends > g.time then still = still + 1 end end
                check(still == 0, why .. ": the wind is still heard")
                fine(g, why)
            end
        end
    end)
end

test("unloaded when lights have come that he has not seen yet: they go too", function()
    for late = 0, 12 do
        local g = start({ models = true, bones = "fine", fps = 30, delay = 5, stored = { settings = { morph = "Off" } } })
        into_cakin(g)
        for _ = 1, 300 do
            g.run(1 / 30)
            if g.visible[ME] == false then break end
        end
        g.run((1 + late * 4) / 30)
        g.arrive(99)
        g.unload()
        check(H.pieces(g, "ck_") == 0, late .. ": " .. H.pieces(g, "ck_") .. " are left")
    end
end)

for _, fps in ipairs({ 10, 25, 120 }) do
    test("at " .. fps .. " pictures a second everything works the same", function()
        local g = game({ fps = fps, others = { a = person(0.5, 150), b = person(300, 300) } })
        g.hold("W") g.hold("SHIFT")
        near(speeds(g, 2.5, fps), 60, 1, "his speed")
        g.release("W") g.release("SHIFT")
        g.run(2)
        quiet(g, fps .. " run")
        local y = g.pos[2]
        g.press("E")
        g.run(0.5)
        near(g.pos[2] - y, 10, 0.2, "the dash")
        g.run(1.5)
        g.others.b = person(g.pos[1] + 0.5, g.pos[2] + 8)
        g.press("G")
        local top = 0
        g.run(9, function() top = math.max(top, g.others.b.pos[3]) end)
        check(top > 2.5 and g.others.b.hp < 170, "the whirlwind: up to " .. top .. ", " .. g.others.b.hp)
        g.run(2)
        quiet(g, fps .. " end")
    end)
end

H.finish()
