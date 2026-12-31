-- {{NAME}}
local Misery = require("misery")

-- Runs ten times a second while you are in a game.
local function step(player)
end

Misery.run("{{ID}}", step)
Misery.say("{{ID}}", "loaded")
