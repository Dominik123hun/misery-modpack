-- How far this save is: 0 when it is new, 1 after many bombs. Every mod of the pack uses this, so
-- nothing strong shows up at the start and the game keeps its own pace.
local Misery = require("misery")
local Progress = { FULL = 15 }   -- bombs survived until everything is at full strength

function Progress.bombs()
    local manager = Misery.first("BP_GlobalManager_C")
    local count = Misery.valid(manager) and Misery.try(function() return manager.EmissionsCount + 0 end)
    return type(count) == "number" and math.max(0, count) or 0
end
function Progress.level() return math.min(1, Progress.bombs() / Progress.FULL) end
-- A value that grows from the first night to full strength: Progress.grow(2, 8)
function Progress.grow(first, full) return first + (full - first) * Progress.level() end

return Progress
