-- What the mod needs to know about the world: time, ground, walls, and who is safe.
-- The clock, the bunker's box and the way to trace are adapted from "MISERY Mod Hub" by SkillerDankOP (MIT).
local Misery = require("misery")
local Config = require("config")
local valid, try = Misery.valid, Misery.try

local Sense = { tracing = false }
local HUB, NO_COLOR = "L_SafeHub", { R = 0, G = 0, B = 0, A = 0 }
local MARGIN, MARGIN_UP = 600, 150      -- cm around the bunker that stay free of creatures

local function kismet()
    local object = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    return valid(object) and object or nil
end

-- The game's clock in hours, 0 to 24, or nil.
function Sense.hour()
    local weather = Misery.first("BP_MultiplayerDynamicWeatherManager_C")
    local time = valid(weather) and try(function() return weather["Current Time"] + 0 end)
    return type(time) == "number" and (time % 2400) / 100 or nil
end
function Sense.isNight(hour)
    if Config.NIGHT_START > Config.NIGHT_END then return hour >= Config.NIGHT_START or hour < Config.NIGHT_END end
    return hour >= Config.NIGHT_START and hour < Config.NIGHT_END
end

function Sense.spot(actor)
    local at = valid(actor) and try(function() return actor:K2_GetActorLocation() end)
    return at and try(function() return { x = at.X + 0, y = at.Y + 0, z = at.Z + 0 } end) or nil
end
function Sense.pawn(player)
    local pawn = valid(player) and try(function() return player.SGKCharacter end)
    return valid(pawn) and pawn or nil
end

-- The first solid thing between two points: how far along it is (0 to 1), and the part that was hit.
local ignored = {}
function Sense.ignore(actors) ignored = actors end
function Sense.trace(from, to)
    local library = kismet()
    local asker = Misery.player()
    if not library or not valid(asker) then return nil end
    local hit = {}
    Sense.tracing = true
    local ok = pcall(function()
        library:LineTraceSingle(Sense.pawn(asker) or asker, { X = from.x, Y = from.y, Z = from.z }, { X = to.x, Y = to.y, Z = to.z }, 0, false, ignored, 0, hit, true, NO_COLOR, NO_COLOR, 0)
    end)
    Sense.tracing = false
    if not ok or not hit.bBlockingHit then return nil end
    return tonumber(hit.Time) or 0, hit.Component
end
function Sense.clear(from, to) return Sense.trace(from, to) == nil end

-- The height of the ground below a point, or nil when there is none.
function Sense.ground(x, y, top, bottom)
    local along, part = Sense.trace({ x = x, y = y, z = top }, { x = x, y = y, z = bottom })
    if not along or along <= 0 then return nil end
    return top + (bottom - top) * along, part
end
local function levelOf(part)
    local name = try(function() return part:get():GetOwner():GetFullName() end)
    return type(name) == "string" and name:match("%.(L_[%w_]+):") or nil
end

-- The bunkers, as boxes. Read again every few seconds.
local boxes, boxesAt = {}, -100
function Sense.bunkers()
    if os.clock() - boxesAt < 5 then return boxes end
    boxesAt = os.clock()
    local list = {}
    for _, zone in ipairs(Misery.all("BP_BuildZone_C")) do
        local middle = Sense.spot(zone)
        local size = try(function() local s = zone.BuildZone:GetScaledBoxExtent() return { x = s.X + 0, y = s.Y + 0, z = s.Z + 0 } end)
        if middle and size then list[#list + 1] = { middle = middle, size = size } end
    end
    boxes = list
    return boxes
end
-- Nothing of ours ever goes in here: the bunkers with some space around them.
function Sense.isBunker(x, y, z, margin)
    margin = margin or MARGIN
    for _, box in ipairs(Sense.bunkers()) do
        if math.abs(x - box.middle.x) <= box.size.x + margin and math.abs(y - box.middle.y) <= box.size.y + margin and math.abs(z - box.middle.z) <= box.size.z + MARGIN_UP then return true end
    end
    return false
end

-- Safe: in a bunker or at the traders.
function Sense.isSafe(spot)
    if Sense.isBunker(spot.x, spot.y, spot.z, 300) then return true end
    local _, part = Sense.ground(spot.x, spot.y, spot.z, spot.z - 600)
    return part ~= nil and levelOf(part) == HUB
end
function Sense.underSky(spot) return Sense.clear({ x = spot.x, y = spot.y, z = spot.z + 60 }, { x = spot.x, y = spot.y, z = spot.z + 12000 }) end

-- An open, level place on the ground, between two distances (in meters) from a point. nil when this try found none.
function Sense.openPlace(around, near, far, room)
    local angle, distance = math.random() * 2 * math.pi, (near + math.random() * (far - near)) * 100
    local x, y = around.x + math.cos(angle) * distance, around.y + math.sin(angle) * distance
    local z, part = Sense.ground(x, y, around.z + 6000, around.z - 6000)
    if not z or math.abs(z - around.z) > 2500 or Sense.isBunker(x, y, z) or levelOf(part) == HUB then return nil end
    for _, side in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do   -- not on a roof's edge, a car or a steep slope
        local other = Sense.ground(x + side[1] * room, y + side[2] * room, z + 300, z - 300)
        if not other or math.abs(other - z) > room * 0.45 then return nil end
    end
    return { x = x, y = y, z = z }
end

function Sense.forget() boxes, boxesAt, ignored = {}, -100, {} end

return Sense
