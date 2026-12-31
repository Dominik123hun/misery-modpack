# MISERY Modpack

Our mods for the co-op game [MISERY](https://store.steampowered.com/app/2119830), and a small launcher that sets everything up.

![The launcher](docs/launcher.png)

## Play

1. Download **[MiseryModpack.exe](https://github.com/Dominik123hun/misery-modpack/raw/main/MiseryModpack.exe)** and put it anywhere, such as your desktop.
2. Open it and press **PLAY**. It installs what is missing, updates the mods and starts the game through Steam.

Everyone who plays together does the same, so everyone has the same mods.

Windows may say "Windows protected your PC", because the launcher isn't signed by a company. Press **More info**, then **Run anyway**. If your antivirus removes `dwmapi.dll`, add an exception for the game's `Win64` folder. That file is what loads the mods.

Want the normal game? Press **Play without mods**, or **Setup**, **Remove all mods from the game**.

## The mods

| Mod | What it does | Who needs it |
|---|---|---|
| Gnome Sorter | A gnome keeps the bunker's storage sorted. Esc, then Gnome. | The host. Friends need it to use the menu. |
| Skip Shining | Everyone votes, and the bomb falls early. Esc, then Skip Shining. | Everyone |

They are early versions. The launcher copies your saves before every start (Setup, Open the copies).

## Make your own

The launcher's **Make mods** page makes a small mod that already works, puts it in the game, shows what it prints, and shares it. See [How to make mods](docs/making-mods.md).

## What is in here

- `pack.json`: the list the launcher reads: mods, versions, what's new, checksums
- `mods/`: the mod files that the launcher downloads
- `mods-src/`: the source of the mods, `kit/`: the parts they share
- `launcher/`: the source of the launcher (C#)
- `test/`: tests that run the mods against a pretend game
- `tools/build.py`: packs the mods and writes `pack.json`

The launcher downloads [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) 4.0.0 from its own release page and checks it before installing. Parts of the mods are adapted from [MISERY Mod Hub](https://github.com/SkillerDankOP/misery-mod-hub) and [Storage Overhaul](https://github.com/SkillerDankOP/misery-storage-overhaul) by SkillerDankOP (MIT, see [the license](kit/LICENSE-ThirdParty.txt)). This is a fan project and not made by the developers of MISERY.
