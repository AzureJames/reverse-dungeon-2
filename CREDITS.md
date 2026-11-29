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
