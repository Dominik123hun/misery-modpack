# MISERY Modpack: rules for every mod in here

Decided by the owner. They count for every new mod and every change.

1. **Keep the game's own progression.** Nothing strong at the start: no good loot, no weapons, no skips
   that a new save couldn't earn. Strong things unlock with the bombs survived. Use `kit/progress.lua`:
   `Progress.level()` is 0 on a new save and 1 after 15 bombs, `Progress.grow(first, full)` goes along with it.
   Creatures and traps grow the same way: weak at first.
2. **Loot comes from the game's own containers**, so the game decides what is in them. Good ones are a small chance.
3. **Menus sit in the Escape menu, below Settings** (`kit/menu.lua`). No keys: F1 to F12 are emotes in this game.
4. **Everyone sees the same.** The host decides, the others ask (`kit/link.lua`). Nobody may be hurt by something
   his PC doesn't show. In the bunker players are safe.
5. **Own art in the game's style**: few sides, limbs in separate tapered pieces, blotchy photo-like pictures with
   big pixels, dirt and light painted in. No copies of the game's or anyone else's characters.
6. **Say what isn't tested.** A mod that has never run in the real game gets `"early": true` in its `mod.json`,
   so it starts switched off in the launcher.

How things work: `tools/build.py` packs the mods and writes `pack.json`. A released version never changes, so raise
`version` in `mod.json` (and `Scripts/version.lua`) first. Tests: `python3 test/gnome.py`, `test/skip.py`,
`test/smilers.py`, `test/templates.py` and `launcher/tests/run.sh`. Writing Lua for this game: check `IsValid()` right before
every use, and never use `LoopAsync` or other threads.
