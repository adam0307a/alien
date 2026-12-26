-- Astrolabe: an old alien device that turns the player into one of ten aliens. Single player only.
--
--   T            : open and close the wheel. As an alien, held: human again
--   Left / Right : choose an alien, ENTER: become it
--   Y            : settings, while the wheel is open or as an alien. Every key can be changed there
--
-- What an alien looks like and can do is in lib/aliens; lib/roster.luau says what such a file gives.
-- As a human with everything closed the mod does nothing but wait for T.
--
-- Natives are called from vise.on_tick (and on_unload) only, never from the HUD callback.

local Draw = require("@/draw")
local Game = require("@/game")
local Keys = require("@/keys")
local Roster = require("@/roster")
local Settings = require("@/settings")
local Wheel = require("@/wheel")

local HOLD_SECONDS = 0.6 -- T held this long: human again
local LINGER_SECONDS = 0.3 -- the wheel stays this long on an alien before its models are loaded
local NOTICE_SECONDS = 2.5

local worn = nil -- the alien the player is
local owner = nil -- the ped that became it
local coming = nil -- the alien that was chosen, while its models are on the way
local wanted = nil -- the alien whose models the wheel has asked for
local lingered = { alien = nil, t = 0 }
local held = nil -- seconds the wheel key has been down, or nil
local notice, notice_left = "", 0
local restore_wanted = false
local told = {} -- mistakes written to the log already

Settings.load()

local function say(text) notice, notice_left = text, NOTICE_SECONDS end

-- Calls a function of an alien. A mistake in there must not leave the player hidden.
local function ask(alien, name, ...)
    if alien[name] == nil then return true end
    local ok, a, b = pcall(alien[name], ...)
    if ok then return a, b end
    local mistake = alien.id .. "." .. name .. ": " .. tostring(a)
    if not told[mistake] then Game.log(mistake) end
    told[mistake] = true
    return nil, "a mistake in the mod, see vise.log"
end

local function leave(why)
    if worn == nil then return end
    local alien, ped = worn, owner
    worn, owner, Game.owner = nil, nil, nil
    ask(alien, "stop", ped, why)
    Game.free(ped)
    Game.log("human again (" .. why .. ")")
end

-- The chosen alien does not come after all.
local function call_off(why)
    if coming == nil then return end
    ask(coming, "stop", nil, why)
    Game.log(coming.name .. " does not come (" .. why .. ")")
    coming = nil
end

local function become(alien, ped)
    leave("becomes " .. alien.name)
    worn, owner, Game.owner = alien, ped, ped
    Game.log("becomes " .. alien.name)
    Game.empty_hands(ped)
    local _, why = ask(alien, "start", ped)
    if why then
        leave(why)
        say(alien.name .. ": " .. why)
    end
end

-- Why the player cannot become this alien now, or nil.
local function refusal(alien, ped)
    if not Wheel.playable(alien) then return alien.name .. " is not in the mod yet" end
    if Game.dead(ped) then return "Not now" end
    if Game.riding(ped) or Game.boarding(ped) then return "Get out of the vehicle first" end
    if Game.carried(ped) or worn == nil and Game.hidden(ped) then return "Another mod has the player: switch it off first" end
    if Game.swimming(ped) then return not alien.swims and "Not in the water" or nil end
    if Game.airborne(ped) then return "Not in the air" end
    return nil
end

-- The wheel key: a tap opens and closes, holding it as an alien gives the human back. A human has
-- nothing to hold it for, so the wheel opens at once.
local function wheel_key(dt)
    local tapped = false
    if Keys.pressed.wheel then held = 0 end
    if held ~= nil then
        if worn == nil then
            tapped, held = Keys.pressed.wheel, nil
        elseif not Keys.held("wheel") then
            tapped, held = true, nil
        else
            held = held + dt
            if held >= HOLD_SECONDS then
                held = nil
                call_off("the key was held")
                Wheel.show(false)
                leave("the key was held")
            end
        end
    end
    if tapped then
        Settings.show(false)
        Wheel.show(not Wheel.open)
    end
end

-- The models of the alien the wheel stands on are loaded ahead, and those of the one before let go.
local function look_ahead(dt, at)
    local alien = Wheel.open and Roster[Wheel.at] or nil
    if alien ~= lingered.alien then lingered = { alien = alien, t = 0 } end
    lingered.t = lingered.t + dt
    if wanted ~= nil and wanted ~= alien then
        if wanted ~= worn and wanted ~= coming then ask(wanted, "stop", nil, "not chosen") end
        wanted = nil
    end
    if alien and alien ~= worn and Wheel.playable(alien) and lingered.t >= LINGER_SECONDS then
        wanted = alien
        ask(alien, "want", at)
    end
end

-- Waits for the models of the chosen alien; the player stays what they are until then.
local function wait(ped, at)
    local why = refusal(coming, ped)
    if why == nil then
        ask(coming, "want", at)
        local ready, problem = ask(coming, "ready")
        if ready then
            local alien = coming
            coming = nil
            become(alien, ped)
            return
        end
        why = problem and coming.name .. " cannot come: " .. problem
    end
    if why then
        call_off(why)
        say(why)
    end
end

vise.events.on("vise.mods.restore_all", function() restore_wanted = true end)

vise.on_tick(function(dt)
    if not vise.native.available() then return end
    dt = math.max(0.001, math.min(0.1, dt))
    notice_left = math.max(0, notice_left - dt)

    local problem = Keys.read()
    for _, alien in ipairs(Roster) do ask(alien, "tick", dt) end

    local ped = Game.player()
    if restore_wanted then
        restore_wanted = false
        Wheel.show(false)
        call_off("restore_all")
        leave("restore_all")
    end
    if worn ~= nil and ped ~= owner then leave("the player changed") end
    if worn ~= nil and Game.dead(ped) then leave("dead") end
    if ped == nil then
        call_off("no player")
        return
    end

    if Keys.pressed.settings and (Settings.open or Wheel.open or worn ~= nil) then
        Settings.show(not Settings.open)
        Wheel.show(false)
    end
    Settings.tick(problem)
    wheel_key(dt)
    local chosen = Wheel.tick(dt, worn)
    if chosen ~= nil and chosen ~= worn then
        local why = refusal(chosen, ped)
        if why then
            say(why)
        else
            if chosen ~= coming then call_off("another one was chosen") end
            coming = chosen
            Wheel.show(false)
        end
    elseif chosen ~= nil then
        Wheel.show(false)
    end

    local at = Game.coords(ped)
    if at == nil then return end
    if coming ~= nil then wait(ped, at) end
    look_ahead(dt, at)

    if worn == nil then return end
    local human, why = ask(worn, "update", ped, dt)
    if human == nil then
        local name = worn.name
        leave(why)
        say(name .. ": " .. tostring(why))
        return
    end
    -- Set every frame: the game and other mods may change it back.
    Game.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", ped, human)
    if not Settings.open then ask(worn, "powers", ped, dt, Keys) end
end)

vise.ui.on_hud(function()
    Wheel.hud()
    Settings.hud()
    if notice_left > 0 then
        local w, h = vise.ui.viewport_size()
        local s = h / 1080
        vise.ui.draw_rect(w / 2 - 300 * s, h * 0.50, 600 * s, 38 * s, 0.05, 0.04, 0.07, 0.80, 8 * s)
        Draw.text(w / 2, h * 0.50 + 10 * s, notice, 18 * s, { 1, 0.86, 0.56 }, math.min(1, notice_left * 2), "center")
    end
end)

vise.on_unload(function()
    leave("unload")
    for _, alien in ipairs(Roster) do ask(alien, "unload") end
end)

Game.log("ready, " .. #Roster .. " aliens in the wheel (" .. Keys.name("wheel") .. ")")
