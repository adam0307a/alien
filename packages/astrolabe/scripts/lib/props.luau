-- A stock of objects for the powers of an alien: flames, balls, walls. They wait out of sight until one is taken.
-- Call from vise.on_tick or on_unload only.

local Parts = require("@/parts")

local Props = {}

-- `groups`: { { name, models = { ... }, count }, ... }, small models first; the models are taken in turn.
function Props.new(label, note_name, folder, groups)
    local pieces, free, group = {}, {}, {} -- group: piece number -> name
    for _, g in ipairs(groups) do
        for i = 1, g.count do
            table.insert(pieces, { model = g.models[(i - 1) % #g.models + 1] })
            group[#pieces] = g.name
        end
    end
    local Set = Parts.new(label, note_name, folder, pieces)

    -- Everything back into the stock.
    function Set.empty()
        free = {}
        for piece, name in ipairs(group) do
            free[name] = free[name] or {}
            table.insert(free[name], 1, piece)
            Set.show_piece(piece, false)
        end
    end
    Set.empty()

    -- The number of one that nobody uses, or nil.
    function Set.take(name)
        if Set.stage() ~= "ready" then return nil end
        return table.remove(free[name])
    end

    function Set.give(piece)
        if piece == nil then return end
        Set.show_piece(piece, false)
        table.insert(free[group[piece]], piece)
    end

    -- Puts it somewhere, in sight.
    function Set.put(piece, at, x, y, z)
        if piece == nil then return end
        Set.place(piece, at, x, y, z)
        Set.show_piece(piece, true)
    end

    return Set
end

return Props
