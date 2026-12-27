-- What CAKIN can do: run at sixty metres a second, with lines of light behind him; go over water, fast or not; let the world creep
-- while he goes on as ever; strike whoever he passes, the harder the faster he is; be ten metres further on in a
-- moment; and run round a place until the air there turns with him. No bullet finds him while he is fast.
-- Call from vise.on_tick or on_unload only.

local Aim = require("@/aim")
local Anim = require("@/anim")
local Around = require("@/around")
local Film = require("@/film")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Keys = require("@/keys")
local Mover = require("@/mover")
local Powers = require("@/powers")
local Props = require("@/props")
local Racer = require("@/racer")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local Sprint = require("@/sprint")
local Whirl = require("@/whirl")
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local Rush = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local EMBER, PALE = { 255, 92, 44 }, { 255, 214, 160 }

local TOP, WALKS = 60, 6.4 -- metres a second: with Shift; what the game can do by itself
local CREEP_TOP = 11 -- metres a second he goes while the world creeps
local SKIMS = 9 -- metres a second he goes over water without Shift
local WADES, UNDER = 0.4, 2.0 -- metres of water over his soles from which on he steps up onto it; over his middle, from where he still gets up
local GLIDES = 0.3 -- seconds he goes on over water when no key is down: from one key to the next he does not go under
local SLOW, SLOW_AGAIN = 0.22, 0.25 -- how fast the world goes then; seconds after which the game is told once more
local FAST = 15 -- metres a second from which on no bullet finds him
local PROOF_AGAIN = 0.5 -- seconds after which the game is told once more
local STRIKES, REACH, REACH_CAR = 0.34, 1.7, 1.9 -- seconds an arm is out; metres to either side
local HELP = 5.5 -- metres he goes for somebody when he strikes from where he stands
local BLOW = 16 -- metres a second such a blow counts for
local DASH = 10 -- metres
local WHIRL_FAR, WHIRL_HELP = 14, 3.5 -- metres in front of him at most; metres beside the way he looks where he still goes for somebody
local LINE, LINE_FROM = 2.85, 14 -- metres of one piece of the lines behind him, as in model/cakin.py; metres a second from which on there are any
local LINES = { { side = 0.24, high = 1.12, back = 0.45, thick = "trail_a", thin = "trail_b" }, { side = -0.24, high = 1.12, back = 0.45, thick = "trail_a", thin = "trail_b" }, { side = 0.11, high = 0.34, back = 0.10, thick = "pale_a", thin = "pale_b" }, { side = -0.11, high = 0.34, back = 0.10, thick = "pale_a", thin = "pale_b" } }
local THICK, THIN = 0.20, 0.26 -- seconds a line stays, and is thin after that
local CLEAR = 2.6 -- metres round the eye of the camera: no line is there
local COPY, COPY_THIN = 0.13, 0.17 -- the same for his copies
local COPY_EVERY = 0.11 -- seconds from one to the next while he runs in circles
local FAR = { far = 5.0, up = 0.40 } -- the picture while he runs: further off and wider the faster he is

local P = Powers.new({
    { id = "power1", name = "Strike", wait = 0.38, cost = 0.03 },
    { id = "power2", name = "Slow time", wait = 0.4, drain = 0.11 },
    { id = "power3", name = "Dash", wait = 0.55, cost = 0.08 },
    { id = "ultimate", name = "Whirlwind", wait = 12, cost = 0.45 },
    { id = "sprint", name = "Run", wait = 0, drain = 0.05 },
})

Sound.takes("cakin", { enter = 2, step = 4, splash = 3, run = 2, start = 2, strike = 3, hit = 3, clang = 3, dash = 3, slow = 2, normal = 2, whirl = 2, crash = 2, skid = 2 })

local Stock = Props.new("CAKIN's lights", "cakin lights, build 1", "cakin", {
    { name = "spark", models = { "ck_spark" }, count = 12 }, { name = "pale_b", models = { "ck_pale_b" }, count = 14 }, { name = "pale_a", models = { "ck_pale_a" }, count = 14 },
    { name = "trail_b", models = { "ck_trail_b" }, count = 14 }, { name = "trail_a", models = { "ck_trail_a" }, count = 14 }, { name = "flash", models = { "ck_flash" }, count = 4 },
    { name = "gust_a", models = { "ck_gust_a" }, count = 7 }, { name = "gust_b", models = { "ck_gust_b" }, count = 9 }, { name = "gust_c", models = { "ck_gust_c" }, count = 9 }, { name = "glow", models = { "ck_glow_gust" }, count = 5 },
    { name = "dash_a", models = { "ck_dash_a" }, count = 3 }, { name = "dash_b", models = { "ck_dash_b" }, count = 4 },
})
-- Those that are seen when he comes out of the shell: they have to be there before him.
local Ghosts = Props.new("CAKIN's ghosts", "cakin ghosts, build 1", "cakin", { { name = "ghost_a", models = { "ck_ghost_a" }, count = 3 }, { name = "ghost_b", models = { "ck_ghost_b" }, count = 3 } })
local Glints = Sparks.new(Stock, 0.6, -9)

local age = 0
local sprint = nil -- he is carried: lib/sprint.luau
local phase, stepped = 0, 0 -- strides so far; how many half ones have been heard
local seen = nil -- what lib/racer.luau is told
local slow = nil -- { again, clock }: the world creeps
local spent = false -- it ended because he was tired: the key has to be let go first
local strike = nil -- { t, side, hit = {}, power }
local other_arm = false
local whirl = nil -- the air that turns: lib/whirl.luau
local circle = nil -- he runs round it: { t, from, at, angle, first, state }
local lines, copies, flashes, lamps = {}, {}, {}, {}
local marks = {} -- where each line behind him ends
local live = {} -- the piece of each line that goes along with him
local proof, proof_in = false, 0
local anchor = nil -- what the camera stays behind while he runs in circles
local startle_in, dust_in, blew, copy_in = 0, 0, 0, 0
local trembles, opens = 0, 0 -- seconds left
local told = {}
local clip = nil

local function random(from, to) return from + (to - from) * math.random() end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function lamp(at, colour, range, power, life) table.insert(lamps, { at = at, colour = colour, range = range, power = power, t = 0, life = life }) end
local function dust(at, size) Fx.puff("sp_interaction_ground_dust_med", at, size, "exp_core") end
local function spray(at, size) Fx.puff("ped_splash_in_huge", at, size) end

-- What he can run on: the ground and what stands on it, and the top of water. The third answer is true for water.
-- He runs over a car, and into a lorry; but not while his arm is out: then it is they who fly.
local function surface(a, b)
    local p, n
    if strike then p, n = Game.ray(a, b) else p, n = Game.ray_cars(a, b) end
    if a[3] - b[3] < 0.1 or math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) > (a[3] - b[3]) then return p, n end
    local top = Game.water_level(b, a[3] - b[3])
    if top and top < a[3] and top > (p and p[3] or b[3]) then
        local k = (a[3] - top) / (a[3] - b[3])
        return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, top }, UP, true
    end
    return p, n
end

-- How high the water is that he can step up onto from where he is, or nil.
local function water_over(at)
    local top = Game.water_level(at, UNDER + 1)
    if top == nil or top < at[3] - FEET + WADES or top > at[3] + UNDER then return nil end
    if Game.ray_cars(at, { at[1], at[2], top + 2 }) then return nil end -- there is no room for him up there
    local below = { at[1], at[2], at[3] - FEET - 0.3 }
    local floor, ground = Game.ray_cars(at, below), Game.ray(at, below)
    if floor and (ground == nil or floor[3] > ground[3] + 0.05) then return nil end -- he stands in a boat
    return top
end

-- Where the keys ask to go, level; nil when none is held.
local function wish(keys)
    local right, ahead = keys.way()
    if right == 0 and ahead == 0 then return nil end
    local _, dir = Aim.look()
    if dir == nil then return nil end
    local f = level(dir)
    return norm({ f[1] * ahead + f[2] * right, f[2] * ahead - f[1] * right, 0 })
end

local function facing(ped)
    local yaw = Game.heading(ped) or 0
    return { -math.sin(yaw), math.cos(yaw), 0 }
end

-- The lines behind him ------------------------------------------------------------------------

local function line_axes(way)
    local x = norm(cross(way, math.abs(way[3]) < 0.95 and UP or { 1, 0, 0 }))
    return x, way, cross(x, way)
end

local function draw_line(group, a, b)
    local piece = Stock.take(group)
    if piece == nil then return nil end
    local x, y, z = line_axes(norm(sub(b, a)))
    Stock.put(piece, Gait.mix(a, b, 0.5), x, y, z)
    return piece
end

local function tick_lines(feet, way, speed, dt)
    local eye = Film.seen_from() or Film.eye()
    for i = #lines, 1, -1 do
        local l = lines[i]
        l.t = l.t + dt
        if l.t > THICK and not l.old then
            Stock.give(l.piece)
            l.old, l.piece = true, draw_line(l.thin, l.a, l.b)
        end
        if l.t > THICK + THIN or eye and len(sub(Gait.mix(l.a, l.b, 0.5), eye)) < CLEAR then
            Stock.give(l.piece)
            table.remove(lines, i)
        end
    end
    if feet == nil or speed < LINE_FROM then
        for i in pairs(live) do Stock.give(live[i]) end
        marks, live = {}, {}
        return
    end
    local side = { way[2], -way[1], 0 }
    for i, l in ipairs(LINES) do
        local now = add(add(add(feet, side, l.side), UP, l.high), way, -l.back)
        local last = marks[i] or now
        local d = sub(now, last)
        for _ = 1, 8 do -- the longest way in a frame: more is a leap from one place to another
            if len(d) < LINE then break end
            local to = add(last, norm(d), LINE)
            table.insert(lines, { t = 0, a = last, b = to, thin = l.thin, piece = draw_line(l.thick, last, to) })
            last = to
            d = sub(now, last)
        end
        marks[i] = len(d) < LINE and last or now
        live[i] = live[i] or Stock.take(l.thick)
        local x, y, z = line_axes(len(d) > 0.3 and norm(d) or way)
        Stock.put(live[i], add(now, y, -LINE / 2), x, y, z)
    end
end

-- His copies -----------------------------------------------------------------------------------

-- `sort`: "ghost", standing, or "dash". `feet`: where; he looks along `way`. `stays`: seconds more than usual.
local function copy(sort, feet, way, wait, stays)
    table.insert(copies, { sort = sort, at = add(feet, UP, FEET), way = way, t = -(wait or 0), stays = stays or 0 })
end

local function tick_copies(dt)
    for i = #copies, 1, -1 do
        local c = copies[i]
        local stock = c.sort == "ghost" and Ghosts or Stock
        c.t = c.t + dt
        local stage = c.t < 0 and "" or c.t < COPY + c.stays and "_a" or c.t < COPY + COPY_THIN + c.stays and "_b" or nil
        if stage ~= c.stage then
            stock.give(c.piece)
            c.stage, c.piece = stage, stage and stage ~= "" and stock.take(c.sort .. stage) or nil
        end
        if stage == nil then
            table.remove(copies, i)
        elseif c.piece then
            local x = { c.way[2], -c.way[1], 0 }
            local off = c.stays > 0 and 0.035 * math.sin(age * 61 + i * 2) or 0 -- one that stays trembles like him
            stock.put(c.piece, add(c.at, x, off), x, c.way, UP)
        end
    end
end

-- Striking -------------------------------------------------------------------------------------

local function begin_strike(ped, at)
    P.use("power1")
    other_arm = not other_arm
    strike = { t = 0, side = other_arm and 1 or -1, hit = {}, last = at }
    Sound.play("cakin/strike", at)
    if sprint and sprint.speed > WALKS + 1 then return end
    -- From where he stands he is with them at once.
    local _, dir = Aim.look()
    local way = dir and level(dir) or facing(ped)
    local best, near = nil, HELP + 1
    for _, o in ipairs(Around.cone(at, way, HELP, 2.4)) do
        if o.far < near then best, near = o, o.far end
    end
    if best then way = level(sub(best.at, at)) end
    strike.power = BLOW
    return way, best and math.max(0.6, near - 0.9) or 1.6
end

local function hit(o, way, speed)
    local k = math.min(1, speed / TOP)
    local side = level(add(sub(o.at, strike.last), way, -dot(sub(o.at, strike.last), way)))
    if o.car then
        Harm.hurt(o, 0.06 + 0.60 * k)
        Harm.throw(o, add(add(add({ 0, 0, 0 }, way, 1.5 + 17 * k), side, 2 * k), UP, 0.6 + 4 * k))
        Sound.play("cakin/clang", o.at, 0.7 + 0.5 * k)
        Fx.puff("col_bang_metal", o.at, 0.8 + 1.2 * k)
    else
        Harm.hurt(o, 0.20 + 0.95 * k)
        Harm.throw(o, add(add(add({ 0, 0, 0 }, way, 3 + 25 * k), side, 1 + 3 * k), UP, 2 + 5 * k))
        Sound.play("cakin/hit", o.at, 0.7 + 0.5 * k)
    end
    local x = { way[2], -way[1], 0 }
    local piece = Stock.take("flash")
    if piece then table.insert(flashes, { piece = piece, t = 0, at = add(o.at, UP, 0.25), x = x, y = way }) end
    for _ = 1, 3 do Glints.add(add(o.at, UP, 0.3), add(add({ random(-3, 3), random(-3, 3), random(0, 4) }, way, 4 + 12 * k), UP, 1), random(0.2, 0.45), { "spark" }) end
    lamp(add(o.at, UP, 0.4), PALE, 5, 35 + 40 * k, 0.18)
    Fx.shake(0.2 + 0.6 * k)
    Fx.startle(o.at, 20)
end

local function tick_strike(ped, dt, at)
    local s = strike
    s.t = s.t + dt
    local way = sprint and sprint.way or facing(ped)
    local speed = s.power or sprint and sprint.speed or 0
    for _, o in ipairs(Around.passed(s.last, at, REACH)) do
        local d = sub(o.at, s.last)
        local far = len({ d[1], d[2], 0 })
        if not s.hit[o.e] and (not o.car or far < REACH_CAR + 1.5 + len(sub(at, s.last))) then
            s.hit[o.e] = true
            hit(o, way, speed)
        end
    end
    s.last = at
    if s.t >= STRIKES then strike = nil end
end

-- The whirlwind --------------------------------------------------------------------------------

-- Returns why there cannot be one, or nil.
local function begin_whirl(ped, at)
    local target, dir = Aim.target(at, WHIRL_FAR)
    if target == nil then return nil end
    local way = level(dir)
    local far = dot(sub(target, at), way)
    -- Round whoever is there: the nearest to where he looks.
    local best = WHIRL_HELP
    for _, o in ipairs(Around.cone(at, way, WHIRL_FAR + 4, WHIRL_HELP)) do
        local d = sub(o.at, at)
        local aside = len(sub({ d[1], d[2], 0 }, { way[1] * dot(d, way), way[2] * dot(d, way), 0 }))
        if aside < best then best, far = aside, dot(d, way) end
    end
    far = math.max(Whirl.CIRCLE + 1.4, math.min(WHIRL_FAR, far))
    local eye = add(at, UP, 0.4)
    local wall = Game.ray(eye, add(eye, way, far + Whirl.CIRCLE))
    if wall then far = math.min(far, len(sub(wall, eye)) - Whirl.CIRCLE - 0.4) end
    if far < 0.6 then return "No room for a whirlwind here" end
    local middle = add(at, way, far)
    local foot = surface(add(middle, UP, 2.5), add(middle, UP, -6))
    if foot == nil then return "No room for a whirlwind here" end
    P.use("ultimate")
    local first = math.atan2(at[2] - foot[2], at[1] - foot[1])
    circle = { t = 0, at = foot, first = first, angle = first, feet = add(at, UP, -FEET), r = far, way = way }
    circle.home = circle.feet
    anchor = at
    Sound.play("cakin/dash", at)
    Sound.speak("cakin/whirl", foot)
    return nil
end

local function end_circle(ped)
    if circle == nil then return end
    circle = nil
    Mover.free({ 0, 0, 0 })
end

local ROUND, ROUNDS = 46, 2.0 -- metres a second he goes round; seconds
local function tick_circle(ped, dt)
    local c = circle
    c.t = c.t + dt
    local before = c.feet
    -- In to the circle first, then round it, and out of it where he came from.
    c.r = c.r > Whirl.CIRCLE and math.max(Whirl.CIRCLE, c.r - ROUND * dt) or c.r < Whirl.CIRCLE and math.min(Whirl.CIRCLE, c.r + 12 * dt) or c.r
    local near = math.abs(c.r - Whirl.CIRCLE) < 0.01
    if near then
        c.angle = c.angle - ROUND / Whirl.CIRCLE * dt
        if whirl == nil then
            whirl = Whirl.new(Stock, c.at, c.way)
            lamp(add(c.at, UP, 1), EMBER, 9, 60, 0.6)
        end
    end
    local out = { math.cos(c.angle), math.sin(c.angle), 0 }
    local r = c.r
    local middle = add(c.at, UP, 0.9)
    local wall = near and Game.ray(middle, add(middle, out, r + 0.6))
    if wall then r = math.max(0.8, len(sub(wall, middle)) - 0.6) end
    local place = add(c.at, out, r)
    local foot = surface({ place[1], place[2], before[3] + 1.8 }, { place[1], place[2], before[3] - 2.5 })
    c.feet = foot or { place[1], place[2], before[3] }
    local v = sub(c.feet, before)
    c.velocity = { v[1] / dt, v[2] / dt, 0 }
    phase = phase + dt * Racer.beat(ROUND)
    copy_in = copy_in - dt
    if near and copy_in <= 0 then
        copy_in = COPY_EVERY
        copy("dash", before, level(v))
    end
    Mover.hold(ped, c.feet, c.velocity, dt)
    if c.t > ROUNDS and math.abs((c.angle - c.first + math.pi) % (2 * math.pi) - math.pi) < ROUND / Whirl.CIRCLE * dt then
        local way = { -out[1], -out[2], 0 } -- he looks at what he has made
        end_circle(ped)
        Aim.face(ped, way, 0.1)
    end
end

-- Slow time ------------------------------------------------------------------------------------

local function begin_slow(ped, at)
    slow = { again = 0, clock = nil }
    Sound.play("cakin/slow", at)
    lamp(add(at, UP, 0.4), EMBER, 8, 40, 0.5)
    clip = "ck_slow"
    if sprint == nil then Anim.play(ped, clip, 0.08, true) end
end

local function end_slow(at)
    if slow == nil then return end
    slow = nil
    Game.call("MISC::SET_TIME_SCALE", "f32->", 1)
    P.use("power2")
    if at then Sound.play("cakin/normal", at) end
end

-- How long the frame really took: it is not known whether the loader tells the time of the world or that of the
-- clock on the wall, and he goes by the second one.
local function real(dt)
    local now = vise.perf and vise.perf.now_ms and vise.perf.now_ms()
    if slow == nil or now == nil then return dt end
    local before = slow.clock
    slow.clock = now
    if before == nil then return dt end
    local passed = math.max(0.001, math.min(0.1, (now - before) / 1000))
    if not told.clock and now > before then
        told.clock = true
        Game.log(string.format("slow time: a frame says %.0f ms, the clock %.0f ms", dt * 1000, passed * 1000))
    end
    return now > before and passed or dt
end

-- Running --------------------------------------------------------------------------------------

local function let_go(hard)
    if sprint == nil then return end
    local v, speed = sprint.velocity, sprint.speed
    sprint = nil
    local flat = math.min(speed, WALKS) * (hard and 0 or 1)
    local way = level(v)
    Mover.free({ way[1] * flat, way[2] * flat, hard and 0 or math.min(0, v[3]) })
    if whirl == nil then Sound.hush() end -- there is one voice, and the whirlwind has it
end

-- Begins to carry him, if he can be: on the ground, or, `flies`, off it, or up onto water that is so high: `top`.
local function carry(ped, at, flies, top)
    if sprint then return true end
    local feet = { at[1], at[2], top or at[3] - FEET }
    local v = Game.velocity(ped)
    sprint = Sprint.new(surface, feet, v, facing(ped)) or flies and Sprint.fly(feet, v, facing(ped)) or nil
    if sprint then
        stepped = math.floor(phase * 2)
        if top then sprint.wet, sprint.lift = true, at[3] - FEET - top end -- he comes up to it in a moment
    end
    return sprint ~= nil
end

local function tick_run(ped, dt, keys, shift)
    local s = sprint
    local dir = wish(keys)
    if dir then
        s.last, s.idle = dir, 0
    elseif s.wet and s.last and s.speed < Sprint.FLOATS and s.idle < GLIDES then
        s.idle, dir = s.idle + dt, s.last
    end
    local top = shift and TOP or slow and CREEP_TOP or s.wet and SKIMS or WALKS
    local before = s.speed
    local state = Sprint.step(s, surface, dir, top, dt)
    if state == "stop" or state == "crash" then s.lift = math.max(0, s.lift) end -- the game does not get him back in the ground
    Mover.hold(ped, add(s.at, UP, s.lift), s.velocity, dt) -- also when it ends: that is where he is then
    if state == "crash" then
        local face = add(add(s.at, UP, 1.1), s.way, 0.6)
        Sound.play("cakin/crash", face)
        Fx.puff("col_bang_concrete", face, 1.6)
        for k = -1, 1 do dust(add(s.at, { s.way[2], -s.way[1], 0 }, k * 0.7), 1.2) end
        Fx.shake(0.8)
        Fx.startle(face, 25)
        return let_go(true)
    elseif state == "lost" or state == "stop" and not (s.wet and dir) and (s.wet or not strike) then -- his arm comes back first; at a wall in the water he stays on top
        return let_go(false)
    elseif state == "land" and s.fell > 5 then
        Sound.play("cakin/skid", s.at, 0.8)
        dust(s.at, 1.3)
    end
    if not shift and not slow and not s.wet and not s.burst and not s.leap and not strike and dir and s.lift > -0.03 and s.speed <= WALKS + 0.2 then return let_go(false) end
    if shift and before < 24 and s.speed >= 24 then
        Sound.play("cakin/start", s.at)
        lamp(add(s.at, UP, 0.8), EMBER, 9, 60, 0.35)
        Fx.shake(0.25)
        for k = -1, 1, 2 do (s.wet and spray or dust)(add(add(s.at, s.way, -0.8), { s.way[2], -s.way[1], 0 }, 0.5 * k), 1.1) end
    elseif s.brake > 0.5 and (s.skids or 0) <= 0 and s.speed > 15 then
        s.skids = 0.8
        Sound.play("cakin/skid", s.at)
        dust(s.at, 1.2)
    end
    s.skids = (s.skids or 0) - dt

    local speed = s.burst and 40 or s.speed
    if not s.leap then
        phase = phase + dt * Racer.beat(speed)
        if math.floor(phase * 2) > stepped then
            stepped = math.floor(phase * 2)
            Sound.play(s.wet and "cakin/splash" or "cakin/step", s.at, 0.5 + 0.5 * math.min(1, speed / 30))
            if s.wet then spray(add(s.at, s.way, -0.5), 0.30 + 0.35 * speed / TOP) end
        end
        dust_in = dust_in - dt
        if dust_in <= 0 and speed > 20 and not s.wet then
            dust_in = 0.10
            dust(add(s.at, s.way, -1.0), 0.6 + 0.5 * speed / TOP)
        end
    end
    startle_in = startle_in - dt
    if startle_in <= 0 and speed > 18 then
        startle_in = 0.4
        Fx.startle(s.at, 16)
    end
    if s.speed > 18 and whirl == nil then
        if not Sound.speaking() then Sound.speak("cakin/run", s.at, 0.8) end
        Sound.follow(add(s.at, UP, 1))
    end
end

local function begin_dash(ped, at, keys)
    local _, dir = Aim.look()
    if not carry(ped, at, true) then return end
    P.use("power3")
    local way = wish(keys) or dir and level(dir) or sprint.way
    local from = sprint.at
    Sprint.burst(sprint, way, DASH)
    -- Three of him stay behind on the way, as far as it is free.
    local eye = add(from, UP, 1)
    local wall = Game.ray(eye, add(eye, way, DASH))
    local room = wall and len(sub(wall, eye)) or DASH
    for k = 0, 2 do
        local far = 0.4 + 3.0 * k
        local place = add(from, way, far)
        if far < room - 0.8 then
            local foot = surface(add(place, UP, 1.6), add(place, UP, -1.6))
            copy("dash", foot or place, way, k * 0.030)
        end
    end
    Sound.play("cakin/dash", at)
    lamp(add(at, UP, 0.4), EMBER, 7, 50, 0.25)
    Fx.shake(0.2)
end

-- All together ---------------------------------------------------------------------------------

-- What lib/racer.luau has to know in this frame; nil while the game moves him.
function Rush.state() return seen end

function Rush.velocity() return seen and add({ 0, 0, 0 }, seen.way, seen.speed) or { 0, 0, 0 } end
function Rush.trembles() return math.min(1, trembles * 3) end
function Rush.opens() return opens > 0 end

-- Where the picture is taken from while he is faster than the game's own camera can follow; else nil.
function Rush.camera()
    if circle or anchor then return { far = 9, up = 1.6, at = anchor, wide = 0 } end
    if seen == nil then return nil end
    local k = math.min(1, seen.speed / TOP)
    return { far = FAR.far + 1.6 * k, up = FAR.up + 0.25 * k, wide = 16 * k * k }
end

function Rush.want(at)
    Stock.want(at)
    for _, name in ipairs({ "ck_slow" }) do Anim.want(name) end
end

-- What he needs as soon as he is there. Whether it is still on its way.
function Rush.early(at) Ghosts.want(at) end
function Rush.waits() return Ghosts.stage() == "load" or Ghosts.stage() == "ask" end

-- He has come out of the shell: he trembles where he stands, and three of him are to be seen.
function Rush.enter(ped, long)
    local at = Game.coords(ped)
    if at == nil then return end
    trembles, opens = long and 0.75 or 0.4, long and 0.9 or 0.4
    local way = facing(ped)
    local side = { way[2], -way[1], 0 }
    local feet = add(at, UP, -FEET)
    local more = long and 0.22 or 0.05
    copy("ghost", add(feet, side, 0.85), way, 0.10, more)
    copy("ghost", add(feet, side, -0.85), way, 0.17, more)
    copy("ghost", add(feet, way, -0.95), way, 0.24, more)
    Sound.play("cakin/dash", at)
    lamp(add(at, UP, 0.3), EMBER, 9, 70, long and 0.9 or 0.45)
    for k = 1, 3 do dust(add(feet, { math.cos(k * 2.1), math.sin(k * 2.1), 0 }, 0.6), 0.8) end
end

local function set_proof(ped, on, dt)
    proof_in = proof_in - dt
    if on == proof and (not on or proof_in > 0) then return end
    proof, proof_in = on, PROOF_AGAIN
    Game.proof(ped, on and Game.BULLETS or 0)
end

-- The world creeps for as long as the key is down and he is not tired. `falls`: he can do nothing.
local function tick_slow(at, dt, keys, falls)
    if not keys.held("power2") then spent = false end
    if slow == nil then return end
    if falls or not keys.held("power2") then return end_slow(at) end
    if not P.hold("power2", dt) then
        spent = true
        return end_slow(at)
    end
    slow.again = slow.again - dt
    if slow.again <= 0 then
        slow.again = SLOW_AGAIN
        Game.call("MISC::SET_TIME_SCALE", "f32->", SLOW)
    end
end

-- What the keys begin. Returns what the player is to be told, or nil.
local function begin(ped, at, keys)
    local word = nil
    for _, id in ipairs({ "ultimate", "power3", "power1", "power2" }) do
        local down = keys.pressed[id] or (id == "power1" or id == "power2") and keys.held(id)
        if down and circle == nil and (id ~= "power1" or strike == nil) and (id ~= "power2" or slow == nil and not spent) then
            local can, why = P.can(id)
            if not can then
                if keys.pressed[id] then word = why end
            elseif id == "power2" then
                begin_slow(ped, at)
            elseif id == "power3" then
                begin_dash(ped, at, keys)
            elseif id == "power1" then
                local way, far = begin_strike(ped, at)
                if way and carry(ped, at) then Sprint.burst(sprint, way, far) end
            elseif not Game.airborne(ped) and not (sprint and sprint.leap) and whirl == nil then
                let_go(false)
                word = begin_whirl(ped, at) or word
            end
        end
    end
    return word
end

-- What his body does while he is carried.
local function posture()
    if sprint then
        local s = sprint
        return { feet = add(s.at, UP, s.lift), way = s.way, speed = s.burst and TOP or s.speed, phase = phase, brake = s.brake, air = s.leap ~= nil and s.burst == nil,
            strike = strike and strike.side * math.sin(math.pi * math.min(1, strike.t / STRIKES)) ^ 0.5 or 0 }
    elseif circle then
        return { feet = circle.feet, way = level(circle.velocity), speed = ROUND, phase = phase, brake = 0, air = false, strike = 0, circle = true }
    end
    return nil
end

-- What the camera stays behind: the middle of the circle, and then him again.
local function tick_anchor(at, dt)
    if anchor == nil then return end
    local to = circle and add(circle.at, UP, 1.2) or at
    anchor = add(anchor, sub(to, anchor), 1 - math.exp(-6 * dt))
    if circle == nil and len(sub(to, anchor)) < 0.15 then anchor = nil end
end

local function tick_whirl(dt)
    if whirl == nil then return end
    blew = blew - dt
    local foot = whirl.at
    if blew <= 0 then
        blew = 0.14
        local a = age * 9
        local _, _, wet = surface(add(foot, UP, 0.5), add(foot, UP, -0.5));
        (wet and spray or dust)(add(foot, { math.cos(a), math.sin(a), 0 }, 1.1), wet and 0.5 or 1.2)
    end
    Sound.follow(add(foot, UP, 1.5))
    if not Whirl.tick(whirl, dt, surface) then
        whirl = nil
        if sprint == nil then Sound.hush() end
    end
end

-- What flashes up where he hits, and every light.
local function tick_flashes(dt)
    for i = #flashes, 1, -1 do
        local f = flashes[i]
        f.t = f.t + dt
        if f.t > 0.12 then
            Stock.give(f.piece)
            table.remove(flashes, i)
        else
            Stock.put(f.piece, add(f.at, f.y, 7 * f.t), f.x, f.y, UP)
        end
    end
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, l.colour, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
    if seen and seen.speed > LINE_FROM then Fx.light(add(seen.feet, UP, 1.0), EMBER, 5, 8 + 10 * math.min(1, seen.speed / TOP)) end
end

-- Every frame while he is CAKIN. `keys`: lib/keys.luau, or Keys.NONE. `body`: his costume. Returns what the player is
-- to be told, or nil.
function Rush.tick(ped, dt, keys, body)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    Ghosts.ready(dt)
    dt = real(dt)
    age = age + dt
    P.tick(dt)
    trembles, opens = math.max(0, trembles - dt), math.max(0, opens - dt)
    local riding = Game.riding(ped)
    local falls = Game.limp(ped) or riding
    local dir = wish(keys)
    local top = dir and not falls and sprint == nil and circle == nil and water_over(at) or nil
    if Game.swimming(ped) and sprint == nil and top == nil then falls = true end -- over the water the game may still say so
    tick_slow(at, dt, keys, falls)
    Around.tick(dt, keys.pressed.ultimate or keys.pressed.power1 or keys.held("power1") or strike ~= nil or circle ~= nil or whirl ~= nil or sprint ~= nil and sprint.speed > 8)
    Harm.tick(dt)

    local word = nil
    if falls then
        let_go(false)
        end_circle(ped)
        strike = nil
    else
        if top then carry(ped, at, false, top) end
        word = begin(ped, at, keys)
        if circle then
            tick_circle(ped, dt)
        else
            local shift = keys.held("sprint") and P.can("sprint") == true
            if sprint == nil and dir and (shift or slow) and not Game.airborne(ped) then carry(ped, at) end
            if sprint then
                if shift and sprint.speed > WALKS + 1 then P.hold("sprint", dt) end
                tick_run(ped, dt, keys, shift)
            end
        end
    end
    if strike then tick_strike(ped, dt, sprint and add(sprint.at, UP, FEET) or at) end

    local shown = seen -- his body stands where he was told to be in the frame before: so do the lines
    seen = posture()
    set_proof(ped, seen ~= nil and seen.speed >= FAST, dt)
    tick_anchor(at, dt)
    local lined = shown and not shown.circle and shown or nil
    tick_lines(lined and lined.feet, lined and lined.way, lined and lined.speed or 0, dt)
    tick_copies(dt)
    Glints.tick(dt)
    tick_whirl(dt)
    tick_flashes(dt)
    if not riding and seen == nil then
        for _, foot in ipairs(body.steps()) do Sound.play("cakin/step", foot, 0.5) end
    end
    return word
end

-- The keys and the energy; while the world creeps the picture has a rim of his colour.
function Rush.hud(tint)
    if slow then
        local w, h = vise.ui.viewport_size()
        for k = 0, 5 do
            local high, a = h * 0.012, 0.20 * (1 - k / 6)
            vise.ui.draw_rect(0, k * high, w, high, tint[1], tint[2], tint[3], a, 0)
            vise.ui.draw_rect(0, h - (k + 1) * high, w, high, tint[1], tint[2], tint[3], a, 0)
        end
    end
    P.hud(tint)
end

function Rush.start()
    P.reset()
    phase, stepped, trembles, opens = 0, 0, 0, 0
end

-- Everything is as it was, at once.
function Rush.stop(ped)
    end_slow(nil)
    if clip and ped then Anim.stop(ped, clip) end
    if sprint or circle then
        sprint, circle = nil, nil
        Mover.free({ 0, 0, 0 })
    end
    Sound.hush()
    if proof and ped then Game.proof(ped, 0) end
    clip, strike, whirl, seen, anchor, proof, proof_in, spent = nil, nil, nil, nil, nil, false, 0, false
    lines, copies, flashes, lamps, marks, live = {}, {}, {}, {}, {}, {}
    Glints.clear()
    Harm.clear()
    Around.tick(0, false)
    for _, s in ipairs({ Stock, Ghosts }) do
        s.empty()
        s.remove()
        s.retry()
    end
end

function Rush.care(dt)
    Stock.tick(dt)
    Ghosts.tick(dt)
end

function Rush.unload()
    Stock.unload()
    Ghosts.unload()
end

return Rush
