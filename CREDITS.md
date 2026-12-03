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



**Monster idle sheets** — the monster PNGs in `art/`, registered in
`scripts/ui/monster_art.gd` and drawn as animated idle tokens by `UnitView`:
`slime.png`, `bat.png`, `Skele_War.png`, `green-ghost.png`, `seer.png`,
`golem-walk.png`, `red-imp/walk - vanilla.png`, `spider11.png`,
`adt_minotaur_shaman.png`, `chest_mimic.png`, and `goblin.png`. Source notes
supplied with the pack:

- **“[LPC] Monsters”** by Charles Sanchez (CharlesGabriel), bagzie, and
  bluecarrot16. License: **CC-BY-SA 3.0+ or GPL 3.0+**. Also lists the bat
  source, https://opengameart.org/content/bat-sprite.
  https://opengameart.org/content/lpc-monsters
  https://opengameart.org/content/liberated-pixel-cup-lpc-base-assets-sprites-map-tiles
- **Imp** — source notes list both “Demon monster 16 pixels” by utkdub
  (https://opengameart.org/content/demon-monster-16-pixels) and an LPC imp by
  Stephen “Redshrike” Challener (graphic artist) and William.Thompsonj
  (contributor); the per-file lineage is **flagged** for confirmation.
- **Seer** (`seer.png`, formerly the wraith slot) — “Loyalty Lies Monsters:
  Chaos Monster 02” by Heather Lee Harvey.
  https://opengameart.org/content/loyalty-lies-monsters-chaos-monster-02
- **Skeleton** (`Skele_War.png`) — Wolfgang Wozniak.
- **Golem** (`golem-walk.png`) — Stephen “Redshrike” Challener (graphic artist)
  and William.Thompsonj (contributor).
- **Shaman** (`adt_minotaur_shaman.png`) — based on “Minotaur”
  (https://opengameart.org/content/minotaur); the exact license line is not
  recorded locally and is **flagged**.
- **Mimic** (`chest_mimic.png`) — Stephen Challener (Redshrike).
zombie Stephen Challener (Redshrike), hosted by OpenGameArt.org

- **Spider** (`spider11.png`) — Stephen “Redshrike” Challener (graphic artist)
  and William.Thompsonj (contributor).
- **Goblin** (`goblin.png`) — the supplied notes leave the goblin line blank;
  provenance and license are **flagged** for confirmation.
- **Unmatched source notes** — “Monster Sprites” by Kemono
  (https://opengameart.org/content/monster-sprites) and a hyena credit for Baŝto
  and contributors. No hyena sheet is wired; the exact Kemono file match is
  **flagged**.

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
