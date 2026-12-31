GnomeSorter 0.6.0 for MISERY

Needs UE4SS 4.0.0 or newer. Works solo and in co-op.
The host needs it, because the sorting runs on the host's PC.
Friends only need it if they want to use the Gnome menu too. Then everyone needs 0.6.0 or newer.

INSTALL
Back up your save: %LOCALAPPDATA%\MISERY\Saved
With the MISERY Modpack launcher: it does all of this for you.
From the Workshop: MISERY Mod Hub loads it. Run the Hub's Install.cmd once.
By hand: copy the GnomeSorter folder into
  steamapps\common\MISERY\MISERY\Binaries\Win64\ue4ss\Mods

USE
He starts by himself, about 15 seconds after your save loads, and keeps sorting.
Press Esc and pick Gnome, below Settings:
  Sorting       on or off
  Walking       he walks to the container first, then the items move
  Containers    choose which types go in each one, as many as you like, or skip it
  Item rules    every item that has its own rule
Inside a container, "Items in here" gives one item its own rule:
  Automatic, Always in here, Never move, or Things to sell.
He waits while that page or your inventory is open.

WHERE THINGS GO
1. The item's own rule
2. What you chose for a container in the menu
3. The container's name: food, drinks and plants in the fridge or cooling box, weapons, magazines and
   ammo in military boxes, clothes in wardrobes, resources in storage or wooden boxes, artifacts in the safe
4. Otherwise the container that already holds most of that type. If there is none, he picks one.
He never touches bags, stoves, planters or generators.

Your choices are kept for each save. When you move a container, its choices move with it.
Standard places can be changed in Scripts\config.lua.

WALKING
He walks when he is free: not in his wheel and not carried. In the wheel, or when he gets stuck,
the items still get sorted, just without the walk.
