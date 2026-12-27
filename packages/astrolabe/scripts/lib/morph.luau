-- The transformation as a matter of time: what is to be seen how many seconds after it began.
-- Pure math, no game calls. lib/change.luau does what is said here.
--
-- Places are { right, ahead, up } in metres from the soles of the player.

local Gait = require("@/gait")
local add, sub, dot, len, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Morph = {}

-- Seconds. raise: the astrolabe goes up; lines: light runs down from its stone and round the body;
-- fly: the plates come and close; swap: the one goes, the other is there; burst: the plates fly apart;
-- slow: the world stands almost still; enter: the alien shows itself; film: a camera of its own, and the
-- player stands still.
Morph.PLANS = {
    long = { raise = { 0, 0.45 }, lines = { 0.45, 1.05 }, fly = { 0.45, 1.05 }, swap = 1.12, burst = { 1.20, 1.70 }, slow = { 1.05, 1.35 }, enter = 1.20, done = 2.10, film = true },
    short = { lines = { 0, 0.38 }, fly = { 0, 0.38 }, swap = 0.41, burst = { 0.45, 0.85 }, enter = 0.45, done = 0.90 },
    back = { fly = { 0, 0.32 }, swap = 0.36, burst = { 0.40, 0.76 }, done = 0.80 },
}
local MARKS = { "swap", "burst", "enter", "done" } -- in this order when they fall into one frame

local FLIGHT = 0.55 -- of the time for flying: how long one plate takes; the first ones are the lowest
local FROM, SWIRL, TUMBLE = 4.5, 1.7, 5 -- metres and radians a plate comes from; how far it turns over on the way
local THROWN, DRAG, GRAVITY = 9, 2.6, 9.8
local CLEAR, BEFORE = 1.15, 1.5 -- metres a plate on its way stays off the line of sight, until it is as near to the player as this
local EDGE = 0.22 -- a plate is gone when it shows its edge: cosine between its front and who looks

local function share(t, span)
    if span == nil then return 0 end
    return math.max(0, math.min(1, (t - span[1]) / (span[2] - span[1])))
end

local function smooth(k) return k * k * (3 - 2 * k) end

-- Always the same "random" number from 0 to 1 for plate `i`.
local function chance(i, salt)
    local v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453
    return v - math.floor(v)
end

function Morph.new(kind) return { kind = kind, plan = Morph.PLANS[kind], t = 0, gone = {} } end

-- Goes on by `dt`. Returns which marks were passed: { swap = true, ... }.
function Morph.step(s, dt)
    local before = s.t
    s.t = before + dt
    local passed = {}
    for _, name in ipairs(MARKS) do
        local at = s.plan[name]
        if type(at) == "table" then at = at[1] end
        if at and before < at and s.t >= at then passed[name] = true end
    end
    return passed
end

-- What is to be seen now, everything from 0 to 1.
function Morph.look(s)
    local t, p = s.t, s.plan
    return {
        raise = smooth(share(t, p.raise)),
        lines = share(t, p.lines),
        fade = 1 - share(t, { p.swap - 0.02, p.swap + 0.12 }), -- of the lines and the astrolabe
        glow = share(t, { 0, p.swap }) * (1 - share(t, { p.swap, p.done })), -- the light on everything round about
        flash = t < p.swap and share(t, { p.swap - 0.07, p.swap }) or 1 - share(t, { p.swap, p.swap + 0.20 }),
        slow = p.slow ~= nil and t >= p.slow[1] and t < p.slow[2],
    }
end

-- How far the rings of the astrolabe have turned, radians: faster and faster.
function Morph.spin(t) return 2 * t + 13 * t * t end

-- A point of light line `k` of `n`, `u` from 0 (at the stone) to 1 (over the head). `stone`: where the
-- stone is; `high`: how tall the one inside is.
function Morph.thread(k, n, u, stone, high)
    local phase = k * 2 * math.pi / n
    if u < 0.22 then
        local q = u / 0.22
        local out = 0.62 * math.sin(q * math.pi / 2)
        return { stone[1] * (1 - q) + math.sin(phase) * out, stone[2] * (1 - q) + math.cos(phase) * out, stone[3] * (1 - q * q) + 0.04 * q }
    end
    local q = (u - 0.22) / 0.78
    local a, r = phase + q * 2 * math.pi * 1.35, 0.62 - 0.34 * q * q
    return { math.sin(a) * r, math.cos(a) * r, 0.04 + (high + 0.08) * q }
end

-- Which part of a light line is lit, from and to; nil when none is.
function Morph.lit(progress)
    local head = progress * 1.45
    local from, to = math.max(0, head - 0.55), math.min(1, head)
    if to - from < 0.01 then return nil end
    return from, to
end

-- Plate `i` of `n` in the closed shell: where, and its axes (y looks out, z up). `shell`: { radius, high,
-- rows }. It is narrower at both ends, like an egg.
function Morph.closed(i, n, shell)
    local across = math.ceil(n / shell.rows)
    local row = math.floor((i - 1) / across)
    local a = ((i - 1) % across + (row % 2) / 2) * 2 * math.pi / across
    local h = (row + 0.5) / shell.rows * 2 - 1 -- -1 at the soles, 1 over the head
    local r = shell.radius * (1 - 0.38 * math.abs(h) ^ 3)
    local tilt = 0.75 * h ^ 3
    local out = { math.sin(a) * math.cos(tilt), math.cos(a) * math.cos(tilt), math.sin(tilt) }
    local x = { math.cos(a), -math.sin(a), 0 }
    return { at = { math.sin(a) * r, math.cos(a) * r, (h + 1) / 2 * shell.high }, x = x, y = out, z = cross(x, out) }
end

-- A place of something on its way to `next`, moved aside for whoever looks from `eye` at the player: a plate that flies
-- past there would hide everything. It goes round the line of sight in a bow.
local function aside(at, next, eye)
    local to = sub({ 0, 0, 1 }, eye)
    local way, d = norm(to), sub(at, eye)
    local ahead = dot(d, way)
    local free = CLEAR * math.max(0, math.min(1, len(to) - BEFORE - ahead, ahead + 1))
    local goes = sub(next, at)
    goes = norm(add(goes, way, -dot(goes, way)))
    local across = add(d, way, -ahead)
    local along = dot(across, goes)
    if math.abs(along) >= free then return at end
    local off = add(across, goes, -along)
    local is, has = len(off), free * (1 - (along / free) ^ 2)
    if is >= has then return at end
    return add(at, is > 1e-3 and norm(off) or cross(way, goes), has - is)
end

-- Plate `i` of `n` now, like Morph.closed; nil while it is not to be seen. `eye`: where the picture is
-- taken from.
function Morph.plate(s, i, n, shell, eye)
    local t, p = s.t, s.plan
    if s.gone[i] or t >= p.burst[2] then return nil end
    local q = Morph.closed(i, n, shell)
    local side = { q.at[1], q.at[2], 0 }
    side = norm(side)
    local axis = norm({ chance(i, 1) - 0.5, chance(i, 2) - 0.5, 0.8 * (chance(i, 3) - 0.5) + 0.3 })
    if t < p.burst[1] then
        local whole = p.fly[2] - p.fly[1]
        local begins = p.fly[1] + whole * (1 - FLIGHT) * (i - 1) / math.max(1, n - 1)
        local e = (t - begins) / (whole * FLIGHT)
        if e <= 0 then return nil end
        local k = 1 - math.min(1, e) ^ 2 -- it gets faster and slams shut
        if k > 0 then
            local shut = q.at
            local function place(share) -- of the way it still has to go
                local from = add(shut, side, FROM * share)
                from[3] = from[3] + (0.3 + 1.2 * chance(i, 4)) * share
                return rotate(from, { 0, 0, 1 }, SWIRL * share)
            end
            q.at = aside(place(k), place(k - 0.02), eye)
            local angle = TUMBLE * k * (chance(i, 5) < 0.5 and -1 or 1)
            q.x, q.y = rotate(q.x, axis, angle), rotate(q.y, axis, angle)
            q.z = cross(q.x, q.y)
        end
        return q
    end
    local u = t - p.burst[1]
    local way = add(side, { 0, 0, 1 }, 0.15 + 0.5 * chance(i, 6))
    local far = THROWN * (0.6 + 0.6 * chance(i, 7)) * (1 - math.exp(-DRAG * u)) / DRAG
    q.at = add(q.at, way, far)
    q.at[3] = q.at[3] - GRAVITY * u * u / 2
    local angle = (6 + 8 * chance(i, 8)) * u * (chance(i, 9) < 0.5 and -1 or 1)
    q.x, q.y = rotate(q.x, axis, angle), rotate(q.y, axis, angle)
    q.z = cross(q.x, q.y)
    -- Each one goes in the moment it shows its edge, so nobody sees it go; not all at once.
    if u > (0.15 + 0.55 * chance(i, 10)) * (p.burst[2] - p.burst[1]) and math.abs(dot(q.y, norm(sub(eye, q.at)))) < EDGE then
        s.gone[i] = true
        return nil
    end
    return q
end

-- The camera of the long one. `from`: where the game's own camera is; `tall`: times human size; `close`: for one that is
-- very small, { far, high, look } in metres: it goes there as soon as the plates have flown apart. Returns where it is
-- and what it looks at.
function Morph.film(s, from, tall, close)
    local t = s.t
    local flat = math.max(1.5, math.sqrt(from[1] ^ 2 + from[2] ^ 2))
    local a0 = math.atan2(from[1], from[2]) -- 0: right in front of the player
    -- On the side it came from at first: right behind the player it may change sides from one frame to the next.
    s.side = s.side or (a0 < 0 and -1 or 1)
    if a0 * s.side < -math.pi / 2 then a0 = a0 + 2 * math.pi * s.side end
    local front = 0.38 * s.side
    -- Round to the front, slowly nearer, away from the burst, and back again.
    local there = smooth(share(t, { 0, 0.50 })) * (1 - smooth(share(t, { 1.58, s.plan.done })))
    local far = 3.6 - 0.45 * share(t, { 0.35, 1.12 }) + 1.5 * smooth(share(t, { 1.16, 1.42 }))
    local a = a0 + (front - a0) * there
    local away, high, look = far * tall, 1.25 * tall, 1.22 * tall
    if close then
        local k = smooth(share(t, { 1.26, 1.66 }))
        away, high, look = away + (close.far - away) * k, high + (close.high - high) * k, look + (close.look - look) * k
        flat = math.max(close.far, math.sqrt(from[1] ^ 2 + from[2] ^ 2))
    end
    local d, z = flat + (away - flat) * there, from[3] + (high - from[3]) * there
    local rest = close and t > 1.3 and close.look or 1.55
    return { math.sin(a) * d, math.cos(a) * d, z }, { 0, 0, rest + (look - rest) * there }
end

return Morph
