-- Small helpers for MISERY mods. Copied into every mod of the pack.
-- Field names adapted from "MISERY Mod Hub" by SkillerDankOP (MIT, see LICENSE-ThirdParty.txt).
-- If a game update breaks something, this is the file to fix.
local Misery = {}

local COPY_SECONDS, BROKEN_SECONDS = 3, 20
local NOTE_TEXT = "Message_2_7839810D4B82BA098B267494175BD032"
local NOTE_COLOR = "TextColor_6_3EB6E95D4D2888E776728988C692E288"

function Misery.try(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
end
local try = Misery.try

-- Game objects can disappear at any moment, so check before every use.
function Misery.valid(object)
    return object ~= nil and try(function() return object:IsValid() end) == true
end
local valid = Misery.valid

-- A real object in the world, not Unreal's "Default__" template.
function Misery.live(object)
    return valid(object) and not (try(function() return object:GetFullName() end) or "Default__"):find("Default__", 1, true)
end

-- All living objects of a class.
function Misery.all(class)
    local list = {}
    for _, object in ipairs(FindAllOf(class) or {}) do if Misery.live(object) then list[#list + 1] = object end end
    return list
end

local kept = {}
-- The first living object of a class. It is remembered, and searched for at most every 2 seconds.
function Misery.first(class)
    local entry = kept[class] or { at = -100 }
    kept[class] = entry
    if valid(entry.object) then return entry.object end
    if os.clock() - entry.at < 2 then return nil end
    entry.at = os.clock()
    entry.object = Misery.all(class)[1]
    return entry.object
end

-- This PC's player: the inventory object, or nil in the main menu.
local me, missedAt = nil, -100
function Misery.player()
    if valid(me) then return me end
    me = nil
    if os.clock() - missedAt < 2 then return nil end
    missedAt = os.clock()
    for _, inventory in ipairs(Misery.all("BP_PlayerInventory_C")) do
        local owner = try(function() return inventory:GetOwner() end)
        if valid(owner) and try(function() return owner:IsLocalController() end) == true then
            me = inventory
            return me
        end
    end
end

function Misery.controller(player)
    local owner = try(function() return (player or me):GetOwner() end)
    return valid(owner) and owner or nil
end

-- True on the host's PC and when playing alone.
function Misery.isHost()
    local kismet = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    return valid(kismet) and valid(me) and try(function() return kismet:IsServer(me) end) == true
end

-- The game's own small message at the edge of the screen. The host can send it to any player.
function Misery.note(text, player)
    player = player or me
    if not valid(player) then return end
    pcall(function()
        player:ClientCreateNotification({ [NOTE_TEXT] = FText(text), [NOTE_COLOR] = { R = 0.9, G = 0.88, B = 0.75, A = 1 } })
    end)
end

-- Host only: everyone in the game, as { key, name, controller, player }.
function Misery.players()
    local bags, list = {}, {}
    for _, inventory in ipairs(Misery.all("BP_PlayerInventory_C")) do
        local owner = try(function() return inventory:GetOwner() end)
        if valid(owner) then bags[owner:GetAddress()] = inventory end
    end
    for _, controller in ipairs(Misery.all("BP_SGKController_C")) do
        local state = try(function() return controller.PlayerState end)
        if valid(state) then
            local key = controller:GetAddress()
            local name = try(function() return state:GetPlayerName():ToString() end)
            if not name or name == "" then name = "Player " .. (#list + 1) end
            list[#list + 1] = { key = key, name = name, controller = controller, player = bags[key] }
        end
    end
    return list
end

-- Is this player inside the bunker? nil when that can't be told.
function Misery.inBunker(player)
    local zone = Misery.first("BP_BuildZone_C")
    local pawn = valid(player) and try(function() return player.SGKCharacter end)
    if not valid(zone) or not valid(pawn) then return nil end
    return try(function()
        local box = zone.BuildZone
        local middle, size, spot = zone:K2_GetActorLocation(), box:GetScaledBoxExtent(), pawn:K2_GetActorLocation()
        local slack = 150
        return math.abs(spot.X - middle.X) <= size.X + slack and math.abs(spot.Y - middle.Y) <= size.Y + slack
            and math.abs(spot.Z - middle.Z) <= size.Z + slack
    end)
end

-- With the mod installed twice (modpack and Workshop, say), only one copy may work.
local token = tostring({}):match("0x%x+") or tostring(os.clock())
local function anotherCopyRuns(id)
    if type(ModRef) ~= "userdata" and type(ModRef) ~= "table" then return false end
    return try(function()
        local owner, at = ModRef:GetSharedVariable(id .. ".owner"), ModRef:GetSharedVariable(id .. ".at")
        if owner and owner ~= token and at and os.clock() - at < COPY_SECONDS then return true end
        ModRef:SetSharedVariable(id .. ".owner", token)
        ModRef:SetSharedVariable(id .. ".at", os.clock())
        return false
    end) == true
end

function Misery.say(id, text) print("[" .. id .. "] " .. text .. "\n") end

-- Runs step(player) ten times a second while you are in a game, and left() once after you leave it.
function Misery.run(id, step, left)
    if type(LoopInGameThreadWithDelay) ~= "function" then return Misery.say(id, "this needs UE4SS 4.0.0 or newer") end
    local playing, brokenUntil = false, 0
    LoopInGameThreadWithDelay(100, function()
        if os.clock() < brokenUntil or anotherCopyRuns(id) then return end
        local ok, failure = pcall(function()
            local player = Misery.player()
            if player then
                playing = true
                step(player)
            elseif playing then
                playing, kept = false, {}
                if left then left() end
            end
        end)
        if not ok then
            brokenUntil = os.clock() + BROKEN_SECONDS
            Misery.say(id, "error: " .. tostring(failure))
        end
    end)
end

return Misery
