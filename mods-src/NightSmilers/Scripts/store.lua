-- Remembers the switches of the menu page on this PC.
local Store = {}
local values

local function path()
    local base = os.getenv("LOCALAPPDATA")
    return base and base .. "\\MISERY\\Saved\\NightSmilers.txt" or nil
end
local function load()
    values = {}
    local file = path() and io.open(path(), "r")
    if not file then return end
    for line in file:lines() do
        local name, value = line:match("^(%w+)=([%w %-]+)$")
        if name then values[name] = value end
    end
    file:close()
end
function Store.get(name) if not values then load() end return values[name] end
function Store.set(name, value)
    if not values then load() end
    values[name] = tostring(value)
    local file = path() and io.open(path(), "w")
    if not file then return end
    for key, one in pairs(values) do file:write(key, "=", one, "\n") end
    file:close()
end
return Store
