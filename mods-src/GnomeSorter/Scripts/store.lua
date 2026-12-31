-- Remembers your choices in a small text file, separately for each save.
-- kinds: "box" (what goes in a container), "item" (rule for one item), "seen" (known containers), "opt" (switches)
local Store = {}
local slot, values

-- Choices saved by versions before 0.6, when food included drinks and weapons included magazines.
local OLD = { food = "food+drinks+plants", weapons = "weapons+magazines" }

local function path()
    return (os.getenv("LOCALAPPDATA") or ".") .. "\\MISERY\\Saved\\GnomeSorter." .. slot .. ".txt"
end

local function save()
    local lines = {}
    for name, value in pairs(values) do lines[#lines + 1] = name .. "=" .. value end
    table.sort(lines)
    local file = io.open(path(), "w")
    if not file then return false end
    file:write(table.concat(lines, "\n"), "\n")
    file:close()
    return true
end

function Store.open(name)
    name = name:gsub("[^%w_%-]", "_")
    if slot == name then return end
    slot, values = name, {}
    local file = io.open(path(), "r")
    if not file then return end
    for line in file:lines() do
        local key, value = line:match("^([^=]+)=(.-)%s*$")
        if key and value ~= "" then
            if not key:find("^%l+:") then key, value = "box:" .. key, OLD[value] or value end
            values[key] = value
        end
    end
    file:close()
end

function Store.get(kind, key) return values and values[kind .. ":" .. key] end

function Store.set(kind, key, value)
    if not values then return false end
    if values[kind .. ":" .. key] == value then return true end
    values[kind .. ":" .. key] = value
    return save()
end

function Store.all(kind)   -- a copy: { key = value }
    local list, prefix = {}, kind .. ":"
    for name, value in pairs(values or {}) do
        if name:sub(1, #prefix) == prefix then list[name:sub(#prefix + 1)] = value end
    end
    return list
end

function Store.addSeen(keys)
    local changed = false
    for _, key in ipairs(keys) do
        if not values["seen:" .. key] then values["seen:" .. key], changed = "1", true end
    end
    if changed then save() end
end

-- A container now stands somewhere else: move its choice and the item rules that point to it.
function Store.moveBox(old, new)
    values["box:" .. new], values["box:" .. old] = values["box:" .. old], nil
    values["seen:" .. new], values["seen:" .. old] = "1", nil
    for name, value in pairs(values) do
        if name:find("^item:") and value == "box " .. old then values[name] = "box " .. new end
    end
    return save()
end

return Store
