-- Clips of the mod's own (mods/stream/*/NAME.zcd, made by model/moves.py), played on the player.
-- Call from vise.on_tick or on_unload only.

local Game = require("@/game")

local Anim = {}

local told = {}

local function ask(name, ...)
    local f = vise.anim and vise.anim[name]
    if f == nil then return nil end
    local ok, got = pcall(f, ...)
    return ok and got or nil
end

-- Asks for a clip. True once it is there.
function Anim.want(name)
    if ask("has_dict_loaded", name) == true then return true end
    ask("request_dict", name)
    return false
end

-- Plays it once from its beginning. It never stays in its last pose: whatever goes wrong, the game has the
-- player back when it is over. Without the file nothing happens.
function Anim.play(ped, name, blend_in)
    local flags = vise.anim and vise.anim.ik_flags
    local got = Anim.want(name) and ask("play", ped, name, name, { blend_in = blend_in, blend_out = 0.25, rate = 1, start_phase = 0, loop = false,
        auto_request = true, ik_flags = flags and flags.DISABLE_LEG_IK or nil })
    local state = type(got) == "table" and tostring(got.status) or "not there"
    if told[name] ~= state then Game.log("clip " .. name .. ": " .. state) end
    told[name] = state
end

function Anim.stop(ped, name) ask("stop", ped, name, name, 0.25) end

return Anim
