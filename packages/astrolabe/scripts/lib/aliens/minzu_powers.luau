-- What MINZU can do: open a vehicle, start it and drive it from outside; stop its engine; leap at somebody and tickle them
-- until they drop their weapon; look round for everything within forty metres; walk on walls and ceilings. Nobody takes
-- any notice of him, and a single blow makes him human again.
-- Call from vise.on_tick or on_unload only, but for Tinker.hud.

local Aim = require("@/aim")
local Anim = require("@/anim")
local Around = require("@/around")
local Crawl = require("@/crawl")
local Draw = require("@/draw")
local Film = require("@/film")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Keys = require("@/keys")
local Mover = require("@/mover")
local People = require("@/people")
local Powers = require("@/powers")
local Props = require("@/props")
local Remote = require("@/remote")
local Scan = require("@/scan")
local Settings = require("@/settings")
local Sound = require("@/sound")
local Sparks = require("@/sparks")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate
local call = Game.call

local Tinker = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local AMBER = { 255, 190, 95 }
local ELSEWHERE = 6 -- metres: he was put somewhere else by the game
local HEAD, HIPS = 21030, 56200 -- what the game calls these bones

local REACH, REACH_WIDE = 35, 5 -- metres his tools work, and to the side at the end
local BEAM, BOWS, BOW_EVERY = 45, 4, 0.05 -- metres a second the signal flies; how many bows of light, seconds between them
local OPENS, WAITS = 1.1, 3.6 -- seconds a door stands open; how long he waits at most until whoever sits there is out
local SIGNAL = 130 -- metres: further away he loses the vehicle
local SEATS = { -1, 0, 1, 2 } -- the driver, and the others
local WHOLE, BROKEN = 1, 0.25 -- the health of an engine
local OFF_AGAIN = 1.5 -- seconds: a broken one is stopped again

local LEAPS_AT, LEAPS_WIDE = 10, 3 -- metres he leaps at somebody, and to the side
local TICKLES = 2.8 -- seconds; as long as the clip
local ROUND, OFF_BODY = 7.5, 0.19 -- radians a second he runs round them; metres off the middle of them

local UNDER, TRACK = 0.45, 0.12 -- metres from the middle of a vehicle in which it drives over him without touching; how much wider than itself it is
local FAST_CAR = 2.5 -- metres a second: slower ones only push him aside
local LOOKS = 0.3 -- seconds from one look at the vehicles near by to the next
local BLIND_AGAIN = 1.0 -- seconds: people are told again not to see him

local P = Powers.new({
    { id = "power1", name = "Tickle", wait = 1.2, cost = 0.06 },
    { id = "power2", name = "Break a machine", wait = 1.2, cost = 0.12 },
    { id = "power3", name = "Open and drive", wait = 0.6, cost = 0.08 },
    { id = "ultimate", name = "Look round", wait = 12, cost = 0.30 },
    { id = "jump", name = "Leap", wait = 0.2 },
    { id = "sprint", name = "Fast", wait = 0 },
    { id = "dive", name = "Let go of a wall", wait = 0 },
})

Sound.takes("minzu", { enter = 2, focus = 3, step = 4, leap = 2, land = 2, signal = 2, unlock = 2, mend = 1, smash = 3, laugh = 3, tickle = 2, drop = 2, scan = 1, found = 2, lose = 1 })

local Stock = Props.new("MINZU's things", "minzu things, build 1", "minzu", {
    { name = "signal", models = { "mz_signal" }, count = 8 }, { name = "bits", models = { "mz_screw", "mz_cog", "mz_spring" }, count = 15 },
})
local Bits = Sparks.new(Stock, 0.6, -10)

local Way = Crawl.new({ ray = Game.ray_cars, water = function(p) return Game.water_level(p, 3) end })
local put = nil -- where the player's middle was put last
local signals = {} -- { t, from, e, far, arrives, bows = {} }
local machine = nil -- the vehicle he works at: { e, t, state = "signal", "opens" or "drives", drive = lib/remote.luau }
local broken = {} -- vehicle -> seconds until its engine is stopped again
local tickle = nil -- { t, e, state = "leap" or "holds", from, whole, out }
local scan = nil -- lib/scan.luau
local shown = nil -- what the camera sees, for the marks on the screen
local show = nil -- { t, long, one, two }: he has come out of the shell; t below 0: not yet
local cars, look_in, blind_in = {}, 0, 0
local health, over = nil, nil -- in the frame before; why he is human again
local eye = nil -- of his body, as it was drawn last
local stepped, lamps, told = 0, {}, {}

local function random(from, to) return from + (to - from) * math.random() end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function lamp(at, range, power, life) table.insert(lamps, { at = at, range = range, power = power, t = 0, life = life }) end
local function smooth(k)
    k = math.max(0, math.min(1, k))
    return k * k * (3 - 2 * k)
end

local function facing(ped)
    local yaw = Game.heading(ped) or 0
    return { -math.sin(yaw), math.cos(yaw), 0 }
end

-- Getting about ----------------------------------------------------------------------------------

local function wishes(keys, still)
    local _, aim = Aim.look()
    aim = aim or Way.f or { 0, 1, 0 }
    local look = level(aim)
    local k = { look = look, side = { look[2], -look[1], 0 }, aim = aim, yaw = math.atan2(-look[1], look[2]), ahead = 0, right = 0 }
    if still then return k end
    k.right, k.ahead = keys.way()
    k.fast = keys.held("sprint")
    k.jump = keys.pressed.jump and P.can("jump") == true
    k.down = keys.pressed.dive == true
    return k
end

-- The game has the player back.
local function let_go()
    if Way.on == nil then return end
    Crawl.stop(Way)
    put = nil
    Mover.free({ 0, 0, 0 })
end

local function carry(ped, dt)
    local feet = Crawl.feet(Way)
    Mover.hold(ped, feet, Way.f and { Way.f[1] * 2, Way.f[2] * 2, 0 } or nil, dt)
    put = add(feet, UP, FEET)
end

local function move(ped, at, dt, k)
    if Way.on == nil then Crawl.start(Way, add(at, UP, -FEET), Game.velocity(ped), facing(ped)) end
    local event = Crawl.step(Way, k, dt)
    if event == "leap" then
        P.use("jump")
        Sound.play("minzu/leap", Way.at)
    elseif event == "land" or event == "grip" then
        Sound.play("minzu/land", Way.at, math.min(1, 0.3 + (Way.fell or 0) / 12))
    elseif event == "corner" and Way.on == "wall" and not told.wall then
        told.wall = true
        Game.log(string.format("the small one is on a wall, normal %.2f %.2f %.2f", Way.n[1], Way.n[2], Way.n[3]))
    elseif event == "splash" then
        over = "fell into the water"
    elseif event == "lost" and Way.on == "air" and Way.t > 5 then
        over = "fell too far"
    end
    carry(ped, dt)
end

-- Signals ----------------------------------------------------------------------------------------

-- Bows of light fly from his feelers to a vehicle; `arrives(o)` is called when they are there.
local function send(o, arrives)
    local from = eye or Way.at
    local s = { t = 0, from = from, e = o.e, far = math.max(1, len(sub(o.at, from))), arrives = arrives, bows = {} }
    for i = 1, BOWS do s.bows[i] = Stock.take("signal") end
    table.insert(signals, s)
    Sound.play("minzu/signal", from)
end

local function tick_signals(dt)
    for i = #signals, 1, -1 do
        local s = signals[i]
        s.t = s.t + dt
        local to = Game.exists(s.e) and Game.coords(s.e)
        local whole = math.max(0.15, s.far / BEAM)
        if to then
            local d = norm(sub(to, s.from))
            local side = norm(cross(d, UP))
            for n = 1, BOWS do
                local k = (s.t - (n - 1) * BOW_EVERY) / whole
                if s.bows[n] and k >= 0 and k < 1 then
                    -- They turn a little on the way.
                    local z = rotate(cross(side, d), d, k * 2 + n * 0.8)
                    Stock.put(s.bows[n], mix(s.from, to, k), cross(d, z), d, z)
                elseif s.bows[n] then
                    Stock.show_piece(s.bows[n], false)
                end
            end
        end
        if s.arrives and s.t >= whole and to then
            local arrives = s.arrives
            s.arrives = nil
            lamp(add(to, UP, 0.8), 6, 45, 0.3)
            arrives({ e = s.e, at = to })
        end
        if not to or s.t > whole + BOWS * BOW_EVERY then
            for n = 1, BOWS do Stock.give(s.bows[n]) end
            table.remove(signals, i)
        end
    end
end

-- Machines ---------------------------------------------------------------------------------------

local function release(why, at)
    if machine == nil then return end
    if Game.exists(machine.e) and machine.state == "drives" then
        call("VEHICLE::SET_VEHICLE_STEER_BIAS", "h,f32->", machine.e, 0)
        if machine.drive and machine.took > 1 then
            Game.log(string.format("drove a vehicle from outside for %.1f s: wanted up to %.1f m/s, it went up to %.1f m/s, turned %.1f rad", machine.took, machine.most, machine.real, machine.turned))
        end
    end
    if at then Sound.play("minzu/lose", at) end
    machine = nil
    return why
end

-- Whoever sits in it gets out.
local function empty(e)
    local some = false
    for _, seat in ipairs(SEATS) do
        local who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", e, seat)
        if who and who ~= Game.owner and Game.exists(who) and not Game.dead(who) then
            some = some or seat == -1
            if not machine.out[who] then
                machine.out[who] = true
                call("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", who, 0, 0)
            end
        end
    end
    return not some
end

local function mend(o)
    broken[o.e] = nil
    call("VEHICLE::SET_VEHICLE_UNDRIVEABLE", "h,b->", o.e, false)
    call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", o.e, WHOLE)
    Sound.play("minzu/mend", o.at)
end

-- The locks spring open, the door opens, the engine starts.
local function open(o)
    if machine == nil or machine.e ~= o.e then return end
    if broken[o.e] then mend(o) end
    machine.state, machine.t = "opens", 0
    call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", o.e, 1)
    call("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", o.e, 0, false, false)
    call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", o.e, true, true, false)
    empty(o.e)
    Sound.play("minzu/unlock", o.at)
end

local function begin_machine(at)
    local o = Aim.vehicle(REACH, REACH_WIDE)
    if o == nil then return "Look at a vehicle" end
    P.use("power3")
    machine = { e = o.e, t = 0, state = "signal", out = {}, took = 0, most = 0, real = 0, turned = 0 }
    send(o, open)
    return nil
end

local function drive(m, at, keys, dt)
    local e = m.e
    local ahead, up = Game.axes(e)
    local right, on = keys.way()
    local wheels = call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", e) ~= false
    local v = Game.velocity(e)
    local real = dot(v, ahead)
    local speed, turn = Remote.step(m.drive, { ahead = on, right = right, fast = keys.held("sprint"), brake = keys.held("jump") }, real, wheels, dt)
    m.took, m.real = m.took + dt, math.max(m.real, math.abs(real))
    if speed then
        m.most, m.turned = math.max(m.most, math.abs(speed)), m.turned + math.abs(turn) * dt
        call("VEHICLE::SET_VEHICLE_FORWARD_SPEED", "h,f32,b->", e, speed, false)
        -- Round what is up for the vehicle; not while it goes straight: on a hill it has to tilt by itself.
        if math.abs(turn) > 0.02 then call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", e, up[1] * turn, up[2] * turn, up[3] * turn) end
        call("VEHICLE::SET_VEHICLE_STEER_BIAS", "h,f32->", e, -m.drive.steer)
    end
    if m.drive.hit and m.drive.hit > 6 then Fx.shake(math.min(0.6, m.drive.hit / 30)) end
    m.speed = math.abs(real)
end

local function tick_machine(at, dt, keys)
    local m = machine
    if m == nil then return nil end
    m.t = m.t + dt
    m.at = Game.exists(m.e) and Game.coords(m.e)
    if not m.at then return release("It is gone", at) end
    m.far = len(sub(m.at, at))
    if m.far > SIGNAL then return release("Too far away: no signal", at) end
    if m.state == "signal" then
        if m.t > 3 then return release(nil, at) end
    elseif m.state == "opens" then
        if m.t >= OPENS and (empty(m.e) or m.t >= WAITS) then
            call("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", m.e, 0, false)
            call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", m.e, false)
            call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", m.e, true, true, false)
            m.state, m.drive = "drives", Remote.new(dot(Game.velocity(m.e), (Game.axes(m.e))))
            return "You drive it: " .. Keys.name("power3") .. " lets go"
        end
    elseif broken[m.e] then
        return release("It is broken", at)
    else
        drive(m, at, keys, dt)
    end
    return nil
end

-- Its engine comes to pieces.
local function smash(o)
    local first = broken[o.e] == nil
    broken[o.e] = OFF_AGAIN
    local ahead, up = Game.axes(o.e)
    local low, high = Game.reach(o.e)
    local nose = add(add(o.at, ahead, high and high[2] * 0.75 or 1.6), up, high and high[3] * 0.4 or 0.4)
    call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", o.e, BROKEN)
    call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", o.e, false, true, true)
    call("VEHICLE::SET_VEHICLE_UNDRIVEABLE", "h,b->", o.e, true)
    Sound.play("minzu/smash", nose)
    Fx.puff("col_bang_metal", nose, 1.4)
    lamp(add(nose, UP, 0.4), 7, 70, 0.35)
    local v = Game.velocity(o.e)
    for _ = 1, 12 do Bits.add(add(nose, { random(-0.5, 0.5), random(-0.3, 0.3), 0.1 }), add(v, { random(-2.4, 2.4), random(-2.4, 2.4), random(2.5, 5.5) }), random(0.8, 1.5), { "bits" }) end
    if first and not told.smash then
        told.smash = true
        Game.log(string.format("a vehicle comes to pieces at %.1f m/s", len(v)))
    end
end

local function tick_broken(dt)
    for e, left in pairs(broken) do
        if not Game.exists(e) then
            broken[e] = nil
        elseif left <= 0 then
            call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", e, false, true, true)
            broken[e] = OFF_AGAIN
        else
            broken[e] = left - dt
        end
    end
end

-- Tickling ---------------------------------------------------------------------------------------

local function begin_tickle(at)
    local from, dir = Aim.look()
    if dir == nil then return nil end
    local best, least = nil, math.huge
    for _, o in ipairs(Around.cone(from, dir, LEAPS_AT + 1, LEAPS_WIDE)) do
        local d = sub(o.at, from)
        local off = len(add(d, dir, -dot(d, dir))) + 0.15 * o.far
        if not o.car and off < least and len(sub(o.at, at)) < LEAPS_AT then best, least = o, off end
    end
    if best == nil then return "Nobody near enough to tickle" end
    P.use("power1")
    tickle = { t = 0, e = best.e, state = "leap", from = Way.at, whole = 0.18 + 0.035 * len(sub(best.at, at)), foe = Game.attacks(best.e, Game.owner) }
    Sound.play("minzu/leap", at)
    return nil
end

-- They drop what they hold: a command seen in no example, so what it says is written down; after that their hands are
-- emptied by one that is known.
local function disarm(e, at)
    local dropped = call("WEAPON::MAKE_PED_DROP_WEAPON", "h,b,i32,b,b->h", e, true, 0, false, false)
    local fell = dropped ~= nil and dropped ~= 0 and Game.exists(dropped)
    if not told.drop then
        told.drop = true
        Game.log("somebody is tickled; their weapon falls: " .. tostring(fell))
    end
    Game.empty_hands(e)
    if fell then Sound.play("minzu/drop", at) end
end

local function end_tickle(at)
    local t = tickle
    tickle = nil
    if t == nil then return end
    Sound.hush()
    if t.state == "holds" and Game.exists(t.e) then
        People.obey(t.e, false)
        Anim.stop(t.e, "mz_tickled")
        if not Game.dead(t.e) and not Game.riding(t.e) then People.flee(t.e, at) end
    end
    local out = t.out or UP
    Crawl.fly(Way, Way.at, { out[1] * 2.6, out[2] * 2.6, 2.2 }, level(out))
end

-- He leaps at them, and runs round and round between their hips and their neck.
local function tick_tickle(ped, dt)
    local t = tickle
    t.t = t.t + dt
    local alive = Game.exists(t.e) and not Game.dead(t.e) and not Game.riding(t.e)
    local middle = alive and Game.coords(t.e)
    if not middle then return end_tickle(Way.at) end
    local hips, head = Game.bone(t.e, HIPS) or middle, Game.bone(t.e, HEAD) or add(middle, UP, 0.6)
    if len(sub(hips, middle)) > 2 or len(sub(head, hips)) < 0.1 then hips, head = middle, add(middle, UP, 0.6) end
    local axis = norm(sub(head, hips))
    local side = math.abs(axis[3]) < 0.9 and UP or level(sub(t.from, middle))
    side = norm(add(side, axis, -dot(side, axis)))
    if t.state == "leap" then
        local k = math.min(1, t.t / t.whole)
        local goal = add(mix(hips, head, 0.55), side, OFF_BODY)
        local before = Way.at
        Way.at = add(mix(t.from, goal, k), UP, 0.45 * math.sin(k * math.pi))
        Way.n, Way.f, Way.on = UP, level(sub(goal, t.from)), "air"
        Way.v, Way.jump = sub(Way.at, before), false
        t.out = side
        if k >= 1 then
            t.state, t.t = "holds", 0
            People.obey(t.e, true)
            Anim.play(t.e, "mz_tickled", 0.15)
            disarm(t.e, hips)
            Sound.speak("minzu/laugh", head)
        end
    else
        local a = t.t * ROUND
        local out = rotate(side, axis, a)
        local high = 0.45 + 0.33 * math.sin(t.t * 2.9)
        Way.at = add(mix(hips, head, high), out, OFF_BODY)
        Way.n, Way.f = out, norm(add(cross(axis, out), axis, 0.7 * math.cos(t.t * 2.9)))
        Way.v, Way.jump, Way.on = { 0, 0, 0 }, false, "wall"
        t.out = out
        Sound.follow(head)
        if math.floor(t.t * 4.5) ~= math.floor((t.t - dt) * 4.5) then Sound.play("minzu/tickle", Way.at, 0.7) end
        if t.t >= TICKLES then return end_tickle(Way.at) end
    end
end

-- Looking round ----------------------------------------------------------------------------------

local function begin_scan(at)
    P.use("ultimate")
    scan = Scan.new(at)
    Sound.play("minzu/scan", at)
    lamp(add(at, UP, 0.2), 8, 40, 0.5)
end

local function tick_scan(at, dt)
    shown = nil
    if scan == nil then return end
    if Scan.tick(scan, dt) then
        scan = nil
        return
    end
    local some = 0
    for _, o in ipairs(Around.all()) do
        if len(sub(o.at, scan.at)) < Scan.radius(scan) then
            local what = o.car and "car" or Game.attacks(o.e, Game.owner) and "foe" or "person"
            if Scan.pass(scan, o.e, what, o.at) then some = some + 1 end
        end
    end
    if some > 0 then Sound.play("minzu/found", at, 0.8) end
    for i = #scan.marks, 1, -1 do
        local m = scan.marks[i]
        local p = Game.exists(m.e) and Game.coords(m.e)
        if p then m.at = p else table.remove(scan.marks, i) end
        if p and m.what == "car" then m.note = broken[m.e] and "BROKEN" or machine and machine.e == m.e and machine.state == "drives" and "YOURS" or nil end
    end
    shown = Film.view()
    if shown then shown.from = at end
end

-- Blows ------------------------------------------------------------------------------------------

-- A single one is enough. A vehicle counts when one of its wheels goes over him; between them he is safe.
local function tick_blows(ped, dt)
    local now = Game.health(ped)
    if now and health and now < health then over = "one hit was enough" end
    health = now
    look_in = look_in - dt
    if look_in <= 0 then
        look_in, cars = LOOKS, {}
        for _, e in ipairs(Game.vehicles()) do
            local at = Game.coords(e)
            if at and len(sub(at, Way.at)) < 25 then
                local low, high = Game.reach(e)
                table.insert(cars, { e = e, low = low or { -0.95, -2.3, -0.65 }, high = high or { 0.95, 2.3, 0.85 } })
            end
        end
    end
    if Way.on ~= "floor" then return end
    for _, c in ipairs(cars) do
        local at = Game.exists(c.e) and Game.coords(c.e)
        local v = at and Game.velocity(c.e)
        if at and len({ v[1], v[2], 0 }) > FAST_CAR then
            local ahead = Game.axes(c.e)
            local d = sub(Way.at, at)
            local y, x = dot(d, level(ahead)), math.abs(dot(d, { level(ahead)[2], -level(ahead)[1], 0 }))
            if y > c.low[2] and y < c.high[2] and x > UNDER and x < c.high[1] + TRACK and d[3] < 0 and d[3] > c.low[3] - 0.6 then over = "a wheel went over him" end
        end
    end
end

function Tinker.over() return over end

-- All together -----------------------------------------------------------------------------------

-- Where his body is and what it does, for lib/scuttle.luau: two tables, or nil while he rides.
function Tinker.shape(ped)
    if Game.riding(ped) then return nil end
    local to
    if Way.on then
        to = { at = Way.at, n = Way.n, f = Way.f, velocity = Way.v, air = Way.on == "air" }
    else
        local at = Game.coords(ped)
        if at == nil then return nil end
        local p, n = Game.ray_cars(add(at, UP, 0.4), add(at, UP, -1.6))
        to = { at = p or add(at, UP, -FEET), n = n or UP, f = facing(ped), velocity = { 0, 0, 0 }, air = p == nil }
    end
    local mood = { hold = tickle ~= nil and tickle.state == "holds" }
    local _, dir = Aim.look()
    if dir and to.n[3] > 0.7 and not mood.hold then
        local off = math.atan2(-dir[1], dir[2]) - math.atan2(-to.f[1], to.f[2])
        off = (off + math.pi) % (2 * math.pi) - math.pi
        mood.look = math.abs(off) < 2 and off or 0
        mood.nod = 0.6 * math.asin(math.max(-1, math.min(1, dir[3]))) + 0.05
    end
    if machine then
        mood.work, mood.slide = machine.state == "drives" and 0.55 or 1, { 1, 0.7 }
        if machine.at then
            local d = sub(machine.at, to.at)
            local off = math.atan2(-d[1], d[2]) - math.atan2(-to.f[1], to.f[2])
            mood.look, mood.nod = (off + math.pi) % (2 * math.pi) - math.pi, 0.15
        end
    elseif #signals > 0 then
        mood.work, mood.slide = 1, { 0.8, 1 }
    end
    if scan and scan.t < 1.4 then mood.slide, mood.look, mood.nod = { 1, 1 }, 0.9 * math.sin(scan.t * 4.5), 0.25 end
    if show then
        -- He sets his lenses, one after the other: it opens, slides all the way out, and back until the picture is sharp.
        local t = math.max(0, show.t)
        if not show.long then t = t * 1.8 end
        local function set(from) return 0.95 * smooth((t - from) / 0.22) - 0.60 * smooth((t - from - 0.30) / 0.16) + 0.15 * smooth((t - from - 0.50) / 0.10) end
        mood.slide = { set(0.25), set(0.95) }
        mood.shut = { t < 0.18 and 1 or 0, t < 0.88 and 1 or 0 }
        mood.look = t < 0.85 and 0.30 or t < 1.5 and -0.30 or 0
        mood.nod, mood.crouch = 0.30, 1 - smooth(t / 0.3)
    end
    return to, mood
end

-- His body was drawn: `pose` as lib/scuttle.luau gives it, `steps`: so many times three feet have come down until now.
function Tinker.drawn(pose, steps, speed)
    eye = pose.eye
    if steps < stepped then stepped = steps end
    if steps == stepped then return end
    stepped = steps
    if show and show.t < 0 or steps % 2 == 1 then return end
    Sound.play("minzu/step", Way.at or pose.eye, 0.25 + 0.05 * math.min(5, speed))
end

-- Where the picture is taken from: close to the ground behind him, or behind the vehicle that he drives.
Tinker.CLOSE = { far = 0.80, up = 0.13, base = 0.06, near = 0.16, clear = 0.07, wide = 8 }
function Tinker.camera()
    if machine and machine.state == "drives" and machine.at then
        local k = math.min(1, (machine.speed or 0) / Remote.TOP_FAST)
        return { at = machine.at, far = 6.2 + 1.5 * k, up = 0.9, wide = 8 * k }
    end
    if Way.on == nil then return Tinker.CLOSE end
    local c = Tinker.CLOSE
    local fast = math.min(1, len(Way.v) / Crawl.RUNS)
    local far = tickle and 1.7 or c.far + 0.25 * fast
    return { at = add(Way.at, Way.n, c.base), far = far, up = c.up, base = 0, near = c.near, clear = c.clear, wide = c.wide + 8 * fast }
end

-- Whether he is not on the ground: while he is carried the game does not know.
function Tinker.aloft(ped)
    if Way.on then return Way.on ~= "floor" end
    return Game.airborne(ped)
end

function Tinker.want(at)
    Stock.want(at)
    Anim.want("mz_tickled")
end

-- He has come out of the shell.
function Tinker.enter(_, long) if show and show.t < 0 then show = { t = 0, long = long == true } end end

local function tick_show(at, dt)
    if show == nil or show.t < 0 then return end
    if show.t == 0 then Sound.play("minzu/enter", at) end
    show.t = show.t + dt * (show.long and 1 or 1.8)
    for i, from in ipairs({ 0.22, 0.92 }) do
        if show.t >= from and not show[i] then
            show[i] = true
            Sound.play("minzu/focus", eye or at)
        end
    end
    if show.t > 1.75 then show = nil end
end

local function tick_lights(dt)
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, AMBER, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
    if eye and Way.on then Fx.light(eye, AMBER, 1.6, (machine or #signals > 0) and 5 or 1.5) end
end

-- What the keys begin. Returns what the player is to be told, or nil.
local function begin(at, keys)
    local word = nil
    if machine then
        -- While he drives, the keys belong to the vehicle.
        if keys.pressed.power3 and machine.t > 0.3 then release(nil, at) end
        if keys.pressed.ultimate and P.can("ultimate") then begin_scan(at) end
        return nil
    end
    for _, id in ipairs({ "ultimate", "power3", "power2", "power1" }) do
        if keys.pressed[id] then
            local can, why = P.can(id)
            if not can then
                word = why
            elseif id == "ultimate" then
                begin_scan(at)
            elseif id == "power3" then
                word = begin_machine(at)
            elseif id == "power2" then
                local o = Aim.vehicle(REACH, REACH_WIDE)
                if o then
                    P.use("power2")
                    send(o, smash)
                else
                    word = "Look at a vehicle"
                end
            elseif id == "power1" then
                word = begin_tickle(at)
            end
        end
    end
    return word
end

-- Every frame while he is MINZU. `keys`: lib/keys.luau, or Keys.NONE. Returns what the player is to be told, or nil.
function Tinker.tick(ped, dt, keys)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    P.tick(dt)
    blind_in = blind_in - dt
    if blind_in <= 0 then
        blind_in = BLIND_AGAIN
        People.blind(ped, true)
    end
    if put and len(sub(at, put)) > ELSEWHERE then -- the game has moved the player
        end_tickle(at)
        let_go()
    end
    Around.tick(dt, true)

    local word = nil
    if Game.riding(ped) or Game.limp(ped) or Game.boarding(ped) then
        end_tickle(at)
        release(nil, nil)
        let_go()
        if Game.riding(ped) then eye = nil end
    else
        if keys ~= Keys.NONE then
            Keys.keep("INPUT_JUMP")
            Keys.keep("INPUT_DUCK")
        end
        if tickle == nil and Way.on then word = begin(Way.at, keys) end
        if tickle then
            tick_tickle(ped, dt)
            carry(ped, dt)
        else
            move(ped, at, dt, wishes(keys, machine ~= nil or keys == Keys.NONE))
        end
        word = tick_machine(Way.at, dt, keys) or word
        tick_blows(ped, dt)
        at = Way.at
    end
    tick_show(at, dt)
    tick_signals(dt)
    tick_broken(dt)
    Bits.tick(dt)
    tick_scan(at, dt)
    tick_lights(dt)
    return word
end

-- The keys and the energy; the marks of what he has found; how the vehicle goes that he drives.
function Tinker.hud(tint)
    local w, h = vise.ui.viewport_size()
    if scan and shown then
        local lines, words = Scan.draw(scan, shown, shown.from, w, h)
        for _, l in ipairs(lines) do vise.ui.draw_line(l[1], l[2], l[3], l[4], l[5][1], l[5][2], l[5][3], l[6], l[7]) end
        for _, t in ipairs(words) do
            Draw.text(t[1] + 1, t[2] + 1, t[3], h * 0.016, { 0, 0, 0 }, 0.8 * t[5], "center", true)
            Draw.text(t[1], t[2], t[3], h * 0.016, t[4], t[5], "center", true)
        end
    end
    if machine and machine.state == "drives" and machine.far then
        local s = h / 1080
        local x, y = w / 2, h - 150 * s
        vise.ui.draw_rect(x - 130 * s, y, 260 * s, 58 * s, 0.03, 0.03, 0.05, 0.6, 8 * s)
        Draw.text(x - 112 * s, y + 14 * s, string.format("%d km/h", math.floor((machine.speed or 0) * 3.6 + 0.5)), 28 * s, { 0.95, 0.93, 0.88 }, 1, "left", true)
        for i = 1, 5 do -- how strong the signal is
            local on = machine.far < SIGNAL * (1 - (i - 1) / 5)
            local high = (8 + 6 * i) * s
            vise.ui.draw_rect(x + (36 + 15 * i) * s, y + 48 * s - high, 10 * s, high, tint[1], tint[2], tint[3], on and 1 or 0.2, 2 * s)
        end
    end
    P.hud(tint)
end

-- With a shell round him he shows himself when it opens.
function Tinker.start()
    P.reset()
    over, health = nil, nil
    show = { t = Settings.values.morph == "Off" and 0 or -1, long = false }
end

-- Everything is as it was, at once; the player stands where a human can stand.
function Tinker.stop(ped)
    if tickle and tickle.state == "holds" and Game.exists(tickle.e) then
        People.obey(tickle.e, false)
        Anim.stop(tickle.e, "mz_tickled")
    end
    release(nil, nil)
    if Way.on then
        local to = ped and Game.exists(ped) and Crawl.room(Way)
        Crawl.stop(Way)
        Mover.free({ 0, 0, 0 })
        if to then Game.place(ped, add(to, UP, FEET + 0.02)) end
    end
    if ped and Game.exists(ped) and blind_in ~= 0 then People.blind(ped, false) end
    Sound.hush()
    Bits.clear()
    signals, broken, cars, lamps = {}, {}, {}, {}
    tickle, scan, shown, show, put, eye, health, over = nil, nil, nil, nil, nil, nil, nil, nil
    look_in, blind_in, stepped = 0, 0, 0
    Around.tick(0, false)
    Stock.empty()
    Stock.remove()
    Stock.retry()
end

function Tinker.care(dt) Stock.tick(dt) end
function Tinker.unload() Stock.unload() end

return Tinker
