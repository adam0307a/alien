-- Where people have walked: a trail for everybody who was near, and the lines on the screen that show it to somebody who
-- can smell it, through walls too.
-- Pure logic; Scent.lines is for vise.ui.on_hud, the rest for vise.on_tick.

local Gait = require("@/gait")
local add, sub, dot, len, norm = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm

local Scent = {}

Scent.REACH = 80 -- metres
local KEPT = 40 -- seconds until a trail is gone
local APART = 1.6 -- metres from one mark to the next
local MARKS = 28 -- of one person
local BROKEN = 12 -- metres: nobody walks so far between two looks, so a new trail begins
local LINES = 420 -- drawn at most
local NEAR = 0.6 -- metres ahead of the camera: nothing nearer is drawn
local FRESH, OLD, FOE = { 1.00, 0.74, 0.24 }, { 0.42, 0.90, 0.50 }, { 1.00, 0.22, 0.14 } -- somebody has just been here; long ago; they are after him
local HIGH = 0.12 -- metres a mark is over the ground

function Scent.new() return { trails = {}, t = 0 } end

-- Somebody is at `p`, on the ground. `foe`: they are after him.
function Scent.note(s, who, p, foe)
    local trail = s.trails[who]
    if trail == nil or len(sub(p, trail.at)) > BROKEN then
        trail = { marks = { { p[1], p[2], p[3], t = s.t } } }
        s.trails[who] = trail
    end
    trail.at, trail.foe, trail.seen = p, foe, s.t
    local last = trail.marks[#trail.marks]
    if len(sub(p, last)) < APART then return end
    table.insert(trail.marks, { p[1], p[2], p[3], t = s.t })
    if #trail.marks > MARKS then table.remove(trail.marks, 1) end
end

-- They came from there: marks that are older than the first one, for somebody who is seen for the first time while they
-- walk with `velocity`. `far`: metres that are free behind them.
function Scent.before(s, who, velocity, far)
    local trail, pace = s.trails[who], len(velocity)
    if trail == nil or #trail.marks > 1 or pace < 0.4 then return end
    local first, way = trail.marks[1], norm(velocity)
    for k = 1, math.floor(far / APART) do
        local p = add(first, way, -APART * k)
        table.insert(trail.marks, 1, { p[1], p[2], p[3], t = first.t - APART * k / pace })
    end
end

function Scent.tick(s, dt)
    s.t = s.t + dt
    for who, trail in pairs(s.trails) do
        while trail.marks[1] and s.t - trail.marks[1].t > KEPT do table.remove(trail.marks, 1) end
        if #trail.marks == 0 then s.trails[who] = nil end
    end
end

-- The trails as lines on a screen `w` by `h` pixels: { x1, y1, x2, y2, colour, alpha, thick }, and as dots where
-- somebody is: { x, y, r, colour, alpha }. `view`: at = where the camera is, dir = the way it looks, fov = degrees from
-- the top to the bottom. `at`: where he is who smells it.
function Scent.lines(s, view, at, w, h)
    local f = norm(view.dir)
    local right = norm({ f[2], -f[1], 0 })
    local up = Gait.cross(right, f)
    local scale = h / 2 / math.tan(math.rad(view.fov) / 2)
    local function seen(p) -- right, up and ahead of the camera
        local d = sub(p, view.at)
        return { dot(d, right), dot(d, up), dot(d, f) }
    end
    local function pixel(q) return w / 2 + q[1] / q[3] * scale, h / 2 - q[2] / q[3] * scale end

    local near = {}
    for _, trail in pairs(s.trails) do
        local far = len(sub(trail.at, at))
        if far < Scent.REACH then table.insert(near, { trail = trail, far = far }) end
    end
    table.sort(near, function(a, b) return a.far < b.far end)

    local lines, dots = {}, {}
    for _, one in ipairs(near) do
        local trail = one.trail
        local head = trail.seen > s.t - 1
        local after = head and { trail.at[1], trail.at[2], trail.at[3], t = s.t } or nil
        for i = #trail.marks, 1, -1 do
            local mark = trail.marks[i]
            if after and len(sub(after, mark)) > 0.05 then
                if #lines >= LINES then return lines, dots end
                local a, b = seen(add(mark, { 0, 0, HIGH })), seen(add(after, { 0, 0, HIGH }))
                if a[3] > NEAR or b[3] > NEAR then
                    if a[3] < NEAR then a = Gait.mix(b, a, (b[3] - NEAR) / (b[3] - a[3])) end
                    if b[3] < NEAR then b = Gait.mix(a, b, (a[3] - NEAR) / (a[3] - b[3])) end
                    local x1, y1 = pixel(a)
                    local x2, y2 = pixel(b)
                    local far, old = (a[3] + b[3]) / 2, math.min(1, (s.t - mark.t) / KEPT)
                    local alpha = (1 - 0.65 * old) * (1 - 0.45 * math.min(1, far / Scent.REACH))
                    -- What is off the screen on both ends, on the same side, needs no line.
                    if not (math.max(x1, x2) < 0 or math.min(x1, x2) > w or math.max(y1, y2) < 0 or math.min(y1, y2) > h) then
                        table.insert(lines, { x1, y1, x2, y2, trail.foe and FOE or Gait.mix(FRESH, OLD, math.min(1, old * 2.2)), alpha, math.max(h / 400, math.min(h / 90, 0.13 * scale / far)) })
                    end
                end
            end
            after = mark
        end
        if head then
            local q = seen(add(trail.at, { 0, 0, 1 }))
            if q[3] > NEAR then
                local x, y = pixel(q)
                table.insert(dots, { x, y, math.max(2.5, math.min(14, 0.16 * scale / q[3])), trail.foe and FOE or FRESH, 0.55 })
            end
        end
    end
    return lines, dots
end

return Scent
