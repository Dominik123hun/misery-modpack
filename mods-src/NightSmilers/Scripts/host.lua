-- The host's PC decides everything here: where they walk, whom they chase, what hurts, where the trees stand.
local Misery   = require("misery")
local Sense    = require("sense")
local Harm     = require("harm")
local Progress = require("progress")
local Models   = require("models")
local Rooms    = require("rooms")
local Under    = require("under")
local Config   = require("config")
local valid = Misery.valid

local Host = { on = true, trees = true, amount = "normal" }
local mobs, trees, nextId, hasMod, ready = {}, {}, 1, {}, {}
local people, peopleAt, wasNight, spawnAt, treeAt, treeGoal, bombs, hour = {}, -100, nil, 0, 0, nil, nil, nil
local lastSky, warned, travelled, quietUntil = {}, {}, {}, 0
Host.treeVersion = 0

local function between(range) return Progress.grow(range[1], range[2]) end
local function far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) / 100 end
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) / 100 end
local function heading(from, to) return math.deg(math.atan(to.y - from.y, to.x - from.x)) end
local function tellAll(text) for _, one in ipairs(people) do Misery.note(text, one.player) end end

-- A friend's PC says hello: it has the mod. places: which hidden places it has built, such as "1,3".
-- draws: whether it can show the creatures. Nobody is hunted by what he can't see.
function Host.joined(controller, version, places, draws)
    if not valid(controller) then return end
    local key = controller:GetAddress()
    hasMod[key], ready[key] = draws, {}
    if version == Host.treeVersion then for id in (places or ""):gmatch("%d+") do ready[key][tonumber(id)] = true end end
end
function Host.mine(places, draws) ready.host, hasMod.host = {}, draws for id in places:gmatch("%d+") do ready.host[tonumber(id)] = true end end

-- Everyone in the game: where they are, and whether they are safe.
local function lookAtPeople()
    if os.clock() - peopleAt < 0.4 then return end
    peopleAt = os.clock()
    local list, mine = {}, Misery.player()
    for _, one in ipairs(Misery.players()) do
        local pawn = Sense.pawn(one.player)
        local spot = Sense.spot(pawn)
        if spot then
            one.pawn, one.spot = pawn, spot
            if one.player == mine then one.mod = hasMod.host == true else one.mod = hasMod[one.key] == true end
            one.heard = one.player == mine or hasMod[one.key] ~= nil   -- his mod is listening
            one.under = Under.has(one)
            one.safe = not one.under and Sense.isSafe(spot)
            one.out = not one.safe and not one.under
            if one.out and Sense.underSky(spot) then lastSky[one.key] = spot end
            list[#list + 1] = one
        end
    end
    people = list
end

-- Creatures ---------------------------------------------------------------------------------------------------
local function pickLook()
    local group = Models.groups[math.random() < 0.62 and "men" or "women"]
    return group[math.random(#group)] .. "+" .. group[math.random(#group)]   -- clothes and head
end
local function add(spot, stay)
    local mob = {
        id = nextId, look = pickLook(), size = math.random(93, 107), form = "s", state = "i", say = 0, talkAt = os.clock() + math.random(4, 14), x = spot.x, y = spot.y, z = spot.z, yaw = math.random(-180, 180),
        health = between(Config.HEALTH), since = os.clock(), stay = stay, side = 1, stuck = 0, calmUntil = 0,
    }
    nextId = nextId % 9999 + 1
    mobs[#mobs + 1] = mob
    return mob
end
-- Everyone hears the same: the last digit is what (1 to 4 a line, 5 scream, 6 growl, 7 death), the rest only counts.
local function say(mob, what) mob.say = ((mob.say // 10 + 1) % 90) * 10 + what end
local function set(mob, state)
    mob.state, mob.since = state, os.clock()
    if state == "t" then say(mob, 5) elseif state == "d" then say(mob, 7) end
end

-- One step in a direction. Goes around walls and steep ground, and never into a bunker.
local TURNS = { 0, 35, 70, 105, 140, -35, -70, -105, -140 }   -- one side first, or it would swing back and forth at a wall
local function walk(mob, yaw, speed, dt)
    local reach = speed * dt * 100
    for _, turn in ipairs(TURNS) do
        local angle = math.rad(yaw + turn * mob.side)
        local dx, dy = math.cos(angle), math.sin(angle)
        local x, y = mob.x + dx * reach, mob.y + dy * reach
        if not Sense.isBunker(x, y, mob.z) and Sense.clear({ x = mob.x, y = mob.y, z = mob.z + 95 }, { x = x + dx * 45, y = y + dy * 45, z = mob.z + 95 }) then
            local z = Sense.ground(x, y, mob.z + 130, mob.z - 260)
            if z and z - mob.z < 65 then
                mob.x, mob.y, mob.z, mob.stuck = x, y, z, math.max(0, mob.stuck - dt)
                if turn < 0 then mob.side = -mob.side end   -- keep going around on the same side
                local aim = yaw + turn * mob.side
                mob.yaw = mob.yaw + math.max(-dt * 400, math.min(dt * 400, (aim - mob.yaw + 180) % 360 - 180))
                return true
            end
        end
    end
    mob.stuck = mob.stuck + dt
    return false
end
local function faceTo(mob, spot, dt)
    local turn = (heading(mob, spot) - mob.yaw + 180) % 360 - 180
    mob.yaw = mob.yaw + math.max(-dt * 200, math.min(dt * 200, turn))
end

local function prey(mob, reach)
    local best, distance
    for _, one in ipairs(people) do
        if one.mod and (mob.home and Under.treeOf(one) == mob.home or not mob.home and one.out) then
            local d = far(mob, one.spot)
            if d <= reach and (not distance or d < distance) then best, distance = one, d end
        end
    end
    return best, distance
end
local change
local function calm(mob, seconds)
    mob.form, mob.health, mob.calmUntil = "s", math.min(mob.health, between(Config.HEALTH)), os.clock() + seconds
    set(mob, "i")
end
change = function(mob) set(mob, "t") end

local function think(mob, dt, night)
    local now, age = os.clock(), os.clock() - mob.since
    if mob.state == "d" then return age < 6 end                      -- dead: lies there for a moment
    if mob.state == "g" then return age < 2.2 end                    -- sinks away
    if mob.home and mob.form == "s" and mob.state ~= "t" then       -- one that waits in a hidden place, face to the wall
        local target, distance = prey(mob, 30)
        if target and distance < 2.8 then change(mob) elseif not target then mob.emptyAt = mob.emptyAt or now else mob.emptyAt = nil end
        if target and now > mob.talkAt then mob.talkAt = now + math.random(9, 16) say(mob, math.random(4)) end
        return true
    end
    if not mob.home and not night and not (mob.stay and now < mob.stay) then
        -- Sunrise: they turn around and leave. Nobody sees where to.
        if mob.state ~= "l" then
            mob.form = "s"
            set(mob, "l")
        end
        local near, closest = nil, nil
        for _, one in ipairs(people) do local d = far(mob, one.spot) if not closest or d < closest then near, closest = one, d end end
        if age > 25 or (closest and closest > 80) or not near then set(mob, "g") return true end
        if not walk(mob, heading(near.spot, mob), Config.WALK * 1.6, dt) and mob.stuck > 2 then set(mob, "g") end
        return true
    end
    if mob.state == "l" then set(mob, "i") end
    if mob.stuck > 9 then set(mob, "g") return true end

    if mob.state == "t" then
        local target = prey(mob, 60)
        if target then faceTo(mob, target.spot, dt * 3) end
        if age > 0.9 then
            mob.form, mob.health = "b", math.max(mob.health, between(Config.SCARY_HEALTH))
            set(mob, "r")
            mob.chase = now
        end
        return true
    end

    if mob.form == "b" then
        local target, distance = prey(mob, Config.GIVES_UP_AT)
        if not target or now - mob.chase > 40 then calm(mob, 8) return true end
        if mob.state == "a" then
            faceTo(mob, target.spot, dt * 3)
            if not mob.landed and age > 0.35 then
                mob.landed = true
                if distance < 2.4 then Harm.hurt(target, between(Config.HIT_DAMAGE)) end
            end
            if age > Config.HIT_SECONDS then set(mob, "r") end
        elseif distance < 1.8 then
            if math.random() < 0.3 then say(mob, 6) end
            mob.landed = false
            set(mob, "a")
        else
            walk(mob, heading(mob, target.spot), between(Config.SPRINT), dt)
        end
        return true
    end

    -- A smiling one: strolls around, and comes for whoever is near.
    local target, distance = prey(mob, Config.SEES)
    if target and now > mob.calmUntil then
        if distance <= Config.TRANSFORM_AT then change(mob) return true end
        if mob.state ~= "w" then set(mob, "w") end
        walk(mob, heading(mob, target.spot), Config.WALK, dt)
        if distance <= Config.TALKS_AT and now > mob.talkAt and now > quietUntil then   -- one after the other
            mob.talkAt, quietUntil = now + math.random(14, 30), now + 5
            say(mob, math.random(4))
        end
        return true
    end
    if mob.goal and (flat(mob, mob.goal) < 1.5 or mob.stuck > 3) then mob.goal, mob.rest = nil, now + math.random(3, 12) end
    if not mob.goal and now > (mob.rest or 0) then
        local a = math.random() * 2 * math.pi
        mob.goal = { x = mob.x + math.cos(a) * 2500, y = mob.y + math.sin(a) * 2500, z = mob.z }
    end
    if mob.goal then
        if mob.state ~= "w" then set(mob, "w") end
        walk(mob, heading(mob, mob.goal), Config.WALK * 0.7, dt)
    elseif mob.state ~= "i" then
        set(mob, "i")
    end
    return true
end

local function wanted()
    local outside = 0
    for _, one in ipairs(people) do if one.out then outside = outside + 1 end end
    local count = between(Config.HOW_MANY) + between(Config.PER_FRIEND) * math.max(0, outside - 1)
    return math.min(18, math.floor(count * (Config.AMOUNT[Host.amount] or 1) + 0.5))
end

-- They appear all over the map around everyone who is out, and wait outside while all are in the bunker.
local function anchor()
    local best, crowd
    for _, one in ipairs(people) do
        local spot = one.out and one.spot or nil
        if spot and not lastSky[one.key] then spot = nil end
        spot = spot or lastSky[one.key]
        if spot then
            local near = 0
            for _, mob in ipairs(mobs) do if flat(mob, spot) < 120 then near = near + 1 end end
            if not crowd or near < crowd then best, crowd = spot, near end
        end
    end
    return best
end
local function spawn(night)
    if not night or not Host.on or os.clock() < spawnAt then return end
    local outdoors = 0
    for _, mob in ipairs(mobs) do if not mob.home then outdoors = outdoors + 1 end end
    if outdoors >= wanted() then return end
    spawnAt = os.clock() + 1.5
    local around = anchor()
    if not around or #Sense.bunkers() == 0 then return end   -- without a known bunker nobody could be safe
    for _ = 1, 4 do
        local place = Sense.openPlace(around, Config.SPAWN_NEAR, Config.SPAWN_FAR, 120)
        if place then
            for _, one in ipairs(people) do if far(place, one.spot) < Config.SPAWN_NEAR * 0.8 then place = nil break end end
        end
        if place then return add(place) end
    end
end

-- Damage from a player, already checked for sense by the caller.
function Host.hurt(id, amount)
    for _, mob in ipairs(mobs) do
        if mob.id == id and mob.state ~= "d" and mob.state ~= "g" then
            mob.health = mob.health - math.max(0, math.min(150, amount))
            if mob.health <= 0 then
                set(mob, "d")
            elseif mob.form == "s" and mob.state ~= "t" then
                change(mob)   -- shooting one makes it angry
            end
            return true
        end
    end
    return false
end

-- Faraway trees -----------------------------------------------------------------------------------------------
local function growTrees()
    if not Host.trees then return end
    treeGoal = treeGoal or math.random(Config.TREES[1], Config.TREES[2])
    if #trees >= treeGoal or os.clock() < treeAt then return end
    treeAt = os.clock() + 1
    local around = anchor()
    if not around then return end
    for _ = 1, 3 do
        local place = Sense.openPlace(around, Config.TREE_NEAR, Config.TREE_FAR, 170)
        if place then
            for _, tree in ipairs(trees) do if flat(place, tree) < 70 then place = nil break end end
        end
        if place then
            local yaw = math.random(-180, 180)
            local a = math.rad(yaw)
            local front = { x = place.x + math.cos(a) * 300, y = place.y + math.sin(a) * 300 }
            local z = Sense.ground(front.x, front.y, place.z + 200, place.z - 200)
            -- The hollow must be free, or you couldn't walk in or out.
            if z and Sense.clear({ x = place.x, y = place.y, z = place.z + 110 }, { x = front.x, y = front.y, z = z + 110 }) then
                local tree = { id = #trees + 1, x = place.x, y = place.y, z = place.z, yaw = yaw, front = { x = front.x, y = front.y, z = z } }
                tree.room, tree.floor = Under.dig(tree)
                trees[#trees + 1] = tree
                Host.treeVersion = Host.treeVersion + 1
                return trees[#trees]
            end
        end
    end
end

local function comeOut(from)
    if #trees > 1 and math.random() < Config.TREE_TO_TREE then
        local other = from
        while other == from do other = trees[math.random(#trees)] end
        return other.front, other.yaw
    end
    for _ = 1, 12 do
        local base = trees[math.random(#trees)]
        local place = Sense.openPlace(base, 40, 200, 90)
        if place then return place, math.random(-180, 180) end
    end
    return from.front, from.yaw
end
local function travel(one, tree)
    if not tree.room or not Under.works then   -- no room under this one: it just takes you somewhere else
        local spot, yaw = comeOut(tree)
        return Under.put(one, spot.x, spot.y, spot.z + 110, yaw)
    end
    local built = one.player == Misery.player() and ready.host or ready[one.key]
    if not (ready.host and ready.host[tree.id]) or not (built and built[tree.id]) then return false end
    if not tree.visited then
        tree.visited = true
        if Host.on and math.random() < between(Config.GUEST) then
            local at = Rooms[tree.room].guest
            local guest = add({ x = tree.x + at[1], y = tree.y + at[2], z = tree.floor + at[3] })
            guest.home, guest.yaw = tree, at[4]
        end
    end
    Under.enter(one, tree)
end
local function walkIntoTrees()
    for _, one in ipairs(people) do
        for _, tree in ipairs(trees) do
            local d = flat(one.spot, tree)
            if one.out and math.abs(one.spot.z - tree.z) < 350 then
                if d < 5 and not warned[one.key] then
                    warned[one.key] = true
                    Misery.note(one.mod and "This tree is hollow, and it goes down a long way. Jump in." or "This tree is hollow. You need the Night Smilers mod to go in.", one.player)
                end
                if one.mod and d < 1.15 and os.clock() > (travelled[one.key] or 0) then
                    local went = travel(one, tree) ~= false
                    travelled[one.key], peopleAt = os.clock() + (went and 6 or 2), -100
                    if not went then Misery.note("You can't see the bottom yet. Try again in a moment.", one.player) end
                    break
                end
            end
        end
    end
end

-- Everything ----------------------------------------------------------------------------------------------------
local lastTick, rescued
function Host.tick()
    local now = os.clock()
    local dt = math.min(0.3, now - (lastTick or now))
    lastTick = now
    lookAtPeople()
    hour = Sense.hour()
    local night = hour ~= nil and Sense.isNight(hour)

    local fallen = Progress.bombs()
    if bombs and fallen ~= bombs then   -- a new map
        Under.empty(people)
        mobs, trees, treeGoal, lastSky = {}, {}, nil, {}
        Host.treeVersion = Host.treeVersion + 1
    end
    bombs = fallen

    if Host.on and wasNight ~= nil and night ~= wasNight then tellAll(night and "It's getting dark. They are out there, and they are smiling." or "The sun is up. They are leaving.") end
    wasNight = night

    local kept = {}
    for _, mob in ipairs(mobs) do
        if not Host.on and mob.state ~= "g" and not mob.stay then set(mob, "g") end
        local keep = think(mob, dt, night)
        if keep and mob.state ~= "d" and mob.state ~= "g" and Sense.isBunker(mob.x, mob.y, mob.z) then keep = false end
        if mob.emptyAt and now - mob.emptyAt > 60 then keep = false end
        if keep and #people > 0 and not mob.home then   -- too far from everyone: a new one appears closer by
            local closest = math.huge
            for _, one in ipairs(people) do closest = math.min(closest, flat(mob, one.out and one.spot or lastSky[one.key] or one.spot)) end
            if closest > 200 then keep = false end
        end
        if keep then kept[#kept + 1] = mob end
    end
    mobs = kept
    spawn(night)
    growTrees()
    walkIntoTrees()
    Under.tick(people, comeOut)
    if not rescued and #people > 0 then
        for _, one in ipairs(people) do if one.player == Misery.player() then rescued = true Under.rescue(one) end end
    end
    Harm.tick()
end

function Host.clearTrees() Under.empty(people) trees, treeGoal = {}, nil Host.treeVersion = Host.treeVersion + 1 end
function Host.mobs() return mobs end
function Host.trees_() return trees end
function Host.hour() return hour end
function Host.people() return people end

-- For trying things out: one right in front of the host, at any time of the day.
function Host.testMob()
    local me = Misery.player()
    local spot = Sense.spot(Sense.pawn(me))
    if not spot then return "You are not in the game yet." end
    for distance = 14, 26, 3 do
        for _ = 1, 8 do
            local place = Sense.openPlace(spot, distance, distance + 3, 60)
            if place then add(place, os.clock() + 180) return "One is " .. math.floor(far(place, spot)) .. " m away. It stays for 3 minutes." end
        end
    end
    return "No room here. Go outside, into the open."
end

function Host.forget()
    ready, rescued, quietUntil = {}, nil, 0
    Under.forget()
    mobs, trees, hasMod, people, peopleAt, wasNight, treeGoal, bombs, hour = {}, {}, {}, {}, -100, nil, nil, nil, nil
    lastSky, warned, travelled, lastTick = {}, {}, {}, nil
    Host.treeVersion = Host.treeVersion + 1
    Harm.forget()
end

return Host
