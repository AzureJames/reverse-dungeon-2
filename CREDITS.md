# Credits

This file records the third-party assets bundled with the repo. **Wired** assets
are listed first; **bundled but unwired** packs follow. Keep this file with any
distribution: the CC-BY / OGA-BY entries *require* the credit below, while the
CC0 entries ask for it but do not. Anything marked **flagged** still needs
confirmation before commercial distribution.

## Wired art and fonts

**Dungeon tiles** — `dungeon_tiles.png` (23×24 cells of 16×16). “Tower Defense
Prototyping Assets: 4 monsters, some tiles, a background image” by Stephen
“Redshrike” Challener, licensed **CC-BY 3.0 / OGA-BY 3.0**. Credit: “Stephen
Challener (Redshrike), hosted by OpenGameArt.org.” Used by `dungeon.tscn` and
the generated corridor connectors.
https://opengameart.org/content/tower-defense-prototyping-assets-4-monsters-some-tiles-a-background-image

**Creature sheet / Hoard sprite** — `roguelikecreatures.png` (8×9 cells of
16×16). “Roguelike Monsters” by Joe Williamson (**@JoeCreates**). The local
credit line is `monsters (@JoeCreates) Joe Williamson` in `credit.txt`, and the
source asks for a link to @JoeCreates when crediting. **Flagged:** no license
line is recorded locally and the listing did not expose one; confirm the license
before redistribution or commercial use.
https://opengameart.org/content/roguelike-monsters

**Sidebar icons** — a subset of `496_RPG_icons_cc0/` (“496 pixel art icons for
medieval/fantasy RPG”, repacked by MedicineStorm from 7Soul1’s CC0 /
public-domain sets), drawn at 32px with nearest filtering for the Monsters,
Traps, Items, and lock cards and at 14px for the three store tab chips. **CC0 /
public domain**; credit is optional.
https://opengameart.org/content/496-pixel-art-icons-for-medievalfantasy-rpg

**Dragon Whelp token** — `isometric-parts-02/flying_dragon-1.1/PNG/144x128/flying_dragon-red.png`,
the south-facing three-frame wing flap from “Flying Dragon Rework” 1.1 by
ZaPaper & Jordan Irwin (AntumDeluge), **CC BY 3.0**. Registered in
`scripts/ui/monster_art.gd` and drawn as an animated token by `UnitView`.
https://opengameart.org/node/83655



**Monster art sheets** — the monster PNGs in `art/`, registered in
`scripts/ui/monster_art.gd` and drawn as animated tokens by `UnitView`:
`slime.png`, `bat.png`, `Skele_War.png`, `green-ghost.png`, `seer.png`,
`golem-walk.png`, `red-imp/walk - vanilla.png`, `spider11.png`,
`threeformsPJ2.png`, `adt_minotaur_shaman.png`, `chest_mimic.png`,
`male_wolfbrown_normal_wolf_all.png`, and `goblin.png`. Golem and Imp also
register `walk`/`attack`/`death` clips from `golem-atk.png`, `golem-die.png`,
`red-imp/attack - vanilla.png`, and `red-imp/imp death.png`. Source notes
supplied with the pack:

- **“[LPC] Monsters”** by Charles Sanchez (CharlesGabriel), bagzie, and
  bluecarrot16. License: **CC-BY-SA 3.0+ or GPL 3.0+**. Also lists the bat
  source, https://opengameart.org/content/bat-sprite.
  https://opengameart.org/content/lpc-monsters
  https://opengameart.org/content/liberated-pixel-cup-lpc-base-assets-sprites-map-tiles
- **Imp** — source notes list both “Demon monster 16 pixels” by utkdub
  (https://opengameart.org/content/demon-monster-16-pixels) and an LPC imp by
  Stephen “Redshrike” Challener (graphic artist) and William.Thompsonj
  (contributor); the per-file lineage (idle, walk, attack, and death) is
  **flagged** for confirmation.
- **Seer** (`seer.png`, formerly the wraith slot) — “Loyalty Lies Monsters:
  Chaos Monster 02” by Heather Lee Harvey.
  https://opengameart.org/content/loyalty-lies-monsters-chaos-monster-02
- **Skeleton** (`Skele_War.png`) — Wolfgang Wozniak.
- **Golem** (`golem-walk.png`, `golem-atk.png`, `golem-die.png`) — Stephen
  “Redshrike” Challener (graphic artist) and William.Thompsonj (contributor);
  the per-file lineage for the attack/death sheets is **flagged**.
- **Shaman** (`adt_minotaur_shaman.png`) — based on “Minotaur”
  (https://opengameart.org/content/minotaur); the exact license line is not
  recorded locally and is **flagged**.
- **Mimic** (`chest_mimic.png`) — Stephen Challener (Redshrike).
- **Zombie** (`threeformsPJ2.png`) — Stephen Challener (Redshrike), hosted by
  OpenGameArt.org.
- **Spider** (`spider11.png`) — Stephen “Redshrike” Challener (graphic artist)
  and William.Thompsonj (contributor).
- **Goblin chief** (`male_wolfbrown_normal_wolf_all.png`) — provenance and
  license are **flagged** for confirmation.
- **Goblin** (`goblin.png`) — the supplied notes leave the goblin line blank;
  provenance and license are **flagged** for confirmation.
- **Unmatched source notes** — “Monster Sprites” by Kemono
  (https://opengameart.org/content/monster-sprites) and a hyena credit for Baŝto
  and contributors. No hyena sheet is wired; the exact Kemono file match is
  **flagged**.

**Hero art sheets** — `scripts/ui/hero_art.gd` registers front-facing idle
strips plus `walk`/`attack`/`death` clips, drawn as animated tokens by
`RaidView`. The peasant (`h1`) and wizard (`h3`) use Universal LPC Spritesheet
atlases (832×3456 = 13×54 cells of 64×64); the cleric (`h4`) uses the baldric
sheets. The fighter (`h2`) and Turtle Knight (`h6`) use wider **18-column**
expanded LPC atlases (1152×4480 and 1152×4224) with the same block rows, so
their cell indices differ even though the layout is identical. Each row picks
the front/down LPC block by convention (walk rows 8–11, slash 12–15, hurt row
20, idle 22–25), so the chosen rows are **flagged** for a playtest look-over.

*Peasant* — `art/character-spritesheet-peasant.png`, idle pair at cells
312–313 and walk/slash/hurt clips from the same atlas. Generator export notes:

lpc peasant: body/bodies/male/walk.png
see details at https://opengameart.org/content/lpc-character-bases; 'Thick' Male Revised Run/Climb by JaidynReiman (based on ElizaWy's LPC Revised)

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, JaidynReiman, Benjamin K. Smith (BenCreating), Evert, Eliza Wyatt (ElizaWy), TheraHedwig, MuffinElZangano, Durrani, Johannes Sjölund (wulax), Stephen Challener (Redshrike)

head/heads/human/male/walk.png
original head by Redshrike, tweaks by BenCreating, modular version by bluecarrot16

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, Benjamin K. Smith (BenCreating), Stephen Challener (Redshrike)

head/faces/male/neutral/walk.png
Original by Redshrike, Expressions by ElizaWy, mapped to all frames by JaidynReiman

Licenses: OGA-BY 3.0

Authors: JaidynReiman, ElizaWy, Stephen Challener (Redshrike)

legs/shorts/shorts/male/walk.png
Original bases by Redshrike, thrust/shoot bases by Wulax, original overalls and shorts by ElizaWy, base animations adapted from v3 overalls by bluecarrot16, shorts by JaidynReiman

Licenses: OGA-BY 3.0, GPL 3.0

Authors: JaidynReiman, ElizaWy, Bluecarrot16, Johannes Sjölund (wulax), Stephen Challener (Redshrike)

hair/cowlick/adult/walk.png
Original by bluecarrot16, animated by ElizaWy.

Licenses: CC0

Authors: ElizaWy, bluecarrot16

torso/aprons/suspenders/male/walk/brown.png
original by ElizaWy; spellcast/thrust/shoot/hurt/combat adapted from original by JaidynReiman

Licenses: OGA-BY 3.0

Authors: ElizaWy, JaidynReiman


fighter:body/bodies/male/walk.png
see details at https://opengameart.org/content/lpc-character-bases; 'Thick' Male Revised Run/Climb by JaidynReiman (based on ElizaWy's LPC Revised)

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, JaidynReiman, Benjamin K. Smith (BenCreating), Evert, Eliza Wyatt (ElizaWy), TheraHedwig, MuffinElZangano, Durrani, Johannes Sjölund (wulax), Stephen Challener (Redshrike)

head/heads/human/male/walk.png
original head by Redshrike, tweaks by BenCreating, modular version by bluecarrot16

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, Benjamin K. Smith (BenCreating), Stephen Challener (Redshrike)

head/faces/male/neutral/walk.png
Original by Redshrike, Expressions by ElizaWy, mapped to all frames by JaidynReiman

Licenses: OGA-BY 3.0

Authors: JaidynReiman, ElizaWy, Stephen Challener (Redshrike)

body/wound/eye_left/walk.png
Zombie by BenCreating, commissioned by castelonia; flipped (left eye) variant by JaidynReiman

Licenses: CC-BY-SA 3.0, GPL 3.0

Authors: JaidynReiman, Benjamin K. Smith (BenCreating), Sander Frenken (castelonia)

hair/spiked/adult/walk.png
Licenses: CC-BY 4.0

Authors: kcilds/Rocetti/Eredah

shoulders/bauldron/male/walk.png
Original by Nila122, climb/jump/sit/emote/run by JaidynReiman

Licenses: GPL 2.0, GPL 3.0, OGA-BY 3.0, CC-BY-SA 3.0

Authors: Nila122, JaidynReiman

arms/hands/gloves/male/walk.png
metal gloves by wulax, recolors by bigbeargames, adapted to v3 bases by bluecarrot16, added to expanded animations by JaidynReiman

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Michael Whitlock (bigbeargames), Matthew Krohn (makrohn), Johannes Sjölund (wulax), bluecarrot16, JaidynReiman

torso/armour/plate/male/walk.png
original by wulax, recolor by bigbeargames, color reduced to 7 colors and adapted to v3 bases by bluecarrot16, run/jump/sit/climb/revised combat by JaidynReiman, reduced colors to 6 (based on Napsio's Vitruvian)

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Napsio (Vitruvian Studio), JaidynReiman, bluecarrot16, Michael Whitlock (bigbeargames), Johannes Sjölund (wulax)

legs/leggings/male/walk.png
Original bases by Redshrike, thrust/shoot bases by Wulax, original overalls by ElizaWy, base animations adapted from v3 overalls by bluecarrot16, leggings by JaidynReiman

Licenses: OGA-BY 3.0, GPL 3.0

Authors: bluecarrot16, ElizaWy, JaidynReiman, Mandi Paugh, William.Thompsonj, Johannes Sjölund (wulax), Stephen Challener (Redshrike)

feet/boots/revised/male/walk.png
original overalls and boots by ElizaWy, base animations adapted from v3 overalls by bluecarrot16, boots by JaidynReiman

Licenses: OGA-BY 3.0, GPL 3.0

Authors: JaidynReiman, ElizaWy, Bluecarrot16, Stephen Challener (Redshrike), Johannes Sjölund (wulax)

weapon/sword/scimitar/walk/walk/scimitar.png
Licenses: OGA-BY 3.0

Authors: Pierre Vigier and DCSS artists (see https://github.com/crawl/tiles/blob/master/ARTISTS.md)



turltknight: body/bodies/male/walk.png
see details at https://opengameart.org/content/lpc-character-bases; 'Thick' Male Revised Run/Climb by JaidynReiman (based on ElizaWy's LPC Revised)

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, JaidynReiman, Benjamin K. Smith (BenCreating), Evert, Eliza Wyatt (ElizaWy), TheraHedwig, MuffinElZangano, Durrani, Johannes Sjölund (wulax), Stephen Challener (Redshrike)

head/heads/human/male/walk.png
original head by Redshrike, tweaks by BenCreating, modular version by bluecarrot16

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, Benjamin K. Smith (BenCreating), Stephen Challener (Redshrike)

head/faces/male/neutral/walk.png
Original by Redshrike, Expressions by ElizaWy, mapped to all frames by JaidynReiman

Licenses: OGA-BY 3.0

Authors: JaidynReiman, ElizaWy, Stephen Challener (Redshrike)

hat/helmet/maximus/adult/walk.png
Licenses: CC-BY 3.0, CC-BY 4.0, OGA-BY 3.0, GPL 2.0, GPL 3.0

Authors: bluecarrot16

shoulders/pauldrons/male/walk.png
adapted to female base by makrohn, adapted to v3 bases by bluecarrot16, climb/jump/sit/emote/run/revised combat by JaidynReiman

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Matthew Krohn (makrohn), Johannes Sjölund (wulax), bluecarrot16, JaidynReiman

arms/hands/gloves/male/walk.png
metal gloves by wulax, recolors by bigbeargames, adapted to v3 bases by bluecarrot16, added to expanded animations by JaidynReiman

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Michael Whitlock (bigbeargames), Matthew Krohn (makrohn), Johannes Sjölund (wulax), bluecarrot16, JaidynReiman

torso/armour/plate/male/walk.png
original by wulax, recolor by bigbeargames, color reduced to 7 colors and adapted to v3 bases by bluecarrot16, run/jump/sit/climb/revised combat by JaidynReiman, reduced colors to 6 (based on Napsio's Vitruvian)

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Napsio (Vitruvian Studio), JaidynReiman, bluecarrot16, Michael Whitlock (bigbeargames), Johannes Sjölund (wulax)

legs/armour/plate/male/walk.png
reduced to 7 colors an adapted to v3 bases by bluecarrot16, climb/jump/sit/emote/run by JaidynReiman

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, JaidynReiman, Michael Whitlock (bigbeargames), Matthew Krohn (makrohn), Johannes Sjölund (wulax)

feet/boots/rimmed/male/walk.png
Licenses: OGA-BY 3.0+, CC-BY 3.0+, GPL 3.0

Authors: JaidynReiman


frankenstein body/bodies/muscular/walk.png
see details at https://opengameart.org/content/lpc-character-bases

Licenses: CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, JaidynReiman, Evert, TheraHedwig, MuffinElZangano, Durrani, Sander Frenken (castelonia), Benjamin K. Smith (BenCreating), Eliza Wyatt (ElizaWy), dalonedrau, Stephen Challener (Redshrike)

head/heads/frankenstein/adult/walk.png
original head by Redshrike, frankenstein's monster version by bluecarrot16

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Stephen Challener (Redshrike), bluecarrot16

head/faces/${head}/neutral/walk.png
Original by Redshrike, Expressions by ElizaWy, mapped to all frames by JaidynReiman

Licenses: OGA-BY 3.0

Authors: JaidynReiman, ElizaWy, Stephen Challener (Redshrike)

torso/waist/obi/male/walk/brown.png
Licenses: OGA-BY 3.0+, CC-BY 3.0+, GPL 3.0

Authors: JaidynReiman


mine "[LPC] Mine" by bluecarrot16, Lanea Zimmerman (Sharm), and Ivan Voirol. License: CC-BY-4.0. Based on: "Liberated Pixel Cup (LPC) Base Assets (sprites & map tiles)" by Lanea Zimmerman (Sharm), CC-BY 3.0+ <https://opengameart.org/comment/18611#comment-18611> <https://opengameart.org/content/liberated-pixel-cup-lpc-base-assets-sprites-map-tiles>; "LPC Weapons" by Reemax, CC-BY 4.0 / CC-BY-SA 4.0 / CC-BY-SA 3.0 / GPL 3.0 / GPL 2.0 / OGA-BY 3.0 <https://opengameart.org/content/lpc-weapons>; and "Slates [32x32px orthogonal tileset by Ivan Voirol]", CC-BY 4.0 <https://opengameart.org/content/slates-32x32px-orthogonal-tileset-by-ivan-voirol>

scream-human https://opengameart.org/content/11-male-human-paindeath-sounds

weapon/blunt/waraxe/behind/walk/waraxe.png
Licenses: CC-BY-SA 3.0, GPL 3.0

Authors: Benjamin K. Smith (BenCreating), bluecarrot16, Sander Frenken (castelonia)


skullsplitter trap https://opengameart.org/content/swinging-scythe-trap

*Wizard* — `art/character-spritesheet-wizard.png`, walk cells 130–138 (idle
uses the first six) and spellcast cells 26–32, with hurt cells 260–265 used for
death. Generator export notes (Universal LPC, female body):

body/bodies/female/walk.png — “LPC Character Bases”,
https://opengameart.org/content/lpc-character-bases; licenses OGA-BY 3.0,
CC-BY-SA 3.0, GPL 3.0; authors Benjamin K. Smith (BenCreating), bluecarrot16,
TheraHedwig, Evert, MuffinElZangano, Durrani, Pierre Vigier (pvigier), ElizaWy,
Matthew Krohn (makrohn), Johannes Sjölund (wulax), Stephen Challener
(Redshrike).

head/heads/human/male/walk.png — original head by Redshrike, tweaks by
BenCreating, modular version by bluecarrot16; licenses OGA-BY 3.0, CC-BY-SA 3.0,
GPL 3.0.

head/faces/male/neutral/walk.png — original by Redshrike, expressions by ElizaWy,
mapped to all frames by JaidynReiman; license OGA-BY 3.0.

hair/long/adult/walk.png — licenses CC-BY-SA 3.0, GPL 3.0; authors JaidynReiman,
Manuel Riecke (MrBeast).

dress/kimono/normal/universal/female/walk/blue.png — licenses OGA-BY 3.0+,
CC-BY 3.0+, GPL 3.0; authors JaidynReiman, Stephen Challener (Redshrike),
Johannes Sjölund (wulax).

hat/magic/wizard/base/adult/walk/purple.png — original Wizard Hat and recolours
by bigbeargames and reemax; split into separate layers with new recolours by
JaidynReiman; licenses CC-BY-SA 3.0, GPL 2.0, GPL 3.0; authors Michael Whitlock
(bigbeargames), Tuomo Untinen (reemax), JaidynReiman.

feet/sandals/thin/walk.png — edited for v3 bases by bluecarrot16, Jump/Sit/Emote/
Run/Revised Combat by JaidynReiman; licenses OGA-BY 3.0, CC-BY-SA 3.0, GPL 2.0,
GPL 3.0; authors Nila122, JaidynReiman, Matthew Krohn (makrohn), Johannes
Sjölund (wulax).

weapon/magic/simple/foreground/walk/simple.png — original by DrJamgo, hands
switched and split into two layers by bluecarrot16; license CC0.

*Cleric* — `art/baldricfrontwalksheet copy.png` (idle/walk, 9 columns),
`art/baldricSlashSheet.png` (attack, 6 columns), and
`art/baldricfallsheet copy.png` (death, 6 columns), all cells in the front-facing
row. A local note reads “cleric Stephen Challener (Redshrike) and Zi Ye, hosted
by OpenGameArt.org”, but it does not name these files or a license, so the exact
per-sheet mapping and commercial-use terms are **flagged** for confirmation.
`art/baldricSpellSheet copy.png` is bundled but not wired.

**Font** — `MedievalSharp-Regular.ttf` by Robert E. Leuschke, **free for
personal and commercial use**. Used by the HUD, unit and raid views, and VFX,
imported at 2× glyph oversampling for small readable text.
https://www.1001fonts.com/medievalsharp/

## Bundled but not wired

- `isometric-parts-02/flying_dragon-1.1/` — the remaining recolours and
  twin-headed variants from “Flying Dragon Rework” 1.1 (the red single-headed
  sheet is wired above). **CC BY 3.0**; see the local `README.txt` and
  `LICENSE.txt`. https://opengameart.org/node/83655
- `isometric-parts-02/isometric tilescc0/` — isometric tile/icon pack. The
  directory name says CC0, but no local license or provenance file was found.
  **Flagged:** confirm before wiring or shipping.
- `rpg_sound_pack/` — “RPG Sound Pack” by artisticdude, **CC0**. No cues are
  wired into the project.
  https://opengameart.org/content/rpg-sound-pack
- `egg.png` (32×32), `wolf_pup.png` (60×48), and `painting-16.jpg` (512×512) —
  loose art kept in the repo but not referenced by any scene. **Flagged:**
  provenance and license are not recorded locally.

## Not used

The old 64×64 isometric art plan, the eight-direction “keeper” sprite, and the
`content/` / `world/dungeon.gd` / `ui/theme.tres` / `content/sfx.json` paths from
that plan are not in the shipped tree and are not referenced by the game. There
is no player character; the Hoard uses `roguelikecreatures.png`.
