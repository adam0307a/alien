-- What DERINGA can do: swim faster than any boat and leap out of the water; bite with a jaw that shoots forward and
-- tears doors off vehicles; a jet of water that pushes everything away; a wave that rolls to where she looks; and in the
-- water a whirlpool, on land a burst of water all round her. Too long without water she dries out and gets slow.
-- Call from vise.on_tick or on_unload only.

local Aim = require("@/aim")
local Around = require("@/around")
local Draw = require("@/draw")
local Fx = require("@/fx")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local Mover = require("@/mover")
local Powers = require("@/powers")
local Props = require("@/props")
local Sound = require("@/sound")
local Swim = require("@/swim")
local add, sub, dot, len, norm, cross, mix, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.mix, Gait.rotate

local Tide = {}

local UP = { 0, 0, 1 }
local FEET = 1.0 -- the player's origin above the soles, metres
local SEA, PALE = { 90, 230, 235 }, { 214, 255, 246 }
local ELSEWHERE = 8 -- metres: the game has put the player somewhere else

local WET, DRIES, SLOW = 90, 25, 0.5 -- seconds on land until she begins to dry; until she is dry; what is left of her pace then
local BREATH, HUMAN_BREATH = 1e6, 30.0 -- seconds
local BITES, SNAPS = 0.46, 0.15 -- seconds of a bite; until the jaw shuts
local REACH, WIDE = 2.9, 1.0 -- metres
local JET, JET_OUT, JET_STEP, JET_EVERY = 28, 60, 1.45, 0.12 -- metres; metres a second it shoots out; metres between two pieces; seconds
local WAVE, WAVE_FAST, WAVE_ACROSS, SLICE = 34, 15, 5, 1.62 -- metres it rolls; metres a second; pieces side by side; metres of each
local POOL, POOL_FAR, POOL_STAYS = 17, 30, 9 -- metres round its middle; metres away at most; seconds
local BURST = 10 -- metres

local P = Powers.new({
    { id = "power1", name = "Bite", wait = 0.6, cost = 0.05 },
    { id = "power2", name = "Water jet", wait = 0.3, drain = 0.13, cost = 0.02 },
    { id = "power3", name = "Wave", wait = 4, cost = 0.22 },
    { id = "ultimate", name = "Whirlpool / burst", wait = 14, cost = 0.45 },
    { id = "sprint", name = "Swim fast", wait = 0 },
    { id = "jump", name = "Leap from water", wait = 0 },
})

Sound.takes("deringa", { enter = 2, step = 4, bite = 3, clang = 2, jet = 2, wave = 2, crash = 2, pool = 1, burst = 2, dive = 3, leap = 2, stroke = 3, dry = 2, wet = 2 })

local Stock = Props.new("DERINGA's water", "deringa water, build 1", "deringa", {
    { name = "foam", models = { "dr_foam" }, count = 10 }, { name = "jet", models = { "dr_jet" }, count = 20 },
    { name = "crown", models = { "dr_crown" }, count = 9 }, { name = "wave", models = { "dr_wave_a", "dr_wave_b" }, count = 10 },
    { name = "swirl_a", models = { "dr_swirl_a" }, count = 3 }, { name = "swirl_b", models = { "dr_swirl_b" }, count = 4 }, { name = "swirl_c", models = { "dr_swirl_c" }, count = 6 },
})

-- What runs from her plates while she comes out of the shell; it is there as early as she is.
local Drips = Props.new("DERINGA's drops", "deringa drops, build 1", "deringa", { { name = "drops", models = { "dr_drops" }, count = 8 } })

local age = 0
local swim = nil -- she swims: lib/swim.luau
local dry, slow, breath = 0, false, nil -- seconds without water; whether that slows her; whose breath never ends
local bite = nil -- { t, bitten, way }
local jet = nil -- { t, next, pieces, far, foam }
local waves = {} -- { t, gone, at, way, slices = { { piece, x, z, ends }, ... }, had = { handle -> true } }
local pool, burst = nil, nil -- { at, t, pieces }
local rain, lamps = {}, {} -- drops that fly; lights
local stroke, shown = 0, nil -- how far she is in a stroke of her tail, radians; her jaw opens after the shell: { t, long }
local open = 0 -- how far the jaw is open, 0 to 1
local told = {}

local function random(from, to) return from + (to - from) * math.random() end
local function level(v)
    local d = norm({ v[1], v[2], 1e-6 })
    return { d[1], d[2], 0 }
end
local function lamp(at, colour, range, power, life) table.insert(lamps, { at = at, colour = colour, range = range, power = power, t = 0, life = life }) end
local function splash(at, size) Fx.puff("ped_splash_in_huge", at, size) end
local function facing(yaw) return { -math.sin(yaw), math.cos(yaw), 0 } end
local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local World = { ray = Game.ray_cars, water = Game.water_level }

local function wish(keys, look, deep)
    local right, ahead = keys.way()
    local d = { 0, 0, 0 }
    local side = norm(cross(look, UP))
    d = add(add(d, deep and look or level(look), ahead), side, right)
    if deep and keys.held("dive") then d = add(d, UP, -0.9) end
    if len(d) < 0.1 then return nil end
    return norm(d)
end

-- Drops that fly off and fall.
local function throw_drops(at, v)
    local piece = Drips.take("drops")
    if piece then table.insert(rain, { piece = piece, at = at, v = v, t = 0, spin = random(-3, 3) }) end
end

local function tick_rain(dt)
    for i = #rain, 1, -1 do
        local r = rain[i]
        r.t = r.t + dt
        r.v = add(r.v, UP, -11 * dt)
        r.at = add(r.at, r.v, dt)
        if r.t > 0.8 then
            Drips.give(r.piece)
            table.remove(rain, i)
        else
            Drips.put(r.piece, r.at, rotate({ 1, 0, 0 }, UP, r.spin * r.t), rotate({ 0, 1, 0 }, UP, r.spin * r.t), UP)
        end
    end
end

-- Swimming --------------------------------------------------------------------------------------

local function wet_again(at)
    if dry > WET then
        Sound.play("deringa/wet", at)
        told.dry = nil
    end
    dry = 0
end

-- Whether the water round her is deep enough to begin to swim. The game makes people swim in less of it than she needs:
-- then it is enough that she does not have to stop again at once.
local function deep_enough(ped, at)
    local top = Game.water_level(at, 6)
    if top and top > at[3] - FEET + Swim.DEEP and top < at[3] + 6 then return true end
    if not Game.swimming(ped) then return false end
    local ground = World.ray(add(at, UP, 0.5), add(at, UP, -4))
    return top == nil or ground == nil or top - ground[3] > Swim.STAYS + 0.2
end

local function begin_swim(ped, at)
    swim = Swim.new(add(at, UP, -0.25), Game.velocity(ped), Game.heading(ped) or 0)
    Sound.play("deringa/dive", at, 0.6)
    wet_again(at)
    if not told.swim then
        told.swim = true
        Game.log("she swims")
    end
end

local function let_go(v)
    if swim == nil then return end
    swim = nil
    Mover.free(v or { 0, 0, 0 })
end

local function tick_swim(ped, dt, keys, look)
    local s = swim
    local w = { dir = wish(keys, look, true), fast = keys.held("sprint"), leap = keys.pressed.jump, face = (jet or bite) and look or nil }
    local state = Swim.step(s, World, w, dt)
    if s.splash then
        local at = { s.at[1], s.at[2], s.at[3] + s.under }
        Sound.play(s.left and "deringa/leap" or "deringa/dive", at, math.min(1, 0.3 + s.splash / 14))
        splash(at, math.min(2.2, 0.5 + s.splash / 9))
        if s.splash > 5 then for k = 1, 3 do throw_drops(at, { random(-3, 3), random(-3, 3), random(4, 7) }) end end
    end
    if s.bumped then
        Sound.play("deringa/clang", s.bumped.at, 0.5)
        s.bumped = nil
    end
    if state == "swim" then
        Mover.hold(ped, add(s.at, UP, -FEET), nil, dt)
        Game.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, s.yaw)
        local before = stroke
        stroke = stroke + (2.2 + 0.36 * len(s.v)) * dt
        if not s.air and len(s.v) > 3 and math.floor(stroke / (2 * math.pi)) ~= math.floor(before / (2 * math.pi)) then Sound.play("deringa/stroke", s.at, 0.3 + 0.5 * len(s.v) / Swim.FAST) end
    else
        local feet = add(s.at, UP, -0.6)
        if state == "land" then
            Game.place(ped, add(feet, UP, FEET + 0.02))
            Sound.play("deringa/step", feet)
            if s.fell > 6 then splash(feet, 1) end
        else
            Game.log("nothing under her, the game has her back")
        end
        local v = add({ 0, 0, 0 }, level(s.v), math.min(5, len({ s.v[1], s.v[2], 0 })))
        let_go(state == "land" and v or s.v)
    end
end

-- Drying ----------------------------------------------------------------------------------------

function Tide.dryness() return math.max(0, math.min(1, (dry - WET) / DRIES)) end

local function tick_dry(ped, at, dt)
    local before = dry
    if swim == nil then dry = dry + dt end
    if swim == nil and Game.water(add(at, UP, -FEET + 0.15), 1) then wet_again(at) end -- it is enough to stand in it
    local k = Tide.dryness()
    if before <= WET and dry > WET then
        Sound.play("deringa/dry", at)
        return "You are drying out: find water"
    end
    if k > 0 then
        slow = true
        Game.pace(ped, 1 - (1 - SLOW) * k)
    elseif slow then
        slow = false
        Game.pace(ped, 1)
    end
    return nil
end

-- The bite --------------------------------------------------------------------------------------

local function begin_bite(ped, at, look)
    P.use("power1")
    bite = { t = 0, way = look }
    if swim == nil then Aim.face(ped, look, 0.4) end
end

-- The door of a vehicle that is nearest to where she bites: 0 and 1 are in front, left and right, 2 and 3 behind. One
-- without doors behind loses that in front.
local function door(o, p)
    local yaw = Game.heading(o.e) or 0
    local ahead = facing(yaw)
    local d = sub(p, o.at)
    local right, rear = dot(d, { ahead[2], -ahead[1], 0 }) > 0, dot(d, ahead) < -0.35
    if rear then
        local index = Game.call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", o.e, Game.signed(right and "door_pside_r" or "door_dside_r"))
        rear = index ~= nil and index >= 0
    end
    return (right and 1 or 0) + (rear and 2 or 0)
end

local function snap(at)
    local way = bite.way
    if swim == nil then way = norm({ way[1], way[2], math.max(-0.35, math.min(0.35, way[3])) }) end
    local from = add(at, UP, 0.35)
    local best, far = nil, math.huge
    for _, o in ipairs(Around.cone(from, way, REACH + (swim and 1.2 or 0), WIDE)) do
        if o.far < far then best, far = o, o.far end
    end
    if best == nil then return Sound.play("deringa/bite", from, 0.7) end
    local hit = add(from, way, math.min(far, 1.9))
    lamp(hit, PALE, 3, 18, 0.15)
    if best.car then
        Sound.play("deringa/clang", hit)
        Harm.throw(best, add(add({ 0, 0, 0 }, way, 3), UP, 0.6))
        local which = door(best, from)
        Game.call("VEHICLE::SET_VEHICLE_DOOR_BROKEN", "h,i32,b->", best.e, which, false)
        Fx.puff("col_bang_metal", hit, 1.2)
        Fx.shake(0.3)
        if not told.door then
            told.door = true
            Game.log("bites door " .. which .. " off a vehicle")
        end
    else
        Sound.play("deringa/bite", hit)
        Harm.hurt(best, 0.5)
        Harm.throw(best, add(add({ 0, 0, 0 }, way, 6), UP, 2.5))
    end
end

local function tick_bite(dt, at)
    if bite == nil then return end
    bite.t = bite.t + dt
    if bite.t >= SNAPS and not bite.bitten then
        bite.bitten = true
        snap(at)
    end
    if bite.t >= BITES then bite = nil end
end

-- The jet ---------------------------------------------------------------------------------------

local function end_jet()
    if jet == nil then return end
    for _, piece in ipairs(jet.pieces) do Stock.give(piece) end
    Stock.give(jet.foam)
    jet = nil
    P.use("power2")
    if pool == nil then Sound.hush() end
end

-- `mouth`: where it comes out.
local function tick_jet(ped, at, dt, keys, look, mouth)
    local wants = keys.held("power2") and bite == nil and burst == nil
    if jet == nil then
        if not wants or not keys.pressed.power2 then return nil end
        local can, why = P.can("power2")
        if not can then return why end
        jet = { t = 0, next = 0, pieces = {}, far = 0 }
        for k = 1, math.floor(JET / JET_STEP) do jet.pieces[k] = Stock.take("jet") end
        jet.foam = Stock.take("foam")
        Sound.speak("deringa/jet", mouth)
        if swim == nil then Aim.face(ped, look, 0.3) end
    elseif not wants or not P.hold("power2", dt) then
        end_jet()
        return nil
    end
    local j = jet
    j.t = j.t + dt
    Sound.follow(mouth)
    if swim == nil then Aim.face(ped, look, 0.9) end
    local to = Aim.target(at, JET + 4) or add(mouth, look, JET)
    local way = norm(sub(to, mouth))
    local far = math.min(JET, j.far + JET_OUT * dt)
    local wall, n = Game.ray_cars(mouth, add(mouth, way, far))
    j.far = wall and len(sub(wall, mouth)) or far
    local x = norm(cross(way, UP))
    local moved = (j.t * JET_OUT) % JET_STEP
    for k, piece in pairs(j.pieces) do
        local along = math.max(0.52, (k - 2) * JET_STEP + moved) -- the first one stays at her mouth
        if along + 0.5 < j.far or k == 1 then
            local a = age * 13 + k * 1.3
            local px = rotate(x, way, a)
            Stock.put(piece, add(add(mouth, way, along + 0.2), UP, 0.05 * math.sin(k * 1.7 + age * 9) * along / JET), px, way, cross(px, way))
        else
            Stock.show_piece(piece, false)
        end
    end
    if wall then
        local side = math.abs(n[3]) < 0.9 and norm(cross(n, UP)) or { 1, 0, 0 }
        side = rotate(side, n, age * 11)
        Stock.put(j.foam, add(wall, n, 0.12), side, cross(n, side), n)
    elseif j.foam then
        Stock.show_piece(j.foam, false)
    end
    j.next = j.next - dt
    if j.next <= 0 then
        j.next = JET_EVERY
        if wall then
            Fx.puff("ped_splash_in_huge", wall, 0.7)
            throw_drops(wall, add(add({ random(-2, 2), random(-2, 2), 2 }, n, 3), way, -2))
        end
        local all = Around.passed(mouth, add(mouth, way, j.far + 0.6), 0.75)
        for _, o in ipairs(all) do
            if o.car then
                Harm.throw(o, add({ 0, 0, 0 }, level(way), 2.4))
            else
                Harm.hurt(o, 0.035)
                if Game.limp(o.e) then
                    local v = Game.velocity(o.e)
                    if dot(v, way) < 11 then Game.set_velocity(o.e, add(add(v, way, 4), UP, 0.6)) end
                else
                    Harm.throw(o, add(add({ 0, 0, 0 }, way, 10), UP, 2.5))
                end
            end
        end
    end
    if swim then swim.v = add(swim.v, way, -4 * dt) end -- it pushes her back
    return nil
end

-- The wave --------------------------------------------------------------------------------------

local function begin_wave(at, look)
    P.use("power3")
    local to = Aim.target(at, WAVE)
    local way = level(to and sub(to, at) or look)
    local w = { t = 0, gone = 0, at = add(at, way, 1.4), way = way, slices = {}, had = {} }
    local x = { way[2], -way[1], 0 }
    for k = 1, WAVE_ACROSS do
        local side = (k - (WAVE_ACROSS + 1) / 2) * SLICE
        table.insert(w.slices, { piece = Stock.take("wave"), side = side, z = at[3] - FEET, look = 0.03 * k })
    end
    w.x = x
    table.insert(waves, w)
    Sound.play("deringa/wave", add(at, way, 4))
    Fx.shake(0.3)
    lamp(add(at, way, 3), SEA, 10, 40, 0.6)
end

-- How high the ground or the water is under `p`; nil when it goes far down or up there.
local function floor_at(p, z)
    local g = Game.ray(add({ p[1], p[2], z }, UP, 1.6), add({ p[1], p[2], z }, UP, -6))
    local w = Game.water_level({ p[1], p[2], z }, 2)
    if w and w < z + 2 and w > (g and g[3] or z - 6) then return w end
    return g and g[3]
end

local function tick_waves(dt)
    for i = #waves, 1, -1 do
        local w = waves[i]
        w.t = w.t + dt
        local step = WAVE_FAST * math.min(1, w.t / 0.35) * dt
        w.gone, w.at = w.gone + step, add(w.at, w.way, step)
        local size = smooth(w.t / 0.32) * (1 - smooth((w.gone - WAVE + 7) / 7))
        local alive = false
        for _, s in ipairs(w.slices) do
            if not s.ends then
                local p = add(w.at, w.x, s.side)
                s.look = s.look - dt
                if s.look <= 0 then
                    s.look = 0.1
                    local head = { p[1], p[2], s.z + 1.0 }
                    local wall = Game.ray(add(head, w.way, -step - 1.4), add(head, w.way, 1.2))
                    local z = floor_at(p, s.z)
                    if wall or z == nil then
                        s.ends = true
                        splash(wall or head, 1.6)
                        if wall then throw_drops(wall, { random(-2, 2) - 3 * w.way[1], random(-2, 2) - 3 * w.way[2], random(4, 7) }) end
                    else
                        s.to = z
                    end
                end
                s.z = s.z + ((s.to or s.z) - s.z) * (1 - math.exp(-12 * dt))
                if s.ends or w.gone >= WAVE then
                    s.ends = true
                    Stock.give(s.piece)
                    s.piece = nil
                else
                    alive = true
                    local sway = 0.05 * math.sin(w.t * 5 + 0.2 * s.side)
                    Stock.put(s.piece, { p[1] + w.way[1] * sway, p[2] + w.way[2] * sway, s.z - 1.95 * (1 - size) - 0.03 }, w.x, w.way, UP)
                    -- Whoever is in it goes with it.
                    for _, o in ipairs(Around.near({ p[1], p[2], s.z + 1 }, 1.7)) do
                        if size > 0.4 then
                            if not w.had[o.e] then
                                w.had[o.e] = true
                                Harm.hurt(o, o.car and 0 or 0.18)
                                Harm.throw(o, add(add({ 0, 0, 0 }, w.way, o.car and 9 or WAVE_FAST - 1), UP, o.car and 1.5 or 4))
                                Sound.play("deringa/crash", o.at)
                                splash(o.at, 1.4)
                            elseif o.car or Game.limp(o.e) then
                                local v = Game.velocity(o.e)
                                local less = WAVE_FAST * (o.car and 0.75 or 0.95) - dot(v, w.way)
                                if less > 0 then Game.set_velocity(o.e, add(v, w.way, math.min(less, 30 * dt))) end
                            end
                        end
                    end
                end
            end
        end
        if not alive then table.remove(waves, i) end
    end
end

-- The whirlpool ---------------------------------------------------------------------------------

local RINGS = { { "swirl_a", 3, 1.2, 4.2, -1.9 }, { "swirl_b", 4, 2.6, 2.6, -0.95 }, { "swirl_c", 6, 4.6, 1.5, -0.15 } } -- what, how many, metres from the middle, radians a second, metres deep

local function begin_pool(at, look)
    local to = Aim.target(at, POOL_FAR) or add(at, look, 14)
    local far = math.max(9, math.min(POOL_FAR, len(sub(to, at))))
    local middle = add(at, level(look), far)
    local top = Game.water_level(middle, 40)
    local ground = Game.ray(add(middle, UP, 40), add(middle, UP, -60))
    if top == nil or ground and ground[3] > top - 0.8 then return "Not deep enough there" end
    P.use("ultimate")
    pool = { at = { middle[1], middle[2], top }, t = 0, pieces = {}, had = {} }
    for _, r in ipairs(RINGS) do for k = 1, r[2] do table.insert(pool.pieces, { piece = Stock.take(r[1]), r = r[3], a = k * 2 * math.pi / r[2], w = r[4], z = r[5] }) end end
    Sound.speak("deringa/pool", pool.at)
    if not told.pool then
        told.pool = true
        Game.log(string.format("a whirlpool %.0f m away", far))
    end
    return nil
end

local function drop_pool()
    if pool == nil then return end
    for _, p in ipairs(pool.pieces) do Stock.give(p.piece) end
    pool = nil
end

local function tick_pool(dt)
    local w = pool
    if w == nil then return end
    w.t = w.t + dt
    Sound.follow(w.at)
    local size = smooth(w.t / 1.2) * (1 - smooth((w.t - POOL_STAYS + 1) / 1))
    if w.t > POOL_STAYS then
        -- It spits out what it has caught.
        for e, o in pairs(w.had) do
            local at = Game.exists(e) and Game.coords(e)
            if at then
                local out = level(sub(at, w.at))
                if not o.car then Game.go_limp(e) end
                Game.set_velocity(e, add(add({ 0, 0, 0 }, out, o.car and 7 or 9), UP, o.car and 5 or 8))
            end
        end
        splash(w.at, 2.2)
        return drop_pool()
    end
    for _, p in ipairs(w.pieces) do
        local a = p.a + p.w * w.t
        local out = { math.cos(a), math.sin(a), 0 }
        local x = { out[2], -out[1], 0 }
        Stock.put(p.piece, add(add(w.at, out, p.r), UP, p.z * size - 1.2 * (1 - size) + 0.05 * math.sin(3 * w.t + p.a)), x, out, UP)
    end
    for _, o in ipairs(Around.near(w.at, POOL)) do
        if o.at[3] < w.at[3] + 2.5 then
            local off = sub(w.at, o.at)
            local flat = { off[1], off[2], 0 }
            local r = math.max(0.5, len(flat))
            local into = norm(flat)
            local round = { into[2], -into[1], 0 }
            local pull = (o.car and 0.7 or 1) * size
            local deep = math.max(-2.2, -2.6 * math.max(0, 1 - r / 7)) + w.at[3] - 0.5 - o.at[3]
            local want = add(add(add({ 0, 0, 0 }, round, (3 + 26 / (r + 2)) * pull), into, (r > 2.2 and 2.5 + 14 / r or 0) * pull), UP, deep * 2 * pull)
            local v = Game.velocity(o.e)
            if not o.car and not Game.limp(o.e) then Game.go_limp(o.e) end
            Game.set_velocity(o.e, add(v, sub(want, v), 1 - math.exp(-3 * dt)))
            w.had[o.e] = o
        end
    end
    if swim and w.t * 5 % 1 < dt * 5 then throw_drops(add(w.at, { random(-3, 3), random(-3, 3), 0.3 }), { random(-2, 2), random(-2, 2), random(3, 6) }) end
    Fx.light(add(w.at, UP, 1), SEA, 14, 16 * size)
end

-- The burst of water on land --------------------------------------------------------------------

local function begin_burst(at)
    P.use("ultimate")
    local foot = add(at, UP, -FEET)
    burst = { at = foot, t = 0, pieces = {} }
    for k = 1, 9 do burst.pieces[k] = Stock.take("crown") end
    Sound.play("deringa/burst", at)
    Fx.shake(0.8)
    Fx.puff("exp_water", foot, 1.6, "exp_core")
    splash(foot, 2.4)
    Fx.startle(foot, 30)
    lamp(add(foot, UP, 1), SEA, 14, 70, 0.8)
    for k = 1, 5 do throw_drops(add(foot, UP, 0.6), { 6 * math.cos(k * 1.3), 6 * math.sin(k * 1.3), random(5, 9) }) end
    for _, o in ipairs(Around.near(at, BURST)) do
        local out = level(sub(o.at, at))
        local k = 1 - 0.55 * o.far / BURST
        Harm.throw(o, add(add({ 0, 0, 0 }, out, (o.car and 11 or 15) * k), UP, (o.car and 3 or 7) * k))
        if not o.car then Harm.hurt(o, 0.35 * k) end
    end
    wet_again(at) -- it is water as well
end

local function drop_burst()
    if burst == nil then return end
    for _, piece in pairs(burst.pieces) do Stock.give(piece) end
    burst = nil
end

local function tick_burst(dt)
    local b = burst
    if b == nil then return end
    b.t = b.t + dt
    if b.t > 0.75 then return drop_burst() end
    local k = b.t / 0.75
    local r = 0.8 + 3.0 * (1 - (1 - k) ^ 2)
    for i, piece in pairs(b.pieces) do
        local a = i * math.pi / 4.5 + 0.3
        local out = { -math.sin(a), math.cos(a), 0 }
        Stock.put(piece, add(add(b.at, out, r + 0.25 * (i % 2)), UP, 0.9 * math.sin(math.pi * k) - 1.3 * k * k), { out[2], -out[1], 0 }, out, UP)
    end
end

-- All together ----------------------------------------------------------------------------------

local function begin(ped, at, keys, look)
    local word = nil
    for _, id in ipairs({ "ultimate", "power3", "power1" }) do
        local wants = keys.pressed[id] or id == "power1" and keys.held(id)
        if wants and bite == nil and burst == nil and (jet == nil or id ~= "power1") then
            local can, why = P.can(id)
            if not can then
                word = keys.pressed[id] and why or word
            elseif id == "ultimate" then
                if swim == nil then begin_burst(at) elseif pool == nil then
                    if jet then end_jet() end
                    word = begin_pool(swim.at, look)
                end
            elseif id == "power3" then
                begin_wave(at, look)
            else
                begin_bite(ped, at, look)
            end
        end
    end
    return word
end

-- How she lies in the water, for lib/poser.luau; nil on land. And ways of her arms while she does something.
function Tide.posture(look)
    local s = swim
    if s == nil then
        if jet or shown and shown.t < (shown.long and 1.4 or 0.6) then
            local brace = { { 0.62, -0.10, -0.72 }, { 0.72, 0.52, -0.30 }, { 0.55, 0.75, -0.10 } }
            return nil, { armL = brace, armR = brace }
        end
        return nil, nil
    end
    local speed = len(s.v)
    local fast = smooth((speed - 1) / 8)
    local z = norm(mix(norm(add(UP, facing(s.yaw), 0.35)), s.way, 0.25 + 0.75 * fast))
    if s.way[3] > 0.92 or s.way[3] < -0.92 then z = s.way end
    local ahead = facing(s.yaw)
    local y = add(add(ahead, UP, -1.2 * fast), z, -dot(add(ahead, UP, -1.2 * fast), z))
    y = len(y) > 0.1 and norm(y) or norm(cross(z, { math.cos(s.yaw), math.sin(s.yaw), 0 }))
    local roll = math.max(-0.7, math.min(0.7, -(s.turn or 0) * 0.16 * fast))
    y = rotate(y, z, roll)
    local x = cross(y, z)
    local sway = 0.12 * math.sin(stroke)
    x, y = rotate(x, z, sway), rotate(y, z, sway)
    local scull = 0.30 * math.sin(age * 2.2) * (1 - fast)
    local out, back = 0.85 - 0.45 * fast, -0.35 - 0.60 * fast
    local arm = { { out, 0.10 + scull, back }, { out * 0.75, 0.28 + scull, back }, { 0.35, 0.10, -0.9 } }
    if jet or bite then arm = { { 0.7, 0.1, -0.7 }, { 0.6, 0.5, -0.5 }, { 0.4, 0.4, -0.7 } } end
    local leg = { { 0.02, 0, -1 }, { -0.03, 0, -1 }, { 0, 0, -1 } }
    return { at = add(s.at, z, -0.42), x = x, y = y, z = z, look = norm(add(mix(s.way, look or s.way, 0.45), z, 0.10)), armL = arm, armR = arm, legL = leg, legR = leg }, nil
end

-- How the jaw stands: how far open, 0 to 1, and how far it and the skull have shot forward, metres.
function Tide.jaw()
    if bite then
        local t = bite.t
        local out = smooth(t / SNAPS) * (1 - smooth((t - SNAPS - 0.06) / (BITES - SNAPS - 0.06)))
        return t < SNAPS and smooth(t / (SNAPS * 0.7)) or 1 - smooth((t - SNAPS) / 0.05), 0.20 * out
    end
    return open, 0
end
function Tide.swims() return swim ~= nil end
function Tide.stroke() return stroke end
-- How high the ground is under her when she swims.
function Tide.bed() return swim and swim.bed end
function Tide.velocity(ped) return swim and swim.v or Game.velocity(ped) end
function Tide.middle(at) return swim and swim.at or at end

-- Where the picture is taken from while she swims.
function Tide.camera()
    if swim == nil then return nil end
    local speed = len(swim.v)
    return { far = 5.4 + 0.05 * speed, up = 0.6, wide = math.min(12, 0.45 * speed), at = swim.at }
end

function Tide.aloft(ped) return swim ~= nil and swim.air or swim == nil and Game.airborne(ped) end

-- Every frame while the player is DERINGA. `keys`: lib/keys.luau, or Keys.NONE. `body`: her costume. `mouth`: where her
-- mouth is. Returns what the player is to be told, or nil.
function Tide.tick(ped, dt, keys, body, mouth)
    local at = Game.coords(ped)
    if at == nil then return nil end
    Stock.ready(dt)
    Drips.ready(dt)
    age = age + dt
    P.tick(dt)
    if breath ~= ped then
        breath = ped
        Game.call("PED::SET_PED_MAX_TIME_UNDERWATER", "h,f32->", ped, BREATH)
    end
    Around.tick(dt, keys.pressed.ultimate or keys.pressed.power1 or keys.pressed.power3 or keys.held("power1") or keys.held("power2") or bite ~= nil or jet ~= nil or #waves > 0 or pool ~= nil)
    Harm.tick(dt)

    local _, look = Aim.look()
    look = look or facing(Game.heading(ped) or 0)
    local word = nil
    if Game.riding(ped) or Game.boarding(ped) or Game.limp(ped) and swim == nil then
        let_go(nil)
        end_jet()
        bite, shown = nil, nil
    else
        if swim and len(sub(at, swim.at)) > ELSEWHERE then let_go(nil) end
        if swim == nil and deep_enough(ped, at) then begin_swim(ped, at) end
        if swim then tick_swim(ped, dt, keys, look) end
        if swim then at = swim.at end
        mouth = mouth or add(add(at, UP, 0.75), look, 0.5)
        word = begin(ped, at, keys, look)
        word = tick_jet(ped, at, dt, keys, look, mouth) or word
    end
    if shown then
        shown.t = shown.t + dt
        if shown.t > (shown.long and 1.8 or 0.9) then shown = nil end
    end
    local wide = jet and 0.55 or 0.06 + 0.05 * math.sin(age * 1.7) + 0.08 * Tide.dryness() * (1 + math.sin(age * 5))
    if shown then
        -- It opens and shuts, twice after the long change.
        local function opens(from, to) return math.max(0, math.sin(math.pi * math.max(0, math.min(1, (shown.t - from) / (to - from))))) ^ 0.7 end
        wide = shown.long and math.max(opens(0.05, 0.80), opens(0.95, 1.65)) or opens(0, 0.75)
        shown.next = (shown.next or 0) - dt
        if shown.next <= 0 then -- water runs from her plates
            shown.next = 0.16
            throw_drops(add(at, { random(-0.4, 0.4), random(-0.4, 0.4), random(-0.2, 0.6) }), { random(-1, 1), random(-1, 1), random(-1, 1) })
        end
    end
    open = open + (wide - open) * (1 - math.exp(-18 * dt))
    tick_bite(dt, at)
    tick_waves(dt)
    tick_pool(dt)
    tick_burst(dt)
    tick_rain(dt)
    word = tick_dry(ped, at, dt) or word
    for i = #lamps, 1, -1 do
        local l = lamps[i]
        l.t = l.t + dt
        if l.t >= l.life then table.remove(lamps, i) else Fx.light(l.at, l.colour, l.range, l.power * (1 - l.t / l.life) ^ 2) end
    end
    if swim == nil then
        for _, foot in ipairs(body.steps()) do Sound.play("deringa/step", foot, 0.6) end
    end
    return word
end

function Tide.want(at) Stock.want(at) end
function Tide.want_drops(at) Drips.want(at) end

-- The keys and the energy; on land, from a minute on, how much water is left in her.
function Tide.hud(tint)
    P.hud(tint)
    if dry < WET * 0.6 then return end
    local w, h = vise.ui.viewport_size()
    local s = h / 1080
    local left = 1 - math.min(1, dry / (WET + DRIES))
    vise.ui.draw_rect(w / 2 - 130 * s, h * 0.90, 260 * s, 12 * s, 0.03, 0.03, 0.05, 0.6, 6 * s)
    vise.ui.draw_rect(w / 2 - 128 * s, h * 0.90 + 2 * s, 256 * s * left, 8 * s, tint[1], tint[2], tint[3], 0.95, 4 * s)
    Draw.text(w / 2, h * 0.90 - 24 * s, dry > WET and "Drying out" or "Water", 18 * s, { 0.94, 0.92, 0.88 }, 1, "center", true)
end

function Tide.start()
    P.reset()
    dry, stroke, open = 0, 0, 0
    shown = { t = 0, long = false }
end

function Tide.enter(ped, long)
    shown = { t = 0, long = long == true }
    local at = Game.coords(ped)
    if at then
        lamp(add(at, UP, 0.4), SEA, 7, 45, 0.9)
        splash(add(at, UP, -FEET), 1.2)
    end
end

-- Everything is as it was, at once. The human swims on where she was.
function Tide.stop(ped)
    if swim then
        swim = nil
        Mover.free({ 0, 0, 0 })
    end
    if breath then Game.call("PED::SET_PED_MAX_TIME_UNDERWATER", "h,f32->", breath, HUMAN_BREATH) end
    Sound.hush()
    bite, jet, pool, burst, shown, breath, dry, slow, open = nil, nil, nil, nil, nil, nil, 0, false, 0
    waves, rain, lamps = {}, {}, {}
    told.dry = nil
    Harm.clear()
    Around.tick(0, false)
    for _, set in ipairs({ Stock, Drips }) do
        set.empty()
        set.remove()
        set.retry()
    end
end

function Tide.care(dt)
    Stock.tick(dt)
    Drips.tick(dt)
end
function Tide.unload()
    Stock.unload()
    Drips.unload()
end

return Tide
