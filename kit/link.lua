-- Small text messages between a joined player's game and the host's. Shared by all mods in the pack.
-- They travel in two messages that every Unreal game has, and the game itself ignores ours.
local Link = { mark = "Mod1 " }   -- each mod sets its own, so they don't read each other's messages

local TO_HOST = "/Script/Engine.PlayerController:ServerExecRPC"
local TO_PLAYER = "/Script/Engine.PlayerController:ClientMessage"
local PART_LETTERS, PARTS_PER_TICK, MAX_WAITING = 700, 3, 200
local inbox, outbox, problems = {}, {}, {}

local function valid(object)
    if object == nil then return false end
    local ok, result = pcall(function() return object:IsValid() end)
    return ok and result == true
end

-- Text that is safe inside a list: separators and anything unusual become %XX.
local function pack(text) return (tostring(text):gsub("[^%w _%.%-@+:'()]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function unpack(text) return (text:gsub("%%(%x%x)", function(code) return string.char(tonumber(code, 16)) end)) end

function Link.encode(rows)
    local lines = {}
    for _, row in ipairs(rows) do
        local fields = {}
        for index, field in ipairs(row) do fields[index] = pack(field) end
        lines[#lines + 1] = table.concat(fields, ",")
    end
    return table.concat(lines, ";")
end

function Link.decode(text)
    local rows = {}
    for line in (text .. ";"):gmatch("(.-);") do
        if line ~= "" then
            local row = {}
            for field in (line .. ","):gmatch("(.-),") do row[#row + 1] = unpack(field) end
            rows[#rows + 1] = row
        end
    end
    return rows
end

function Link.checksum(text)
    local value = 5381
    for index = 1, #text do value = (value * 33 + text:byte(index)) & 0xffffffff end
    return string.format("%08x", value)
end

local function listen(path)
    local ok, problem = pcall(RegisterHook, path, function(context, message)
        local read, text = pcall(function() return message:get():ToString() end)
        if not read or type(text) ~= "string" or text:sub(1, #Link.mark) ~= Link.mark or #inbox >= MAX_WAITING then return end
        local got, controller = pcall(function() return context:get() end)
        inbox[#inbox + 1] = { from = got and controller or nil, text = text:sub(#Link.mark + 1) }
    end)
    if not ok then problems[#problems + 1] = tostring(problem) end
end

function Link.start()
    listen(TO_HOST)
    listen(TO_PLAYER)
    return problems[1]
end

function Link.received()
    local messages = inbox
    inbox = {}
    return messages
end

function Link.askHost(controller, text)
    if not valid(controller) then return false end
    -- Only plain characters: a developer build of the game would try to read this as a command.
    if text:find("[^%w _@,%-+%.]") then return false end
    return (pcall(function() controller:ServerExecRPC(Link.mark .. text) end))
end

function Link.answer(controller, text)
    if not valid(controller) then return end
    pcall(function() controller:ClientMessage(Link.mark .. text, FName("Event"), 0) end)
end

-- Longer lists go in parts, a few per tick, so nobody's connection chokes.
function Link.answerParts(controller, name, data)
    if #outbox >= MAX_WAITING then return end
    local parts = math.max(1, math.ceil(#data / PART_LETTERS))
    for index = 1, parts do
        outbox[#outbox + 1] = { controller, string.format("part %s %d %d %s", name, index, parts, data:sub((index - 1) * PART_LETTERS + 1, index * PART_LETTERS)) }
    end
end

function Link.flush()
    for _ = 1, math.min(PARTS_PER_TICK, #outbox) do
        local entry = table.remove(outbox, 1)
        Link.answer(entry[1], entry[2])
    end
end

function Link.forget() inbox, outbox = {}, {} end

return Link
