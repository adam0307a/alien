-- What IZBAR can do: tear with his claws, leap at somebody and bring them down, smell where people have walked, roar so
-- that everybody runs and the windows break, leap twelve metres, hang on walls, and run at twenty-two metres a second.
-- Call from vise.on_tick or on_unload only, but for Hunt.hud.

local Aim = require("@/aim")
local Around = require("@/around")
local Draw = require("@/draw")
local Film = require("@/film")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Keys = require("@/keys")
local Mover = require("@/mover")
local People = require("@/people")
local Powers = require("@/powers")
local Props = require("@/props")
local Prowl = require("@/prowl")
local Scent = require("@/scent")
local Settings = require("@/settings")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local Sprint = require("@/sprint")
local add, sub, dot, len, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Hunt = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local AMBER = { 255, 170, 60 }
local FALLS = -7 -- metres a second down: from here on he falls like a cat, and lands on his feet
local ELSEWHERE = 6 -- metres: he was put somewhere else by the game

local CLAW, TEARS = 0.36, 0.13 -- seconds a strike takes; when it hits
local REACH, WIDE = 2.7, 1.3 -- metres ahead of the middle of him, and to the side
local LUNGE, LUNGES = 5, 17 -- metres he goes for somebody he strikes at, and metres a second
local POUNCE, POUNCE_WIDE = 18, 5 -- metres he leaps at somebody; metres they may be beside the way he looks
local POUNCE_FAST, DOWN = 26, 1.6 -- metres a second at most; as near as this he brings somebody down
local GRAVITY = 18 -- that of lib/leap.luau
local LEAST = 5 -- metres a second up
local MAUL = 0.75 -- seconds he stands over them
local ROAR, BREAKS = 1.7, 0.30 -- seconds; when it is heard
local HEARD, HIT, GLASS = 45, 9, 30 -- metres: everybody runs; they are thrown down; the windows of cars break
local WINDOWS = 8 -- the game counts them from 0
local FLEES_AGAIN = 2.6 -- seconds: whoever fell down is told once more to run
local WAVES, WAVE_EVERY = 3, 0.15
local LOOKS = 0.4 -- seconds from one look at who is there to the next
local SEEN_BEHIND = 9 -- metres of the way somebody has come that he smells at once
local SHAKES, RISES = { long = 0.85, short = 0.30 }, { long = 0.95, short = 0.55 } -- seconds he shakes himself, and roars after that

local P = Powers.new({
    { id = "power1", name = "Claws", wait = 0.40, cost = 0.03 },
    { id = "power2", name = "Pounce", wait = 1.4, cost = 0.10 },
    { id = "power3", name = "Follow scents", wait = 0.4, drain = 0.03 },
    { id = "ultimate", name = "Roar", wait = 14, cost = 0.45 },
    { id = "jump", name = "Leap, off a wall", wait = 0.25, cost = 0.03 },
    { id = "sprint", name = "Run, up walls", wait = 0, drain = 0.03 },
    { id = "dive", name = "Let go of a wall", wait = 0 },
})

Sound.takes("izbar", { enter = 2, growl = 2, step = 4, grip = 3, claw = 3, hit = 3, clang = 3, pounce = 2, maul = 2, leap = 2, land = 2, sniff = 2, lose = 1, roar = 2, glass = 2 })

local Stock = Props.new("IZBAR's things", "izbar things, build 1", "izbar", {
    { name = "arc_a", models = { "iz_arc_a" }, count = 8 }, { name = "arc_b", models = { "iz_arc_b" }, count = 16 },
    { name = "arc_c", models = { "iz_arc_c" }, count = 24 }, { name = "slash", models = { "iz_slash" }, count = 2 },
})
-- These are there before him: they fly off him when he comes.
local Crumbs = Props.new("IZBAR's crumbs", "izbar crumbs, build 1", "izbar", { { name = "chip", models = { "iz_chip_a", "iz_chip_b" }, count = 12 } })
local Chips = Sparks.new(Crumbs, 0.8, -11)

local claw = nil -- { t, side, way, hit = {}, once it hits }
local other_paw = false
local pounce = nil -- { t, whole, e, way, last, hit = {} }: he flies at somebody
local maul = 0 -- seconds left that he stands over somebody
local roar = nil -- { t, out }
local waves, slashes, lamps, scared = {}, {}, {}, {}
local smells = false -- the trails are to be seen
local Trails = Scent.new()
local look_in, known = 0, {} -- until the next look; who was there: { e, foe }
local view = nil -- what the camera sees, for the lines on the screen
local show = nil -- { t, long, growled }: he has come out of the shell; t below 0: not yet
local put = nil -- where he was carried to
local mouth, chest = nil, nil -- of his body, as it was drawn last
local stepped, dust_in, startle_in = 0, 0, 0
local told = {}

local function random(from, to) return from + (to - from) * math.random() end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function lamp(at, colour, range, power, life) table.insert(lamps, { at = at, colour = colour, range = range, power = power, t = 0, life = life }) end
local function dust(at, size) Fx.puff("sp_interaction_ground_dust_med", at, size, "exp_core") end

-- He runs over a car; but while he strikes or flies at somebody, cars are hit and not walked on.
local Way = Prowl.new({ ray = Game.ray, surface = function(a, b)
    if claw or pounce then return Game.ray(a, b) end
    return Game.ray_cars(a, b)
end })

local function facing(ped)
    if Way.on == "wall" then return level(Way.climb.f) end
    if Way.on then return Way.sprint.way end
    local yaw = Game.heading(ped) or 0
    return { -math.sin(yaw), math.cos(yaw), 0 }
end

-- What the keys ask for, as lib/prowl.luau wants it.
local function wishes(ped, keys)
    local right, ahead = keys.way()
    local _, aim = Aim.look()
    aim = aim or facing(ped)
    local look = level(aim)
    local side = { look[2], -look[1], 0 }
    local dir = (right ~= 0 or ahead ~= 0) and norm(add(add({ 0, 0, 0 }, look, ahead), side, right)) or nil
    return { dir = dir, look = look, side = side, aim = aim, yaw = math.atan2(-look[1], look[2]), ahead = ahead, right = right,
        shift = keys.held("sprint") and P.can("sprint") == true, jump = keys.pressed.jump and P.can("jump") == true, down = keys.pressed.dive == true }
end

-- Getting about ----------------------------------------------------------------------------------

-- The game has him back. `hard`: he stands still.
local function let_go(ped, hard)
    if Way.on == nil then return end
    local v, way, speed = Prowl.velocity(Way), facing(ped), 0
    local wall = Way.on == "wall"
    if not hard and not wall then speed = math.min(Prowl.WALKS, len({ v[1], v[2], 0 })) end
    Prowl.stop(Way)
    put, pounce = nil, nil
    Mover.free({ way[1] * speed, way[2] * speed, hard and 0 or math.min(0, v[3]) })
    Aim.face(ped, way, 0.05)
end

local function shards(at, n, v)
    for _ = 1, n do Chips.add(at, add({ random(-2, 2), random(-2, 2), random(0.5, 3.5) }, v or UP, 1), random(0.5, 0.9), { "chip" }) end
end

local function happened(ped, event)
    local at = Prowl.feet(Way)
    if event == "leap" then
        P.use("jump")
        Sound.play("izbar/leap", at)
        dust(at, 1.1)
    elseif event == "grip" then
        Sound.play("izbar/grip", Way.climb.at)
        Fx.puff("col_bang_concrete", Way.climb.at, 0.7)
        shards(Way.climb.at, 3, Way.climb.n)
        if not told.wall then
            told.wall = true
            Game.log(string.format("hangs on a wall, normal %.2f %.2f %.2f", Way.climb.n[1], Way.climb.n[2], Way.climb.n[3]))
        end
    elseif event == "off" then
        Sound.play("izbar/grip", at, 0.6)
    elseif event == "land" then
        local hard = math.min(1, Way.sprint.fell / 14)
        Sound.play("izbar/land", at, 0.5 + 0.5 * hard)
        dust(at, 0.8 + 0.8 * hard)
        if hard > 0.7 then Fx.shake(0.3 * hard) end
    elseif event == "crash" then
        Sound.play("izbar/clang", at)
        Fx.shake(0.5)
        let_go(ped, true)
    elseif event == "end" then
        let_go(ped, false)
    end
end

local function tick_way(ped, at, dt, k)
    if Way.on == nil then
        local feet, falling = add(at, UP, -FEET), Game.airborne(ped)
        if falling then
            local v = Game.velocity(ped)
            if v[3] > FALLS then return end
            Prowl.fly(Way, feet, v, facing(ped))
        elseif k.jump then
            Prowl.leap(Way, feet, len(Game.velocity(ped)), k.dir or k.look)
            happened(ped, "leap")
            k.jump = false
        elseif not (k.shift and k.dir) or not Prowl.run(Way, feet, Game.velocity(ped), facing(ped)) then
            return
        end
    end
    local event = Prowl.step(Way, k, dt, pounce ~= nil)
    local feet = Prowl.feet(Way)
    Mover.hold(ped, feet, Way.on == "wall" and { 0, 0, 0 } or Prowl.velocity(Way), dt)
    put = add(feet, UP, FEET)
    if Way.on == "ground" and k.shift and Way.sprint.speed > Prowl.WALKS + 1 then P.hold("sprint", dt) end
    -- He does not swim like this: the game has to have him.
    if Way.on ~= "wall" and Game.deep(feet) then return let_go(ped, false) end
    if event then happened(ped, event) end
end

-- Claws ------------------------------------------------------------------------------------------

local function begin_claw(ped, at)
    P.use("power1")
    other_paw = not other_paw
    local _, dir = Aim.look()
    local way = Way.on and Way.on ~= "wall" and Way.sprint.speed > Prowl.WALKS + 1 and Way.sprint.way or dir and level(dir) or facing(ped)
    claw = { t = 0, side = other_paw and 1 or -1, way = way }
    Sound.play("izbar/claw", at)
    if Way.on and (Way.on ~= "ground" or Way.sprint.speed > Prowl.WALKS + 1) then return end
    -- From where he stands he goes for the nearest one.
    local near = LUNGE + 1
    for _, o in ipairs(Around.cone(at, way, LUNGE, 2.4)) do
        if o.far < near then near, claw.way = o.far, level(sub(o.at, at)) end
    end
    if near > LUNGE then return Aim.face(ped, way, 0.2) end
    if Way.on or Prowl.run(Way, add(at, UP, -FEET), { 0, 0, 0 }, claw.way) then Sprint.burst(Way.sprint, claw.way, math.max(0.25, near - 1.5), LUNGES) end
end

local function tear(o, way, side)
    local across = { way[2] * -side, -way[1] * -side, 0 }
    if o.car then
        Harm.hurt(o, 0.12)
        Harm.throw(o, add(add({ 0, 0, 0.4 }, way, 2.5), across, 0.8))
        Sound.play("izbar/clang", o.at)
        Fx.puff("col_bang_metal", o.at, 1.1)
        Game.call("VEHICLE::SMASH_VEHICLE_WINDOW", "h,i32->", o.e, math.random(0, WINDOWS - 1))
    else
        Harm.hurt(o, 0.36)
        Harm.throw(o, add(add({ 0, 0, 1.8 }, way, 3.5), across, 3))
        Sound.play("izbar/hit", o.at)
    end
    lamp(add(o.at, UP, 0.3), AMBER, 4, 25, 0.15)
end

local function tick_claw(at, dt)
    if claw == nil then return end
    claw.t = claw.t + dt
    -- His paw stays out and hits whoever comes by: running he covers nine metres from one strike to the next.
    local first, runs = claw.hit == nil, Way.on == "ground" and not Way.sprint.burst and Way.sprint.speed > Prowl.WALKS + 1
    if claw.t >= TEARS then
        claw.hit = claw.hit or {}
        local some = 0
        for _, o in ipairs(runs and Around.passed(at, add(at, claw.way, REACH), WIDE) or Around.cone(add(at, claw.way, -0.3), claw.way, REACH, WIDE)) do
            if not claw.hit[o.e] then
                claw.hit[o.e], some = true, some + 1
                tear(o, claw.way, claw.side)
            end
        end
        if some > 0 then
            Fx.shake(0.25)
            Fx.startle(at, 15)
        end
    end
    if first and claw.hit then
        local x = rotate({ claw.way[2], -claw.way[1], 0 }, claw.way, claw.side * 0.62)
        table.insert(slashes, { t = 0, at = add(add(chest or at, claw.way, 0.75), UP, 0.05), x = x, y = claw.way, piece = Stock.take("slash") })
    end
    if claw.t >= CLAW then claw = nil end
end

-- The pounce -------------------------------------------------------------------------------------

local function begin_pounce(ped, at)
    P.use("power2")
    local _, dir = Aim.look()
    local way = dir and level(dir) or facing(ped)
    local best, target = math.huge, nil
    for _, o in ipairs(Around.cone(at, way, POUNCE, POUNCE_WIDE)) do
        local d = sub(o.at, at)
        local off = len(add({ d[1], d[2], 0 }, way, -dot(d, way))) + 0.12 * o.far
        if not o.car and off < best then best, target = off, o end
    end
    local feet = Way.on and Prowl.feet(Way) or add(at, UP, -FEET)
    local d = target and sub(target.at, add(feet, UP, FEET)) or add({ 0, 0, 0 }, way, 9)
    local flat = len({ d[1], d[2], 0 })
    if target and flat > 0.3 then way = level(d) end
    -- Up to a roof he takes longer, to come down on it from above.
    local whole = 0.30 + flat / POUNCE_FAST + 0.06 * math.max(0, math.min(6, d[3]))
    local rises = GRAVITY * whole / 2 + math.max(-6, math.min(9, d[3] / whole))
    if rises < LEAST then -- over the edge of the roof he stands on
        rises = LEAST
        whole = (rises + math.sqrt(math.max(0, rises * rises - 2 * GRAVITY * d[3]))) / GRAVITY
    end
    pounce = { t = 0, whole = whole, e = target and target.e, way = way, last = add(feet, UP, FEET), hit = {} }
    claw = nil
    Prowl.fly(Way, feet, add(add({ 0, 0, 0 }, way, flat / whole), UP, rises), way)
    Way.glides = true
    Sound.play("izbar/pounce", at)
    dust(feet, 1.2)
end

local function bring_down(o, way)
    if o.car then
        Harm.hurt(o, 0.25)
        Harm.throw(o, add({ 0, 0, 1.2 }, way, 6))
        Sound.play("izbar/clang", o.at)
        Fx.puff("col_bang_metal", o.at, 1.6)
    else
        Harm.hurt(o, 0.5)
        Harm.throw(o, add({ 0, 0, -1.5 }, way, 4))
        Sound.play("izbar/maul", o.at)
        maul = MAUL
    end
    Fx.shake(0.4)
    Fx.startle(o.at, 20)
end

-- `now`: where the middle of him is after this frame.
local function tick_pounce(now, dt)
    local p = pounce
    if p == nil then return end
    p.t = p.t + dt
    for _, o in ipairs(Around.passed(p.last, now, DOWN)) do
        if not p.hit[o.e] then
            p.hit[o.e] = true
            bring_down(o, p.way)
            -- He comes down on the one he leapt at, and at a car; whoever else he brushes falls, and he flies on.
            if not p.caught and (p.e == nil or p.e == o.e or o.car) and Way.sprint and Way.sprint.leap then
                Way.sprint.leap.velocity = add({ 0, 0, -4 }, p.way, o.car and 1 or 3.5)
                p.caught = true
            end
        end
    end
    p.last = now
    if Way.on ~= "air" or p.t > 3 then
        pounce = nil
        return
    end
    -- They may have walked on.
    local to = not p.caught and p.t < p.whole and p.e and Game.exists(p.e) and Game.coords(p.e)
    if to then
        local d = sub(to, now)
        local flat = len({ d[1], d[2], 0 })
        if flat > 0.8 then
            local v, fast = Way.sprint.leap.velocity, math.min(POUNCE_FAST + 4, flat / math.max(0.06, p.whole - p.t))
            p.way = level(d)
            Way.sprint.leap.velocity = { p.way[1] * fast, p.way[2] * fast, v[3] }
        end
    end
end

-- The roar ---------------------------------------------------------------------------------------

local function run_away(o, from)
    People.flee(o.e, from)
    table.insert(scared, { e = o.e, t = 0, far = len(sub(o.at, from)), from = from })
end

local function out_it_goes(from, way)
    Fx.shake(1)
    Fx.startle(from, HEARD)
    lamp(add(from, way, 0.8), AMBER, 12, 90, 0.6)
    for k = 1, WAVES do table.insert(waves, { t = (1 - k) * WAVE_EVERY, at = from, way = way, first = k * 0.4, pieces = {} }) end
    for k = 1, 6 do dust(add(add(from, UP, -1.3), { math.cos(k * 1.047), math.sin(k * 1.047), 0 }, 1.6), 1.2) end
    local screams, broken = 4, nil
    for _, o in ipairs(Around.near(from, HEARD)) do
        local away = level(sub(o.at, from))
        if o.car then
            if o.far < GLASS then
                for n = 0, WINDOWS - 1 do Game.call("VEHICLE::SMASH_VEHICLE_WINDOW", "h,i32->", o.e, n) end
                if broken == nil or o.far < broken.far then broken = o end
            end
            if o.far < HIT then Harm.throw(o, add({ 0, 0, 0.8 }, away, 4)) end
        else
            if o.far < HIT then Harm.throw(o, add({ 0, 0, 2.6 }, away, 8 - 0.5 * o.far)) end
            run_away(o, from)
            if screams > 0 then People.scream(o.e) end
            screams = screams - 1
        end
    end
    if broken then Sound.play("izbar/glass", broken.at) end
end

local function tick_roar(ped, at, dt)
    if roar then
        roar.t = roar.t + dt
        local from = mouth or add(at, UP, 0.4)
        if not roar.out and roar.t >= BREAKS then
            roar.out = true
            out_it_goes(from, facing(ped))
        end
        Sound.follow(from)
        if roar.t > ROAR then roar = nil end
    end
    for i = #scared, 1, -1 do
        local s = scared[i]
        s.t = s.t + dt
        if not Game.exists(s.e) or Game.dead(s.e) or s.t > 8 then
            table.remove(scared, i)
        elseif s.t > FLEES_AGAIN and not Game.limp(s.e) then
            table.remove(scared, i)
            local to = Game.coords(s.e)
            if to and not told.flees then
                told.flees = true
                Game.log(string.format("somebody who heard the roar was %.1f m away, and %.1f m after %.1f s", s.far, len(sub(to, s.from)), s.t))
            end
            People.flee(s.e, s.from)
        end
    end
end

-- Rings of sound fly out of his mouth and get wider: three sizes of pieces, one after the other.
local RINGS = { { "arc_a", 0.55, 7, 0.10 }, { "arc_b", 1.40, 8, 0.24 }, { "arc_c", 2.90, 11, 0.44 } } -- pieces, metres, how many, until when
local function tick_waves(dt)
    -- The oldest first: the next one takes the pieces that it gives back.
    local on = {}
    for _, w in ipairs(waves) do
        w.t = w.t + dt
        local now = nil
        for k = #RINGS, 1, -1 do if w.t > 0 and w.t < RINGS[k][4] then now = k end end
        if now ~= w.size then
            for n = 1, w.size and RINGS[w.size][3] or 0 do Stock.give(w.pieces[n]) end
            w.size, w.pieces = now, {}
            for n = 1, now and RINGS[now][3] or 0 do w.pieces[n] = Stock.take(RINGS[now][1]) end
        end
        if w.t <= RINGS[#RINGS][4] then table.insert(on, w) end
        if now then
            local side = { w.way[2], -w.way[1], 0 }
            local middle = add(w.at, w.way, 0.5 + 26 * w.t)
            for n = 1, RINGS[now][3] do
                local a = w.first + 2 * math.pi * n / RINGS[now][3]
                local out = add(add({ 0, 0, 0 }, side, math.sin(a)), UP, math.cos(a))
                Stock.put(w.pieces[n], add(middle, out, RINGS[now][2] * (1 + 0.8 * (w.t - (now > 1 and RINGS[now - 1][4] or 0)))), cross(w.way, out), w.way, out)
            end
        end
    end
    waves = on
end

-- Scents -----------------------------------------------------------------------------------------

local function lose(at)
    if not smells then return end
    smells = false
    P.use("power3")
    if at then Sound.play("izbar/lose", at) end
end

-- He knows where people have walked since he is there, and a little of what was before.
local function tick_scents(at, dt)
    Scent.tick(Trails, dt)
    look_in = look_in - dt
    if look_in <= 0 then
        look_in, known = LOOKS, {}
        for _, e in ipairs(Game.peds()) do
            if Game.exists(e) and not Game.dead(e) and not Game.riding(e) then table.insert(known, { e = e, foe = Game.attacks(e, Game.owner) }) end
        end
    elseif not smells then
        return
    end
    for _, one in ipairs(known) do
        local p = Game.exists(one.e) and Game.coords(one.e)
        if p and len(sub(p, at)) < Scent.REACH then
            local new = Trails.trails[one.e] == nil
            Scent.note(Trails, one.e, add(p, UP, -FEET), one.foe)
            if new then
                local v = Game.velocity(one.e)
                v[3] = 0
                if len(v) > 0.4 then
                    local back = norm(v)
                    local wall = Game.ray(p, add(p, back, -SEEN_BEHIND))
                    Scent.before(Trails, one.e, v, wall and len(sub(wall, p)) or SEEN_BEHIND)
                end
            end
        end
    end
    if smells and not P.hold("power3", dt) then lose(at) end
end

-- All together -----------------------------------------------------------------------------------

-- Where his body is and what it does, for lib/beast.luau: two tables, or nil while he rides.
function Hunt.shape(ped)
    if Game.riding(ped) then return nil end
    local to, f = nil, facing(ped)
    local mood = { jaw = 0, rise = 0, crouch = 0 }
    if Way.on then
        to = Prowl.body(Way)
        mood.cling = Way.on == "wall" and 1 or 0
    else
        local at = Game.coords(ped)
        if at == nil then return nil end
        to = { at = add(at, UP, -FEET), n = UP, f = f, velocity = Game.velocity(ped), airborne = Game.airborne(ped) }
        if Game.limp(ped) then -- the player lies on the ground, and he with them
            to.at = Game.ray(add(at, UP, 0.6), add(at, UP, -1.6)) or to.at
            to.airborne, mood.crouch = false, 1
        end
    end
    local fast = len(to.velocity)
    local _, dir = Aim.look()
    if dir and Way.on ~= "wall" and fast < 9 then
        local off = math.atan2(-dir[1], dir[2]) - math.atan2(-f[1], f[2])
        mood.look = (off + math.pi) % (2 * math.pi) - math.pi
        if math.abs(mood.look) > 2.2 then mood.look = 0 end -- behind him: he does not break his neck
        mood.nod = 0.7 * math.asin(math.max(-1, math.min(1, dir[3])))
    end
    if fast > 12 then mood.jaw = 0.12 end
    if smells and fast < 9 then mood.nod = -0.35 end -- his nose is over the ground
    if claw then mood.claw, mood.jaw = { side = claw.side, k = claw.t / CLAW }, 0.45 end
    if pounce then mood.reach, mood.jaw, mood.rise = pounce.caught and 0 or 1, 0.9, 0.5 end
    if maul > 0 then mood.jaw, mood.rise, mood.crouch, mood.nod = 0.55 + 0.45 * math.sin(maul * 22), 1, 0.7, -0.6 end
    if roar then
        local k = math.min(1, roar.t / 0.22) * math.min(1, math.max(0, (ROAR - roar.t) / 0.35))
        mood.proud, mood.rise, mood.jaw, mood.nod = k, k, roar.t > BREAKS * 0.6 and k * (0.92 + 0.08 * math.sin(roar.t * 40)) or 0, 0
    end
    if show and show.t >= 0 then
        local shakes, whole = show.long and SHAKES.long or SHAKES.short, show.long and RISES.long or RISES.short
        if show.t < shakes then
            mood.shake = math.min(1, (shakes - show.t) / 0.15)
        else
            local k = math.min(1, math.max(0, (shakes + whole - show.t) / 0.3))
            mood.proud, mood.jaw = 0.8 * k, k
        end
        mood.rise = show.t < shakes + whole and math.min(1, show.t / (shakes * 0.8)) or 0
    end
    return to, mood
end

-- His body was drawn: `pose` as lib/beast.luau gives it, `steps`: so many feet have come down until now.
function Hunt.drawn(pose, steps, speed)
    mouth, chest = pose.mouth, pose.chest.at
    if steps < stepped then stepped = steps end
    if steps == stepped then return end
    stepped = steps
    if show and show.t < 0 then return end
    if Way.on == "wall" then return Sound.play("izbar/grip", Way.climb.at, 0.45) end
    local k = math.min(1, speed / Prowl.TOP)
    Sound.play("izbar/step", pose.paw[1].at, 0.35 + 0.55 * k)
    if speed > 11 and dust_in <= 0 then
        dust_in = 0.12
        dust(add(pose.toes[1].at, UP, -0.05), 0.5 + 0.5 * k)
    end
end

-- Where the picture is taken from.
function Hunt.camera()
    local k = Way.on and math.min(1, len(Prowl.velocity(Way)) / Prowl.TOP) or 0
    return { far = 5.1 + 0.8 * k, up = 0.35 + 0.15 * k, wide = 11 * k * k }
end

-- Whether he is off the ground: while he is carried the game does not know.
function Hunt.aloft(ped)
    if Way.on then return Way.on ~= "ground" end
    return Game.airborne(ped)
end

function Hunt.want(at) Stock.want(at) end
function Hunt.early(at) Crumbs.want(at) end

-- He has come out of the shell.
function Hunt.enter(_, long) if show and show.t < 0 then show = { t = 0, long = long == true } end end

local function tick_show(ped, at, dt)
    if show == nil or show.t < 0 then return end
    local first = show.t == 0
    show.t = show.t + dt
    local shakes = show.long and SHAKES.long or SHAKES.short
    if first then Sound.play("izbar/enter", at) end
    -- Moss and crumbs of stone fly off him.
    if show.t < shakes and math.floor(show.t * 14) ~= math.floor((show.t - dt) * 14) then
        local way = facing(ped)
        local side = { way[2], -way[1], 0 }
        for k = -1, 1, 2 do Chips.add(add(add(at, way, random(-0.6, 0.5)), UP, 0.1), add(add({ 0, 0, random(1, 2.6) }, side, k * random(2, 4)), way, random(-1, 1)), random(0.5, 0.8), { "chip" }) end
    end
    if show.t >= shakes and not show.growled then
        show.growled = true
        Sound.play("izbar/growl", mouth or at)
        Fx.shake(0.2)
        Fx.startle(at, 12)
        lamp(add(at, UP, 0.5), AMBER, 7, 35, 0.4)
    end
    if show.t > shakes + (show.long and RISES.long or RISES.short) + 0.3 then show = nil end
end

local function tick_lights(dt)
    for i = #slashes, 1, -1 do
        local s = slashes[i]
        s.t = s.t + dt
        if s.t > 0.11 then
            Stock.give(s.piece)
            table.remove(slashes, i)
        else
            Stock.put(s.piece, add(s.at, s.y, 6 * s.t), s.x, s.y, cross(s.x, s.y))
        end
    end
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, l.colour, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
    -- What his feelers give off.
    if mouth then Fx.light(add(mouth, UP, 0.1), AMBER, 2.5, roar and 8 or 2) end
end

-- What the keys begin. Returns what the player is to be told, or nil.
local function begin(ped, at, keys)
    local word = nil
    for _, id in ipairs({ "ultimate", "power3", "power2", "power1" }) do
        if keys.pressed[id] or id == "power1" and claw == nil and keys.held(id) then
            local can, why = P.can(id)
            if id == "power3" and smells then
                lose(at)
            elseif not can then
                if keys.pressed[id] then word = why end
            elseif id == "power3" then
                smells = true
                look_in = 0
                Sound.play("izbar/sniff", mouth or at)
            elseif id == "ultimate" then
                P.use("ultimate")
                roar = { t = 0 }
                Sound.speak("izbar/roar", mouth or at)
            elseif id == "power2" and pounce == nil then
                begin_pounce(ped, at)
            elseif id == "power1" and claw == nil and pounce == nil and Way.on ~= "wall" then
                begin_claw(ped, at)
            end
        end
    end
    return word
end

-- Every frame while he is IZBAR. `keys`: lib/keys.luau, or Keys.NONE. Returns what the player is to be told, or nil.
function Hunt.tick(ped, dt, keys)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    Crumbs.ready(dt)
    P.tick(dt)
    maul, dust_in, startle_in = math.max(0, maul - dt), dust_in - dt, startle_in - dt
    if put and len(sub(at, put)) > ELSEWHERE then -- the game has moved the player
        Prowl.stop(Way)
        put, pounce = nil, nil
        Mover.free({ 0, 0, 0 })
    end
    local fast = Way.on == "ground" and Way.sprint.speed > 9
    Around.tick(dt, keys.pressed.ultimate or keys.pressed.power1 or keys.pressed.power2 or keys.held("power1") or claw ~= nil or pounce ~= nil or roar ~= nil)
    Harm.tick(dt)

    local word = nil
    if Game.riding(ped) then
        let_go(ped, true)
        lose(nil)
        claw, mouth = nil, nil
    elseif Game.limp(ped) or Game.swimming(ped) or Game.boarding(ped) then
        let_go(ped, true)
        claw = nil
    else
        if keys ~= Keys.NONE then
            Keys.keep("INPUT_JUMP")
            if Way.on == "wall" then Keys.keep("INPUT_DUCK") end
        end
        word = begin(ped, at, keys)
        tick_way(ped, at, dt, wishes(ped, keys))
        local now = put or at
        tick_claw(now, dt)
        tick_pounce(now, dt)
        if fast and startle_in <= 0 then
            startle_in = 0.6
            Fx.startle(now, 14)
        end
        at = now
    end
    tick_show(ped, at, dt)
    tick_roar(ped, at, dt)
    tick_waves(dt)
    tick_scents(at, dt)
    Chips.tick(dt)
    tick_lights(dt)
    view = smells and Film.view() or nil
    if view then view.from = at end
    return word
end

-- The keys and the energy; and the trails, while he smells them.
function Hunt.hud(tint)
    if view then
        local w, h = vise.ui.viewport_size()
        for k = 0, 5 do
            local high, a = h * 0.012, 0.20 * (1 - k / 6)
            vise.ui.draw_rect(0, k * high, w, high, tint[1], tint[2], tint[3], a, 0)
            vise.ui.draw_rect(0, h - (k + 1) * high, w, high, tint[1], tint[2], tint[3], a, 0)
        end
        local lines, dots = Scent.lines(Trails, view, view.from, w, h)
        for _, l in ipairs(lines) do vise.ui.draw_line(l[1], l[2], l[3], l[4], l[5][1], l[5][2], l[5][3], l[6], l[7]) end
        for _, d in ipairs(dots) do Draw.dot(d[1], d[2], d[3], d[4], d[5]) end
    end
    P.hud(tint)
end

-- With a shell round him he shows himself when it opens.
function Hunt.start()
    P.reset()
    Trails, look_in = Scent.new(), 0
    show = { t = Settings.values.morph == "Off" and 0 or -1 }
end

-- Everything is as it was, at once; the player stands where somebody can stand.
function Hunt.stop(ped)
    if Way.on then
        local to = ped and Game.exists(ped) and not Game.dead(ped) and Way.on ~= "ground" and Prowl.below(Way)
        Prowl.stop(Way)
        Mover.free({ 0, 0, 0 })
        if to then Game.place(ped, add(to, UP, FEET + 0.02)) end
    end
    Sound.hush()
    claw, pounce, roar, show, put, view, mouth, chest = nil, nil, nil, nil, nil, nil, nil, nil
    maul, smells, stepped, look_in = 0, false, 0, 0
    waves, slashes, lamps, scared, known = {}, {}, {}, {}, {}
    Trails = Scent.new()
    Chips.clear()
    Harm.clear()
    Around.tick(0, false)
    for _, s in ipairs({ Stock, Crumbs }) do
        s.empty()
        s.remove()
        s.retry()
    end
end

function Hunt.care(dt)
    Stock.tick(dt)
    Crumbs.tick(dt)
end

function Hunt.unload()
    Stock.unload()
    Crumbs.unload()
end

return Hunt
