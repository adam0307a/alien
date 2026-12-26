-- What other people are told to do: walk, stand, fight, run away. Call from vise.on_tick or on_unload only.

local Game = require("@/game")
local call = Game.call

local People = {}

People.WALK, People.RUN = 1.0, 2.0 -- what the game calls these
local MS = 6000 -- how long the way to a place holds

local way = buffer.create(80)

-- Sends somebody straight to a place, past nothing that is in between. The game wants the values as ten numbers of
-- eight bytes: where, how fast, for how many ms, and which way to look then (40000: any).
function People.walk(e, p, pace)
    buffer.fill(way, 0, 0)
    for i = 1, 3 do buffer.writef32(way, i * 4 - 4, p[i]) end
    buffer.writef32(way, 16, pace)
    buffer.writei32(way, 20, MS)
    buffer.writef32(way, 32, 40000)
    local w = {}
    for i = 0, 9 do w[i + 1] = string.format("0x%08X%08X", buffer.readu32(way, i * 8 + 4), buffer.readu32(way, i * 8)) end
    call("TASK::TASK_GO_STRAIGHT_TO_COORD", "h,u64,u64,u64,u64,u64,u64,u64,u64,u64,u64->", e, w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10])
end

function People.stand(e) call("TASK::TASK_STAND_STILL", "h,i32->", e, -1) end -- or they walk on; -1: for good
function People.fight(e, other) call("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", e, other, 0, 0, 0, 0) end
function People.flee(e, from) call("TASK::TASK_FLEE_COORD", "h,v3,i32,i64->", e, from[1], from[2], from[3], 4, 0) end
function People.wander(e) call("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", e, 40000.0, 0) end -- wherever they like
function People.scream(e) call("AUDIO::PLAY_PAIN", "h,i32,f32,b,b->", e, 7, 0, false, false) end

-- While this is on they only do what they are told: whatever happens near them, they go on.
function People.obey(e, on) call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", e, on) end

-- Whether the police and everybody else see the player.
function People.blind(ped, on)
    call("PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", ped, on)
    call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", ped, on)
end

return People
