-- Runs on the host's PC: counts the votes and moves the game's bomb timer.
local Misery = require("misery")
local Config = require("config")
local valid, try = Misery.valid, Misery.try

local Vote = {}
local SIREN_AT, SIREN_SECONDS, GIVE_UP_SECONDS = 121.5, 3, 40
local yes, startedAt, hasMod = {}, nil, {}
local bomb            -- while the bomb is on its way: { step, at, count }
local trouble         -- why the last try didn't work

local function manager() return Misery.first("BP_GlobalManager_C") end
local function left()
    local object = manager()
    local seconds = valid(object) and try(function() return object.TimeUntilEmmision + 0 end)
    return type(seconds) == "number" and seconds or nil
end
local function frozen()
    local object = manager()
    return valid(object) and try(function() return object["FreezeTimer?"] end) == true
end
local function setLeft(seconds)
    local object = manager()
    return valid(object) and pcall(function() object.TimeUntilEmmision = seconds end)
end
local function count()
    local object = manager()
    return valid(object) and try(function() return object.EmissionsCount + 0 end) or nil
end

local function tellAll(text)
    for _, one in ipairs(Misery.players()) do Misery.note(text, one.player) end
    Misery.say("SkipShining", text)
end
local function clear() yes, startedAt = {}, nil end
local function names(list) return table.concat(list, ", ") end
local function clock(seconds) return string.format("%d:%02d", seconds // 60, math.floor(seconds % 60)) end

local function tally()
    local players, agreed = Misery.players(), 0
    for _, one in ipairs(players) do if yes[one.key] then agreed = agreed + 1 end end
    return players, agreed
end

local function trigger()
    clear()
    trouble = nil
    local seconds = left()
    if not seconds or frozen() then
        trouble = "The game's bomb timer is paused, so it can't be skipped now."
        return tellAll(trouble)
    end
    if seconds <= Config.COUNTDOWN then return end
    -- The siren starts 2 minutes before the bomb. Stop there first, so the game doesn't miss that step.
    local viaSiren = seconds > SIREN_AT
    bomb = { step = viaSiren and "siren" or "jump", at = os.clock(), count = count() }
    if viaSiren then setLeft(SIREN_AT) end
    tellAll(string.format("Everyone voted yes. The bomb falls in about %d seconds, get inside!", Config.COUNTDOWN + (viaSiren and SIREN_SECONDS or 0)))
end

local function stepBomb()
    local now, seconds = os.clock(), left()
    if bomb.count and count() and count() > bomb.count then bomb = nil return end   -- it fell
    if bomb.step == "siren" and now - bomb.at >= SIREN_SECONDS then bomb.step = "jump" end
    if bomb.step == "jump" then
        setLeft(Config.COUNTDOWN)
        bomb.step, bomb.at = "check", now
    elseif bomb.step == "check" and now - bomb.at >= 1.5 then
        if seconds and seconds > Config.COUNTDOWN + 5 then
            bomb, trouble = nil, "The game put its bomb timer back, so skipping doesn't work in this version."
            return tellAll(trouble)
        end
        bomb.step = "falling"
    elseif bomb.step == "falling" and now - bomb.at > Config.COUNTDOWN + GIVE_UP_SECONDS then
        bomb = nil
    end
end

local lastCount
function Vote.tick()
    local fallen = count()
    if fallen and lastCount and fallen > lastCount then clear() end
    lastCount = fallen or lastCount
    if bomb then return stepBomb() end
    if not startedAt then return end
    if os.clock() - startedAt > Config.VOTE_SECONDS then
        clear()
        return tellAll("The vote to skip ran out.")
    end
    local players, agreed = tally()
    if agreed == 0 then return clear() end
    if #players > 0 and agreed == #players then trigger() end
end

-- "yes", "no" or "back" (takes the vote back) from the player with this controller.
function Vote.cast(controller, choice)
    if bomb or not valid(controller) then return end
    local key, name = controller:GetAddress(), nil
    for _, one in ipairs(Misery.players()) do if one.key == key then name = one.name end end
    if not name then return end
    hasMod[key] = true
    if choice == "yes" and not yes[key] then
        if not left() or frozen() then return end
        yes[key], startedAt, trouble = true, startedAt or os.clock(), nil
        local players, agreed = tally()
        if agreed < #players then tellAll(string.format("%s wants to skip to the bomb: %d of %d. Vote with Esc, Skip Shining.", name, agreed, #players)) end
    elseif choice == "back" and yes[key] then
        yes[key] = nil
    elseif choice == "no" and startedAt then
        clear()
        tellAll(name .. " voted no. Nothing gets skipped.")
    end
end

function Vote.joined(controller)
    if valid(controller) then hasMod[controller:GetAddress()] = true end
end

-- What the page of this player shows: the text, and whether he can vote: "off", "open" or "voted".
function Vote.page(controller)
    local mine = valid(controller) and controller:GetAddress()
    local seconds = left()
    if not seconds then return "The game hasn't started its bomb timer yet.", "off" end
    if bomb then return "Everyone voted yes.\nBomb in " .. clock(math.max(0, bomb.step == "siren" and Config.COUNTDOWN + SIREN_SECONDS or seconds)) .. ". Get inside!", "off" end
    if frozen() then return "The game's bomb timer is paused right now, so there is nothing to skip.", "off" end

    local players, agreed = tally()
    local voted, waiting, outside, without = {}, {}, {}, {}
    for _, one in ipairs(players) do
        local list = yes[one.key] and voted or waiting
        list[#list + 1] = one.name
        if Misery.inBunker(one.player) == false then outside[#outside + 1] = one.key == mine and "you" or one.name end
        if not hasMod[one.key] and one.key ~= mine and one.player ~= Misery.player() then without[#without + 1] = one.name end
    end
    local lines = {
        "Bomb in " .. clock(seconds) .. ". Votes: " .. agreed .. " of " .. #players .. ".",
        agreed > 0 and "Yes: " .. names(voted) .. ". Waiting for: " .. names(waiting) .. "." or "It falls early when everyone votes yes.",
    }
    if #outside > 0 then lines[#lines + 1] = "Not in the bunker: " .. names(outside) .. ". The bomb kills everyone outside." end
    if #without > 0 then lines[#lines + 1] = "Can't vote without this mod: " .. names(without) .. "." end
    if trouble then lines[#lines + 1] = trouble end
    return table.concat(lines, "\n"), yes[mine] and "voted" or "open", startedAt ~= nil
end

function Vote.forget() yes, startedAt, hasMod, bomb, trouble, lastCount = {}, nil, {}, nil, nil, nil end

return Vote
