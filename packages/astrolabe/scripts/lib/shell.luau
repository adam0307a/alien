-- The shell that closes round the player and flies apart: plates of what the alien is made of, each with
-- something behind it that glows. lib/morph.luau says where they are.
-- Call from vise.on_tick or on_unload only.

local Gait = require("@/gait")
local Morph = require("@/morph")
local Parts = require("@/parts")
local add = Gait.add

local Shell = {}

local COUNT = 24 -- plates; fewer if the game gets slow

-- `kinds`: { { plate model, model that glows behind it }, ... }, taken in turn. `shape`: radius, high (over
-- the ground) and rows for Morph.closed.
function Shell.new(label, note_name, folder, kinds, shape)
    local pieces = {}
    for k = 2, 1, -1 do -- what glows is smaller: first
        for i = 1, COUNT do table.insert(pieces, { model = kinds[(i - 1) % #kinds + 1][k] }) end
    end
    local Set = Parts.new(label, note_name, folder, pieces)
    Set.COUNT = COUNT

    -- Every frame of a change. `frame`: where the soles are and the player's axes, { at, x, y, z };
    -- `eye`: where the picture is taken from.
    function Set.draw(s, frame, eye, dt)
        if not Set.ready(dt) then return end
        local d = Gait.sub(eye, frame.at)
        local seen_from = { Gait.dot(d, frame.x), Gait.dot(d, frame.y), Gait.dot(d, frame.z) }
        local function way(v) return add(add({ frame.x[1] * v[1], frame.x[2] * v[1], frame.x[3] * v[1] }, frame.y, v[2]), frame.z, v[3]) end
        for i = 1, COUNT do
            local q = Morph.plate(s, i, COUNT, shape, seen_from)
            for _, piece in ipairs({ i, COUNT + i }) do
                if q then Set.place(piece, add(frame.at, way(q.at)), way(q.x), way(q.y), way(q.z)) end
                Set.show_piece(piece, q ~= nil)
            end
        end
    end

    return Set
end

return Shell
