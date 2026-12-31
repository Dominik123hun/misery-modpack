-- Notices when this PC's player hits one of them. The game doesn't know them, so there are three ways:
-- 1. the damage the game gives to whatever a bullet hit, 2. the line it checks for every shot,
-- 3. for knives, axes and fists: an attack with one of them right in front of you.
local Misery = require("misery")
local Sense  = require("sense")
local Harm   = require("harm")
local Config = require("config")
local valid, try = Misery.valid, Misery.try

local Shots = { count = { damage = 0, line = 0, close = 0 } }
local figures, near = {}, false        -- what this PC draws: { id, x, y, z, high, address }
local lines, hurts, ambient = {}, {}, {}
local pressed, releasedAt, swingAt, lastLine, eye = false, -100, -100, -100, nil

local LINES = { "LineTraceSingle", "LineTraceMulti", "LineTraceSingleForObjects", "LineTraceMultiForObjects", "LineTraceSingleByProfile", "LineTraceMultiByProfile", "SphereTraceSingle", "SphereTraceMulti" }

local function vector(param) local v = param:get() return { x = v.X + 0, y = v.Y + 0, z = v.Z + 0 } end

function Shots.start()
    for _, name in ipairs(LINES) do
        pcall(RegisterHook, "/Script/Engine.KismetSystemLibrary:" .. name, function(_, _, from, to)
            if not near or Sense.tracing or not eye or #lines > 60 then return end
            pcall(function()
                local a, b = vector(from), vector(to)
                local long = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 + (b.z - a.z) ^ 2)
                if long < 1000 or (a.x - eye.x) ^ 2 + (a.y - eye.y) ^ 2 + (a.z - eye.z) ^ 2 > 300 ^ 2 then return end
                -- Lines that also come while nobody shoots belong to something else, such as aiming.
                local kind = name .. math.floor(long / 200)
                if not pressed and os.clock() - releasedAt > 0.5 then ambient[kind] = (ambient[kind] or 0) + 1 return end
                if (ambient[kind] or 0) < 3 then lines[#lines + 1] = { from = a, to = b, long = long } end
            end)
        end)
    end
    for _, name in ipairs({ "ApplyDamage", "ApplyPointDamage" }) do
        pcall(RegisterHook, "/Script/Engine.GameplayStatics:" .. name, function(_, target, amount)
            if not near or Harm.busy then return end
            pcall(function()
                local address, points = target:get():GetAddress(), amount:get() + 0
                for _, figure in ipairs(figures) do if figure.address == address then hurts[#hurts + 1] = { id = figure.id, amount = points } end end
            end)
        end)
    end
end

function Shots.see(list, isNear) figures, near = list, isNear end

-- How a line passes one of them: the distance along it and the height it hits, or nil.
local function passes(line, figure)
    local ux, uy, uz = (line.to.x - line.from.x) / line.long, (line.to.y - line.from.y) / line.long, (line.to.z - line.from.z) / line.long
    local across = ux * ux + uy * uy
    if across < 1e-6 then return nil end
    local along = ((figure.x - line.from.x) * ux + (figure.y - line.from.y) * uy) / across
    if along < 0 or along > line.long then return nil end
    local dx, dy, z = line.from.x + ux * along - figure.x, line.from.y + uy * along - figure.y, line.from.z + uz * along - figure.z
    if dx * dx + dy * dy > 34 ^ 2 or z < 0 or z > figure.high then return nil end
    return along, z
end

local function button(controller, name) return try(function() return controller:IsInputKeyDown({ KeyName = FName(name) }) end) == true end

-- hit(id, damage) is called for everything that connected.
function Shots.tick(controller, hit)
    if not near or not valid(controller) then lines, hurts, pressed = {}, {}, false return end
    local now = os.clock()
    local camera = try(function() return controller.PlayerCameraManager end)
    eye = valid(camera) and try(function() local v = camera:GetCameraLocation() return { x = v.X + 0, y = v.Y + 0, z = v.Z + 0 } end) or nil
    local busy = try(function() return controller.bShowMouseCursor end) == true
    local down = not busy and (button(controller, "LeftMouseButton") or button(controller, "Gamepad_RightTrigger"))
    if down and not pressed then swingAt = now + 0.22 end
    if pressed and not down then releasedAt = now end
    pressed = down

    for _, one in ipairs(hurts) do
        if one.amount > 0 then
            Shots.count.damage = Shots.count.damage + 1
            hit(one.id, one.amount)
        end
    end
    if #hurts > 0 then lastLine = now end
    hurts = {}

    for _, line in ipairs(Shots.count.damage == 0 and lines or {}) do   -- when the game does its own damage, that is enough
        local target, along, height
        for _, figure in ipairs(figures) do
            local a, z = passes(line, figure)
            if a and (not along or a < along) then target, along, height = figure, a, z end
        end
        if target then
            local k = along / line.long
            local at = { x = line.from.x + (line.to.x - line.from.x) * k, y = line.from.y + (line.to.y - line.from.y) * k, z = line.from.z + (line.to.z - line.from.z) * k }
            if Sense.clear(line.from, at) then
                Shots.count.line, lastLine = Shots.count.line + 1, now
                hit(target.id, height > target.high * 0.84 and Config.HEAD_DAMAGE or Config.SHOT_DAMAGE)
            end
        end
    end
    lines = {}

    if eye and swingAt > 0 and now >= swingAt then
        swingAt = down and now + 0.7 or -100   -- holding the button keeps swinging
        if now - lastLine > 0.3 then
            local yaw = try(function() return camera:GetCameraRotation().Yaw + 0 end) or 0
            local best, distance
            for _, figure in ipairs(figures) do
                local d = math.sqrt((figure.x - eye.x) ^ 2 + (figure.y - eye.y) ^ 2)
                local off = math.abs((math.deg(math.atan(figure.y - eye.y, figure.x - eye.x)) - yaw + 180) % 360 - 180)
                if d < 230 and off < 50 and math.abs(eye.z - figure.z - 150) < 160 and (not distance or d < distance) then best, distance = figure, d end
            end
            if best then
                Shots.count.close = Shots.count.close + 1
                hit(best.id, Config.MELEE_DAMAGE)
            end
        end
    end
end
function Shots.forget() figures, near, lines, hurts, pressed, eye = {}, false, {}, {}, false, nil end

return Shots
