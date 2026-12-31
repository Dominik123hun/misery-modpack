-- The menu's view of the gnome when he lives on the host's PC, and the host's side of that talk.
local Link  = require("link")
local Brain = require("brain")

local ASK_SECONDS, SILENT_SECONDS, LOOKING_SECONDS = 1.2, 6, 4
local Remote = {}

-- On the host ----------------------------------------------------------------------
local lookedAt = -1000

-- True while a joined player has the Gnome page open.
function Remote.someoneLooks() return os.clock() - lookedAt < LOOKING_SECONDS end

local function bodyRows()
    local body, rows = Brain.body(), {}
    if not body then return nil end
    for _, box in ipairs(body.boxes) do rows[#rows + 1] = { "b", box.key, box.name, box.x, box.y, box.z, box.label, box.set, box.kinds } end
    for _, rule in ipairs(body.rules) do rows[#rows + 1] = { "r", rule.id, rule.name, rule.rule, rule.label } end
    return Link.encode(rows)
end

function Remote.serve()
    for _, message in ipairs(Link.received()) do
        local verb, rest = message.text:match("^(%a+) ?(.*)$")
        if verb == "hi" then
            if not Remote.someoneLooks() then Brain.lookNow() end
            lookedAt = os.clock()
            local head, data = Brain.head(), bodyRows()
            Link.answer(message.from, "head " .. Link.encode({ { head.on and "on" or "off", head.walking and "on" or "off", head.text } }))
            if data then
                local sum = Link.checksum(data)
                if sum ~= rest then Link.answerParts(message.from, "body" .. sum, data) end
            end
        elseif verb == "look" then
            local rows = {}
            for _, item in ipairs(Brain.items(rest)) do rows[#rows + 1] = { item.id, item.name, item.rule, item.label } end
            Link.answerParts(message.from, "items@" .. Link.checksum(rest), Link.encode(rows))
        elseif verb == "do" then
            lookedAt = os.clock()
            local what, first, second = rest:match("^(%a+) (%S+) ?(%S*)$")
            if what then Brain.act(what, first, second) end
        end
    end
    Link.flush()
end

-- On a joined player's PC -------------------------------------------------------------
local controller, head, body, sum, items, parts, askedAt, heardAt, openedAt, changed = nil, nil, nil, "", {}, {}, -1000, nil, nil, false

function Remote.forget()
    controller, head, body, sum, items, parts, askedAt, heardAt, openedAt, changed = nil, nil, nil, "", {}, {}, -1000, nil, nil, false
    lookedAt = -1000
    Link.forget()
end

local function gotPart(name, index, count, data)
    index, count = tonumber(index), tonumber(count)
    if not index or not count or count > 200 or index > count then return end
    local got = parts[name]
    if not got or got.count ~= count then got = { count = count, have = 0 } parts[name] = got end
    if not got[index] then got[index], got.have = data, got.have + 1 end
    if got.have < count then return end
    parts[name] = nil
    local rows = Link.decode(table.concat(got))
    if name:find("^body") then
        body, sum = { boxes = {}, rules = {} }, name:sub(5)
        for _, row in ipairs(rows) do
            if row[1] == "b" then
                body.boxes[#body.boxes + 1] = {
                    key = row[2], name = row[3], x = tonumber(row[4]) or 0, y = tonumber(row[5]) or 0, z = tonumber(row[6]) or 0,
                    label = row[7], set = row[8], kinds = row[9] or "",
                }
            elseif row[1] == "r" then
                body.rules[#body.rules + 1] = { id = row[2], name = row[3], rule = row[4], label = row[5] }
            end
        end
    elseif name:find("^items@") then
        local list = {}
        for _, row in ipairs(rows) do list[#list + 1] = { id = row[1], name = row[2], rule = row[3], label = row[4] } end
        items[name:sub(7)] = list
    end
    changed = true
end

function Remote.tick(owner, isOpen)
    controller = owner
    for _, message in ipairs(Link.received()) do
        local verb, rest = message.text:match("^(%a+) ?(.*)$")
        heardAt = os.clock()
        if verb == "head" then
            local row = Link.decode(rest)[1]
            if row then
                if not head or head.on ~= (row[1] == "on") or head.walking ~= (row[2] == "on") then changed = true end
                head = { on = row[1] == "on", walking = row[2] == "on", text = row[3] or "" }
            end
        elseif verb == "part" then
            local name, index, count, data = rest:match("^(%S+) (%d+) (%d+) (.*)$")
            if name then gotPart(name, index, count, data) end
        end
    end
    if not isOpen then openedAt = nil return end
    local now = os.clock()
    openedAt = openedAt or now
    if now - askedAt >= ASK_SECONDS then
        askedAt = now
        Link.askHost(controller, "hi " .. sum)
    end
end

function Remote.changed()
    local result = changed
    changed = false
    return result
end

function Remote.head()
    local now = os.clock()
    if head and heardAt and now - heardAt < SILENT_SECONDS then return head end
    if openedAt and now - openedAt < SILENT_SECONDS then return { text = "Asking the host's gnome..." } end
    return { text = "No answer from the host's gnome. The host needs this mod too, version 0.6.0 or newer." }
end
function Remote.body() return body end
function Remote.items(key)
    local list = items[Link.checksum(key)]
    if not list then Link.askHost(controller, "look " .. key) end
    return list
end
function Remote.act(verb, first, second)
    Link.askHost(controller, "do " .. verb .. " " .. first .. (second and " " .. second or ""))
    if verb == "item" then items = {} end
    askedAt = os.clock() - ASK_SECONDS + 0.3   -- look at the result right away
end
function Remote.lookAgain() items = {} end

return Remote
