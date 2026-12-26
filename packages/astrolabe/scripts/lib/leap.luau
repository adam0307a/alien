-- A flight through the air: up in a leap, or down from an edge. The game does not carry a player who is given
-- speed, so whoever flies is moved here; the caller holds the player there (lib/mover.luau).
-- Pure logic: `ray` as in run.luau.

local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm

local Leap = {}

local UP = { 0, 0, 1 }
local GRAVITY = 18 -- metres a second, every second: more than the world's, or a heavy body looks like a balloon
local FASTEST = 45 -- metres a second down
local ROOM = 0.6 -- kept free up to a wall
local LOW, HIGH = 0.5, 1.7 -- metres over the feet: where walls are looked for; the head
local GROUND = 0.4 -- how much of the ground looks up at least: steeper is a wall
local TURNS = 10 -- metres a second he gains in a second where the keys point
local BELOW, BLIND_SECONDS = 300, 0.3 -- metres; nothing found so far below him for so long: the game may have him
local LOST_SECONDS = 20

-- `feet`: where; `velocity`: metres a second. `power`: metres a second along the ground that the keys give at most.
function Leap.new(feet, velocity, power)
    return { at = feet, velocity = velocity, power = power or 0, t = 0, blind = 0 }
end

-- What is left of `v` when something with the normal `n` is in the way.
local function slide(v, n)
    local into = dot(v, n)
    return into < 0 and add(v, n, -into) or v
end

-- One frame. `dir`: where the keys ask to go, level, or nil. Returns "fly", "land" on the ground, or "lost" when
-- there is none.
function Leap.step(l, ray, dir, dt)
    l.t = l.t + dt
    l.blind = ray(add(l.at, UP, 0.6), add(l.at, UP, -BELOW)) and 0 or l.blind + dt
    if l.t > LOST_SECONDS or l.blind > BLIND_SECONDS then return "lost" end
    local v = add(l.velocity, UP, -GRAVITY * dt)
    v[3] = math.max(-FASTEST, v[3])
    if dir then
        local flat = add({ v[1], v[2], 0 }, dir, TURNS * dt)
        local most = math.max(l.power, len({ v[1], v[2], 0 }))
        if len(flat) > most then flat = add({ 0, 0, 0 }, norm(flat), most) end
        v = { flat[1], flat[2], v[3] }
    end
    local flat = { v[1], v[2], 0 }
    for _, h in ipairs({ LOW, HIGH }) do
        local far = len(flat) * dt
        if far > 1e-4 then
            local from = add(l.at, UP, h)
            local p, n = ray(from, add(from, norm(flat), far + ROOM))
            if p and n[3] < GROUND then
                v = slide(v, norm({ n[1], n[2], 1e-6 }))
                flat = { v[1], v[2], 0 }
            end
        end
    end
    local to = add(l.at, v, dt)
    if v[3] > 0 then
        local p = ray(add(l.at, UP, HIGH - 0.4), add(to, UP, HIGH + 0.3))
        if p then
            v[3] = 0
            to = { to[1], to[2], l.at[3] }
        end
    else
        local p, n = ray(add(l.at, UP, 0.6), add(to, UP, -0.02))
        if p and n[3] >= GROUND then
            l.at, l.velocity = p, v
            return "land"
        elseif p then
            v = slide(v, n)
            to = add(l.at, v, dt)
        end
    end
    l.at = to
    l.velocity = v
    return "fly"
end

return Leap
