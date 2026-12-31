local Misery  = require("misery")
local Menu    = require("menu")
local Link    = require("link")
local Sense   = require("sense")
local Host    = require("host")
local View    = require("view")
local Rooms   = require("rooms")
local Body    = require("body")
local Shots   = require("shots")
local Store   = require("store")
local Under   = require("under")
local Voice   = require("voice")
local VERSION = require("version")

local ID = "NightSmilers"
Menu.label, Menu.tag, Link.mark = "Night Smilers", ID, "NightSmilers1 "
local SEND_SECONDS, HELLO_SECONDS, FRAME_MS = 0.2, 10, 33
local LIGHTS = { { "very dark", 0.03 }, { "dark", 0.06 }, { "normal", 0.12 }, { "bright", 0.3 }, { "very bright", 0.9 } }

local host, controller, player = false, nil, nil
local sentAt, helloAt, heardAt, treesSent, info = -100, -100, nil, {}, nil
local shownTrees, message = -1, nil

-- What is remembered on this PC ----------------------------------------------------------------------
local light = math.max(1, math.min(#LIGHTS, tonumber(Store.get("light")) or 3))
Body.brightness = LIGHTS[light][2]
Voice.on = Store.get("voices") ~= "off"
Host.on, Host.trees, Host.amount = Store.get("creatures") ~= "off", Store.get("trees") ~= "off", Store.get("amount") or "normal"

-- The page in the Escape menu -----------------------------------------------------------------------------
local function clock(hour) return hour and string.format("%02d:%02d", math.floor(hour), math.floor(hour % 1 * 60)) or "?" end
local function text()
    local lines = {}
    if not host and not info then return "Asking the host..." end
    if not host and os.clock() - (heardAt or -100) > 8 then return "No answer from the host. The host needs this mod too." end
    local hour, out, on
    on = Host.on
    if host then hour, out = Host.hour(), #Host.mobs() else hour, out, on = info.hour, info.count, info.on end
    local night = hour and Sense.isNight(hour)
    lines[1] = "It's " .. clock(hour) .. ". " .. (not on and "They are switched off." or night and out .. " of them are out there." or out > 0 and "They are leaving." or "They come at night.")
    lines[2] = "In the bunker you are safe. Come close to one and it changes. It can be killed."
    if Voice.on and Voice.problem then lines[#lines + 1] = "No voices: " .. Voice.problem .. "." end
    if Body.problem then lines[#lines + 1] = "Can't draw them: " .. Body.problem .. "." end
    if message then lines[#lines + 1] = message end
    if not host then lines[#lines + 1] = "The host decides how many there are." end
    lines[#lines + 1] = "Version " .. VERSION .. "."
    return table.concat(lines, "\n")
end
local function page()
    local buttons = {}
    local function switch(label, name, value) buttons[#buttons + 1] = { label .. ": " .. (value and "on" or "off"), function()
        Host[name == "creatures" and "on" or name] = not value
        Store.set(name, value and "off" or "on")
        if name == "trees" and value then Host.clearTrees() end
        Menu.redraw()
    end } end
    if host then
        switch("Creatures", "creatures", Host.on)
        buttons[#buttons + 1] = { "How many: " .. Host.amount, function()
            Host.amount = ({ few = "normal", normal = "many", many = "few" })[Host.amount] or "normal"
            Store.set("amount", Host.amount)
            Menu.redraw()
        end }
        switch("Faraway trees", "trees", Host.trees)
    end
    buttons[#buttons + 1] = { "Light: " .. LIGHTS[light][1], function()   -- for this PC only
        light = light % #LIGHTS + 1
        Body.brightness = LIGHTS[light][2]
        Store.set("light", light)
        Menu.redraw()
    end }
    buttons[#buttons + 1] = { "Voices: " .. (Voice.on and "on" or "off"), function()
        Voice.on = not Voice.on
        Store.set("voices", Voice.on and "on" or "off")
        Menu.redraw()
    end }
    if host then buttons[#buttons + 1] = { "Test: put one here", function() message = Host.testMob() end } end
    return { title = "Night Smilers", text = text, buttons = buttons }
end

-- Between the PCs ---------------------------------------------------------------------------------------------
local function round(value) return math.floor(value + 0.5) end
local function listFor(spot)
    local rows = {}
    for _, mob in ipairs(Host.mobs()) do
        if not spot or math.abs(mob.x - spot.x) + math.abs(mob.y - spot.y) + math.abs(mob.z - spot.z) < 25000 then
            rows[#rows + 1] = { mob.id, mob.look, mob.size, mob.form, mob.state, round(mob.x), round(mob.y), round(mob.z), round(mob.yaw % 360), mob.say }
        end
        if #rows >= 12 then break end   -- one message has room for about this many
    end
    return rows
end
local function serve()
    for _, one in ipairs(Link.received()) do
        local verb, rest = one.text:match("^(%a+) ?(.*)$")
        if verb == "hello" then
            local version, places, draws = rest:match("^(-?%d+) ([%d,]+) (%d)$")
            Host.joined(one.from, tonumber(version), places, draws == "1")
            if Misery.valid(one.from) and tonumber(version) ~= Host.treeVersion then treesSent[one.from:GetAddress()] = nil end
        elseif verb == "hurt" then
            local id, amount = rest:match("^(%d+) (%d+)$")
            if id then Host.hurt(tonumber(id), tonumber(amount)) end
        end
    end
    if os.clock() - sentAt < SEND_SECONDS then return end
    sentAt = os.clock()
    for _, one in ipairs(Host.people()) do
        if one.heard and one.player ~= player then
            local hour = Host.hour()
            Link.answer(one.controller, "mobs " .. Link.encode({ { hour and round(hour * 100) or -1, #Host.mobs(), Host.on and 1 or 0 }, table.unpack(listFor(one.spot)) }))
            if treesSent[one.key] ~= Host.treeVersion then
                treesSent[one.key] = Host.treeVersion
                local rows = { { Host.treeVersion } }
                for _, tree in ipairs(Host.trees_()) do rows[#rows + 1] = { tree.id, round(tree.x), round(tree.y), round(tree.z), round(tree.yaw), tree.room or "-", round(tree.floor or 0) } end
                Link.answer(one.controller, "trees " .. Link.encode(rows))
            end
        end
    end
end
-- The host says this player is falling down a tree: gently, on his own PC too. Never for longer than 10 seconds.
local fallsUntil, toldPlaces
local function fall(on)
    fallsUntil = on and os.clock() + 10 or nil
    local movement = Misery.try(function() return Sense.pawn(player).CharacterMovement end)
    if Misery.valid(movement) then pcall(function() movement.GravityScale = on and 0.3 or 1 end) end
end
local function listen()
    for _, one in ipairs(Link.received()) do
        local verb, rest = one.text:match("^(%a+) ?(.*)$")
        if verb == "fall" and host == false then fall(rest == "1") end
        local rows = (verb == "mobs" or verb == "trees") and Link.decode(rest) or nil
        if rows and rows[1] then
            heardAt = os.clock()
            local list = {}
            if verb == "mobs" then
                local hour = tonumber(rows[1][1]) or -1
                info = { hour = hour >= 0 and hour / 100 or nil, count = tonumber(rows[1][2]) or 0, on = rows[1][3] == "1" }
                for index = 2, #rows do
                    local r = rows[index]
                    local x, y, z, yaw = tonumber(r[6]), tonumber(r[7]), tonumber(r[8]), tonumber(r[9])
                    if x and y and z and yaw and Body.knows(r[2]) then
                        list[#list + 1] = { id = tonumber(r[1]), look = r[2], size = tonumber(r[3]), form = r[4], state = r[5], x = x, y = y, z = z, yaw = yaw, say = tonumber(r[10]) or 0 }
                    end
                end
                View.update(list)
            else
                shownTrees = tonumber(rows[1][1]) or -1
                for index = 2, #rows do
                    local r = rows[index]
                    local x, y, z = tonumber(r[2]), tonumber(r[3]), tonumber(r[4])
                    if x and y and z then list[#list + 1] = { id = tonumber(r[1]) or index, x = x, y = y, z = z, yaw = tonumber(r[5]) or 0, room = Rooms[r[6]] and r[6] or nil, floor = tonumber(r[7]) } end
                end
                View.trees(list)
            end
        end
    end
    local places = shownTrees .. " " .. View.ready() .. " " .. (Body.problem and 0 or 1)
    if os.clock() - helloAt >= HELLO_SECONDS or places ~= toldPlaces and os.clock() - helloAt > 1 then
        helloAt, toldPlaces = os.clock(), places
        Link.askHost(controller, "hello " .. places)   -- so the host knows who has the mod, and which places are built here
    end
    if fallsUntil and os.clock() > fallsUntil then fall(false) end
    if heardAt and os.clock() - heardAt > 8 then View.update({}) end
end

-- Ten times a second ----------------------------------------------------------------------------------------------
local function step(who)
    player, controller, host = who, Misery.controller(who), Misery.isHost()
    Menu.tick(controller, function() message = nil return page end)
    if host then
        local passThrough = View.actors()
        for _, one in ipairs(Host.people()) do if Misery.valid(one.pawn) then passThrough[#passThrough + 1] = one.pawn end end
        Sense.ignore(passThrough)
        Host.tick()
        serve()
        Host.mine(View.ready(), Body.problem == nil)
        View.update(Host.mobs())
        if shownTrees ~= Host.treeVersion then
            shownTrees = Host.treeVersion
            View.trees(Host.trees_())
        end
    else
        Sense.ignore(View.actors())
        listen()
    end
end
local function left()
    Menu.forget() Link.forget() Host.forget() View.forget() Shots.forget() Sense.forget()
    player, controller, info, heardAt, treesSent, shownTrees, helloAt, message = nil, nil, nil, nil, {}, -1, -100, nil
end

-- Thirty times a second: only the drawing and your own hits -----------------------------------------------------------
local function hit(id, damage)
    if host then Host.hurt(id, damage) else Link.askHost(controller, "hurt " .. id .. " " .. math.floor(damage)) end
end
local frameAt, frameBroken = os.clock(), 0
local function frame()
    local now = os.clock()
    local dt = math.min(0.2, now - frameAt)
    frameAt = now
    if not Misery.valid(player) or now < frameBroken then return end
    local ok, problem = pcall(function()
        local targets, near = View.frame(dt, Sense.spot(Sense.pawn(player)))
        Shots.see(targets, near)
        Shots.tick(controller, hit)
    end)
    if not ok then
        frameBroken = now + 20
        Misery.say(ID, "error while drawing: " .. tostring(problem))
    end
end

math.randomseed(os.time())
Under.start(function(one, on) if one.player ~= player then Link.answer(one.controller, "fall " .. (on and 1 or 0)) end end)
local problem = Link.start()
if problem then Misery.say(ID, "joined players won't see them: " .. problem) end
Shots.start()
Misery.run(ID, step, left)
if type(LoopInGameThreadWithDelay) == "function" then LoopInGameThreadWithDelay(FRAME_MS, frame) end
Misery.say(ID, "version " .. VERSION .. " loaded. Press Esc in the game and pick Night Smilers, below Settings")
