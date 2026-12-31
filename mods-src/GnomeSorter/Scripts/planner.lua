-- Decides which item goes where. Plain Lua: touches nothing in the game.
local Planner = {}

Planner.TYPES = { "food", "drinks", "plants", "ammo", "weapons", "magazines", "gear", "tools", "medical", "resources", "sell", "building", "artifacts" }

local TYPE_BY_PREFIX = {
    Weapon = "weapons", Magazine = "magazines", Attachment = "magazines",
    Ammo = "ammo", Equipment = "gear", Holdable = "tools", Consumable = "medical",
    Food = "food", Drink = "drinks", Plant = "plants",
    Resource = "resources", BuildPart = "building", Artifact = "artifacts",
}

function Planner.typeOf(id)
    return TYPE_BY_PREFIX[id:match("^([^_]+)_") or ""]   -- nil = unknown, only moved by a rule
end

local function flat(text) return (text:lower():gsub("[%s_%-]", "")) end

function Planner.hasWord(text, words)
    text = flat(text)
    for _, word in ipairs(words) do
        if text:find(flat(word), 1, true) then return true end
    end
    return false
end

-- How sure we are that a container is meant for something. Items only ever move upwards.
local BY_CONTENTS, BY_NAME, BY_PLAYER, BY_ITEM_RULE = 1, 2, 3, 4

-- container.set: what a player chose in the menu ("food+drinks", "off" or nil)
function Planner.job(container, config, typeOf)
    typeOf = typeOf or Planner.typeOf
    if container.set == "off" then return { types = {}, rank = 0, off = true, label = "leave alone", why = "set by you" } end
    if container.set then
        local chosen = {}
        for kind in container.set:gmatch("%a+") do chosen[kind] = true end
        return { types = chosen, rank = BY_PLAYER, label = container.set, why = "set by you" }
    end
    local types, names = {}, {}
    for _, kind in ipairs(Planner.TYPES) do
        if config.JOBS[kind] and Planner.hasWord(container.name .. " " .. container.class, config.JOBS[kind]) then
            types[kind] = true
            names[#names + 1] = kind
        end
    end
    if #names > 0 then return { types = types, rank = BY_NAME, label = table.concat(names, " and "), why = "by its name" } end
    -- Otherwise: the type that fills at least half of its used space.
    local space, total, best = {}, 0, nil
    for _, item in ipairs(container.items or {}) do
        local size, kind = item.w * item.h, typeOf(item.id)
        total = total + size
        if kind then
            space[kind] = (space[kind] or 0) + size
            if not best or space[kind] > space[best] then best = kind end
        end
    end
    if best and space[best] * 2 >= total then return { types = { [best] = true }, rank = BY_CONTENTS, label = best, why = "by what's inside" } end
    if container.adopted then return { types = { [container.adopted] = true }, rank = BY_CONTENTS, label = container.adopted, why = "his pick" } end
    return { types = {}, rank = 0, label = "anything", why = "no job yet" }
end

-- Types that have no container at all get one: the undecided container that holds most of
-- that type, or else an empty one. picks remembers the choice, so he doesn't change his mind.
local function adopt(containers, used, config, picks, typeOf)
    local totals, homes = {}, {}
    for _, container in ipairs(containers) do
        for kind in pairs(container.job.types) do homes[kind] = true end
        if not container.job.off then
            for kind, size in pairs(used[container]) do totals[kind] = (totals[kind] or 0) + size end
        end
    end
    local order = {}
    for index, kind in ipairs(Planner.TYPES) do
        if totals[kind] and not homes[kind] then order[#order + 1] = { kind = kind, size = totals[kind], index = index } end
    end
    table.sort(order, function(a, b) if a.size ~= b.size then return a.size > b.size end return a.index < b.index end)
    for _, wanted in ipairs(order) do
        local best, most
        for _, container in ipairs(containers) do
            if container.job.rank == 0 and not container.job.off then
                local size = used[container][wanted.kind] or (#container.items == 0 and 0) or nil
                if size and (not most or size > most) then best, most = container, size end
            end
        end
        if best then
            best.adopted, picks[best.key] = wanted.kind, wanted.kind
            best.job = Planner.job(best, config, typeOf)
        end
    end
end

local function freeCells(container, root, width, height)
    local grid = container.grid
    local column, row = root % grid.columns, root // grid.columns
    if column + width > grid.columns then return nil end
    local cells = {}
    for dy = 0, height - 1 do
        for dx = 0, width - 1 do
            local index = (row + dy) * grid.columns + column + dx
            if index >= grid.size or grid.blocked[index] or container.occupied[index]
                or grid.region[index] ~= grid.region[root] then return nil end
            cells[#cells + 1] = index
        end
    end
    return cells
end

local function findSpot(container, item)
    for root = 0, container.grid.size - 1 do
        for _, rotated in ipairs({ item.rotated, not item.rotated }) do
            local width, height = item.w, item.h
            if rotated then width, height = height, width end
            local cells = freeCells(container, root, width, height)
            if cells then return root, rotated, cells end
        end
    end
end

-- containers: { name, class, set, inventory, grid, items, occupied }
-- options: config, picks, itemName(id), typeOf(id), maxStack(id), keep(id), refused(id, container),
--          home(id) -> key of the container this item always goes to, or nil
-- returns the steps, and per type how many items have no container ("none") or no room ("full")
function Planner.plan(containers, options)
    local config, typeOf, used = options.config, options.typeOf, {}
    for _, container in ipairs(containers) do
        container.adopted = options.picks[container.key]
        container.job = Planner.job(container, config, typeOf)
        used[container] = {}
        for _, item in ipairs(container.items) do
            local kind = typeOf(item.id)
            item.planned = item.amount
            if kind then used[container][kind] = (used[container][kind] or 0) + item.w * item.h end
        end
    end

    adopt(containers, used, config, options.picks, typeOf)

    -- An item can have its own container: chosen in the menu, or named in config.lua.
    local function itemRule(id)
        local key = options.home(id)
        if key then return { key = key } end
        for word, target in pairs(config.ITEMS) do
            if Planner.hasWord(id .. " " .. options.itemName(id), { word }) then return { word = target } end
        end
    end
    local function rankOf(container, kind, rule)
        if container.job.off then return 0 end
        if rule and (rule.key == container.key or (rule.word and Planner.hasWord(container.name .. " " .. container.class, { rule.word }))) then return BY_ITEM_RULE end
        return kind and container.job.types[kind] and container.job.rank or 0
    end

    local steps, stuck = {}, { none = {}, full = {} }
    local function tryMove(source, item, targets)
        local step
        for _, target in ipairs(targets) do       -- first top up a stack with room for the whole pile
            for _, stack in ipairs(target.items) do
                if not step and stack ~= item and stack.id == item.id and not stack.leaving
                    and stack.amount + item.amount <= options.maxStack(item.id) then
                    step = { kind = "stack", to = target, toRoot = stack.root, rotated = stack.rotated }
                    stack.amount = stack.amount + item.amount
                end
            end
        end
        for _, target in ipairs(step and {} or targets) do   -- otherwise an empty spot it fits in
            local root, rotated, cells = findSpot(target, item)
            if root then
                step = { kind = "place", to = target, toRoot = root, rotated = rotated, cells = cells }
                for _, index in ipairs(cells) do target.occupied[index] = true end
                break
            end
        end
        if not step then return false end
        step.from, step.fromRoot, step.id, step.amount = source, item.root, item.id, item.planned
        item.leaving = true
        steps[#steps + 1] = step
        return true
    end

    for _, source in ipairs(containers) do
        for _, item in ipairs(source.job.off and {} or source.items) do
            local kind, rule = typeOf(item.id), itemRule(item.id)
            if (kind or rule) and not options.keep(item.id) and item.amount == item.planned then
                local now, moved, better = rankOf(source, kind, rule), false, false
                for rank = BY_ITEM_RULE, now + 1, -1 do
                    local targets = {}
                    for _, target in ipairs(containers) do
                        if target ~= source and rankOf(target, kind, rule) == rank then
                            better = true
                            if not options.refused(item.id, target) then targets[#targets + 1] = target end
                        end
                    end
                    local order = {}
                    for index, target in ipairs(targets) do order[target] = index end
                    table.sort(targets, function(a, b)   -- fill the one that already holds most of this type
                        local first, second = used[a][kind] or 0, used[b][kind] or 0
                        if first ~= second then return first > second end
                        return order[a] < order[b]
                    end)
                    if tryMove(source, item, targets) then moved = true break end
                end
                if not moved and now == 0 and kind then
                    local list = better and stuck.full or stuck.none
                    list[kind] = (list[kind] or 0) + 1
                end
            end
        end
    end
    return steps, stuck
end

return Planner
