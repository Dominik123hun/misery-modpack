local Game   = require("game")
local Menu   = require("menu")
local Brain  = require("brain")
local Link   = require("link")
local Remote = require("remote")
local Pages  = require("pages")
local VERSION = require("version")

Menu.label, Menu.tag, Link.mark = "Gnome", "GnomeSorter", "GnomeSorter1 "

local TICK_MS, BROKEN_SECONDS, COPY_SECONDS = 100, 20, 3
local me = tostring({}):match("0x%x+") or tostring(os.clock())

-- With the mod installed twice (modpack and Workshop, say), only one copy may work.
local function anotherCopyRuns()
    if type(ModRef) ~= "userdata" and type(ModRef) ~= "table" then return false end
    local ok, other = pcall(function()
        local owner, at = ModRef:GetSharedVariable("GnomeSorter.owner"), ModRef:GetSharedVariable("GnomeSorter.at")
        if owner and owner ~= me and at and os.clock() - at < COPY_SECONDS then return true end
        ModRef:SetSharedVariable("GnomeSorter.owner", me)
        ModRef:SetSharedVariable("GnomeSorter.at", os.clock())
        return false
    end)
    return ok and other
end
local playing = false

local function say(text) print("[GnomeSorter] " .. text .. "\n") end

local function hostPage()
    Brain.lookNow()
    return Pages.first(Brain)
end
local function joinedPage() return Pages.first(Remote) end

local function tick()
    local player = Game.player()
    if not player then
        if playing then
            Game.forget()
            Menu.forget()
            Brain.forget()
            Remote.forget()
        end
        playing = false
        return
    end
    playing = true
    local host, controller = Game.isHost(player), Game.controller(player)
    local problem = Menu.tick(controller, host and hostPage or joinedPage)
    if problem then Brain.tell("no button in the Esc menu: %s", problem) end

    if host then
        local save = Game.save()
        if not save then return end
        Brain.tick(player, save, Menu.isOpen() or Remote.someoneLooks())
        Remote.serve()
        if Brain.changed() then Menu.redraw() end
    else
        Remote.tick(controller, Menu.isOpen())
        if Remote.changed() then Menu.redraw() end
    end
end

if type(LoopInGameThreadWithDelay) ~= "function" then return say("this needs UE4SS 4.0.0 or newer") end

local linkProblem = Link.start()
if linkProblem then say("joined players can't use the menu: " .. linkProblem) end

local brokenUntil = 0
LoopInGameThreadWithDelay(TICK_MS, function()
    if os.clock() < brokenUntil or anotherCopyRuns() then return end
    local ok, failure = pcall(tick)
    if not ok then
        brokenUntil = os.clock() + BROKEN_SECONDS
        say("error: " .. tostring(failure))
        pcall(Brain.trouble, "something went wrong, see UE4SS.log")
    end
end)

say("version " .. VERSION .. " loaded. Press Esc in the game and pick Gnome, below Settings")
