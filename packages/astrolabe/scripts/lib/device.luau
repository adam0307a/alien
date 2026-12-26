-- The astrolabe: it hangs on the chest of the human, and is held up between both hands when they become
-- somebody else. model/astrolabe.py makes the models.
-- Call from vise.on_tick or on_unload only.

local Costume = require("@/costume")
local Gait = require("@/gait")
local Game = require("@/game")
local Morph = require("@/morph")
local Parts = require("@/parts")
local add, sub, norm, cross = Gait.add, Gait.sub, Gait.norm, Gait.cross

local Device = {}

local BONE = "SKEL_Spine3" -- its x axis points up the back, y ahead, z left; the pendant is made for that
local HANG = { 0, 0, 0 } -- metres the pendant is moved along those axes
local CHECK_SECONDS = 0.5
local AGAIN_SECONDS, TRIES = 20, 5 -- it has to be there all the time, so when it does not come it is asked for again

-- Small models first.
local PIECES = {}
for _, model in ipairs({ "as_stone", "as_inlay_1", "as_inlay_2", "as_inlay_3", "as_ring_3", "as_ring_2", "as_ring_1", "as_halo",
    "as_pendant_amber", "as_pendant_violet", "as_pendant_1", "as_pendant_2", "as_pendant_3" }) do table.insert(PIECES, { model = model }) end
local STONE, INLAY, RING, HALO = 1, { 2, 3, 4 }, { 7, 6, 5 }, 8 -- numbers of the pieces; rings from the outside in
local FIRST = 9 -- the pendant is all from here on

local Set = Parts.new("astrolabe", "astrolabe, build 1", "astrolabe", PIECES)
local bone = Costume.tag(BONE)
local bearer, since = nil, 0 -- who the pendant is fastened to, and for how long
local failed_for, tries = 0, 1
local slips = nil -- whether the game did not fasten it: then it is put there every frame

local function signed(name)
    local h = vise.joaat(name)
    return h >= 2147483648 and h - 4294967296 or h
end

local function show(from, to, on)
    for piece = from, to do Set.show_piece(piece, on) end
end

function Device.tick(dt, at)
    if Set.stage() == "failed" and not Set.crashed and tries < TRIES then
        failed_for = failed_for + dt
        if failed_for > AGAIN_SECONDS then
            failed_for, tries = 0, tries + 1
            Set.retry()
        end
    end
    if at then Set.want(at) end
    Set.tick(dt)
end

local function fasten(ped)
    local index = Game.call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", ped, signed(BONE))
    bearer, since, slips = ped, 0, nil
    if index == nil or index < 0 then
        slips = true
        Game.log("no bone " .. BONE .. " for the astrolabe")
        return
    end
    for piece = FIRST, #PIECES do
        local h = Set.handle(piece)
        Game.call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, false)
        Game.call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", h, ped, index, HANG[1], HANG[2], HANG[3], 0, 0, 0, false, false, false, false, 2)
    end
end

-- Puts the pendant where the bone is: a frame late, but there.
local function follow(ped)
    local function point(x, y)
        local a, b, c = Game.call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", ped, bone, x, y, 0)
        return a and { a, b, c }
    end
    local at, up, ahead = point(HANG[1], HANG[2]), point(HANG[1] + 1, HANG[2]), point(HANG[1], HANG[2] + 1)
    if not (at and up and ahead) then return end
    up, ahead = sub(up, at), sub(ahead, at)
    if Gait.len(up) < 0.5 or Gait.len(ahead) < 0.5 then return end
    up = norm(up)
    ahead = norm(add(ahead, up, -Gait.dot(ahead, up)))
    for piece = FIRST, #PIECES do Set.place(piece, at, up, ahead, cross(up, ahead)) end
end

-- Every frame while the human is to be seen: it hangs on the chest. `ped` nil: nothing is to be seen.
function Device.hang(ped, dt)
    if not Set.ready(dt) then
        bearer = nil
        return
    end
    show(1, FIRST - 1, false)
    show(FIRST, #PIECES, ped ~= nil)
    if ped == nil then return end
    if bearer ~= ped then fasten(ped) end
    since = since + dt
    if slips == nil and since > CHECK_SECONDS then
        slips = Game.call("ENTITY::IS_ENTITY_ATTACHED", "h->b", Set.handle(FIRST)) ~= true
        Game.log(slips and "the game does not fasten the astrolabe, so it is put on the chest every frame" or "the astrolabe hangs on the chest")
    end
    if slips then follow(ped) end
end

-- Every frame while it is held up, instead of Device.hang: at `at`, `t` seconds after it was taken.
function Device.hold(at, eye, t, dt)
    if not Set.ready(dt) then return end
    show(FIRST, #PIECES, false)
    show(1, FIRST - 1, true)
    local up = { 0, 0, 1 }
    local ahead = sub(eye, at)
    local front = norm({ ahead[1], ahead[2], 1e-6 })
    local right = cross(front, up)
    local turn = Morph.spin(t)
    -- Every ring turns about an axis of its own, the inner ones faster.
    local function ring(k, axis, angle)
        local x, y = Gait.rotate(right, axis, angle), Gait.rotate(front, axis, angle)
        for _, piece in ipairs({ RING[k], INLAY[k] }) do Set.place(piece, at, x, y, cross(x, y)) end
    end
    ring(1, up, turn * 0.55)
    ring(2, right, turn * 0.8)
    ring(3, norm(add(up, right, 0.8)), -turn * 1.15)
    Set.place(STONE, at, Gait.rotate(right, up, -turn), Gait.rotate(front, up, -turn), up)
    local to = norm(ahead)
    local x = norm(cross(to, up))
    Set.place(HALO, at, x, to, cross(x, to))
end

function Device.unload()
    for piece = FIRST, #PIECES do
        local h = Set.handle(piece)
        if bearer ~= nil and h ~= nil then Game.call("ENTITY::DETACH_ENTITY", "h,b,b->", h, false, false) end
    end
    Set.unload()
end

return Device
