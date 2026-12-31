-- {{NAME}}: a button in the Escape menu, below Settings, with its own page.
-- Save this file, then press "Test in game" in the launcher.
local Misery = require("misery")
local Menu   = require("menu")

Menu.label = "{{NAME}}"   -- the text on the button
Menu.tag   = "{{ID}}"

local lucky = false   -- something to switch on and off

local function onOff(value) return value and "on" or "off" end

-- The first page. A page has a title, a text that updates by itself, and buttons.
local function firstPage()
    return {
        title = "{{NAME}}",
        text = function() return "This is your page. Lucky is " .. onOff(lucky) .. "." end,
        buttons = {
            { "Lucky: " .. onOff(lucky), function()
                lucky = not lucky
                Menu.redraw()   -- draw the page again, because a button changed
            end },
            { "Show a message", function() Misery.note("Hello from {{NAME}}!") end },
        },
    }
end

-- Runs ten times a second while you are in a game.
local function step(player)
    Menu.tick(Misery.controller(player), function() return firstPage end)
end

Misery.run("{{ID}}", step, Menu.forget)
Misery.say("{{ID}}", "loaded")
