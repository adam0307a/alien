-- Shared humanoid costume rig: places rigid 3D model pieces on the bones of the player,
-- who is hidden meanwhile. The game goes on moving the player; the costume does whatever the player does.
-- Call from vise.on_tick or on_unload only.
--
-- Only the places of bones are used, and for the head the places of points beside its bone: they
-- mean the same whatever way the bones are turned. An alien is taller than a human, so all places
-- are moved away from the ground under the player by the same share.
--
-- One that is built quite differently, with arms down to the ground or blades for legs, gets a shape instead:
-- lib/giant.luau, lib/racer.luau. A shape may also have `loose(part, at, x, y, z)`: where a part really is that belongs
-- there, for a body that does not hold together well (lib/swarm.luau).
--
-- It is not sure that the game moves the bones of somebody who is hidden. If it does not, the
-- player is shown again and the costume is worn over them, as tall as they are.

local Gait = require("@/gait")
local Game = require("@/game")
local Giant = require("@/giant")
local Parts = require("@/parts")
local call = Game.call
local add, sub, dot, len, norm, cross = Gait.add, Gait.sub, Gait.dot, Gait.len, Gait.norm, Gait.cross

local Costume = {}

local UP = { 0, 0, 1 }
local PED_ORIGIN = 1.0 -- the player's origin above the soles, metres
local FAR = 2.5 -- no bone is further than this from the player
local WATCH_SECONDS, WATCH_SPEED = 1.5, 1.2 -- walking this long at least this fast shows whether the bones move
local LIFT, DOWN, LOW_RISES, STEP_SECONDS = 0.06, 0.035, 0.05, 0.12 -- metres a foot is up at least, and at most when it is down; metres a second; between two steps of a foot
local STIFF = 0.2 -- metres the feet move about in that time when the bones stand still; walking: several

-- A bone is asked for by a number made from its name.
local function tag(name)
    local h = 0
    for i = 1, #name do
        h = (h * 16 + name:upper():byte(i)) % 4294967296
        local high = math.floor(h / 268435456)
        if high ~= 0 then h = bit32.bxor(h, high * 16) % 268435456 end
    end
    return h % 0xFE8F + 0x170
end

local BONES = { pelvis = "SKEL_Pelvis", neck = "SKEL_Neck1", head = "SKEL_Head" }
for _, s in ipairs({ "L", "R" }) do
    for name, bone in pairs({ shoulder = "UpperArm", elbow = "Forearm", wrist = "Hand", first = "Finger11", last = "Finger41",
        hip = "Thigh", knee = "Calf", ankle = "Foot", toe = "Toe0" }) do
        BONES[name .. s] = "SKEL_" .. s .. "_" .. bone
    end
end
local NEEDED = { "pelvis", "neck", "head", "shoulderL", "shoulderR", "elbowL", "elbowR", "wristL", "wristR", "hipL", "hipR",
    "kneeL", "kneeR", "ankleL", "ankleR" }
local TAGS = {}
for name, bone in pairs(BONES) do TAGS[name] = tag(bone) end

-- Shared across costumes: whether the game moves the bones of a hidden player is an engine fact.
local worn = nil
-- How much lower the toe bone is than the ankle while the sole is level, metres of a human. Measured
-- while the player stands, for a long shoe shows every degree.
local drop = 0.05
local DROP_LEAST, DROP_MOST = 0.01, 0.10

-- `v` without its share along the unit vector `n`, one long; nil when nothing is left.
local function square(v, n)
    local s = add(v, n, -dot(v, n))
    local l = len(s)
    if l < 0.15 * math.max(len(v), 1e-6) then return nil end
    return norm(s)
end

-- `spec`: list of { model = name, part = part_name } entries, small models first; with `off` = { right, ahead, up }
-- the model is that far from where the part begins.
-- `size`: how tall it is, times human size, or its shape: for lib/giant.luau, or for the module that is its `kind`.
-- The models must be made for it.
function Costume.new(label, note_name, folder, spec, size)
    local PIECES = {}
    local OF = {} -- what a piece belongs to -> its numbers
    local OFF = {} -- piece -> how far it is from there
    local giant = type(size) == "table" and (size.kind or Giant).new(size) or nil
    local loose = giant and size.loose or function(_, at, x, y, z) return at, x, y, z end
    for _, entry in ipairs(spec) do
        table.insert(PIECES, { model = entry.model })
        OFF[#PIECES] = entry.off
        OF[entry.part] = OF[entry.part] or {}
        table.insert(OF[entry.part], #PIECES)
    end

    local Set = Parts.new(label, note_name, folder, PIECES)
    Set.PIECES, Set.tag = PIECES, tag

    local across = {} -- limb -> its last sideways direction
    local watched, moved, behind, last_feet = 0, 0, 0, nil
    local still = 0 -- seconds of standing so far
    local head_height = nil -- of the head bone above the ground, as tall as the costume is
    local grip = {} -- the middle of each hand
    local feet, landed = {}, {} -- "L", "R" -> { low, high, t }: heights of the ankle; where feet have come down in this frame
    local frames = {} -- "chest", "hips", "head", and the limbs, "foreR" and so on: where that part is, and its axes
    local veiled = false -- something else is seen in its place
    local told = {}

    -- Logs something once. `name`: what counts as the same when the text changes.
    local function tell(text, name)
        if told[name or text] then return end
        told[name or text] = true
        Game.log(label .. ": " .. text)
    end

    local function point(ped, bone, x, y, z)
        local a, b, c = call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", ped, TAGS[bone], x or 0, y or 0, z or 0)
        if a == nil or a ~= a or (a == 0 and b == 0 and c == 0) then return nil end
        return { a, b, c }
    end

    -- Where the bones are; nil when the game does not tell.
    local function read_bones(ped, at)
        local b = {}
        for name in pairs(BONES) do
            b[name] = point(ped, name)
            -- A bone the game does not know gives a place far off.
            if b[name] and len(sub(b[name], at)) > FAR then b[name] = nil end
        end
        for _, name in ipairs(NEEDED) do
            if b[name] == nil then
                tell("no bone " .. name)
                return nil
            end
        end
        -- Or the same place for all.
        if len(sub(b.head, b.pelvis)) < 0.2 or len(sub(b.ankleL, b.pelvis)) < 0.1 then
            tell("the bones lie in one place")
            return nil
        end
        local function apart(one, two) return len(sub(b[one], b[two])) end
        if apart("neck", "head") > 0.35 or apart("neck", "head") < 0.03 then
            tell("no neck, so it goes by the shoulders")
            local middle = add(b.shoulderL, sub(b.shoulderR, b.shoulderL), 0.5)
            b.neck = add(middle, sub(b.head, middle), 0.35)
        end
        tell(string.format("bones: back %.2f, upper arm %.2f, forearm %.2f, thigh %.2f, calf %.2f, foot %s, ankle %.2f above the ground",
            apart("pelvis", "neck"), apart("shoulderR", "elbowR"), apart("elbowR", "wristR"), apart("hipR", "kneeR"), apart("kneeR", "ankleR"),
            b.toeR and string.format("%.2f", apart("ankleR", "toeR")) or "none", b.ankleR[3] - at[3] + PED_ORIGIN), "bones")
        -- The head's own directions: up its x axis, forward its y axis.
        local up, ahead = point(ped, "head", 1, 0, 0), point(ped, "head", 0, 1, 0)
        if up and ahead then
            up, ahead = sub(up, b.head), sub(ahead, b.head)
            if math.abs(len(up) - 1) < 0.1 and math.abs(len(ahead) - 1) < 0.1 and math.abs(dot(up, ahead)) < 0.1 then
                b.head_up, b.head_ahead = up, ahead
            end
        end
        return b
    end

    -- Whether the feet move about while the player walks; decides once.
    local function watch(b, at, velocity, dt)
        if worn ~= nil then return end
        -- Only what stays the same when the whole player turns: how far apart the feet are, along the
        -- ground and in height.
        local d, speed = sub(b.ankleL, b.ankleR), len(velocity)
        local feet = { math.sqrt(d[1] * d[1] + d[2] * d[2]), d[3], 0 }
        if last_feet and speed > WATCH_SPEED then
            watched = watched + dt
            behind = behind + dot(sub(at, b.pelvis), velocity) / speed * dt
            moved = moved + len(sub(feet, last_feet))
        end
        last_feet = feet
        if watched < WATCH_SECONDS then return end
        worn = moved < STIFF
        tell(string.format("the hidden player's feet moved %.2f m in %.1f s, the bones are %.2f m behind at %.1f m/s, %s", moved, watched,
            behind / watched, speed,
            worn and "so the player stays in sight under the costume" or "good"))
    end

    -- Somebody who stands has level soles.
    local function settle(b, at, velocity, dt)
        if len(velocity) > 0.1 or not (b.toeL and b.toeR) then return end
        local low = math.max(b.ankleL[3], b.ankleR[3]) - at[3] + PED_ORIGIN
        local now = (b.ankleL[3] - b.toeL[3] + b.ankleR[3] - b.toeR[3]) / 2
        if low > 0.14 or now < DROP_LEAST or now > DROP_MOST then return end
        still = still + dt
        drop = drop + (now - drop) * (1 - math.exp(-3 * dt))
        if still > 2 then tell(string.format("the toes are %.3f m lower than the ankles", drop), "drop") end
    end

    -- A foot has come down when it was up and is about as low as it gets again.
    local function step(b, at, dt)
        landed = {}
        for _, s in ipairs({ "L", "R" }) do
            local ankle = b["ankle" .. s]
            local h = ankle[3] - at[3]
            local f = feet[s] or { low = h, high = h, t = 0 }
            feet[s] = f
            f.low, f.high, f.t = math.min(h, f.low + LOW_RISES * dt), math.max(h, f.high), f.t + dt
            if f.high - h > LIFT and h - f.low < DOWN then
                if f.t > STEP_SECONDS then table.insert(landed, { ankle[1], ankle[2], at[3] - PED_ORIGIN }) end
                f.high, f.t = h, 0
            end
        end
    end

    -- A limb from `a` to `b`: its sideways direction is `side`, or when the limb points that way the
    -- one it had before.
    local function limb(name, part, a, b, side, dt)
        local y = norm(sub(b, a))
        local before = across[name] and square(across[name], y)
        local now = square(side, y)
        local x = now and before and norm(add(before, sub(now, before), 1 - math.exp(-12 * dt))) or now or before or square(UP, y) or { 1, 0, 0 }
        x = square(x, y) or x
        across[name] = x
        local at, ax, ay, az = loose(part, a, x, y, cross(x, y))
        for _, i in ipairs(OF[part] or {}) do Set.place(i, at, ax, ay, az) end
        frames[name] = { at = at, x = ax, y = ay, z = az }
    end

    -- One piece of a part whose axes are x, y, z.
    local function set(i, at, x, y, z)
        local o = OFF[i]
        Set.place(i, o and add(add(add(at, x, o[1]), y, o[2]), z, o[3]) or at, x, y, z)
    end

    -- A part that stands: `up` first, then `right` as near as can be.
    local function stand(part, at, right, up)
        local z = norm(up)
        local x = square(right, z) or square({ 1, 0, 0 }, z) or { 0, 1, 0 }
        local y = cross(z, x)
        local to, ax, ay, az = loose(part, at, x, y, z)
        for _, i in ipairs(OF[part] or {}) do set(i, to, ax, ay, az) end
        frames[part] = { at = to, x = ax, y = ay, z = az }
        return x, y, z
    end

    -- The ground under somebody who lies there; their middle is not where that of one who stands is.
    local function floor(ped, b, at)
        local hit = giant and Game.limp(ped) and Game.ray(add(b.pelvis, UP, 0.6), add(b.pelvis, UP, -1.5))
        return hit and hit[3] or at[3] - PED_ORIGIN
    end

    local function put(ped, b, at, dt)
        local tall = giant and size.legs or worn and 1 or size
        local ground = { b.pelvis[1], b.pelvis[2], floor(ped, b, at) }
        local p = giant and giant.pose(b, ground, dt) or {}
        if not giant then
            for name in pairs(BONES) do p[name] = b[name] and add(ground, sub(b[name], ground), tall) end
        end
        head_height = p.head[3] - ground[3]

        local spine = sub(p.neck, p.pelvis)
        local _, ahead = stand("chest", p.neck, sub(p.shoulderR, p.shoulderL), spine)
        local hips = stand("hips", p.pelvis, sub(p.hipR, p.hipL), add(norm(spine), UP, 0.4))

        local up, front = p.head_up or b.head_up, p.head_ahead or b.head_ahead
        if not (up and dot(front, ahead) > -0.7) then
            tell("the head goes by the chest")
            up, front = norm(sub(p.head, p.neck)), ahead
        end
        stand("head", p.head, cross(front, up), up)

        for _, s in ipairs({ "L", "R" }) do
            local wrist, first, last = p["wrist" .. s], p["first" .. s], p["last" .. s]
            grip[s] = first and last and add(wrist, sub(add(first, sub(last, first), 0.5), wrist), 0.9)
                or add(wrist, norm(sub(wrist, p["elbow" .. s])), 0.09)
        end

        for _, s in ipairs({ "L", "R" }) do
            limb("arm" .. s, "arm" .. s, p["shoulder" .. s], p["elbow" .. s], ahead, dt)
            limb("fore" .. s, "fore" .. s, p["elbow" .. s], p["wrist" .. s], ahead, dt)
            local wrist, first, last = p["wrist" .. s], p["first" .. s], p["last" .. s]
            local way, side = sub(wrist, p["elbow" .. s]), ahead
            if first and last and len(sub(first, last)) > 0.02 and len(sub(first, wrist)) < 0.3 then
                way, side = sub(add(first, sub(last, first), 0.5), wrist), sub(first, last)
            end
            limb("hand" .. s, "hand" .. s, wrist, add(wrist, way), side, dt)
            limb("thigh" .. s, "thigh" .. s, p["hip" .. s], p["knee" .. s], hips, dt)
            limb("calf" .. s, "calf" .. s, p["knee" .. s], p["ankle" .. s], hips, dt)

            local ankle, toe, shin = p["ankle" .. s], p["toe" .. s], norm(sub(p["knee" .. s], p["ankle" .. s]))
            local far = toe and len(sub(toe, ankle)) or 0
            local y = far > 0.05 and far < 0.35 and sub(toe, ankle) or cross(UP, hips)
            -- The toe is lower than the ankle although the sole is level.
            y = norm(add(y, shin, drop * tall))
            local x = square(cross(y, shin), y) or hips
            local at, ax, ay, az = loose("foot" .. s, ankle, x, y, cross(x, y))
            for _, i in ipairs(OF["foot" .. s] or {}) do Set.place(i, at, ax, ay, az) end
        end
    end

    function Set.start()
        across, last_feet, grip, frames, feet, landed, veiled = {}, nil, {}, {}, {}, {}, false
        if giant then giant.reset() end
    end

    -- For one with a shape: whether the fists stand on the ground; and all that its module can do.
    function Set.knuckles(on) giant.knuckles(on) end
    function Set.shape() return giant end

    -- Nothing of the costume is seen for as long as this is on; it goes on moving.
    function Set.veil(on) veiled = on end

    -- Where "chest", "hips", "head" or a limb, "foreR" and so on, is and its axes, { at, x, y, z }; nil when it has
    -- not been seen yet.
    function Set.frame(part) return frames[part] end

    -- Puts pieces of the alien's own (a part name the skeleton does not have) somewhere.
    function Set.put(part, at, x, y, z)
        for _, i in ipairs(OF[part]) do set(i, at, x, y, z) end
    end

    -- Shows or hides what belongs to a part, while the rest is in sight.
    function Set.show_part(part, on)
        for _, i in ipairs(OF[part]) do Set.show_piece(i, on) end
    end

    -- Where feet have come down in this frame.
    function Set.steps() return landed end

    -- Where a hand is, "L" or "R"; nil when he has not been seen yet.
    function Set.grip(side) return grip[side] end

    -- How high the head bone is above the ground; nil when he has not been seen yet.
    function Set.head() return head_height end

    -- Every frame while the player wears this costume. Returns whether the human should be seen,
    -- or nil and why when the costume cannot be shown at all.
    function Set.update(ped, dt)
        local at = Game.coords(ped)
        if at == nil then return true end
        Set.want(at)
        if Set.stage() == "failed" then return nil, Set.problem end
        if not Set.ready(dt) then return true end -- the human stays in sight until the costume is there
        -- A tall body does not fit in a car.
        if Game.riding(ped) then
            Set.show(false)
            return true
        end
        local b = read_bones(ped, at)
        if b == nil then return nil, "the game does not tell where the bones are" end
        local velocity = Game.velocity(ped)
        watch(b, at, velocity, dt)
        settle(b, at, velocity, dt)
        step(b, at, dt)
        put(ped, b, at, dt)
        Set.show(not veiled)
        return worn == true and not veiled
    end

    return Set
end

Costume.tag = tag

return Costume
