-- A vehicle that is driven from outside: what the keys make of its speed and of its turning.
-- Pure math. The caller asks the game how fast the vehicle is and tells it what comes out here.

local Remote = {}

Remote.TOP, Remote.TOP_FAST, Remote.BACK = 24, 40, 9 -- metres a second: with the keys, with Shift too, backwards
local PULLS, PULLS_FAST = 8, 13 -- metres a second in a second
local BRAKES, BLOCKS, ROLLS = 17, 26, 2.2 -- the key back; the hand brake; no key at all
local TIGHTEST, GRIP = 5.2, 9.5 -- metres: the narrowest bend; metres a second in a second to the side: more and it slides
local STEERS = 4.5 -- how fast the wheels turn
local STOPPED = 0.35 -- it hit something: it is slower than this share of what it should be

function Remote.new(speed) return { speed = speed or 0, steer = 0, stuck = 0 } end

-- `k`: ahead, right = the keys, -1 to 1; fast, brake = these are held. `real`: metres a second the vehicle goes ahead now,
-- `wheels`: it stands on them. Returns metres a second ahead and radians a second to the left, or nil in the air; `r.hit`
-- is how much speed it has just lost at something, or nil.
function Remote.step(r, k, real, wheels, dt)
    r.steer = r.steer + (k.right - r.steer) * (1 - math.exp(-STEERS * dt))
    r.hit = nil
    if not wheels then
        r.speed = real
        return nil
    end
    -- What the game has made of the last frame counts: a wall stops it, a hill makes it slower.
    if math.abs(r.speed) > 4 and real / r.speed < STOPPED then
        r.hit = math.abs(r.speed - real)
        r.speed = real
    elseif math.abs(real - r.speed) > 0.8 then
        r.speed = r.speed + (real - r.speed) * 0.5
    end
    local v = r.speed
    local top = k.fast and Remote.TOP_FAST or Remote.TOP
    if k.brake then
        v = v > 0 and math.max(0, v - BLOCKS * dt) or math.min(0, v + BLOCKS * dt)
    elseif k.ahead > 0 then
        if v < 0 then v = math.min(0, v + BRAKES * dt) + 1e-6 else v = math.max(math.min(v, v - ROLLS * dt), math.min(top, v + (k.fast and PULLS_FAST or PULLS) * (1.15 - v / top) * dt)) end
    elseif k.ahead < 0 then
        if v > 0.3 then v = math.max(0, v - BRAKES * dt) else v = math.max(-Remote.BACK, v - PULLS * dt) end
    else
        v = v > 0 and math.max(0, v - ROLLS * dt) or math.min(0, v + ROLLS * dt)
    end
    r.speed = v
    local rate = math.min(math.abs(v) / TIGHTEST, GRIP / math.max(1, math.abs(v)))
    return v, -r.steer * rate * (v < 0 and -1 or 1)
end

return Remote
