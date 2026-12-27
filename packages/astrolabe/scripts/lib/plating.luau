-- Plates on a vehicle: they come one after the other, each to a place on its real skin, and are fastened to it there.
-- Call from vise.on_tick only.
--
-- Where the skin is a ray tells that goes in from outside; where none finds it, the plate goes by the box of the vehicle.
-- The game fastens a plate like it fastens the astrolabe. If it does not, all are put where they belong every frame.

local Gait = require("@/gait")
local Game = require("@/game")
local Parts = require("@/parts")
local call = Game.call
local add, sub, dot, len, norm, cross, rotate = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross, Gait.rotate

local Plating = {}

local OUT, PAST = 0.5, 0.2 -- metres: the ray begins so far off the box; what it hits may be so far out of it
local GROWS, LIFT = 0.26, 0.8 -- seconds a plate takes from the air onto the skin; metres it comes from
local OVER = 0.012 -- metres it lies over the skin
local CHECK = 0.5 -- seconds after which the game must have fastened them
local NARROW = 1.25 -- metres: a vehicle that is no wider has room for less

-- Where the plates go, in shares of the box: { group, side, across, along or up }. "top": across, ahead; "right" and
-- "left": ahead, up; "front" and "back": across, up.
local WIDE = {
    { "face", "front", 0, 0.44 }, { "sheet_a", "top", -0.40, 0.72 }, { "sheet_a", "top", 0.40, 0.72 }, { "sheet_c", "front", -0.56, 0.46 }, { "sheet_c", "front", 0.56, 0.46 },
    { "sheet_b", "right", 0.60, 0.52 }, { "sheet_b", "left", 0.60, 0.52 }, { "seam", "top", 0, 0.60 }, { "sheet_b", "right", 0.17, 0.40 }, { "sheet_b", "left", 0.17, 0.40 },
    { "sheet_a", "top", -0.36, 0.02 }, { "sheet_a", "top", 0.36, 0.02 }, { "sheet_b", "right", -0.27, 0.40 }, { "sheet_b", "left", -0.27, 0.40 }, { "seam", "right", -0.05, 0.58 }, { "seam", "left", -0.05, 0.58 },
    { "sheet_a", "top", -0.36, -0.30 }, { "sheet_a", "top", 0.36, -0.30 }, { "sheet_b", "right", -0.68, 0.54 }, { "sheet_b", "left", -0.68, 0.54 }, { "sheet_a", "top", -0.38, -0.84 }, { "sheet_a", "top", 0.38, -0.84 },
    { "seam", "top", 0, -0.70 }, { "sheet_c", "back", -0.58, 0.50 }, { "sheet_c", "back", 0.58, 0.50 }, { "seam", "back", 0, 0.42 },
}
local THIN = { { "face", "front", 0, 0.62 }, { "sheet_c", "top", 0, 0.30 }, { "sheet_c", "right", 0.25, 0.5 }, { "sheet_c", "left", 0.25, 0.5 }, { "sheet_c", "top", 0, -0.30 }, { "sheet_c", "right", -0.30, 0.5 }, { "sheet_c", "left", -0.30, 0.5 }, { "sheet_c", "back", 0, 0.6 } }
local NORMALS = { top = { 0, 0, 1 }, right = { 1, 0, 0 }, left = { -1, 0, 0 }, front = { 0, 1, 0 }, back = { 0, -1, 0 } }
-- How high the box is filled, for want of a ray: from the back to the front.
local function profile(along) return math.abs(along) < 0.45 and 0.97 or along > 0 and 0.64 or 0.72 end

local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- The vehicle in this frame: { e, at, x, y, z = to its right, ahead and up, v, low, high = its box }; nil when it is gone.
function Plating.car(e)
    local at = Game.exists(e) and Game.coords(e)
    if not at then return nil end
    local y, z = Game.axes(e)
    local low, high = Game.reach(e)
    return { e = e, at = at, x = cross(y, z), y = y, z = z, v = Game.velocity(e), low = low or { -0.95, -2.3, -0.65 }, high = high or { 0.95, 2.3, 0.85 } }
end

local function out(c, p) return add(add(add(c.at, c.x, p[1]), c.y, p[2]), c.z, p[3]) end
local function turned(c, d) return add(add(add({ 0, 0, 0 }, c.x, d[1]), c.y, d[2]), c.z, d[3]) end
Plating.out = out

-- A place on the skin and the way out of it there, both as the vehicle has them.
local function skin(c, side, a, b)
    local n = NORMALS[side]
    local low, high = c.low, c.high
    local wide, long, tall = (high[1] - low[1]) / 2, (high[2] - low[2]) / 2, high[3] - low[3]
    local mid = { (high[1] + low[1]) / 2, (high[2] + low[2]) / 2, low[3] }
    local p, from
    if side == "top" then
        p = { mid[1] + a * wide, mid[2] + b * long, low[3] + profile(b) * tall }
        from, b = { p[1], p[2], high[3] + OUT }, low[3] + 0.3 * tall
        b = { p[1], p[2], b }
    elseif side == "right" or side == "left" then
        p = { mid[1] + n[1] * wide * 0.96, mid[2] + a * long, low[3] + b * tall }
        from, b = { mid[1] + n[1] * (wide + OUT), p[2], p[3] }, { mid[1], p[2], p[3] }
    else
        p = { mid[1] + a * wide, mid[2] + n[2] * long * 0.97, low[3] + b * tall }
        from, b = { p[1], mid[2] + n[2] * (long + OUT), p[3] }, { p[1], mid[2] + n[2] * long * 0.3, p[3] }
    end
    local hit, way = Game.ray_cars(out(c, from), out(c, b))
    if hit then
        local d = sub(hit, c.at)
        local at, off = { dot(d, c.x), dot(d, c.y), dot(d, c.z) }, { dot(way, c.x), dot(way, c.y), dot(way, c.z) }
        local inside = true
        for i = 1, 3 do inside = inside and at[i] > low[i] - PAST and at[i] < high[i] + PAST end
        if inside and dot(off, n) > 0.35 then return at, off, true end
    end
    return p, n, false
end

-- Three axes for a plate that looks along `n`: the one up it goes ahead on top of the vehicle, else up.
local function lies(n, side)
    local up = side == "top" and { 0, 1, 0 } or { 0, 0, 1 }
    local z = norm(add(up, n, -dot(up, n)))
    return cross(n, z), n, z
end

-- `stock`: lib/props.luau with the groups "face", "iris", "sheet_a", "sheet_b", "sheet_c" and "seam".
-- `seconds`: from the first plate to the last one.
function Plating.new(stock, seconds)
    local S = { found = 0 }
    local plates, t, seats, slips, since = {}, 0, nil, nil, 0

    local function fasten(c, p)
        local a, b, g = Parts.angles(p.x, p.y, p.z)
        for _, piece in ipairs(p.pieces) do
            stock.put(piece, out(c, p.at), turned(c, p.x), turned(c, p.y), turned(c, p.z))
            local h = stock.handle(piece)
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, false)
            call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", h, c.e, -1, p.at[1], p.at[2], p.at[3], a, b, g, false, false, false, false, 2)
        end
        p.fast = true
    end

    local function loosen(p)
        for _, piece in ipairs(p.pieces) do
            local h = p.fast and stock.handle(piece)
            if h then
                call("ENTITY::DETACH_ENTITY", "h,b,b->", h, false, false)
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
            end
            stock.give(piece)
        end
    end

    -- Every frame. `c`: Plating.car.
    function S.tick(c, dt)
        t = t + dt
        seats = seats or (c.high[1] - c.low[1] < NARROW and THIN or WIDE)
        for i, seat in ipairs(seats) do
            if plates[i] == nil and t >= (i - 1) / #seats * seconds then
                local at, n, hit = skin(c, seat[2], seat[3], seat[4])
                if hit then S.found = S.found + 1 end
                local x, y, z = lies(n, seat[2])
                local p = { at = add(at, n, OVER), x = x, y = y, z = z, t = 0, pieces = {}, side = seat[2] }
                p.pieces[1] = stock.take(seat[1])
                if seat[1] == "face" then
                    table.insert(p.pieces, (stock.take("iris")))
                    S.face = p.at
                end
                plates[i] = p
            end
        end
        for i, p in pairs(plates) do
            p.t = p.t + dt
            local k = p.t / GROWS
            if k < 1 then
                local spin = (1 - smooth(k)) * 2.5 * (i % 2 == 0 and 1 or -1)
                local at = add(p.at, p.y, LIFT * (1 - k) ^ 2)
                local x = rotate(p.x, p.y, spin)
                for _, piece in ipairs(p.pieces) do stock.put(piece, add(out(c, at), c.v, dt), turned(c, x), turned(c, p.y), turned(c, cross(x, p.y))) end
            elseif not p.fast then
                fasten(c, p)
            elseif slips then
                for _, piece in ipairs(p.pieces) do stock.put(piece, add(out(c, p.at), c.v, dt), turned(c, p.x), turned(c, p.y), turned(c, p.z)) end
            end
        end
        local first = plates[1]
        if slips == nil and first and first.fast and first.pieces[1] then
            since = since + dt
            if since > CHECK then
                slips = call("ENTITY::IS_ENTITY_ATTACHED", "h->b", stock.handle(first.pieces[1])) ~= true
                Game.log(slips and "the game does not fasten the plates, so they are put on the vehicle every frame" or "the plates hold on the vehicle")
            end
        end
        if not S.whole and #plates == #seats then
            S.whole = true
            Game.log(string.format("%d plates on a vehicle, %d of them by its skin, the others by its box", #plates, S.found))
        end
    end

    -- All off, for good. Returns where they were: { { at, out }, ... }, in the world; `c` nil: the vehicle is gone.
    function S.off(c)
        local list = {}
        for _, p in pairs(plates) do
            if c then table.insert(list, { at = out(c, p.at), out = turned(c, p.y) }) end
            loosen(p)
        end
        return list
    end

    return S
end

return Plating
