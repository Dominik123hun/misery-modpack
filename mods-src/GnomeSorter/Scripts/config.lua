-- Everything you need day to day is in the game: Esc, then Gnome.
-- Change these only if you want different standard places. Save, then restart the game.
return {
    ALWAYS_ON = true,    -- he starts by himself and keeps working

    -- WHAT GOES WHERE, by container name. Anything you choose in the menu beats this list.
    -- Types: food, drinks, plants, ammo, weapons, magazines (and gun parts), gear, tools, medical,
    -- resources, sell (things traders buy), building, artifacts
    -- Other types go to the container that already holds most of them.
    JOBS = {
        food      = { "fridge", "cooling box" },
        drinks    = { "fridge", "cooling box" },
        plants    = { "fridge", "cooling box" },
        weapons   = { "military box" },
        magazines = { "military box" },
        ammo      = { "military box" },
        gear      = { "wardrobe" },
        resources = { "storage box", "wooden box" },
        artifacts = { "safe" },
    },

    -- Single items that should go somewhere special: item name = container name.
    -- Easier in the game: Gnome, Containers, pick one, Items in here.
    ITEMS = {
        -- ["vodka"] = "cabinet",
    },

    -- He never touches containers with these words in their name.
    SKIP_CONTAINERS = { "stove", "oven", "microwave", "grill", "mangal", "furnace", "smelter", "incinerator", "generator", "planter", "crop", "gnome", "dwarf" },

    GNOME_WORDS = { "gnome", "dwarf" },

    WALKING = true,          -- a free gnome walks to the containers (can be switched in the menu)
    SECONDS_PER_ITEM = 1.0,
    REST_SECONDS     = 10,   -- pause between two rounds through the bunker
    RADIUS_METERS    = 30,   -- also counts containers this close to you while you are in the bunker
    SHOW_NOTES       = true, -- short messages on your screen
}
