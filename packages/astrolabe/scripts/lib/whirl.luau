-- A whirlwind: crescents of air that go round an axis, narrow at the ground and wide above. It draws in whoever is
-- near, takes them up and round, and flings them away in the end. It wanders on slowly over the ground.
-- Call from vise.on_tick only. The crescents come from the stock of the alien that makes it (lib/props.luau), out of
-- the groups gust_a, gust_b, gust_c and glow.

local Around = require("@/around")
local Gait = require("@/gait")
local Game = require("@/game")
local Harm = require("@/harm")
local add, sub, len, norm = Gait.add, Gait.sub, Gait.len, Gait.norm

local Whirl = {}

local UP = { 0, 0, 1 }
Whirl.CIRCLE = 3.2 -- metres from the middle to whoever runs round it
local GROWS, STAYS, FADES = 0.8, 5.6, 0.7 -- seconds until it is as high as it gets, until it ends, and until nothing is left
local WANDERS, WANDERS_FROM = 1.7, 2.6 -- metres a second; seconds
local DRAWS, DRAWS_CAR = 8.5, 6.5 -- metres from its middle: how far it reaches
local HIGH, HIGH_CAR = 5.0, 2.4 -- metres it lifts
local ROUND, ROUND_CAR = 9, 7 -- metres a second
local HOLDS = 3.4 -- seconds until somebody has had enough and flies off
local HURTS, HURTS_EVERY = 0.035, 0.5
-- { group, metres from the axis, how many, from and to: metres over the ground, radians a second }
local BANDS = { { "gust_a", 1.0, 7, 0.15, 2.0, 11.5 }, { "gust_b", 1.9, 9, 1.4, 4.0, 8.5 }, { "gust_c", 2.9, 9, 3.3, 6.0, 6.2 }, { "glow", 1.9, 5, 0.9, 4.8, 9.6 } }

-- `at`: on the ground; `way`: where it wanders.
function Whirl.new(stock, at, way)
    local w = { stock = stock, at = at, way = way, t = 0, pieces = {}, caught = {} }
    for _, b in ipairs(BANDS) do
        for i = 1, b[3] do
            local k = (i - 0.5) / b[3]
            table.insert(w.pieces, { group = b[1], r = b[2] * (0.88 + 0.24 * k), high = b[4] + (b[5] - b[4]) * k, spin = b[6] * (0.9 + 0.2 * math.random()), angle = i * 2.4 + math.random() })
        end
    end
    return w
end

-- How far its axis is bent aside at that height.
local function bent(w, high)
    local a = w.t * 1.9 + high * 0.35
    return { math.cos(a) * 0.055 * high, math.sin(a) * 0.055 * high, 0 }
end

local function fling(w, o, c)
    c.gone = true
    local d = sub(o.at, w.at)
    local out = norm({ d[1], d[2], 1e-6 })
    Harm.hurt(o, o.car and 0.30 or 0.35)
    if o.car or Game.limp(o.e) then
        Game.set_velocity(o.e, { out[1] * (o.car and 8 or 12), out[2] * (o.car and 8 or 12), o.car and 3 or 6 })
    end
end

local function catch(w, dt, ends)
    for _, o in ipairs(Around.near(add(w.at, UP, 1.5), DRAWS)) do
        local c = w.caught[o.e]
        if c == nil and not ends and (not o.car or o.far < DRAWS_CAR) then
            c = { t = 0, next = HURTS_EVERY }
            w.caught[o.e] = c
            if not o.car then Game.go_limp(o.e) end
        end
        if c and not c.gone then
            c.t = c.t + dt
            local held = o.car or Game.limp(o.e)
            if ends or c.t > HOLDS then
                fling(w, o, c)
            elseif held then
                local axis = add(w.at, bent(w, o.at[3] - w.at[3]))
                local d = sub(o.at, axis)
                local flat = { d[1], d[2], 0 }
                local far = len(flat)
                local out = norm({ d[1], d[2], 1e-6 })
                local high = (o.car and HIGH_CAR or HIGH) * math.min(1, c.t / 1.6)
                local ring = (o.car and 2.6 or 1.3) + 0.30 * math.max(0, d[3])
                local pull = math.max(-7, math.min(7, (ring - far) * 3))
                local rise = far < ring + 2 and math.max(-3, math.min(5, (high - d[3]) * 2.5)) or 0.8
                local round = (o.car and ROUND_CAR or ROUND) * math.min(1, ring / math.max(ring, far - 1))
                Game.set_velocity(o.e, { out[1] * pull + out[2] * round, out[2] * pull - out[1] * round, rise })
                c.next = c.next - dt
                if c.next <= 0 and not o.car then
                    c.next = HURTS_EVERY
                    Harm.hurt(o, HURTS)
                end
            end
        end
    end
end

-- Every frame. `surface(a, b)`: the ground under a place. False when nothing is left of it.
function Whirl.tick(w, dt, surface)
    w.t = w.t + dt
    if w.t > STAYS + FADES then
        Whirl.clear(w)
        return false
    end
    if w.t > WANDERS_FROM and not w.stays then
        local eye = add(w.at, UP, 1.2)
        local to = add(w.at, w.way, WANDERS * dt)
        local foot = Game.ray(eye, add(eye, w.way, 1.6)) == nil and surface(add(to, UP, 0.8), add(to, UP, -0.8))
        if foot then w.at = foot else w.stays = true end -- a wall or an edge
    end
    local ends = w.t > STAYS
    catch(w, dt, ends)
    local grown = math.min(1, w.t / GROWS)
    local left = math.max(0, (w.t - STAYS) / FADES)
    for _, p in ipairs(w.pieces) do
        p.angle = p.angle - p.spin * dt
        local seen = p.high < 6.2 * grown and p.high > 6.2 * left - 0.2 -- up from the ground, and away from below
        if seen and not p.piece then p.piece = w.stock.take(p.group) end
        if not seen and p.piece then
            w.stock.give(p.piece)
            p.piece = nil
        end
        if p.piece then
            local out = { math.cos(p.angle), math.sin(p.angle), 0 }
            local high = p.high * (0.75 + 0.25 * grown) + 0.12 * math.sin(w.t * 5 + p.angle * 0.5)
            local at = add(add(add(w.at, bent(w, high)), out, p.r), UP, high)
            w.stock.put(p.piece, at, { out[2], -out[1], 0 }, out, UP)
        end
    end
    return true
end

function Whirl.clear(w)
    for _, p in ipairs(w.pieces) do
        if p.piece then w.stock.give(p.piece) end
        p.piece = nil
    end
end

return Whirl
