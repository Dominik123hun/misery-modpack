-- Builds the creatures and trees out of models.lua and the picture in art, and moves their parts.
-- Every PC builds its own. Nothing here is part of the game's own files.
local Misery = require("misery")
local Models = require("models")
local Rooms  = require("rooms")
local valid, try = Misery.valid, Misery.try

local Body = { problem = nil, brightness = 0.12 }
local free, spare, count = {}, {}, 0   -- finished figures that are not in use: per model, and in order
local pictures, materials = {}, {}
local MOST_SPARE = 10

local function why(text)
    if Body.problem ~= text then Misery.say("NightSmilers", "can't draw them: " .. text) end
    Body.problem = text
    return nil
end
local function find(path)
    local object = StaticFindObject(path)
    return valid(object) and object or nil
end

-- This mod's own folder, from the place Lua found this file in.
function Body.file(name)
    local file = package.searchpath and package.searchpath("models", package.path)
    return file and (file:gsub("[^/\\]+[/\\][^/\\]+$", "") .. name):gsub("/", "\\") or nil
end

local function getPicture(asker, name)
    if valid(pictures[name]) then return pictures[name] end
    local library, file = find("/Script/Engine.Default__KismetRenderingLibrary"), Body.file("art/" .. name .. ".png")
    if not library or not file then return why("the game has no way to load pictures") end
    local ok, result = pcall(function() return library:ImportFileAsTexture2D(asker, file) end)
    if not ok or not valid(result) then return why("the picture couldn't be loaded: " .. tostring(ok and file or result)) end
    pictures[name] = result
    return result
end

-- The engine's own materials for screens in the world: they show a picture on any shape, from both sides.
-- The masked one leaves out the empty parts of the picture, which the leaves need.
local function getMaterial(holes)
    local kind = holes and "Masked" or "Opaque"
    if valid(materials[kind]) then return materials[kind] end
    local widget = find("/Script/UMG.Default__WidgetComponent")
    local found = widget and try(function() return widget[kind .. "Material"] end)
    if not valid(found) then found = find("/Engine/EngineMaterials/Widget3DPassThrough_" .. kind .. ".Widget3DPassThrough_" .. kind) end
    materials[kind] = valid(found) and found or nil
    return materials[kind] or why("the material is missing")
end

local function place(x, y, z)
    return { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = x, Y = y, Z = z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
end

-- "clerk+miner" is the clerk's clothes with the miner's head.
local function partOf(look, name)
    local room = look:match("^room:(%w+)$")
    if room then return Rooms[room].body end
    local clothes, head = look:match("^(%w+)%+(%w+)$")
    if not clothes then return Models[look][name] end
    return name == "head" and Models[head].head or Models[clothes][name]
end
local function partNames(look)
    if look:find("^room:") then return { "body" } end
    local names = {}
    for name in pairs(Models[look:match("^%w+")]) do if name ~= "body" then names[#names + 1] = name end end
    table.sort(names)
    table.insert(names, 1, "body")   -- the first one carries the others
    return names
end

-- Is this a look that exists? Names come from another PC.
function Body.knows(look)
    local clothes, head = look:match("^(%w+)%+(%w+)$")
    return clothes ~= nil and Models[clothes] ~= nil and Models[clothes].legL ~= nil and Models[head] ~= nil and Models[head].head ~= nil
end

local shapes = {}
-- The lists the engine wants: corners, triangles, directions, places in the picture.
local function shape(model, part)
    local clothes, head = model:match("^(%w+)%+(%w+)$")
    if clothes then model = part == "head" and head or clothes end
    local key = model .. "." .. part
    if shapes[key] then return shapes[key] end
    local points, triangles, normals, places = {}, {}, {}, {}
    for _, surface in ipairs(partOf(model, part).surfaces) do
        local rows, columns, frame, down, numbers = table.unpack(surface)
        local first = #points
        for row = 0, rows - 1 do
            for column = 0, columns - 1 do
                local at = (row * columns + column) * 3
                points[#points + 1] = { X = numbers[at + 1], Y = numbers[at + 2], Z = numbers[at + 3] }
                normals[#normals + 1] = { X = 0, Y = 0, Z = 1 }   -- the light is painted in, so one direction will do
                places[#places + 1] = { X = frame[1] + (frame[3] - frame[1]) * column / (columns - 1), Y = frame[2] + (frame[4] - frame[2]) * down[row + 1] }
            end
        end
        for row = 0, rows - 2 do
            for column = 0, columns - 2 do
                local a = first + row * columns + column
                local b, c, d = a + 1, a + columns + 1, a + columns
                for _, corner in ipairs({ a, d, b, b, d, c }) do triangles[#triangles + 1] = corner end
            end
        end
    end
    shapes[key] = { points = points, triangles = triangles, normals = normals, places = places }
    return shapes[key]
end

local function build(model, asker, spot)
    local meshes, solid = find("/Script/ProceduralMeshComponent.ProceduralMeshComponent"), find("/Script/Engine.CapsuleComponent")
    local class, world = find("/Script/Engine.Actor"), try(function() return asker:GetWorld() end)
    if not meshes then return why("the game has no procedural meshes") end
    if not class or not valid(world) then return why("no world to put them in") end
    local base, image = getMaterial(model == "tree"), getPicture(asker, model:find("^room:") and "rooms" or "smilers")
    if not base or not image then return nil end
    local made, actor = pcall(function() return world:SpawnActor(class, { X = spot.x, Y = spot.y, Z = spot.z }, { Pitch = 0, Yaw = 0, Roll = 0 }) end)
    if not made or not valid(actor) then return why("the game refused a new figure: " .. tostring(actor)) end

    local figure = { model = model, actor = actor, parts = {}, address = actor:GetAddress() }
    local ok, problem = pcall(function()
        for _, name in ipairs(partNames(model)) do
            local x, y, z = 0, 0, 0
            local link = name
            while link do   -- everything hangs on the body; joints further out add up
                local joint = partOf(model, link).joint
                x, y, z, link = x + joint[1], y + joint[2], z + joint[3], partOf(model, link).parent
            end
            local at = name == "body" and place(spot.x, spot.y, spot.z) or place(x, y, z)
            local part = actor:AddComponentByClass(meshes, false, at, false)
            if not valid(part) then error("no part " .. name, 0) end
            local s = shape(model, name)
            -- The last switch exists only in newer engine versions.
            if not pcall(function() part:CreateMeshSection_LinearColor(0, s.points, s.triangles, s.normals, s.places, {}, {}, {}, {}, {}, false, false) end) then
                part:CreateMeshSection_LinearColor(0, s.points, s.triangles, s.normals, s.places, {}, {}, {}, {}, {}, false)
            end
            pcall(function() part:SetCollisionEnabled(0) end)
            if not figure.paint then
                figure.paint = part:CreateDynamicMaterialInstance(0, base, FName("None"))
                if not valid(figure.paint) then error("no paint", 0) end
                figure.paint:SetTextureParameterValue(FName("SlateUI"), image)
                pcall(function() figure.paint:SetVectorParameterValue(FName("BackColor"), { R = 0, G = 0, B = 0, A = 1 }) end)
                pcall(function() figure.paint:SetScalarParameterValue(FName("OpacityFromTexture"), 1) end)
            else
                part:SetMaterial(0, figure.paint)
            end
            figure.parts[name] = part
        end
    end)
    if not ok then
        pcall(function() actor:K2_DestroyActor() end)
        return why(tostring(problem))
    end
    local room = Rooms[model:match("^room:(%w+)$") or ""]
    if room then   -- plain boxes to stand on and bump into. Fixed ones, so friends see each other move correctly.
        local boxes, made = find("/Script/Engine.BoxComponent"), 0
        for _, s in ipairs(room.solids) do
            local ok = boxes and pcall(function()
                local box = actor:AddComponentByClass(boxes, false, place(s[1], s[2], s[3]), false)
                box:SetBoxExtent({ X = s[4], Y = s[5], Z = s[6] }, false)
                box:SetCollisionProfileName(FName("BlockAll"), false)
                pcall(function() box:SetMobility(0) end)
            end)
            if ok then made = made + 1 end
        end
        if made < #room.solids then
            pcall(function() actor:K2_DestroyActor() end)
            return why("the hidden places have no floor")
        end
    elseif model ~= "tree" and solid then   -- something for bullets to hit; people walk through it
        pcall(function()
            local hull = actor:AddComponentByClass(solid, false, place(0, 0, 95), false)
            hull:SetCapsuleSize(36, 95, false)
            hull:SetCollisionObjectType(2)
            hull:SetCollisionResponseToAllChannels(2)
            for _, channel in ipairs({ 2, 4, 5 }) do hull:SetCollisionResponseToChannel(channel, 0) end
            hull:SetCollisionEnabled(1)
            figure.hull = hull
        end)
    end
    count = count + 1
    if count == 1 then Misery.say("NightSmilers", "the first figure is built: " .. model) end
    Body.problem = nil
    return figure
end

function Body.alive(figure) return figure ~= nil and valid(figure.actor) end

local retryAt, nextAt = 0, 0
-- A figure of this model, a used one when there is one. nil when the game can't draw it.
function Body.get(model, spot)
    local list = free[model] or {}
    free[model] = list
    while #list > 0 do
        local figure = table.remove(list)
        for index, other in ipairs(spare) do if other == figure then table.remove(spare, index) break end end
        if Body.alive(figure) then
            pcall(function() figure.actor:SetActorHiddenInGame(false) end)
            if figure.hull then pcall(function() figure.hull:SetCollisionEnabled(1) end) end
            figure.light = nil
            return figure
        end
    end
    if os.clock() < retryAt or os.clock() < nextAt then return nil end
    nextAt = os.clock() + 0.12   -- one at a time, so the game doesn't stutter
    local asker = Misery.player()
    local figure = valid(asker) and build(model, asker, spot) or nil
    if not figure then retryAt = os.clock() + 10 end
    return figure
end
function Body.put(figure)
    if not Body.alive(figure) then return end
    if figure.model == "tree" or figure.model:find("^room:") then
        pcall(function() figure.actor:K2_DestroyActor() end)
        return
    end
    pcall(function() figure.actor:SetActorHiddenInGame(true) end)
    if figure.hull then pcall(function() figure.hull:SetCollisionEnabled(0) end) end
    free[figure.model] = free[figure.model] or {}
    table.insert(free[figure.model], figure)
    table.insert(spare, figure)
    if #spare > MOST_SPARE then   -- the oldest one goes for good
        local old = table.remove(spare, 1)
        for index, other in ipairs(free[old.model] or {}) do if other == old then table.remove(free[old.model], index) break end end
        if Body.alive(old) then pcall(function() old.actor:K2_DestroyActor() end) end
    end
end

function Body.move(figure, x, y, z, yaw, pitch, size)
    if size and figure.size ~= size then
        figure.size = size
        pcall(function() figure.actor:SetActorScale3D({ X = size, Y = size, Z = size }) end)
    end
    pcall(function() figure.actor:K2_SetActorLocationAndRotation({ X = x, Y = y, Z = z }, { Pitch = pitch or 0, Yaw = yaw, Roll = 0 }, false, {}, true) end)
end
-- Turns one part around its joint. Small changes are skipped. A part that hangs on another one moves
-- along with it: carried is how far that one is turned.
function Body.pose(figure, name, pitch, roll, carried)
    local part = figure.parts[name]
    if not part then return end
    local model = partOf(figure.model, name)
    carried, roll = carried or 0, roll or 0
    figure.poses = figure.poses or {}
    local last = figure.poses[name]
    if last and math.abs(last[1] - pitch) + math.abs(last[2] - roll) + math.abs(last[3] - carried) < 0.8 then return end
    figure.poses[name] = { pitch, roll, carried }
    if not valid(part) then return end
    pcall(function()
        if model.parent then
            local up, joint = partOf(figure.model, model.parent).joint, model.joint
            local c, s = math.cos(math.rad(carried)), math.sin(math.rad(carried))
            part:K2_SetRelativeLocationAndRotation({ X = up[1] + joint[1] * c - joint[3] * s, Y = up[2] + joint[2], Z = up[3] + joint[1] * s + joint[3] * c },
                { Pitch = pitch + carried, Yaw = 0, Roll = roll }, false, {}, true)
        else
            part:K2_SetRelativeRotation({ Pitch = pitch, Yaw = 0, Roll = roll }, false, {}, true)
        end
    end)
end
function Body.light(figure, k)
    k = k * Body.brightness
    if figure.light and math.abs(figure.light - k) < 0.004 then return end
    figure.light = k
    if valid(figure.paint) then pcall(function() figure.paint:SetVectorParameterValue(FName("TintColorAndOpacity"), { R = k, G = k, B = k, A = 1 }) end) end
end

function Body.forget() free, spare, pictures, materials, retryAt = {}, {}, {}, {}, 0 end

return Body
