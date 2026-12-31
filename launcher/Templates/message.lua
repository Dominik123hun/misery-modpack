-- {{NAME}}: shows a message when your save has loaded.
-- Save this file, then press "Test in game" in the launcher.
local Misery = require("misery")

local shown = false

-- Runs ten times a second while you are in a game.
local function step(player)
    if shown then return end
    shown = true
    Misery.note("{{NAME}} works!")          -- the small note at the edge of the screen
    Misery.say("{{ID}}", "message shown")   -- a line in the launcher's log
end

-- Runs once after you leave the game.
local function left()
    shown = false
end

Misery.run("{{ID}}", step, left)
Misery.say("{{ID}}", "loaded")
