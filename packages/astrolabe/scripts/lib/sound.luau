-- The mod's sounds, played at places in the world. sounds/spec.py makes the files.
-- They are in the loader's scripts/astrolabe_sounds, not in the package: a package may have 256 files and 32 MB at most, or it is not loaded at all.
-- Call from vise.on_tick only.

local Game = require("@/game")
local Settings = require("@/settings")

local Sound = {}

local TAKES = { tick = 3, rise = 1, wind = 1, burst = 2, back = 1 } -- name -> how many files there are of it: name.wav, or name_1.wav and so on
-- The sounds of an alien: Sound.takes("korzan", { step = 4 }) makes "korzan/step" out of korzan/step_1.wav and so on.
function Sound.takes(folder, takes)
    for name, n in pairs(takes) do TAKES[folder .. "/" .. name] = n end
end

local NEAR, FAR = 14, 90 -- metres: full loudness, silence
local QUEUE_MOST, QUEUE_SECONDS = 6, 0.25

local queue = {} -- { file, at, loud, t }: one starts every frame, because starting one takes a while
local last = {} -- name -> the take played last
local gone, failed = {}, 0 -- files that could not be played; how many in a row
local FAILED_MOST = 3 -- so many different ones in a row: it is not the files, so nothing is tried any more
local broken = false
local voice = nil -- the long sound that is being played

local function take_of(name)
    local takes = TAKES[name]
    local take = math.random(takes)
    if take == last[name] then take = take % takes + 1 end
    last[name] = take
    return "astrolabe_sounds/" .. name .. (takes > 1 and "_" .. take or "") .. ".wav"
end

local function begin(file, at, loud)
    if gone[file] then return nil end
    local ok, answer = pcall(vise.audio.play_at, file, at[1], at[2], at[3],
        { volume = math.min(4, loud * Settings.values.volume / 50), near = NEAR, far = FAR })
    if ok then
        failed = 0
        return answer
    end
    gone[file], failed = true, failed + 1
    broken = failed >= FAILED_MOST
    Game.log("no sound: " .. tostring(answer))
    return nil
end

-- `loud`: 1 as recorded.
function Sound.play(name, at, loud)
    if Settings.values.volume <= 0 or #queue >= QUEUE_MOST then return end
    table.insert(queue, { file = take_of(name), at = at, loud = loud or 1, t = 0 })
end

-- One long sound at a time, which goes along with whoever makes it (Sound.follow) and can be cut off.
function Sound.speak(name, at, loud)
    Sound.hush()
    if broken or Settings.values.volume <= 0 then return end
    voice = begin(take_of(name), at, loud or 1)
end

function Sound.follow(at)
    if voice == nil then return end
    local ok, going = pcall(vise.audio.move, voice, at[1], at[2], at[3])
    if not (ok and going) then voice = nil end
end

function Sound.hush()
    if voice ~= nil then pcall(vise.audio.stop, voice) end
    voice = nil
end

function Sound.speaking() return voice ~= nil end

-- Every frame, with the place and the yaw of the camera.
function Sound.tick(dt, eye, yaw)
    if broken then return end
    if eye then pcall(vise.audio.listener, eye[1], eye[2], eye[3], yaw) end
    for i = #queue, 1, -1 do
        queue[i].t = queue[i].t + dt
        if queue[i].t > QUEUE_SECONDS then table.remove(queue, i) end
    end
    local q = table.remove(queue, 1)
    if q then begin(q.file, q.at, q.loud) end
end

return Sound
