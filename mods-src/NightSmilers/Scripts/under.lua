-- The hidden places under the faraway trees, on the host's PC: falling in, the loot, and the way out.
local Misery   = require("misery")
local Sense    = require("sense")
local Harm     = require("harm")
local Progress = require("progress")
local Rooms    = require("rooms")
local Store    = require("store")
local Config   = require("config")
local valid, try = Misery.valid, Misery.try

local Under = { works = true }
local inside, dropped, tell = {}, {}, nil      -- players by key; players who just came out
local NAMES = { "cellar", "apartment", "ward", "chamber" }

-- The game's own containers, so the game itself decides what is in them.
local POOR = { "BP_CabinetWorld_C", "BP_CuboardWorld_C", "BP_NightStandWorld_C", "BP_GarbageWorld_C", "BP_FridgeWorld_C" }
local FAIR = { "BP_WordrobeWorld_C", "BP_Buffet_World_C", "BP_DeadBodyCivil_C", "BP_CabinetWorld_C" }
local GOOD = { "BP_DeadBodyMil_C", "BP_SafeWrold_C" }

function Under.start(sender) tell = sender end

-- Finds room below a tree. Returns the kind of place and the height of its floor, or nothing.
local used = {}
function Under.dig(tree)
    if not Under.works then return end
    local kinds = {}
    for _, name in ipairs(NAMES) do if not used[name] then kinds[#kinds + 1] = name end end
    if #kinds == 0 then kinds = NAMES end
    local name = kinds[math.random(#kinds)]
    local room = Rooms[name]
    local settings = Misery.first("WorldSettings")
    local deepest = valid(settings) and try(function() return settings.KillZ + 0 end) or -1e6
    for _, depth in ipairs({ 4500, 6500, 9000 }) do
        local floor = tree.z - depth
        if floor - 1500 > deepest and not Sense.isBunker(tree.x, tree.y, floor + 200, 3000) then
            local middle, free = { x = tree.x, y = tree.y, z = floor + 150 }, true
            for _, to in ipairs({ { 1100, 0, 0 }, { -300, 0, 0 }, { 0, 260, 0 }, { 0, -260, 0 }, { 0, 0, room.high + room.shaft - 100 }, { 0, 0, -550 }, { 900, 200, 80 }, { 900, -200, 80 } }) do
                if not Sense.clear(middle, { x = middle.x + to[1], y = middle.y + to[2], z = middle.z + to[3] }) then free = false break end
            end
            if free then used[name] = true return name, floor end
        end
    end
end

local classes = {}
local function container(names)
    local start = math.random(#names)
    for step = 0, #names - 1 do
        local name = names[(start + step - 1) % #names + 1]
        if not valid(classes[name]) then
            classes[name] = nil
            for _, object in ipairs(FindAllOf(name) or {}) do
                local class = valid(object) and try(function() return object:GetClass() end)
                if valid(class) then classes[name] = class break end
            end
        end
        if classes[name] then return classes[name], name end
    end
end
-- One ordinary container is certain. More, and rarely a good one, come with the bombs you have survived.
local function furnish(tree)
    if tree.loot then return end
    tree.loot = {}
    local plan = { POOR }
    if math.random() < Progress.grow(0.15, 0.8) then plan[#plan + 1] = FAIR end
    if math.random() < Progress.grow(Config.GOOD_LOOT[1], Config.GOOD_LOOT[2]) then plan[#plan + 1] = GOOD end
    local world = try(function() return Misery.player():GetWorld() end)
    for index, names in ipairs(plan) do
        local spot, class, name = Rooms[tree.room].loot[index], container(names)
        if spot and class and valid(world) then
            local ok, made = pcall(function() return world:SpawnActor(class, { X = tree.x + spot[1], Y = tree.y + spot[2], Z = tree.floor + spot[3] + 1 }, { Pitch = 0, Yaw = spot[4], Roll = 0 }) end)
            if ok and valid(made) then
                tree.loot[#tree.loot + 1] = made
                Misery.say("NightSmilers", "loot under tree " .. tree.id .. ": " .. name)
            end
        end
    end
    if #tree.loot == 0 then Misery.say("NightSmilers", "no loot under tree " .. tree.id .. ": the game has none of its containers loaded") end
end

local function float(one, on)   -- falls gently, on the host's PC and on the player's own
    local movement = valid(one.pawn) and try(function() return one.pawn.CharacterMovement end)
    if valid(movement) then pcall(function() movement.GravityScale = on and 0.3 or 1 end) end
    if tell then tell(one, on) end
end
local function put(one, x, y, z, yaw)
    local at, look = { X = x, Y = y, Z = z }, { Pitch = 0, Yaw = yaw, Roll = 0 }
    local ok, moved = pcall(function() return one.pawn:K2_TeleportTo(at, look) end)
    if not ok or moved == false then pcall(function() one.pawn:K2_SetActorLocation(at, false, {}, true) end) end
    local movement = try(function() return one.pawn.CharacterMovement end)
    if valid(movement) then pcall(function() movement:StopMovementImmediately() end) end
end
Under.put = put

function Under.has(one) return inside[one.key] ~= nil end
function Under.treeOf(one) return inside[one.key] and inside[one.key].tree or nil end

function Under.enter(one, tree)
    local room = Rooms[tree.room]
    furnish(tree)
    inside[one.key] = { tree = tree, at = os.clock(), health = Harm.health(one), falling = true, pawn = one.pawn }
    if one.player == Misery.player() then Store.set("under", string.format("%d %d %d", tree.front.x // 1, tree.front.y // 1, tree.front.z // 1)) end
    float(one, true)
    put(one, tree.x, tree.y, tree.floor + room.high + room.shaft - 130, tree.yaw)
end
local function leave(one, x, y, z, yaw)
    local stay = inside[one.key]
    inside[one.key] = nil
    dropped[one.key] = { at = os.clock(), health = stay and stay.health or Harm.health(one) }
    if one.player == Misery.player() then Store.set("under", "0") end
    float(one, true)
    put(one, x, y, z + 110, yaw)
end

-- comeOut(tree) picks where somebody reappears.
function Under.tick(people, comeOut)
    local now = os.clock()
    for _, one in ipairs(people) do
        local stay, drop = inside[one.key], dropped[one.key]
        if stay then
            one.spot = Sense.spot(one.pawn) or one.spot   -- always fresh here: a fall is quick
            local tree, room = stay.tree, Rooms[stay.tree.room]
            local x, y, z = one.spot.x - tree.x, one.spot.y - tree.y, one.spot.z - tree.floor
            if stay.pawn ~= one.pawn and valid(stay.pawn) == false or math.abs(x) > 6000 or math.abs(y) > 6000 then   -- died, or the game moved him
                inside[one.key] = nil
                if one.player == Misery.player() then Store.set("under", "0") end
                float(one, false)
            elseif z < -1200 or z < -120 and (math.abs(x - room.hole[1]) > 140 or math.abs(y - room.hole[2]) > 140) then
                -- Fell through the floor: back to the surface, and never again in this game.
                Under.works = false
                Misery.say("NightSmilers", "the floor of the " .. tree.room .. " didn't hold, so the trees only move you around now")
                leave(one, tree.front.x, tree.front.y, tree.front.z, tree.yaw)
            elseif z < -150 then
                local spot, yaw = comeOut(tree)
                leave(one, spot.x, spot.y, spot.z, yaw)
            elseif stay.falling and (z < 135 or now - stay.at > 9) then
                stay.falling = false
                float(one, false)
                stay.landedAt = now
            elseif stay.landedAt then
                if now - stay.landedAt > 0.4 then
                    stay.landedAt = nil
                    Harm.mend(one, stay.health)
                end
            elseif not stay.falling and z > -20 then
                stay.health = Harm.health(one)   -- what he has before he jumps out
            end
        elseif drop and now - drop.at > 1.6 then
            dropped[one.key] = nil
            float(one, false)
            Harm.mend(one, drop.health)
        end
    end
end

-- Before the map changes: everyone out.
function Under.empty(people)
    for _, one in ipairs(people) do
        local stay = inside[one.key]
        if stay then leave(one, stay.tree.front.x, stay.tree.front.y, stay.tree.front.z, stay.tree.yaw) end
    end
    used = {}
end
-- The game was saved and closed down there: the place is gone now, so back to the surface.
function Under.rescue(one)
    local x, y, z = (Store.get("under") or ""):match("^(-?%d+) (-?%d+) (-?%d+)$")
    if not x then return end
    if one.spot.z < tonumber(z) - 1500 then
        Misery.say("NightSmilers", "you left the game under a tree, so you start next to it")
        put(one, tonumber(x), tonumber(y), tonumber(z) + 110, 0)
    end
    Store.set("under", "0")
end
function Under.forget() inside, dropped, used, classes = {}, {}, {}, {} end

return Under
