-- Everything that reads from or acts on MISERY itself.
-- Field names, container checks and the move call are adapted from "Storage Overhaul"
-- and "MISERY Mod Hub" by SkillerDankOP (MIT, see LICENSE-ThirdParty.txt).
-- If a game update breaks the mod, this is the file to fix.
local Planner = require("planner")
local Store = require("store")
local Game = {}
local hasWord = Planner.hasWord

local K = {
    occupied = "Occupied_7_0F396F8C4E8A3B8E24C3BF9D4E366AAC",
    root = "RootIndex_4_31C49987405FF01267287D9E3381FC5E",
    cell = "SelfIndex_2_277281E743D41F5A7B4963B58ABB6819",
    item = "Item_10_95D912F14C7740665FD844AF7EA87327",
    region = "Clump_20_922CE17A46021E681A570DA71995DFBE",
    blocked = "Blocked_22_0B9BF07643B17CAA9644048ED6E763D9",
    id = "ID_2_84C2CB8945979246059C568DCD463423",
    amount = "Amount_5_62DB2267439500D86A52E0B2266494D2",
    rotated = "Rotated_18_66B00C8648A7E3BEB56C4282929D015D",
    columns = "ContainerColumns_14_F97E5A5744D6545EC3C5FD967C512BF1",
    containerName = "ContainerName_12_EE9C9F0B4A29370B9E8EF09A188E8C15",
    slotInventory = "InvComponent_5_A1D58E004822DA933B61B28C627EDF23",
    slotIndex = "Index_4_ABD9C3F64229CF5D88D6FC8CCDD577B6",
    itemName = "Name_126_D03100674B3BD75EEF9FD9A1E4F9CC34",
    maxStack = "MaxStack_18_C57243124FFDE0AB28797AA6F2C1E5F5",
    allowStacking = "AllowStacking_48_02CFD0D74B05709E8E432E824709C714",
}
Game.K = K
local STORAGE_CLASS = "/Game/SurvivalGameKitV2/Blueprints/BuildParts/BP_MasterStorageBuildPart.BP_MasterStorageBuildPart_C"
local PLAYER_BAG_OWNERS = { BP_SGKController_C = true, BP_GlobalInventoryManager_C = true }

local function try(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
end

local function valid(object)
    return object ~= nil and try(function() return object:IsValid() end) == true
end
Game.valid = valid

local function live(object)   -- a real object, not Unreal's "Default__" template
    return valid(object) and not (try(function() return object:GetFullName() end) or "Default__"):find("Default__", 1, true)
end

local classNames = {}
local function className(object)
    local class = valid(object) and try(function() return object:GetClass() end)
    if not valid(class) then return "" end
    local address = class:GetAddress()
    if not classNames[address] then classNames[address] = try(function() return class:GetFName():ToString() end) end
    return classNames[address] or ""
end

local function location(actor)
    return try(function() return actor:K2_GetActorLocation() end)
end

local function meters(a, b)
    return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2 + (a.Z - b.Z) ^ 2) / 100
end

local known = { player = nil, missedAt = -100, saves = nil, savesAt = -100 }
function Game.player()
    if valid(known.player) then return known.player end
    if os.clock() - known.missedAt < 2 then return nil end
    known.missedAt = os.clock()
    for _, inventory in ipairs(FindAllOf("BP_PlayerInventory_C") or {}) do
        if live(inventory) then
            local owner = try(function() return inventory:GetOwner() end)
            if valid(owner) and try(function() return owner:IsLocalController() end) == true then
                known.player = inventory
                return inventory
            end
        end
    end
end

-- The loaded save's name, or nil while the game is still loading it.
function Game.save()
    if not valid(known.saves) then
        if os.clock() - known.savesAt < 2 then return nil end
        known.savesAt = os.clock()
        for _, system in ipairs(FindAllOf("BP_SaveSystem_C") or {}) do
            if live(system) then known.saves = system end
        end
    end
    local system = known.saves
    if not valid(system) then return nil end
    if try(function() return system.FirstLoadDone end) ~= true and try(function() return system.Loading end) ~= false then return nil end
    local name = try(function() return system.SlotName:ToString() end)
    return name and name ~= "" and (name:gsub("_Auto$", "")) or "default"
end

function Game.paused(player)
    local gameplay = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    return valid(gameplay) and try(function() return gameplay:IsGamePaused(player) end) == true
end

function Game.inventoryOpen(player)
    return try(function() return player.InventoryOpen end) == true
end

-- The game's own small message at the edge of the screen.
function Game.note(player, text)
    if not valid(player) then return end
    pcall(function()
        player:ClientCreateNotification({
            Message_2_7839810D4B82BA098B267494175BD032 = FText(text),
            TextColor_6_3EB6E95D4D2888E776728988C692E288 = { R = 0.9, G = 0.88, B = 0.75, A = 1 },
        })
    end)
end

function Game.controller(player)
    return try(function() return player:GetOwner() end)
end

function Game.isHost(player)
    local kismet = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    return valid(kismet) and try(function() return kismet:IsServer(player) end) == true
end

local function here(player)
    local pawn = try(function() return player.SGKCharacter end)
    return valid(pawn) and location(pawn) or nil
end

-- Item names, stack sizes and what traders buy ---------------------------------
local catalog
local SOLD_WORDS = { "sold to", "продать" }
local SELL_FROM = { resources = true, building = true }

local function detailFields(instance)   -- the names of the price and description fields
    local fields = {}
    pcall(function()
        instance:GetClass():ForEachProperty(function(property)
            if property:GetFName():ToString() ~= "CachedItemDetails" then return end
            property:GetInner():GetStruct():ForEachProperty(function(field)
                local name = field:GetFName():ToString()
                if name:find("^Description_") then fields.description = name end
                if name:find("^VendorDetails_") then
                    fields.vendor = name
                    field:GetStruct():ForEachProperty(function(inner)
                        local innerName = inner:GetFName():ToString()
                        if innerName:find("^SellPrice_") then fields.sell = innerName end
                        if innerName:find("^BuyPrice_") then fields.buy = innerName end
                    end)
                end
            end)
        end)
    end)
    return fields
end

local function forSale(row, fields)
    if fields.vendor and fields.sell and fields.buy then
        local sell = tonumber((try(function() return row[fields.vendor][fields.sell] end))) or 0
        local buy = tonumber((try(function() return row[fields.vendor][fields.buy] end))) or 0
        if sell > 0 and buy == 0 then return true end
    end
    local text = fields.description and (try(function() return row[fields.description]:ToString() end) or ""):lower() or ""
    for _, word in ipairs(SOLD_WORDS) do
        if text:find(word, 1, true) then return true end
    end
    return false
end

local function loadCatalog()
    if catalog then return catalog end
    local instance = FindFirstOf("BP_SGKGameInstance_C")
    if not valid(instance) then return {} end
    local found, fields = {}, detailFields(instance)
    pcall(function()
        local details = instance.CachedItemDetails
        instance.CachedItemIDToDetailsIndex:ForEach(function(key, value)
            local row = try(function() return details[value:get() + 1] end)
            local stacks = try(function() return row[K.allowStacking] end) ~= false
            found[key:get():ToString()] = {
                name = try(function() return row[K.itemName]:ToString() end),
                maxStack = stacks and (try(function() return row[K.maxStack] end)) or 1,
                sell = row ~= nil and forSale(row, fields),
            }
        end)
    end)
    if next(found) then catalog = found end
    return found
end

function Game.itemName(id)
    local name = (loadCatalog()[id] or {}).name
    return name and name ~= "" and name or id
end
function Game.maxStack(id) return (loadCatalog()[id] or {}).maxStack or 1 end
function Game.typeOf(id)
    local kind = Planner.typeOf(id)
    if (kind == nil or SELL_FROM[kind]) and (loadCatalog()[id] or {}).sell then return "sell" end
    return kind
end

-- Reading containers ----------------------------------------------------------
local function eachSlot(inventory, fn)
    return pcall(function()
        inventory.Inventory:ForEach(function(_, wrapped) fn(wrapped:get()) end)
    end)
end

function Game.read(inventory)
    local columns = try(function() return inventory.InventoryDetails[K.columns] end)
    if type(columns) ~= "number" or columns <= 0 then return nil end
    local grid = { columns = columns, size = 0, blocked = {}, region = {} }
    local occupied, cells, roots = {}, {}, {}
    local ok = eachSlot(inventory, function(slot)
        local index = slot[K.cell]
        grid.size = math.max(grid.size, index + 1)
        grid.region[index] = slot[K.region] or 0
        if slot[K.blocked] then grid.blocked[index] = true end
        if slot[K.occupied] then
            local root = slot[K.root]
            occupied[index] = true
            cells[root] = cells[root] or {}
            table.insert(cells[root], index)
            if root == index then
                local data = slot[K.item]
                roots[#roots + 1] = { root = root, id = data[K.id]:ToString(), amount = tonumber(data[K.amount]) or 1, rotated = data[K.rotated] == true }
            end
        end
    end)
    if not ok then return nil end
    for _, item in ipairs(roots) do
        local minX, maxX, minY, maxY = math.huge, -1, math.huge, -1
        for _, index in ipairs(cells[item.root]) do
            local x, y = index % columns, index // columns
            minX, maxX, minY, maxY = math.min(minX, x), math.max(maxX, x), math.min(minY, y), math.max(maxY, y)
        end
        local width, height = maxX - minX + 1, maxY - minY + 1
        if width * height ~= #cells[item.root] or item.id == "" or item.id == "None" then return nil end
        if item.rotated then width, height = height, width end
        item.w, item.h = width, height
    end
    return { inventory = inventory, grid = grid, items = roots, occupied = occupied }
end

function Game.itemAt(inventory, root)
    local found
    eachSlot(inventory, function(slot)
        if slot[K.cell] == root and slot[K.occupied] and slot[K.root] == root then
            local data = slot[K.item]
            found = { id = data[K.id]:ToString(), amount = tonumber(data[K.amount]) or 1, rotated = data[K.rotated] == true }
        end
    end)
    return found
end

function Game.cellsFree(inventory, cells)
    local wanted, count = {}, 0
    for _, index in ipairs(cells) do wanted[index] = true end
    eachSlot(inventory, function(slot)
        if wanted[slot[K.cell]] and not slot[K.occupied] then count = count + 1 end
    end)
    return count == #cells
end

function Game.count(inventory, id)
    local total = 0
    eachSlot(inventory, function(slot)
        if slot[K.occupied] and slot[K.root] == slot[K.cell] then
            local data = slot[K.item]
            if data[K.id]:ToString() == id then total = total + (tonumber(data[K.amount]) or 0) end
        end
    end)
    return total
end

-- Finding your containers -------------------------------------------------------
local function describe(inventory)   -- a container that you built, or nil
    local owner = live(inventory) and try(function() return inventory:GetOwner() end)
    if not valid(owner) then return nil end
    local class = className(owner)
    if PLAYER_BAG_OWNERS[class] then return { inventory = inventory, bag = true, name = "your bags", class = class } end
    local storageClass = StaticFindObject(STORAGE_CLASS)
    if not valid(storageClass) or try(function() return owner:IsA(storageClass) end) ~= true then return nil end
    local spot = location(owner)
    local built = (try(function() return owner.Owners:GetArrayNum() end) or try(function() return #owner.Owners end) or 0) > 0
        and not (try(function() return owner:GetFullName() end) or "/WorldGeneration/"):find("/WorldGeneration/", 1, true)
    if not spot or not built then return nil end
    local name = try(function() return inventory.InventoryDetails[K.containerName]:ToString() end)
    if not name or name == "" then name = (class:gsub("^BP_", ""):gsub("_C$", "")) end
    local key = string.format("%s@%d,%d,%d", class, math.floor(spot.X / 10 + 0.5), math.floor(spot.Y / 10 + 0.5), math.floor(spot.Z / 10 + 0.5))
    return { inventory = inventory, owner = owner:GetAddress(), class = class, name = name, spot = spot, key = key, set = Store.get("box", key) }
end

local function insideZone(spot, zones)
    for _, zone in ipairs(zones) do
        if math.abs(spot.X - zone.X) <= zone.EX + 100 and math.abs(spot.Y - zone.Y) <= zone.EY + 100
            and math.abs(spot.Z - zone.Z) <= zone.EZ + 100 then return true end
    end
    return false
end

function Game.isGnomeItem(id, config)
    return hasWord(id .. " " .. Game.itemName(id), config.GNOME_WORDS)
end

function Game.forget()
    known.player, known.saves = nil, nil
    for address in pairs(classNames) do classNames[address] = nil end
end

-- One look around the bunker, split into small pieces so the game doesn't stutter.
-- Call step() every tick until it returns true, then read boxes, gnomes and the counters.
function Game.newScan(player, config)
    local scan = { boxes = {}, gnomes = {}, area = "nothing", unreadable = 0, away = 0 }
    local zones, cooking, all, found, bags = {}, {}, {}, {}, {}
    local spot, position, phase = here(player), 1, 1

    local function inArea(at)
        local near = meters(at, spot) <= config.RADIUS_METERS
        if scan.area == "bunker" then return insideZone(at, zones) or (near and insideZone(spot, zones)) end
        return near
    end
    local function each(list, budget, fn)   -- true when the whole list is done
        for index = position, math.min(#list, position + budget - 1) do fn(list[index]) end
        position = position + budget
        if position <= #list then return false end
        position = 1
        return true
    end

    local phases = {
        function()
            for _, actor in ipairs(FindAllOf("BP_BuildZone_C") or {}) do
                local box = live(actor) and try(function() return actor.BuildZone end)
                local extent = valid(box) and try(function() return box:GetScaledBoxExtent() end)
                local at = valid(actor) and location(actor)
                if extent and at and type(extent.X) == "number" then
                    zones[#zones + 1] = { X = at.X, Y = at.Y, Z = at.Z, EX = extent.X, EY = extent.Y, EZ = extent.Z }
                end
            end
            return true
        end,
        function()
            for _, component in ipairs(FindAllOf("BP_CookingComponent_C") or {}) do
                local owner = live(component) and try(function() return component:GetOwner() end)
                if valid(owner) then cooking[owner:GetAddress()] = true end
            end
            return true
        end,
        function() all = FindAllOf("BP_MasterInventory_C") or {} return true end,
        function()
            return each(all, 40, function(inventory)
                local box = describe(inventory)
                if box and box.bag then
                    bags[#bags + 1] = box
                elseif box and not cooking[box.owner] and not hasWord(box.name .. " " .. box.class, config.SKIP_CONTAINERS) then
                    found[#found + 1] = box
                end
            end)
        end,
        function()
            for _, box in ipairs(found) do
                if insideZone(box.spot, zones) then scan.area = "bunker" end
            end
            if scan.area ~= "bunker" then scan.area = "near you" end
            scan.inside = insideZone(spot, zones) or scan.area == "near you"
            local kept = {}
            for _, box in ipairs(found) do
                box.distance = meters(box.spot, spot)
                if inArea(box.spot) then kept[#kept + 1] = box else scan.away = scan.away + 1 end
            end
            table.sort(kept, function(a, b) return a.key < b.key end)
            if inArea(spot) then for _, bag in ipairs(bags) do kept[#kept + 1] = bag end end
            found = kept
            return true
        end,
        function()
            return each(found, 1, function(box)
                local contents = valid(box.inventory) and Game.read(box.inventory)
                if not contents then
                    if not box.bag then scan.unreadable = scan.unreadable + 1 end
                    return
                end
                box.grid, box.items, box.occupied = contents.grid, contents.items, contents.occupied
                for _, item in ipairs(box.items) do
                    if Game.isGnomeItem(item.id, config) then scan.gnomes[#scan.gnomes + 1] = Game.itemName(item.id) .. " in " .. box.name end
                end
                if not box.bag then scan.boxes[#scan.boxes + 1] = box end
            end)
        end,
    }
    scan.inside = false
    function scan.step()
        if not spot then scan.failed = true return true end
        if phases[phase]() then phase = phase + 1 end
        return phase > #phases
    end
    return scan
end

-- The gnome ------------------------------------------------------------------------
-- Looks through everything near the bunker for a gnome or his wheel, a bit at a time.
function Game.newGnomeSearch(player, config)
    local actors, position, spot = FindAllOf("Actor") or {}, 1, here(player)
    local person = StaticFindObject("/Script/Engine.Character")
    local search = { walkers = {}, things = {} }
    function search.step()
        if not spot then return true end
        for index = position, math.min(#actors, position + 400) do
            local actor = actors[index]
            local class = className(actor)
            if class ~= "" and hasWord(class, config.GNOME_WORDS) and live(actor) then
                local at = location(actor)
                if at and meters(at, spot) <= config.RADIUS_METERS * 1.5 then
                    local walks = valid(person) and try(function() return actor:IsA(person) end) == true
                    local list = walks and search.walkers or search.things
                    list[#list + 1] = { actor = actor, class = class }
                end
            end
        end
        position = position + 401
        return position > #actors
    end
    return search
end

function Game.spotOf(actor) return valid(actor) and location(actor) or nil end
function Game.playerSpot(player) return here(player) end
Game.meters = meters

-- A gnome that something holds, or that stands in his wheel, is busy.
function Game.gnomeIsFree(gnome, things)
    local spot = Game.spotOf(gnome.actor)
    if not spot then return false end
    if valid((try(function() return gnome.actor:GetAttachParentActor() end))) then return false end
    if not valid((try(function() return gnome.actor:GetController() end))) then return false end
    for _, thing in ipairs(things) do
        local at = Game.spotOf(thing.actor)
        if at and meters(at, spot) <= 2.5 then return false end
    end
    return true
end

function Game.walkTo(pawn, spot)
    local helper = StaticFindObject("/Script/AIModule.Default__AIBlueprintHelperLibrary")
    local controller = try(function() return pawn:GetController() end)
    if not valid(helper) or not valid(controller) then return false end
    return (pcall(function() helper:SimpleMoveToLocation(controller, { X = spot.X, Y = spot.Y, Z = spot.Z }) end))
end

-- Moving one item, through the same call the game uses when you drag it.
function Game.move(player, step)
    local function slot(inventory, index) return { [K.slotInventory] = inventory, [K.slotIndex] = index } end
    player:ServerMoveItem(slot(step.from.inventory, step.fromRoot), slot(step.to.inventory, step.toRoot), step.rotated == true, false, 0)
end

return Game
