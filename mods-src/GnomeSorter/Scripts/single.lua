-- Only one Gnome Sorter may ever work, however many are installed (modpack, Steam Workshop, by hand).
-- All copies in the game share a few notes: who does the job, his version, and a pulse.
local VERSION = require("version")
local Single = {}

local OWNER, PULSE, NUMBER = "GnomeSorter.owner", "GnomeSorter.at", "GnomeSorter.version"
local DEAD_TICKS = 100      -- 10 seconds in which the game ran and the other copy didn't
local WORKSHOP_ITEM = "3866865704"
local me = tostring({}) .. "/" .. tostring(os.clock()) .. "/" .. math.random(1, 1000000000)
local lastPulse, still = nil, 0

local function read(name) return ModRef:GetSharedVariable(name) end
local function write(name, value) ModRef:SetSharedVariable(name, value) end

local function older(a, b)
    local left, right = {}, {}
    for part in tostring(a):gmatch("%d+") do left[#left + 1] = tonumber(part) end
    for part in tostring(b):gmatch("%d+") do right[#right + 1] = tonumber(part) end
    for index = 1, math.max(#left, #right) do
        local x, y = left[index] or 0, right[index] or 0
        if x ~= y then return x < y end
    end
    return false
end

local function claim()
    write(OWNER, me)
    write(NUMBER, VERSION)
    write(PULSE, os.clock())
    lastPulse, still = nil, 0
    return true
end

-- True when this copy does the job. Call it every tick. The first one keeps it; only a newer version takes it
-- over, or the next one when the first has really stopped. A frozen game or a loading screen doesn't count,
-- because then nobody ticks.
local function mine()
    local owner, number = read(OWNER), read(NUMBER)
    if owner == me then
        write(PULSE, os.clock())
        return true
    end
    if owner == nil or number == nil or older(number, VERSION) then return claim() end
    local pulse = read(PULSE)
    if pulse ~= lastPulse then lastPulse, still = pulse, 0 return false end
    still = still + 1
    return still > DEAD_TICKS and claim()
end

-- Versions before 0.6.0 know nothing of this. If the Mod Hub is going to run one from the Workshop, it can't be
-- stopped from here, so this copy stays idle. Returns that version, or nil.
local function text(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local all = file:read("a")
    file:close()
    return all
end
function Single.oldWorkshopCopy()
    local here = package.searchpath and package.searchpath("single", package.path)
    here = here and here:gsub("/", "\\")
    local library, win64 = (here or ""):match("^((.*)\\common\\[^\\]+\\MISERY\\Binaries\\Win64)\\ue4ss\\Mods\\"), nil
    if not library then return nil end
    win64, library = library, library:match("^(.*)\\common\\[^\\]+\\MISERY\\Binaries\\Win64$")
    local slash = package.config:sub(1, 1)
    local function open(path) return text((path:gsub("\\", slash))) end
    if not open(win64 .. "\\ue4ss\\Mods\\MiseryModHub\\Scripts\\main.lua") and not open(win64 .. "\\UE4SSMods\\MiseryModHub\\Scripts\\main.lua") then return nil end
    local manifest = open(library .. "\\workshop\\content\\2119830\\" .. WORKSHOP_ITEM .. "\\misery-mod.lua")
    local version = manifest and manifest:match("version%s*=%s*[\"']([%d%.]+)[\"']")
    if not version or not older(version, "0.6.0") then return nil end
    local off = open((os.getenv("LOCALAPPDATA") or ".") .. "\\MISERY\\Saved\\MiseryMods.hub.disabled.txt") or ""
    for line in off:gmatch("[^\r\n]+") do if line == "GnomeSorter" then return nil end end
    return version
end

local ok, old = pcall(Single.oldWorkshopCopy)
Single.blockedBy = ok and old or nil

function Single.mine()
    if Single.blockedBy then return false end
    local fine, result = pcall(mine)
    return fine and result == true   -- without the shared notes nobody could tell, so rather none than two
end

return Single
