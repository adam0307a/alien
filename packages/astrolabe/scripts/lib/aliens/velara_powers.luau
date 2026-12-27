-- What VELARA can do: take off, beat her wings, glide and dive; throw balls of silk from her tail that slow down whoever
-- they hit and stop them with the third; lay a sticky web on the ground; blow away what stands ahead of her with one beat
-- of both wings; and shake dust from them in which everybody moves as if in a dream.
-- Call from vise.on_tick or on_unload only.

local Aim = require("@/aim")
local Around = require("@/around")
local Flight = require("@/flight")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Mire = require("@/mire")
local Mover = require("@/mover")
local Powers = require("@/powers")
local Props = require("@/props")
local Sound = require("@/sound")
local add, sub, dot, len, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Wings = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local ROSE, SILVER = { 255, 120, 96 }, { 255, 224, 206 }

local TAKES_OFF, FALLS = 9, -9 -- metres a second: up from the ground; down, from which on her wings open by themselves
local ELSEWHERE = 8 -- metres: the game has put the player somewhere else
local LANDS = 0.45 -- seconds she crouches after a landing
local HARD = 14 -- metres a second: a landing that is felt
local SIDE = 2.3 -- metres beside her that her wings need

local THROW, THROWS = 0.15, 0.44 -- seconds until the ball leaves the tail; until the tail hangs again
local BALL, DROPS, WIDE, REACH = 46, 5, 0.8, 90 -- metres a second; the same every second down; metres it may miss somebody by; metres it flies
local SHARES, STICKS = { 0.55, 0.28, 0 }, 14 -- what somebody has left of their pace after one, two and three balls; seconds
local WEB, WEB_FAR, WEB_STAYS, WEB_SHARE = 3.5, 30, 20, 0.12 -- metres; seconds
local GUST, GUST_WIDE, GUST_AT, GUSTS = 17, 7, 0.13, 0.5 -- metres; seconds until it blows; until her wings are back
local CLOUD, CLOUD_FAR, CLOUD_STAYS, CLOUD_SHARE = 8, 26, 11, 0.20
local SPREADS = 0.7 -- seconds until the cloud is as large as it gets
local RENEW = 0.3 -- seconds a hold lasts that is renewed in every frame

local P = Powers.new({
    { id = "power1", name = "Silk ball", wait = 0.45, cost = 0.05 },
    { id = "power2", name = "Sticky web", wait = 4, cost = 0.16 },
    { id = "power3", name = "Gust", wait = 1.1, cost = 0.10 },
    { id = "ultimate", name = "Dust cloud", wait = 14, cost = 0.40 },
    { id = "jump", name = "Take off, beat", wait = 0, cost = 0.012 },
    { id = "dive", name = "Glide", wait = 0 },
    { id = "sprint", name = "Dive", wait = 0 },
})

Sound.takes("velara", { enter = 2, step = 4, flap = 4, take = 2, land = 2, dive = 2, silk = 3, splat = 3, web = 2, gust = 2, dust = 2 })

local Stock = Props.new("VELARA's silk", "velara silk, build 1", "velara", {
    { name = "ball", models = { "vl_silk" }, count = 5 }, { name = "gust_a", models = { "vl_gust_a" }, count = 3 }, { name = "splat", models = { "vl_splat" }, count = 9 },
    { name = "wrap_a", models = { "vl_wrap_a" }, count = 8 }, { name = "wrap_b", models = { "vl_wrap_b" }, count = 10 }, { name = "gust_b", models = { "vl_gust_b" }, count = 6 },
    { name = "dust", models = { "vl_dust_a", "vl_dust_b" }, count = 22 }, { name = "web", models = { "vl_web" }, count = 8 }, { name = "gust_c", models = { "vl_gust_c" }, count = 6 },
})

local age = 0
local flight = nil -- she is carried: lib/flight.luau
local landed = 0 -- seconds left of a landing
local throw = nil -- { t, to, thrown }
local gust = nil -- { t, way, blown }
local shown = nil -- she opens her wings after the shell: { t, long }
local balls, webs, clots, winds, lamps = {}, {}, {}, {}, {}
local cloud = nil -- { at, t, bits = { { piece, a, r, z, spin }, ... } }
local silk = {} -- handle -> { o, hits, left, pieces = { { piece, up or here }, ... } }
local moves = { spread = 0 } -- how her wings are to lie: for lib/sail.luau
local puff_in, seen_beats = 0, 0
local told = {}

local function random(from, to) return from + (to - from) * math.random() end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function lamp(at, colour, range, power, life) table.insert(lamps, { at = at, colour = colour, range = range, power = power, t = 0, life = life }) end
local function dust(at, size) Fx.puff("sp_interaction_ground_dust_med", at, size, "exp_core") end
local function facing(yaw) return { -math.sin(yaw), math.cos(yaw), 0 } end
local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local World = { ray = Game.ray_cars, water = Game.water_level }

-- Where the keys ask to go, level; nil when none is held.
local function wish(keys, look)
    local right, ahead = keys.way()
    if right == 0 and ahead == 0 then return nil end
    local f = level(look)
    return norm({ f[1] * ahead + f[2] * right, f[2] * ahead - f[1] * right, 0 })
end

-- Three axes for something flat that lies on a surface with the normal `n`.
local function lies(n, turn)
    local x = norm(cross(math.abs(n[2]) < 0.9 and { 0, 1, 0 } or { 1, 0, 0 }, n))
    x = rotate(x, n, turn or 0)
    return x, cross(n, x), n
end

-- Flying ----------------------------------------------------------------------------------------

local function take_off(ped, at, up)
    flight = Flight.new(add(at, UP, -FEET), Game.velocity(ped), Game.heading(ped) or 0, up)
    landed, seen_beats = 0, 0
    if up > 0 then
        Sound.play("velara/take", at)
        dust(add(at, UP, -FEET), 1.3)
    end
end

local function let_go(v)
    if flight == nil then return end
    flight = nil
    Mover.free(v or { 0, 0, 0 })
end

local function touch_down(at)
    local f = flight
    local speed = len({ f.v[1], f.v[2], 0 })
    local way = level(f.v)
    landed = LANDS
    Sound.play("velara/land", at, 0.6 + 0.4 * math.min(1, f.fell / HARD))
    if f.fell > HARD or speed > 25 then
        Fx.shake(0.5)
        Fx.startle(f.at, 18)
        for k = -1, 1 do dust(add(f.at, { way[2], -way[1], 0 }, k), 1.4) end
    else
        dust(f.at, 0.9)
    end
    let_go(add({ 0, 0, 0 }, way, math.min(6, speed)))
end

local function fly(ped, dt, keys, look)
    local f = flight
    local tired = P.can("jump") ~= true
    local w = { dir = wish(keys, look), look = look, beat = keys.pressed.jump and not tired, up = keys.held("jump") and not tired, glide = keys.held("dive"), dive = keys.held("sprint") }
    local was = f.way
    local state = Flight.step(f, World, w, dt)
    if f.beaten then P.use("jump") end
    if f.way == "dive" and was ~= "dive" then Sound.play("velara/dive", add(f.at, UP, FEET)) end
    if f.bumped then
        Sound.play("velara/land", f.bumped.at, 0.7)
        f.bumped = nil
    end
    Mover.hold(ped, f.at, nil, dt)
    Game.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, f.yaw)
    if state == "land" then
        touch_down(add(f.at, UP, FEET))
    elseif state == "lost" then
        Game.log("no ground under her, the game has her back")
        let_go(f.v)
    end
end

-- Silk ------------------------------------------------------------------------------------------

local function begin_throw(ped, at)
    local to, dir = Aim.target(at, REACH)
    if to == nil then return end
    P.use("power1")
    throw = { t = 0, to = to }
    if flight == nil then Aim.face(ped, dir, 0.6) end
    Sound.play("velara/silk", at)
end

-- One more ball sticks to somebody. `at`: where it hit.
local function stick(o, at, way)
    local s = silk[o.e]
    if s == nil then
        s = { o = o, hits = 0, left = 0, pieces = {} }
        silk[o.e] = s
    end
    s.hits, s.left = math.min(#SHARES, s.hits + 1), STICKS
    Mire.hold(o, "silk", SHARES[s.hits], STICKS)
    if #s.pieces < #SHARES then
        local piece = Stock.take(o.car and "splat" or s.hits == 2 and "wrap_a" or "wrap_b")
        if piece and o.car then
            -- Where it is seen from the vehicle.
            local yaw = Game.heading(o.e) or 0
            local d, y = sub(at, o.at), facing(yaw)
            local flat = norm({ way[1], way[2], 0.25 * way[3] - 0.15 })
            local n = { -flat[1], -flat[2], -flat[3] }
            local function here(v) return { dot(v, { y[2], -y[1], 0 }), dot(v, y), v[3] } end
            table.insert(s.pieces, { piece = piece, here = here(d), n = here(n) })
        elseif piece then
            table.insert(s.pieces, { piece = piece, up = ({ 0.28, -0.45, 0.02 })[s.hits], turn = random(0, 6) })
        end
    end
    if s.hits == #SHARES and not told.third then
        told.third = true
        Game.log("three balls of silk: " .. (o.car and "a vehicle" or "somebody") .. " is to stand still")
    end
end

local function tick_silk(dt)
    for e, s in pairs(silk) do
        s.left = s.left - dt
        local at = s.left > 0 and Game.exists(e) and Game.coords(e)
        if not at then
            for _, p in ipairs(s.pieces) do Stock.give(p.piece) end
            silk[e] = nil
        else
            local yaw = Game.heading(e) or 0
            local y = facing(yaw)
            local x = { y[2], -y[1], 0 }
            local lying = not s.o.car and Game.limp(e)
            for _, p in ipairs(s.pieces) do
                if p.here then
                    local function out(v) return add(add({ 0, 0, v[3] }, x, v[1]), y, v[2]) end
                    Stock.put(p.piece, add(at, out(p.here)), lies(norm(out(p.n)), p.piece))
                elseif lying then
                    Stock.show_piece(p.piece, false)
                else
                    Stock.put(p.piece, add(at, UP, p.up), rotate(x, UP, p.turn), rotate(y, UP, p.turn), UP)
                end
            end
        end
    end
end

local function splash(at, n)
    Sound.play("velara/splat", at)
    local piece = Stock.take("splat")
    if piece then
        Stock.put(piece, add(at, n, 0.02), lies(n, random(0, 6)))
        table.insert(clots, { piece = piece, left = 7 })
    end
end

local function tick_balls(dt)
    for i = #balls, 1, -1 do
        local b = balls[i]
        local before = b.at
        b.v = add(b.v, UP, -DROPS * dt)
        b.at, b.gone = add(b.at, b.v, dt), b.gone + len(b.v) * dt
        local way = norm(b.v)
        local wall, n = Game.ray(before, b.at)
        local o, where = Around.on_way(before, wall or b.at, WIDE)
        if o then
            Sound.play("velara/splat", where)
            stick(o, where, way)
            lamp(where, SILVER, 3, 14, 0.2)
        elseif wall then
            splash(wall, n)
        end
        if o or wall or b.gone > REACH then
            Stock.give(b.piece)
            table.remove(balls, i)
        else
            local x = math.abs(way[3]) < 0.95 and norm(cross(way, UP)) or { 1, 0, 0 }
            x = rotate(x, way, age * 9)
            Stock.put(b.piece, b.at, x, cross(way, x), way)
        end
    end
    for i = #clots, 1, -1 do
        clots[i].left = clots[i].left - dt
        if clots[i].left <= 0 then
            Stock.give(clots[i].piece)
            table.remove(clots, i)
        end
    end
end

local function tick_throw(dt, at, tail)
    if throw == nil then return end
    throw.t = throw.t + dt
    if throw.t >= THROW and not throw.thrown then
        throw.thrown = true
        local from = tail or at
        local piece = Stock.take("ball")
        if piece then
            local d = sub(throw.to, from)
            local seconds = len(d) / BALL
            table.insert(balls, { piece = piece, at = from, v = add(add({ 0, 0, 0 }, norm(d), BALL), UP, DROPS * seconds / 2), gone = 0 })
        end
        lamp(from, SILVER, 3, 12, 0.15)
    end
    if throw.t >= THROWS then throw = nil end
end

-- The web ---------------------------------------------------------------------------------------

local function drop_web(i)
    for _, piece in ipairs(webs[i].pieces) do Stock.give(piece) end
    table.remove(webs, i)
end

local function begin_web(at, look)
    local eye = Aim.look()
    if eye == nil then return nil end
    local from = add(eye, look, math.max(0, dot(sub(at, eye), look)))
    local foot, n = Game.ray(from, add(from, look, WEB_FAR))
    if foot == nil or n[3] < 0.6 then
        local over = foot and add(foot, n, 0.4) or add(from, look, WEB_FAR * 0.6)
        foot, n = Game.ray(over, add(over, UP, -40))
    end
    if foot == nil or n[3] < 0.6 then return "No ground there for a web" end
    P.use("power2")
    if #webs == 2 then drop_web(1) end
    local web = { at = foot, n = n, t = 0, turn = random(0, 6), pieces = {} }
    for k = 1, 4 do web.pieces[k] = Stock.take("web") end
    table.insert(webs, web)
    Sound.play("velara/web", foot)
    lamp(add(foot, n, 0.6), SILVER, 5, 25, 0.35)
    return nil
end

local function tick_webs(dt)
    for i = #webs, 1, -1 do
        local w = webs[i]
        w.t = w.t + dt
        if w.t > WEB_STAYS then
            drop_web(i)
        else
            -- Its quarters slide out from the middle, and sink into the ground in the end.
            local open = 1 - smooth(w.t / 0.22)
            local deep = 0.10 * smooth((w.t - WEB_STAYS + 0.8) / 0.8)
            for k, piece in pairs(w.pieces) do
                local x, y, z = lies(w.n, w.turn + k * math.pi / 2)
                Stock.put(piece, add(add(add(w.at, x, -1.5 * open), y, -1.5 * open), z, 0.012 + 0.004 * i - deep), x, y, z)
            end
            for _, o in ipairs(Around.near(w.at, WEB)) do
                if math.abs(o.at[3] - (o.car and 0.6 or FEET) - w.at[3]) < 1.3 then Mire.hold(o, "web", WEB_SHARE, RENEW) end
            end
        end
    end
end

-- The gust --------------------------------------------------------------------------------------

local function begin_gust(ped, at, look)
    P.use("power3")
    gust = { t = 0, way = look }
    if flight == nil then Aim.face(ped, look, 0.3) end
    Sound.play("velara/gust", at)
end

local function blow(at)
    local way = gust.way
    if flight == nil then way = norm({ way[1], way[2], math.max(-0.1, math.min(0.4, way[3])) }) end
    for _, o in ipairs(Around.cone(at, way, GUST, GUST_WIDE)) do
        local k = 1 - 0.6 * o.far / GUST
        Harm.throw(o, add(add({ 0, 0, 0 }, way, (o.car and 13 or 17) * k), UP, (o.car and 1.5 or 4.5) * k))
        if not o.car then Harm.hurt(o, 0.06) end
    end
    local x = norm(cross(way, UP))
    for _, stage in ipairs({ { "gust_a", 1.1, 0 }, { "gust_b", 2.6, 0.05 }, { "gust_c", 5.0, 0.13 } }) do
        for k = -1, 1 do table.insert(winds, { sort = stage[1], r = stage[2], wait = stage[3], at = at, way = rotate(way, norm(cross(x, way)), -0.62 * k), t = 0 }) end
    end
    local foot = Game.ray(add(add(at, way, 2.5), UP, 0.5), add(add(at, way, 2.5), UP, -3))
    if foot then for k = 1, 3 do dust(add(foot, level(way), 2.2 * (k - 1)), 0.9 + 0.3 * k) end end
    if flight then flight.v = add(flight.v, way, -5) end
    Fx.startle(add(at, way, 5), 15)
end

local function tick_gust(dt, at)
    if gust then
        gust.t = gust.t + dt
        if gust.t >= GUST_AT and not gust.blown then
            gust.blown = true
            blow(at)
        end
        if gust.t >= GUSTS then gust = nil end
    end
    for i = #winds, 1, -1 do
        local w = winds[i]
        w.t = w.t + dt
        local t = w.t - w.wait
        if t > 0.30 then
            Stock.give(w.piece)
            table.remove(winds, i)
        elseif t > 0 then
            w.piece = w.piece or Stock.take(w.sort)
            local x = norm(cross(w.way, UP))
            if w.piece then Stock.put(w.piece, add(w.at, w.way, w.r + 21 * t), x, w.way, cross(x, w.way)) end
        end
    end
end

-- The cloud -------------------------------------------------------------------------------------

local function drop_cloud()
    if cloud == nil then return end
    for _, b in ipairs(cloud.bits) do Stock.give(b.piece) end
    cloud = nil
end

local function begin_cloud(at, look)
    drop_cloud()
    P.use("ultimate")
    -- On the ground it is round her; from the air it falls where she looks.
    local middle = add(at, level(look), 3)
    if flight and flight.over > 3 then middle = Aim.target(at, CLOUD_FAR) or middle end
    local foot = Game.ray(add(middle, UP, 1), add(middle, UP, -30))
    cloud = { at = foot or add(middle, UP, -FEET), from = at, t = 0, bits = {} }
    for k = 1, 22 do
        local piece = Stock.take("dust")
        if piece == nil then break end
        table.insert(cloud.bits, { piece = piece, a = k * 2.4, r = CLOUD * 0.94 * math.sqrt((k - 0.5) / 22), z = 0.5 + 2.6 * ((k * 0.618) % 1), spin = random(-0.5, 0.5), goes = CLOUD_STAYS - random(0, 1.8) })
    end
    Sound.play("velara/dust", at)
    lamp(add(at, UP, 0.5), ROSE, 9, 40, 0.8)
    if not told.cloud then
        told.cloud = true
        Game.log("a cloud of dust, " .. #cloud.bits .. " pieces")
    end
end

local function tick_cloud(dt)
    local c = cloud
    if c == nil then return end
    c.t = c.t + dt
    if c.t > CLOUD_STAYS then return drop_cloud() end
    local k = 1 - (1 - math.min(1, c.t / SPREADS)) ^ 3
    for _, b in ipairs(c.bits) do
        if b.piece and c.t > b.goes then
            Stock.give(b.piece)
            b.piece = nil
        elseif b.piece then
            local a = b.a + 0.16 * c.t * (b.r > 4 and 1 or -1)
            local to = add(c.at, { math.cos(a) * b.r, math.sin(a) * b.r, b.z + 0.25 * math.sin(c.t * 0.9 + b.a) - 0.05 * c.t })
            local x = rotate(rotate({ 1, 0, 0 }, UP, b.a + b.spin * c.t), { 1, 0, 0 }, 0.4 * math.sin(c.t * 0.5 + b.a))
            local z = norm(add(UP, x, -x[3]))
            Stock.put(b.piece, Gait.mix(c.from, to, k), x, cross(z, x), z)
        end
    end
    Fx.light(add(c.at, UP, 2), ROSE, 12, 7 * math.min(1, (CLOUD_STAYS - c.t) / 1.5) * k)
    for _, o in ipairs(Around.near(add(c.at, UP, FEET), CLOUD * k)) do
        if math.abs(o.at[3] - c.at[3]) < 4.5 then Mire.hold(o, "dust", CLOUD_SHARE, RENEW) end
    end
end

-- All together ----------------------------------------------------------------------------------

local function begin(ped, at, keys, look)
    local word = nil
    for _, id in ipairs({ "ultimate", "power3", "power2", "power1" }) do
        local wants = keys.pressed[id] or id == "power1" and keys.held(id)
        if wants and throw == nil and gust == nil then
            local can, why = P.can(id)
            if not can then
                word = keys.pressed[id] and why or word
            elseif id == "ultimate" then
                begin_cloud(at, look)
            elseif id == "power3" then
                begin_gust(ped, at, look)
            elseif id == "power2" then
                word = begin_web(at, look)
            else
                begin_throw(ped, at)
            end
        end
    end
    return word
end

-- Whether something stands beside her where a wing should be, 0 to 1 for each side.
local function room(at, x)
    local out = {}
    for name, side in pairs({ L = -1, R = 1 }) do
        local hit = Game.ray(at, add(at, x, side * SIDE))
        out[name] = hit and 1 - math.max(0, len(sub(hit, at)) - 0.4) / (SIDE - 0.4) or 0
    end
    return out
end

-- How her wings are to lie: for lib/sail.luau.
local function lay_wings(ped, at)
    local v = flight and flight.v or Game.velocity(ped)
    local speed = len(v)
    local m = { spread = 0, trail = math.min(0.80, 0.075 * speed), rate = 0, strong = 0 }
    if flight then
        local f = flight
        m.spread, m.up = 1, 0.10
        if f.way == "dive" then
            m.dive, m.sweep, m.strong = 0.9, 0.42, 0
        elseif f.way == "glide" and f.lift < 2 then
            m.strong, m.rate, m.up = 0.05, 0.7, 0.16
            m.sweep = 0.10 * math.min(1, speed / 25)
        else
            m.strong = f.lift > 1 and 1 or 0.62
            m.rate = f.lift > 1 and 1 / Flight.BEAT or speed > 8 and 1.25 or 1.6
            m.sync = f.beats ~= seen_beats
            seen_beats = f.beats
        end
        m.narrow = room(add(f.at, UP, FEET), { math.cos(f.yaw), math.sin(f.yaw), 0 })
    elseif shown then
        local t = shown.long and shown.t / 2.0 or shown.t / 1.1
        m.spread = t < 0.70 and smooth((t - 0.10) / 0.12) or 1 - smooth((t - 0.70) / 0.2)
        m.up, m.strong, m.rate = 0.42, 0.10, 3
    elseif landed > 0 then
        m.spread, m.up = smooth(landed / LANDS), 0.7
    end
    if gust then
        local t = gust.t
        m.spread = 1
        m.clap = t < GUST_AT and 0 or smooth((t - GUST_AT) / 0.10) * (1 - smooth((t - 0.30) / 0.20))
        m.narrow = nil
    end
    return m
end

-- What her body is told, for lib/poser.luau: how it lies in the air, or nil on the ground; and ways of her arms.
function Wings.posture(look)
    local f = flight
    if f == nil then
        if shown and shown.t < (shown.long and 1.5 or 0.8) then
            return nil, { armL = { { 0.92, 0.10, 0.12 }, { 0.90, 0.20, 0.38 }, { 0.75, 0.15, 0.60 } }, armR = { { 0.92, 0.10, 0.12 }, { 0.90, 0.20, 0.38 }, { 0.75, 0.15, 0.60 } } }
        end
        return nil, nil
    end
    local speed = len(f.v)
    local ahead = facing(f.yaw)
    local way = speed > 1.5 and norm(add(f.v, ahead, 0.5)) or ahead
    local lying = f.way == "fly" and 0.22 + 0.60 * smooth((speed - 1.5) / 11) or speed < 6 and 0.4 or 0.96
    if f.way == "fly" and f.lift > 2 then lying = lying * 0.7 end
    local z = norm(Gait.mix(UP, way, lying))
    local y = add(Gait.mix(ahead, { 0, 0, -1 }, lying), ahead, 0.02)
    y = norm(add(y, z, -dot(y, z)))
    local x = cross(y, z)
    local axis = norm(Gait.mix(ahead, z, 0.5))
    x, y, z = rotate(x, axis, f.bank), rotate(y, axis, f.bank), rotate(z, axis, f.bank)
    local tucked = f.way == "dive" and 1 or 0
    local kick = 0.10 * math.sin(age * 3.3)
    local arm = tucked > 0 and { { 0.30, 0.10, -0.95 }, { 0.12, 0.10, -1 }, { 0.05, 0.10, -1 } } or { { 0.82, 0.40, -0.12 }, { 0.50, 0.62, 0.42 }, { 0.25, 0.35, 0.80 } }
    return {
        at = add(add(f.at, UP, FEET), z, -0.30), x = x, y = y, z = z,
        look = norm(add(Gait.mix(way, look or way, 0.45), z, 0.15)),
        armL = arm, armR = arm,
        legL = { { 0.06, 0.14 + kick, -1 }, { 0.02, -0.22 + kick, -1 }, { 0.0, -0.10, -1 } }, legR = { { 0.06, 0.02 - kick, -1 }, { 0.02, -0.36 - kick, -1 }, { 0.0, -0.10, -1 } },
    }, nil
end

function Wings.moves() return moves end
function Wings.velocity(ped) return flight and flight.v or Game.velocity(ped) end
function Wings.flying() return flight ~= nil end
-- Where her tail points while it throws, and how far it has come round, 0 to 1; nil while it hangs.
function Wings.aims() return throw and throw.to, throw and smooth(throw.t / (THROW * 0.8)) * (1 - smooth((throw.t - 0.24) / (THROWS - 0.24))) end

-- Her wings begin to go down. `strong`: 0 to 1.
function Wings.beats(at, strong)
    if flight == nil or strong < 0.3 then return end
    Sound.play("velara/flap", at, 0.35 + 0.65 * strong)
    if flight.over < 3.5 and puff_in <= 0 then
        puff_in = 0.35
        dust(add(flight.at, UP, -flight.over), 0.8 + 0.5 * strong)
    end
end

-- Where the picture is taken from: further back the faster she flies.
function Wings.camera()
    if flight == nil then return nil end
    local speed = len(flight.v)
    return { far = 6.2 + 0.035 * speed, up = 0.55, wide = math.min(14, 0.32 * speed), at = add(flight.at, UP, FEET) }
end

function Wings.aloft(ped) return flight ~= nil and flight.over > 1.5 or flight == nil and Game.airborne(ped) end

local function tick_lamps(dt)
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, l.colour, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
end

-- Every frame while the player is VELARA. `keys`: lib/keys.luau, or Keys.NONE. `body`: her costume. `tail`: where the end
-- of her tail is. Returns what the player is to be told, or nil.
function Wings.tick(ped, dt, keys, body, tail)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    age = age + dt
    P.tick(dt)
    landed, puff_in = math.max(0, landed - dt), puff_in - dt
    Around.tick(dt, keys.pressed.ultimate or keys.pressed.power1 or keys.held("power1") or keys.pressed.power3 or #balls > 0 or #webs > 0 or cloud ~= nil or gust ~= nil or throw ~= nil)
    Harm.tick(dt)

    local _, look = Aim.look()
    look = look or facing(Game.heading(ped) or 0)
    local word = nil
    if Game.riding(ped) or Game.boarding(ped) or Game.limp(ped) then
        let_go(nil)
        throw, gust, shown = nil, nil, nil
    else
        if flight and len(sub(at, add(flight.at, UP, FEET))) > ELSEWHERE then let_go(nil) end
        if flight == nil and keys.pressed.jump then
            local can, why = P.can("jump")
            if can then take_off(ped, at, TAKES_OFF) P.use("jump") else word = why end
        elseif flight == nil and Game.airborne(ped) and Game.velocity(ped)[3] < FALLS then
            take_off(ped, at, 0) -- nobody with wings falls to their death
        end
        word = begin(ped, at, keys, look) or word
        if flight then fly(ped, dt, keys, look) end
        if flight then at = add(flight.at, UP, FEET) end
    end
    if shown then
        shown.t = shown.t + dt
        if shown.t > (shown.long and 2.0 or 1.1) or flight then shown = nil end
    end
    moves = lay_wings(ped, at)
    tick_throw(dt, at, tail)
    tick_balls(dt)
    tick_gust(dt, at)
    tick_webs(dt)
    tick_cloud(dt)
    tick_silk(dt)
    Mire.tick(dt)
    tick_lamps(dt)
    if flight == nil then
        for _, foot in ipairs(body.steps()) do Sound.play("velara/step", foot, 0.45) end
    end
    return word
end

function Wings.want(at) Stock.want(at) end
function Wings.hud(tint) P.hud(tint) end

function Wings.start()
    P.reset()
    shown = { t = 0, long = false }
end

function Wings.enter(ped, long)
    shown = { t = 0, long = long == true }
    local at = Game.coords(ped)
    if at then lamp(add(at, UP, 0.6), ROSE, 7, 45, 0.9) end
end

-- Everything is as it was, at once; whoever was in the air stands under it.
function Wings.stop(ped)
    if flight then
        local f = flight
        flight = nil
        local foot = Game.ray(add(f.at, UP, FEET), add(f.at, UP, -600))
        local top = Game.water_level(f.at, FEET)
        if top and top < f.at[3] + FEET and top > (foot and foot[3] or -math.huge) then foot = { f.at[1], f.at[2], top - 0.9 } end -- they swim
        Mover.free({ 0, 0, 0 })
        if foot and ped and Game.exists(ped) and not Game.dead(ped) then Game.place(ped, add(foot, UP, FEET + 0.02)) end
    end
    drop_cloud()
    Sound.hush()
    throw, gust, shown, landed, moves = nil, nil, nil, 0, { spread = 0 }
    balls, webs, clots, winds, lamps, silk = {}, {}, {}, {}, {}, {}
    Mire.clear()
    Harm.clear()
    Around.tick(0, false)
    Stock.empty()
    Stock.remove()
    Stock.retry()
end

function Wings.care(dt) Stock.tick(dt) end
function Wings.unload() Stock.unload() end

return Wings
