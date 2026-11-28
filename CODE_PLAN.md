# REVERSE DUNGEON 2 — Code Plan

> Companion to `PLAN.md`. **`PLAN.md` is the source of truth for design**; this
> file is the implementation map: how the design becomes Godot 4.7 / GDScript.
> Numbers live in `PLAN.md`; this doc names files, systems, data shapes, and
> build order.

Status: **M9 shipped — the opt-in combat module framework and `armor_pierce` landed (M8 shipped earlier).** The fixed 12-room board
starts with the top row + right column open and connected, further rooms are
corridor-gated, and the contained HUD (`scripts/ui/hud.gd`) plus headless checks
exist. M1 adds deterministic A* room routing, Hoard theft, instant teleport-out,
and raid playback. M2 adds the monster roster, room content caps, stationary
combat with passive per-second monster regen and roaming bats, the rhythm
ultimate, build-mode monster placement, `UnitView`, the 2.0x party-follow raid
camera, and priority-weighted hero routing (now with per-archetype strategies:
peasant/wizard roll seeded random routes, dwarf avoids guards, fighter seeks guards,
cleric follows a party member). The wave slice adds all five hero
archetypes, L1-L5 scripted parties, bosses at 5/10/15/20, and RESULTS→BUILD level
advancement. M3 adds the Hoard economy: theft takes `7g x hero level` and kill bounties
pay into the same pool (`10g x level` through L7, then `10g x 7 + 5g x (L - 7)`
from L8; 135g at L20, flagged), an empty-Hoard loss at any level, and a
level-3+ strict-majority breach loss over the spawned wave (currently disabled
in the build by directive, kept commented); checks run at raid end. RESULTS waits for a click/Space, fades for 2 s, and returns to the same
BUILD board with the sidebar **in place on the same board**; there is no store
phase, Continue button, Back button, or scene switch. The right-hand sidebar
registers exactly Monsters/Traps/Items stock tabs plus a closed UNLOCKS drawer
(no Souls tab), per-monster Buy Monster and Buy Egg rows, the live Hoard, the
next level, and a START NEXT WAVE button. M4 adds
the six-trap stock (Skullsplitter's `double` is a 2x single-hero burst; Silent
Maw is undetectable and capped at one per dungeon), the seven-item shop (four
base + three master stat copies), local trap avoidance, and bait-weighted
routing. M5 adds
`data/eggs.json` as one depth-gated per-monster pool with a Buy Egg row per
monster (`min_level` gates each row),
eggs sharing the four monster slots as fragile destructible defenders,
incubation counted at RESULTS→BUILD for survivors only, and a free-deploy
reserve of hatched monsters; destroyed, unhatched, and lost-run eggs never
hatch. M6 adds the one 60g lock + Key Room
pair: the lock must sit on an already-built corridor, the Key Room is auto-chosen
on the entrance side (the eligible room nearest the Entrance — farthest from the
lock — with the key as a free marker that uses no monster or trap slot), wizards
roll a seeded 25% pick, everyone else backtracks for the key with the locked edge
blocked in A*, and the door regenerates at the next raid. M7 starts with seeded
L6–20 archetype draws (`run_seed + level`) and L16–19 elite variants, then adds
the **L20 win + Souls core**: a downed final boss ends a won run, an escaped
boss leaves L20 retryable, wins pay **21 Souls** and losses pay **level − 1**,
and the total carries across session runs with a HUD readout. Default runs roll
a fresh seed (explicit seeds still replay deterministically). Boss room-breaking
is shelved: bosses keep their archetype abilities and still never unlock doors.
The Souls vault layer is in: a session-wide vault gates four direct store rows,
gated rows take Souls on their first click and then arm the normal gold buy, and
a closed UNLOCKS drawer shows the shareable seed; the row choices, costs, and
second-click gold-buy interpretation are flagged. M8 adds the
headless balance harness (`scripts/tools/balance_harness.gd`): N seeds × fixed
build policies produce per-level win/breach/theft/gold rows and a JSON report.
M9 adds `scripts/systems/combat_modules.gd`: per-run flags, `data/combat/<id>.json`,
and one `damage_calc` hook. Only `armor_pierce` ships (flat armor with a 1-damage
floor plus a pierce keyword); its retuned rows are confirmed and all other modules
stay off/unshipped. Souls row/cost tuning and juice remain flagged.

---

## 1. Non-negotiables

These come straight from `PLAN.md` and are enforced in code, not in review:

- **Godot 4.7**, GDScript, GL Compatibility renderer.
- **Exactly one real scene:** `dungeon.tscn` owns build, raid, results, and the
  three-stock-tab sidebar that stays on the BUILD board across the results fade.
  The separate UNLOCKS drawer starts closed (no Souls tab); the top-left Souls
  plate and run-end award stay visible. Everything else is a component or
  overlay. No second scene or store phase.
- **No player character.** Input is build-mode placement plus the rhythm
  ultimate during a raid.
- **Deterministic 30 Hz sim.** Same seed + same input log ⇒ identical raid.
- **Data-driven where shipped.** Prices and roster/trap/item/egg/Soul rows live
  in `data/*.json` and validate through `DataDB`; hero archetypes and waves stay
  in `hero_state.gd` / `wave_spawner.gd` as a flagged deviation.
- **One validator per layer.** `RoomValidator` owns room/graph invariants;
  `scripts/tools/validate_data.gd` checks the JSON tables. Nothing else
  re-implements them.
- **Human-editable scenes.** Named nodes, small scripts, no giant embedded
  sub-resources, no logic in `.tscn` files.

---

## 2. Shipped project tree (M9)

The one scene stays at the repo root (`dungeon.tscn`, per §14.4). The shipped
data is `data/{economy,monsters,traps,items,eggs,souls}.json` plus
`data/combat/armor_pierce.json`; the three autoloads are `EventBus`, `DataDB`,
`GameState`. Hero archetype and wave tables remain in GDScript
(`hero_state.gd`, `wave_spawner.gd`) as a flagged deviation from the older
"every content table is JSON" target. There is no `store.tscn` or
`scenes/components/` tree: the contained `hud.gd` owns the sidebar, results,
raid HUD, and meter roles, and `tests/test_*.gd` are auto-discovered.

```
res://
├── project.godot
├── dungeon.tscn              # main scene; build + raid + three-stock-tab sidebar with a closed UNLOCKS drawer (no Souls tab)
├── PLAN.md / CODE_PLAN.md / AGENTS.md / PROMPT.md
├── README.md / VFX_TODOS.md / CREDITS.md / credit.txt
├── data/
│   ├── economy.json          # §6.1 prices
│   ├── monsters.json         # §5 roster + prices
│   ├── traps.json            # §9 cheap traps + masterworks
│   ├── items.json            # §8 items
│   ├── eggs.json             # §7 depth-gated per-monster pool
│   ├── souls.json            # §11 unlock rows/costs (flagged)
│   └── combat/armor_pierce.json
├── scripts/
│   ├── autoload/             # event_bus.gd, data_db.gd, game_state.gd
│   ├── model/                # graph, run/room/hero/monster/trap/item/egg/Souls defs + run_scoring.gd, economy_rules.gd
│   ├── systems/              # build, room validator, pathfinder, loot, traps, raid sim, modules, ULT, waves, vault
│   ├── ui/                   # controller, HUD, camera, overlay/views, corridor sprites, FX modules and VFX layer
│   └── tools/                # validate_data.gd, balance_harness.gd
├── tests/                    # test_*.gd auto-discovered; support/test_base.gd + test_helpers.gd shared
├── dungeon_tiles.png / roguelikecreatures.png / MedievalSharp-Regular.ttf
├── 496_RPG_icons_cc0/        # CC0 sidebar icons
├── isometric-parts-02/ / rpg_sound_pack/   # bundled, unwired packs (CREDITS.md)
└── egg.png / wolf_pup.png / painting-16.jpg # unwired loose art
```

Keep the three autoloads to three. If another wants to exist, it belongs in
`systems/` as a plain `RefCounted` owned by `GameState`.

---

## 3. Scene trees

### `dungeon.tscn`

As built through M2 (these node names are stable `@onready` paths):

```
Dungeon (Node2D)              ← dungeon_controller.gd
├── TileMapLayerTop (TileMapLayer, z_index=2, y-sorted)
├── CorridorSprites (Node2D, z_index=3)  ← corridor_sprite_layer.gd (every graph gap, free starting L included; only bought links flash gold)
├── TileMapLayer (TileMapLayer)    ← floors (existing art; never hand-edited)
├── Sprite2D                   ← Hoard sprite at (575, 496)
├── BuildOverlay (Node2D, z_index=3)  ← build_overlay.gd (room name/status labels hidden during RAID; Key Room glyph bobs in a pulsing gold halo; closed lock gate breathes red and the padlock glints; hovered room gets a breathing warm/cool rim; refused placements wobble red; view-only Hoard/Key corridor-guard routes hidden behind a default-off toggle)
├── UnitView (Node2D, z_index=3)      ← monster_art.gd registry + unit_view.gd (placed monsters + HP; add one registry row to swap a geometric token for an animated atlas sprite — Dragon Whelp uses the red flying-dragon flap; sprite axes cap at 64px or double a larger geometric baseline; new tokens land with a squash; live SELL button has a looping forge gleam, armed Buy Monster/Buy Egg hovers pop a matching forged PLACE HERE button, and an armed item hover pops a forged EQUIP button beside the exact token; eggs shimmer/crack and wear an about-to-hatch ring from EggFx math; roaming bats leave a faint streak and a landing flutter; defender_position() anchors the raid reticle)
├── RaidView (Node2D, z_index=4)      ← monster_art.gd registry + raid_view.gd (heroes, optional animated hero sprites from the same capped registry, hero routes hidden by default behind a view-only toggle, ULT circle ring/band marks/2-3 cue/parked preview hold/button/meter, living route glow with gold baited-segment shimmer when shown, red target brackets on the hero's current defender, boss nameplate slam + pulsing red aura and elite gold rim + slow ember from RaidFx envelopes)
├── VfxLayer (Node2D, z_index=5) ← vfx_layer.gd (runtime-created above RaidView; damage/coin labels, ULT verdicts + style-driven sweep arc + screen vignette, egg bursts + red NO HATCH flash, archetype/boss attack arcs, hero spawn portals, loot teleport afterimages, monster regen +N pulses, full-HP restore sweeps, hero death puffs + decorative coin spray, monster dust puffs, trap activation bursts, BUILD placement dust, room-unlock wipe, reserve-deploy arc, VICTORY gold burst, staggered board-reveal row shutters; fade motes use a child CanvasLayer at 101 above the black FadeLayer)
├── Camera2D                   ← camera_rig.gd: 1.2x full board in BUILD/RESULTS; 2.0x party-follow in RAID, easing to a just-fits full-board zoom when two heroes are ~400px apart; tiny event-driven offset shake
├── UI (CanvasLayer)
│	└── HUD (Control)              ← hud.gd owns every widget below
│		├── Hoard + Souls plate  ← caption + "95g", right-justified Souls readout
│		├── Phase chip           ← BUILD / RAID / RESULTS / RUN_END
│		├── Debug jumps          ← tiny DBG L20 + DBG ENDLESS buttons under the phase chip (HUD emits only; GameState sets L20 or endless L21 with 6000g, preserves run identity, returns to BUILD)
│		├── Sidebar              ← Monsters/Traps/Items stock tabs plus a closed UNLOCKS drawer button (no Souls tab), per-monster Buy Monster/Buy Egg rows with a 32px CC0 icon left of each stat/description footer, right-justified 32px CC0 icons on trap/item/lock cards, TabWipe (gold band + incoming-tab fade), 2px card hover lift/glow, looping selected-card sheen, Buy Monster/Buy Egg/START NEXT WAVE press squash, gold-bordered hatched reserve cards, 0.5 s delayed reserve-card pop + hatched-header drop, egg-status pulse on hatch, run-end Souls count-up, seed-copy flash (COPIED card), START NEXT WAVE (BUILD only)
│		├── UNLOCKS drawer       ← closed by default; UNLOCKS header, seed/outcome COPY card, and four N SOULS vault cards (view-only toggling, never a fourth stock tab)
│		├── TutorialBanner       ← centre-screen one-shot onboarding card (click-through, fades)
│		├── Results ticker       ← centre-screen four-stat count-in (ResultsFx values, click-through)
│		├── LEVEL banner         ← centre-screen overshoot slam for the next wave
│		├── Souls award card     ← run-end purple-flip card (VICTORY / RUN OVER)
│		├── Status strip         ← one short last-event line
│		└── help_label           ← one short contextual hint
└── FadeLayer (CanvasLayer, layer=100)
	└── Fade (ColorRect)           ← black results->BUILD fade + board reveal
```

All milestone HUD widgets live under the single `HUD` node above; there is no
separate `Rooms`, `RaidHUD`, or `ResultsPanel` scene. The tilemap stays
untouched, `BuildOverlay` draws build state (room tints and the "Room N" / status
lines only outside RAID, so raids read against the raw tilemap) and bobs the free
Key Room glyph in a soft pulsing gold halo from its `_time` clock (pure
`key_marker_bob()` /
`key_marker_glow_alpha()` / `key_marker_position()` helpers, no rule reads them),
`CorridorSprites` reconciles from
`GameState.graph` to spawn one reusable square-tile `CorridorSprite` per corridor
(the free starting L included — its tilemap-baked art is gone) with a brief fade;
purchased links add a gold gap streak, side-by-side uses 3 rows, stacked adds a
top lintel row, and sales/new runs clear stale sprites while the graph keeps a
valid entrance→Hoard path; `UnitView` draws monsters and incubating
eggs, `RaidView` draws heroes, the flashing ultimate button, and the tappable ULT
fully opaque circle ring with red/yellow/lime/bright-green peak/maroon overshoot bands plus a ~5px dark-outlined maroon too-late cap past 100%, an opaque CIRCLE / TAP / SPACE label with a hard 2px font shadow (no plate) and halfway cue, the parked preview hold, and the
timing meter — ring/bar draws pinned to the viewport centre via the shared anchor — and the runtime `VfxLayer` draws transient
damage/coin labels, the independent screen-centre circle result stamp, the later
screen-centre bar verdict, a style-driven ULT sweep arc, a screen-edge ULT
vignette, egg bursts, and trap activation flourishes above the views but below
the HUD. The same registry pattern drives every egg/raid cue:
`scripts/ui/egg_fx.gd` (`EggFx`) holds pure shimmer/crack/ready-glow/NO-HATCH
envelopes, and `scripts/ui/raid_fx.gd` (`RaidFx`) holds one `ATTACK_STYLES` table
whose rows carry `boss_color` / `boss_sparks` overrides plus reticle, boss-entry,
elite-ember, spawn-portal, loot-afterimage, regen-pulse, death, and coin math.
`scripts/ui/fx_math.gd` (`FxMath`) owns the shared pulse, fade, ring, loop,
overshoot, and particle primitives; `scripts/ui/hit_fx.gd` (`HitFx`) owns the one
hit-entry shape, decay, scale, and flash envelope used by both views.
`MedievalSharp-Regular.ttf.import` sets **2x glyph oversampling** for the
project face, and `HUD._ensure_body_font()` matches it on the serif `SystemFont`;
small UI/VFX text stays crisp without changing layout sizes or sim state.
`VfxLayer.center_local()` is the one viewport-centre conversion for `RaidView`'s
ring/bar/verdict and the VFX result stamps, so a RAID pan or shake cannot make
them disagree. Circle band boundaries live only in `RhythmUltimate`; `RaidView`
derives its drawn spans from them, ends the green peak exactly at the late
boundary, and adds only the view-only 5px dark-outlined maroon cap past 100%.
`RaidView.hero_world_position()` is the authoritative hero anchor for draws and
VFX, and `UnitView.target_kind_string()` / `hero_target_position()` are the one
target-anchor mapping shared by the reticle and controller. Heroes use a
view-only three-column stagger with their original full-name labels (bosses keep
the centred nameplate), while defenders and traps use a lower 36px row; the token
rows leave ~20px of separation without reading sim positions. The stagger tapers
to zero at the room edge via `hero_formation_weight()`, so heroes stay inside
narrow corridor gaps instead of drifting off the connector art. In a corridor
`corridor_follow_offset()` replaces that lateral spread with a **25px** single-file
trail along `travel_direction()` (party-order rank 0 leads, each later rank trails
25px further back), so no two tokens stack; the blend back to full stagger at the
room centre keeps the transition smooth. Sim positions and routing are untouched.
A new hero
variation is one registry row, never a new draw path; the about-to-hatch ring
shows at `raids_left == 1` because `advance_eggs()` hatches immediately at 0.
`scripts/ui/ultimate_fx.gd` (`UltimateFx`) is the modular presentation
registry: `MONSTER_STYLES` maps each monster id to a `STYLES` recipe (one of six
shared shapes, tint, sparks, rings) and `BANDS` maps each timing band to
strength, vignette tint, spark multiplier, arc flag, and freeze frames. A new
monster variation is one map row plus an optional style entry, never a new draw
path; the controller snapshots the charging room's style at `ultimate_ready` so
a later down cannot swap the effect mid-resolution. Verdict copy is shared via
`UltimateFx.verdict_text()`: `RhythmUltimate.total_multiplier()` folds the fixed
ULT base × circle × bar into one `PERFECT! 13.13x`-style figure versus a normal
monster attack, shown in the HUD strip and folded into the single large medieval verdict stamp on resolution only (never while the ring is live, and with no second small caption). The same modular pattern drives the
RESULTS beat: `scripts/ui/results_fx.gd` (`ResultsFx`) is a pure helper with no
scene dependencies — `stats_from_summary()`/`ticker_value()` feed four sequential
HUD readouts from the final summary, `banner_scale()`/`banner_alpha()` shape the
next-level slam, and `mote_point()`/`burst_point()`/`row_reveal_alpha()` provide
deterministic particle and shutter envelopes. `hud.gd` owns the ticker panel,
LEVEL banner, Souls award card, and VICTORY chip pulse; `vfx_layer.gd` owns the
fade embers, gold burst, and world-space row shutters; the controller only wires
`raid_ended` to those methods and never lets an animation touch sim, gold, phase,
or build state. `hud.gd` keeps UI layout and copy in one contained script: compact
rectangles, a three-stock-tab sidebar (Monsters/Traps/Items; no Souls tab) plus a closed UNLOCKS drawer with the vault and seed card; full roster sorted
cheapest first with Buy Monster / Buy Egg buttons inline right of each title, no
visible 1/2/3 badges, Dragon Whelp Buy Egg only, Souls-gated direct stock stays in its normal tab), and clickable actions
instead of a long control-sentence bar. The sidebar is the one store UI and shows
in BUILD only; RAID and RESULTS hide it. There is no CONTINUE or BACK button.
`hud.show_tutorial(key, title, body)` owns a centre-screen click-through card
with a 7 s hold; overlapping hints queue behind the live card, and
`hud.dismiss_tutorial()` advances it early (the controller forwards board
clicks / Space without consuming them). `hud.set_tutorials_paused(true)` hides
the live card and holds the queue while the ULT ring/bar owns screen centre;
resolution (or a phase boundary) calls it with `false`, and a paused banner
ignores early dismissal so the activation click/Space cannot pop the queue.
The controller's `TUTORIALS` table supplies one-shot keys at the moments they
matter and a fresh run re-arms them. `hud.is_tutorial_visible()` is the one read
the controller uses to freeze the sim while a card is actually on screen; queued
cards and the inter-card gap do not hold anything. No build or economy rule
reads the banner.

RESULTS is read-only until a click/Space: the HUD counts the four final stats in,
slams the next-level LEVEL banner, and shows a **CLICK TO CONTINUE** prompt, all
pure mirrors of settled data. Confirmation clears the prompt and then the
`FadeLayer` covers the board over 2 s with deterministic drifting motes on a
CanvasLayer at 101 (the only effect above the black fade; they self-clean). When
the fade reaches full black, `dungeon_controller._finish_results()` calls
`GameState.finish_results()` **in place** (no scene switch) and fades back in on
the same BUILD board with START NEXT WAVE armed. The intact whole-board 0.4 s
fade still runs; `VfxLayer.begin_board_reveal()` layers staggered world-space
row shutters over it so the rooms clear top-to-bottom. `finish_results()` runs
the between-raid cleanup in order: roamer return, slime splits, surviving-egg
hatch, full-HP monster restore, level advance (`RESULTS→BUILD`). A run-end win
flips the Souls award card in purple, pulses the VICTORY chip, and bursts gold
specks from the Hoard; a loss flips the same card without the victory flare.

`camera_rig.gd` is presentation-only: BUILD/RESULTS frame the full board
at 1.2x, while RAID zooms to 2.0x (about half the board) and smoothly follows
the centroid of living heroes, clamped to the board. It snaps on phase changes
so tests and the first raid frame are deterministic. Downs, boss spawns, and
perfect ULTs kick a short `offset` shake (cleared on phase snap) without moving
the followed `position`; the simulation never reads camera state.

### Store sidebar (in `hud.gd`)

The merged store replaces the old `store.tscn`; `dungeon_controller` owns the
phase hand-off and `hud.gd` owns the widgets:

```
Sidebar (Panel)
└── Body (VBox)
	├── StoreTabs        ← MONSTERS / TRAPS / ITEMS stock buttons (no SOULS tab)
	├── UnlockLayerButton ← toggles the UNLOCKS drawer; not a stock tab
	├── StoreLevelLabel  ← "NEXT RAID · LEVEL N" (BUILD)
	├── CardScroll        ← Monsters tab: incubation line first; HATCHED MONSTERS! header + reserve + MONSTERS divider only when hatched, then 14 defs cheapest-first; each row has BuyMonsterButton (Name/Price/Action) + BuyEggButton + a stat/description footer with a 32px CC0 icon on the left
	├── TrapScroll        ← Traps tab: lock card + six permanent cooldown-gated trap cards (four cheap + two masterworks), each with a right-justified 32px CC0 icon
	├── ItemsScroll       ← Items tab: seven item cards (four base + three master stat copies) with right-justified 32px CC0 icons
	├── SoulScroll        ← UNLOCKS drawer (closed by default): UNLOCKS header, seed/outcome card + session vault cards
	├── HelpLabel
	├── ActionButton      ← START NEXT WAVE (BUILD)
	└── TabWipe           ← thin gold band + incoming-tab fade (presentation-only, click-through)
```

Exactly one stock list is visible at a time. The monster roster scroll returns
to the top on sidebar init and whenever the popup reopens on BUILD via
`hud.scroll_monster_tab_to_top()`; an already-open BUILD keeps the player's
position. A tab press swaps the visible list
immediately, then `hud.gd` sweeps a thin gold `TabWipe` across the sidebar while
the incoming list fades up; rapid re-switches restore every list to full alpha
first. Stock buttons and monster rows also tween up 2px with a warm gold edge
glow on hover, then restore the container's y on exit; disabled cards do nothing.
The one selected Button also gets a lazy click-through gradient `Sheen` child
that loops across it every 1.6 s and is hidden/stopped when selection clears or
moves. Buy Monster, Buy Egg, and START NEXT WAVE also tween a brief scale squash
on `button_down` and spring back on `button_up` from a baseline pivot; their
existing `pressed()` handlers still own every rule. A genuinely new reserve card
scales in from `RESERVE_POP_START` and bounces back to 1 with a back-ease;
`_known_reserve_ids` keeps a same-signature refresh or a deploy rebuild from
re-popping existing cards. The HATCHED MONSTERS! header slides down from
`HATCHED_HEADER_DROP_OFFSET` and fades up on the empty -> first-hatch edge, then
resets on the last-hatch -> empty edge; a refresh or a deploy that keeps a card
never re-arms it. When a raid hatches eggs, the controller calls
`hud.pulse_egg_status()` after the refresh so the incubation line swells and
settles; a plain count update never pulses. On RUN_END the controller calls
`hud.roll_souls(total - award, total)` so the Souls plate counts up from the
pre-award value; an explicit `set_souls()` snaps and cancels any in-flight roll.
This is presentation-only — no gold, phase, or stock rule reads it. BUILD
placements call `BuildSystem.place_monster()` / `place_egg()` / `place_reserve()` directly, so
spending works on the map; corridors are still bought by clicking board gaps.
Each monster row's **Buy Egg** button buys that monster's egg when
`EggDef.is_offered_at(run.level)` passes, is repeatable while the price and a
free slot allow it, and is never Souls-gated. Dragon Whelp is Buy Egg only.
Every row also ends with a `Description` label (font 12, muted) that lists
`ATK` / `HP` / `SPD` on line one, `ROF` / `REGEN` on line two, then the roster
description copy; a 32px nearest-filtered CC0 icon sits to its left in the same
footer, and the row height stays `MONSTER_ROW_HEIGHT` so it never overlaps the
next card. Trap/lock/item stock cards reserve the far-right 32px for their own
CC0 icon, with the price and subtitle yielding width first. All icon maps live
in `hud.gd` and are presentation-only. Hovering Buy Egg grows the roster row and
expands a short description beneath the button led by **N DAY(S) TILL HATCH**
(one day = one completed raid), then
**FRAGILE DEFENDER · NO REFUND · DESTROYED = NO HATCH**; the tooltip and a BUILD
hover over an egg-holding room repeat the same warning (drawn by
`BuildOverlay`, echoed in help). This is copy only — egg rules are unchanged. The incubation line leads;
a **HATCHED MONSTERS!** header, its reserve list, and a **MONSTERS** divider
appear only once a monster has hatched; clicking a reserve card then a room
deploys it for free. The **Souls**
tab is the meta layer: it shows the shareable seed and last-run award, and buys
session-wide store options with Souls. Gated direct-stock cards stay visible with
their Souls unlock price in purple; the action button calls
`GameState.start_raid()` immediately. The
sidebar and controller both start with no selected stock card; room clicks stay
inert until a Buy button, tab, or hotkey picks one, and resets clear both sides.

Rule: scenes stay **thin**. `hud.gd` owns its widget layout and short copy;
`dungeon_controller.gd` translates input into `BuildSystem` / `Economy` calls
and re-renders from state. No game rule lives in a `.tscn`.

---

## 4. Runtime architecture

### 4.1 Phase machine

`GameState` owns exactly one enum and is the only writer:

| From | Trigger | To |
|------|---------|-----|
| `BOOT` | data validated, run created | `BUILD` |
| `BUILD` | “START NEXT WAVE” (button or Space) | `RAID` |
| `RAID` | sim reaches end, run survives | `RESULTS` |
| `RAID` | hoard empty, or a downed L20 final boss (`win`); the L3+ majority breach is currently disabled | `RUN_END` |
| `RESULTS` | click/Space confirmation + 2 s fade → same BUILD board/sidebar returns with next wave armed (no Continue or Back button) | `BUILD` |
| `RUN_END` | NEW RUN / R | `BUILD` (fresh run at L1) |
| `RUN_END` | ENDLESS MODE on VICTORY only | `BUILD` (same run at L21) |

Every transition emits `phase_changed(from, to)`. UI disables itself by phase;
systems assert the phase they are allowed to run in. `GameState.finish_results()`
owns the RESULTS→BUILD cleanup (lock reset, roamer return, slime split,
surviving-egg hatch, full-HP monster restore, level advance) through the shared
`_prepare_next_build()`; `GameState.continue_endless()` reuses that cleanup but
sets `run.endless` and jumps to L21 without a new run or extra Souls. The
controller owns only the fade and the status copy.

### 4.2 Signal bus (start small)

`EventBus` carries only cross-system facts, never per-tick chatter:

`room_unlocked`, `purchase_made`, `purchase_refunded`, `monster_sold`,
`trap_sold`, `corridor_sold`,
`lock_placed`, `hoard_changed`, `wave_spawned`, `hero_downed`, `unit_downed`,
`egg_destroyed`,
`trap_triggered`, `lock_blocked`, `lock_picked`, `key_retrieved`, `raid_ended`,
`run_ended`, `phase_changed`, `unit_damaged`, `hero_damaged`, `hero_healed`,
`bounty_paid`, `theft_taken`, plus the read-only ULT/trap facts `ultimate_ready`,
`ultimate_circle_resolved`, `ultimate_resolved`, `trap_activated`, and
`trap_revealed`.

M0 ships the subset it needs (`phase_changed`, `hoard_changed`, `room_unlocked`,
`purchase_made`); M1 adds `wave_spawned` and `raid_ended`; M2 adds
`hero_downed`, `unit_downed`, `ultimate_ready`, and `ultimate_resolved`; M3
adds `run_ended(reason, summary)`; M4 adds the trap signals; M5 adds egg/reserve
purchases; M6 adds `lock_placed`, `lock_blocked`, `lock_picked`, and
`key_retrieved`. The rest join with their systems.

VFX-only facts ride the bus too: `RaidSim` emits `unit_damaged`, `hero_damaged`,
`hero_healed`, `hero_attacked`, `monster_regenerated`, `bounty_paid`,
`theft_taken`, and `trap_activated` (re-emitted by `GameState`); `GameState` also emits
`monsters_restored` after the real HP restore. The `VfxLayer` spawns floating
numbers, archetype-styled attack arcs, green cleric-heal / regen `+N` pulses,
full-HP restore sweeps, loot afterimages, coin flights, and trap bursts.
`hero_healed` reports only HP actually restored, so an overhealed ally shows no
popup. `hero_attacked` fires once per landed hero attack and
is never read by the sim; the boss-flag/style pair selects the `RaidFx` registry
row. `wave_spawned` is emitted by `GameState` (not the sim) after the phase snaps
to RAID, and feeds both the RaidView's boss/elite snapshot and entrance portals.
`ultimate_resolved` also reaches the controller, which spawns the `UltimateFx`
sweep arc and vignette and arms a presentation-only perfect hitstop:
`_ult_freeze_frames` is consumed in `_process()` before the sim steps, so ticks,
damage, and gold are untouched. `RaidView` reads
`RhythmUltimate.circle_progress()` / `is_circle_leading()` /
`is_circle_hint_visible()` / `preview_progress()` for the ULT ring, lead-in
hold, halfway cue, and parked preview pulse. The HUD tab wipe, card hover lift, selected
sheen, press squash, reserve pop, hatched-header drop, egg-status pulse, Souls count-up, and seed-copy flash need no bus event:
`hud.gd` animates the
list `_select_tab()` has already made visible, the cards already created by its
factories, the button already marked selected by `_refresh_selection_styles()`,
the three buttons whose `pressed()` handlers are untouched, reserve cards
`_known_reserve_ids` has just identified as new, the header `set_reserve()`
has just revealed on the empty -> hatched edge, the incubation line the
controller just flagged with a hatch, and the Souls range the run-end handler
just passed from `last_souls_award`, and the seed press the controller forwarded
after the clipboard write. The results beat rides the existing `raid_ended`
signal: the controller feeds the final summary to `hud.show_results()` and the
capped next level to `hud.show_level_banner()`, holds the panel until a click/Space
via `_confirm_results()` (which also calls `hud.set_results_confirmed()`), starts
fade motes when the black fade begins, and on RUN_END flips `hud.show_souls_award()`, pulses the VICTORY
chip, and spawns the VICTORY burst from the Hoard. The controller's fade clock
drives `vfx_layer.advance_board_reveal()` row shutters while the whole-board rect
keeps its linear alpha (headless checks read it); `_reset_results_exit()` and a
fresh run clear every results widget, mote, and shutter. These are
presentation feeds only — the sim never reads the layer, and damage/economy
rules stay unchanged. The bought
corridor sprite needs no bus event: `CorridorSpriteLayer._process()` reconciles
against `GameState.graph` so buys spawn, sales remove, and `new_run()` clears old
sprites without extra state. The sprite reuses `dungeon_tiles.png` atlas columns
2/4 (rows 10-12 for side-by-side gaps, rows 10-11 for stacked gaps so the
one-tile gap gets a top lintel). `play_spawn()` fades the connector in while a
short gold `Line2D` streak runs the gap and frees itself; no bus event is needed.
The Key Room bob and lock glint need no bus event either:
`BuildOverlay._process()` advances `_time` in BUILD, and pure helpers turn that
into the glyph's bob/halo and the closed gate's red breath plus the padlock
shine — the lock/key board state is untouched. The open gate stays steady gold.
The rest of the BUILD-board juice is also clock/pure-math driven: the hover rim
and invalid-placement wobble come from `BuildOverlay._time` (the controller only
fires `shake_room()` on a refused buy), the token squash and forge gleam from
`UnitView` timers that start after a successful placement / on sell hover, and
the dust ring, room-unlock wipe, and reserve-deploy arc from `VfxLayer` effects
spawned by the controller after the build action has already succeeded. The
reserve arc reads the card's screen anchor from `hud.reserve_card_screen_position()`
before the deploy removes it. The raid cues follow the same rule: `RaidView`
tracks boss entries from `wave_spawned` and draws the reticle from read-only hero
target fields, while `UnitView` advances a view-only egg clock and `VfxLayer`
spawns death/no-hatch effects after the sim fact has landed. None of these feeds
a build, economy, or phase rule; see `VFX_TODOS.md` for the remaining queued
juice ideas.

### 4.3 Dependency direction

```
defs/model  ←  systems  ←  controllers/UI
				 ↑
			autoloads (state, data, rng, save, bus)
```

No model file imports a system. No system touches a node or UI. The headless
harness runs systems + model with zero scenes loaded.

---

## 5. Data model

### 5.1 Typed at the boundary

JSON is the authoring format; scripts never pass raw dictionaries around.
`DataDB` parses each file into immutable `RefCounted` defs
(`MonsterDef`, `HeroDef`, `TrapDef`, `ItemDef`, `EggDef`, `WaveDef`) with typed
fields. Unknown keys are an **error**, not ignored. Every file carries
`schema_version`.

### 5.2 Run state

M0 shapes (later fields join with their systems):

- `DungeonRun`: `run_seed`, `level`, `gold` (the Hoard — one pool), `souls`
  (carried across session runs), plus `heroes_killed` / `monsters_spawned` run
  totals reported by the balance harness. `phase` lives in `GameState`. M7+ adds
  `endless`, set only by the victory continuation; regular runs cap at
  `MAX_LEVEL` (20), while endless runs keep advancing past 20 from
  `ENDLESS_START_LEVEL` (21). Later: `module_flags`, `stats`, `input_log`,
  `rng_state`.
- `DungeonGraph`: `rooms: Dictionary[int, RoomState]`, `corridors:
  Array[Vector2i]` (sorted low/high id pairs). Entrance/Hoard ids are constants
  (`0`, `11`); M0 seeds `STARTING_ROOM_IDS` (0,1,2,5,8,11) and
  `STARTING_CORRIDORS` (the L path 0-1-2-5-8-11). `add_corridor` /
  `remove_corridor` own the links; a BUILD sale removes the edge but leaves
  both rooms open. M6 adds `lock_edge`,
  `key_room_id`, and the per-raid `lock_open` flag. The lock edge is always an
  existing corridor; the Key Room is the eligible unlocked non-fixed room
  nearest the Entrance on the entrance side (fewest hops, tie lowest id), i.e.
  farthest from the lock, so the key run re-walks the gauntlet.
  `set_lock`/`reset_lock`/`clear_lock` own the pair; `reset_lock` runs at every
  raid start and at RESULTS→BUILD.
- `RoomState`: `id`, `cell`, `rect`, `kind` (NORMAL/ENTRANCE/HOARD),
  `unlocked`. Room slots exist from the start; a corridor only flips
  `unlocked`. M2 contents: `monsters: Array[MonsterState]` **or** `trap_id`
  (≤1), never both; M5 adds `eggs: Array[EggState]` sharing the same four monster
  slots (`content_slot_count() = monsters.size() + eggs.size()`). M6 marks the
  Key Room via `DungeonGraph.is_key_room()`; the key is a free marker, so the
  room keeps the normal four-slot cap and trap XOR.
- `HeroState`: `id`, `def_id`, `display_name`, `role`, `is_boss`, `elite`, `level`, base
  combat stats, `room_id`, `route: Array[int]`, `route_index`, `position_px`,
  `state`, `target_unit_id`, `target_kind` (MONSTER or EGG),
  `attack_cooldown_ticks`, `kills`, `theft_gold`, `fetching_key`, and
  `lock_attempts`. Endless heroes also carry `endless_depth` and a rising
  `level` for display/statline, while `reward_level()` caps bounty, theft, and
  Souls at 20. `elite` marks the L16-19 +detect variants. `is_cleric()`
  drives the §10 heal swap, and `apply_heal(amount)` returns the HP actually
  restored (capped at `max_hp`, zero for downed heroes).
  `fetching_key` keeps combat returns on
  the `FETCH_KEY` leg; `lock_attempts` counts wizard rolls.
  `HeroState.archetype(id, level)` builds any of the five §10 rows and applies
  the HP/ATK scalar; `HeroState.boss()` swaps the scalar for the level-table
  multipliers. Endless heroes are built at the L20 baseline and pass through
  `HeroState.apply_endless_scale()`: HP/ATK multiply by
  `1.10^(level - 20)` and all other stats stay fixed. `HeroState.peasant(level)`
  stays the small test helper.
  `MonsterState.item_id` carries the equipped item (M4: `hero_bait` reroutes,
  `whetstone`/`quickening_charm`/`vitality_totem` and their `master_*` copies
  buff the holder).
- `WaveSpawner`: L1-L5 stay scripted onboarding/boss waves. L6-L20 draw the
  non-boss slots from the §10 rarity table with `run_seed + level`, using the §10
  party sizes and fixed bosses at 10/15/20. L16-L19 roll a seeded 25% elite
  variant on each non-boss draw (+10 detect, "Elite" name prefix; flagged).
  `spawn_endless(level, run_seed)` fields six seeded non-boss heroes from the
  same rarity table at L21+, with no bosses or elites and the compounding
  `1.10^(level - 20)` HP/ATK multiplier. The target still moves the table into
  `data/waves.json`.
- `MonsterDef` / `MonsterState` (M2): the immutable roster row and the placed
  instance (`instance_id`, `def_id`, `hp`, `room_id`, `attack_cooldown_ticks`,
  `state`, `splits_when_alone`, `single_ult`, `draws_heroes`). The Mimic's roster
  row sets `draws_heroes`, so `MonsterState.is_baited()` is true without an item
  and `Pathfinder` gives its room the normal +0.2 lure weight. The roster's
  `regen` (HP/s) is applied once per second by
  `MonsterState.apply_regen_second()`; thousandths carry between
  seconds so 0.5 HP/s heals 1 HP every two seconds, and healing caps at
  `max_hp`. Monsters are stationary except bats: a roamer carries
  `roams_between_rooms`, `home_room_id`, `speed_tiles`, `position_px`,
  `roam_target_room`, `roam_last_room`, and `roam_pause_ticks`. Placed instances
  stay in the room and `restore()` to full HP at the next build phase, downed or
  wounded.
  `BuildSystem.split_slimes()` runs at RESULTS→BUILD **after**
  `return_roamers()` and **before** the full-HP `restore()`, adding one free slime to a room
  that held exactly one living slime.
- `EggDef` / `EggState` (M5): the immutable egg-pool row (`id` =
  `<monster>_egg`, `monster_id`, `price`, `incubation_raids`, `min_level`,
  `hatch_hp`) and the placed instance (`instance_id`, `def`, `room_id`,
  `raids_left`, `hp`, `max_hp`). `hatch_hp = max(5, roundi(0.5 * base HP))`; an
  egg is a targetable defender with an HP bar. `RaidSim._fight()` routes egg hits
  through `damage_calc`, erases a destroyed egg from `room.eggs` immediately,
  emits `egg_destroyed(egg_id, room_id)`, and adds no bounty, hero `kills`, or
  `run.monsters_spawned` credit. `BuildSystem.advance_eggs()` runs at
  RESULTS→BUILD **after** `split_slimes()` and **before** the full-HP `restore()`: each
  surviving egg counts one completed raid; a ready egg leaves its room and its
  hatch joins `BuildSystem.reserve`. Destroyed, unhatched, and lost-run eggs
  never hatch. Eggs do not change A* priority or charge the ultimate (flagged).
- `RaidSim` (M2): `graph`, `run`, `loot`, `heroes`, `ultimate`, `tick`,
  `theft_total`, `escaped_total`, `kills`, `monsters_downed_total`,
  `eggs_destroyed_total`, `monster_regen_total`, `hero_heal_total`,
  `lock_blocks_total`, `lock_picks_total`, `keys_fetched_total`, `input_log`,
  `last_ultimate`, and `summary()`; emits `raid_finished(summary)` once when every
  hero is `EXIT` or `DOWNED`. On a cleric's attack tick, `cleric_heal_targets()`
  finds living non-clerics sharing its room and `_apply_cleric_heal()` gives
  each its ATK in HP instead of hitting a defender; no attack arc or kill fires,
  and `hero_healed` reports only HP actually restored. The lock counters and
  block/pick/key signals join in M6; the pick RNG is seeded from `run_seed`.
  `summary()` reports `eggs_destroyed` and `hero_heal`, and `GameState` forwards
  `egg_destroyed` to `EventBus`.

Monster refunds use the roster price, not upgraded stats: `sell_refund()` is
`max(1, floor(cost * 0.5))` (26g → 13g, 93g → 46g). Equipped items are lost and
eggs are refused. Trap refunds mirror it from `TrapDef.cost`, filled by
`DataDB` (`max(1, floor(base_cost * 0.5))`; 25g → 12g, 89g → 44g, 73g → 36g).
Every trap is permanent and cooldown-gated, so no uses or re-arm fees exist.
Corridor refunds use the economy `corridor` price
(15g → 7g). A sale emits `purchase_refunded(kind, room_id, amount)` and
`monster_sold(monster_id, room_id, refund)`, `trap_sold(room_id, refund)`, or
`corridor_sold(room_a, room_b, refund)` through `BuildSystem` → `GameState` →
`EventBus`. Corridor sales are validated first: the one locked door is refused,
and the removal must leave the Hoard (and, under a lock, the Key Room) reachable.

### 5.3 Validation at boot

`validate_data.gd` checks: every referenced id exists, role coverage (≥1 tank,
glass cannon, healer per side), price/stat fields present, wave references
valid, and every `schema_version` matches. Egg rows name a roster monster, gate
`min_level` 1–20, and incubate 1–2 raids; egg prices are derived from the roster
(50%, rounded, 1g floor). Fail fast with the file + key.

---

## 6. Build system

`BuildSystem` is the only writer of graph/room state during `BUILD`.

API (M0 ships `buy_corridor`; M2 adds `place_monster`; M4 adds traps/items;
M5 adds eggs/reserve; M6 adds `buy_lock`). All return `bool`: player-facing
failures set `last_error` for the HUD, while missing data is a `push_error`
(a bug, not a player answer).

```
buy_corridor(room_a, room_b) -> bool # buys that gap; opens a sealed endpoint or adds a shortcut
sell_corridor(room_a, room_b) -> bool # BUILD-only; 50% refund; refuses the lock edge / a cut Hoard or Key Room path
corridor_sell_refund() -> int        # 15g corridor -> 7g (1g floor)
buy_lock(room_a, room_b) -> bool     # 60g pair on an existing corridor; auto-picks the Key Room
place_monster(room_id, def_id, item_id = -1) -> bool
place_trap(room_id, trap_id) -> bool
buy_item(monster_id, item_id) -> bool
place_egg(room_id, egg_def_id) -> bool    # min_level gated; no deterministic offer
place_reserve(monster_id, room_id) -> bool  # free; slot cap / trap XOR only
advance_eggs() -> Array[Dictionary] # RESULTS->BUILD; surviving hatches (name, room_id, monster ids)
incubating_count() -> int
find_reserve(monster_id) -> MonsterState
sell_monster(monster_id) -> bool   # BUILD-only; 50% roster price, 1g floor; items lost; eggs refused
sell_trap(room_id) -> bool         # BUILD-only; 50% base trap price; room id is identity
return_roamers() -> void           # bats go home at RESULTS->BUILD
start_raid() -> bool               # GameState: validate board, build raid, flip phase
```

`start_raid` lives on `GameState` because it owns the phase transition;
`BuildSystem` stays the only writer of graph/room state during `BUILD`.

`RoomValidator` (M0: `corridor_error(graph, room_a, room_b)`, `board_errors`;
M6 adds `lock_error` and `key_room_for_lock`; corridor sales add
`corridor_sale_error`; room placement adds `connection_error`) is called before
every purchase or sale and before `start_raid`. `corridor_error` checks that the
gap is an orthogonal lattice edge, is not already linked, and has at least one
open endpoint. `corridor_sale_error` requires an existing corridor, refuses the
lock edge, and checks the Hoard (and, under a lock, the Key Room) stay reachable
after the edge is removed.
`connection_error` requires at least one built corridor into the room, so a room
left isolated by a sale keeps its old contents but refuses new monsters, eggs,
traps, and items until reconnected.
`lock_error` requires an existing corridor, no prior lock, and a legal Key Room
on the entrance side. The validator enforces: room content XOR, ≤4 monster
slots (monsters + eggs) in every room — the Key Room included, since the key is
a free marker — board ≤12 rooms, Hoard reachable, Key Room reachable without
crossing the lock, exactly one key per lock, and no placement in a corridor.

---

## 7. Raid simulation

### 7.1 Tick loop

`raid_sim.gd` is a plain `RefCounted`, stepped at a fixed 30 Hz. It never reads
`delta` for logic; the scene only accumulates real time and calls
`sim.step()` the right number of times. System order per tick is fixed:

1. expire ultimate ready/meter windows (a lapse = miss)
2. hero FSM + movement + hero attacks
3. traps detect/trigger, then passive monster regen on each 30-tick boundary
4. roamers move/settle, then monsters attack
5. loot resolution
6. teleport-out / finish check

At the finish check, `TrapSystem.end_raid()` clears every trap's shared reveal
before `raid_finished` fires, so RESULTS/BUILD draw traps armed again; cooldown
and vent windows still reset in `begin_raid()` at the next raid start. The
summary's `traps_revealed` count is unaffected.

Detection and traps slot between hero actions and the monster phase since M4.
Changing the order is a design change, not a refactor. **M2–M6 implement this
order.** When a hero is about to cross the locked corridor, the hero step
resolves the lock first: a non-boss wizard rolls the seeded 25% pick; a success
opens the door for the raid, otherwise the hero switches to `FETCH_KEY`, and A*
re-routes to the Key Room with the locked edge blocked. Ultimate
activation/tap calls are applied immediately between ticks (not queued) and are
logged with their tick for replay. The one moving monster is the bat: it picks a
random corridor-linked unlocked room after a pause, flies there at `speed_tiles`,
is untargetable in flight, and fights once settled. Before takeoff it skips a
corridor carrying a hero; while in flight it aborts back to its source room if a
hero enters that corridor, so the fight resolves in a room instead of passing
mid-corridor. Its RNG is seeded from `DungeonRun.run_seed`, so a replay takes
the same path.

### 7.2 Hero FSM

`SPAWN → ADVANCE → (FIGHT | FLEE) → FETCH_KEY? → ADVANCE → LOOT → EXIT`,
with `DOWNED` as terminal. `FETCH_KEY` exists when the hero hit a closed lock
and did not pick it — every non-wizard, plus a wizard whose 25% roll failed.
The backtrack route avoids the locked edge; after the key opens the door
party-wide, other `FETCH_KEY` heroes resume `ADVANCE` only once settled at a
room centre — a mid-corridor ally finishes its current leg first so it never
cuts diagonally across the grid — and a late arrival at the Key Room resumes
without counting a second key run. A picked or keyed door
stays open for the rest of the raid and re-locks at the next one. `LOOT`
subtracts `7g × level` from the Hoard, then queues `EXIT` (instant teleport out
— no return gauntlet). M1 implemented `SPAWN → ADVANCE → LOOT/EXIT`; **M2 adds
`FIGHT`** (a hero stops on entering a room with a living monster) and `DOWNED`;
M6 adds the lock leg. A settled hero re-checks its room each tick, so it also
engages a bat that lands there mid-raid.

### 7.3 Pathfinding

A* over the room graph using corridor edges. Inside a room, simple steering to
the exit/interactable. Entering a room costs `1 - priority`, with priorities
stored in tenths: monster **-1**, nothing **-0.1**, trap **-0.1**, baited
monster **+0.2** (hero-bait item or innate Mimic lure). A living baited monster
overrides the room's monster penalty, so the lure is the routing signal; lower
total cost wins, ties go to the lowest
room id, and the route is chosen at raid start. Traps share the empty-room
graph weight because a detected trap adds a local avoidance offset **within the
same room** - it never reroutes the graph. M6 adds an optional `blocked_edge`
argument: the key run passes the locked edge, so the backtrack cannot tunnel
through the door. Bats may cross corridor cells; nothing is ever placed there.
M1 ships the room-level A* (`pathfinder.gd`) with deterministic lowest-id
tie-breaks; M4 adds the in-room trap avoidance. M2 moves bats by a seeded random
hop between corridor-linked unlocked rooms (avoiding an immediate backtrack when
another option exists); a bat is untargetable in flight, holds/aborts a hop when
a hero shares that corridor so it fights in its room, and returns to its lair
at RESULTS→BUILD.

**Per-archetype strategies (§10):** `HeroState.ARCHETYPES` carries a `path` row
(`avoid` / `seek` / `random` / `follow`) copied to `HeroState.path_strategy`.
`Pathfinder.find_path()` takes an optional strategy: `seek` gives monster rooms
priority **+1** (free entry), so fighters charge guards; the default `avoid`
keeps the peasant/dwarf weights. `Pathfinder.find_random_path()` takes the
raid's seeded `_path_rng` and random-walks corridor-linked rooms that can still
reach the goal, capped at the shortest route **+4 rooms**, then finishes on the
direct path — the wizard's route. `RaidSim.start()` routes non-followers first
and has each cleric copy the first party member's route (a lone cleric rolls the
random route). Key-run and post-unlock reroutes reuse the hero's strategy; a
follower falls back to `avoid` because its leader may be elsewhere. Bosses
inherit the archetype strategy.

### 7.4 Run end, win, and Souls

`spawned_count` is captured at wave spawn. At raid end, `gold <= 0` is
`hoard_empty` at any level, including endless. At level 20 of a regular run, a
**downed final boss** is `win`; an escaped final boss leaves the run alive, and
RESULTS→BUILD keeps `run.level` at 20 so the final raid is retryable. The win
check is explicitly gated on `not run.endless`, so a later wave cannot win
again. The level-3+ **breach loss** is currently disabled by directive — the
`escaped * 2 > spawned` check stays commented in `GameState._run_end_reason()`;
exactly 50% was never a majority and kills never changed the denominator.

Every run end awards **Souls** into `DungeonRun.souls` by a flat payout: **21 on
a win**, **level − 1 on any loss** (floored at 0). `RunScoring.souls_award()`
owns that arithmetic for `GameState`; `GameState._reward_level()` caps the
argument at 20, so an endless loss pays **19** and bounty/theft use `HeroState.reward_level()` for the same L20 cap. The balance harness still reports rooms
opened, kills, and monsters fielded as run metrics. `GameState.new_run()` rolls a
fresh seed unless a non-negative seed is passed for replay, and carries `souls`
into the next `DungeonRun`, so the HUD total survives R within the session.
`last_souls_award` exposes just the latest payout for the run-end copy.
`RUN_END` hides the sidebar and offers **NEW RUN** on either outcome (plus the R
shortcut); VICTORY also offers **ENDLESS MODE** beside it. Endless keeps the
same board, Hoard, Souls, vault, seed, and defenders, reuses the between-raid
cleanup, clears the run-end reason/award, and returns to BUILD at L21 with no
extra Souls. A win shows `VICTORY` in the phase chip and never starts the
results fade.

The Souls spend layer is options-only. `data/souls.json` loads four first-pass
rows into `SoulUnlockDef` (`Boulder` 8 Souls, `Gas Vent` 10, `Wraith` 20, `Mimic`
18; rows/costs flagged). Cards write the cost as `N SOULS`, never `NS`. `GameState.soul_vault` is a session-wide `SoulVault`
that survives `new_run()`; `GameState.buy_soul_unlock()` spends `run.souls` in
BUILD and records the option, with no gold or statline changes. The debit happens
only after the vault accepts the exact option, and a missing/stale vault fails
closed without spending Souls.
`BuildSystem` gates only direct monster/trap placement when the row is locked —
Buy Egg is never gated, and egg hatches can still deploy their monster — and
`hud.gd` keeps gated stock in its normal Monsters/Traps tab with the Souls unlock
price in purple. A gated row's first click emits `soul_unlock_pressed(gate_id)`;
after `GameState.buy_soul_unlock()` succeeds the same row emits the ordinary
stock signal, so the second click arms the gold buy and the following room/monster
click spends gold through `BuildSystem` (flagged interpretation). The separate
UNLOCKS drawer, toggled by `hud.unlock_layer_button`, holds the vault cards, an
UNLOCKS header, and a `SEED · <n>` COPY card with the last-run outcome. It is
view-only and never competes with the three stock tabs. The top-left Souls plate,
run-end award, vault purchases and Souls-gated stock are unchanged.

### 7.5 Rhythm ultimate

The eligible room/monster is chosen when the room charges (highest ATK, ties by
cost, then placement id). The first hero entry into a room with a living monster
opens a **4 s ready window**; activation first holds the ring at zero fill for a
**0.5 s lead-in** (`CIRCLE_LEAD_TICKS = 15`, taps ignored so the bands read), then
starts a seeded **20–30 tick (0.67–1 s) circle** (flagged floor so every band is
reachable). `circle_progress()` subtracts the lead-in, so the ring reads empty
until the sweep begins and the timeout uses `meter_tick + lead + circle_ticks`.
The first tap locks a circle band — early x1 / steady x1.5 / strong x2 / peak
x2.5 from 95% up to the late boundary; the red/yellow/lime/bright-green/maroon
bands come from the shared pure palette `UltimateFx.CIRCLE_COLORS`
(`RaidView.CIRCLE_COLOR_*` aliases it). Green now runs to 100% and the maroon
**too-late cap starts at that same point**, continuing as a thick dark-outlined
5px cap via `circle_overshoot_tail_end()` / `circle_overshoot_tail_px()`, so a
green ring can never resolve as `late`. The
**TAP / SPACE** cue appears **halfway** (`CIRCLE_HINT_PROGRESS = 0.5`)
in a larger shadowed label. 100% is **too late** (x1, no bonus but the bar still runs).
The circle tap emits `ultimate_circle_resolved`, which the controller maps to
`VfxLayer.spawn_circle_result(...)`: an outlined stamp using the committed band
label (e.g. `PERFECT! x2.5` or `TOO LATE`) in the matching ring colour sits just
above viewport centre for ~1 s, so the first multiplier reads independently
before the final bar verdict. The later `spawn_verdict(band, circle_multiplier)`
uses the same screen-centre anchor and puts the total multiplier in the one large
medieval stamp; no extra small caption is drawn. Presentation only — no sim state
is read or changed.
That tap opens a **0.6 s parked preview** — the marker waits at the start and
only pulses (further taps ignored) — then a **1 s sweep** centred at 0.5 s; the
second tap picks the bar band: perfect 175% / good 115% /
baseline 100%, with window widths from the monster's price tier
(chaff/mid/elite); the chaff perfect sweet spot is halved to **200 ms**
(`PERFECT_WINDOW_MS.chaff`), good band unchanged. Damage is
`round(ATK × 3 × circle × band)`. The activation,
circle tap (or too-late timeout), and bar tap are appended to `input_log` as
`{type, tick, room_id, ...}` rows; an expired ready window or sweep appends a
miss event. Replays feed the same log back in. Eggs do not charge the ultimate —
only a living monster does (flagged).

`MonsterDef.single_ult` (copied to `MonsterState`, default false) marks **weak
ults**: Slime/Bat/Goblin are true, so `RhythmUltimate.activate()` moves them
straight to `PREVIEW` (no RNG roll, `circle_ticks() == 0`, no `circle` log row)
while every monster still gets the same bar bands. `uses_circle(room_id)` is the
view's read-only guard (unknown rooms default true) and the bar log row carries
`single_ult`. `RaidView` draws the circle as a fully opaque band-coloured track
(`CIRCLE_FILL_ALPHA` / `CIRCLE_TRACK_ALPHA` = 1.0) whose arc thickens/bulges
into an oversized peak bracket; both labels use opaque text with a hard 2px
font shadow and no backing rectangle. The pure `circle_fill_alpha()` (constant
1.0) / `circle_fill_width()` / `circle_draw_radius()` helpers keep that math testable
without stepping the sim.

### 7.6 Shipped run loop (M2–M9)

`GameState.start_raid()` runs `RoomValidator.board_errors`, builds the level
wave from `WaveSpawner` (L1 = two peasants through L5 = peasant boss + two
fighters, then seeded L6–20 draws with L16–19 elites), and steps `RaidSim` from
`dungeon_controller._process` at 30 Hz. Endless runs use
`WaveSpawner.spawn_endless()` instead: six seeded non-boss heroes at L21+ with
compounding ×1.10 HP/ATK and L20-capped rewards. `HeroState.scale_for()` layers the
flagged late tier multiplier on the base `+8%`/level HP/ATK scalar (bosses take
it after their table multipliers). `LootSystem` reads `theft_per_hero_level`,
`bounty_per_hero_level`, `bounty_reduced_from_level`, and
`late_bounty_per_hero_level` from `economy.json`; a hero that survives the route
loots and exits on the arrival tick, and a downed hero pays its bounty into the
same pile. Both payouts read `hero.reward_level()`, so endless stats rise without
larger rewards. RESULTS→BUILD calls `DungeonRun.advance_level()` (capped at 20
for regular runs, uncapped in endless) behind the fade and returns straight to
placement at the new level. `RaidSim` resolves
monster and egg fights (heroes first) and the rhythm ultimate; `RoomValidator` enforces the
room-content XOR/cap. `raid_ended` carries `{tick, heroes, spawned, escaped,
downed, theft, bounty, monsters_downed, ultimates, perfects,
ultimate_misses, lock_blocks, lock_picks, keys_fetched, modules}`. `GameState._run_end_reason()`
checks the end rules once the raid finishes: `gold <= 0` is `hoard_empty` at any
level, and a downed L20 boss is `win` only in a regular run; the level-3+ breach
check is currently commented out. `RunScoring.souls_award()` (called by
`GameState._award_souls()` with a 20-capped level) adds the §7.4 flat payout to
`DungeonRun.souls`, `new_run()` carries it
forward, and `last_souls_award` feeds
the HUD copy. A run end sets `end_reason`, enters `RUN_END`, and emits
`run_ended`; VICTORY may instead call `GameState.continue_endless()` to return to
BUILD at L21 without paying another award. Traps and items are live (M4). M6 adds the one lock pair: the
purchase validates the corridor, the Key Room, and the budget in `BuildSystem`;
`RaidSim` re-locks the door at `start()`, resolves a non-boss wizard's seeded 25%
pick on the door step, and routes everyone else to the Key Room with the locked
edge blocked before resuming the inbound gauntlet.

### 7.7 Combat modules (M9, off by default)

`CombatModules` is a plain `RefCounted` owned by `GameState` and passed into each
`RaidSim`. It resolves `combat.modules.<id>` (plus `combat/modules/<id>` and
`combat/modules.<id>` aliases), accepts explicit per-run flags through
`GameState.new_run(seed, flags)`, and exposes `set_combat_module()` between
raids. No flag is true in the base game. `DataDB` validates every file under
`data/combat/` at boot even while the module is off.

`RaidSim.start()` asks enabled modules to attach optional fields to raid
instances: `MonsterState.armor/pierce`, `HeroState.armor/pierce`, and
`TrapState.pierce`. Base `MonsterDef`/`TrapDef` rows and `HeroState.ARCHETYPES`
are never mutated. All damage paths (hero attack, monster attack, trap hit, and
rhythm ultimate) call the same `damage_calc(base, attacker, defender, context)`
hook. The first shipped module, `armor_pierce`, uses flat armor 0–15 with a
1-damage floor and a pierce keyword on Wizard/Golem/Skullsplitter; its retuned
rows in `data/combat/armor_pierce.json` are confirmed. `raid_ended.summary`
includes the active module flags for harness/replay diagnostics.

---

## 8. Determinism & RNG

- One `RandomNumberGenerator` per stream: `spawn`, `wave`, `detect`, `loot`,
  `crit`, `roam`, `lock`. Seeds derive as `hash(run_seed, stream_name, level, index)`.
- No `randi()` / `randf()` / `Time` anywhere in sim code.
- Iteration over rooms/units is by sorted id, never dictionary insertion order.
- Replay payload = `{schema_version, seed, module_flags, input_log}`.
- A CI test runs the same replay twice and compares a state hash.

---

## 9. Seed cards, harness

- **No disk save ships.** Souls totals and vault unlocks are session-only
  process state: they carry across `new_run()` / R / **NEW RUN**, then reset on
  app restart. There is no file to delete or validate; mid-run save remains a
  future idea, not a shipped feature.
- **Seed card** = `seed + module flags + won/lost` (no prestige count — there is
  no Rebirth).
- **Balance harness** (`scripts/tools/balance_harness.gd`, shipped) runs the
  real `GameState`/`RaidSim` loop headless with no dungeon scene loaded:

```
godot --headless --path . --script res://scripts/tools/balance_harness.gd -- \
  --seeds=200 --strategy=balanced --out=build/report.json
```

`--seeds=N` runs seeds 1..N; `--strategy` is `balanced`, `monsters`, `traps`,
or `all` (all three). Options must follow Godot's `--` separator. The harness
buys a fixed corridor order, places cheapest ungated stock under the fixed
policies, deploys free reserve monsters, and steps each raid at 30 Hz up to
6000 ticks. It prints per-level win/breach/theft/bounty/gold rows and writes
a JSON report with per-run rows, aggregates, and violations. Breach is only a
reported metric (the loss stays disabled), no ultimate taps are sent, Souls
unlocks start empty for each run, and invariant failures exit non-zero.

---

## 10. UI code notes

- One theme resource shared by both scenes; chunky 16px art, no font scaling
  surprises.
- Build overlay previews validity from `RoomValidator.can_place_*` queries;
  the UI never decides legality itself.
- Raid HUD shows the Hoard pile (same number as gold), the carried Souls total,
  the phase/level chip, and a beveled gold/white **ULT!** button over each
  charged room; it pauses centre-screen tutorial banners only while the ULT is
  live (queued hints resume on resolution). A visible tutorial card freezes the
  whole raid from `dungeon_controller._process()`; during circle/preview/bar the
  controller calls `RaidSim.step_ultimate_only()` so only the ULT clock and taps
  advance. `RaidSim.step()` itself stays pure for headless tests and the harness.
- `UnitView` reuses that forged-button language in BUILD for a gold/white
  **SELL <refund>g** button above the hovered monster token, **trap glyph, or
  built corridor gap**. Hovering arms it, clicking the token/glyph/gap pins it
  so the pointer can reach the button, and clicking the button calls
  `BuildSystem.sell_monster()`, `sell_trap(room_id)`, or
  `sell_corridor(room_a, room_b)`. The button hitbox is derived from the same
  shared token/gap layout used for drawing, so it cannot drift. A corridor whose
  sale would cut the only Hoard/Key Room route (or the lock edge) draws a grey
  disabled button and returns no click target. Eggs draw no sell button;
  RAID/RESULTS clear the affordance.
- The two-click item flow lives in `dungeon_controller`: a BUILD token click
  selects that monster (`UnitView.selected_monster_id` draws a gold ring) and
  pins its SELL button; the next item-card click buys + equips on it. With an
  item card armed first, the token click equips that exact monster. A room click
  still equips the first empty holder. The pick clears on equip, phase change,
  sale, new run, or another stock pick; the item card stays armed for repeat
  copies. `BuildSystem.buy_item()` remains the only price/gold/one-item check.
- `HUD` keeps one hover-only `EggDetail` label per roster row and one shared
  tooltip builder, so the fragile/no-refund/no-hatch copy cannot drift between
  creation and `set_phase()` refreshes. `BuildOverlay.room_tooltip()` drives the
  BUILD room warning; hidden detail labels are cleared when the sidebar hides.
- Timing meter takes input during the raid and forwards `{room, band, tick}`.
- Accessibility toggles (wider meter window, input-lag compensation,
  colorblind bands) live in settings and are read by `rhythm_ultimate`.

---

## 11. Testing & acceptance

| Level | Test |
|-------|------|
| Unit | economy math, refunds, price table, validator rules, breach math |
| Property | random builds never violate the room/graph invariants |
| Determinism | same seed + input log → identical state hash (×3 runs) |
| Harness | 200-seed sweep reports per-level win/breach/gold |
| Milestone | the “done when” column in `PLAN.md` §14, one acceptance per M |
| M0 (shipped) | `tests/test_m0.gd` (board, starting L, corridor unlocks, gating, gold) + `tests/test_m0_scene.gd` (HUD, clicks, new run) |
| M1 (shipped) | `tests/test_m1.gd` (A* + tie-break, theft cap, raid determinism, teleport-out) + `tests/test_m1_scene.gd` (Space start, HUD, click/Space results hold then fade, no Continue, direct return to level-2 BUILD, reset) |
| M2 (shipped) | `tests/test_m2.gd` (roster/windows + regen, placement + XOR/cap, priority routing + bait override and innate Mimic lure, slime+skeleton kill, bat clear, bat roaming + seed determinism + lair return, slime split rules, circle × bar ultimate with seeded 20–30 tick circle, 0.5 s still-lead-in (ignored taps, empty ring), band edges, halfway cue, too-late timeout, 0.6 s parked preview, lapse + determinism, bar-only single ult without a circle roll) + `tests/test_m2_scene.gd` (data load + regen values, full 14-monster roster with Buy Monster/Buy Egg rows, three stock tabs plus UNLOCKS drawer/no EGGS tab, Dragon Whelp Buy Egg only, placement HUD, combat, two-tap peak × perfect ultimate, results→BUILD slime split/full-HP restore, roaming bat placement) |
| Bat roam collision (shipped) | `tests/test_bat_roam_collision.gd` (a settled bat holds its hop while a hero walks an incident corridor, stays in its room, and fights when the hero arrives; a bat already in flight aborts back to its source room when the hero enters that corridor, clears its flight target, and waits a full pause; no corridor pass-by) |
| Hero strategies (shipped) | `tests/test_hero_strategy.gd` (archetype strategy rows incl. dwarf=peasant and boss inheritance, `seek` free monster entry flips an equal-length route onto the guard, seeded wizard walk bounded to shortest+4 with corridor/blocked-edge validity, cleric copies the leader or rolls random when alone, RaidSim assigns per-hero routes) |
| Cleric heal (shipped) | `tests/test_cleric_heal.gd` (a cleric sharing a room with living non-clerics heals each for its ATK on the attack tick, capped at max HP; no defender damage/attack arc/kill, cooldown still spent, no cleric-to-cleric or cross-room healing, a lone cleric attacks normally, downed/full heroes cannot heal, summary + `hero_healed` report only HP actually restored) + `tests/test_signal_contract.gd` (`hero_healed` name/arity) |
| Store flow (shipped) | `tests/test_store_scene.gd` (results wait for click, 2 s fade, same BUILD board/sidebar with no scene switch or store phase, reveal, live Hoard/level, three stock tabs plus a closed UNLOCKS drawer, per-monster Buy Monster/Buy Egg rows with stat/description footers, 32px nearest-filtered CC0 icons left of monster footers and right-justified on trap/item/lock cards, placement spending, START NEXT WAVE starts the raid directly) |
| Souls layer (shipped) | `tests/test_hud_contract.gd` (UNLOCKS drawer API, closed by default, stock tabs close it), `tests/test_tab_wipe_scene.gd` (wipe covers only the three stock tabs), `tests/test_souls_scene.gd` (drawer seed/outcome card, gated rows stay clickable, first click spends Souls, second click arms the gold buy), `tests/test_store_scene.gd` and `tests/test_m5_scene.gd` (three visible tabs by default) |
| Store scroll reset (shipped) | `tests/test_store_scroll_top_scene.gd` (monster roster starts at the top, reopens at the top after RAID -> BUILD, an already-open BUILD keeps the player's scroll position) |
| Sell flow (shipped) | `tests/test_sell_scene.gd` (BUILD-only forged SELL button on monster/trap/corridor hover, token/glyph/gap click pins it, button click refunds 50% base price with 1g floor, disabled cut-edge corridor, item loss, eggs non-sellable, no affordance in RAID) |
| PLACE HERE popup (shipped) | `tests/test_place_here_scene.gd` (Buy Monster and Buy Egg hovers show a forged PLACE HERE button on their ghost slots, illegal rooms use the grey disabled style, popup click still routes the normal room purchase, trap/clear picks stay hidden, BUILD-only, no gold/phase/board mutation) |
| EQUIP hint (shipped) | `tests/test_equip_hint_scene.gd` (armed item + hovered monster shows a forged EQUIP button beside that token, exact-token click buys + equips once, held item greys and disables it, other stock hovers and RAID show nothing, no rule reads in the hint itself) |
| Trap pricing / permanence (shipped) | `tests/test_m2.gd` (masterwork def/state expose no uses counters and fire again next raid), `tests/test_sell_scene.gd` (25/50/45g traps refund 12/25/22g with HUD/signal parity), `tests/test_store_scene.gd` (spike card shows 25g and every trap card reads permanent with no re-arm price), and `tests/test_souls.gd` / `tests/test_souls_scene.gd` (unlocked Boulder costs 50g) |
| Silent Maw (shipped) | `tests/test_silent_maw.gd` (320g buy/place and 160g refund, one-per-dungeon refusal plus board invariant, undetectable even against 100% detect, 50%-max-HP burst, cooldown block, re-arm next raid, card copy advertises the cap) |
| Item equip flow (shipped) | `tests/test_item_equip_scene.gd` (monster -> item and item -> monster both buy + equip on that exact monster, selection ring/pinned SELL, one-item limit, armed card repeats, room-click fallback, pick clears on phase change/new run, prices unchanged) |
| Master item tier (shipped) | `tests/test_item_tiers.gd` (ATK/interval/HP master copies cost exactly 2× base and double the stat swing, Items-tab price cards with CC0 icons, real `BuildSystem.buy_item()` stat changes and one-item limit) |
| Corridor sprite (shipped) | `tests/test_corridor_sprite_scene.gd` (one sprite per graph corridor including the free starting L; no baked connector tiles remain and the Hoard is still reachable; side-by-side 3-row and stacked 2-row lintel variants snapped to the tile grid; gold purchase streak only on bought links; sale removes just that sprite; new run clears bought sprites) |
| Key Room marker bob (shipped) | `tests/test_key_marker_bob_scene.gd` (symmetric bounded sine bob loops on its period, halo breathes between min/max alpha, glyph stays in-room and vertical-only, live `_time` driver changes the drawn bob in BUILD, no lock/key/gold/phase changes) |
| Lock glint (shipped) | `tests/test_lock_glint_scene.gd` (closed gate breathes between min/max alpha and stays red, open gate stays steady gold, glint sweep stays in [0,1) and wraps with faded ends, live `_time` driver changes both in BUILD, no lock edge/open/gold/phase changes) |
| Room hover rim (shipped) | `tests/test_room_hover_rim_scene.gd` (open room reads warm gold, sealed room cool blue, flipping the unlocked flag flips the rim, breathing glow stays bounded, hover leaves gold/phase intact) |
| Placement stamp (shipped) | `tests/test_placement_stamp_scene.gd` (token squashes flat -> tall -> settles, dust ring expands and fades, controller stamps the new token and spawns dust only on a successful buy, stamp decays away, no economy/phase changes) |
| Invalid placement shake (shipped) | `tests/test_invalid_shake_scene.gd` (damped fading red wobble bounded to its window, full-room and trap-XOR refusals fire it, no gold/slot/phase changes, clears after its window) |
| Room unlock reveal (shipped) | `tests/test_room_unlock_reveal_scene.gd` (bright wipe expands across the room and fades, corridor purchase that unlocks a room spawns it, pure shortcut spawns none, no gold/phase changes) |
| Sell button forge gleam (shipped) | `tests/test_sell_gleam_scene.gd` (looping sweep fades at both ends, clock advances only while a sell target is hovered, frozen when idle or in RAID, no economy/phase changes) |
| Reserve deploy arrow (shipped) | `tests/test_reserve_deploy_arrow_scene.gd` (dotted arc lifts above the straight line and fades at both ends, reserve card exposes a screen anchor, deploying the hatched monster spawns the arc, deploy stays free and in BUILD) |
| Egg UX (shipped) | `tests/test_egg_ux_scene.gd` (Buy Egg hover grows the row and expands/collapses the days-till-hatch + fragile/no-refund/no-hatch warning, tooltips keep it after level refresh, BUILD room tooltip/help repeat it, empty rooms do not, eggs remain non-sellable, RAID clears the row detail) |
| Tutorial banner (shipped) | `tests/test_tutorial_scene.gd` (centre-screen click-through card, welcome copy, one-shot keys, controller triggers for stock/corridor/egg/lock/routing/ULT/traps/low Hoard, overlapping hints queue, click dismissal, ULT pause/resume with the queue preserved, timed fade, reset on fresh run) |
| Sim holds (shipped) | `tests/test_sim_hold.gd` (a visible tutorial card freezes tick/hero/monster HP and positions, regen, traps, loot and gold until dismissed; the ULT hold keeps ticking so the ring/bar resolves while every other sim field stays frozen; `RaidSim.step()` remains unchanged) |
| Combat VFX (shipped) | `tests/test_vfx_scene.gd` (trap burst silhouettes, `trap_activated` bus wiring, self-cleanup, shared viewport-centre ULT anchor that follows the camera, opaque circle fill/track and font-shadow constants plus fill width/radius, band-span alignment, and the ~5px too-late cap helpers) + `tests/test_m2.gd` / `tests/test_m2_scene.gd` (ULT circle/cue/preview progress feeds, one drawn frame in each state, no banner over the live ring, and weak-ult flag/description checks) |
| Ultimate VFX (shipped) | `tests/test_ultimate_fx.gd` (all 12 monster->style/shape rows, null/unknown fallback, living-carrier selection, perfect/good/miss band profiles, gold vs muted gray vignette, pure band coverage + alpha helpers, style-driven burst + vignette spawns, miss draws no arc, controller `ultimate_resolved` wiring, independent screen-centre circle result stamp on `ultimate_circle_resolved` with band colour/outline/lifetime that stays centred through a camera pan, screen-centre bar verdict landing separately, one large medieval verdict absorbing the whole double-ULT multiplier with no small duplicate, resolution-only verdict stamp with an opaque hard outline, two-frame perfect hold consumed without touching gold/phase, style captured at charge, run-boundary clear, self-cleanup) |
| Results / transition VFX (shipped) | `tests/test_results_fx.gd` (pure summary/ticker/banner/particle/row envelopes, sequential HUD readouts and next-level banner, purple Souls award flip + VICTORY pulse, motes on the layer above the fade, VICTORY burst, full-HP restore sweep from the real cleanup fact, staggered board shutters tracking the reveal clock, click-to-confirm hold with no auto-fade, `raid_ended` controller wiring for RESULTS/RUN_END, cleanup on reset/fresh run, no gold/phase/summary changes) |
| Egg / raid VFX (shipped) | `tests/test_egg_raid_fx.gd` (EggFx shimmer/crack/ready-glow/NO-HATCH envelopes, RaidFx archetype rows + boss overrides and reticle/boss/elite/spawn/loot/regen/route-pulse/bat-trail/death/coin math, shared FxMath pulses/fades/rings/loops/overshoot/particles and HitFx entry/decay/scale/flash delegates, one generic VFX effect counter, `wave_spawned` boss/elite snapshot and clock reset, `hero_attacked` GameState re-emission, controller wiring for attack arcs/portals/afterimages/regen/hero+monster deaths/egg NO HATCH, shared hero/target anchors and reticle fallback, three-column hero and defender-row spacing with boss nameplate anchoring, corridor stagger taper plus the 25px per-rank follow trail, no gold/level/phase changes) + `tests/test_m2.gd` (a real one-second regen tick emits the monster's `instance_id`) |
| Camera shake (shipped) | `tests/test_camera_shake_scene.gd` (offset-only event kicks, perfect-only ULT, boss vs. ordinary waves, offset decay, phase-snap reset) |
| Tab wipe (shipped) | `tests/test_tab_wipe_scene.gd` (gold band slides/fades, rapid re-switch restores alpha, same-tab no-op, no gold/phase changes) |
| Card hover lift (shipped) | `tests/test_card_hover_lift_scene.gd` (roster row and stock card lift 2px with a warm gold glow, exit restores y/style, disabled card no-op, no stock/phase/gold changes) |
| Selected card sheen (shipped) | `tests/test_selected_card_sheen_scene.gd` (lazy gradient overlay loops on the selected card, clear/change hides the old one, egg-card overlay, selection/gold/phase unchanged) |
| Button press squash (shipped) | `tests/test_button_press_squash_scene.gd` (Buy Monster/Buy Egg/START NEXT WAVE compress on button_down and spring back on button_up, disabled no-op, no stock/phase/gold changes) |
| Font crispness (shipped) | `tests/test_font_crispness.gd` (project MedievalSharp face and HUD serif body face both use 2x glyph oversampling and still measure text; presentation-only, no layout/sim state) |
| Hatched reserve gold border (shipped) | `tests/test_hatch_gold_border_scene.gd` (hatched reserve card's normal/pressed style uses the gold rim + hatch border width, shop Buy Monster card keeps the neutral edge, selection refresh keeps it gold, no stock/phase/gold changes) |
| Reserve card pop (shipped) | `tests/test_reserve_pop_scene.gd` (fresh reserve card holds at rest through the 0.5 s delay then scales in from overshoot and bounces to 1, same-signature/deploy rebuilds never re-pop, only scale/pivot animate, no stock/phase/gold changes) |
| Hatched header drop (shipped) | `tests/test_hatched_header_scene.gd` (header holds off-stage through the 0.5 s delay then drops in and fades up on the first hatch, settles back to its resting y/alpha, no re-arm on refresh or partial deploy, clean hide + re-arm when the reserve empties, no stock/phase/gold changes) |
| Egg status pulse (shipped) | `tests/test_egg_status_pulse_scene.gd` (incubation line swells and restores, plain count update never pulses, hatch at RESULTS -> BUILD fires it through the controller, no stock/phase/gold changes) |
| Souls count-up (shipped) | `tests/test_souls_roll_scene.gd` (award rolls from pre-award to final total, explicit update snaps and cancels the roll, no down-roll, run-end handler passes the award range, banked Souls/phases unchanged) |
| Seed copy flash (shipped) | `tests/test_seed_copy_flash_scene.gd` (COPY button + card read COPIED then restore, routine refresh never stomps the flash, re-flash settles cleanly, button press fires it through the controller with seed/gold/phase unchanged) |
| Restart button (shipped) | `tests/test_restart_button_scene.gd` (HUD-level NEW RUN button hidden in BUILD, visible on a loss with a zero Souls award and on VICTORY, sidebar/action button still hidden at RUN_END, press starts a fresh run through the existing `new_run_pressed` signal with new seed and restored board, hides again in BUILD, primary-button press squash; R still works) |
| Endless mode (shipped) | `tests/test_endless_mode.gd` (VICTORY continues the same run at L21 without a new seed or extra Souls, six seeded non-boss heroes, compounding ×1.10 HP/ATK, capped bounty/theft/Souls, uncapped advance, no re-win) + `tests/test_endless_mode_scene.gd` (victory-only HUD button beside NEW RUN, signal wiring, same board/Hoard/Souls/seed, BUILD · 21, six-hero next wave, capped later loss) + `tests/test_hud_contract.gd` (`endless_pressed` façade) |
| Debug jumps (shipped) | `tests/test_debug_jump_scene.gd` (tiny DBG L20 + DBG ENDLESS HUD buttons; L20, live-raid, victory->endless, and direct endless jumps land in BUILD with 6000g, preserve board/seed/Souls/vault, clear live raid and run-end state; direct endless pays no extra Souls and spawns six heroes) + `tests/test_hud_contract.gd` (`debug_jump_pressed`/`debug_endless_pressed` signals and `debug_button`/`debug_endless_button` nodes) |
| M3 (shipped) | `tests/test_m3.gd` (bounty math, combat bounty, escape pays nothing, deterministic bounty) + `tests/test_m3_scene.gd` (hoard-empty loss at L1, L2/L3 majority escapes stay safe with breach disabled, RUN_END blocks the store, R restart) |
| M5 (shipped) | `tests/test_m5.gd` (egg pool + prices + `min_level` gate, HP formula, targetable destruction/no credit, slot sharing/XOR/cap, incubation timing, reserve deploy, no hatch on loss) + `tests/test_m5_scene.gd` (Buy Egg rows + repeat purchases, min-level gate, Souls never gates eggs, smashed eggs removed, hatch in BUILD, reserve card deploy, loss keeps eggs, R reset) |
| M6 (shipped) | `tests/test_m6.gd` (lock state helpers, 60g pair on a built corridor, entrance-side Key Room farthest from the lock, normal Key Room content rules, corridor sale guards incl. lock edge and Key Room route, blocked-edge A*, board errors, peasant backtrack, mid-corridor ally reroute guard, seeded wizard pick/miss, boss refusal, per-raid re-lock) + `tests/test_m6_scene.gd` (lock card in the Traps tab, corridor gating, status feed, Key Room content rules, RESULTS→BUILD re-lock, R reset) |
| M7 (shipped) | `tests/test_m7.gd` (seeded L6-20 party sizes + archetype draws, same-seed repeat and different-seed reroll, fixed L10/L15/L20 bosses, L16-19 elite detect/name/range) + `tests/test_m7_scene.gd` (fresh default seeds vs. explicit replay, L20 boss escape is not a win and stays retryable, a downed final boss wins, VICTORY chip + no store fade, Souls award/carry on win and loss, HUD Souls total) |
| Souls spend (shipped) | `tests/test_souls.gd` (Souls data + vault gating + purchases spend Souls only) + `tests/test_souls_scene.gd` (UNLOCKS drawer seed/outcome card, vault purchase, gated stock first click spends Souls and second click arms the normal gold buy, `N SOULS` price copy on vault and gated cards, Buy Egg never Souls-gated) |
| M8 harness (shipped) | `tests/test_balance_harness.gd` (CLI parsing, `all` expansion, report paths, per-level aggregates that keep breach as a reported rate, shared `RunScoring` helpers) + `scripts/tools/balance_harness.gd -- --seeds=3 --strategy=all` smoke run |
| M9 modules (shipped) | `tests/test_m9.gd` (module data validates without rewriting base tables, default-off/config/per-run flags, `damage_calc` chip floor + pierce bypass, optional fields attach at `RaidSim.start()`) |
| Refactor contracts (shipped) | `tests/test_refactor_goldens.gd` (deterministic replay golden for summary, input log, and final hero state) + `tests/test_signal_contract.gd` (EventBus signal names/arities plus the live relay path) + `tests/test_hud_contract.gd` (HUD façade, signals, nodes, and selection mirrors) + `tests/test_build_contract.gd` (controller/HUD selection mirrors and ghost kinds) + `tests/test_vfx_cleanup.gd` (VfxLayer façade and lifetime cleanup) |
| Monster/hero art (shipped) | `tests/test_monster_art.gd` (declarative monster/hero registries, red flying-dragon sheet/frame regions, per-axis 64px-or-double-baseline cap, nearest-filtered UnitView/RaidView, view-only animation clock, no build/sim/gold changes) + `tests/test_egg_raid_fx.gd` (hero-route toggle defaults off and can be enabled explicitly) + `tests/test_m2_scene.gd` / `tests/test_vfx_scene.gd` / `tests/test_ultimate_fx.gd` / `tests/test_placement_stamp_scene.gd` / `tests/test_sell_scene.gd` / `tests/test_item_equip_scene.gd` (token placement, hero anchors, squash, and hit-test contracts) |
| Build route overlay (shipped) | `tests/test_build_route_overlay.gd` (default-off view-only Hoard/Key corridor-guard routes, gold Hoard path, pure Entrance→Hoard/Key routes with blocked lock edge, room name/status labels hidden only in RAID, no gold/phase/board mutation) |
| ULT bar label + split-party camera (shipped) | `tests/test_vfx_scene.gd` (bar GET READY/TAP/SPACE uses the circle's opaque 14px shadowed label style) + `tests/test_camera_spread_zoom_scene.gd` (400px hero spread triggers just-fits full-board zoom, regroup restores 2.0x, no sim steps) |

Tests run headless; no test may depend on real time, audio, or render order.
New scene tests `extends TestBase` (`tests/support/test_base.gd`) and get the
failure counter, `_check()` / `_finish(message)`, the deferred `_run()` entry,
`await boot_dungeon()` (fresh run + `dungeon.tscn` + `state`/`data`/`dungeon`/`hud`),
and `at_rest()`. Older tests still carry their own harness and keep working.
Shared helpers (`TestBase` plus `TestHelpers` static probes) live in `tests/support/`
so the runner never discovers them as tests.

Run the whole suite through the auto-discovering runner (Windows PowerShell):

```powershell
.\run_tests.ps1              # all tests; PASS/FAIL per test, non-zero on any fail
.\run_tests.ps1 -Import      # import first, then all (fresh clone / new assets)
.\run_tests.ps1 -Filter tab_wipe -VerboseOutput
```

Set `$env:GODOT` to the console binary (README.md has the exact path) or let
`run_tests.ps1` use its built-in fallback. Adding a `tests/test_*.gd` file is
enough — no command list to update. One-offs still call Godot directly:

```powershell
& $env:GODOT --headless --path . --script res://scripts/tools/validate_data.gd
& $env:GODOT --headless --path . --script res://scripts/tools/balance_harness.gd -- --seeds=3 --strategy=all --out=build/report.json
```

---

## 12. Build order (maps to `PLAN.md` §14)

| M | Code deliverable | Files first touched |
|---|------------------|---------------------|
| 0 | ✅ Board + tilemap + starting L + room unlocks (`tests/test_m0*.gd`) | `game_state`, `data_db`, `build_system`, `dungeon.tscn` |
| 1 | ✅ Graph, A*, loot + teleport out (`tests/test_m1*.gd`) | `dungeon_graph`, `pathfinder`, `loot_system`, `raid_sim` |
| 2 | ✅ Monsters, combat, ultimate, validator (`tests/test_m2*.gd`); wave slice: five archetypes + L1-L5 parties (`tests/test_m1*.gd`) | `monster_def`, `monster_state`, `room_state`, `raid_sim`, `rhythm_ultimate`, `wave_spawner`, `hero_state`, `unit_view` |
| 3 | ✅ Economy, lose curve, bounties (`tests/test_m3*.gd`) | `data/economy.json`, `loot_system`, `game_state`, `raid_sim` |
| 4 | ✅ Traps, items, bait routing | `trap_system`, `trap_def`/`trap_state`, `item_def`, `data/items.json` |
| 5 | ✅ Eggs, incubation, reserve (`tests/test_m5*.gd`) | `eggs` data, `egg_def`, `egg_state`, `build_system`, `hud`, `unit_view` |
| 6 | ✅ Key/lock backtrack + wizard pick (`tests/test_m6*.gd`) | `dungeon_graph`, `room_validator`, `build_system`, `pathfinder`, `hero_state`, `raid_sim`, `hud`, `build_overlay` |
| 7 | ✅ Run loop, bosses, Souls — seeded L6-20 waves + elites, L20 win, Souls award/carry/display, fresh seeds, UNLOCKS drawer/seed card, and two-step gated direct stock shipped (`tests/test_m7*.gd`, `tests/test_souls*.gd`); boss room-breaking shelved | `game_state`, `wave_spawner`, `hero_state`, `dungeon_run`, `run_scoring`, `hud`, `soul_vault`, `souls` data |
| 8 | ✅ Balance harness shipped; Souls row/cost tuning and juice remain flagged | `balance_harness`, `test_balance_harness`, `run_scoring` |
| 9 | ✅ Opt-in combat modules: framework + `armor_pierce` shipped off by default (`tests/test_m9.gd`); other §16.2 modules remain unshipped, values confirmed | `combat_modules`, `data/combat/armor_pierce.json`, `data_db`, `game_state`, `raid_sim`, `trap_system` |
| 9+ | ✅ Opt-in endless mode from VICTORY: L21+ six-hero seeded waves, compounding ×1.10 HP/ATK, L20-capped rewards (`tests/test_endless_mode*.gd`); not Rebirth/prestige | `dungeon_run`, `hero_state`, `wave_spawner`, `game_state`, `raid_sim`, `hud`, `dungeon_controller` |

---

## 13. GDScript conventions

- `snake_case.gd` files, `PascalCase` for `class_name`, typed args and returns
  everywhere (`func place_monster(room_id: int, def_id: String) -> bool:`).
- Public methods document preconditions in a short header comment; no filler
  comments and no commented-out code.
- Systems are `RefCounted` (testable headless), not `Node`s. Only controllers
  and views extend `Node`/`Control`.
- Failure is explicit: player-facing failures set `last_error` and return
  `false`; programmer errors `push_error` with ids. No silent `null` propagation.
- Signals past tense (`room_unlocked`), state properties plain (`gold`).
- Keep functions ≤ ~40 lines; split by system, never by convenience.
- `.tscn`: unique node names, no inline `script` on anonymous nodes, no
  `@tool`, stable paths for `@onready`.

---

## 14. Decisions and open questions (post-M0)

1. **Monster perma-death** — settled by directive: every placed monster
   `restore()`s to full HP at the next build phase, downed or wounded.
   Perma-death remains unshipped; reopening it would change `MonsterState`
   lifetime and the Store sell flow.
2. **Item stacking reading** — plan allows *copies across monsters* (max 1 per
   monster), not multiple items on one monster. Confirm before coding the
   item slot UI.
3. **Art direction** — scenes are 16px top-down; `CREDITS.md` still mentions
   64px isometric. Confirm before wiring visuals.
4. ~~**Scene file names**~~ — settled: one root scene, `dungeon.tscn`; the
   store was merged into its sidebar by directive, and `store.tscn` is gone.
5. **Key Room auto-selection** — the user dictated "one Key Room" but not how it
   is chosen. M6 picks the **eligible unlocked non-fixed room nearest the
   Entrance** on the entrance side (fewest corridor hops, ties lowest id), which
   is farthest from the lock and therefore maximizes the backtrack. Flagged for
   confirmation; changing the rule only touches
   `RoomValidator.key_room_for_lock()`.
6. **Elite tuning** — `PLAN.md` only says "elite detect buffs (L16+)". M7 ships
   a seeded **25%** of non-boss draws at L16-19, **+10 percentage points**
   `detect` (capped at 100%), and an "Elite" name prefix. Flagged; the constants
   live in `WaveSpawner`.
7. **L4 seeded draw** — §6 says the L4 rarity roll can spike, but the seeded
   slice keeps L4 as the fixed fighter + two peasants (the draw starts at L6 by
   directive). Confirm whether L4 should join the seeded pool.
8. **Souls award** — settled this pass: **21 on a win**, **level − 1 on a loss**
   (floored at 0, so an L1 loss pays nothing). Revisit only with an explicit
   directive; changing it touches `RunScoring.souls_award()` and the win/loss
   award checks in `tests/test_m7_scene.gd` / `tests/test_balance_harness.gd`.
9. **Souls unlock rows and costs** — the shipped vault reuses Boulder (8 Souls),
   Gas Vent (10), Wraith (20), and Mimic (18) to exercise the options-only loop.
   Flagged for confirmation; edits belong in `data/souls.json` and
   `tests/test_souls.gd`, not in statlines or gold prices.
10. **M9 first module** — "combat modules" was requested without naming one.
	`armor_pierce` was confirmed as the standalone priority-1 module with the
	clearest acceptance case (armored Golem still takes chip damage). Its retuned
	armor/pierce rows in `data/combat/armor_pierce.json` are confirmed; no other
	§16.2 module ships in M9.
11. **Monster sell refund** — the directive set "50%" without a rounding rule.
	The build uses **50% of roster price rounded down with a 1g floor** (26g →
	13g, 93g → 46g), loses equipped items, refuses eggs, and exposes the action as
	a BUILD-only hover/click SELL button like the raid ULT cue. Traps use the
	same affordance for **50% of their base price**, and the key is a free marker
	that never consumes room capacity. Traps are permanent/cooldown-gated rows
	with no uses or re-arm fees; prices are 25/36/89/73g cheap and 320/237g
	masterwork (confirmed by directive).
12. **Egg UX** — the directive suggested "maybe expanding a description under
	the egg button if hovered over". The build does exactly that for **Buy Egg**,
	repeats the same copy in the button tooltip after every refresh, and reads
	"room tooltip" as a lightweight BUILD hover warning drawn by `BuildOverlay`
	plus matching help-strip copy. No egg rule, price, or slot changes; flagged
	only on the chosen room-tooltip presentation.
13. **Trap rebalance (confirmed)** — trap prices use the same rescaled curve as
	monsters (cheapest unchanged, middle ~1.7×, ceiling 2×): 25/36/89/73g cheap,
	320/237g masterworks. Both masterworks lose
	`uses_per_raid`/`trap_rearm`: every trap is permanent and cooldown-gated.
	Refunds follow the shared 50% rounded-down 1g-floor rule.
14. **Endless mode (settled)** — the VICTORY screen's ENDLESS MODE continues the
	same run at L21 with six seeded non-boss heroes per wave. HP/ATK compound
	×1.10 per level above 20; bounty, theft, and Souls stay at L20 values, and
	entering endless pays no extra award. It is a difficulty continuation, not
	Rebirth or prestige; bosses and elites never appear, and an empty Hoard still
	ends the run.

---

## 15. What this plan deliberately does not do

- No premature ECS, event sourcing, or save-migration framework.
- No module system enabled in the base game: all flags stay `false` unless a
  player/config explicitly opts in. M9 ships the framework plus `armor_pierce`;
  `status_engine`, `slow`, `elements`, and `paralysis` are still unshipped.
- No networking, no localization, no analytics.
- No Rebirth/prestige loop; opt-in ENDLESS MODE is the same run continuing at
  L21 with capped rewards, not a reset or a second progression axis.
- No code generation from `PLAN.md`; the YAML block is a summary, not a build
  input.
