-- Sends a free gnome on foot to the containers. Purely for show: when he can't get there,
-- the items move anyway.
local Game = require("game")
local Walker = {}

local CLOSE_CM, STUCK_SECONDS, TRIP_SECONDS, SEEN_METERS, REST_SECONDS = 170, 2.5, 15, 45, 180
local state = { fails = 0, restUntil = 0 }

function Walker.set(gnome) -- gnome: { actor, class } or nil
    if gnome and state.gnome and Game.valid(state.gnome.actor) and state.gnome.actor:GetAddress() == gnome.actor:GetAddress() then return end
    state.gnome, state.home, state.goal, state.fails, state.restUntil = gnome, nil, nil, 0, 0
end

function Walker.gnome() return state.gnome and Game.valid(state.gnome.actor) and state.gnome or nil end
function Walker.resting() return os.clock() < state.restUntil end

-- Only worth it while a player can see him.
function Walker.ready(player, things)
    local gnome = Walker.gnome()
    if not gnome or Walker.resting() or not Game.gnomeIsFree(gnome, things) then return false end
    local spot, eyes = Game.spotOf(gnome.actor), Game.playerSpot(player)
    return spot ~= nil and eyes ~= nil and Game.meters(spot, eyes) <= SEEN_METERS
end

local function flatDistance(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2) end

function Walker.go(spot)
    local gnome = Walker.gnome()
    local at = gnome and Game.spotOf(gnome.actor)
    if not at then return false end
    state.home = state.home or { X = at.X, Y = at.Y, Z = at.Z }
    -- Aim for the floor just in front of the container, not its middle.
    local away, goal = flatDistance(at, spot), { X = spot.X, Y = spot.Y, Z = at.Z }
    if away > 120 then
        goal.X = spot.X + (at.X - spot.X) / away * 100
        goal.Y = spot.Y + (at.Y - spot.Y) / away * 100
    end
    local now = os.clock()
    state.goal, state.target, state.startedAt, state.closest, state.closerAt = goal, spot, now, away, now
    if away <= CLOSE_CM then return true end
    return Game.walkTo(gnome.actor, goal)
end

-- "walking", "there" or "stuck"
function Walker.poll()
    local gnome, now = Walker.gnome(), os.clock()
    local at = gnome and Game.spotOf(gnome.actor)
    if not at or not state.goal then return "stuck" end
    local away = flatDistance(at, state.target)
    if away <= CLOSE_CM or flatDistance(at, state.goal) <= 60 then
        state.fails, state.goal = 0, nil
        return "there"
    end
    if away < state.closest - 25 then state.closest, state.closerAt = away, now end
    if now - state.closerAt > STUCK_SECONDS or now - state.startedAt > TRIP_SECONDS then
        state.goal, state.fails = nil, state.fails + 1
        if state.fails >= 3 then state.fails, state.restUntil = 0, now + REST_SECONDS end
        return "stuck"
    end
    return "walking"
end

function Walker.goHome()
    local gnome, home = Walker.gnome(), state.home
    state.home, state.goal = nil, nil
    if gnome and home then Game.walkTo(gnome.actor, home) end
end

return Walker
