-- The part that runs on the host: looks around, decides, moves items, and answers the menu.
local Config  = require("config")
local Planner = require("planner")
local Store   = require("store")
local Game    = require("game")
local Walker  = require("walker")
local Names   = require("names")
local VERSION = require("version")

local CONFIRM_SECONDS, MAX_REFUSALS, MAX_STRIKES = 2, 3, 3
local SETTLE_SECONDS, REFUSED_SECONDS, TROUBLE_SECONDS, GNOME_SECONDS = 15, 300, 60, 300
local TRIP_ITEM_SECONDS, NEW_BOX_SECONDS = 0.35, 60

local Brain = {}
local on, walking = Config.ALWAYS_ON, true
local world, settled               -- which player and save, and when the bunker has finished loading
local scan, job, seen              -- the look around in progress, the moves in progress, the last finished look
local gnomes, search, searchedAt = { walkers = {}, things = {} }, nil, -1000
local nextRound, strikes, refusals, refused, picks = 0, 0, 0, {}, {}
local spots, missing, fresh = {}, {}, {}   -- for recognizing moved containers
local lastSaid, lastMove, problem, reportWanted, changed

local function say(text, ...) print("[GnomeSorter] " .. string.format(text, ...) .. "\n") end
local function tell(text, ...)   -- log and screen
    say(text, ...)
    if Config.SHOW_NOTES then Game.note(Game.player(), "Gnome: " .. string.format(text, ...)) end
end
Brain.tell = tell
local function sayOnce(text)
    if lastSaid ~= text then lastSaid = text tell("%s", text) end
end

local function rest(seconds) scan, job, nextRound = nil, nil, os.clock() + seconds end

function Brain.trouble(text, ...)
    strikes = strikes + 1
    problem = string.format(text, ...)
    tell("%s", problem)
    if strikes >= MAX_STRIKES then
        on = false
        tell("stopped after %d problems. Press Esc, then Gnome, to start him again", strikes)
    end
    rest(TROUBLE_SECONDS)
    changed = true
end
local trouble = Brain.trouble

-- True once after something the menu shows has changed.
function Brain.changed()
    local result = changed
    changed = false
    return result
end

local function list(types, words, counts)
    local names = {}
    for _, kind in ipairs(Planner.TYPES) do
        if types[kind] then names[#names + 1] = counts and string.format("%s (%d)", words[kind], types[kind]) or words[kind] end
    end
    return table.concat(names, ", ")
end

local function jobText(info, words)
    if info.off then return "Leave alone" end
    local text = list(info.types, words)
    return text ~= "" and text or "Anything"
end

-- Item rules: "stay" = never move, "sell" = counts as a thing to sell, "box <key>" = always in that container
local function typeOf(id)
    if Store.get("item", id) == "sell" then return "sell" end
    return Game.typeOf(id)
end

local function plan(look)
    local now = os.clock()
    look.steps, look.stuck = Planner.plan(look.boxes, {
        config = Config, picks = picks, itemName = Game.itemName, maxStack = Game.maxStack, typeOf = typeOf,
        keep = function(id) return Store.get("item", id) == "stay" or Game.isGnomeItem(id, Config) end,
        home = function(id) return (Store.get("item", id) or ""):match("^box (.+)$") end,
        refused = function(id, box) return (refused[id .. ">" .. box.key] or 0) > now end,
    })
    -- Same trip together: everything from one container to another goes in one walk.
    local order, count = {}, 0
    for index, step in ipairs(look.steps) do
        local trip = step.from.key .. ">" .. step.to.key
        if not order[trip] then count = count + 1 order[trip] = count end
        step.trip, step.sort = trip, order[trip] * 100000 + index
    end
    table.sort(look.steps, function(a, b) return a.sort < b.sort end)
end

local function gnomeText()
    if Walker.gnome() then
        if not walking then return "Gnome: seen." end
        if not Game.gnomeIsFree(Walker.gnome(), gnomes.things) then return "Gnome: busy at his wheel, so things move by themselves." end
        if Walker.resting() then return "Gnome: he can't get to the containers, so things move by themselves." end
        return "Gnome: free to walk."
    end
    if gnomes.things[1] or (seen and seen.gnomes[1]) then return "Gnome: seen." end
    return "Gnome: not seen, sorting works anyway."
end

local function report(look)
    say("---- report, version %s ----", VERSION)
    say("area: %s, containers: %d, unreadable: %d, too far away: %d", look.area, #look.boxes, look.unreadable, look.away)
    say("%s", gnomeText())
    for _, gnome in ipairs(gnomes.walkers) do say("  can walk: %s", gnome.class) end
    for _, thing in ipairs(gnomes.things) do say("  thing: %s", thing.class) end
    for _, box in ipairs(look.boxes) do
        say("  %s (%s), %.0f m: %d items, for %s, %s", box.name, box.class, box.distance, #box.items, box.job.label, box.job.why)
    end
    for _, step in ipairs(look.steps) do say("  move %dx %s: %s -> %s", step.amount, Game.itemName(step.id), step.from.name, step.to.name) end
    say("no container for: %s. No room for: %s", list(look.stuck.none, Names.long, true), list(look.stuck.full, Names.long, true))
end

-- Moved containers -----------------------------------------------------------------
-- A container is known by its kind and place. When one with a choice is gone and a new one of
-- the same kind stands somewhere else, it is the same container.
local function placeOf(key) return key:match("^(.-)@(%-?%d+),(%-?%d+),(%-?%d+)$") end

local function rename(box, old)
    if not Store.moveBox(old, box.key) then return end
    picks[box.key], picks[old] = picks[old], nil
    missing[old], fresh[box.key] = nil, nil
    box.set = Store.get("box", box.key)
    if box.set then
        tell("remembered %s: %s", box.name, jobText(Planner.job(box, Config, typeOf), Names.long))
    else
        say("remembered the item rules of %s", box.name)
    end
end

local function followMoved(look)
    local now, known, present = os.clock(), Store.all("seen"), {}
    for _, box in ipairs(look.boxes) do present[box.key] = box end
    -- Pushed or carried without being taken apart: still the same object.
    for _, box in ipairs(look.boxes) do
        local old = spots[box.owner]
        if old and old ~= box.key and not present[old] and placeOf(old) == box.class and (Store.get("box", old) or known[old]) and not Store.get("box", box.key) then
            rename(box, old)
        end
        spots[box.owner] = box.key
    end
    if not look.inside or #look.boxes == 0 then return end   -- far away, part of the bunker may not be loaded

    local wanted = Store.all("box")
    for _, rule in pairs(Store.all("item")) do
        local key = rule:match("^box (.+)$")
        if key then wanted[key] = wanted[key] or true end
    end
    for key in pairs(wanted) do missing[key] = not present[key] and (missing[key] or 0) + 1 or nil end
    for key in pairs(missing) do if not wanted[key] then missing[key] = nil end end

    if next(known) == nil then   -- first time in this save: everything is new, nothing has moved
        local keys = {}
        for key in pairs(present) do keys[#keys + 1] = key end
        return Store.addSeen(keys)
    end
    local settledKeys = {}
    for key, box in pairs(present) do
        if not known[key] and not wanted[key] then
            fresh[key] = fresh[key] or now
            local best, distance
            local _, x, y, z = placeOf(key)
            for old, times in pairs(missing) do
                local class, ox, oy, oz = placeOf(old)
                if times >= 2 and class == box.class and x then
                    local away = (x - ox) ^ 2 + (y - oy) ^ 2 + (z - oz) ^ 2
                    if not distance or away < distance then best, distance = old, away end
                end
            end
            if best then
                rename(box, best)
            elseif now - fresh[key] > NEW_BOX_SECONDS then
                fresh[key], settledKeys[#settledKeys + 1] = nil, key
            end
        elseif not known[key] then
            settledKeys[#settledKeys + 1] = key
        end
    end
    if #settledKeys > 0 then Store.addSeen(settledKeys) end
end

-- Moving ---------------------------------------------------------------------------
local function nextStep(now, quick)
    job.index, job.sentAt, job.before = job.index + 1, nil, nil
    job.nextAt = now + (quick and TRIP_ITEM_SECONDS or Config.SECONDS_PER_ITEM)
end

local function stillThere(step)
    local source, target = Game.itemAt(step.from.inventory, step.fromRoot), Game.itemAt(step.to.inventory, step.toRoot)
    if not source or source.id ~= step.id or source.amount ~= step.amount then return false end
    if step.kind == "place" then return Game.cellsFree(step.to.inventory, step.cells) end
    return target and target.id == step.id and target.amount + source.amount <= Game.maxStack(step.id)
end

-- True when he is where he should be, or when nobody walks.
local function walkFor(step, player)
    if job.trip == step.trip then return true end
    if not job.leg then
        if not walking or not Walker.ready(player, gnomes.things) then job.trip = step.trip return true end
        job.leg = "fetch"
        Walker.go(step.from.spot)
        return false
    end
    local where = Walker.poll()
    if where == "walking" then return false end
    if where == "there" and job.leg == "fetch" then
        job.leg, job.walked = "bring", true
        Walker.go(step.to.spot)
        return false
    end
    job.leg, job.trip, job.walked = nil, step.trip, job.walked or where == "there"
    return true
end

local function work(player, waiting)
    local step, now = job.steps[job.index], os.clock()
    if not step then
        if job.walked then Walker.goHome() end
        if job.moved > 0 then
            strikes, problem = 0, nil
            tell("put away %d %s", job.moved, job.moved == 1 and "thing" or "things")
        end
        changed = true
        -- After real work, look again right away: one move can make room for the next.
        return rest(job.moved > 0 and 1 or Config.REST_SECONDS)
    end
    local from, to = step.from.inventory, step.to.inventory
    if not Game.valid(from) or not Game.valid(to) then job.leg = nil return nextStep(now, true) end

    if not job.sentAt then
        if now < job.nextAt or waiting or Game.inventoryOpen(player) or Game.paused(player) then return end
        -- Look again right before moving: someone may have touched something since he planned this.
        if not job.leg and not stillThere(step) then return nextStep(now, true) end
        if not walkFor(step, player) then return end
        if not stillThere(step) then return nextStep(now, true) end
        job.before = Game.count(from, step.id) + Game.count(to, step.id)
        job.sentAt = now
        return Game.move(player, step)
    end

    -- Check that it really arrived before touching the next item.
    local source, target = Game.itemAt(from, step.fromRoot), Game.itemAt(to, step.toRoot)
    local total = Game.count(from, step.id) + Game.count(to, step.id)
    local left = not (source and source.id == step.id)
    if left and target and target.id == step.id and total == job.before then
        job.moved, refusals = job.moved + 1, 0
        lastMove = string.format("%s to %s", Game.itemName(step.id), step.to.name)
        say("%dx %s: %s -> %s", step.amount, Game.itemName(step.id), step.from.name, step.to.name)
        return nextStep(now, job.walked)
    end
    if now - job.sentAt < CONFIRM_SECONDS or Game.paused(player) then return end
    if total ~= job.before then
        return trouble("the amount of %s changed during a move. Check %s and %s", Game.itemName(step.id), step.from.name, step.to.name)
    end
    refused[step.id .. ">" .. step.to.key] = now + REFUSED_SECONDS
    say("the game refused %s -> %s, trying again later", Game.itemName(step.id), step.to.name)
    refusals = refusals + 1
    if refusals % MAX_REFUSALS == 0 then return trouble("the game refused %d moves in a row, taking a break", MAX_REFUSALS) end
    nextStep(now)
end

-- Every tick -------------------------------------------------------------------------
local function lookForGnome(player, now)
    if search then
        if not search.step() then return end
        gnomes, search, searchedAt = { walkers = search.walkers, things = search.things }, nil, now
        local free
        for _, gnome in ipairs(gnomes.walkers) do
            if not free and Game.gnomeIsFree(gnome, gnomes.things) then free = gnome end
        end
        Walker.set(free or gnomes.walkers[1])
        changed = true
    elseif now - searchedAt > GNOME_SECONDS or (Walker.gnome() == nil and gnomes.walkers[1] and now - searchedAt > 30) then
        search = Game.newGnomeSearch(player, Config)
    end
end

function Brain.forget()
    world, seen, search = nil, nil, nil
    gnomes, searchedAt = { walkers = {}, things = {} }, -1000
    Walker.set(nil)
    rest(0)
end

-- waiting: someone has the Gnome page open, so nothing moves
function Brain.tick(player, save, waiting)
    local now = os.clock()
    local current = player:GetAddress() .. ":" .. save
    if world ~= current then
        Brain.forget()
        world = current
        lastSaid, lastMove, problem, strikes, refusals, refused, picks = nil, nil, nil, 0, 0, {}, {}
        spots, missing, fresh = {}, {}, {}
        reportWanted, settled = true, now + SETTLE_SECONDS   -- let the bunker finish loading
        Store.open(save)
        walking = Config.WALKING
        if Store.get("opt", "walking") then walking = Store.get("opt", "walking") == "on" end
        rest(SETTLE_SECONDS)
        tell("version %s is here. Press Esc, then Gnome", VERSION)
    end

    if job then return work(player, waiting) end
    if scan then
        if not scan.step() then return end
        local look = scan
        scan = nil
        if look.failed then return rest(3) end   -- you are respawning
        if now >= settled then followMoved(look) end
        plan(look)
        seen, changed = look, true
        if reportWanted then
            reportWanted = false
            report(look)
        end
        if waiting or now < settled then return rest(3) end   -- someone may be changing something
        if not on or #look.steps == 0 then return rest(Config.REST_SECONDS) end
        sayOnce("on duty")
        job = { steps = look.steps, index = 1, moved = 0, nextAt = 0 }
    elseif (on or waiting) and now >= nextRound then
        scan = Game.newScan(player, Config)
    else
        lookForGnome(player, now)
    end
end

-- For the menu -------------------------------------------------------------------------
local function statusText()
    local lines = {}
    if not on then
        lines[1] = "He's taking a break."
    elseif problem then
        lines[1] = "Problem: " .. problem .. "."
    elseif job then
        lines[1] = string.format("Sorting: %d of %d. He waits while this page is open.", math.min(job.index, #job.steps), #job.steps)
    elseif not seen then
        lines[1] = "Looking around the bunker..."
    elseif #seen.boxes == 0 then
        lines[1] = "He can't find any containers. The host has to be in the bunker for a moment."
    elseif #seen.steps > 0 then
        lines[1] = string.format("%d things to move. He starts when you close this page.", #seen.steps)
    elseif next(seen.stuck.none) or next(seen.stuck.full) then
        lines[1] = "He moved what he could."
    else
        lines[1] = "Everything is in its place."
    end
    if seen then
        lines[#lines + 1] = string.format("%d containers. %s", #seen.boxes, gnomeText())
        if next(seen.stuck.none) then lines[#lines + 1] = "No container for: " .. list(seen.stuck.none, Names.long, true) .. ". Pick one under Containers." end
        if next(seen.stuck.full) then lines[#lines + 1] = "No room left for: " .. list(seen.stuck.full, Names.long, true) .. "." end
        if seen.unreadable > 0 then lines[#lines + 1] = string.format("%d containers can't be read.", seen.unreadable) end
    end
    if lastMove then lines[#lines + 1] = "Last: " .. lastMove .. "." end
    lines[#lines + 1] = "Version " .. VERSION .. "."
    return table.concat(lines, "\n")
end

local function boxNamed(key)
    for _, box in ipairs(seen and seen.boxes or {}) do if box.key == key then return box end end
end

local function ruleText(rule)
    if rule == "stay" then return "Never move" end
    if rule == "sell" then return "To sell" end
    local key = (rule or ""):match("^box (.+)$")
    if not key then return "" end
    local box = boxNamed(key)
    return box and box.name or "a container that's gone"
end

-- What the main page shows. Cheap to call.
function Brain.head() return { on = on, walking = walking, text = statusText() } end

-- What the Containers and Item rules pages show; nil until he has looked around.
function Brain.body()
    if not seen then return nil end
    local body = { boxes = {}, rules = {} }
    for _, box in ipairs(seen.boxes) do
        local kinds = {}
        for _, kind in ipairs(Planner.TYPES) do if box.job.types[kind] then kinds[#kinds + 1] = kind end end
        body.boxes[#body.boxes + 1] = {
            key = box.key, name = box.name, x = math.floor(box.spot.X), y = math.floor(box.spot.Y), z = math.floor(box.spot.Z),
            label = jobText(box.job, Names.short), set = box.set or "", kinds = table.concat(kinds, "+"),
        }
    end
    for id, rule in pairs(Store.all("item")) do
        body.rules[#body.rules + 1] = { id = id, name = Game.itemName(id), rule = rule, label = ruleText(rule) }
    end
    table.sort(body.rules, function(a, b) return a.name < b.name end)
    return body
end

-- What is in one container, each item once.
function Brain.items(key)
    local box, items, known = boxNamed(key), {}, {}
    for _, item in ipairs(box and box.items or {}) do
        if not known[item.id] and not Game.isGnomeItem(item.id, Config) then
            known[item.id] = true
            local rule = Store.get("item", item.id) or ""
            items[#items + 1] = { id = item.id, name = Game.itemName(item.id), rule = rule, label = ruleText(rule) }
        end
    end
    table.sort(items, function(a, b) return a.name < b.name end)
    return items
end

local KINDS = {}
for _, kind in ipairs(Planner.TYPES) do KINDS[kind] = true end

-- Something a player did in the menu. Everything is checked, because it can come from another PC.
function Brain.act(verb, first, second)
    if not world then return end
    local saved = true
    if verb == "sorting" then
        on, strikes, refusals, refused, problem, lastSaid = first == "on", 0, 0, {}, nil, nil
    elseif verb == "walking" then
        walking = first == "on"
        saved = Store.set("opt", "walking", walking and "on" or "off")
        if walking then Walker.set(nil) searchedAt = -1000 end
    elseif verb == "box" then
        local box = boxNamed(first)
        if not box then return end
        local value
        if second == "off" then
            value = "off"
        elseif second ~= "auto" then
            local kinds = {}
            for kind in (second or ""):gmatch("%a+") do if KINDS[kind] then kinds[#kinds + 1] = kind end end
            if #kinds > 0 then value = table.concat(kinds, "+") end
        end
        saved = Store.set("box", box.key, value)
        box.set, picks[box.key] = value, nil
        box.job = Planner.job(box, Config, typeOf)
    elseif verb == "item" then
        if not (first or ""):match("^[%w_]+$") then return end
        local value
        if second == "stay" or second == "sell" then
            value = second
        elseif second ~= "auto" then
            if not boxNamed(second) then return end
            value = "box " .. second
        end
        saved = Store.set("item", first, value)
    else
        return
    end
    if not saved then tell("could not save your choice") end
    changed = true
    rest(0)   -- plan again with the new choice
end

-- Fresh numbers when somebody opens the menu.
function Brain.lookNow()
    if not job and not scan then rest(0) end
    reportWanted = true
end

return Brain
