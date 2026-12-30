# AGENTS.md

Onboarding for AI coding agents working in **reverse-dungeon-2**. Start with the
read order below, then follow the conventions in this file.

## What this project is

A **Godot 4.7** game: a dungeon manager / tower defense / roguelite where *you
are the dungeon*. There is **no player character** â€” interaction is build-mode
placement plus watching raids (with one active input, the rhythm ultimate).

**Status: M9 shipped + opt-in endless mode (M8 shipped earlier) â€” the combat module framework, base `armor`/`pierce` fields, and Turtle Knight landed; `armor_pierce` ships on by default and only layers optional overrides onto raid instances, the other Â§16.2 modules remain off/unshipped, and Souls row/cost tuning remains flagged (count-up and award-card juice shipped).**
The board + build layer is in GDScript: the fixed 16-room (4x4) board (starting
top-row/right-column L open (4x4: 0,1,2,3,7,11,15)), corridor-gated unlocks, HUD, and headless checks.
M1 adds deterministic A* room routing, Hoard theft, instant teleport-out, and
raid playback. M2 adds the 16-row monster roster, room content caps (â‰¤4 monster
slots XOR 1 trap), stationary combat with passive per-second monster regen,
roaming Bats and Ghosts as the moving exceptions, the
rhythm ultimate, slime splits between raids, build-mode monster placement,
`UnitView`, the 2.0Ã— party-follow raid camera, priority-weighted hero routing,
all six hero archetypes with level scaling, L1â€“L5 scripted waves (L6â€“20 seeded
draws arrived in M7; bosses at 5/10/15/20), and RESULTSâ†’BUILD level advancement. M3 adds the
Hoard economy: kill bounties paid into the same pool as theft (**10g Ã— hero
level** through L7, then +**5g Ã— level** from L8, flagged) and an **empty
Hoard** loss at any level. The **level-3+ strict majority
breach** loss is currently **disabled** (the code keeps it commented); the Hoard
is the only loss condition. RESULTS
stays visible until a click/Space, then fades for **2 s** and returns to the
**same BUILD board with the three-stock-tab sidebar** (Monsters/Traps/Items plus
UNLOCKS drawer closed, no Souls tab) â€” there is no store phase,
Continue/Back button, or scene switch. M4 adds the
six-trap stock (Skullsplitter's `double` is a 2Ã— single-hero burst; Silent Maw
is undetectable, 50%-max-HP, capped at two per dungeon), the
fourteen-item shop (seven base/master + seven added sustain, ULT, AoE, lifesteal and cursed rows; master copies at 3Ã— base swing / 25% above the old 2Ã— price),
local trap avoidance, and bait-weighted routing. M5 adds
**eggs**: four fixed egg rows (`data/eggs.json`: Bat, Skeleton, Frank / `zombie`,
Red Dragon / `dragon_whelp`) with **Buy Egg** cards in an **EGGS** section inside
the Monsters tab between direct stock and UNLOCKABLE (no level gate, no
deterministic offer, yellow discount banners showing the real percent off from
`egg_price_percent`), eggs
sharing the room's four monster slots as **fragile destructible defenders**,
incubation counted at RESULTSâ†’BUILD for survivors only, and hatched monsters
deployed **free** from a reserve. A destroyed, unhatched, or lost-run egg never
hatches. The `zombie` monster's display name is **Frank**. M6 adds the **one 60g lock + Key Room pair**: two clicks from the LOCK +
KEY card put the lock on an already-built corridor and the key in a player-chosen
open, non-fixed entrance-side room (a free marker that uses no monster or trap slot),
wizards roll a seeded **25%** pick, everyone else backtracks for the key with the locked edge blocked in A*,
and the door re-locks at the next raid. Bosses never pick. M7 starts with
**seeded L6â€“20 parties** drawn from the Â§10 rarity table by `run_seed + level`
(**Turtle Knight** joins at L12+ with 65% base armor), fixed bosses at
10/15/20, and **L16â€“19 elite variants** (seeded 25% of non-boss heroes,
+10 detect, "Elite" name). The **L20 win + Souls core** is in: **any
completed regular L20 raid wins** â€” boss downed or escaped â€” and the win is
checked before an empty Hoard, so **VICTORY** always reaches **NEW RUN** and
**ENDLESS MODE**; wins award **21 Souls** and losses award **level âˆ’ 1**, the
total carries across session runs, and the HUD shows it. Each default run rolls
a **fresh seed** (explicit seeds still replay deterministically). Boss
room-breaking is **shelved** â€” bosses keep their
archetype abilities and still never unlock doors. The Souls vault layer is in:
a session-wide vault gates five direct store rows (rows/costs flagged); a gated
row's first click spends Souls permanently, its second click arms the normal
gold buy, and the UNLOCKS drawer shares the run seed. (The second click is a
flagged interpretation of "clicking again buys them with gold".) M8 adds the
headless balance harness; M9 adds the
combat module framework (`CombatModules`, `data/combat/<id>.json`, per-run flags,
one `damage_calc` hook), base `armor`/`pierce` fields that always apply as integer
percent reduction / bypass with a 1-damage floor, and **Turtle Knight** as an
armored hero. **`armor_pierce`** ships on by default and only overrides raid
instances with confirmed percent-point values; base tables are never rewritten.
The first L12 BUILD return shows a one-shot **ARMOR** tutorial card. The
VICTORY screen now offers **ENDLESS MODE**:
the same run continues at L21 with six seeded non-boss heroes (no fixed boss,
still only an empty-Hoard loss), compounding **Ã—1.11 HP/ATK per level**,
bounty/theft/Souls capped at L20 values, and the L12+ Turtle Knight draw gate
inherited. The
design lives in `PLAN.md`, the **single source of truth**; `CODE_PLAN.md` is the
implementation map. The right-hand
sidebar is the one store UI: exactly Monsters/Traps/Items stock tabs plus a
closed UNLOCKS drawer on the BUILD board (no Souls tab, no separate EGGS tab; the
top-left Souls plate and run-end award stay visible), a conditional hatched
reserve section at the top of the Monsters tab (hidden while empty), Buy Monster
rows, and a four-card Buy Egg egg section inside the Monsters tab (between direct
stock and UNLOCKABLE) with the incubation line and discount banners, live
Hoard/next level, and a
START NEXT WAVE button; placements spend on the map and corridors are bought on
board gaps.


Wizard
body/bodies/female/walk.png
see details at https://opengameart.org/content/lpc-character-bases

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: Benjamin K. Smith (BenCreating), bluecarrot16, TheraHedwig, Evert, MuffinElZangano, Durrani, Pierre Vigier (pvigier), ElizaWy, Matthew Krohn (makrohn), Johannes SjÃ¶lund (wulax), Stephen Challener (Redshrike)

head/heads/human/male/walk.png
original head by Redshrike, tweaks by BenCreating, modular version by bluecarrot16

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 3.0

Authors: bluecarrot16, Benjamin K. Smith (BenCreating), Stephen Challener (Redshrike)

head/faces/male/neutral/walk.png
Original by Redshrike, Expressions by ElizaWy, mapped to all frames by JaidynReiman

Licenses: OGA-BY 3.0

Authors: JaidynReiman, ElizaWy, Stephen Challener (Redshrike)

hair/long/adult/walk.png
Licenses: CC-BY-SA 3.0, GPL 3.0

Authors: JaidynReiman, Manuel Riecke (MrBeast)

dress/kimono/normal/universal/female/walk/blue.png
Licenses: OGA-BY 3.0+, CC-BY 3.0+, GPL 3.0

Authors: JaidynReiman, Stephen Challener (Redshrike), Johannes SjÃ¶lund (wulax)

hat/magic/wizard/base/adult/walk/purple.png
Original Wizard Hat and Recolors by bigbeargames and reemax; split into separate layers with new recolors by JaidynReiman

Licenses: CC-BY-SA 3.0, GPL 2.0, GPL 3.0

Authors: Michael Whitlock (bigbeargames), Tuomo Untinen (reemax), JaidynReiman

feet/sandals/thin/walk.png
edited for v3 bases by bluecarrot16, Jump/Sit/Emote/Run/Revised Combat by JaidynReiman

Licenses: OGA-BY 3.0, CC-BY-SA 3.0, GPL 2.0, GPL 3.0

Authors: Nila122, JaidynReiman, Matthew Krohn (makrohn), Johannes SjÃ¶lund (wulax)

weapon/magic/simple/foreground/walk/simple.png
original by DrJamgo, hands switched and split into to layers by bluecarrot16

Licenses: CC0

Authors: bluecarrot16, Dr. Jamgo



## Read order

1. `PROMPT.md` â€” the standing agent pre-prompt (code-quality contract).
2. `PLAN.md` â€” the whole game design (Â§1â€“Â§17 + a machine-readable YAML summary).
3. `CODE_PLAN.md` â€” the high-level implementation plan (files, systems, build order).
4. This file â€” conventions and gotchas.
5. `CREDITS.md` / `credit.txt` â€” asset licenses (see "Discrepancies" below).

## Repo map

| Path | What it is |
|------|------------|
| `README.md` | Short human-facing orientation: setup, run, tests, where the design lives. |
| `run_tests.ps1` | Auto-discovering headless test runner; `-Import`, `-Filter`, `-VerboseOutput`. No args = full suite; agents use `-Filter` for the default targeted loop (see â€œTest scope for agentsâ€). |
| `tests/support/test_base.gd` | `TestBase` harness for new scene tests: `_check`, `_finish`, `boot_dungeon`, `at_rest`. |
| `tests/support/test_helpers.gd` | `TestHelpers` static helpers shared by headless tests: approx, property/error probes, raid stepping, wave ids/levels. |
| `PLAN.md` | **The design doc.** Prose + tables + a fenced YAML block at the end. |
| `CODE_PLAN.md` | Implementation map: target tree, systems, data shapes, build order, conventions. |
| `PROMPT.md` | Standing agent pre-prompt (the code-quality contract, fenced JSON). |
| `VFX_TODOS.md` | **Source of truth** for the UI/VFX juice checklist: checked = shipped, unchecked = queued. Read it directly; do not mirror the item list here. Presentation-only. |
| `dungeon.tscn` | Main scene (set in `project.godot`): build + raids + the three-stock-tab sidebar with a closed UNLOCKS drawer (no Souls tab) on the same board. 4Ã—3 room grid = the fixed 16-room (4x4) board. |
| `data/economy.json` | Â§6.1 prices; loaded and validated by `DataDB` at boot. |
| `data/monsters.json` | Â§5 16-row monster roster (stats, traits, base `armor`/`pierce`, prices); validated by `DataDB`. |
| `data/traps.json` | Â§9 trap stock (four cheap + two masterworks); validated by `DataDB`. |
| `data/items.json` | Â§8 seven monster items (bait, ATK, interval, max HP + three master stat copies at 3Ã— base swing / 25% above the old 2Ã— price); validated by `DataDB`. |
| `data/eggs.json` | Â§7 four-row fixed egg pool (`bat`, `skeleton`, `zombie`/Frank, `dragon_whelp`/Red Dragon; `incubation_raids` only, no level gate); prices derive from the roster at `economy.egg_price_percent` (55 now â†’ 45% off). |
| `data/souls.json` | Â§11 first-pass Souls unlock rows/costs; gates direct store stock only (rows/costs flagged). |
| `data/combat/` | Â§16.2 optional module data; `armor_pierce.json` ships with confirmed percent-point overrides for raid instances and never rewrites base tables. |
| `scripts/autoload/` | `EventBus` (signals), `DataDB` (JSON + validated optional module data), `GameState` (phase/gold/board/active raid/egg lifecycle/run end + Souls/vault purchases + real run save/resume at `user://run_save.json` + separate debug profile IO + per-run module flags). |
| `scripts/model/` | `RoomState`, `DungeonGraph` (fixed 12-room lattice), `DungeonRun` (gold + level + carried Souls + run totals), `HeroState` (six archetypes incl. Turtle Knight, scaling, bosses, per-archetype `path_strategy`, base `armor`/`pierce`), `MonsterDef`/`MonsterState` (M2 monsters + HP/s regen + base `armor`/`pierce` + optional `ranged`), `CombatLayout` (shared defender token-row geometry: `RaidSim` melee points and `UnitView` draw positions), `TrapDef`/`TrapState` (module-ready `pierce`), `ItemDef`, `EggDef`/`EggState` (M5 eggs), `SoulUnlockDef` (Â§11 option row), `RunScoring` (pure Souls award + rooms-opened helpers shared with the harness), `EconomyRules` (pure 50%-rounded-down sell refund shared by monsters, traps, and corridors). |
| `scripts/systems/` | `RoomValidator` (board + content invariants + lock legality/Key Room selection + corridor sale path guards), `BuildSystem` (corridors + monsters + traps + items + eggs/reserve + the lock pair + Soul gating), `Pathfinder` (archetype-strategy A* with priority weights, optional blocked edge, seeded random walk), `LootSystem` (theft + kill bounties), `TrapSystem` (triggers + detection + Skullsplitter double burst), `RaidSim` (30 Hz combat + melee/ranged range checks + lock encounter/pick/key run + ULT-only step for minigame holds + one `damage_calc` hook), `CombatModules` (per-run flags, base-field restore, opt-in raid-instance overrides via one `damage_calc` hook), `RhythmUltimate` (charge/meter/bands), `WaveSpawner` (L1â€“L5 scripted + seeded L6â€“20 draws + elites), `SoulVault` (session-wide unlocks). |
| `scripts/ui/` | `display_mode.gd` (pure fullscreen shortcut + window-mode helpers), `hud.gd` (contained HUD: panels, three-stock-tab sidebar (Monsters/Traps/Items; no Souls tab; no separate EGGS tab) plus an UNLOCKS button on the second row, a gold tab-switch wipe, 2px card hover lift/glow, a looping selected-card sheen, press-squash on Buy Monster/Buy Egg/START NEXT WAVE, a gold-bordered hatched reserve list in its own ReserveSection pinned above direct stock with a 0.5 s delayed bounce pop on new cards, a 0.5 s delayed drop-in HATCHED MONSTERS! header (resting local y 0 in that section), an incubation-line pulse on hatch, a run-end Souls count-up, and a seed-copy flash with a COPIED card, a debug profile totals card in the UNLOCKS drawer, direct-stock Buy Monster cards with a title row (32px CC0 icon, name, gold coin + price) over two dim stat lines (ATK/HP/SPD then ATK SPD/REGEN), optional PIERCE/RANGED keyword pills, and the roster description at +1 text size, then an EGGS section inside the Monsters tab between direct stock and UNLOCKABLE (EGGS header, exact description 'Place in room and keep them safe till they hatch!', incubation count, BUY EGGS divider, and four Buy Egg cards Bat/Skeleton/Frank/Red Dragon with yellow N% OFF Â· WAS Ng discount banners derived from `egg_price_percent`, hover-expanded egg warning), stock cards with Souls locks, lock card with hover detail, Soul cards + seed card, centre-screen one-shot tutorial banner with ULT-time pause, an always-visible 1x/3x fast-forward button under the phase chip, START NEXT WAVE action, RESULTS click prompt, status), `dungeon_controller.gd` (clicks/raid stepping with tutorial/ULT sim holds/ultimate/results click-to-fade back to BUILD/egg deploy/lock purchase/Soul purchase/debug profile LOAD-CLEAR/seed copy/egg-room help/one-shot tutorial triggers, plus BUILD VFX triggers: placement stamp, invalid-placement shake, room-unlock wipe, reserve-deploy arc, plus RAID VFX triggers: archetype attack arcs, entrance portals, loot afterimages, regen/heal popups, death puffs/coins, destroyed-egg NO HATCH flash, RESULTS full-HP restore sweeps), `camera_rig.gd` (build framing + raid zoom/follow that pulls back to a just-fits full-board frame when two heroes are ~400px apart + tiny event-driven offset shake), `build_overlay.gd` (room overlays with a breathing warm/cool hover rim + red invalid-placement wobble, room name/status labels hidden during RAID, locked gate with a breathing red pulse + padlock with a periodic glint, Key Room border + bobbing key glyph with pulsing gold halo that hides once a hero grabs the key for that raid, blue pulsing room border while a trap is revealed to the party, BUILD egg/key/lock hover tooltips, and view-only Hoard/Key corridor-guard routes behind a default-off toggle), `monster_art.gd` (one declarative registry for swapping geometric monster tokens to animated atlas sprites, with a per-axis cap of 64px or double a larger baseline; the red flying dragon for Dragon Whelp plus the `art/` idle loops for Slime, Bat, Skeleton, Ghost, Seer, Golem, Imp, Spider, Shaman, Mimic, Zombie, Goblin Chief, and Goblin; optional `walk`/`attack`/`death` clips inherit a row's frame size/columns/draw size and only override the cells they change, with Golem and Imp registering all three sheets), `hero_art.gd` (the parallel hero registry: same row shape, clip schema, and per-axis cap, keyed by hero def id; the peasant, wizard, and cleric ship front-facing idle strips plus `walk`/`attack`/`death` clips, and unwired heroes keep their geometric tokens), `unit_view.gd` (monster/egg tokens + trap glyphs with a cyan eye badge and pulsing ring when revealed + HP + egg glyphs/pips + BUILD-only hover/click SELL button for monsters, traps, and built corridors, a looping forge gleam on the live SELL button, matching forged PLACE HERE popups for armed Buy Monster/Buy Egg hovers plus an EQUIP hint beside an armed item's hovered monster, all forged BUILD popups drawn on its absolute-z 5 ForgedPopups child above BuildOverlay's absolute-z 4 RoomLabels layer, a landing squash on placed tokens, view-only animated sprite frames from MonsterArt that swap idleâ†’walk while a raid body moves, one-shot attack from `unit_attacked`, and hold a death clip on a downed body, EggFx-driven shell shimmer/cracks/about-to-hatch ring, and read-only roaming-monster streaks/landing flutter for Bats and Ghosts), `loot_pile.gd` (view-only three-stack coin pile in the Hoard room; one coin per 10g through 100g, then one per 100g past that, 30-sprite cap, follows `run.gold` each frame with a short gain pop), `corridor_sprite.gd` / `corridor_sprite_layer.gd` (reusable square-tile sprite spawned for every graph corridor â€” free starting L included, with no baked tilemap art â€” with a stacked-room top lintel and a fading gold purchase streak on bought links only; sales/new runs clear stale sprites), `raid_view.gd` (heroes, optional animated hero sprites from `hero_art.gd` with the same idle/walk/attack/death clip selection (walk from hero movement, attack from `hero_attacked`, death when downed), hero routes hidden by default behind a view-only toggle, living route glow with baited-segment shimmer when shown, ULT circle ring/band marks/2-3 cue + parked preview hold + meter with the circle's opaque shadowed font style + circle/bar verdicts, RaidFx red target reticle + yellow ULT target reticle, boss nameplate/aura, and elite gold rim + ember), `egg_fx.gd` / `raid_fx.gd` (pure presentation envelopes + style registries), `fx_math.gd` / `hit_fx.gd` (shared pulse/fade/ring/loop/particle envelopes and one hit-feedback shape so views and FX modules do not drift), `vfx_layer.gd` (runtime-created floating damage/coin labels, ULT verdicts, egg hatch/shatter + NO HATCH flash, archetype attack arcs, spawn portals, loot afterimages, regen pulses, full-HP restore sweeps, death puffs/coins, trap activation bursts, and the cyan SPOTTED callout on trap detection above the views, below the HUD, plus BUILD placement dust, room-unlock wipe, and reserve-deploy arc). |
| `scripts/tools/` | `balance_harness.gd` (headless CLI: N seeds Ã— fixed `balanced`/`monsters`/`traps`/`half`/`items`/`expensive_items`/`bait_and_key` policies, optional `--ult=good` estimate â†’ per-level win/breach/theft/gold/ULT rows, JSON report, invariant failures), `validate_data.gd` (standalone JSON-table check: exit 0 when all tables + combat modules validate, non-zero with the error list otherwise). |
| `tests/` | Headless checks, one file per milestone/system. The per-test coverage table lives in `CODE_PLAN.md` Â§11; agents default to the relevant filters below, and no-arg `.\run_tests.ps1` still runs everything. Shared helpers are in `tests/support/`. |
| `dungeon_tiles.png` | 16Ã—16 tileset used by `dungeon.tscn` (23Ã—24 tiles). |
| `roguelikecreatures.png` | 8Ã—9 @16px creature sheet; also the hoard sprite. |
| `egg.png`, `wolf_pup.png`, `painting-16.jpg` | Loose assets, not yet wired into scenes. |
| `isometric-parts-02/`, `496_RPG_icons_cc0/`, `rpg_sound_pack/` | Third-party asset packs (see `CREDITS.md`). |
| `MedievalSharp-Regular.ttf` | Project font, imported at **3Ã— glyph oversampling** for crisp small UI/VFX text; the HUD's serif body `SystemFont` and the default sans face used by dungeon room labels/tooltips (`scripts/ui/board_font.gd`) use the same oversampling. |
| `project.godot` | Godot 4.7, GL Compatibility renderer, main scene = `dungeon.tscn`, `combat.modules/armor_pierce=true` (shipped module on by default; per-run flags can override), `[demo] enabled=false` (opt-in demo flag: wins after L5, 0 Souls at run end, no endless mode). |
| `CREDITS.md`, `credit.txt` | License/attribution lines. |

`.gitignore` and `.gitattributes` exist, and this **is** a git repo. Commit
history and the working tree move as work lands; check `git log` and
`git status` instead of trusting this file for HEAD or which milestones are
uncommitted. Don't commit, push, or open PRs unless asked.

## Test scope for agents

**Default: run only the tests related to the code you modified.** AI agents
must not make the full suite their default; start from the per-test coverage
table in `CODE_PLAN.md` Â§11 (the source of truth) and run
`.\run_tests.ps1 -Filter <filename-substring>` once per named test (or shared
substring). `-Filter` is a literal filename substring, not a regex or OR list.
The no-argument runner still runs all tests; keep that for the final batch check,
cross-system changes, or when the user asks for the full suite.

Common quick map:

| Touched area | Default filters |
|--------------|-----------------|
| ULT timing, bands, labels | `ultimate_fx`, `m2`, `vfx_scene` |
| ULT/camera/VFX presentation | `vfx_scene`, `ultimate_fx`, `camera_shake`, `camera_spread_zoom`, `trap_detect_fx_scene`, `m2` |
| Build placement, connectivity, corridor sale | `m2`, `m6`, `sell`, `move_monster`, `invalid_shake`, `build_route_overlay` |
| Item buy/equip clicks | `item_equip`, `sell`, `store_scene` |
| HUD, sidebar, tutorial, buttons | `store_scene`, `tab_wipe`, `card_hover_lift`, `selected_card_sheen`, `button_press_squash`, `tutorial_scene`, `hoard_tutorial` |
| Hover status console (BUILD + RAID) | `raid_hover`, `sell_scene`, `hud_contract` |
| Tutorial / rhythm-ULT sim holds | `sim_hold`, `tutorial_scene`, `hoard_tutorial`, `m1_scene`, `m2_scene` |
| Window / fullscreen | `fullscreen` |
| Eggs and reserve | `m5`, `egg_ux`, `egg_raid_fx`, `reserve_pop`, `hatched_header`, `egg_status_pulse` |
| Souls, seed, run end, save/resume | `souls`, `souls_save`, `run_save`, `souls_roll`, `restart_button`, `seed_copy_flash`, `m7`, `m7_scene`, `endless`, `debug_jump_scene` |
| Refactor contracts / regression goldens | `refactor_goldens`, `signal_contract`, `hud_contract`, `build_contract`, `vfx_cleanup` |
| Monster/hero sprite art | `monster_art`, `hero_art`, `art_clips`, `m2_scene`, `egg_raid_fx`, `vfx_scene`, `ultimate_fx`, `placement_stamp`, `sell`, `item_equip` |
| Fonts and general presentation | `font_crispness`, `vfx_scene` |
| Combat modules, armor/pierce, hero archetypes | `m9`, `m7`, `hero_strategy` |
| Ranged/melee attacks, ranged VFX | `ranged_melee`, `signal_contract`, `m2_scene` |
| Fast-forward playback toggle | `raid_speed`, `hud_contract` |
| Boss intro hold | `boss_spawn_delay`, `m7_scene` |
| Tools / data tables | `balance_harness`, plus `scripts/tools/validate_data.gd` |

Sequence multiple filters with a fail-fast loop:

```powershell
$filters = @('ultimate_fx', 'vfx_scene', 'm2', 'camera_shake')
foreach ($f in $filters) {
	& .\run_tests.ps1 -Filter $f
	if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
```

## Working on `PLAN.md` (the main job)

The user iterates on the design by dictating directives. Treat the doc as a
living artifact and follow these rules:

- **Never blow away user edits.** The user edits `PLAN.md` directly and adds
  their own tables/rows. Merge into what's there; don't rewrite a section from
  scratch. When a table already exists, edit cells/rows rather than replacing it.
- **Keep it human *and* machine readable.** Prose + tables for humans, plus the
  fenced ```yaml summary at the very end for agents. **Every rule change must be
  reflected in both places** (and in Â§15 "Design Decisions (locked)" when it's a
  decision).
- **State your interpretation and flag ambiguity.** The user's phrasing is
  terse ("maybe fast, low atk goblin"). Say what you took it to mean, and mark
  anything uncertain (e.g. "flagged for confirmation") rather than silently
  guessing.
- **Prefer targeted edits.** Match existing style: markdown tables, `Ã—` for
  multiplication, em dashes, **bold** key terms, `Â§N` cross-references. Keep
  `Â§N` references valid when sections move.
- **Don't re-litigate locked decisions.** Â§15 and the YAML `decisions:` list are
  settled; build on them unless the user explicitly reopens one.
- **YAML summary:** use **2-space nesting and valid YAML** (parse it after
  editing). Keep it trimmed â€” prose/tables are the detail, the block is the
  machine index; don't duplicate per-unit numbers that already live in tables.
- After a batch of edits, **sanity-check for stale references** (grep for the
  old term you replaced) and re-run any numbers the change affects.

## Hard invariants (never break these)

- **Room cap:** â‰¤4 **monster slots** (monsters + incubating eggs) **OR** exactly
  1 trap per room â€” never both, never 5 bodies. Enforced by a single
  `RoomValidator` (Â§4.1, Â§13).
- **No player character.** The dungeon is the character.
- **The Hoard = the player's gold = the health bar.** One pool. Looted heroes
  **teleport out instantly** (no post-loot return trip).
- **Exactly one key + one lock** per dungeon for **60g**, placed in two clicks
  from the **LOCK + KEY** card: first an **already-built corridor** for the door,
  then a player-chosen open, non-fixed room on the entrance side that is reachable
  from the Entrance without crossing the door. A refused key room leaves the
  corridor staged and costs nothing. The key is a **free marker** â€” it uses no
  monster or trap slot â€” so
  the room keeps the normal **â‰¤4 monsters XOR 1 trap** content rules. Only a
  **wizard** can pick it (**25%**, seeded from the run seed, one attempt);
  everyone else backtracks to the key and re-walks the gauntlet. A picked or
  keyed door opens **party-wide for that raid**; locks **regenerate after every
  raid**. Bosses never unlock doors.
- **No trap disarming** â€” detection only lets a hero step around a trap. Shared reveals clear at raid end; cooldown/vent state resets at the next raid start.
- **One real scene, one BUILD board:** `dungeon.tscn` owns build, raid, results,
  and the three-stock-tab sidebar that returns with the board after the results
  fade (UNLOCKS drawer closed; no Souls tab). There is no STORE phase or BACK
  step; raid sim / meta UI are overlays and
  `store.tscn` is gone. Corridors remain the only board purchase, bought on
  specific room gaps.
- **No general doors** â€” corridors are the only links and are what open a room
  for content placement; rooms already exist, so corridors are the **only board
  purchase**. A corridor is bought in the **specific gap between two adjacent
  rooms** at 15g; at least one endpoint must already be open (the other unlocks,
  or two open rooms gain a shortcut). A built corridor can be **sold in BUILD for
  7g (50%)** with the same hover/pin button as monsters and traps, unless
  removal cuts the only board path to the **Hoard** or **Key Room**; the room
  stays open. A corridor carrying the one locked door cannot be sold as a link
  while locked; its button instead reads **SELL LOCK 60g**, refunds the lock +
  key pair at **100%**, keeps the corridor built, clears the lock/key marker, and
  auto-arms **LOCK + KEY** to place a new pair. The single locked door is the
  only door.
  Board cap **16 rooms (4x4)**, fixed for the whole run. The **starting layout** opens
  a zigzag stair-step (0-1-5-6-10-11-15), starting one room right then alternating
  down/right, for free; the other nine rooms cost 15g each.
- **Later combat systems are opt-in modules, M8+.** M9 ships the framework plus
  `armor_pierce`, which is **on by default**; `status_engine`, `slow`, `elements`,
  and `paralysis` remain unshipped/off. `combat.modules.<id> = true` (or the
  project section alias) enables data from `data/combat/<id>.json`;
  `GameState.new_run` also accepts per-run flags that override config, and
  `RaidSim` exposes one hook (`damage_calc` here). Base `armor`/`pierce` fields
  **always apply** even with every module off: armor is an integer percent
  (0â€“100), pierce ignores it, and a positive hit floors at 1 after rounding. The
  module only layers confirmed overrides onto raid instances; base tables are
  never rewritten.
- **Heroes do not level up mid-raid.**
- **Monsters and traps do not level** â€” no XP/veteran pips; sell either in BUILD
  for **50% of its base price** (rounded down, 1g floor: monster 25g â†’ 12g,
  90g â†’ 45g; trap 25g â†’ 12g, 35g â†’ 17g, 90g â†’ 45g, 75g â†’ 37g) and buy a bigger
  body or change the room's role. An equipped monster sells for **50% of its
  roster price plus 50% of its item's base price** (or can UNEQUIP for just the
  item half), eggs are not sellable, and every trap is permanent/cooldown-gated
  with no uses or re-arm fees. Every
  placed monster **restores to 100% HP next build phase**, downed or wounded
  (no perma-death).
- **No Rebirth/prestige loop.** A regular run ends at level 20 (win) or a wipe;
  **Souls** unlock options, never flat power. Opt-in **endless mode** is the one
  post-win continuation: the same run advances past 20 with harder waves and
  **L20-capped rewards**, never a reset, a second currency, or bought power.
- **L20 always ends in VICTORY.** Any completed regular L20 raid wins â€” final
  boss downed **or** escaped â€” and the win is checked **before** an empty Hoard,
  so the run end always offers **NEW RUN** and **ENDLESS MODE**. Endless waves
  have no fixed boss and lose only on an empty Hoard.
- **Breach majority = of the wave as spawned**, not survivors â€” killing heroes
  never tightens it, and exactly 50% is not a majority. The breach loss is
  **currently disabled in the build** (code kept commented). **L1â€“3 are the
  onboarding window** (base hero stats, no scalar; start 120g; Â§6.2).

## Build, combat & systems quick reference

- **Window/display:** `scripts/ui/display_mode.gd` plus the controller's global
  `_input` toggle fullscreen on **F11** or **Alt+Enter** from any phase. The game
  starts windowed, the status strip confirms the new mode, and no build/sim rule
  reads it.
- **Fast-forward:** an always-visible **1x / 3x** chevron button under the
  phase chip (independent of the F1 dev rows) scales raid playback wall-clock
  speed only. Every step is still the same fixed **30 Hz** tick, and the rhythm
  ULT minigame and the six-second boss intro both stay at **1x**; no build,
  economy, or combat rule reads it.
- **Build UI:** the starter **1/2/3** shortcuts still select Slime (25g) / Bat
  (35g) / Skeleton (90g) silently, but the store draws no numeric badges; the
  sidebar and controller open with **no stock selected** (not even Slime), and
  a room click before an explicit pick just gives a hint. Small **centre-screen
  tutorial cards** teach the easy-to-miss rules once per scene (re-armed on a
  fresh run), hold for 7 s, queue overlapping hints, advance on click/Space,
  pause while a live ULT owns screen centre, and never eat board clicks. The
  **Hoard-is-health** card fires on the first paid BUILD purchase and again when
  the Hoard first drops to â‰¤20g, teaching the spend-and-steal rule early. The
  first L12 BUILD return adds the one-shot `ARMOR` card, and the first egg hatch
  adds the `egg_hatched` card pointing at the HATCHED MONSTERS! reserve at the
  top of the Monsters tab. Click an open room to
  place a picked stock card. Click the **gap between two adjacent rooms** to
  buy that specific 15g corridor â€” a sealed endpoint unlocks, two open endpoints
  add a routing shortcut. In BUILD every legal gap is a **tinted click target**
  with a pulsing dashed seam and a **+15g** plate, so it reads as purchasable
  before the tutorial hint appears. Every graph gap â€” the six free **starting zigzag** links
  included â€” immediately gets a reusable **square-tile connector sprite** (the
  old baked tile halves, with a top lintel row on stacked-room gaps); only bought
  links flash a short gold streak. The baked corridor tiles are gone, so the
  entranceâ†’Hoard path is checked in graph data; a sale or new run clears stale
  sprites.
  Hover a **built** corridor gap for the forged SELL
  button (click the gap to pin it); the button is grey and inert when a
  non-locked sale would cut the only Hoard/Key Room route, while the locked
  corridor's live button reads **SELL LOCK 60g** and sells the lock + key pair at
  100% (keeping the corridor and re-arming LOCK + KEY). The right-hand
  sidebar has exactly **Monsters / Traps /
  Items** stock tabs plus a closed **UNLOCKS** drawer (no Souls tab, no separate
  EGGS tab) on the BUILD board and hides during RAID/RESULTS; the three stock tabs
  sit on the top row and **UNLOCKS** sits on the row below. The
  Monsters tab opens with a conditional **HATCHED MONSTERS!** reserve section
  above direct stock (the whole section hides while empty), then scrolls every
  direct-stock monster cheapest-first as per-monster
  rows with a **Buy Monster** button to the right of the
  title and no visible hotkey badges: Dragon Whelp is egg-only so it has no
  direct-stock row, and Blue Dragon is direct stock but Souls-locked.
  Between the direct-stock rows and the **UNLOCKABLE** section, the Monsters tab
  carries a four-card **EGGS** section: header `EGGS`, exact description
  `Place in room and keep them safe till they hatch!`, the incubation line, a
  **BUY EGGS** divider, and one **Buy Egg** card per
  fixed egg row (Bat, Skeleton, Frank, Red Dragon) with a bright yellow
  **N% OFF · WAS Ng** discount banner from `economy.egg_price_percent` (currently
  55 â†’ 45% OFF). Every egg is open from level 1 (no level gate), repeatable,
  never Souls-gated, and has no deterministic offer; there is no Buy Monster
  control on egg cards.
  Every monster row stacks its title row over two stat lines (`ATK` / `HP` /
  `SPD`, then `ATK SPD` / `REGEN`), optional `PIERCE` / `RANGED` keyword pills,
  and the roster description copy, with a **32px CC0 icon on the left**;
  trap/item/lock cards carry matching
  **32px CC0 icons right-justified** beside their price and subtitle. All sidebar
  icons are nearest-filtered and presentation-only. The monster roster scroll
  resets to the top whenever the store sidebar popup opens (init and each return
  to BUILD); scrolling while BUILD stays open is left alone. The reserve
  section's incubation line pulses when a raid hatches eggs; the
  **HATCHED MONSTERS!** header and `reserve_list` appear only once something
  has hatched (the header drops in on the first reserve and resets when the
  last one leaves; it sleeps at local y 0 inside its own section so it never
  overlaps the **EGGS** heading below direct stock). Click a reserve
  card, then an open room, to deploy one **free**. A raid that hatches eggs
  returns BUILD on the Monsters tab scrolled to the top reserve, and the run's
  first hatch (the `egg_hatched` tutorial key) shows a
  centre-screen card pointing at the HATCHED MONSTERS! reserve there.
  The
  **Traps** tab also holds the one **LOCK + KEY** card: select it, click an
  already-built corridor gap to stage the lock, then click an open entrance-side
  room for the key; a refused room keeps the corridor staged and costs nothing.
  The closed **UNLOCKS** drawer (no Souls tab) shows
  the seed/outcome card and buys session-wide store options; gated direct-stock
  cards stay in their normal tabs with their Souls unlock price in purple
  (**`N SOULS`**, not `NS`) until bought, while Buy Egg is never gated.
  The action button reads **START NEXT WAVE** and starts the raid immediately.
  Hovering a **Buy Egg** card grows that card and expands a warning under it
  led by **FRAGILE. INCUBATES FOR 1â€“2 RAIDS.**, then its HP/no-attacks line and
  **NO REFUND Â· DESTROYED = NO HATCH**; the tooltip repeats it, and a BUILD hover
  over an egg-holding room draws the same warning plus matching help copy. The **LOCK + KEY** card likewise expands a hover detail
  with **PLACE LOCK** / **PLACE KEY** steps (wizard-only pick); an
  armed card hovering a built corridor draws **PLACE LOCK HERE Â· CLICK TO STAGE
  THE KEY**, a staged key room draws **PLACE KEY IN ROOM**,
  hovering the placed lock echoes the pick/backtrack consequence on the board
  and in the help strip, and hovering the Key Room echoes it in the help strip.
  Hovering a placed monster, trap, **or built corridor gap** pops a forged
  **SELL <refund>g** button above it (same visual language as ULT); clicking the
  token/glyph/gap pins the button so it stays reachable, and clicking the button
  sells for 50% of the base price. On the locked corridor the button is active and
  reads **SELL LOCK 60g**: clicking it sells the lock + key pair at **100%**
  refund, keeps the corridor built, clears the lock/key marker, and auto-arms the
  **LOCK + KEY** card so a new pair can be placed. A non-locked corridor whose
  sale would cut the only Hoard/Key Room path draws a grey disabled button and
  never sells. Eggs draw no sell button, traps use their room id as the sale identity,
  corridor sales remove only the link and leave rooms open â€” an isolated room
  keeps its old contents but refuses new placements and items until a corridor
  reconnects it â€” and the affordance clears outside BUILD. Clicking a monster
  pins its forged popups (UNEQUIP + SELL + MOVE, with UNEQUIP only when an item
  is equipped) until one of those buttons is clicked, another token is clicked,
  or a stock card is selected; hovering elsewhere never steals them. An equipped
  monster's SELL button quotes half its roster price plus half its item's base
  price, while UNEQUIP refunds just the item half.
  A hovered/pinned monster also shows a matching forged **MOVE** button beside
  SELL: clicking it disarms stock picks, draws that monster disabled, greys SELL,
  and flips MOVE to **CANCEL**; the next valid room click relocates the monster
  there for free via `BuildSystem.move_monster()` (same room rules as placement,
  source refused), keeping id/stats/item and clearing roam state; invalid clicks
  keep it armed, and CANCEL, a stock pick, or leaving BUILD clears it.
  With a **Buy Monster**
  card armed, hovering a room instead pops a forged **PLACE HERE** button above
  that stock's ghost (token slot for monsters, room-centre shell for eggs),
  reusing the SELL style (grey when the room is illegal); it is purely a hint,
  so clicking it still takes the normal room path and no other stock pick shows
  it. With an item card armed, SELL/MOVE popups step aside and hovering a placed
  monster pops **only** a forged **EQUIP** button beside that token (the hint
  stays live while the pointer moves onto that button); it greys when the buy
  would be refused and clicking it or the monster body buys + equips on that
  exact monster.
  Items equip with **two clicks in either order**: click a placed monster (gold
  selection ring; its pinned popups stay) then an item card, or click the
  item card then that monster â€” both **buy + equip** on that exact token. A room
  click still equips the first empty holder; a successful buy disarms the item
  card and clears the monster pick, and the pick also clears on equip/phase
  change/sale/new run/another stock pick. Prices, gold checks, and the one-item
  limit remain in `BuildSystem.buy_item()`.
- **HUD:** `scripts/ui/hud.gd` owns every overlay widget â€” a combined
  Hoard + Souls plate (Souls right-justified), phase chip, a centre-screen
  one-shot tutorial banner (`tutorial_panel` / `tutorial_title` /
  `tutorial_body`, driven by `show_tutorial()` / `dismiss_tutorial()` /
  `set_tutorials_paused()` / `reset_tutorials()` with a queued-hint hold that
  pauses during a live ULT, and `is_tutorial_visible()` for the controller's sim
  hold), the
  three-stock-tab sidebar (14px CC0 tab chips `Ac_Medal04` / `I_Crystal03` /
  `S_Buff12` above the Monsters / Traps / Items labels on the top row, plus the
  UNLOCKS button on the row below; no separate EGGS tab, and a closed UNLOCKS
  drawer by default with no Souls tab), `monster_rows` where each direct-stock
  card is itself the Buy Monster control (icon/name/price title row, stat lines,
  optional PIERCE/RANGED pills) and no hotkey badges, `unlock_layer_button`,
  `monster_buttons`, a `reserve_section` VBox pinned at the top of the
  Monsters card list (hidden while empty) with its **HATCHED MONSTERS!**
  `reserve_header` + `reserve_list` / `reserve_buttons`, and an `egg_list`
  section nested inside the Monsters card list between direct stock and
  **UNLOCKABLE** with its `EGGS` header, exact
  description `Place in room and keep them safe till they hatch!`, incubation
  line, **BUY EGGS** divider, `monster_egg_buttons` /
  `monster_egg_details` hover warnings, and yellow per-card `DiscountBanner`
  labels showing the real `%d%% OFF Â· WAS %dg` saving, no stock card
  selected on init, lock card, Soul cards + seed card, "SOUL
  LOCK" stock cards, `scroll_monster_tab_to_reserve()`, `START NEXT WAVE` + run-end buttons, and one short status
  strip (16px; live monster stats on BUILD hover, and during RAID a hovered
  guard shows current/max HP while a hovered hero adds its own `Name Ln: ATK /
  HP / Reload / Speed / Detect` line plus `Armor`/`Pierce`/`Ranged` keywords â€”
  the hover line outranks raid event messages until the pointer leaves). Tab
  changes swap the stock
  at once, then sweep a thin gold wipe and fade the incoming list; stock buttons
  and monster rows lift 2px with a warm gold
  glow on hover, then restore on exit (disabled cards do nothing), and the one
  selected card carries a slow looping gold sheen, Buy Monster/Buy Egg/
  START NEXT WAVE compress briefly on press, newly hatched reserve cards
  scale in with a bounce, and the HATCHED MONSTERS! header drops in from above
  and fades up on the first hatch (resetting when the reserve empties), and the
  incubation line pulses when a raid hatches eggs, the Souls total rolls up
  from the pre-award amount on win/loss, and the seed COPY button flashes while
  the card briefly reads `COPIED`. No build rule reads any of it.
  It exposes
  `gold_label` / `souls_label` / `status_label` / `help_label` / `phase_label`
  and emits
  `monster_pressed`, `trap_pressed`, `item_pressed`, `egg_pressed`,
  `reserve_pressed`, `lock_pressed`, `soul_unlock_pressed`, `seed_copy_pressed`,
  `action_pressed`, `new_run_pressed`, `endless_pressed`, `debug_jump_pressed`,
  `debug_endless_pressed`, `debug_save_load_pressed`, `debug_save_clear_pressed`;
  the controller never touches raw scene Labels. There is **no CONTINUE or BACK button** â€” RESULTS is
  a read-only beat that returns to the same BUILD board and sidebar. RUN_END is
  the one exception: a gold **NEW RUN** button sits below the Souls award card on
  either outcome and starts a fresh run via `new_run_pressed` (R still works),
  while a gold **ENDLESS MODE** button appears beside it only on VICTORY and
  emits `endless_pressed`. Both stay hidden in every other phase. Four dev
  buttons sit under the phase chip behind an **F1** toggle (hidden by default so
  normal play reads as the game). Two jump buttons: **DBG L20** emits
  `debug_jump_pressed` and `GameState.debug_jump_to_final()` sets the current run
  to level 20 / 6000g with normal boss rules, while **DBG ENDLESS** emits
  `debug_endless_pressed` and `GameState.debug_enter_endless()` skips the boss to
  endless L21 with the same 6000g stipend. Both preserve board/seed/Souls/vault,
  clear run-end/live-raid state back to BUILD, and pay no extra Souls. They are
  dev shortcuts, not economy rules. A second dev row holds **LOAD** and **CLEAR**:
  `debug_save_load_pressed` calls `GameState.load_profile()` and
  `debug_save_clear_pressed` calls `GameState.clear_profile()`; both refresh the
  HUD/status strip. Boot never loads the debug profile and there is no save
  button or start screen (the separate real run save below auto-resumes silently).
- **Waves:** `WaveSpawner` builds the party for every level. L1 = 2 peasants,
  L2 = 3, L3 = dwarf + peasant, L4 = fighter + 2 peasants, L5 = **Peasant Boss**
  (3Ã— HP, 2Ã— ATK) + 2 fighters; **L6â€“20** draw non-boss slots from the Â§10 rarity
  table (**peasant 20 / fighter 30 / wizard 20 / cleric 20 / dwarf 10**, plus
  **Turtle Knight 10** from L12 on, flagged), seeded by `run_seed + level`,
  with the Â§10 party sizes. Non-boss HP/ATK take the base
  `+8%`/level scalar times flagged tiers (**Ã—1.10 at L6â€“10, then +0.04 per level
  to Ã—1.50 at L20**, retuned from the old Ã—1.50/Ã—1.75 steps); bosses sit on 5/10/15/20, **replace the base scalar** with
  their table multipliers, then take the same tier multiplier plus a global
  **Ã—1.30 HP / Ã—1.15 ATK boss buff** (L10 shares the early tier, all flagged). A
  regular **boss wave holds the party at the Entrance for 6 s (180 fixed ticks)**
  before movement so the boss track can establish itself; only the deterministic
  tick advances, heroes sit in `SPAWN`, and `RaidSim.spawn_hold_active()` reports
  it. The hold applies to L5/10/15/20 only, never endless, and it stays at
  **1x** even when fast-forward is on so its six seconds are real time.
  **L1â€“10 heroes take a separate flat Ã—0.90 HP/ATK
  trim** layered on top (Turtle Knight exempt; L11+ unaffected; flagged). **L16â€“19 elites** are a
  seeded **25%** of non-boss heroes: **+10 detect** and an "Elite" name prefix
  (numbers flagged). **RESULTSâ†’BUILD advances `run.level`** (capped at 20 in a
  regular run, uncapped in endless); the next BUILD phase arms the next wave,
  the phase chip shows `BUILD Â· 2`, and theft/bounty use the hero's capped reward
  level. **Endless waves** start at L21 from the VICTORY screen: six seeded
  non-boss heroes from the same rarity table (L12+ Turtle Knight gate included),
  no bosses or elites, HP/ATK compounding by **Ã—1.11 per level above 20**, and
  L20-capped rewards. **L20 win:** **any** completed regular L20 raid enters
  `RUN_END` with reason `win` â€” final boss downed or escaped â€” and the win is
  checked **before** an empty Hoard, so the phase chip reads `VICTORY`, no
  results fade runs, and **NEW RUN** / **ENDLESS MODE** stay reachable. **Souls**
  are awarded on win or loss (**21** on win, **level âˆ’ 1** on loss capped at L20
  in endless), carried across in-session runs, and shown in the HUD chip.
- **Results â†’ BUILD:** when the raid ends, the results screen stays fully visible
  until a click/Space (with a **CLICK TO CONTINUE** prompt), then a full-screen
  black overlay fades in over **2 s**, then the same board and three-stock-tab
  sidebar (UNLOCKS drawer closed) fade back in over **0.4 s** with START NEXT
  WAVE armed (no
  scene switch, store phase, or Back button). `GameState.finish_results()`
  owns the between-raid cleanup (**lock re-lock â†’ roamer return â†’ slime splits â†’
  surviving-egg advance/hatch â†’ full-HP monster restore â†’ level advance**) behind
  the fade; `GameState.continue_endless()` reuses the same cleanup before jumping
  to L21 without a fresh run or extra Souls. The sidebar shows the live Hoard and
  the next raid level; placement spends gold in BUILD, except a reserve deploy
  which is free.
- **Camera:** `scripts/ui/camera_rig.gd` is presentation-only. BUILD/RESULTS
  show the whole board at **1.2Ã—**; RAID zooms to **2.0Ã—** (about half the
  board) and follows the **centroid of living heroes**, clamped to the board.
  It snaps on phase changes, then smooth-follows during RAID; the 30 Hz sim
  never reads camera state. A tiny **0.18 s offset shake** fires on hero/unit
  downs, with a larger kick on boss spawn and a perfect ULT; it drives only
  `Camera2D.offset` and clears on phase snap, never the followed position.
- **Combat VFX (presentation-only):** `scripts/ui/vfx_layer.gd` is a runtime
  `VfxLayer` created above `RaidView` and below the HUD. `RaidSim` emits
  `unit_damaged` / `hero_damaged` / `bounty_paid` / `theft_taken` (including trap
  damage, re-emitted as `hero_damaged`), `GameState` re-emits them, and the
  controller spawns short-lived floating numbers (white monster/egg hits, red
  hero hits, orange traps, gold ultimate) and `+Ng`/`-Ng` coins that arc into
  `HUD.hoard_screen_position()` while `HUD.pulse_hoard()` flashes the plate
  (green income, red shake on theft, red pulse at â‰¤20g). `trap_activated` also
  spawns a short trap burst (rising spikes, blooming gas, or a boulder that drops
  in and rolls to the corridor edge), `trap_revealed` spawns a cyan `SPOTTED`
  callout + ring while `BuildOverlay` breathes a blue room border and `UnitView`
  draws a cyan eye badge + ring for the party's shared reveal (all clear at raid
  end), and `RaidView` draws the ULT **fully opaque circle ring** (red/yellow/lime/
  bright-green peak/maroon overshoot bands, opaque CIRCLE / TAP / SPACE label with a hard 2px font shadow (no plate), halfway cue) and the
  **parked preview hold** (marker waits at the start, pulse only,
  then one sweep) from read-only `RhythmUltimate` progress. On resolution the
  controller also calls `VfxLayer.spawn_ultimate()` with the style and ATK
  snapshotted at `ultimate_ready`, so style glyph particles alternate with the
  band colour (perfect bright green + gold, good yellow, baseline off-white;
  a miss emits none) and the count rises for perfect/high-ATK carriers from the
  pure `UltimateFx.particle_recipe()` (flagged â‰¥13 / â‰¥40 ATK cutoffs, capped 28).
  The ring, bar, and both result stamps use `VfxLayer.center_local()` to keep
  their **y at the viewport centre** through RAID pans/shakes while their **x
  tracks the ultimate carrier's token**; the flashing ULT
  button stays on the charged room as the click target. `UnitView`/`RaidView`
  apply a brief white
  flash + squash/stretch on hits through shared `HitFx`; `RaidView.hero_world_position()`
  is the authoritative hero anchor and `UnitView.target_kind_string()` /
  `hero_target_position()` the shared target anchors, so VFX origins match drawn
  tokens. ULT verdict stamps fire only on resolution at that carrier anchor, and queued
  tutorial hints pause until then. Shared `FxMath` envelopes keep pulse, fade, ring, loop, overshoot, and
  particle math identical across the pure FX modules: circle band boundaries live only
  in `RhythmUltimate`, and the view ends green at the 100% late boundary with only
  a view-only 5px maroon cap past it.
  `RaidSim` also emits VFX-only `hero_attacked`, `unit_attacked`, `hero_healed`,
  and `monster_regenerated` facts (re-emitted by `GameState`) for
  `RaidFx.ATTACK_STYLES` rows with boss override fields and green
  cleric-heal/regen `+N` pulses; `hero_attacked`/`unit_attacked` also start the
  attacker's one-shot attack clip in `RaidView`/`UnitView`. `wave_spawned`
  (emitted by `GameState`) feeds entrance portals, and `theft_taken` leaves a
  loot afterimage before the instant teleport-out. `hero_downed` / `unit_downed` spawn death puffs (hero
  deaths add decorative coins), and `egg_destroyed` adds a red `NO HATCH` flash.
  `RaidView` brackets the hero's current target, adds warm-yellow brackets on the
  hero an active/charged ultimate would damage, breathes a living route glow with
  gold baited-segment shimmer, hides non-boss hero names by default (bosses keep
  the slammed nameplate) and rides each HP bar just over the sprite head, slams
  boss nameplates/aura, and draws the L16â€“19
  elite gold rim + ember from `wave_spawned` + read-only hero state; `UnitView`
  runs the `EggFx` shell shimmer/cracks/about-to-hatch ring and reads roaming
  state for roaming-monster streak/landing-flutter cues (Bats and Ghosts) on a
  view-only clock. `GameState`'s
  `monsters_restored` VFX-only fact drives a green sweep per occupied token row at
  RESULTSâ†’BUILD. The sim never reads any of it; remaining ideas are tracked in
  `VFX_TODOS.md`.
- **Hero pathing:** `Pathfinder` is priority-weighted A*. Entering a room costs
  `1 - priority`: monster **0.0**, nothing **-0.1**, trap **-0.1**, baited
  monster **+0.2**; an **avoid** hero (Dwarf/Turtle Knight) pays **-0.4** for a
  guard and a **seek** hero (Fighter) treats one as **+1.0**. A guard is mildly
  attractive for baseline heroes (cost 1.0 vs an empty room's 1.1) so plain
  monster builds actually engage. A living baited monster â€” item-baited or an
  innate Mimic lure â€” overrides the guard row; lower total wins, ties go to the lowest
  room id. Traps stay graph-neutral because avoidance is local. Routes are
  chosen at raid start; the item shop equips `hero_bait` on a placed monster via
  `MonsterState.item_id`, and `data/monsters.json` gives the Mimic the same lure
  for free via `draws_heroes`. The key run
  passes the locked edge as `blocked_edge`, so the backtrack cannot tunnel
  through the door.
  **Archetype strategies (Â§10):** `HeroState.ARCHETYPES.path` sets
  `HeroState.path_strategy`; **Peasant and Wizard** use `random` (seeded walk
  over corridor-linked rooms that can still reach the Hoard, capped at
  shortest **+4 rooms**), **Dwarf and Turtle Knight** use `avoid` (empty/trapped
  halls toward loot, around monsters; Dwarf's 75% detect vs Turtle Knight's 5%),
  **Fighter** uses `seek` (monster room
  entry is free â€” guards first, then loot), **Cleric** uses `follow` (copies a party member's
  raid-start route; random when alone). All strategies still end at the Hoard;
  bosses inherit theirs. Key-run/resume legs reuse the strategy except a
  follower, which falls back to `avoid`.
- **Lock & key (M6):** the one **60g** pair takes two clicks from the **LOCK +
  KEY** card: first an **already-built corridor** (buy the corridor first; the
  door is not a link), then a player-chosen open, non-fixed room on the entrance
  side that is reachable from the Entrance without crossing the door. The
  controller stages `pending_lock_edge`; `RoomValidator.key_room_error()` checks
  the clicked room, and a refusal costs nothing while keeping the corridor
  staged. `RoomValidator.key_room_for_lock()` remains only as a headless/tool
  fallback. The key is a **free marker** and uses no monster or trap slot, so the room keeps the normal
  content rules. A **non-boss wizard** rolls a seeded
  **25%** pick when it reaches the door; a success opens the door party-wide, and
  a miss or any other archetype backtracks for the key. When the door opens,
  allies already backtracking finish the corridor they are on and resume toward
  the Hoard only at a room centre â€” never mid-corridor, which would cut across
  walls â€” and a delayed ally never counts a second key run. `RaidSim.start()` and
  `GameState.finish_results()` both re-lock the door, so it is closed for every
  raid. Bosses never pick, even wizard-archetype bosses. In BUILD, the locked
  corridor's **SELL LOCK 60g** button sells the pair at **100%** via
  `BuildSystem.sell_lock()`, leaves the corridor built, and auto-re-arms
  **LOCK + KEY** (the re-arm reserves 60g again immediately; canceling the card
  returns the full 60g refund); `BuildSystem.sell_corridor()` still refuses the
  locked link itself. The freed corridor becomes a normal 50%-refund link that
  obeys the usual Hoard/Key path guards.
- **Combat:** monsters are stationary guards. Heroes act before monsters each
  tick; heroes target the lowest-HP living monster (or, if none remain, the
  lowest-HP egg), monsters the lowest-HP hero in the room. A **cleric** sharing a room with a
  living non-cleric hero spends its attack tick healing **every such ally for
  its current ATK** (capped at max HP) instead of damaging a defender; clerics
  never heal clerics, and a lone cleric attacks normally (scope flagged Â§17).
  A **shaman** mirrors that on the monster side: with a living non-shaman
  monster in its room it heals **every such ally for its ATK** (capped at max
  HP) instead of attacking; shamans never heal shamans, and a lone shaman
  attacks normally. Every placed monster restores to full HP next build phase,
  downed or wounded.
  **Ranged vs melee:** **Satan**, **Magician**, **Seer**, and the **Wizard** are
  ranged and hit any target anywhere in the same room (even before general
  combat begins: a ranged attacker fires as soon as the two tokens share the
  room, including while a hero is still walking from the doorway to the room
  centre), emitting the
  VFX-only `ranged_attacked`
  fact (`VfxLayer.spawn_ranged_shot()` projectile cue); the sim never reads it.
  Every other attacker is melee and must close to within **32px (two tiles)** of
  its target, spending a tick to step toward it until in range. `RaidSim.MELEE_RANGE_PX`
  and the shared `CombatLayout` token row keep sim range checks and `UnitView`
  draw positions on the same points.
  Eggs do not change A* priority or charge the ultimate (flagged assumption).
- **Monster regen:** a living monster heals its roster `regen` **HP/s** once per
  second during a raid, capped at max HP. Fractions carry (**0.5 HP/s = 1 HP
  every 2 s**); downed monsters never regen. Values live in `data/monsters.json`
  and are validated by `DataDB` (`0` is legal).
- **Roaming monsters (Bats and Ghosts):** both are the moving exceptions
  (`roams_between_rooms`), using the same rules. During a raid a roamer leaves
  its lair and flies a **seeded-random path through corridor-linked unlocked
  rooms** (RNG seeded from `DungeonRun.run_seed`), avoiding an immediate
  backtrack when another room is available, and pauses to fight in whichever
  room it occupies. A roamer in flight is **not targetable**; a settled hero
  re-engages when one lands in its room. A roamer **never passes a hero in a
  corridor**: a settled roamer holds its hop while a hero walks an incident
  corridor, and an in-flight roamer aborts back to its room if a hero enters
  that corridor, so the fight resolves in the room. At RESULTSâ†’BUILD every
  roamer **returns to its lair** before slime splitting/full-HP restore, keeping
  `RoomValidator` legal.
- **Slime split:** at RESULTSâ†’BUILD, a **living** slime that was the only
  monster in its room splits into a free second slime, **before** every monster
  restores to full HP. A downed slime never splits.
- **Eggs & reserve (M5):** `data/eggs.json` is a **four-row fixed egg pool**
  (`bat`, `skeleton`, `zombie`/Frank, `dragon_whelp`/Red Dragon; no `min_level`
  gate); each row is priced at **`economy.egg_price_percent` of its monster**
  (55 now, i.e. 45% off; rounded, 1g floor) and incubates **1â€“2 completed
  raids** (Bat/Skeleton 1, Frank/Red Dragon 2). The **EGGS** section inside the
  **Monsters** tab (between direct stock and **UNLOCKABLE**) carries the four
  **Buy Egg** cards: header `EGGS`, exact description `Place in room and keep them
  safe till they hatch!`, the incubation line, a **BUY EGGS** divider, and a
  **yellow per-card discount
  banner** showing the real configured saving (`45% OFF Â· WAS 40g` for Bat, etc.)
  rather than a hardcoded 50%; the conditional **HATCHED MONSTERS!** reserve is
  its own section pinned at the **top of the Monsters tab** above direct stock
  (hidden while empty); there is no separate EGGS tab and no level gate,
  no deterministic offer, and no Souls gate. Hovering **Buy Egg** grows the
  card and expands a warning led by **FRAGILE. INCUBATES FOR 1â€“2 RAIDS.**, then
  HP/no-attacks and no-refund/no-hatch copy, and a BUILD hover over an
  egg room repeats it on the board. An egg occupies a monster slot
  (same â‰¤4 cap and trap XOR) and is a fragile incubating defender with
  `max(5, roundi(0.5 Ã— base monster HP))` HP: heroes target it, `RaidSim` routes
  hits through `damage_calc`, and a destroyed egg is erased from `room.eggs`
  immediately with **no refund, hatch, bounty, `kills`, or `monsters_fielded`
  credit**. `BuildSystem.advance_eggs()` runs at RESULTSâ†’BUILD **after** slime
  splits and **before** the full-HP monster restore, so only surviving eggs
  hatch and a lost run never hatches. Hatches join `BuildSystem.reserve` and
  deploy free via `place_reserve()` (`last_hatched` records each hatch's name and
  room). A raid that hatches returns BUILD on the Monsters tab and scrolls the
  top reserve into view (`scroll_monster_tab_to_reserve()`). The egg glyph shows
  one pip per remaining raid, an HP bar during RAID/RESULTS, and a gold ring when
  ready.
- **Souls spend (M7/options only):** `data/souls.json` defines five first-pass
  unlocks â€” **Boulder 8 Souls**, **Gas Vent 10 Souls**, **Seer 20 Souls**,
  **Mimic 18 Souls**, **Blue Dragon 21 Souls**
  (rows/costs flagged). `GameState.soul_vault` survives `new_run()` in memory;
  `buy_soul_unlock()` spends Souls in BUILD only after the vault accepts the
  exact option, without touching gold or stats, and a missing/stale vault fails
  closed. `BuildSystem` gates only direct monster/trap purchases; Buy Egg and
  egg hatches are never gated. Gated stock stays in its normal tab, shows its
  Souls unlock price in purple, takes Souls on the first click, then emits the
  normal stock signal so the second click arms the gold purchase (flagged
  interpretation); the following room/monster click spends gold through
  `BuildSystem`. The closed UNLOCKS drawer shows the `UNLOCKS` header, the
  `SEED Â· <n>` COPY card, the last-run outcome/award, the vault cards, and the
  debug profile totals card. A **debug-only disk profile** at
  `user://souls_debug.json` silently saves Souls, vault ids, and the lifetime
  sum of the four RESULTS stats (`downed` / `theft` / `bounty` / `escaped`) plus
  the raid count after each completed raid and Souls spend; boot never loads it
  and there is no start screen. HUD **LOAD** / **CLEAR** buttons are the only
  access paths; CLEAR deletes the debug profile, erases the real run save, and
  starts a fresh game (flagged debug convenience), and malformed files fail
  closed. Separately, the **real
  run save** at `user://run_save.json` silently snapshots the whole live run
  between BUILD levels (on `new_run`, RESULTSâ†’BUILD, endless continuation, every
  successful BUILD buy/refund or Souls spend, module flips, debug jumps, and
  RESULTS/RUN_END) and **auto-resumes on boot**, skipping the welcome tutorial
  and showing a resume status line. It stores seed/level/endless/gold/Souls/
  lifetime stats/vault/module flags/corridors/unlocked rooms/lock/monsters/eggs/
  traps/reserve/instance counters. A RESULTS save finishes the interrupted
  between-raid cleanup + level advance on load; a RUN_END save restores the end
  screen. Headless tests/tools skip auto save/load (explicit `save_run()` /
  `load_run()` still work), and a malformed/unsupported save fails closed without
  touching the live board.
- **Ultimate:** the first hero entry into a room with a living monster opens a
  **4 s ready window**; a beveled **ULT! button flashes gold/white** over the
  room. Space/click holds the **fully opaque** colour-coded ring still for a
  **0.5 s lead-in** (taps ignored so the bands read), then starts a seeded
  **20â€“30 tick (0.67â€“1 s) circle** (x1 / x1.5 / x2 / x2.5 by fill; red / yellow /
  lime / bright-green peak / maroon overshoot bands, an opaque
  **CIRCLE / TAP / SPACE** label with a hard 2px font shadow (no plate) that switches at halfway;
  100% is too late x1 and the bar still runs); the first tap locks that band,
  then a **0.6 s parked preview** (the marker waits at the start and only pulses)
  and a **1 s sweep** (perfect centre at 0.5 s) take the second tap. Taps during
  the lead-in and preview are ignored. Bar bands: perfect **175%** / good **115%** /
  baseline **100%**; damage is `round(ATK Ã— 3 Ã— circle Ã— band)`. Once per room
  per raid; a lapsed ready window or sweep is a miss (a late circle is not).
  The ring/bar and both result stamps keep their **y at the viewport centre**
  (shared `VfxLayer.center_local()`) while their **x sits over the monster that
  owns the ultimate**, so they follow the RAID camera and stay attached to the
  body firing; the flashing ULT button remains on the charged room as the
  click target. Centre-screen tutorial hints pause while the ring/bar is live
  and resume on the resolution verdict. A **visible tutorial card freezes the
  whole raid** (movement, damage, regen, traps, loot, and the ready clock); the
  rhythm ULT freezes everything except its own clock and taps via
  `RaidSim.step_ultimate_only()`, so the ring/bar still resolves. Verdict stamps
  are resolution-only. Both taps and the circle roll are logged in
  `RaidSim.input_log`; circle rolls come from the run seed so explicit seeds
  still replay. The **first activation of each run** is a flagged **practice
  rep**: its circle fills **50% slower** (30â€“45 ticks) and its good band gains
  **4 ticks** (clamped), while the perfect window and payouts stay normal. It is
  spent at activation and stored on `DungeonRun.ult_assist_used` (round-trips
  through the run save); direct `RhythmUltimate`/`RaidSim` constructions default
  the assist off, and only `GameState`-started raids inherit it. The controller
  labels it **PRACTICE ULT** and the ULT tutorial card names the wider first
  window.
- **Combat fields and modules (M9):** `armor`/`pierce` are **base** fields on
  `MonsterDef`/`MonsterState` and `HeroState`, with `pierce` also on `TrapState`
  (defaults 0/false except the four base monster piercers and Spike Pit /
  Skullsplitter; the raid-state classes keep `base_*` copies for module restore).
  Armor is an integer **percent** reduction (0â€“100, clamped); pierce ignores
  armor entirely; positive hits floor at 1 after rounding. Every hit routes
  through the one `scripts/systems/combat_modules.gd` `damage_calc()` hook in
  hero attacks, monster attacks, traps, and the ultimate, even with every module
  off. `CombatModules` resolves `combat.modules.<id>` (plus project-section
  aliases), restores base fields at `RaidSim.start()`, and only then layers
  optional overrides onto raid instances. `armor_pierce` ships on by default
  (`combat.modules/armor_pierce=true` in `project.godot`), while direct
  `CombatModules.new({}, false)` stays module-free for tests. It uses
  `data/combat/armor_pierce.json` for confirmed percent-point overrides â€” Golem
  4, Mimic 3, Zombie 0 monster armor; Fighter 25, Cleric 2, Dwarf 25 hero armor;
  pierce on Wizard, Golem, Spike Pit, and Skullsplitter â€” never rewriting the
  base JSON tables. The M9 armor pass gave the 11 non-piercing monsters **+1
  ATK**; later playtest tuning sets the current values (Skeleton 8, Spider 6,
  Zombie 5), and
  Spike Pit / Skullsplitter carry base trap pierce. Turtle Knight's **65%
  armor** is a base hero rule; its 80 HP / 5 ATK / 1.0 s interval / 2.4 speed /
  5% detect statline and draw weight are flagged first-pass tuning.
  `tests/test_m9.gd` covers data, default-on config/per-run flags, base percent
  armor/chip damage, hero armor, trap pierce, and module overrides;
  `tests/test_tutorial_scene.gd` covers the L12 `ARMOR` card; `tests/test_m7.gd`
  and `tests/test_hero_strategy.gd` cover the L12 gate and `avoid` pathing.
- **Balance harness (M8):** `scripts/tools/balance_harness.gd` runs **seeds 1..N**
  through the real `GameState`/`RaidSim` loop with fixed
  `balanced` / `monsters` / `traps` / `half` / `items` / `expensive_items` /
  `bait_and_key` build policies (`all` runs the seven). `traps` and `monsters`
  are pure-stock runs, `half` alternates trap and monster rooms, `items` fills
  monsters then equips the cheapest affordable item on each holder, and
  `expensive_items` tries the priciest affordable item first (falling back when
  gold is short). `bait_and_key` reserves **150g** before corridor buys, puts the
  one lock on corridor 8-11, buys rooms 2 and 5's traps before any monster spend
  so the key-run gauntlet is never starved, fills
  other rooms from a rotated mix of monster types, and baits the room-1 guard.
  Corridor buys in the other policies stop with **65g** reserved so each policy
  can field defenders. It prints per-level win/breach/theft/bounty/gold/ULT rows
  and can write a JSON report. Breach is **reported only** (loss stays
  disabled), no ultimate taps are sent by default, and `--ult=good` is a flagged
  harness-only estimate that fires one scripted GOOD circle + GOOD bar tap per
  ready room while combat freezes for the minigame. Each raid is capped at 6000
  ticks (200 s), and invariant failures exit non-zero. CLI args must follow
  Godot's `--` separator.

## Economy / balance quick reference

All prices live in Â§6.1 (`data/economy.json` in the plan). Key numbers:
start **120g**, corridor **15g** (fixed; one specific gap between adjacent rooms
â€” the only board purchase, since room slots already exist; the starting
top-row/right-column L is free), lock+key **60g**, monsters
**10â€“2500g** (16-row wide ladder = late-game sink; Dragon Whelp is egg-only,
Blue Dragon is Souls-gated direct stock),
items **20â€“200g per copy** (no
purchase cap, 1 per monster; master stat copies at 3Ã— base swing / 25% above the
old 2Ã— price: +75% ATK, âˆ’60% interval, +75% max HP for 75/113/88g),
**monster sell = 50% of roster price**,
**trap sell = 50% of base price**, **corridor sell = 50% of its 15g price
(7g)**, and **lock + key sell = 100% of its 60g price (60g)** (rounded down, 1g floor: Slime 25g â†’ 12g, Skeleton 90g â†’ 45g; Spike pit
25g â†’ 12g, Choke vent 35g â†’ 17g, Boulder 90g â†’ 45g, Gas vent 75g â†’ 37g;
corridor 15g â†’ 7g; items
lost, eggs refused; non-locked corridor sales refused if they cut the only
Hoard/Key Room path; selling the lock keeps the corridor built, clears the key
marker, and auto-arms LOCK + KEY),
**eggs = `economy.egg_price_percent` of the monster** they hatch into (55 now â†’
**45% off**, rounded, 1g floor: Bat 40g â†’ 22g, Skeleton 100g â†’ 55g, Frank 170g â†’
94g, Red Dragon 1818g â†’ 1000g; yellow banner shows the actual discount and
original price), incubating **1â€“2 completed raids** in a monster slot; four fixed
rows in the Monsters-tab egg section, no level gate.
Traps **25/35/90/75g** (spike/choke/boulder/gas) and **320/250g** masterworks
(Silent Maw/Skullsplitter); every trap is permanent and cooldown-gated with no
uses or re-arm fees. Kill bounty = `10g Ã— hero level` through L7, then
`10g Ã— 7 + 5g Ã— (L âˆ’ 7)` from L8 (**135g at L20**, flagged). Theft =
`6g Ã— hero level` per looting hero. Run = **20 levels**, bosses at
**5/10/15/20**.

**Run-end rules (M3/M7 + endless):** the Hoard is the health bar, so `gold == 0`
at raid end ends the run at **any** level, including endless â€” except that a
completed regular L20 raid always wins first (below). The **level-3+
strict-majority breach** loss is currently **disabled** by directive
(`escaped Ã— 2 > spawned` stays commented out); levels 1â€“2 were always exempt.
Checks run when the raid ends, after same-raid bounty income. A loss enters
`RUN_END` (no store fade). On **L20** of a regular run, **any completed raid
wins** (`end_reason == "win"`, `VICTORY` chip, no store fade) â€” final boss
downed **or** escaped â€” and the win is checked **before** the empty-Hoard loss,
so **NEW RUN** and **ENDLESS MODE** stay reachable; an escaped boss no longer
leaves level 20 retryable. Endless waves have no fixed boss and end only on an
empty Hoard. The opt-in **`[demo] enabled`** flag (`demo.enabled` in
`project.godot`, default false) moves the regular win to **after the L5 raid**
(checked before the empty-Hoard loss), pays **0 Souls** on either outcome, and
hides/refuses ENDLESS MODE. Both outcomes normally award **Souls**
flat: **21** on a win, **level âˆ’ 1** on a loss (floored at 0, L20-capped in
endless), and `new_run()` carries the total forward. On VICTORY, **ENDLESS MODE**
keeps the same run/seed/Hoard/Souls and starts L21 instead of resetting: six
seeded non-boss heroes,
Ã—1.11 compounding HP/ATK per level, and bounty/theft/Souls capped at their L20
values (so a later endless loss still pays **19 Souls**); entering endless pays
no second award. **R** or NEW RUN starts a fresh run with a new seed; passing an
explicit non-negative seed still replays deterministically.

## Environment & tooling

- **OS:** Windows; the shell is **PowerShell**.
- **Engine:** Godot **4.7**, GL Compatibility renderer.
- **Godot binary:** set `$env:GODOT` to the **console** build
  (`C:\Users\azure\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
  here â€” the `.exe`-named item is a **directory**; the console build is not on
  PATH). `run_tests.ps1` also checks that fallback path and `godot`/`godot4` on
  PATH, so no per-command `$godot` variable is needed.
- Prefer the pre-approved temp dir for scratch files:
  `C:\Users\azure\AppData\Local\Temp\opencode`.

Headless commands (PowerShell, repo root):

```powershell
.\run_tests.ps1                 # all tests, auto-discovered, PASS/FAIL per test
.\run_tests.ps1 -Import         # import first, then all tests (fresh clone/assets)
.\run_tests.ps1 -Filter tab_wipe -VerboseOutput   # subset by filename

# Other one-offs still use $env:GODOT directly:
& $env:GODOT --headless --path . --import
& $env:GODOT --headless --path . --script res://scripts/tools/balance_harness.gd -- --seeds=3 --strategy=all --out=build/report.json
& $env:GODOT --headless --path . --quit-after 10       # boot smoke test
```

`run_tests.ps1` auto-discovers every `tests/test_*.gd`; when you add a test you
do **not** edit any command list. It exits non-zero if any test fails.

New tests should `extends TestBase` (`tests/support/test_base.gd`) instead of
`SceneTree`. It supplies `_failures`, `_check()`, `_finish(message)`, the
deferred `_run()` start, `await boot_dungeon()` (fresh run + scene + `state` /
`data` / `dungeon` / `hud`), and `at_rest()` â€” see
`tests/test_build_contract.gd` or `tests/test_item_equip_scene.gd`.
Older tests still `extends SceneTree` and define their own harness; both work.
Keep helpers in `tests/support/` so the runner does not discover them as tests.

- Harness options must follow Godot's `--` separator; defaults are
  `--seeds=20 --strategy=balanced`, and no JSON is written without `--out`.
- macOS `._*` AppleDouble files were removed from the asset packs and are
  gitignored, so `--import` should not print resource-fork warnings.
- **Never hand-edit `tile_map_data`** in a `.tscn`: it is a base64
  `PackedByteArray`. Decode it with a headless `SceneTree` script instead.
- Tests and tools are `extends SceneTree` scripts using `_initialize()` and
  exiting with `quit(0)` / `quit(1)`; `.godot/` is regenerated by `--import`
  and is gitignored.

## Discrepancies to verify with the user (don't assume)

1. **Creature-sheet license.** `roguelikecreatures.png` is wired and credited to
   Joe Williamson (@JoeCreates), but no license line is recorded locally and the
   listing did not expose one. Confirm before commercial distribution.
2. **Art direction is settled for now.** The board still uses the 16Ã—16
   top-down sheets; `monster_art.gd` wires the bundled red flying-dragon sprites
   for Dragon Whelp/Blue Dragon plus the `art/` idle loops for Slime, Bat,
   Skeleton, Ghost, Seer, Golem, Satan, Spider, Shaman, Mimic, Zombie, Hyenafolk,
   and Goblin, with Golem (`golem-walk`/`golem-atk`/`golem-die`) and Satan
   (walk/attack/death) also supplying walk/attack/death clips. `hero_art.gd`
   wires front-facing idle/walk/attack/death clips for the LPC peasant
   (`art/character-spritesheet-peasant.png`), the LPC wizard
   (`art/character-spritesheet-wizard.png`), and the baldric cleric
   (`art/baldric*.png`). The rest of the isometric packs stay bundled but
   unwired. **Flagged:** the chosen sheet rows are front/down by LPC
   convention but cannot be visually confirmed headlessly; the wizard/baldric
   sheet provenance is recorded in `CREDITS.md`. Confirm only if the user wants
   to switch art direction.
3. **"Keeper" character is not wired.** There is no player character in the
   design or code; `CREDITS.md` no longer claims a keeper sprite. Confirm only if
   the user reopens that scope.

When in doubt, ask the user rather than guessing â€” they move fast and correct
the doc directly.
