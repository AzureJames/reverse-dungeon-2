# Credits

Every third-party asset this prototype uses, with the license line each one
needs to ship. Keep this file with any distribution: the CC-BY and OGA-BY
entries *require* the credit below, the CC0 entries ask for it but do not.

## Art

https://opengameart.org/content/tower-defense-prototyping-assets-4-monsters-some-tiles-a-background-image

https://opengameart.org/content/flying-dragon-rework

add: https://opengameart.org/content/lpc-medieval-fantasy-character-sprites
add: https://opengameart.org/content/four-characters-my-lpc-entries

**Isometric 64x64 Outside Tileset** - Yar - CC-BY 3.0
https://opengameart.org/content/isometric-64x64-outside-tileset
`content/iso-64x64-outside.png` - the town ground and the walk-out lane.

**Isometric 64x64 Medieval Building Tileset** - Seth Galbraith - CC-BY 3.0
https://opengameart.org/content/isometric-64x64-medieval-building-tileset
`content/iso-64x64-building.png` - the floor/wall/roof tiles (the house, the
dungeon). `content/house1.png`, `content/house1c.png`, `content/blacksmith.png`
are the town buildings assembled from this set. Designed to pair with Yar's
outside tiles above.

**Knight Orc** - marcintokarski - OGA-BY 3.0
https://opengameart.org/content/knight-orc
`content/Walking/`, `content/Staying/`, `content/Attacking/`, `content/Dying/`,
`content/TakingDamage/` - the keeper's 8-direction sets (walking and standing
are wired; the rest wait for a beat that needs them).

**Zombie Sprites** - Clint Bellanger - CC-BY 3.0
https://opengameart.org/content/zombie-sprites
`content/zombie_0.png` - one sheet, 128x128 frames, 8 directions, 36 frames
each: stance 4, lurch 8, slam 4, bite 4, block 2, hit-and-die 6,
critical-death 8. In use: the zombie species' camera-facing stance loop
(row 6 south, 4 fps) renders in the dungeon view; the lurch, attack and death
sets wait for their beats.

**64x64 isometric roguelike tiles** - RLTiles (http://rltiles.sf.net), compiled
by Mitsuhiro Itakura; uploaded to OpenGameArt by MedicineStorm - CC-BY 3.0
https://opengameart.org/content/64x64-isometric-roguelike-tiles
`content/rltiles-pack/` - the per-branch wall/door atlases plus the all-sheet
(monsters, classes, items, effects). In use: the playback party's three
archetype faces (fighter r10c0, rogue r7c12, priest r10c1) and the monster
species' bodies (goblin r7c9, wolf r8c7, slime r11c0), and the dungeon's
three still pools (magma r4c7, water r4c8, cyan r4c9); the branch atlases wait.
Required notice, printed here per the pack's instructions:
"Part of (or All) the graphic tiles used in this program is the public domain
roguelike tileset 'RLTiles'. You can find the original tileset at:
http://rltiles.sf.net"
(If any tile is ever altered, add the instructed line: "Some of the tiles have
been modified by <name>.")

**Dark Ruins Tilesets - Isometric** - Cethiel - CC0
https://opengameart.org/content/dark-ruins-tilesets-isometric
`content/Isometric - Dark Ruins/` - 21 ruined-stonework pieces (wall runs,
gates, the colonnade circle, rubble). In use: the dungeon dressing (the
`DRESSING` table in `world/dungeon.gd`).

**496 RPG Icons** - CC0
`496_RPG_icons_cc0/` - the 34x34 icon pack; used at 32px with nearest filtering
for the BUILD sidebar's trap/item/lock cards and monster stat footers.

## Fonts

**MedievalSharp** - Robert E. Leuschke - free for personal and commercial use
https://www.1001fonts.com/medievalsharp/
`content/MedievalSharp-Regular.ttf` - the project's face, carried by the project
theme (`ui/theme.tres`): every label, panel, and button, plus the labels the map
draws itself.

## Audio

**RPG Sound Pack** - artisticdude - CC0
https://opengameart.org/content/rpg-sound-pack
`content/RPG Sound Pack/` - every cue in `content/sfx.json` maps into this pack.

## Not in the repo yet

**Isometric Hero and Heroine** - Clint Bellanger - CC-BY 3.0
https://opengameart.org/content/isometric-hero-and-heroine
The Flare hero/heroine bases (8 directions, 128x128 frames, layered armor /
weapons / heads; the party-sprite candidate). Page's additional credits:
distressed leather by D. Sharon Pruitt (CC-BY); a few weapons loosely inspired
by Naraphim (CC-BY-SA).
