-- The pages behind the Gnome button. They look the same on every PC: "source" is the gnome himself
-- on the host's PC, and the link to him on everyone else's.
local Menu    = require("menu")
local Game    = require("game")
local Planner = require("planner")
local Names   = require("names")

local Pages = {}
local source
local mainPage, containersPage, boxPage, itemsPage, itemPage, rulesPage

local function find(key)
    for _, box in ipairs((source.body() or { boxes = {} }).boxes) do if box.key == key then return box end end
end
local function mark(chosen, label) return (chosen and "> " or "") .. label end

itemPage = function(item, box, back)
    return function()
        local rule = item.rule or ""
        local buttons = {}
        local function choice(label, value, current)
            buttons[#buttons + 1] = { mark(current, label), function()
                source.act("item", item.id, value)
                item.rule = value == "auto" and "" or (box and value == box.key and "box " .. value or value)
                if source.lookAgain then source.lookAgain() end
                Menu.show(back)
            end }
        end
        choice("Automatic", "auto", rule == "")
        if box then choice("Always in here", box.key, rule == "box " .. box.key) end
        choice("Never move", "stay", rule == "stay")
        choice("Things to sell", "sell", rule == "sell")
        return {
            title = item.name, buttons = buttons, back = function() Menu.show(back) end,
            text = function()
                if (item.label or "") ~= "" then return "What should he do with this item? Now: " .. item.label .. "." end
                return "What should he do with this item?"
            end,
        }
    end
end

itemsPage = function(key)
    local page
    page = function()
        local box, items, buttons = find(key), source.items(key), {}
        for _, item in ipairs(items or {}) do
            buttons[#buttons + 1] = { item.name .. ((item.label or "") ~= "" and ": " .. item.label or ""), function() Menu.show(itemPage(item, box, page)) end }
        end
        return {
            title = box and box.name or "Items", buttons = buttons, back = function() Menu.show(boxPage(key)) end,
            text = function()
                if not items then return "Asking the host's gnome..." end
                return #items == 0 and "It's empty." or "Pick an item to give it its own rule."
            end,
        }
    end
    return page
end

boxPage = function(key)
    return function()
        local box, buttons = find(key), {}
        if not box then
            return { title = "Gone", buttons = {}, back = function() Menu.show(containersPage) end, text = function() return "This container isn't there any more." end }
        end
        buttons[1] = { "Items in here", function()
            if source.lookAgain then source.lookAgain() end
            Menu.show(itemsPage(key))
        end }
        local function set(value)
            source.act("box", key, value)
            box.set = value == "auto" and "" or value   -- show it right away
            box.kinds = (value == "auto" or value == "off") and "" or value
        end
        buttons[2] = { mark(box.set == "", "Automatic"), function() set("auto") end }
        local chosen = {}
        for kind in (box.kinds or ""):gmatch("%a+") do chosen[kind] = true end
        for _, kind in ipairs(Planner.TYPES) do
            buttons[#buttons + 1] = { Names.short[kind] .. (chosen[kind] and ": yes" or ": no"), function()
                local kinds = {}
                for _, other in ipairs(Planner.TYPES) do
                    local wanted = chosen[other]
                    if other == kind then wanted = not wanted end
                    if wanted then kinds[#kinds + 1] = other end
                end
                set(#kinds > 0 and table.concat(kinds, "+") or "auto")
            end }
        end
        buttons[#buttons + 1] = { mark(box.set == "off", "Leave alone"), function() set(box.set == "off" and "auto" or "off") end }
        return {
            title = box.name, buttons = buttons, back = function() Menu.show(containersPage) end,
            text = function()
                if box.set == "off" then return "He doesn't touch this container." end
                return box.set == "" and "He decides what goes in here. Pick types to choose yourself." or "Pick everything that goes in here."
            end,
        }
    end
end

containersPage = function()
    local body, buttons, boxes = source.body(), {}, {}
    local spot = Game.playerSpot(Game.player())
    for _, box in ipairs(body and body.boxes or {}) do
        boxes[#boxes + 1] = { box = box, away = spot and Game.meters(spot, { X = box.x, Y = box.y, Z = box.z }) or 0 }
    end
    table.sort(boxes, function(a, b)
        if a.away ~= b.away then return a.away < b.away end
        return a.box.key < b.box.key
    end)
    for _, entry in ipairs(boxes) do
        buttons[#buttons + 1] = { string.format("%s %.0fm: %s", entry.box.name, entry.away, entry.box.label), function() Menu.show(boxPage(entry.box.key)) end }
    end
    return {
        title = "Containers", buttons = buttons, back = function() Menu.show(mainPage) end,
        text = function()
            if #buttons > 0 then return "Closest first. Pick one to choose what goes in it." end
            return body and "He can't find any containers. The host has to be in the bunker for a moment." or "Looking around the bunker..."
        end,
    }
end

rulesPage = function()
    local body, buttons = source.body(), {}
    for _, rule in ipairs(body and body.rules or {}) do
        buttons[#buttons + 1] = { rule.name .. ": " .. rule.label, function() Menu.show(itemPage(rule, nil, rulesPage)) end }
    end
    return {
        title = "Item rules", buttons = buttons, back = function() Menu.show(mainPage) end,
        text = function()
            return #buttons > 0 and "Pick one to change it. Automatic removes the rule."
                or "No rules yet. Open Containers, pick one, then Items in here, to give an item its own rule."
        end,
    }
end

mainPage = function()
    local head, buttons = source.head(), {}
    if head.on ~= nil then
        buttons[1] = { head.on and "Sorting: on" or "Sorting: off", function() source.act("sorting", head.on and "off" or "on") end }
        buttons[2] = { head.walking and "Walking: on" or "Walking: off", function() source.act("walking", head.walking and "off" or "on") end }
        buttons[3] = { "Containers", function() Menu.show(containersPage) end }
        buttons[4] = { "Item rules", function() Menu.show(rulesPage) end }
    end
    return { title = "Gnome", buttons = buttons, text = function() return source.head().text end }
end

function Pages.first(from)
    source = from
    return mainPage
end

return Pages
