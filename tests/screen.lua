-- Writes down what the mod draws on the screen, for tests/screen.py.
--
--     nvim -l tests/screen.lua out.json

local H = dofile("tests/harness.lua")
local out = {}
local function take(name, g) table.insert(out, { name = name, calls = vim.deepcopy(g.drawn) }) end

local g = H.start()
vise.ui.viewport_size = function() return 1920, 1080 end
g.press("T")
g.run(1)
for _, alien in ipairs(require("@/roster")) do
    take("wheel_" .. alien.id, g)
    g.press("RIGHT")
    g.run(1)
end
g.press("ENTER")
g.run(0.2)
take("wheel_enter", g)
g.press("Y")
g.run(0.1)
take("settings", g)
for _ = 1, 4 do g.press("DOWN") end
g.press("ENTER")
g.run(0.1)
g.press("F3")
g.run(0.1)
take("settings_key", g)

for _, energy in ipairs({ false, true }) do
    g = H.start({ models = true, bones = "fine", stored = { settings = { morph = "Off", energy = energy } } })
    g.press("T")
    g.press("ENTER")
    g.run(4)
    if energy then g.press("G") g.run(2) end
    take(energy and "powers_energy" or "powers", g)
end
local file = assert(io.open(arg[1], "w"))
file:write(vim.json.encode(out))
file:close()
