-- Hurts a player, the way the engine does it. If the game ignores that, his health goes down directly.
local Misery = require("misery")
local valid, try = Misery.valid, Misery.try

local Harm = { busy = false, how = nil }
local places, checks, ignoredHits = {}, {}, 0

local function say(text) Misery.say("NightSmilers", text) end
local function named(object, match)
    local found = {}
    local class = valid(object) and try(function() return object:GetClass() end)
    for _ = 1, 12 do
        if not valid(class) then break end
        pcall(function()
            class:ForEachProperty(function(property)
                local name = property:GetFName():ToString()
                if match(name:lower()) then found[#found + 1] = name end
            end)
        end)
        class = try(function() return class:GetSuperStruct() end)
    end
    return found
end
local function isHealth(name) return name:find("health", 1, true) and not (name:find("max", 1, true) or name:find("regen", 1, true) or name:find("bar", 1, true) or name:find("widget", 1, true) or name:find("?", 1, true)) end
local function readable(object, name)
    local value = try(function() return object[name] + 0 end)
    return type(value) == "number" and value > 0
end

-- Where this player's health is kept: { object, name }. Looked up once per kind of object.
local function health(one)
    if places[one.key] ~= nil then
        local place = places[one.key]
        if place and valid(place[1]) then return place end
        if place == false then return nil end
    end
    local owners = { one.pawn, one.player, one.controller, try(function() return one.controller.PlayerState end) }
    for index = 1, 4 do
        local owner = owners[index]
        if valid(owner) then
            local names = named(owner, isHealth)
            table.sort(names, function(a, b) return #a < #b end)
            for _, name in ipairs(names) do
                if readable(owner, name) then places[one.key] = { owner, name } return places[one.key] end
            end
        end
    end
    for index = 1, 2 do   -- or in a part of him that keeps his stats
        local owner = owners[index]
        for _, part in ipairs(named(owner, function(name) return name:find("health", 1, true) or name:find("stat", 1, true) or name:find("vital", 1, true) or name:find("surviv", 1, true) end)) do
            local inner = try(function() return owner[part] end)
            if type(inner) == "userdata" or type(inner) == "table" then
                if valid(inner) then
                    for _, name in ipairs(named(inner, isHealth)) do
                        if readable(inner, name) then places[one.key] = { inner, name } return places[one.key] end
                    end
                end
            end
        end
    end
    places[one.key] = false
    say("couldn't find where the game keeps a player's health")
    return nil
end
local function read(place) return place and valid(place[1]) and try(function() return place[1][place[2]] + 0 end) or nil end

function Harm.hurt(one, amount)
    if not valid(one.pawn) then return end
    local place = health(one)
    local before = read(place)
    if ignoredHits < 2 or not place then
        local gameplay = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        Harm.busy = true
        pcall(function() gameplay:ApplyDamage(one.pawn, amount, nil, nil, StaticFindObject("/Script/Engine.DamageType")) end)
        Harm.busy = false
        if before then checks[#checks + 1] = { place = place, before = before, amount = amount, at = os.clock() + 0.4 } end
    elseif before then
        pcall(function() place[1][place[2]] = math.max(0, before - amount) end)
    end
end

-- For falls: what the health is, and giving back what a fall took.
function Harm.health(one) return read(health(one)) end
function Harm.mend(one, before)
    local place = before and health(one)
    local now = read(place)
    if now and now > 0 and now < before then pcall(function() place[1][place[2]] = before end) end
end

function Harm.tick()
    local check = checks[1]
    if not check or os.clock() < check.at then return end
    table.remove(checks, 1)
    local now = read(check.place)
    if not now then return end
    if now < check.before - 0.01 then
        ignoredHits = 0
        if not Harm.how then Harm.how = "engine" say("their hits work: health went from " .. math.floor(check.before) .. " to " .. math.floor(now)) end
    else
        ignoredHits = ignoredHits + 1
        pcall(function() check.place[1][check.place[2]] = math.max(0, now - check.amount) end)
        if ignoredHits == 2 then Harm.how = "direct" say("the game ignored the hits, so they lower " .. check.place[2] .. " directly") end
    end
end
function Harm.forget() places, checks = {}, {} end

return Harm
