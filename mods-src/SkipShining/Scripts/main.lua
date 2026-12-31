local Misery  = require("misery")
local Menu    = require("menu")
local Link    = require("link")
local Vote    = require("vote")
local VERSION = require("version")

Menu.label, Menu.tag, Link.mark = "Skip Shining", "SkipShining", "SkipShining1 "
local ASK_SECONDS, SILENT_SECONDS, HELLO_SECONDS = 1, 6, 15

-- The page looks the same for everyone. The host's PC fills it in, the others ask the host.
local view = { text = "Asking the host...", state = "off", running = false }
local shown
local host, controller, askedAt, heardAt, helloAt, openedAt = false, nil, -100, nil, -100, nil

local function cast(choice)
    if host then Vote.cast(controller, choice) else Link.askHost(controller, "vote " .. choice) end
    askedAt = -100
    Menu.redraw()
end

local function look()
    if host then
        local text, state, running = Vote.page(controller)
        view = { text = text, state = state, running = running }
    end
    return view
end

local function page()
    local now, buttons = look(), {}
    if now.state == "open" then buttons[#buttons + 1] = { "Vote yes", function() cast("yes") end } end
    if now.state == "voted" then buttons[#buttons + 1] = { "Take vote back", function() cast("back") end } end
    if now.state ~= "off" and now.running then buttons[#buttons + 1] = { "Vote no", function() cast("no") end } end
    return { title = "Skip Shining", text = function() return look().text end, buttons = buttons }
end

local function serve()
    for _, message in ipairs(Link.received()) do
        local verb, rest = message.text:match("^(%a+) ?(.*)$")
        if verb == "hello" then
            Vote.joined(message.from)
        elseif verb == "vote" then
            Vote.cast(message.from, rest)
        end
        if verb == "look" or verb == "vote" then
            Vote.joined(message.from)
            local text, state, running = Vote.page(message.from)
            Link.answer(message.from, "page " .. Link.encode({ { state, running and "yes" or "no", text } }))
        end
    end
    Vote.tick()
end

local function ask()
    local now = os.clock()
    for _, message in ipairs(Link.received()) do
        local row = message.text:match("^page ") and Link.decode(message.text:sub(6))[1]
        if row then
            heardAt = now
            view = { state = row[1], running = row[2] == "yes", text = row[3] or "" }
        end
    end
    if now - helloAt >= HELLO_SECONDS then
        helloAt = now
        Link.askHost(controller, "hello")   -- so the host knows who can vote
    end
    if not Menu.isOpen() then openedAt = nil return end
    openedAt = openedAt or now
    if now - askedAt >= ASK_SECONDS then
        askedAt = now
        Link.askHost(controller, "look")
    end
    if now - math.max(heardAt or -100, openedAt) > SILENT_SECONDS then
        view = { state = "off", running = false, text = "No answer from the host. The host needs this mod too." }
    end
end

local function step(player)
    controller, host = Misery.controller(player), Misery.isHost()
    Menu.tick(controller, function() return page end)
    if host then serve() else ask() end
    if not Menu.isOpen() then shown = nil return end
    local now = look()
    local key = now.state .. tostring(now.running)
    if key ~= shown then   -- other buttons than before
        shown = key
        Menu.redraw()
    end
end

local function left()
    Menu.forget()
    Link.forget()
    Vote.forget()
    view, heardAt, openedAt, helloAt = { text = "Asking the host...", state = "off", running = false }, nil, nil, -100
end

local problem = Link.start()
if problem then Misery.say("SkipShining", "joined players can't vote: " .. problem) end
Misery.run("SkipShining", step, left)
Misery.say("SkipShining", "version " .. VERSION .. " loaded. Press Esc in the game and pick Skip Shining, below Settings")
