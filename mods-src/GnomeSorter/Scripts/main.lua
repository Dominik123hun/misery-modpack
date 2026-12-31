local Game   = require("game")
local Menu   = require("menu")
local Brain  = require("brain")
local Link   = require("link")
local Remote = require("remote")
local Pages  = require("pages")
local Single = require("single")
local VERSION = require("version")

Menu.label, Menu.tag, Link.mark = "Gnome", "GnomeSorter", "GnomeSorter1 "

local TICK_MS, BROKEN_SECONDS = 100, 20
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

local brokenUntil, working, told = 0, nil, false
Single.mine()   -- claims the job right away, before any copy has touched the game
LoopInGameThreadWithDelay(TICK_MS, function()
    local mine = Single.mine()
    if mine ~= working then
        if working ~= nil or not mine then say(mine and "this copy does the sorting" or "another copy does the sorting, this one stays idle") end
        if working then pcall(Menu.close) Menu.forget() end
        working = mine
    end
    if not mine then
        if Single.blockedBy and not told and Game.player() then
            told = true
            Game.note(Game.player(), "An old Gnome Sorter (" .. Single.blockedBy .. ") from the Steam Workshop is on, so the new one is off. Unsubscribe from it and restart.")
        end
        return
    end
    if os.clock() < brokenUntil then return end
    local ok, failure = pcall(tick)
    if not ok then
        brokenUntil = os.clock() + BROKEN_SECONDS
        say("error: " .. tostring(failure))
        pcall(Brain.trouble, "something went wrong, see UE4SS.log")
    end
end)

say("version " .. VERSION .. " loaded. Press Esc in the game and pick Gnome, below Settings")
