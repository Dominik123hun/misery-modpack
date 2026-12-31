-- Settings for Night Smilers. The host's file counts for everyone. Distances are in meters, speeds in meters per second.
-- Two numbers mean: on the first nights, and after 15 bombs. In between it grows bit by bit.
return {
    NIGHT_START = 18, NIGHT_END = 6,          -- hours on the game's clock

    HOW_MANY = { 2, 8 },                      -- how many are out at once
    PER_FRIEND = { 0, 2 },                    -- this many more for every extra player outside
    AMOUNT = { few = 0.5, normal = 1, many = 1.75 },   -- the switch in the menu multiplies that
    SPAWN_NEAR = 40, SPAWN_FAR = 120,         -- how far from you they appear
    SEES = 90,                                -- from here on they walk towards you

    WALK = 1.3,                               -- slowly, always
    TRANSFORM_AT = 7,                         -- this close, they change
    SPRINT = { 5, 6.5 },
    GIVES_UP_AT = 45,                         -- or as soon as you are in the bunker

    HEALTH = { 60, 110 }, SCARY_HEALTH = { 100, 240 },
    HIT_DAMAGE = { 7, 18 }, HIT_SECONDS = 1.1,               -- what they do to you
    SHOT_DAMAGE = 34, HEAD_DAMAGE = 80, MELEE_DAMAGE = 25,   -- what you do to them, when the game doesn't say

    TREES = { 2, 3 },                         -- faraway trees on every map: between these two numbers
    TREE_NEAR = 60, TREE_FAR = 350,
    TREE_TO_TREE = 0.6,                       -- how often you come out at another tree, and not just somewhere
    GOOD_LOOT = { 0.05, 0.2 },                -- chance of a military body or a safe down there
    GUEST = { 0, 0.4 },                       -- chance that one of them is already down there

    TALKS_AT = 30,                            -- they talk to you from here on
}
