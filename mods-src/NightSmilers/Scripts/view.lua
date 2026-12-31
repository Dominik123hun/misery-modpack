-- Draws what the host says is out there, on every PC: moves the figures smoothly and lets them walk.
local Body   = require("body")
local Voice  = require("voice")

local View = {}
local shown, woods = {}, {}      -- creatures by id, trees by id
local SEEN = 160                 -- meters

local function ease(from, to, k) return from + (to - from) * k end
local function turnTo(from, to, k) return from + ((to - from + 180) % 360 - 180) * k end

-- list: { id, look, size, form, state, x, y, z, yaw }
function View.update(list)
    local alive = {}
    for _, mob in ipairs(list) do
        alive[mob.id] = true
        local one = shown[mob.id]
        if not one or one.look ~= mob.look then
            if one then Body.put(one.figure) end
            one = { x = mob.x, y = mob.y, z = mob.z, yaw = mob.yaw, phase = math.random() * 6, look = mob.look, since = os.clock() }
            shown[mob.id] = one
        end
        if one.state ~= mob.state then one.state, one.since = mob.state, os.clock() end
        if mob.say ~= one.say then
            if one.say ~= nil then one.speak = mob.say % 10 end   -- not what it said before it came into sight
            one.say = mob.say
        end
        one.form, one.size, one.tx, one.ty, one.tz, one.tyaw = mob.form, mob.size, mob.x, mob.y, mob.z, mob.yaw
    end
    for id, one in pairs(shown) do
        if not alive[id] then
            Body.put(one.figure)
            shown[id] = nil
        end
    end
end
function View.trees(list)
    for _, tree in pairs(woods) do Body.put(tree.figure) Body.put(tree.place) end
    woods = {}
    for _, tree in ipairs(list) do woods[tree.id] = { x = tree.x, y = tree.y, z = tree.z, yaw = tree.yaw, room = tree.room, floor = tree.floor } end
end
-- Which hidden places are built on this PC, such as "1,3". Nobody may fall into one that isn't there yet.
function View.ready()
    local list = {}
    for id, tree in pairs(woods) do if tree.room and Body.alive(tree.place) then list[#list + 1] = id end end
    table.sort(list)
    return #list > 0 and table.concat(list, ",") or "0"
end

local function swing(name, one, amount, bend) return math.sin(one.phase + (name == "R" and math.pi or 0)) * amount + (bend or 0) end

local function pose(one, moving)
    local figure, age = one.figure, os.clock() - one.since
    local legs, arms
    if one.form == "b" then
        legs, arms = moving and 42 or 5, moving and 26 or 6
        local reach = one.state == "a" and 95 - math.abs(math.min(age, 0.7) - 0.35) * 200 or (moving and 45 or 18)
        for _, side in ipairs({ "L", "R" }) do
            local leg, arm = swing(side, one, legs), reach - swing(side, one, arms)
            Body.pose(figure, "leg" .. side, leg)
            Body.pose(figure, "shin" .. side, moving and -28 - swing(side, one, -24) or -10, 0, leg)
            Body.pose(figure, "arm" .. side, arm, side == "L" and 6 or -6)
            Body.pose(figure, "fore" .. side, 24, 0, arm)
        end
        local shake = math.sin(os.clock() * 31) * 4
        Body.pose(figure, "head", 6 + (one.state == "a" and 10 or 0), shake)
        Body.pose(figure, "jaw", -14 - math.abs(math.sin(os.clock() * 7)) * 12, shake)
        return
    end
    local long = one.look:find("^granny") or one.look:find("^nurse") or one.look:find("^soldier")
    legs, arms = moving and (long and 9 or 17) or 0, moving and 10 or 0
    for _, side in ipairs({ "L", "R" }) do
        local leg, arm = swing(side, one, legs), -swing(side, one, arms)
        Body.pose(figure, "leg" .. side, leg)
        Body.pose(figure, "shin" .. side, moving and math.min(0, -9 + swing(side, one, 11)) or 0, 0, leg)
        Body.pose(figure, "arm" .. side, arm)
        Body.pose(figure, "fore" .. side, 7, 0, arm)
    end
    local talking = Voice.talking(one)
    local tilt = one.state == "t" and math.sin(os.clock() * 48) * 26 or math.sin(os.clock() * 0.4 + one.phase * 0.1) * 13   -- a slow, curious tilt; then it shakes
    Body.pose(figure, "head", one.state == "t" and -20 or talking and math.sin(os.clock() * 13) * 5 or 0, tilt)
end

-- Called many times a second. eye: where this player is. Returns what can be hit, and whether any is near.
function View.frame(dt, eye)
    local targets, near = {}, false
    for id, one in pairs(shown) do
        local distance = eye and math.sqrt((one.tx - eye.x) ^ 2 + (one.ty - eye.y) ^ 2) / 100 or 0
        local model = one.form == "b" and "beast" or one.look
        if one.figure and (one.figure.model ~= model or not Body.alive(one.figure) or distance > SEEN + 10) then
            Body.put(one.figure)
            one.figure = nil
        end
        if not one.figure and distance < SEEN then one.figure = Body.get(model, { x = one.tx, y = one.ty, z = one.tz }) end
        local gap = math.sqrt((one.tx - one.x) ^ 2 + (one.ty - one.y) ^ 2)
        local k = gap > 700 and 1 or math.min(1, dt * 9)
        local oldX, oldY = one.x, one.y
        one.x, one.y, one.z, one.yaw = ease(one.x, one.tx, k), ease(one.y, one.ty, k), ease(one.z, one.tz, k), turnTo(one.yaw, one.tyaw, k)
        local moved = math.sqrt((one.x - oldX) ^ 2 + (one.y - oldY) ^ 2)
        if k < 1 then one.phase = one.phase + moved / (one.form == "b" and 62 or 34) end
        if one.speak then
            Voice.speak(one, one.speak, distance)
            one.speak = nil
        end
        if one.figure then
            local age, drop, fall = os.clock() - one.since, 0, 0
            if one.state == "d" then fall, drop = -88 * math.min(1, age / 0.45) ^ 2, math.max(0, age - 4) * 25 end
            if one.state == "g" then drop = age * 110 end
            Body.move(one.figure, one.x, one.y, one.z - drop, one.yaw, fall, (one.size or 100) / 100)
            Body.light(one.figure, distance < 4 and 1.5 or distance < 15 and 1.2 or 1)   -- your lamp reaches the near ones
            if distance < 70 and one.state ~= "d" then pose(one, one.state == "w" or one.state == "r" or one.state == "l") end
            if one.state ~= "d" and one.state ~= "g" then
                targets[#targets + 1] = { id = id, x = one.x, y = one.y, z = one.z, high = one.form == "b" and 212 or 188, address = one.figure.address }
            end
        end
        if distance < 120 then near = true end
    end
    for _, tree in pairs(woods) do
        local distance = eye and math.sqrt((tree.x - eye.x) ^ 2 + (tree.y - eye.y) ^ 2) / 100 or 0
        if tree.figure and not Body.alive(tree.figure) then tree.figure = nil end
        if not tree.figure and distance < 500 then
            tree.figure = Body.get("tree", tree)
            if tree.figure then Body.move(tree.figure, tree.x, tree.y, tree.z, tree.yaw, 0, 1) end
        end
        if tree.figure then Body.light(tree.figure, 1) end
        if tree.room then
            if tree.place and not Body.alive(tree.place) then tree.place = nil end
            if not tree.place and distance < 250 then tree.place = Body.get("room:" .. tree.room, { x = tree.x, y = tree.y, z = tree.floor }) end
            if tree.place then Body.light(tree.place, 2.6) end
        end
    end
    Voice.tick(eye)
    return targets, near
end

function View.actors()   -- for the host's own lines, which should pass through them
    local list = {}
    for _, one in pairs(shown) do if one.figure and Body.alive(one.figure) then list[#list + 1] = one.figure.actor end end
    return list
end
function View.count() local n = 0 for _ in pairs(shown) do n = n + 1 end return n end
function View.forget() shown, woods = {}, {} Body.forget() Voice.forget() end

return View
