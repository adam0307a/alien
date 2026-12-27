-- A fake game for the offline tests. LuaJIT stands in for Luau, so the tests check the logic,
-- not how the real game answers.

-- LuaJIT's compiler finds no room for its code on Windows ("failed to allocate mcode memory") and starts
-- over and over again: without it the tests are some twenty times quicker.
jit.off()
jit.flush()

local ffi = require("ffi") -- before require is the one of the mod
local ROOT = "packages/astrolabe/scripts/"

-- For tests/break.py: BROKEN is a file that stands in for the script BREAKS.
local function script(name)
    return dofile(name == os.getenv("BREAKS") and os.getenv("BROKEN") or ROOT .. name)
end
local failures, count = 0, 0

-- PART=2/4 in the environment: only every fourth test, from the second on, so that a long file can run in parts side by side.
local part, parts_in_all = (os.getenv("PART") or "1/1"):match("(%d+)/(%d+)")
local seen_tests = 0
local only = os.getenv("TEST") -- the name of the only one to run

local function test(name, fn)
    seen_tests = seen_tests + 1
    if (seen_tests - part) % parts_in_all ~= 0 or only and name ~= only then return end
    count = count + 1
    local from = os.clock()
    local ok, err = xpcall(fn, debug.traceback)
    -- TIMES=1: how long each test takes.
    if os.getenv("TIMES") then io.write(string.format("%6.2f s  ", os.clock() - from)) end
    if not ok then failures = failures + 1 end
    if not ok and os.getenv("FIRST") then print("FAIL  " .. name) os.exit(1) end -- for tests/break.py
    print((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or "\n" .. tostring(err)))
end

local function check(cond, message)
    if not cond then error(message or "check failed", 2) end
end

local function near(a, b, eps, message)
    check(math.abs(a - b) <= (eps or 1e-6), string.format("%s: %g is not %g", message or "near", a, b))
end

buffer = {
    create = function() return {} end,
    fill = function(b, _, v) for k in pairs(b) do b[k] = v end end,
    readu32 = function(b, at)
        local v = b[at] or 0
        if type(v) ~= "table" then return v end
        local cell = ffi.new("union { float f; uint32_t u; }")
        cell.f = v.f
        return tonumber(cell.u)
    end,
    writef32 = function(b, at, v) b[at] = { f = v } end,
    writeu32 = function(b, at, v) b[at] = v end,
    writei32 = function(b, at, v) b[at] = v end,
    fromstring = function(s) return { text = s } end,
    readstring = function(b, at) return b["s" .. at] or "" end,
    readf32 = function(b, at) return b[at] or 0 end,
    readi32 = function(b, at) return b[at] or 0 end,
}

-- Luau has bit32, LuaJIT has bit.
local bit = require("bit")

-- The sphere round every model's shape, { x, y, z, radius } from its origin, as the lists in stream/ give it to the game.
local SPHERES = {}
do
    local ffi = require("ffi")
    local by_hash = {}
    local function joaat(name)
        local h = ffi.new("uint32_t", 0)
        for k = 1, #name do
            h = ffi.cast("uint32_t", h + name:byte(k))
            h = ffi.cast("uint32_t", h + ffi.cast("uint32_t", bit.lshift(tonumber(h), 10)))
            h = ffi.cast("uint32_t", bit.bxor(tonumber(h), bit.rshift(tonumber(h), 6)))
        end
        h = ffi.cast("uint32_t", h + ffi.cast("uint32_t", bit.lshift(tonumber(h), 3)))
        h = ffi.cast("uint32_t", bit.bxor(tonumber(h), bit.rshift(tonumber(h), 11)))
        return tonumber(ffi.cast("uint32_t", h + ffi.cast("uint32_t", bit.lshift(tonumber(h), 15))))
    end
    for _, path in ipairs(vim.fn.glob("stream/*/*.zdr", true, true)) do
        local name = path:match("([%w_]+)%.zdr$")
        by_hash[joaat(name)] = name
    end
    for _, path in ipairs(vim.fn.glob("stream/*/*.ztyp", true, true)) do
        local file = assert(io.open(path, "rb"))
        local data = file:read("*a")
        file:close()
        local at = ffi.cast("const uint8_t *", data) + 16
        for k = 0, ffi.cast("const uint16_t *", at + 0x980)[0] - 1 do
            local record = at + 0x60 + k * 0xB8
            local sphere = ffi.cast("const float *", record + 0x40 + 24)
            local name = assert(by_hash[tonumber(ffi.cast("const uint32_t *", record + 0x74)[0])], path .. " lists a model that is not there")
            SPHERES[name] = { sphere[0], sphere[1], sphere[2], sphere[3] }
        end
    end
end
bit32 = { bxor = function(a, b) return bit.bxor(a, b) % 4294967296 end }
local function load_lib()
    local loaded = {}
    function require(name)
        local file = name:gsub("^@/", "")
        if loaded[file] == nil then loaded[file] = script("lib/" .. file .. ".luau") end
        return loaded[file]
    end
end
load_lib()
local Gait, Climb = require("@/gait"), require("@/climb")
local UP, NORTH = { 0, 0, 1 }, { 0, 1, 0 }

-- What the game calls the bones, worked out apart from the mod. 21030, 45454 and 33646 are known from
-- other mods.
local BONE_TAGS = {
    SKEL_Pelvis = 56200, SKEL_Spine3 = 14413, SKEL_Neck1 = 14284, SKEL_Head = 21030, FB_L_Eyeball = 6354, FB_R_Eyeball = 7890,
    SKEL_L_UpperArm = 37873, SKEL_L_Forearm = 53675, SKEL_L_Hand = 34606, SKEL_L_Finger11 = 41324, SKEL_L_Finger41 = 41340,
    SKEL_L_Thigh = 65478, SKEL_L_Calf = 55120, SKEL_L_Foot = 45454, SKEL_L_Toe0 = 53081,
    SKEL_R_UpperArm = 46065, SKEL_R_Forearm = 54187, SKEL_R_Hand = 22798, SKEL_R_Finger11 = 16748, SKEL_R_Finger41 = 16764,
    SKEL_R_Thigh = 6884, SKEL_R_Calf = 43312, SKEL_R_Foot = 33646, SKEL_R_Toe0 = 41273,
}

-- Those that a clip for the upper half of the body leaves alone.
local LEGS = { [56200] = true }
for name, tag in pairs(BONE_TAGS) do
    if name:find("Thigh") or name:find("Calf") or name:find("Foot") or name:find("Toe") then LEGS[tag] = true end
end

-- Where the bones of a walking human are: bone number -> { right, forward, up } from the origin.
-- `sits`: as at a steering wheel.
local function human(t, walks, bend, sits)
    local swing = walks and math.sin(t * 9) or 0
    local b = { SKEL_Pelvis = { 0, 0, -0.03 }, SKEL_Spine3 = { 0, 0.01, 0.27 }, SKEL_Neck1 = { 0, 0.02 + (bend or 0) * 0.3, 0.50 - (bend or 0) * 0.1 } }
    local neck = b.SKEL_Neck1
    b.SKEL_Head = { 0, neck[2] + 0.02, neck[3] + 0.12 }
    for _, side in ipairs({ { "L", -1 }, { "R", 1 } }) do
        local s, x = side[1], side[2]
        local function limb(from, a, long, out)
            return { from[1] + x * long * out, from[2] + math.sin(a) * long, from[3] - math.cos(a) * long }
        end
        local arm, leg = -x * swing * 0.6 + (sits and 0.7 or 0), x * swing * 0.6
        local shoulder = { x * 0.18, neck[2] - 0.01, neck[3] - 0.05 }
        local elbow = limb(shoulder, arm - 0.1, 0.28, 0.25)
        local wrist = limb(elbow, arm + (sits and 1.0 or 0.4), 0.26, 0.1)
        local hip = { x * 0.09, 0, -0.08 }
        local knee = limb(hip, leg + (sits and 1.5 or 0.1), 0.42, 0.05)
        local ankle = limb(knee, leg - 0.1 - (walks and 0.4 or 0) + (sits and 0.5 or 0), 0.41, 0)
        for name, at in pairs({ UpperArm = shoulder, Forearm = elbow, Hand = wrist, Thigh = hip, Calf = knee, Foot = ankle,
            Finger11 = { wrist[1], wrist[2] + 0.07, wrist[3] - 0.08 }, Finger41 = { wrist[1], wrist[2] + 0.01, wrist[3] - 0.09 },
            Toe0 = { ankle[1] + x * 0.02, ankle[2] + 0.13, ankle[3] - 0.06 } }) do
            b["SKEL_" .. s .. "_" .. name] = at
        end
    end
    local tagged = {}
    for name, at in pairs(b) do tagged[BONE_TAGS[name] or error("no number for " .. name)] = at end
    return tagged
end

-- A world of solid boxes { x1, y1, z1, x2, y2, z2 }. Returns ray(a, b) -> point, normal.
local function world(boxes)
    return function(a, b)
        local best, bp, bn = 2, nil, nil
        for _, box in ipairs(boxes) do
            local t0, t1, axis = -math.huge, math.huge, nil
            for i = 1, 3 do
                local d = b[i] - a[i]
                if math.abs(d) < 1e-12 then
                    if a[i] < box[i] or a[i] > box[i + 3] then t0, t1 = 1, 0 end
                else
                    local near_t, far_t = (box[i] - a[i]) / d, (box[i + 3] - a[i]) / d
                    if near_t > far_t then near_t, far_t = far_t, near_t end
                    if near_t > t0 then t0, axis = near_t, i end
                    t1 = math.min(t1, far_t)
                end
            end
            if axis and t0 <= t1 and t0 >= 0 and t0 <= 1 and t0 < best then
                best = t0
                bp = Gait.add(a, Gait.sub(b, a), t0)
                bn = { 0, 0, 0 }
                bn[axis] = b[axis] > a[axis] and -1 or 1
            end
        end
        return bp, bn
    end
end

-- The three axes of something that is turned like that.
local function axes_of(r)
    local y = { -math.sin(r[3]) * math.cos(r[1]), math.cos(r[3]) * math.cos(r[1]), math.sin(r[1]) }
    local u = { math.sin(r[2]), -math.cos(r[2]) * math.sin(r[1]), math.cos(r[2]) * math.cos(r[1]) }
    local z = { u[1] * math.cos(r[3]) - u[2] * math.sin(r[3]), u[1] * math.sin(r[3]) + u[2] * math.cos(r[3]), u[3] }
    return Gait.cross(y, z), y, z
end

-- The vehicle as model/preview.py draws it: along it, half its width, half its height, the middle of that.
local SHEET = {
    { { -2.3, 0.70, 0.18, 0.0 }, { -2.2, 0.88, 0.28, 0.0 }, { -1.0, 0.94, 0.32, 0.0 }, { 1.0, 0.94, 0.31, -0.02 }, { 2.1, 0.86, 0.24, -0.06 }, { 2.3, 0.66, 0.15, -0.08 } },
    { { -1.75, 0.60, 0.05, 0.30 }, { -1.1, 0.68, 0.26, 0.50 }, { 0.2, 0.68, 0.28, 0.52 }, { 1.0, 0.62, 0.05, 0.28 } },
}
local function depth(p) -- less than 0 inside of it
    local best = 9
    for _, rows in ipairs(SHEET) do
        for i = 2, #rows do
            local a, b = rows[i - 1], rows[i]
            if p[2] >= a[1] and p[2] <= b[1] then
                local k = (p[2] - a[1]) / (b[1] - a[1])
                local function at(n) return a[n] + (b[n] - a[n]) * k end
                best = math.min(best, (math.abs(p[1]) / at(2)) ^ 4.4 + (math.abs(p[3] - at(4)) / at(3)) ^ 4.4 - 1)
            end
        end
    end
    return best
end
-- Where a line first goes into the vehicle `o`, how far along it that is, and the way out there.
local function into_sheet(o, a, b)
    local x, y, z = axes_of(o.rot or { 0, 0, o.heading or 0 })
    local function within(p) local d = Gait.sub(p, o.pos) return { Gait.dot(d, x), Gait.dot(d, y), Gait.dot(d, z) } end
    if Gait.len(Gait.sub(o.pos, a)) > Gait.len(Gait.sub(b, a)) + 3 then return nil end
    local p, q = within(a), within(b)
    local d = Gait.sub(q, p)
    local n = math.ceil(Gait.len(d) / 0.04)
    for i = 1, n do
        if depth(Gait.add(p, d, i / n)) < 0 then
            local lo, hi = (i - 1) / n, i / n
            for _ = 1, 8 do local m = (lo + hi) / 2 if depth(Gait.add(p, d, m)) < 0 then hi = m else lo = m end end
            local at, out = Gait.add(p, d, lo), {}
            for k = 1, 3 do
                local e = { 0, 0, 0 }
                e[k] = 0.004
                out[k] = math.min(50, depth(Gait.add(at, e))) - math.min(50, depth(Gait.sub(at, e)))
            end
            out = Gait.norm(out)
            return Gait.add(a, Gait.sub(b, a), lo), lo, Gait.add(Gait.add(Gait.add({ 0, 0, 0 }, x, out[1]), y, out[2]), z, out[3])
        end
    end
end

-- Where the bones are while a clip runs, and how long it is; made by model/moves.py.
local CLIPS = dofile("tests/clips.lua")
local function clip_seconds(name) return CLIPS[name] and (#CLIPS[name].frames - 1) / CLIPS[name].fps end
local clip_tagged = {} -- the same poses by the numbers of the bones
local function clip_pose(name, t)
    local clip = CLIPS[name]
    local k = math.max(1, math.min(#clip.frames, math.floor(t * clip.fps + 0.5) + 1))
    local frame = clip.frames[k]
    if clip_tagged[frame] == nil then
        local b = {}
        for bone, at in pairs(frame) do b[BONE_TAGS[bone] or error("no number for " .. bone)] = at end
        clip_tagged[frame] = b
    end
    return clip_tagged[frame]
end

local GROUND = { -500, -500, -10, 500, 500, 0 }
local HOUSE = { -10, 10, 0, 10, 30, 12 } -- its south wall is at y = 10, its roof at z = 12

local KEY = {
    T = 0x54, Y = 0x59, E = 0x45, G = 0x47, W = 0x57, A = 0x41, S = 0x53, D = 0x44, B = 0x42, M = 0x4D, LMB = 0x01, RMB = 0x02, SPACE = 0x20, SHIFT = 0x10,
    CTRL = 0x11, LEFT = 0x25, UP = 0x26, RIGHT = 0x27, DOWN = 0x28, ENTER = 0x0D, ESC = 0x1B, F1 = 0x70, F3 = 0x72, F8 = 0x77,
}

-- A fresh game with the mod loaded. The player walks like a simple character: no steps, no walls.
local function start(opts)
    opts = opts or {}
    local cast = world(opts.boxes or { GROUND })
    local all = {} -- opts.cars: boxes only rays that look for vehicles hit
    for _, list in ipairs({ opts.boxes or { GROUND }, opts.cars or {} }) do
        for _, box in ipairs(list) do table.insert(all, box) end
    end
    local cast_cars = world(all)
    local g = {
        pos = opts.pos or { 0, 0, 1 }, vel = { 0, 0, 0 }, heading = 0, pitch = 0, yaw = 0, air = false, foot = true,
        ped = "ped-1", visible = {}, invincible = {}, frozen = false, solid = true, hp = 200,
        handled = {}, -- how often somebody was put somewhere or turned
        stopped = {}, -- control -> when it was last kept from the game
        clips = {}, dicts = {}, -- who plays which clip; when the clips are there
        down = {}, watched = {}, asked = {}, -- key -> it is down, as the loader sees it
        calls = {}, log = {}, lines = 0, events = {}, texts = {}, drawn = {}, memory = {},
        objects = {}, coming = {}, made = 0, loaded = {}, -- opts.models: the game has the 3D models
        cams = 0, puffs = {}, shocks = {}, pushed = {}, scale = 1,
        sounds = {}, files = {}, playing = {}, stored = opts.stored, time = 0,
        wounds = {}, -- who has hurt the player
        proofs = {}, shaken = {}, exploded = {}, breath = {}, -- who cannot be hurt by what; how hard the picture was shaken; vehicles; seconds somebody can stay under water
        others = opts.others or {}, -- handle -> { pos, vel, hp, car, limp, pace, riding }
    }
    -- The handle of the player or somebody else; anything else is a mistake of the mod.
    local function who(e)
        if e == g.ped or e == "ped-1" then return g end
        return g.others[e] or error("a command for an unknown entity " .. tostring(e))
    end
    local function list(cars)
        return function(me, out)
            check(me == g.ped)
            local head, body, n = { [16] = 16 }, {}, 0
            for e, o in pairs(g.others) do
                if (o.car == true) == cars then body["s" .. n * 16] = e n = n + 1 end
            end
            head[8] = n
            local at = cars and 5000 or 9000
            g.memory[at], g.memory[at + 40] = head, body
            out[0], out[4] = at, 0
        end
    end
    local function object(e) return g.objects[e] end
    local function known(model)
        if opts.lacks and model:sub(1, #opts.lacks) == opts.lacks then return false end
        if opts.arrives and g.time < opts.arrives then return false end -- the game itself is still starting
        return opts.models == true
    end
    local rays = {}
    local natives = {
        -- opts.bones: "fine", "stiff" (they stand still while the player is hidden), "none", "heap" (all in one place).
        ["PED::GET_PED_BONE_COORDS"] = function(e, tag, x, y, z)
            local o = g.others[e]
            if o and opts.bones and opts.bones ~= "none" then
                -- Somebody else stands still; only the head and the eyes, the neck and the hips are known.
                local p = tag == 21030 and { -z, 0.04 + y, 0.62 + x } or tag == 14284 and { 0, 0.02, 0.5 } or tag == 56200 and { 0, 0, -0.03 }
                    or not opts.eyeless and (tag == 6354 and { -0.032, 0.11, 0.675 } or tag == 7890 and { 0.032, 0.11, 0.675 })
                if not p then return o.pos[1], o.pos[2], o.pos[3] end
                -- As the game turns things: first about y, then x, then z.
                local r = o.rot or { 0, 0, 0 }
                local x1, z1 = p[1] * math.cos(r[2]) + p[3] * math.sin(r[2]), p[3] * math.cos(r[2]) - p[1] * math.sin(r[2])
                local y2, z2 = p[2] * math.cos(r[1]) - z1 * math.sin(r[1]), p[2] * math.sin(r[1]) + z1 * math.cos(r[1])
                return o.pos[1] + x1 * math.cos(r[3]) - y2 * math.sin(r[3]), o.pos[2] + x1 * math.sin(r[3]) + y2 * math.cos(r[3]), o.pos[3] + z2
            end
            if e ~= g.ped or opts.bones == nil then return nil end
            if opts.bones == "none" then return 0, 0, 0 end
            if opts.bones == "heap" then return g.pos[1], g.pos[2], g.pos[3] end
            if opts.bones ~= "stiff" or g.visible[g.ped] ~= false then g.stride, g.walks = g.time, Gait.len(g.vel) > 0.1 end
            -- The whole skeleton is worked out once for every pose.
            local pose = (g.stride or 0) * 4 + (g.walks and 1 or 0) + (g.sits and 2 or 0)
            if g.pose ~= pose then g.pose, g.skeleton = pose, human(g.stride or 0, g.walks, opts.bend, g.sits) end
            local b = g.skeleton[tag]
            -- A clip moves them all.
            local clip = g.runs(e) and g.clips[e]
            if clip and tag ~= BONE_TAGS.SKEL_Spine3 and not (clip.upper and LEGS[tag]) then b = clip_pose(clip.name, g.time - clip.at)[tag] or b end
            if b == nil or tag == opts.lost then return g.pos[1], g.pos[2], g.pos[3] end
            -- Every bone has axes of its own; only the head's are known.
            local p = (tag == 21030 or tag == BONE_TAGS.SKEL_Spine3) and { b[1] - z, b[2] + y, b[3] + x } or { b[1] + y, b[2] - x, b[3] + z }
            local c, s = math.cos(g.heading), math.sin(g.heading)
            return g.pos[1] + p[1] * c - p[2] * s, g.pos[2] + p[1] * s + p[2] * c, g.pos[3] + p[3]
        end,
        ["STREAMING::IS_MODEL_VALID"] = function(m) return opts.models ~= nil and not opts.shy end,
        -- opts.slow: seconds a model takes.
        ["STREAMING::REQUEST_MODEL"] = function(m) if known(m) then g.loaded[m] = g.loaded[m] or g.time + (opts.slow or 0) end end,
        ["STREAMING::HAS_MODEL_LOADED"] = function(m) return g.loaded[m] ~= nil and g.time >= g.loaded[m] end,
        ["VISE::_CREATE_OBJECT"] = function(m, x, y, z)
            check(g.loaded[m], "asked for a model that is not loaded")
            if #g.coming >= (opts.slots or 32) then return 0 end
            -- opts.lacks_object: a pattern; these never come. opts.strays: a pattern; these appear 5 m away. opts.drops: so many get lost at first. opts.late: a pattern; these take 90 frames.
            if opts.drops and opts.drops > 0 then opts.drops = opts.drops - 1 return 1 end
            if opts.strays and m:find(opts.strays) then x, y, z = x + 3, y, z + 4 end
            if not opts.lacks_object or not m:find(opts.lacks_object) then table.insert(g.coming, { model = m, pos = { x, y, z }, wait = opts.late and m:find(opts.late) and 90 or opts.delay or 2 }) end
            return 1
        end,
        -- Found when the sphere round its shape reaches into the one that is searched. Seen in
        -- the game's log of 2026-12-26: a shape 1.7 m from its origin was found, one 8 m off was not.
        ["OBJECT::GET_CLOSEST_OBJECT_OF_TYPE"] = function(x, y, z, r, m)
            local best, near_by = "", math.huge
            for h, o in pairs(g.objects) do
                if o.model == m then
                    local s = SPHERES[m] or { 0, 0, 0, 0 }
                    local d = Gait.len(Gait.sub(o.pos, { x, y, z }))
                    if d < near_by and Gait.len(Gait.sub(Gait.add(o.pos, s), { x, y, z })) - s[4] <= r then best, near_by = h, d end
                end
            end
            return best
        end,
        ["ENTITY::GET_ENTITY_MODEL"] = function(e) return object(e) and object(e).model or who(e).model or "car" end,
        -- opts.reach: model -> how far it reaches, { low, high }; false: no answer.
        ["MISC::GET_MODEL_DIMENSIONS"] = function(m, low, high)
            local r = (opts.reach or {})[m]
            if r == nil then r = { { -0.95, -2.3, -0.65 }, { 0.95, 2.3, 0.85 } } end
            for i = 1, 3 do low[i * 4 - 4], high[i * 4 - 4] = r and r[1][i] or 0, r and r[2][i] or 0 end
        end,
        ["ENTITY::SET_ENTITY_ANGULAR_VELOCITY"] = function(e, x, y, z) check(who(e).car and x - x + y - y + z - z == 0) who(e).spin = { x, y, z } end,
        ["ENTITY::SET_ENTITY_NO_COLLISION_ENTITY"] = function(e, other, on) check(who(e).car and other == g.ped and on == true) who(e).passes = g.time end,
        ["PHYSICS::ACTIVATE_PHYSICS"] = function(e) check(who(e).car) end,
        ["ENTITY::SET_ENTITY_ROTATION"] = function(e, x, y, z, order)
            check(order == 2 and x - x == 0 and y - y == 0 and z - z == 0, "bad rotation")
            local o = object(e) or who(e)
            o.rot = { x, y, z }
            if not object(e) then g.handled[e] = (g.handled[e] or 0) + 1 end
        end,
        ["OBJECT::DELETE_OBJECT"] = function(b)
            check(g.objects[b.text], "deleted something else")
            if not opts.sticky then g.objects[b.text] = nil end
        end,
        ["PED::DELETE_PED"] = function(b)
            check(g.others[b.text], "deleted somebody else")
            if not opts.clings then g.others[b.text] = nil end
        end,
        ["ENTITY::SET_ENTITY_AS_MISSION_ENTITY"] = function(e) if not object(e) then who(e).kept = true end end,
        ["PED::SET_PED_CAN_RAGDOLL"] = function(e, on) if not on then who(e).limp = false end end,
        ["PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS"] = function(e, on) who(e).calm = on end,
        ["TASK::CLEAR_PED_TASKS_IMMEDIATELY"] = function(e)
            check(e ~= g.ped)
            who(e).stands = true
            for _, o in pairs(g.others) do for n, sits in pairs(o.seats or {}) do if sits == e then o.seats[n], who(e).riding = nil, false end end end
        end,
        ["GRAPHICS::DRAW_LIGHT_WITH_RANGE"] = function(x, y, z, r, gr, b, range, power)
            for _, c in ipairs({ r, gr, b }) do check(c == math.floor(c) and c >= 0 and c <= 255, "bad colour") end
            check(range > 0 and power > 0 and x - x == 0)
            if g.lit_at ~= g.time then g.lit_at, g.lamps = g.time, {} end
            table.insert(g.lamps, { at = { x, y, z }, colour = { r, gr, b }, range = range, power = power })
        end,
        ["ENTITY::SET_ENTITY_PROOFS"] = function(e, what, on) check(on == (what ~= 0)) who(e) g.proofs[e] = what end,
        ["FIRE::START_ENTITY_FIRE"] = function(e, a, b, c) check(e ~= g.ped and not who(e).car and a == 100 and b == -1 and c == 0, "sets the wrong one on fire") who(e).burns = (who(e).burns or 0) + 1 end,
        ["FIRE::IS_ENTITY_ON_FIRE"] = function(e) return who(e).burns ~= nil end,
        ["VEHICLE::EXPLODE_VEHICLE"] = function(e, a, b, by) check(who(e).car and by == g.ped and a and not b) g.exploded[e] = (g.exploded[e] or 0) + 1 end,
        ["VEHICLE::SMASH_VEHICLE_WINDOW"] = function(e, n)
            local o = who(e)
            check(o.car and n == math.floor(n) and n >= 0 and n <= 7, "no such window")
            o.broken = o.broken or {}
            o.broken[n] = true
        end,
        ["VEHICLE::SET_VEHICLE_DOOR_BROKEN"] = function(e, n, gone)
            local o = who(e)
            check(o.car and n == math.floor(n) and n >= 0 and n <= 5 and gone == false, "no such door")
            o.doors = o.doors or {}
            o.doors[n] = "off"
        end,
        -- Vehicles: o.locked, o.doors, o.engine = it runs, o.wrecked = it cannot, o.health of its engine, o.seats = who sits where.
        ["VEHICLE::SET_VEHICLE_DOORS_LOCKED"] = function(e, how) check(who(e).car and how == 1) who(e).locked = false end,
        ["VEHICLE::SET_VEHICLE_DOOR_OPEN"] = function(e, n, loose, now) local o = who(e) check(o.car and n == 0 and loose == false and now == false) o.doors = o.doors or {} o.doors[n] = "open" end,
        ["VEHICLE::SET_VEHICLE_DOOR_SHUT"] = function(e, n, now) local o = who(e) check(o.car and now == false) o.doors = o.doors or {} o.doors[n] = "shut" end,
        ["VEHICLE::SET_VEHICLE_ENGINE_ON"] = function(e, on, now, stays) local o = who(e) check(o.car and now == true and stays == not on) o.engine = on and not o.wrecked o.switched = (o.switched or 0) + 1 end,
        ["VEHICLE::SET_VEHICLE_ENGINE_HEALTH"] = function(e, h) check(who(e).car and h >= 0 and h <= 1) who(e).health = h end,
        ["VEHICLE::SET_VEHICLE_UNDRIVEABLE"] = function(e, on) check(who(e).car) who(e).wrecked = on end,
        ["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function(e, on) check(who(e).car) who(e).braked = on end,
        ["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function(e, k) check(who(e).car and k >= -1 and k <= 1) who(e).steers = k end,
        ["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function(e) check(who(e).car) return who(e).tips ~= true and not (opts.moves and who(e).pos[3] > (opts.springs or 0.75)) end, -- opts.springs: how high it is before its wheels let go
        -- The player in a vehicle: g.inside. opts.locked: nobody gets in; opts.sits_fast: they are not put out of it by being put elsewhere.
        ["PED::SET_PED_INTO_VEHICLE"] = function(e, car, seat)
            local o = who(car)
            check(e == g.ped and o.car and seat == -1, "the wrong seat")
            if opts.locked or o.seats and o.seats[-1] then return end
            o.seats = o.seats or {}
            o.seats[-1], g.inside, g.riding = e, car, true
        end,
        ["PED::GET_VEHICLE_PED_IS_USING"] = function(e, a) check(a == false) return e == g.ped and g.inside or who(e).inside or "" end,
        ["VEHICLE::SET_VEHICLE_STRONG"] = function(e, on) check(who(e).car) who(e).strong = on end,
        ["VEHICLE::SET_VEHICLE_TYRES_CAN_BURST"] = function(e, on) check(who(e).car) who(e).hard_tyres = not on end,
        ["VEHICLE::SET_VEHICLE_CAN_BE_VISIBLY_DAMAGED"] = function(e, on) check(who(e).car) who(e).no_dents = not on end,
        ["VEHICLE::SET_VEHICLE_FULLBEAM"] = function(e, on) check(who(e).car) who(e).beams, who(e).switches = on, (who(e).switches or 0) + 1 end,
        ["VEHICLE::_SET_VEHICLE_ALL_LIGHTS_ON"] = function(e, on) check(who(e).car) who(e).lit = on end,
        ["VEHICLE::SET_VEHICLE_INDICATOR_LIGHTS"] = function(e, left, on) check(who(e).car) who(e)[left and "blinks_l" or "blinks_r"] = on end,
        ["VEHICLE::SET_VEHICLE_FORWARD_SPEED"] = function(e, v, x)
            local o = who(e)
            check(o.car and v - v == 0 and math.abs(v) < 80 and x == false, "a bad speed")
            local a = o.rot and o.rot[3] or o.heading or 0
            o.vel, o.driven = { -math.sin(a) * v, math.cos(a) * v, o.vel[3] }, g.time
        end,
        ["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = function(e, n) check(who(e).car and n >= -1 and n <= 2) return who(e).seats and who(e).seats[n] or "" end,
        ["TASK::TASK_LEAVE_ANY_VEHICLE"] = function(e, a, b) check((e ~= g.ped or g.riding) and a == 0 and b == 0) who(e).leaves = g.time end,
        -- What falls is an object that lies where they are.
        ["WEAPON::MAKE_PED_DROP_WEAPON"] = function(e, a, b, c, d)
            check(e ~= g.ped and a == true and b == 0 and c == false and d == false)
            local o = who(e)
            if not o.armed then return "" end
            o.armed = false
            g.objects["weapon-" .. e] = { model = "weapon", pos = { o.pos[1], o.pos[2], o.pos[3] } }
            return "weapon-" .. e
        end,
        ["ENTITY::GET_ENTITY_ROTATION"] = function(e, order) local o = who(e) check(order == 2) if o.rot then return o.rot[1], o.rot[2], o.rot[3] end return 0, 0, o.heading or 0 end,
        ["PED::SET_PED_MAX_TIME_UNDERWATER"] = function(e, seconds) check(e == g.ped or who(e)) g.breath[e] = seconds end,
        ["CAMERA::SHAKE_GAMEPLAY_CAM"] = function(_, k) check(k > 0 and k <= 0.3, "shakes too hard") table.insert(g.shaken, k) end,
        ["MISC::SET_TIME_SCALE"] = function(v) check(v > 0 and v <= 1, "time scale") g.scale = v g.scales = (g.scales or 0) + 1 end,
        ["GRAPHICS::USE_PARTICLE_FX_ASSET"] = function(h) g.asset = h end,
        ["GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD"] = function(h, x, y, z)
            check(g.asset, "no asset for the effect")
            g.asset = nil
            table.insert(g.puffs, { effect = h, at = { x, y, z }, time = g.time })
            return 1
        end,
        ["EVENT::ADD_SHOCKING_EVENT_AT_POSITION"] = function(_, x, y, z) table.insert(g.shocks, { x, y, z }) return 1 end,
        ["ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME"] = function(e, h)
            if who(e).car then -- o.two: it has no doors behind
                for _, name in ipairs({ "door_dside_r", "door_pside_r" }) do
                    if vise.joaat(name) % 4294967296 == h % 4294967296 then return who(e).two and -1 or 7 end
                end
                return -1
            end
            local want = vise.joaat("SKEL_Spine3")
            return h == (want >= 2147483648 and want - 4294967296 or want) and not opts.boneless and 24 or -1
        end,
        -- opts.slips: the game does nothing.
        ["ENTITY::ATTACH_ENTITY_TO_ENTITY"] = function(e, on, index, x, y, z, a, b, c)
            check(object(e) and (index >= 0 or index == -1 and who(on).car) and x - x + y - y + z - z + a - a + b - b + c - c == 0, "attached something else")
            who(on)
            if not opts.slips then object(e).on, object(e).offset, object(e).turn = on, { x, y, z }, { a, b, c } end
        end,
        ["ENTITY::DETACH_ENTITY"] = function(e) check(object(e)) object(e).on = nil end,
        ["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function(_, h, v) check(v >= -1 and v <= 1) g.pushed[h] = { v = v, time = g.time } return true end,
        ["PAD::DISABLE_CONTROL_ACTION"] = function(_, h) g.blocked, g.stopped[h] = (g.blocked or 0) + 1, g.time end,
        ["PLAYER::PLAYER_PED_ID"] = function() return g.ped end,
        ["ENTITY::GET_ENTITY_COORDS"] = function(e) local p = (object(e) or who(e)).pos return p[1], p[2], p[3] end,
        ["ENTITY::DOES_ENTITY_EXIST"] = function(e) return e == g.ped or g.others[e] ~= nil or object(e) ~= nil end,
        ["PED::GET_PED_NEARBY_PEDS"] = list(false),
        ["PED::GET_PED_NEARBY_VEHICLES"] = list(true),
        ["PED::IS_PED_DEAD_OR_DYING"] = function(e) return who(e).hp == 0 end,
        ["PED::IS_PED_GETTING_INTO_A_VEHICLE"] = function(e) return who(e).boarding == true end,
        ["PED::IS_PED_BEING_JACKED"] = function(e) return who(e).jacked == true end,
        ["PED::IS_PED_IN_ANY_VEHICLE"] = function(e) return who(e).riding == true end,
        ["PED::IS_PED_RAGDOLL"] = function(e) return who(e).limp == true end,
        ["PED::_REQUEST_RAGDOLL_FOR_PED"] = function(e, how) check(how[0] == 0x4349E22B) who(e).limp = true return true end,
        ["PED::GET_PED_MAX_HEALTH"] = function(e) return 200 end,
        ["ENTITY::GET_ENTITY_HEALTH"] = function(e) return who(e).hp end,
        ["ENTITY::SET_ENTITY_HEALTH"] = function(e, hp, by)
            check(by == g.ped and (e ~= g.ped or hp > g.hp), "who hurt whom") -- the player only gets health back
            check(hp == math.floor(hp), "health is a whole number")
            who(e).hp = hp
        end,
        -- `shoots`: seconds between the shots of somebody, or true; `attacks`: they are out to get the player.
        ["PED::IS_PED_SHOOTING"] = function(e)
            local every = who(e).shoots
            return every ~= nil and every ~= false and not opts.quiet_guns and g.time % (every == true and 0.35 or every) < 1 / (opts.fps or 60)
        end,
        ["PED::IS_PED_IN_COMBAT"] = function(e, other)
            if other == g.ped then return who(e).attacks == true end
            who(other)
            return who(e).fights == other
        end,
        ["ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY"] = function(e, by, a, b)
            check(a == false and b == false)
            who(by)
            if e == g.ped then return g.wounds[by] == true end
            return who(e).struck == by
        end,
        ["ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY"] = function(e) if e == g.ped then g.wounds = {} else who(e).struck = nil end end,
        ["PED::GET_PED_RELATIONSHIP_GROUP_HASH"] = function(e) check(not who(e).car) return who(e).law and 0xA49E591C or 0x02B8FA80 end,
        ["PLAYER::GET_PLAYER_WANTED_LEVEL"] = function(e) check(e == g.ped) return g.stars or 0 end,
        ["PLAYER::SET_PLAYER_WANTED_LEVEL"] = function(e, n)
            check(e == g.ped and n >= 1 and n <= 5 and g.ignored ~= true and g.free_of_police ~= true, "stars for somebody whom nobody sees")
            g.stars = n
        end,
        ["PLAYER::REPORT_POLICE_SPOTTED_PLAYER"] = function(e, n) check(e == g.ped and n == 0) g.spotted = (g.spotted or 0) + 1 end,
        ["PED::SET_PED_MOVE_RATE_OVERRIDE"] = function(e, rate) who(e).pace = rate end,
        ["WEAPON::_GET_DEFAULT_UNARMED_WEAPON_HASH"] = function() return 77 end,
        ["WEAPON::SET_CURRENT_PED_WEAPON"] = function(e, w) if e == g.ped then g.weapon = w else who(e).weapon = w end end,
        ["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(e, x, y, z, a, b, c)
            check(a == false and b == false and c == false, "a flag that clears the area")
            check(x - x == 0 and y - y == 0 and z - z == 0, "bad place")
            if e == g.ped and g.inside then
                if opts.sits_fast then return end
                g.others[g.inside].vel = { 0, 0, 0 } -- at worst it stops with them
                g.get_out()
            end
            if object(e) then object(e).pos = { x, y, z } else who(e).pos = { x, y, z } g.handled[e] = (g.handled[e] or 0) + 1 end
        end,
        ["ENTITY::GET_ENTITY_HEADING"] = function(e) local o = who(e) return o == g and g.heading or o.heading or 0 end,
        -- What people are told to do; they do it in g.run. opts.stubborn: nobody walks to a place.
        ["TASK::TASK_GO_STRAIGHT_TO_COORD"] = function(e, ...)
            local v = {}
            for i, word in ipairs({ ... }) do
                local high, low = word:match("^0x(%x%x%x%x%x%x%x%x)(%x%x%x%x%x%x%x%x)$")
                v[i * 8 - 8], v[i * 8 - 4] = tonumber(low, 16), tonumber(high, 16)
            end
            local function f(at) local cell = ffi.new("union { float f; uint32_t u; }") cell.u = v[at] return cell.f end
            check(e ~= g.ped and select("#", ...) == 10 and (f(16) == 1 or f(16) == 2) and v[20] == 6000 and f(32) == 40000 and v[12] == 0 and v[72] == 0, "a bad way")
            local o = who(e)
            check(math.abs(f(8) - o.pos[3]) < 3, "to a place far up or down")
            o.task, o.orders = { kind = "go", to = { f(0), f(4), f(8) }, pace = f(16) }, (o.orders or 0) + 1
        end,
        ["TASK::TASK_STAND_STILL"] = function(e, ms) check(e ~= g.ped and ms == -1) who(e).task = { kind = "stand" } end,
        ["TASK::TASK_WANDER_STANDARD"] = function(e) check(e ~= g.ped) who(e).task = { kind = "wander" } end,
        ["TASK::TASK_COMBAT_PED"] = function(e, foe) check(e ~= g.ped and foe ~= e and foe ~= g.ped) who(foe) who(e).task = { kind = "fight", foe = foe } end,
        ["TASK::TASK_FLEE_COORD"] = function(e, x, y, z, a, b) check(e ~= g.ped and not who(e).car and a == 4 and b == 0 and x - x == 0 and z - z == 0) who(e).task = { kind = "flee", from = { x, y, z } } end,
        ["AUDIO::PLAY_PAIN"] = function(e, what, a, b, c) check(e ~= g.ped and what == 7 and a == 0 and b == false and c == false) who(e).yells = (who(e).yells or 0) + 1 end,
        ["PLAYER::SET_EVERYONE_IGNORE_PLAYER"] = function(e, on) check(e == g.ped) g.ignored = on g.ignores = (g.ignores or 0) + 1 end,
        ["PLAYER::SET_POLICE_IGNORE_PLAYER"] = function(e, on) check(e == g.ped) g.free_of_police = on end,
        -- opts.solid_things: they cannot be faded.
        ["ENTITY::SET_ENTITY_ALPHA"] = function(e, a, b) check(object(e) and a == math.floor(a) and a >= 0 and a <= 255 and b == false, "bad alpha") if not opts.solid_things then object(e).alpha = a end end,
        ["ENTITY::RESET_ENTITY_ALPHA"] = function(e) check(object(e)) object(e).alpha = nil end,
        ["ENTITY::GET_ENTITY_ALPHA"] = function(e) return object(e) and object(e).alpha or 255 end,
        ["PED::IS_PED_HUMAN"] = function(e) return who(e).animal ~= true end,
        ["ENTITY::IS_ENTITY_A_MISSION_ENTITY"] = function(e) return who(e).needed == true or who(e).kept == true end,
        ["ENTITY::SET_ENTITY_HEADING"] = function(e, h) check(e == g.ped and h - h == 0) g.heading = h end,
        ["ENTITY::GET_ENTITY_VELOCITY"] = function(e) local v = who(e).vel return v[1], v[2], v[3] end,
        ["ENTITY::SET_ENTITY_VELOCITY"] = function(e, x, y, z) who(e).vel = { x, y, z } end,
        ["ENTITY::SET_ENTITY_VISIBLE"] = function(p, v) g.visible[p] = v end,
        ["ENTITY::IS_ENTITY_VISIBLE"] = function(p) return g.visible[p] ~= false end,
        ["PED::IS_PED_SWIMMING"] = function(e)
            -- `opts.swims_from`: how deep the water is in which the game itself makes the player swim.
            if e == g.ped and opts.swims_from and opts.water and g.pos[2] >= opts.water[1] then return opts.water[2] - (g.pos[3] - 1) > opts.swims_from end
            return who(e).swims == true
        end,
        ["ENTITY::SET_ENTITY_INVINCIBLE"] = function(p, v) g.invincible[p] = v end,
        ["ENTITY::FREEZE_ENTITY_POSITION"] = function(e, v) if object(e) then object(e).frozen = v else who(e).frozen = v end end,
        ["ENTITY::SET_ENTITY_COLLISION"] = function(e, v) if object(e) then object(e).solid = v else who(e).solid = v end end,
        ["ENTITY::IS_ENTITY_ATTACHED"] = function(e) if object(e) then return object(e).on ~= nil end return g.carried == true end,
        ["ENTITY::IS_ENTITY_IN_AIR"] = function() return g.air end,
        ["PED::IS_PED_ON_FOOT"] = function() return g.foot end,
        ["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(ax, ay, az, bx, by, bz, what, me)
            check(me == g.ped, "the ray does not leave out the player")
            if opts.no_rays then return 0 end
            local a, b = { ax, ay, az }, { bx, by, bz }
            local p, n = (math.floor(what / 2) % 2 == 1 and cast_cars or cast)(a, b)
            if opts.skin and math.floor(what / 2) % 2 == 1 then -- rays hit vehicles as they are drawn
                local best = p and Gait.len(Gait.sub(p, a)) / Gait.len(Gait.sub(b, a)) or 2
                for _, o in pairs(g.others) do
                    if o.car then
                        local at, k, way = into_sheet(o, a, b)
                        if at and k < best then p, n, best = at, way, k end
                    end
                end
            end
            table.insert(rays, { p = p, n = p and opts.normal or n }) -- opts.normal: the way out the game tells of every place
            return #rays
        end,
        ["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(id, hit, at, normal)
            local r = rays[id]
            hit[0] = r.p and 1 or 0
            for i = 1, 3 do
                at[i * 4 - 4] = r.p and r.p[i] or 0
                normal[i * 4 - 4] = r.p and r.n[i] or 0
            end
            return 2
        end,
        ["WATER::GET_WATER_HEIGHT"] = function(x, y, z, out)
            if opts.water == nil or y < opts.water[1] then return false end
            out[0] = opts.water[2]
            return true
        end,
        ["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function() return g.pitch, 0, g.yaw end,
        ["CAMERA::GET_GAMEPLAY_CAM_FOV"] = function() return 50 end,
        ["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function() return g.pos[1], g.pos[2] - 4, g.pos[3] + 1 end,
        ["CAMERA::CREATE_CAMERA_WITH_PARAMS"] = function()
            if opts.no_camera then return 0 end
            check(g.cams == 0, "a second camera")
            g.cams = 1
            return 7
        end,
        ["CAMERA::DESTROY_CAM"] = function(c) check(c == 7 and g.cams == 1, "no such camera") g.cams = 0 end,
        ["CAMERA::SET_CAM_COORD"] = function(_, x, y, z) check(x - x == 0 and y - y == 0 and z - z == 0) g.cam = { x, y, z } end,
        ["CAMERA::SET_CAM_ROT"] = function(_, x, _, z, order) check(order == 2 and x - x == 0 and z - z == 0) g.cam_rot = { x, z } end,
        ["CAMERA::SET_CAM_FOV"] = function(_, v) check(v > 10 and v < 130) g.cam_fov = v end,
        ["CAMERA::RENDER_SCRIPT_CAMS"] = function(on) g.filmed = on end,
        ["GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD"] = function(x, y, z, ox, oy)
            local eye, pitch, yaw, fov = { g.pos[1], g.pos[2] - 4, g.pos[3] + 1 }, g.pitch, g.yaw, 50
            if g.filmed then eye, pitch, yaw, fov = g.cam, g.cam_rot[1], g.cam_rot[2], g.cam_fov end
            local f = { -math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch) }
            local r = { math.cos(yaw), math.sin(yaw), 0 }
            local d = Gait.sub({ x, y, z }, eye)
            local deep = Gait.dot(d, f)
            if deep < 0.1 then return false end
            local k = 0.5 / math.tan(math.rad(fov) / 2) / deep
            local w, h = vise.ui.viewport_size()
            ox[0], oy[0] = 0.5 + Gait.dot(d, r) * k * h / w, 0.5 - Gait.dot(d, Gait.cross(r, f)) * k
            return ox[0] >= 0 and ox[0] <= 1 and oy[0] >= 0 and oy[0] <= 1
        end,
    }
    -- What is drawn in a frame, for the tests and for tests/screen.lua.
    local function record(...) table.insert(g.drawn, { ... }) end
    local function numbers(name, call, n, least, most)
        if n < least or n > most then error(name .. " arguments", 3) end
        for i = 2, n + 1 do
            local v = call[i]
            if type(v) ~= "number" or v - v ~= 0 then error(name .. " got a bad number", 3) end
        end
    end
    local function note_text(text)
        check(not text:find("[^\32-\126]"), "the loader has no letters for " .. text)
        g.texts[text] = true
    end
    local wants = {} -- signature -> how many values it takes
    vise = {
        native = {
            available = function() return true end,
            handle_valid = function(h) return h ~= nil and h ~= "" end,
            call = function(name, sig, ...)
                g.calls[name] = (g.calls[name] or 0) + 1
                -- The number of values must match the signature, as VISE demands.
                local want = wants[sig]
                if want == nil then
                    want = 0
                    for token in sig:match("^(.-)%->"):gmatch("[^,]+") do want = want + (token == "v3" and 3 or 1) end
                    wants[sig] = want
                end
                if select("#", ...) ~= want then error(name .. ": wrong number of arguments") end
                if natives[name] then return natives[name](...) end
            end,
        },
        memory = { read = function(at) return g.memory[at] end },
        perf = { now_ms = function() return g.time * 1000 end },
        anim = not opts.old_host and {
            ik_flags = { DISABLE_LEG_IK = 1 },
            request_dict = function(name)
                if name:find("@", 1, true) then g.dicts[name] = g.dicts[name] or g.time + 0.3 return true end -- the game's own
                check(#vim.fn.glob("stream/*/" .. name .. ".zcd", true, true) == 1, "no clip file " .. name)
                if opts.clips ~= "none" then g.dicts[name] = g.dicts[name] or g.time + (opts.clip_wait or 0.3) end
                return true
            end,
            has_dict_loaded = function(name) return g.dicts[name] ~= nil and g.time >= g.dicts[name] end,
            play = function(e, dict, name, how)
                if dict:find("@", 1, true) then
                    check(e ~= g.ped and how.upper_body and how.auto_request and (how.loop == true) ~= (how.hold_last_frame == true), "bad clip of the game's")
                    who(e).borrowed = dict .. " " .. name
                    return { status = "playing" }
                end
                check(dict == name and how.start_phase >= 0 and how.start_phase <= 1 and how.rate > 0.5 and how.rate < 1.5 and not how.hold_last_frame and not how.loop, "bad clip")
                check((how.upper_body == true) == (how.secondary == true) and (how.upper_body or who(e).frozen or e ~= g.ped or name == "kz_slam" or name == "jd_ring"), "he slides over the ground in " .. name)
                check(clip_seconds(name), "nobody knows the clip " .. name)
                g.clips[e] = { name = name, at = g.time - how.start_phase * (clip_seconds(name) or 0), upper = how.upper_body, phase = how.start_phase, asks = (g.clips[e] and g.clips[e].asks or 0) + 1, dropped = g.no_clips }
                return { status = "playing" }
            end,
            is_playing = function(e, dict, name) return g.runs(e) and g.clips[e].name == name end,
            stop = function(e, dict, name)
                if dict:find("@", 1, true) then
                    if who(e).borrowed == dict .. " " .. name then who(e).borrowed = nil end
                    return true
                end
                if opts.clips ~= "dead" and g.clips[e] and g.clips[e].name == name then g.clips[e] = nil end
                return true
            end, -- "dead": not even that
        } or nil,
        input = {
            -- As in the loader (plugins/luau/src/plugin.cpp, v0.9.10): true all through the frame in which
            -- the key went down; a key that is asked about for the first time counts as up before.
            just_pressed = function(k)
                check(type(k) == "number", "the mod asks for keys by number")
                if g.watched[k] == nil then g.watched[k] = { before = false, now = g.down[k] == true } end
                g.asked[k] = true
                return g.watched[k].now and not g.watched[k].before
            end,
            is_down = function(k) return g.down[k] == true end,
        },
        events = { on = function(n, f) g.events[n] = f end },
        ui = {
            on_hud = function(f) g.hud = f end,
            viewport_size = function() return 1920, 1080 end,
            draw_line = function(...)
                record("line", ...)
                numbers("draw_line", g.drawn[#g.drawn], select("#", ...), 9, 9)
                g.lines = g.lines + 1
            end,
            draw_rect = function(...)
                record("rect", ...)
                numbers("draw_rect", g.drawn[#g.drawn], select("#", ...), 8, 9)
            end,
            draw_text = function(...)
                check(select("#", ...) == 7, "draw_text arguments")
                note_text(select(3, ...))
                record("text", ...)
            end,
            measure_text = function(text) return 7 * #text, 13 end,
            draw_text_px = not opts.plain_text and function(...)
                check(select("#", ...) == 10, "draw_text_px arguments")
                note_text(select(3, ...))
                record("text_px", ...)
                return true
            end or nil,
        },
        audio = {
            listener = function(x, y, z, yaw) g.ear = { x, y, z, yaw } end,
            play_at = function(file, x, y, z, how)
                if opts.no_sound then error("no device") end
                check(how.volume > 0 and how.volume <= 4 and x - x == 0, "bad sound")
                -- As the loader does it: "@/" is the package, anything else the folder of the scripts.
                local f = io.open(file:match("^@/") and "packages/astrolabe/" .. file:sub(3) or "scripts/" .. file, "rb")
                check(f, "no file " .. file)
                local size
                if f then
                    size = f:seek("end")
                    f:close()
                end
                table.insert(g.sounds, file:match("sounds/([%a/]+)[_%d]*%.wav$"))
                g.files[file:match("sounds/([%w_/]+%.wav)$")] = true
                -- Every sound is as long as its file.
                g.playing[#g.sounds] = { name = g.sounds[#g.sounds], ends = g.time + (size - 44) / 88200, at = { x, y, z } }
                return #g.sounds
            end,
            move = function(id, x, y, z)
                local p = g.playing[id]
                if p == nil or p.ends < g.time then return false end
                p.at = { x, y, z }
                return true
            end,
            stop = function(id) g.playing[id] = nil end,
        },
        storage = {
            get = function(k) return g.stored and g.stored[k] end,
            set = function(k, v)
                g.stored = g.stored or {}
                g.stored[k] = v
                if type(v) == "table" then
                    g.stored[k] = {}
                    for a, b in pairs(v) do g.stored[k][a] = b end
                end
            end,
        },
        mm3_64 = function(name) return name end,
        on_tick = function(f) g.tick = f end,
        on_unload = function(f) g.unload = f end,
        log = function(m) table.insert(g.log, m) end,
        joaat = function(name) -- the same number for the same name, that is all
            local n = 7
            for k = 1, #name do n = (n * 31 + name:byte(k)) % 4294967296 end
            return n
        end,
    }
    load_lib()
    if opts.before then opts.before(require("@/roster")) end -- changes the aliens before the mod sees them
    script("main.luau")
    -- `each` runs every frame, before the mod. W walks the player north at 5 m/s, S south.
    function g.run(seconds, each)
        local fps = opts.fps or 60
        for _ = 1, math.max(1, math.floor(seconds * fps + 0.5)) do
            if each then each() end
            if opts.gravity and not g.frozen then
                -- Falls, and stops on whatever is below.
                local floor = cast(g.pos, { g.pos[1], g.pos[2], g.pos[3] - 1.02 })
                g.air = floor == nil or g.vel[3] > 0.5
                if g.air then
                    g.vel[3] = g.vel[3] - 9.8 / fps
                    g.pos = { g.pos[1] + g.vel[1] / fps, g.pos[2] + g.vel[2] / fps, g.pos[3] + g.vel[3] / fps }
                    local ground = cast({ g.pos[1], g.pos[2], g.pos[3] + 1 }, { g.pos[1], g.pos[2], g.pos[3] - 1 })
                    if ground then g.pos[3] = ground[3] + 1 end
                end
            end
            if not g.frozen and not g.air then
                -- opts.arrows: the game has walking on the arrow keys.
                local v = g.down[opts.arrows and KEY.UP or KEY.W] and 5 or g.down[opts.arrows and KEY.DOWN or KEY.S] and -5 or 0
                if (g.stopped[0xFDA83190] or -1) > g.time - 1.5 / fps then v = 0 end
                -- What the mod presses for the player: 1 is back.
                local push = g.pushed[0xFDA83190]
                if push and push.time > g.time - 1.5 / fps then v = -5 * push.v end
                -- opts.runs: walks this fast whatever the mod asks for, as the real game does.
                if opts.runs then v = v / 5 * opts.runs end
                g.vel = { 0, v, 0 }
                g.pos[2] = g.pos[2] + v / fps
            end
            g.arrive(1)
            for _, o in pairs(g.others) do
                local task = not o.limp and not o.frozen and not o.riding and o.hp ~= 0 and o.task or {}
                local d = task.kind == "go" and not opts.stubborn and Gait.sub(task.to, o.pos) or task.kind == "flee" and Gait.sub(o.pos, task.from) or task.kind == "fight" and g.others[task.foe] and Gait.sub(g.others[task.foe].pos, o.pos)
                if d and Gait.len({ d[1], d[2], 0 }) > 0.8 then
                    d = Gait.norm({ d[1], d[2], 0 })
                    local v = (task.kind == "go" and (task.pace == 2 and 3.6 or 1.5) or 4) / fps
                    if not cast(o.pos, Gait.add(o.pos, d, v + 0.3)) then o.pos = Gait.add(o.pos, d, v) end
                    o.heading = math.atan2(-d[1], d[2])
                end
            end
            -- opts.moves: cars and limp people fly, fall, slide and stop at walls.
            for _, o in pairs(opts.moves and g.others or {}) do
                if (o.car or o.limp) and not o.frozen then
                    local low = o.car and 0.7 or 0.3
                    if o.spin and o.driven and o.driven > g.time - 1.5 / fps then o.heading = (o.heading or 0) + o.spin[3] / fps end
                    if o.seats then
                        for n, e in pairs(o.seats) do
                            local p = g.others[e]
                            if p and p.leaves and g.time > p.leaves + 0.8 then o.seats[n], p.riding, p.pos = nil, false, { o.pos[1] - 1.6, o.pos[2], 1 } end
                        end
                    end
                    if o.pos[3] > low + 0.02 or o.vel[3] > 0 then
                        o.vel[3] = o.vel[3] - 9.8 / fps
                    else
                        local v = math.sqrt(o.vel[1] ^ 2 + o.vel[2] ^ 2)
                        local k = math.max(0, 1 - (o.car and 7 or 12) / fps / math.max(v, 1e-6))
                        if g.inside and g.others[g.inside] == o and g.down[KEY.W] then k = v < 40 and 1 + 6 / fps / math.max(v, 0.1) or 1 end -- the engine
                        o.vel = { o.vel[1] * k, o.vel[2] * k, 0 }
                        if k > 1 and v < 0.1 then local a = o.rot and o.rot[3] or o.heading or 0 o.vel = { -math.sin(a) * 0.1, math.cos(a) * 0.1, 0 } end
                    end
                    local to = { o.pos[1] + o.vel[1] / fps, o.pos[2] + o.vel[2] / fps, math.max(low, o.pos[3] + o.vel[3] / fps) }
                    if Gait.len(Gait.sub(to, o.pos)) > 1e-6 and cast(o.pos, { to[1], to[2], o.pos[3] }) then o.vel = { 0, 0, o.vel[3] } else o.pos = to end
                end
            end
            if g.inside then
                if g.leaves and g.time > g.leaves + 0.8 then g.get_out() elseif g.others[g.inside] then g.pos = { unpack(g.others[g.inside].pos) } end
            end
            for _, o in pairs(g.objects) do
                if not o.frozen and not o.on and (o.fallen or 0) < 0.55 then o.pos[3], o.fallen = o.pos[3] - 0.1, (o.fallen or 0) + 0.1 end -- falls a little until it is held
            end
            g.time = g.time + 1 / fps
            for k, w in pairs(g.watched) do w.before, w.now = w.now, g.down[k] == true end
            g.asked = {}
            g.tick(1 / fps * (opts.world_time and g.scale or 1)) -- opts.world_time: the loader tells the time of the world, which can be slowed
            g.texts, g.drawn, g.lines = {}, {}, 0
            g.hud()
        end
    end
    local function number(key) return KEY[key] or type(key) == "number" and key or error("no key " .. tostring(key)) end
    function g.hold(key) g.down[number(key)] = true end
    function g.release(key) g.down[number(key)] = nil end
    -- Down for one frame, or for `seconds`, and up for one.
    function g.press(key, seconds)
        g.hold(key)
        g.run(seconds or 1 / 60)
        g.release(key)
        g.run(1 / 60)
    end
    -- The player stands beside the vehicle they were in.
    function g.get_out()
        local o = g.others[g.inside]
        if o then o.seats[-1], g.pos = nil, { o.pos[1] - 1.9, o.pos[2], 1 } end
        g.inside, g.riding, g.leaves = nil, false, nil
    end
    -- Where something is that is fastened to a vehicle, and its axes.
    function g.fastened(o)
        local axes = axes_of
        local on = g.others[o.on]
        local x, y, z = axes(on.rot or { 0, 0, on.heading or 0 })
        local function out(v) return Gait.add(Gait.add(Gait.add({ 0, 0, 0 }, x, v[1]), y, v[2]), z, v[3]) end
        local a, b, c = axes(o.turn)
        return Gait.add(on.pos, out(o.offset)), out(a), out(b), out(c)
    end
    -- A bullet of `by` reaches the player, if the game lets it.
    function g.shot(by, much)
        if (g.proofs[g.ped] or 0) % 2 == 1 then return false end
        g.hp, g.wounds[by] = g.hp - much, true
        return true
    end
    -- The objects that were asked for come `frames` nearer.
    function g.arrive(frames)
        for i = #g.coming, 1, -1 do
            local c = g.coming[i]
            c.wait = c.wait - frames
            if c.wait <= 0 then
                table.remove(g.coming, i)
                g.made = g.made + 1
                g.objects["object-" .. g.made] = { model = c.model, pos = c.pos }
            end
        end
    end
    -- How high the player's left or right ankle is, from their middle.
    function g.ankle(side) return g.skeleton[BONE_TAGS["SKEL_" .. side .. "_Foot"]][3] end
    function g.heard(name)
        local n = 0
        for _, s in ipairs(g.sounds) do if s == name then n = n + 1 end end
        return n
    end
    function g.logged(text)
        for _, m in ipairs(g.log) do if m:find(text, 1, true) then return m end end
    end
    function g.free() return g.solid and not g.frozen end
    -- Whether somebody plays a clip. `opts.clips`: "none" (the files are not there), "dead" (they run, but
    -- move nobody), "round" (they show everybody from behind); `opts.clip_wait`: seconds until they come.
    function g.runs(e)
        local c = g.clips[e]
        return c ~= nil and not c.dropped and g.dicts[c.name] ~= nil and g.time >= math.max(c.at + 0.05, g.dicts[c.name]) and g.time < c.at + (clip_seconds(c.name) or math.huge)
    end
    return g
end

local function size(map)
    local n = 0
    for _ in pairs(map) do n = n + 1 end
    return n
end

local function finish()
    print(string.format("%d tests, %d failed", count, failures))
    os.exit(failures == 0 and 0 or 1)
end

return {
    -- How many objects there are, or with `seen` how many are in sight, of models that begin with `prefix`; without
    -- a prefix all but the astrolabe.
    pieces = function(g, prefix, seen)
        local n = 0
        for h, o in pairs(g.objects) do
            local fits = prefix and o.model:sub(1, #prefix) == prefix or not prefix and o.model:sub(1, 3) ~= "as_"
            if fits and (not seen or g.visible[h]) then n = n + 1 end
        end
        return n
    end,
    test = test, check = check, near = near, world = world, start = start, spheres = SPHERES, finish = finish, count = size, KEY = KEY,
    BONE_TAGS = BONE_TAGS, UP = UP, NORTH = NORTH, GROUND = GROUND, HOUSE = HOUSE,
}
