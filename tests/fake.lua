-- An alien made up for the tests: a costume whose models exist only in the fake game. It shows that
-- main.luau can do everything with nothing but what lib/roster.luau asks for.
--
--     local g = start({ models = true, bones = "fine", before = fake.into("korzan") })

local Fake = {}

local PARTS = { "head", "chest", "hips", "armL", "armR", "foreL", "foreR", "handL", "handR", "thighL", "thighR", "calfL", "calfR", "footL", "footR" }
Fake.PIECES = #PARTS

-- `more`: changes the alien afterwards. The calls it got are in Fake.calls: name -> { arguments, ... }.
function Fake.into(id, more)
    return function(roster)
        Fake.calls = Fake.calls or {}
        local alien
        for _, a in ipairs(roster) do if a.id == id then alien = a end end
        alien.shell, alien.pose, alien.size, alien.enter, alien.camera, alien.hud = nil, nil, nil, nil, nil, nil
        local spec = {}
        for _, part in ipairs(PARTS) do table.insert(spec, { model = "fake_" .. id .. "_" .. part, part = part }) end
        local body = require("@/costume").new(alien.name, alien.name .. ", build 1", "fake", spec, 1.3)
        local calls = {}
        Fake.calls[id] = calls
        local function noted(name, f)
            calls[name] = {}
            alien[name] = function(...)
                table.insert(calls[name], { ... })
                return f(...)
            end
        end
        noted("want", function(at) body.want(at) end)
        noted("ready", function()
            if body.stage() == "failed" then return false, body.problem end
            return body.stage() == "ready"
        end)
        noted("start", function() body.start() end)
        noted("update", function(ped, dt) return body.update(ped, dt) end)
        noted("powers", function() end)
        noted("stop", function() body.remove() body.retry() end)
        noted("tick", function(dt) body.tick(dt) end)
        noted("unload", function() body.unload() end)
        if more then more(alien) end
    end
end

return Fake
