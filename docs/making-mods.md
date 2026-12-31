# How to make mods

Mods are written in Lua. You don't need to know it to start: make a mod from a template and change small things.

## Your first mod

1. Open the launcher, then **Make mods**, then **New mod**. Give it a name and start from **Message on screen**.
2. Press **Edit code**. Find the line with `Misery.note(` and change the text between the quotes. Save.
3. Press **Test in game** and load your save. Your message shows up on screen.
4. The box at the bottom shows what your mod prints, and any mistakes in the code with their line number.

Your mods are in `Documents\MISERY Mods`, one folder each. The code is in `Scripts\main.lua`.

## A page in the Escape menu

Start from **Page in the Escape menu**. A page has a title, a text and buttons:

```lua
local function firstPage()
    return {
        title = "My Mod",
        text = function() return "This text updates by itself." end,
        buttons = {
            { "Say hello", function() Misery.note("Hello!") end },
        },
    }
end
```

After something on a button changes, call `Menu.redraw()`. To open another page, call `Menu.show(otherPage)`.

## What the kit can do

| Line | What you get |
|---|---|
| `Misery.note("text")` | A small message on your screen |
| `Misery.note("text", one.player)` | The same on another player's screen (host only) |
| `Misery.say("MyMod", "text")` | A line in the launcher's log |
| `Misery.players()` | Everyone in the game, with `name`, `controller` and `player` (host only) |
| `Misery.isHost()` | `true` on the host's PC and when playing alone |
| `Misery.inBunker(player)` | `true`, `false`, or `nil` when it can't tell |
| `Progress.level()` | How far the save is: 0 when new, 1 after 15 bombs (`local Progress = require("progress")`) |
| `Progress.grow(2, 8)` | A number that starts at 2 and grows to 8 with the bombs survived |
| `Misery.first("BP_GlobalManager_C")` | The first object of a game class |
| `Misery.all("BP_SGKController_C")` | All objects of a game class |

Two rules keep the game from crashing:

- Objects disappear at any moment. Check `Misery.valid(object)` right before you use one you kept.
- Do game things only inside `step` or a button. Don't use `LoopAsync` or `ExecuteWithDelay`.

Our rule for the pack: nothing strong at the start of a save. Use `Progress.grow` for damage, loot and numbers.

## Share it

Press **Share**, write what's new, then pick one:

- **Make a file for a friend**: send the zip. Your friend opens the launcher and presses **Add a mod from a file**.
- **Put it in the modpack**: the launcher prepares a folder and opens GitHub. Drag everything from that folder onto the page and press **Commit changes**. Everyone gets the mod the next time they open the launcher.

Only people who may change this repository can put mods in the pack. The owner adds them under Settings, Collaborators.

To change a mod that is already in the pack, press **New mod** and start from **A copy of** it.

## More

- [UE4SS Lua documentation](https://docs.ue4ss.com/)
- The source of our own mods: [mods-src](../mods-src)
