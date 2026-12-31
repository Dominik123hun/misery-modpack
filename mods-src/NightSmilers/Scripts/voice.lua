-- Their voices: plays the sound files with the game's media player, louder the closer they are,
-- and shows the words as a small message.
local Misery = require("misery")
local Lines  = require("lines")
local Body   = require("body")
local valid = Misery.valid

local Voice = { on = true, problem = nil }
local HEARD, READ = 45, 28            -- meters
local CHANNELS = 3
local channels = {}

local function why(text)
    if Voice.problem ~= text then Misery.say("NightSmilers", "no voices: " .. text) end
    Voice.problem = text
    return nil
end
local function open(index)
    local channel = channels[index]
    if channel and valid(channel.actor) and valid(channel.sound) then return channel end
    if channel and channel.retryAt and os.clock() < channel.retryAt then return nil end
    channels[index] = { retryAt = os.clock() + 20 }
    local asker = Misery.player()
    local class, players, sounds = StaticFindObject("/Script/Engine.Actor"), StaticFindObject("/Script/MediaAssets.MediaPlayer"), StaticFindObject("/Script/MediaAssets.MediaSoundComponent")
    if not valid(players) or not valid(sounds) then return why("the game has no media player") end
    local ok, problem = pcall(function()
        local spot = asker:K2_GetActorLocation()
        local actor = asker:GetWorld():SpawnActor(class, { X = spot.X, Y = spot.Y, Z = spot.Z }, { Pitch = 0, Yaw = 0, Roll = 0 })
        local sound = actor:AddComponentByClass(sounds, false, { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = spot.X, Y = spot.Y, Z = spot.Z }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false)
        local player = StaticConstructObject(players, actor, 0, 0, 0, nil, false, false, nil)
        if not valid(sound) or not valid(player) then error("it can't be set up", 0) end
        pcall(function() sound.bAllowSpatialization = true end)
        pcall(function() player.PlayOnOpen = true end)
        sound:SetMediaPlayer(player)
        sound:Start()
        channels[index] = { actor = actor, sound = sound, player = player, busyUntil = 0 }
    end)
    if not ok then return why(tostring(problem)) end
    return channels[index]
end

local function loudness(distance) return math.max(0, 1 - distance / HEARD) ^ 1.6 end
local function play(file, seconds, one, distance)
    if not Voice.on or distance > HEARD then return end
    local now, free = os.clock(), nil
    for index = 1, CHANNELS do
        local channel = channels[index]
        if not channel or not channel.busyUntil or channel.busyUntil <= now then free = index break end
    end
    local channel = free and open(free)
    if not channel then return end
    local path = Body.file("sound/" .. file .. ".mp3")
    channel.busyUntil, channel.one = now + seconds + 0.3, one
    pcall(function() channel.actor:K2_SetActorLocation({ X = one.x, Y = one.y, Z = one.z + 165 }, false, {}, true) end)
    pcall(function() channel.sound:SetVolumeMultiplier(loudness(distance)) end)
    local ok, opened = pcall(function() return channel.player:OpenFile(path) end)
    if not ok or opened == false then why("the file didn't open: " .. tostring(ok and path or opened)) elseif Voice.problem == nil and not Voice.worked then
        Voice.worked = true
        Misery.say("NightSmilers", "the first voice plays: " .. file)
    end
end

-- what: 1 to 4 is a line of this face, 5 the change, 6 a growl, 7 its end.
function Voice.speak(one, what, distance)
    local face = one.look:match("%+(%w+)$")
    if what >= 5 then
        local name = what == 5 and "scream" .. (#one.look % 2 + 1) or what == 6 and "growl" .. (math.random(2)) or "death"
        return play(name, Lines.noises[name], one, distance)
    end
    local line = Lines[face] and Lines[face][what]
    if not line then return end
    one.talkUntil = os.clock() + line[2]
    if distance < READ then Misery.note("\"" .. line[1] .. "\"") end
    play(face .. what, line[2], one, distance)
end
function Voice.talking(one) return one.talkUntil ~= nil and os.clock() < one.talkUntil end

function Voice.tick(eye)   -- the sound walks along with the one who makes it
    if not eye then return end
    for _, channel in ipairs(channels) do
        local one = channel.one
        if one and channel.busyUntil > os.clock() and os.clock() - (channel.movedAt or 0) > 0.15 and valid(channel.actor) then
            channel.movedAt = os.clock()
            local distance = math.sqrt((one.x - eye.x) ^ 2 + (one.y - eye.y) ^ 2 + (one.z - eye.z) ^ 2) / 100
            pcall(function() channel.actor:K2_SetActorLocation({ X = one.x, Y = one.y, Z = one.z + 165 }, false, {}, true) end)
            if valid(channel.sound) then pcall(function() channel.sound:SetVolumeMultiplier(loudness(distance)) end) end
        end
    end
end
function Voice.forget() channels = {} end

return Voice
