# REVERSE DUNGEON 2 â€” Code Plan

> Companion to `PLAN.md`. **`PLAN.md` is the source of truth for design**; this
> file is the implementation map: how the design becomes Godot 4.7 / GDScript.
> Numbers live in `PLAN.md`; this doc names files, systems, data shapes, and
> build order.

Status: **M9 shipped + opt-in endless mode (M8 shipped earlier) â€” the combat
module framework, base `armor`/`pierce` fields, and Turtle Knight landed;
`armor_pierce` ships on by default and only layers optional overrides onto raid
instances, the other Â§16.2 modules remain off/unshipped, and Souls row/cost
tuning remains flagged.** The fixed 16-room (4x4) board starts with the top row +
right column open and connected, further rooms are corridor-gated, and the
contained HUD (`scripts/ui/hud.gd`) plus headless checks exist. M1 adds
deterministic A* room routing, Hoard theft, instant teleport-out, and raid
playback. M2 adds the 16-monster roster, room content caps, stationary combat
with passive per-second monster regen and roaming Bats and Ghosts, the rhythm
ultimate, build-mode monster placement, `UnitView`, the 2.0x party-follow raid
camera, and priority-weighted hero routing (now with per-archetype strategies:
peasant/wizard roll seeded random routes, dwarf/Turtle Knight avoid guards,
fighter seeks guards, cleric follows a party member). The wave slice adds all
six hero archetypes (Turtle Knight enters the seeded draw at L12 with 65% base
armor), L1-L5 scripted parties, bosses at 5/10/15/20, and RESULTSâ†’BUILD level
advancement. M3 adds the Hoard economy from a **120g** start: theft takes
theft (`6g x hero level`, playtest retune from 5g) and kill bounties pay into the same pool (`10g x level`
through L7, then `10g x 7 + 5g x (L - 7)` from L8; 135g at L20, flagged), an
empty-Hoard loss at any level, and a level-3+ strict-majority breach loss over
the spawned wave (currently disabled in the build by directive, kept commented);
checks run at raid end. RESULTS waits for a click/Space, fades for 2 s, and
returns to the same BUILD board with the sidebar **in place on the same board**;
there is no store phase, Continue button, Back button, or scene switch. The
right-hand sidebar registers exactly Monsters/Traps/Items stock tabs plus a
closed UNLOCKS drawer (no Souls tab, no separate EGGS tab); the Monsters tab
opens with a conditional hatched reserve section above direct stock, carries one
Buy Monster card per direct-stock monster, then, between direct stock
and UNLOCKABLE, the EGGS section with four fixed Buy Egg cards (with the
incubation line and yellow discount banners), plus the live
Hoard, the next level, and a START NEXT WAVE button. M4 adds
the six-trap stock (Skullsplitter's `double` is a 2x single-hero burst; Silent
Maw is undetectable and capped at two per dungeon), the seven-item shop (four
base + three master stat copies), local trap avoidance, and bait-weighted
routing. M5 adds
`data/eggs.json` as a four-row fixed pool (Bat, Skeleton, Frank / `zombie`,
Red Dragon / `dragon_whelp`; no `min_level` gate) with a Buy Egg card per row in
the Monsters-tab EGGS section,
eggs sharing the four monster slots as fragile destructible defenders,
incubation counted at RESULTSâ†’BUILD for survivors only, and a free-deploy
reserve of hatched monsters; destroyed, unhatched, and lost-run eggs never
hatch. M6 adds the one 60g lock + Key Room
pair: two clicks from the LOCK + KEY card put the lock on a built corridor and
the key in a player-chosen open, non-fixed entrance-side room (a free marker that
uses no monster or trap slot), wizards roll a seeded 25% pick, everyone else
backtracks for the key with the locked edge
blocked in A*, and the door regenerates at the next raid. M7 starts with seeded
L6â€“20 archetype draws (`run_seed + level`) and L16â€“19 elite variants, then adds
the **L20 win + Souls core**: any completed regular L20 raid wins, final boss
downed or escaped, and the win is checked before the empty-Hoard loss so VICTORY
always reaches NEW RUN and ENDLESS MODE. Wins pay **21 Souls** and losses pay
**level âˆ’ 1**, and the total carries across session runs with a HUD readout.
Default runs roll a fresh seed (explicit seeds still replay deterministically).
Boss room-breaking is shelved: bosses keep their archetype abilities and still
never unlock doors. The Souls vault layer is in: a session-wide vault gates four
direct store rows, gated rows take Souls on their first click and then arm the
normal gold buy, and a closed UNLOCKS drawer shows the shareable seed; the row
choices, costs, and second-click gold-buy interpretation are flagged. M8 adds the
headless balance harness (`scripts/tools/balance_harness.gd`): N seeds Ã— fixed
build policies produce per-level win/breach/theft/gold/ULT rows and a JSON
report, with an optional flagged GOOD-ULT estimate.
M9 adds base `armor`/`pierce` fields and
`scripts/systems/combat_modules.gd`: per-run flags, `data/combat/<id>.json`,
and one `damage_calc` hook. Armor is a 0â€“100 integer percent with a 1-damage
floor after rounding; pierce ignores it. Both always apply, even with every
module off. Only `armor_pierce` ships, on by default (per-run flags can still
override): its confirmed rows layer optional overrides onto raid instances and
never rewrite the base tables; all other Â§16.2 modules stay off/unshipped. The
tuning pass gives Fighter/Dwarf 25 hero armor, base pierce to Spike Pit /
Skullsplitter, and +1 ATK to the 11 non-piercing monsters; the L12 BUILD return
teaches the counter with a one-shot `ARMOR` card. Souls row/cost tuning and
juice remain flagged. Combat now splits **ranged** (Satan, Magician, Seer, Wizard
hit any target in their room, including doorway shots fired while walking to the
room centre before the room-centre fight begins) from **melee** (everyone else
closes to within `RaidSim.MELEE_RANGE_PX` = 32px, stepping toward the target
until in range),
sharing one `CombatLayout` token row with `UnitView`; each ranged hit emits the
VFX-only `ranged_attacked` fact for a projectile cue. Raids also carry an
always-visible **1x / 3x** fast-forward toggle that scales wall-clock playback
while every step stays the same fixed 30 Hz tick, and the rhythm ULT stays at 1x.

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
- **Deterministic 30 Hz sim.** Same seed + same input log â‡’ identical raid.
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

The one scene stays at the repo root (`dungeon.tscn`, per Â§14.4). The shipped
data is `data/{economy,monsters,traps,items,eggs,souls}.json` plus
`data/combat/armor_pierce.json`; the three autoloads are `EventBus`, `DataDB`,
`GameState`. Hero archetype and wave tables remain in GDScript
(`hero_state.gd`, `wave_spawner.gd`) as a flagged deviation from the older
"every content table is JSON" target. There is no `store.tscn` or
`scenes/components/` tree: the contained `hud.gd` owns the sidebar, results,
raid HUD, and meter roles, and `tests/test_*.gd` are auto-discovered.

```
res://
â”œâ”€â”€ project.godot             # Godot 4.7; combat.modules/armor_pierce=true (shipped on; per-run flags override)
â”œâ”€â”€ dungeon.tscn              # main scene; build + raid + three-stock-tab sidebar with a closed UNLOCKS drawer (no Souls tab)
â”œâ”€â”€ PLAN.md / CODE_PLAN.md / AGENTS.md / PROMPT.md
â”œâ”€â”€ README.md / VFX_TODOS.md / CREDITS.md / credit.txt
â”œâ”€â”€ data/
â”‚   â”œâ”€â”€ economy.json          # Â§6.1 prices (120g start)
â”‚   â”œâ”€â”€ monsters.json         # Â§5 16-row roster + base armor/pierce + prices
â”‚   â”œâ”€â”€ traps.json            # Â§9 cheap traps + masterworks
â”‚   â”œâ”€â”€ items.json            # Â§8 items
â”‚   â”œâ”€â”€ eggs.json             # Â§7 four-row fixed egg pool (bat, skeleton, zombie/Frank, dragon_whelp)
â”‚   â”œâ”€â”€ souls.json            # Â§11 unlock rows/costs (flagged)
â”‚   â””â”€â”€ combat/armor_pierce.json
â”œâ”€â”€ scripts/
â”‚   â”œâ”€â”€ autoload/             # event_bus.gd, data_db.gd, game_state.gd
â”‚   â”œâ”€â”€ model/                # graph, run/room/hero/monster/trap/item/egg/Souls defs + run_scoring.gd, economy_rules.gd
â”‚   â”œâ”€â”€ systems/              # build, room validator, pathfinder, loot, traps, raid sim, modules, ULT, waves, vault
â”‚   â”œâ”€â”€ ui/                   # controller, HUD, camera, display mode, overlay/views, corridor sprites, FX modules and VFX layer
â”‚   â””â”€â”€ tools/                # validate_data.gd, balance_harness.gd
â”œâ”€â”€ tests/                    # test_*.gd auto-discovered; support/test_base.gd + test_helpers.gd shared
â”œâ”€â”€ dungeon_tiles.png / roguelikecreatures.png / MedievalSharp-Regular.ttf
â”œâ”€â”€ 496_RPG_icons_cc0/        # CC0 sidebar icons
â”œâ”€â”€ isometric-parts-02/ / rpg_sound_pack/   # bundled, unwired packs (CREDITS.md)
â””â”€â”€ egg.png / wolf_pup.png / painting-16.jpg # unwired loose art
```

Keep the three autoloads to three. If another wants to exist, it belongs in
`systems/` as a plain `RefCounted` owned by `GameState`.

---

## 3. Scene trees

### `dungeon.tscn`

As built through M2 (these node names are stable `@onready` paths):

```
Dungeon (Node2D)              â† dungeon_controller.gd
â”œâ”€â”€ TileMapLayerTop (TileMapLayer, z_index=2, y-sorted)
â”œâ”€â”€ CorridorSprites (Node2D, z_index=3)  â† corridor_sprite_layer.gd (every graph gap, free starting L included; only bought links flash gold)
â”œâ”€â”€ TileMapLayer (TileMapLayer)    â† floors (existing art; never hand-edited)
â”œâ”€â”€ Sprite2D                   â† Hoard sprite at (575, 496)
â”œâ”€â”€ LootPile (Node2D, z_index=2)       â† loot_pile.gd (view-only three-stack coin pile in the Hoard room; 10g per coin through 100g, then one coin per 100g past that, 30-sprite cap; follows `run.gold` each frame with a short pop on gains)
â”œâ”€â”€ BuildOverlay (Node2D, z_index=3; RoomLabels child absolute z 4)  â† build_overlay.gd (room name/status labels hidden during RAID; Key Room glyph bobs in a pulsing gold halo; closed lock gate breathes red and the padlock glints; hovered room gets a breathing warm/cool rim; refused placements wobble red; view-only Hoard/Key corridor-guard routes hidden behind a default-off toggle)
â”œâ”€â”€ UnitView (Node2D, z_index=3; ForgedPopups child absolute z 5)      â† monster_art.gd registry + unit_view.gd (placed monsters + HP; add one registry row to swap a geometric token for an animated atlas sprite â€” Dragon Whelp uses the red flying-dragon flap and the `art/` sheets loop idle rows for Slime, Bat, Skeleton, Ghost, Seer, Golem, Imp, Spider, Shaman, Mimic, Zombie, Goblin Chief, and Goblin; Golem/Imp register `walk`/`attack`/`death` clip sheets, and the view swaps idleâ†’walk while a raid body steps, one-shots attack from `unit_attacked`, and holds the death clip on a downed body; sprite axes cap at 64px or double a larger geometric baseline; new tokens land with a squash; live SELL button has a looping forge gleam, armed Buy Monster/Buy Egg hovers pop a matching forged PLACE HERE button, and an armed item hover pops a forged EQUIP button beside the exact token; all forged BUILD popups draw on its absolute-z ForgedPopups child above BuildOverlay's room labels (absolute z 4) and RaidView; eggs shimmer/crack and wear an about-to-hatch ring from EggFx math; roaming Bats and Ghosts leave a faint streak and a landing flutter; defender_position() anchors the raid reticle)
â”œâ”€â”€ RaidView (Node2D, z_index=4)      â† hero_art.gd registry + raid_view.gd (heroes, optional animated hero sprites from the parallel capped registry â€” all six heroes use front-facing idle strips plus `walk`/`attack`/`death` clips (13-column LPC atlases for peasant/wizard, 18-column expanded atlases for fighter/Turtle Knight, baldric combat sheets for cleric/dwarf) selected from hero state/attack facts/downed state; non-boss hero names hidden by default behind a view-only toggle, hero HP bars riding just over the sprite head, hero routes hidden by default behind a view-only toggle, ULT circle ring/band marks/2-3 cue/parked preview hold/button/meter, living route glow with gold baited-segment shimmer when shown, red target brackets on the hero's current defender, warm-yellow ULT target brackets on the hero an active or charged ultimate would damage, boss nameplate slam + pulsing red aura and elite gold rim + slow ember from RaidFx envelopes)
â”œâ”€â”€ VfxLayer (Node2D, z_index=5) â† vfx_layer.gd (runtime-created above RaidView; damage/coin labels, ULT verdicts + style-driven sweep arc + screen vignette, egg bursts + red NO HATCH flash, archetype/boss attack arcs, ranged projectile trails, hero spawn portals, loot teleport afterimages, monster regen +N pulses, full-HP restore sweeps, hero death puffs + decorative coin spray, monster dust puffs, trap activation bursts, BUILD placement dust, room-unlock wipe, reserve-deploy arc, VICTORY gold burst, staggered board-reveal row shutters; fade motes use a child CanvasLayer at 101 above the black FadeLayer)
â”œâ”€â”€ Camera2D                   â† camera_rig.gd: 1.2x full board in BUILD/RESULTS; 2.0x party-follow in RAID, easing to a just-fits full-board zoom when two heroes are ~400px apart; tiny event-driven offset shake
â”œâ”€â”€ UI (CanvasLayer)
â”‚	â””â”€â”€ HUD (Control)              â† hud.gd owns every widget below
â”‚		â”œâ”€â”€ Hoard + Souls plate  â† caption + "120g", right-justified Souls readout
â”‚		â”œâ”€â”€ Phase chip           â† BUILD / RAID / RESULTS / RUN_END
â”‚		â”œâ”€â”€ Speed button         â† always-visible 1x / 3x fast-forward toggle under the phase chip (independent of F1; scales wall-clock playback only, ULT stays 1x)
â”‚		â”œâ”€â”€ Debug jumps          â† tiny DBG L20 + DBG ENDLESS buttons under the phase chip (hidden until F1 toggles the dev rows; HUD emits only; GameState sets L20 or endless L21 with 6000g, preserves run identity, returns to BUILD)
â”‚		â”œâ”€â”€ Sidebar              â† Monsters/Traps/Items stock tabs on the top row, an UNLOCKS drawer button on the row below (no Souls tab, no separate EGGS tab), direct-stock Buy Monster cards with a title row (32px CC0 icon + name + gold coin/price) above two stat lines and optional PIERCE/RANGED keyword pills, then the description at +1 text size, an EGGS section inside the Monsters tab between direct stock and UNLOCKABLE (EGGS header, exact description 'Place in room and keep them safe till they hatch!', incubation line, BUY EGGS divider, four Buy Egg cards Bat/Skeleton/Frank/Red Dragon with yellow N% OFF Â· WAS Ng discount banners), a conditional ReserveSection pinned above direct stock (HATCHED MONSTERS! header + reserve list, hidden while empty), right-justified 32px CC0 icons on trap/item/lock cards, TabWipe (gold band + incoming-tab fade), 2px card hover lift/glow, looping selected-card sheen, Buy Monster/Buy Egg/START NEXT WAVE press squash, gold-bordered hatched reserve cards, 0.5 s delayed reserve-card pop + hatched-header drop, egg-status pulse on hatch, run-end Souls count-up, seed-copy flash (COPIED card), START NEXT WAVE (BUILD only)
â”‚		â”œâ”€â”€ UNLOCKS drawer       â† closed by default; UNLOCKS header, seed/outcome COPY card, and four N SOULS vault cards (view-only toggling, never a stock tab)
â”‚		â”œâ”€â”€ TutorialBanner       â† centre-screen one-shot onboarding card (click-through, fades)
â”‚		â”œâ”€â”€ Results ticker       â† centre-screen four-stat count-in (ResultsFx values, click-through)
â”‚		â”œâ”€â”€ LEVEL banner         â† centre-screen overshoot slam for the next wave
â”‚		â”œâ”€â”€ Souls award card     â† run-end purple-flip card (VICTORY / RUN OVER)
â”‚		â”œâ”€â”€ Status strip         â† one short last-event line
â”‚		â””â”€â”€ help_label           â† one short contextual hint
â””â”€â”€ FadeLayer (CanvasLayer, layer=100)
	â””â”€â”€ Fade (ColorRect)           â† black results->BUILD fade + board reveal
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
(the free starting L included â€” its tilemap-baked art is gone) with a brief fade;
purchased links add a gold gap streak, side-by-side uses 3 rows, stacked adds a
top lintel row, and sales/new runs clear stale sprites while the graph keeps a
valid entranceâ†’Hoard path; `UnitView` draws monsters and incubating
eggs, `RaidView` draws heroes, the flashing ultimate button, and the tappable ULT
fully opaque circle ring with red/yellow/lime/bright-green peak/maroon overshoot bands plus a ~5px dark-outlined maroon too-late cap past 100%, an opaque CIRCLE / TAP / SPACE label with a hard 2px font shadow (no plate) and halfway cue, the parked preview hold, and the
timing meter â€” ring/bar keep their y at the viewport centre (shared anchor) and their x over the ultimate carrier's token â€” and the runtime `VfxLayer` draws transient
damage/coin labels, the independent carrier-anchored circle result stamp, the later
carrier-anchored bar verdict, a style-driven ULT sweep arc, a screen-edge ULT
vignette, egg bursts, and trap activation flourishes above the views but below
the HUD. The same registry pattern drives every egg/raid cue:
`scripts/ui/egg_fx.gd` (`EggFx`) holds pure shimmer/crack/ready-glow/NO-HATCH
envelopes, and `scripts/ui/raid_fx.gd` (`RaidFx`) holds one `ATTACK_STYLES` table
whose rows carry `boss_color` / `boss_sparks` overrides plus reticle, boss-entry,
elite-ember, spawn-portal, loot-afterimage, regen-pulse, death, and coin math.
`scripts/ui/fx_math.gd` (`FxMath`) owns the shared pulse, fade, ring, loop,
overshoot, and particle primitives; `scripts/ui/hit_fx.gd` (`HitFx`) owns the one
hit-entry shape, decay, scale, and flash envelope used by both views.
`MedievalSharp-Regular.ttf.import` sets **3x glyph oversampling** for the
project face, `HUD._ensure_body_font()` matches it on the serif `SystemFont`,
and `BoardFont.oversample_default_sans()` matches it on the default sans face
used by dungeon room labels and tooltips; small UI/VFX text stays crisp without
changing layout sizes or sim state.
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
strength, vignette/particle tints, spark multiplier, arc flag, and freeze frames.
`particle_recipe()` derives the resolution burst from the style spark, band
bonus, and charging monster's ATK; the two ATK thresholds are flagged first-pass
tuning and the cap keeps the transient child budget bounded. A new monster
variation is one map row plus an optional style entry, never a new draw path;
the controller snapshots the charging monster's style and ATK at `ultimate_ready`
so a later down cannot swap the effect mid-resolution. Verdict copy is shared via
`UltimateFx.verdict_text()`: `RhythmUltimate.total_multiplier()` folds the fixed
ULT base Ã— circle Ã— bar into one `PERFECT! 13.13x`-style figure versus a normal
monster attack, shown in the HUD strip and folded into the single large medieval verdict stamp on resolution only (never while the ring is live, and with no second small caption). The same modular pattern drives the
RESULTS beat: `scripts/ui/results_fx.gd` (`ResultsFx`) is a pure helper with no
scene dependencies â€” `stats_from_summary()`/`ticker_value()` feed four sequential
HUD readouts from the final summary, `banner_scale()`/`banner_alpha()` shape the
next-level slam, and `mote_point()`/`burst_point()`/`row_reveal_alpha()` provide
deterministic particle and shutter envelopes. `hud.gd` owns the ticker panel,
LEVEL banner, Souls award card, and VICTORY chip pulse; `vfx_layer.gd` owns the
fade embers, gold burst, and world-space row shutters; the controller only wires
`raid_ended` to those methods and never lets an animation touch sim, gold, phase,
or build state. `hud.gd` keeps UI layout and copy in one contained script: compact
rectangles, a three-stock-tab sidebar (Monsters/Traps/Items; no Souls tab, no separate EGGS tab) plus a closed UNLOCKS drawer with the vault and seed card; the Monsters tab is the
cheapest-first direct-stock roster where each card is itself the Buy Monster control, led by a conditional ReserveSection at the top of the Monsters tab (HATCHED MONSTERS! header + reserve list, hidden while empty), then an EGGS section between direct stock and UNLOCKABLE carrying the exact description `Place in room and keep them safe till they hatch!`, incubation line, BUY EGGS divider, and four Buy Egg cards (Bat, Skeleton, Frank, Red Dragon) with yellow `N% OFF Â· WAS Ng` discount banners derived from `egg_price_percent`,
no visible 1/2/3 badges, Dragon Whelp egg-only, Souls-gated direct stock stays in its normal tab), and clickable actions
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
matter and a fresh run re-arms them, including `first_purchase` on the first
paid BUILD purchase and `low_hoard` when the Hoard first drops to â‰¤20g (both
share the Hoard-is-health copy), and the `armor` card fired from
`_finish_results()` when L11 resolves into the L12 BUILD board. Its exact copy
is title `ARMOR`, body â€œTurtle Knights are heavily armored, make sure you have
something with armor penetration...â€ (trailing ellipsis kept). The same hand-off
fires `egg_hatched` when `last_hatched` is non-empty: title `HATCHED MONSTERS!`,
body â€œYour new monster is waiting at the top of the Monsters tab. Click its card,
then an open room to deploy.â€, and `_finish_results()` returns on the
already-open Monsters tab scrolled to the top reserve via
`hud.scroll_monster_tab_to_reserve()`.
`hud.is_tutorial_visible()` is the one read the controller uses to freeze the
sim while a card is actually on screen; queued cards and the inter-card gap do
not hold anything. No build or economy rule reads the banner.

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
hatch, full-HP monster restore, level advance (`RESULTSâ†’BUILD`). A run-end win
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
â””â”€â”€ Body (VBox)
	â”œâ”€â”€ StoreTabs        â† MONSTERS / TRAPS / ITEMS stock buttons (no SOULS tab, no EGGS tab) with 14px CC0 tab chips Ac_Medal04 / I_Crystal03 / S_Buff12 stacked above each label
	â”œâ”€â”€ UnlockRow        â† second row: the UNLOCKS drawer button
	â”œâ”€â”€ UnlockLayerButton â† toggles the UNLOCKS drawer; not a stock tab
	â”œâ”€â”€ StoreLevelLabel  â† "NEXT RAID Â· LEVEL N" (BUILD)
	â”œâ”€â”€ CardScroll        â† Monsters tab: ReserveSection (pinned above direct stock, hidden while empty; ReserveHeader `HATCHED MONSTERS!` + ReserveList with gold-bordered free-deploy reserve cards, 0.5 s delayed pop/header drop), then direct-stock Buy Monster cards cheapest-first (egg-only Dragon Whelp excluded) where each card is the purchase button and shows a title row (32px CC0 icon, name, gold coin + price) over ATK/HP/SPD then ATK SPD/REGEN stat lines, optional PIERCE/RANGED keyword pills, and the description at +1 text size, then an EggList section between direct stock and UNLOCKABLE: EggSectionHeader (`EGGS`), EggDescription (exact `Place in room and keep them safe till they hatch!`), EggStatusLabel, MonstersHeader (`BUY EGGS`), then the four Buy Egg cards (Bat, Skeleton, Frank, Red Dragon) each with a yellow DiscountBanner (`N% OFF Â· WAS Ng`), then the UNLOCKABLE label + gated direct-stock cards
	â”œâ”€â”€ TrapScroll        â† Traps tab: lock card + six permanent cooldown-gated trap cards (four cheap + two masterworks), each with a right-justified 32px CC0 icon
	â”œâ”€â”€ ItemsScroll       â† Items tab: seven item cards (four base + three master stat copies) with right-justified 32px CC0 icons
	â”œâ”€â”€ SoulScroll        â† UNLOCKS drawer (closed by default): UNLOCKS header, seed/outcome card + session vault cards
	â”œâ”€â”€ HelpLabel
	â”œâ”€â”€ ActionButton      â† START NEXT WAVE (BUILD)
	â””â”€â”€ TabWipe           â† thin gold band + incoming-tab fade (presentation-only, click-through)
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
re-popping existing cards. The HATCHED MONSTERS! header is the first child of
ReserveSection, so its resting local y is always 0; it slides down from
`HATCHED_HEADER_DROP_OFFSET` and fades up on the empty -> first-hatch edge, then
resets on the last-hatch -> empty edge within that section, so it can never
overlap the EGGS heading below direct stock. A refresh or a deploy that keeps a card
never re-arms it. When a raid hatches eggs, the controller calls
`hud.pulse_egg_status()` after the refresh so the incubation line swells and
settles; a plain count update never pulses. On RUN_END the controller calls
`hud.roll_souls(total - award, total)` so the Souls plate counts up from the
pre-award value; an explicit `set_souls()` snaps and cancels any in-flight roll.
This is presentation-only â€” no gold, phase, or stock rule reads it. BUILD
placements call `BuildSystem.place_monster()` / `place_egg()` / `place_reserve()` directly, so
spending works on the map; corridors are still bought by clicking board gaps.
Each **Buy Egg** card in the Monsters-tab egg section buys that monster's egg
(`EggDef.is_offered_at()` always passes now â€” no level gate), is repeatable
while the price and a free slot allow it, and is never Souls-gated. Dragon Whelp
is egg-only, so it has no Monsters-tab direct-stock row and its Red Dragon Buy
Egg card appears only in that section.
Every monster row stacks a title row (32px CC0 icon, name, gold coin + price)
over two `Stats` lines â€” `ATK` / `HP` / `SPD`, then `ATK SPD` / `REGEN` â€” and,
for piercing or ranged monsters, a `Tags` row of keyword pills (`PIERCE` in warm
bronze, `RANGED` in cool steel). A `Description` label (font 13, muted) then
holds only the roster description copy. Each card computes its height from its
stat/pill rows so it can never overlap the next card. Trap/lock/item stock cards reserve the far-right 32px for their own
CC0 icon, with the price and subtitle yielding width first; egg cards reuse their
hatch monster's chip via an explicit icon file. All icon maps live
in `hud.gd` and are presentation-only. Hovering a Buy Egg card expands
**FRAGILE. INCUBATES FOR 1â€“2 RAIDS.**, the egg's HP/no-attacks line, and
**NO REFUND Â· DESTROYED = NO HATCH** beneath the card; the tooltip and a BUILD
hover over an egg-holding room repeat the same warning (drawn by
`BuildOverlay`, echoed in help). This is copy only â€” egg rules are unchanged.
Each egg card also carries a bright yellow `DiscountBanner` built from
`100 - DataDB.get_egg_price_percent()` and the hatch monster's roster cost
(`45% OFF Â· WAS 40g` for Bat, etc.; presentation-only). The **HATCHED
MONSTERS!** reserve is its own section pinned at the top of the Monsters tab
above direct stock and hidden while empty. The **EGGS** section below direct
stock and above **UNLOCKABLE** leads
with the exact description **Place in room and keep them safe till they hatch!**,
then the incubation line, a **BUY EGGS** divider, and the four **Buy Egg** cards;
clicking a reserve card then a room deploys it for free. A raid that hatches eggs
returns BUILD on the Monsters tab scrolled to the top reserve via
`scroll_monster_tab_to_reserve()`. The closed **UNLOCKS**
drawer is the meta layer: it shows the shareable seed and last-run award, and
holds the session-wide Souls store options. Gated direct-stock cards stay in
their normal Monsters/Traps tab with the Souls unlock price in purple; the
action button calls `GameState.start_raid()` immediately. The
sidebar and controller both start with no selected stock card; room clicks stay
inert until a Buy button, tab, or hotkey picks one, and resets clear both sides.

Rule: scenes stay **thin**. `hud.gd` owns its widget layout and short copy;
`dungeon_controller.gd` translates input into `BuildSystem` / `Economy` calls
and re-renders from state. No game rule lives in a `.tscn`. Window input is
global: `dungeon_controller._input()` sends **F11 / Alt+Enter** to
`scripts/ui/display_mode.gd`, which flips between windowed and fullscreen and
reports the new mode through the HUD. No phase, build, or sim state reads it.

---

## 4. Runtime architecture

### 4.1 Phase machine

`GameState` owns exactly one enum and is the only writer:

| From | Trigger | To |
|------|---------|-----|
| `BOOT` | data validated, run created | `BUILD` |
| `BUILD` | â€œSTART NEXT WAVEâ€ (button or Space) | `RAID` |
| `RAID` | sim reaches end, run survives | `RESULTS` |
| `RAID` | any completed regular L20 raid (`win`, checked before an empty Hoard), or an empty Hoard otherwise; the L3+ majority breach is currently disabled | `RUN_END` |
| `RESULTS` | click/Space confirmation + 2 s fade â†’ same BUILD board/sidebar returns with next wave armed (no Continue or Back button) | `BUILD` |
| `RUN_END` | NEW RUN / R | `BUILD` (fresh run at L1) |
| `RUN_END` | ENDLESS MODE on VICTORY only | `BUILD` (same run at L21) |

Every transition emits `phase_changed(from, to)`. UI disables itself by phase;
systems assert the phase they are allowed to run in. `GameState.finish_results()`
owns the RESULTSâ†’BUILD cleanup (lock reset, roamer return, slime split,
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
`hero_healed`, `hero_attacked`, `unit_attacked`, `ranged_attacked`,
`monster_regenerated`,
`monster_healed`, `bounty_paid`, `theft_taken`, and `trap_activated` (re-emitted
by `GameState`); `GameState` also emits
`monsters_restored` after the real HP restore. `ranged_attacked` is a 6-arg
fact (`attacker_kind`, `attacker_id`, `room_id`, `target_kind`, `target_id`,
`style_id`) that feeds `VfxLayer.spawn_ranged_shot()`; melee attackers emit no
shot. `unit_attacked` is the 3-arg (`unit_id`, `room_id`, `def_id`) animation
fact that starts a monster's attack clip in `UnitView` (ranged monsters emit it
alongside `ranged_attacked`; shaman heals do not). The `VfxLayer` spawns floating
numbers, archetype-styled attack arcs, ranged projectiles, green cleric-heal /
regen / shaman-heal `+N` pulses,
full-HP restore sweeps, loot afterimages, coin flights, and trap bursts.
`hero_healed` reports only HP actually restored, so an overhealed ally shows no
popup. `hero_attacked` fires once per landed hero attack and
is never read by the sim; the boss-flag/style pair selects the `RaidFx` registry
row. `wave_spawned` is emitted by `GameState` (not the sim) after the phase snaps
to RAID, and feeds both the RaidView's boss/elite snapshot and entrance portals.
`ultimate_resolved` also reaches the controller, which spawns the `UltimateFx`
sweep arc, band/style/ATK-scaled particles, and vignette, then arms a
presentation-only perfect hitstop:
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
presentation feeds only â€” the sim never reads the layer, and damage/economy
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
shine â€” the lock/key board state is untouched. The open gate stays steady gold.
The rest of the BUILD-board juice is also clock/pure-math driven: the hover rim
and invalid-placement wobble come from `BuildOverlay._time` (the controller only
fires `shake_room()` on a refused buy), the token squash and forge gleam from
`UnitView` timers that start after a successful placement / on sell hover, and
the dust ring, room-unlock wipe, and reserve-deploy arc from `VfxLayer` effects
spawned by the controller after the build action has already succeeded. The
reserve arc reads the card's screen anchor from `hud.reserve_card_screen_position()`
before the deploy removes it. The raid cues follow the same rule: `RaidView`
tracks boss entries from `wave_spawned` and draws the red target reticle plus
the yellow ULT target reticle from read-only hero/ULT target fields, while
`UnitView` advances a view-only egg clock and `VfxLayer`
spawns death/no-hatch effects after the sim fact has landed. None of these feeds
a build, economy, or phase rule; see `VFX_TODOS.md` for the remaining queued
juice ideas.

### 4.3 Dependency direction

```
defs/model  â†  systems  â†  controllers/UI
				 â†‘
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

- `DungeonRun`: `run_seed`, `level`, `gold` (the Hoard â€” one pool), `souls`
  (carried across session runs), plus `heroes_killed` / `monsters_spawned` run
  totals reported by the balance harness. `phase` lives in `GameState`. M7+ adds
  `endless`, set only by the victory continuation; regular runs cap at
  `MAX_LEVEL` (20), while endless runs keep advancing past 20 from
  `ENDLESS_START_LEVEL` (21). Later: `module_flags`, `stats`, `input_log`,
  `rng_state`.
- `DungeonGraph`: `rooms: Dictionary[int, RoomState]`, `corridors:
  Array[Vector2i]` (sorted low/high id pairs). Entrance/Hoard ids are constants
  (`0`, `11`); M0 seeds `STARTING_ROOM_IDS` (0,1,2,5,8,11) and
  `STARTING_CORRIDORS` (the L path 0-1-2-3-7-11-15). `add_corridor` /
  `remove_corridor` own the links; a BUILD sale removes the edge but leaves
  both rooms open. M6 adds `lock_edge`,
  `key_room_id`, and the per-raid `lock_open` flag. The lock edge is always an
  existing corridor and the Key Room is a player-chosen open non-fixed room
  reachable from the Entrance without crossing that door. `RoomValidator.key_room_error()`
  checks the choice; `key_room_for_lock()` remains only as a headless/tool fallback.
  `set_lock`/`reset_lock`/`clear_lock` own the pair; `reset_lock` runs at every
  raid start and at RESULTSâ†’BUILD.
- `RoomState`: `id`, `cell`, `rect`, `kind` (NORMAL/ENTRANCE/HOARD),
  `unlocked`. Room slots exist from the start; a corridor only flips
  `unlocked`. M2 contents: `monsters: Array[MonsterState]` **or** `trap_id`
  (â‰¤1), never both; M5 adds `eggs: Array[EggState]` sharing the same four monster
  slots (`content_slot_count() = monsters.size() + eggs.size()`). M6 marks the
  Key Room via `DungeonGraph.is_key_room()`; the key is a free marker, so the
  room keeps the normal four-slot cap and trap XOR.
- `HeroState`: `id`, `def_id`, `display_name`, `role`, `is_boss`, `elite`, `level`, base
  combat stats plus `armor` (integer percent, 0â€“100) / `pierce` and their
  `base_armor` / `base_pierce` restore copies, `ranged` (true on the Wizard,
  false on every other archetype), `room_id`, `route: Array[int]`, `route_index`, `position_px`,
  `state`, `target_unit_id`, `target_kind` (MONSTER or EGG),
  `attack_cooldown_ticks`, `kills`, `theft_gold`, `fetching_key`, and
  `lock_attempts`. Endless heroes also carry `endless_depth` and a rising
  `level` for display/statline, while `reward_level()` caps bounty, theft, and
  Souls at 20. `elite` marks the L16-19 +detect variants. `is_cleric()`
  drives the Â§10 heal swap, and `apply_heal(amount)` returns the HP actually
  restored (capped at `max_hp`, zero for downed heroes).
  `fetching_key` keeps combat returns on
  the `FETCH_KEY` leg; `lock_attempts` counts wizard rolls.
  `HeroState.archetype(id, level)` builds any of the six Â§10 rows and applies
  the HP/ATK scalar plus the flagged L1â€“10 **Ã—0.90** trim (`early_weaken_for()`;
  Turtle Knight exempt, and `archetype(..., apply_weaken = false)` skips it);
  Turtle Knight (`h6`) adds a **10-weight** tank draw from
  L12+ (endless inherits the gate), with flagged 80 HP / 5 ATK / 1.0 s interval /
  2.4 speed / 5% detect, `avoid` pathing, and locked 65% base armor.
  `HeroState.boss()` swaps the scalar for the level-table
  multipliers, then applies the tier and a global **+30% HP / +15% ATK** boss
  buff (`BOSS_HP_BUFF` / `BOSS_ATTACK_BUFF`, flagged tuning). Endless heroes
  are built at the L20 baseline and pass through
  `HeroState.apply_endless_scale()`: HP/ATK multiply by
  `1.11^(level - 20)` and all other stats stay fixed. `HeroState.peasant(level)`
  stays the small test helper.
  `MonsterState.item_id` carries the equipped item (M4: `hero_bait` reroutes,
  `whetstone`/`quickening_charm`/`vitality_totem` and their `master_*` copies
  buff the holder).
- `WaveSpawner`: L1-L5 stay scripted onboarding/boss waves. L6-L20 draw the
  non-boss slots from the Â§10 rarity table with `run_seed + level`, using the Â§10
  party sizes and fixed bosses at 10/15/20. Turtle Knight's 10 eligible weight
  begins at L12, and endless inherits that gate. L16-L19 roll a seeded 25%
  elite variant on each non-boss draw (+10 detect, "Elite" name prefix; flagged).
  `spawn_endless(level, run_seed)` fields six seeded non-boss heroes from the
  same rarity table at L21+, with no bosses or elites and the compounding
  `1.11^(level - 20)` HP/ATK multiplier. The target still moves the table into
  `data/waves.json`.
- `MonsterDef` / `MonsterState` (M2): the immutable roster row and the placed
  instance (`instance_id`, `def_id`, `hp`, `room_id`, `attack_cooldown_ticks`,
  `state`, `splits_when_alone`, `single_ult`, `draws_heroes`, `ranged`).
  `ranged` is true on **Satan**, **Magician**, and **Seer** (`data/monsters.json`),
  so those rows hit any target in their room (including before the room-centre
  fight begins) while every other row is melee. A
  raid-start pass stamps each settled non-roamer's `position_px` from the shared
  `CombatLayout` token row so melee range checks and `UnitView` draw the same
  bodies. `data/monsters.json`
  ships **16 rows spanning 10â€“2500g** (`goblin` 10, `slime` 25, `bat` 40,
  `spider` 67, `skeleton` 100, `magician` 120, `zombie`/Frank 170, `mimic` 190,
  `ghost` 200, `shaman` 265, `imp` 300, `seer` 380, `goblin_chief` 400,
  `golem` 600, `dragon_whelp` 1818 egg-only at 1000g per egg, `blue_dragon`
  2500 Souls-gated direct stock). Base `armor`
  (integer **percent**, 0â€“100) and `pierce` (bool) default 0/false on every
  current row and are copied onto instances with `base_armor` / `base_pierce`
  so an opt-in module can restore them. The Mimic's roster
  row sets `draws_heroes`, so `MonsterState.is_baited()` is true without an item
  and `Pathfinder` gives its room the normal +0.2 lure weight. The roster's
  `regen` (HP/s) is applied once per second by
  `MonsterState.apply_regen_second()`; thousandths carry between
  seconds so 0.5 HP/s heals 1 HP every two seconds, and healing caps at
  `max_hp`. Monsters are stationary except **roamers â€” Bats and Ghosts**: a
  roamer carries `roams_between_rooms`, `home_room_id`, `speed_tiles`,
  `position_px`, `roam_target_room`, `roam_last_room`, and `roam_pause_ticks`.
  Placed instances stay in the room and `restore()` to full HP at the next build
  phase, downed or wounded.
  `BuildSystem.split_slimes()` runs at RESULTSâ†’BUILD **after**
  `return_roamers()` and **before** the full-HP `restore()`, adding one free slime to a room
  that held exactly one living slime.
- `EggDef` / `EggState` (M5): the immutable egg-pool row (`id` =
  `<monster>_egg`, `monster_id`, `price`, `incubation_raids`, `hatch_hp`; no
  `min_level` gate, `is_offered_at()` always passes; `display_name` is
  `<Monster> Egg`, with `Red Dragon Egg` for `dragon_whelp` and `Frank Egg` for
  `zombie`) and the placed instance (`instance_id`, `def`, `room_id`,
  `raids_left`, `hp`, `max_hp`). `hatch_hp = max(5, roundi(0.5 * base HP))`; an
  egg is a targetable defender with an HP bar. `RaidSim._fight()` routes egg hits
  through `damage_calc`, erases a destroyed egg from `room.eggs` immediately,
  emits `egg_destroyed(egg_id, room_id)`, and adds no bounty, hero `kills`, or
  `run.monsters_spawned` credit. `BuildSystem.advance_eggs()` runs at
  RESULTSâ†’BUILD **after** `split_slimes()` and **before** the full-HP `restore()`: each
  surviving egg counts one completed raid; a ready egg leaves its room and its
  hatch joins `BuildSystem.reserve`. Destroyed, unhatched, and lost-run eggs
  never hatch. Eggs do not change A* priority or charge the ultimate (flagged).
- `RaidSim` (M2): `graph`, `run`, `loot`, `heroes`, `ultimate`, `tick`,
  `spawn_delay_ticks` / `spawn_hold_ticks` (regular boss waves hold the party in
  `SPAWN` at the Entrance for 180 ticks so boss music can establish itself; only
  the fixed tick advances during the hold), `theft_total`, `escaped_total`, `kills`, `monsters_downed_total`,
  `eggs_destroyed_total`, `monster_regen_total`, `monster_heal_total`,
  `hero_heal_total`,
  `lock_blocks_total`, `lock_picks_total`, `keys_fetched_total`, `input_log`,
  `last_ultimate`, and `summary()`; emits `raid_finished(summary)` once when every
  hero is `EXIT` or `DOWNED`. On a cleric's attack tick, `cleric_heal_targets()`
  finds living non-clerics sharing its room and `_apply_cleric_heal()` gives
  each its ATK in HP instead of hitting a defender; no attack arc or kill fires,
  and `hero_healed` reports only HP actually restored. The shaman mirrors this on
  the monster side: `shaman_heal_targets()` finds living non-shamans sharing its
  room and `_apply_shaman_heal()` gives each its ATK in HP instead of attacking;
  `monster_healed` reports only HP actually restored. Melee attacks require the
  attacker to be within `MELEE_RANGE_PX` (**32px**) of its target and spend a
  tick stepping toward it until in range; **Satan**, **Magician**, **Seer**, and
  the **Wizard** are ranged and hit any target in their room, including before
  the
  room-centre fight begins: a ranged attacker fires as soon as the two tokens
  share the room, including while a hero is still advancing from the doorway to
  its centre, emitting the
  VFX-only `ranged_attacked` fact with their style id. The lock counters and
  block/pick/key signals join in M6; the pick RNG is seeded from `run_seed`.
  `summary()` reports `eggs_destroyed`, `monster_heal`, and `hero_heal`, and
  `GameState` forwards `egg_destroyed` to `EventBus`.

Monster refunds use the roster price, not upgraded stats: `sell_refund()` is
`max(1, floor(cost * 0.5))` (25g â†’ 12g, 90g â†’ 45g), and an equipped monster
adds `max(1, floor(item_price * 0.5))` from `BuildSystem.monster_sell_refund()`
(or refunds just that item half via `unequip_item()`). Eggs are refused. Trap
refunds mirror it from `TrapDef.cost`, filled by
`DataDB` (`max(1, floor(base_cost * 0.5))`; 25g â†’ 12g, 35g â†’ 17g, 90g â†’ 45g,
75g â†’ 37g).
Every trap is permanent and cooldown-gated, so no uses or re-arm fees exist.
Corridor refunds use the economy `corridor` price
(15g â†’ 7g). A sale emits `purchase_refunded(kind, room_id, amount)` and
`monster_sold(monster_id, room_id, refund)`, `trap_sold(room_id, refund)`, or
`corridor_sold(room_a, room_b, refund)` through `BuildSystem` â†’ `GameState` â†’
`EventBus`. Corridor sales are validated first: the one locked door is refused
by `sell_corridor()`/`RoomValidator.corridor_sale_error()`, and the removal must
leave the Hoard (and, under a lock, the Key Room) reachable. The locked
corridor's forged button instead dispatches to `sell_lock()`: it refunds the
full 60g pair (`lock_sell_refund`), clears the lock and Key Room marker, keeps
the corridor built, emits `purchase_refunded(KIND_LOCK, lock_edge.x, refund)`,
and the controller auto-arms LOCK + KEY so a new pair can be placed.

### 5.3 Validation at boot

`validate_data.gd` checks: every referenced id exists, role coverage (â‰¥1 tank,
glass cannon, healer per side), price/stat fields present, wave references
valid, and every `schema_version` matches. `data/eggs.json` is a fixed four-row
pool (`bat` 1 raid, `skeleton` 1, `zombie`/Frank 2, `dragon_whelp`/Red Dragon 2):
egg rows name a roster monster (no duplicates) and incubate 1â€“2 raids; egg prices
are derived from the roster at `economy.egg_price_percent` (55% now, rounded,
1g floor). Fail fast with the file + key.

---

## 6. Build system

`BuildSystem` is the only writer of graph/room state during `BUILD`.

API (M0 ships `buy_corridor`; M2 adds `place_monster`; M4 adds traps/items;
M5 adds eggs/reserve; M6 adds `buy_lock` and `sell_lock`). All return `bool`: player-facing
failures set `last_error` for the HUD, while missing data is a `push_error`
(a bug, not a player answer).

```
buy_corridor(room_a, room_b) -> bool # buys that gap; opens a sealed endpoint or adds a shortcut
sell_corridor(room_a, room_b) -> bool # BUILD-only; 50% refund; refuses the lock edge / a cut Hoard or Key Room path
can_sell_corridor(room_a, room_b) -> String
corridor_sell_refund() -> int        # 15g corridor -> 7g (1g floor)
can_buy_lock(room_a, room_b, key_room_id = -1, report_data_errors = false) -> String
buy_lock(room_a, room_b, key_room_id = -1) -> bool # 60g pair; explicit player key room, fallback only for headless/tools
lock_sell_refund(report_data_errors = false) -> int # 100% of the 60g pair
can_sell_lock(report_data_errors = false) -> String
sell_lock() -> bool                  # BUILD-only; clears lock/key, keeps corridor, emits purchase_refunded(KIND_LOCK)
place_monster(room_id, def_id, item_id = -1) -> bool
place_trap(room_id, trap_id) -> bool
buy_item(monster_id, item_id) -> bool
place_egg(room_id, egg_def_id) -> bool    # no level gate; repeatable; no deterministic offer
place_reserve(monster_id, room_id) -> bool  # free; slot cap / trap XOR only
advance_eggs() -> Array[Dictionary] # RESULTS->BUILD; surviving hatches (name, room_id, monster ids)
incubating_count() -> int
find_reserve(monster_id) -> MonsterState
sell_monster(monster_id) -> bool   # BUILD-only; 50% roster price + 50% equipped item price, 1g floor; eggs refused
sell_trap(room_id) -> bool         # BUILD-only; 50% base trap price; room id is identity
return_roamers() -> void           # roaming Bats and Ghosts go home at RESULTS->BUILD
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
on the entrance side. The validator enforces: room content XOR, â‰¤4 monster
slots (monsters + eggs) in every room â€” the Key Room included, since the key is
a free marker â€” board â‰¤12 rooms, Hoard reachable, Key Room reachable without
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
Changing the order is a design change, not a refactor. **M2â€“M6 implement this
order.** When a hero is about to cross the locked corridor, the hero step
resolves the lock first: a non-boss wizard rolls the seeded 25% pick; a success
opens the door for the raid, otherwise the hero switches to `FETCH_KEY`, and A*
re-routes to the Key Room with the locked edge blocked. Ultimate
activation/tap calls are applied immediately between ticks (not queued) and are
logged with their tick for replay. The moving monsters are **Bats and Ghosts**:
a roamer picks a random corridor-linked unlocked room after a pause, flies there
at `speed_tiles`, is untargetable in flight, and fights once settled. Before
takeoff it skips a corridor carrying a hero; while in flight it aborts back to
its source room if a hero enters that corridor, so the fight resolves in a room
instead of passing mid-corridor. Its RNG is seeded from `DungeonRun.run_seed`,
so a replay takes the same path.

### 7.2 Hero FSM

`SPAWN â†’ ADVANCE â†’ (FIGHT | FLEE) â†’ FETCH_KEY? â†’ ADVANCE â†’ LOOT â†’ EXIT`,
with `DOWNED` as terminal. `FETCH_KEY` exists when the hero hit a closed lock
and did not pick it â€” every non-wizard, plus a wizard whose 25% roll failed.
The backtrack route avoids the locked edge; after the key opens the door
party-wide, other `FETCH_KEY` heroes resume `ADVANCE` only once settled at a
room centre â€” a mid-corridor ally finishes its current leg first so it never
cuts diagonally across the grid â€” and a late arrival at the Key Room resumes
without counting a second key run. A picked or keyed door
stays open for the rest of the raid and re-locks at the next one. `LOOT`
subtracts `5g Ã— level` from the Hoard, then queues `EXIT` (instant teleport out
â€” no return gauntlet). M1 implemented `SPAWN â†’ ADVANCE â†’ LOOT/EXIT`; **M2 adds
`FIGHT`** (a hero stops on entering a room with a living monster) and `DOWNED`;
M6 adds the lock leg. A settled hero re-checks its room each tick, so it also
engages a roaming Bat or Ghost that lands there mid-raid.

### 7.3 Pathfinding

A* over the room graph using corridor edges. Inside a room, simple steering to
the exit/interactable. Entering a room costs `1 - priority`, with priorities
stored in tenths: monster **0.0**, avoid-monster **-0.4** (Dwarf/Turtle Knight),
nothing **-0.1**, trap **-0.1**, baited monster **+0.2** (hero-bait item or
innate Mimic lure), seek-monster **+1.0** (Fighter). A guard is mildly attractive
for baseline heroes, so plain monster builds engage; `avoid` heroes still dodge
and `seek` enters free. A living baited monster overrides the guard row, so the
lure is the routing signal; lower
total cost wins, ties go to the lowest
room id, and the route is chosen at raid start. Traps share the empty-room
graph weight because a detected trap adds a local avoidance offset **within the
same room** - it never reroutes the graph. M6 adds an optional `blocked_edge`
argument: the key run passes the locked edge, so the backtrack cannot tunnel
through the door. Roamers may cross corridor cells; nothing is ever placed there.
M1 ships the room-level A* (`pathfinder.gd`) with deterministic lowest-id
tie-breaks; M4 adds the in-room trap avoidance. Roaming Bats and Ghosts move by
a seeded random hop between corridor-linked unlocked rooms (avoiding an
immediate backtrack when another option exists); a roamer is untargetable in
flight, holds/aborts a hop when a hero shares that corridor so it fights in its
room, and returns to its lair at RESULTSâ†’BUILD.

**Per-archetype strategies (Â§10):** `HeroState.ARCHETYPES` carries a `path` row
(`avoid` / `seek` / `random` / `follow`) copied to `HeroState.path_strategy`.
`Pathfinder.find_path()` takes an optional strategy: `seek` gives monster rooms
priority **+1** (free entry), so fighters charge guards; the default `avoid`
keeps the empty/trapped-hall weights used by **Dwarf and Turtle Knight**
(Dwarf's 75% detect vs Turtle Knight's 5%). `Pathfinder.find_random_path()` takes the
raid's seeded `_path_rng` and random-walks corridor-linked rooms that can still
reach the goal, capped at the shortest route **+4 rooms**, then finishes on the
direct path â€” the wizard's route. `RaidSim.start()` routes non-followers first
and has each cleric copy the first party member's route (a lone cleric rolls the
random route). Key-run and post-unlock reroutes reuse the hero's strategy; a
follower falls back to `avoid` because its leader may be elsewhere. Bosses
inherit the archetype strategy.

### 7.4 Run end, win, and Souls

`spawned_count` is captured at wave spawn. Any completed regular L20 raid is
`win` â€” final boss downed **or** escaped â€” and `GameState._run_end_reason()`
checks that win **before** `gold <= 0`, so VICTORY always offers NEW RUN and
ENDLESS MODE even if the last raid drains the Hoard. The win check is explicitly
gated on `not run.endless`: endless waves have no fixed boss and still lose only
on an empty Hoard. The level-3+ **breach loss** is currently disabled by
directive â€” the `escaped * 2 > spawned` check stays commented in
`GameState._run_end_reason()`; exactly 50% was never a majority and kills never
changed the denominator.

Every run end awards **Souls** into `DungeonRun.souls` by a flat payout: **21 on
a win**, **level âˆ’ 1 on any loss** (floored at 0). `RunScoring.souls_award()`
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

The Souls spend layer is options-only. `data/souls.json` loads five first-pass
rows into `SoulUnlockDef` (`Boulder` 8 Souls, `Gas Vent` 10, `Seer` 20, `Mimic`
18, `Blue Dragon` 21; rows/costs flagged). Cards write the cost as `N SOULS`, never `NS`. `GameState.soul_vault` is a session-wide `SoulVault`
that survives `new_run()`; `GameState.buy_soul_unlock()` spends `run.souls` in
BUILD and records the option, with no gold or statline changes. The debit happens
only after the vault accepts the exact option, and a missing/stale vault fails
closed without spending Souls.
`BuildSystem` gates only direct monster/trap placement when the row is locked â€”
Buy Egg is never gated, and egg hatches can still deploy their monster â€” and
`hud.gd` keeps gated stock in its normal Monsters/Traps tab with the Souls unlock
price in purple. A gated row's first click emits `soul_unlock_pressed(gate_id)`;
after `GameState.buy_soul_unlock()` succeeds the same row emits the ordinary
stock signal, so the second click arms the gold buy and the following room/monster
click spends gold through `BuildSystem` (flagged interpretation). The separate
UNLOCKS drawer, toggled by `hud.unlock_layer_button`, holds the vault cards, an
UNLOCKS header, and a `SEED Â· <n>` COPY card with the last-run outcome. It is
view-only and never competes with the three stock tabs. The top-left Souls plate,
run-end award, vault purchases and Souls-gated stock are unchanged.

### 7.5 Rhythm ultimate

The eligible room/monster is chosen when the room charges (highest ATK, ties by
cost, then placement id). The first hero entry into a room with a living monster
opens a **4 s ready window**; activation first holds the ring at zero fill for a
**0.5 s lead-in** (`CIRCLE_LEAD_TICKS = 15`, taps ignored so the bands read), then
starts a seeded **20â€“30 tick (0.67â€“1 s) circle** (flagged floor so every band is
reachable). `circle_progress()` subtracts the lead-in, so the ring reads empty
until the sweep begins and the timeout uses `meter_tick + lead + circle_ticks`.
The first tap locks a circle band â€” early x1 / steady x1.5 / strong x2 / peak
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
above the carrier anchor (viewport-centre y, carrier token x) for ~1 s, so the
first multiplier reads independently
before the final bar verdict. The later `spawn_verdict(band, circle_multiplier, world_x)`
uses the same carrier anchor and puts the total multiplier in the one large
medieval stamp; no extra small caption is drawn. Presentation only â€” no sim state
is read or changed.
That tap opens a **0.6 s parked preview** â€” the marker waits at the start and
only pulses (further taps ignored) â€” then a **1 s sweep** centred at 0.5 s; the
second tap picks the bar band: perfect 175% / good 115% /
baseline 100%, with window widths from the monster's price tier
(chaff/mid/elite); the chaff perfect sweet spot is halved to **200 ms**
(`PERFECT_WINDOW_MS.chaff`), good band unchanged. Damage is
`round(ATK Ã— 3 Ã— circle Ã— band)`. The activation,
circle tap (or too-late timeout), and bar tap are appended to `input_log` as
`{type, tick, room_id, ...}` rows; an expired ready window or sweep appends a
miss event. Replays feed the same log back in. Eggs do not charge the ultimate â€”
only a living monster does (flagged).

`MonsterDef.single_ult` (copied to `MonsterState`, default false) marks **weak
ults**: Slime/Bat/Goblin/Skeleton/Spider are true, so `RhythmUltimate.activate()` moves them
straight to `PREVIEW` (no RNG roll, `circle_ticks() == 0`, no `circle` log row)
while every monster still gets the same bar bands. `uses_circle(room_id)` is the
view's read-only guard (unknown rooms default true) and the bar log row carries
`single_ult`. `RaidView` draws the circle as a fully opaque band-coloured track
(`CIRCLE_FILL_ALPHA` / `CIRCLE_TRACK_ALPHA` = 1.0) whose arc thickens/bulges
into an oversized peak bracket; both labels use opaque text with a hard 2px
font shadow and no backing rectangle. The pure `circle_fill_alpha()` (constant
1.0) / `circle_fill_width()` / `circle_draw_radius()` helpers keep that math testable
without stepping the sim.

**First ULT practice rep (flagged tuning):** `RhythmUltimate` takes an optional
`first_ult_assist` flag. `RaidSim` passes `not DungeonRun.ult_assist_used` (set by
`GameState.start_raid()`), and the first successful `activate()` spends the rep:
the seeded circle roll is scaled by `ASSIST_CIRCLE_SCALE` (1.5, so 20â€“30 ticks
becomes 30â€“45) and the entry's `good_half` grows by `ASSIST_GOOD_BONUS_TICKS`
(4, clamped to `METER_CENTER_TICKS`). `RaidSim.activate_ultimate()` then sets
`run.ult_assist_used`, so no later room or resumed run grants a second rep. The
perfect window, band multipliers, and damage are untouched, and the bar view
already draws from the entry's `good_half`, so the orange band matches the
payout. Direct `RhythmUltimate` / `RaidSim` constructions default the flag off
for deterministic tests; only `GameState`-started raids inherit it. The
controller labels the ready/activation status **PRACTICE ULT** and the ULT
tutorial card names the wider first window.

### 7.6 Shipped run loop (M2â€“M9)

`GameState.start_raid()` runs `RoomValidator.board_errors`, builds the level
wave from `WaveSpawner` (L1 = two peasants through L5 = peasant boss + two
fighters, then seeded L6â€“20 draws with L16â€“19 elites), and steps `RaidSim` from
`dungeon_controller._process` at 30 Hz. A regular boss wave starts held: the
party waits in `HeroState.State.SPAWN` at the Entrance for 180 ticks (6 s) while
only the fixed tick advances, so boss music establishes itself before movement;
the intro stays at 1x even when fast-forward is on, so its six seconds are real
time. Endless runs use
`WaveSpawner.spawn_endless()` instead: six seeded non-boss heroes at L21+ with
compounding Ã—1.11 HP/ATK and L20-capped rewards. `HeroState.scale_for()` layers the
flagged late tier multiplier on the base `+8%`/level HP/ATK scalar (bosses take
it after their table multipliers, then the global Ã—1.30 HP / Ã—1.15 ATK boss
buff), and `HeroState.early_weaken_for()` applies the
flat L1â€“10 Ã—0.90 trim (Turtle Knight exempt). `LootSystem` reads `theft_per_hero_level`,
`bounty_per_hero_level`, `bounty_reduced_from_level`, and
`late_bounty_per_hero_level` from `economy.json`; a hero that survives the route
loots and exits on the arrival tick, and a downed hero pays its bounty into the
same pile. Both payouts read `hero.reward_level()`, so endless stats rise without
larger rewards. RESULTSâ†’BUILD calls `DungeonRun.advance_level()` (capped at 20
for regular runs, uncapped in endless) behind the fade and returns straight to
placement at the new level. `RaidSim` resolves
monster and egg fights (heroes first) and the rhythm ultimate; `RoomValidator` enforces the
room-content XOR/cap. `raid_ended` carries `{tick, heroes, spawned, escaped,
downed, theft, bounty, monsters_downed, ultimates, perfects,
ultimate_misses, lock_blocks, lock_picks, keys_fetched, modules}`. `GameState._run_end_reason()`
checks the end rules once the raid finishes: a completed regular L20 raid is
`win` first (boss downed or escaped), then `gold <= 0` is `hoard_empty` at any
level; the level-3+ breach check is currently commented out. `RunScoring.souls_award()` (called by
`GameState._award_souls()` with a 20-capped level) adds the Â§7.4 flat payout to
`DungeonRun.souls`, `new_run()` carries it
forward, and `last_souls_award` feeds
the HUD copy. A run end sets `end_reason`, enters `RUN_END`, and emits
`run_ended`; VICTORY may instead call `GameState.continue_endless()` to return to
BUILD at L21 without paying another award. Traps and items are live (M4). M6 adds the one lock pair: the
purchase validates the corridor, the Key Room, and the budget in `BuildSystem`;
`RaidSim` re-locks the door at `start()`, resolves a non-boss wizard's seeded 25%
pick on the door step, and routes everyone else to the Key Room with the locked
edge blocked before resuming the inbound gauntlet.

### 7.7 Combat fields and modules (M9, armor_pierce on by default)

Base `armor` / `pierce` are part of the model, not a module:
`MonsterDef` / `MonsterState` and `HeroState` carry both, and `TrapState` carries
`pierce` (with `base_armor` / `base_pierce` restore copies on the raid states).
Defaults are `0` / `false` except the four base monster piercers
(`goblin_chief`, `seer`, `dragon_whelp`, `ghost`) and the `spike_pit` /
`skullsplitter` trap rows; `armor` is an integer **percent** clamped to 0â€“100,
`pierce` ignores armor entirely, and a positive hit floors at 1 after rounding.
All damage paths (hero attack, monster attack, trap hit, and rhythm ultimate)
call the same `CombatModules.damage_calc(base, attacker, defender, context)`
hook, so base fields always apply with every module off. Turtle Knight's **65**
is a base hero row. The 11 non-piercing monsters have +1 ATK from the armor
tuning pass.

`CombatModules` is a plain `RefCounted` owned by `GameState` and passed into each
`RaidSim`. It resolves `combat.modules.<id>` (plus `combat/modules/<id>` and
`combat/modules.<id>` aliases), accepts explicit per-run flags through
`GameState.new_run(seed, flags)`, and exposes `set_combat_module()` between
raids. `project.godot` pins `combat.modules/armor_pierce=true`, so the shipped
run starts with it on; explicit per-run flags still win, and
`CombatModules.new({}, false)` remains module-free for isolated tests. `DataDB`
validates every file under `data/combat/` at boot even when a module is disabled.

`RaidSim.start()` restores each raid instance's `base_*` fields, then asks
enabled modules to layer **optional overrides** onto those instances:
`MonsterState.armor/pierce`, `HeroState.armor/pierce`, and `TrapState.pierce`.
Base `MonsterDef`/`TrapDef` JSON rows and `HeroState.ARCHETYPES` are never
mutated. The first shipped module, `armor_pierce`, is **on by default** and uses
confirmed **percent-point** overrides from `data/combat/armor_pierce.json`:
Golem 4 / Mimic 3 / Frank (`zombie`) 0 monster armor, Fighter 25 / Cleric 2 / Dwarf 25
hero armor, and pierce on Wizard, Golem, Spike Pit, and Skullsplitter. Spike Pit
and Skullsplitter also carry base trap pierce, so their bursts ignore armor even
with the module off. `raid_ended.summary` includes the active module flags for
harness/replay diagnostics.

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

- **Debug-only disk profile (not a full save).** `GameState.save_path` defaults
  to `user://souls_debug.json`. `save_profile()` writes
  `{version, souls, vault, stats}` after each completed raid (RESULTS or RUN_END)
  and after `buy_soul_unlock()`; `stats` is the lifetime sum of the four RESULTS
  ticker values (`downed`, `theft`, `bounty`, `escaped`) plus `raids`, recorded
  once in `_on_raid_finished()`. Boot never calls `load_profile()`: the HUD
  **LOAD** / **CLEAR** debug buttons emit controller signals, with no start screen
  and no save button (both rows stay hidden until the F1 dev toggle). `load_profile()` validates the version, JSON object, vault
  ids, and stat values and fails closed; `clear_profile()` deletes the file and
  zeroes the live profile, and the HUD CLEAR action also erases the real run
  save then starts a fresh game (flagged debug convenience). Tests set a unique
  `save_path`; the balance harness sets it to `""` to disable IO. Souls/vault
  still carry across `new_run()` in memory. This profile is separate from the
  real run save below.
- **Real run save/resume (auto).** `GameState.run_save_path` defaults to
  `user://run_save.json` with `RUN_SAVE_SCHEMA_VERSION = 1`. `save_run()` writes
  the whole live run: seed, level, endless flag, Hoard, Souls, run totals,
  end reason/award, lifetime stats, vault ids, combat-module flags, corridors,
  unlocked rooms, lock/key pair, per-room monsters/eggs/trap (equipped items and
  remaining incubation included), the hatched reserve, and `next_monster_id` /
  `next_egg_id`. `load_run()` validates every row before swapping the live
  `run`/`graph`/`build`, so a malformed save leaves the current board untouched;
  a RESULTS save runs `_prepare_next_build()` + `run.advance_level()` and enters
  BUILD, while a RUN_END save restores the end screen. `_autosave_run()` runs on
  `new_run()`, `finish_results()`, `continue_endless()`, debug jumps, RESULTS/
  RUN_END, `buy_soul_unlock()`, `set_combat_module()`, and every successful
  `BuildSystem` buy/refund (via `_on_build_changed`). `_ready()` calls
  `try_resume_run()` before `new_run()` and sets `resumed_from_save`, which the
  controller uses to skip the welcome tutorial and show a resume status line.
  `_auto_resume_allowed()` (and `_autosave_run()`) skip auto IO when
  `DisplayServer.get_name() == "headless"` or `run_save_path` is empty, so tests
  and the harness stay deterministic; explicit `save_run()` / `load_run()` still
  work. The controller restores the RUN_END Souls award card when the resumed
  save ended the run.
- **Seed card** = `seed + module flags + won/lost` (no prestige count â€” there is
  no Rebirth).
- **Balance harness** (`scripts/tools/balance_harness.gd`, shipped) runs the
  real `GameState`/`RaidSim` loop headless with no dungeon scene loaded:

```
godot --headless --path . --script res://scripts/tools/balance_harness.gd -- \
  --seeds=200 --strategy=balanced --ult=good --out=build/report.json
```

`--seeds=N` runs seeds 1..N; `--strategy` is `balanced`, `monsters`, `traps`,
`half`, `items`, `expensive_items`, `bait_and_key`, or `all` (all seven).
`traps` and `monsters` are pure-stock runs, `half` alternates trap and monster
rooms, `items` fills monsters then equips the cheapest affordable item on each
holder (one item per monster), and `expensive_items` tries the priciest
affordable item first (falling back down the price ladder when gold is short).
`bait_and_key` reserves **150g** before corridor buys, installs the one lock on
corridor 8-11, buys rooms 2 and 5's traps **before** any monster spend so the
key-run gauntlet is never starved, fills the other
rooms from a rotated mixed roster, and baits the room-1 guard. `--ult` is `none`
by default; the flagged `--ult=good` estimate fires one scripted GOOD circle
(steady Ã—1.5) + GOOD bar (Ã—1.15) tap per ready room while combat freezes for
the minigame, without changing shipped ULT rules. Options must follow Godot's
`--` separator. The harness buys a fixed corridor
order until only **65g** remains (**150g** for `bait_and_key`, so the lock does
not starve defenders), places
cheapest ungated stock under the fixed policies, deploys free
reserve monsters, and steps each raid at 30 Hz up to
6000 ticks. It prints per-level win/breach/theft/bounty/gold/ULT rows and writes
a JSON report with per-run rows, aggregates, and violations. Breach is only a
reported metric (the loss stays disabled), no ultimate taps are sent by default,
Souls unlocks start empty for each run, and invariant failures exit non-zero.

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
  pins its forged popups (UNEQUIP + SELL + MOVE, UNEQUIP only when equipped); the pin outranks hovering
  elsewhere until one of those buttons is clicked, another token is clicked, or
  a stock card is selected. The next item-card click buys + equips on it. With
  an item card armed first, `UnitView.item_armed` suppresses SELL/MOVE so
  hovering shows only the forged EQUIP button (which keeps its target when the
  pointer moves onto that button); clicking EQUIP or the token body equips that
  exact monster. A room click still equips the first empty holder. The pick
  clears on equip, phase change, sale, new run, or another stock pick; a
  successful buy also disarms the item card (via `clear_stock_selection()`) so
  the next board click cannot buy a stray copy. `BuildSystem.buy_item()`
  remains the only price/gold/one-item check.
- `HUD` keeps one hover-only `EggDetail` label per roster row and one shared
  tooltip builder, so the fragile/incubation/no-refund copy cannot drift between
  creation and `set_phase()` refreshes. The LOCK + KEY card uses the same pattern
  with `_lock_tooltip()` / `lock_detail_label` and explicit PLACE LOCK / PLACE KEY
  steps. `BuildOverlay.room_tooltip()` and `key_room_tooltip()` drive BUILD room
  warnings; `lock_edge_tooltip()` covers the armed-corridor PLACE LOCK step and
  the placed-door copy. Hidden detail labels are cleared when the sidebar hides.
- Timing meter takes input during the raid and forwards `{room, band, tick}`.
- Accessibility toggles (wider meter window, input-lag compensation,
  colorblind bands) live in settings and are read by `rhythm_ultimate`.

---

## 11. Testing & acceptance

The headless suite is intentionally trimmed to architecture and behavior contracts:
board/slot invariants, phase and results flow, authority boundaries, signal arity,
seed determinism, lock/key, eggs, Souls, endless, combat rules, and build routing.
Presentation-only and frequently tuned values (art, VFX, fonts, copy, exact prices,
exact stats, pixels, animation timings) are covered by VFX_TODOS.md, data
validation, and manual inspection rather than frozen in tests.

| Level | Test |
|-------|------|
| Unit | economy math, refund rules, validator rules, scoring helpers |
| Property | build policies never violate the room/graph invariants |
| Determinism | same seed + input log â†’ identical summary, log, and final state |
| Harness | seed sweep reports per-level win/breach/theft/gold with breach reported only |
| Milestone | the "done when" column in `PLAN.md` Â§14, one acceptance per M |
| M0 (shipped) | `tests/test_m0.gd` (16-room (4x4) board, starting L, corridor unlocks/gating, affordability, no-side-effect refusals) + `tests/test_m0_scene.gd` (scene boot, HUD widgets, gap clicks, new run) |
| M1 (shipped) | `tests/test_m1.gd` (A* tie-break/reachability, wave composition, theft/loot accounting, raid determinism, teleport-out, one `raid_finished`) + `tests/test_m1_scene.gd` (Space start, phase gating, click/Space results hold then fade, no store phase, level advance, reset) |
| M2 (shipped) | `tests/test_m2.gd` (roster/monster model, placement + XOR/cap, priority routing + bait/Mimic lure, trap burst/double/reset, fractional regen, kills, bat roam/lair return, slime split, ULT state machine/input log/seeded replay, first-ULT practice rep) + `tests/test_m2_scene.gd` (data load, direct-stock roster rows, Blue Dragon direct stock/sprite/no egg, three tabs with UNLOCKS drawer and no separate EGGS tab, placement/combat/ULT routing with style/ATK-fed particles and the ring anchored over the charging monster's token, resultsâ†’BUILD split/restore) |
| ULT impact particles (shipped) | `tests/test_ultimate_fx.gd` (pure palette/count recipe: perfect > good > baseline, high/dragon ATK steps, miss emits none, style glyph/tint; scene spawn count + band-coloured labels) |
| Monster art (shipped) | `tests/test_monster_art.gd` (every wired sheet resolves a real texture, its idle strip stays inside the sheet, loops/wraps with per-instance offsets, every `walk`/`attack`/`death` clip resolves its own sheet/frames and holds one-shots, and the Wraithâ†’Seer rename leaves no stale monster/egg/unlock ids) |
| Combat sounds (shipped) | `tests/test_combat_sounds.gd` (egg-only Dragon Whelp attack cue assets resolve as AudioStreams, the controller starts one on a Sound pool player, and a live raid emits `unit_attacked` with `dragon_whelp` through the controller's combat cue) |
| Hero art (shipped) | `tests/test_hero_art.gd` (the peasant/wizard/cleric sheets resolve real textures, each idle strip stays inside its sheet, loops/wraps with per-hero offsets, every `walk`/`attack`/`death` clip resolves its own sheet/frames and holds one-shots, unwired heroes keep the geometric fallback, and heroes are listed only by `HeroArt` â€” not `MonsterArt`) |
| Art clips (shipped) | `tests/test_art_clips.gd` (UnitView/RaidView pick idle/walk/attack/death from read-only raid state, walk is RAID-only, downed bodies take the death clip, attack clips expire after their frames, and clip-less rows keep idle) |
| Roamer collision (shipped) | `tests/test_bat_roam_collision.gd` (bat fixture for the shared Bat/Ghost rule: settled roamer holds for a hero in its corridor; in-flight roamer aborts home and waits; no corridor pass-by) |
| Hero strategies (shipped) | `tests/test_hero_strategy.gd` (archetypeâ†’strategy mapping including Turtle Knight's `avoid`, boss inheritance, seek/avoid weights, seeded random walk bounds, cleric follow/fallback, valid routes with blocked edges) |
| Cleric heal (shipped) | `tests/test_cleric_heal.gd` (cleric heals living non-clerics for current ATK on its attack tick, capped and reported; no cleric-to-cleric/cross-room heal; cooldown still spent; lone cleric attacks) + `tests/test_signal_contract.gd` (`hero_healed` arity) |
| Shaman heal (shipped) | `tests/test_shaman_heal.gd` (shaman heals living non-shamans for ATK on its attack tick, capped and reported; no shaman-to-shaman/cross-room heal; cooldown still spent; lone shaman attacks; `MonsterState.apply_heal` guards) |
| Store flow (shipped) | `tests/test_store_scene.gd` (RESULTS click hold â†’ same BUILD board/sidebar, no scene switch or store phase, three stock tabs + closed UNLOCKS drawer and no separate EGGS tab, Buy Monster on Monsters and Buy Egg in the Monsters-tab egg section between direct stock and UNLOCKABLE, placement spending, direct START NEXT WAVE) |
| Souls UI (shipped) | `tests/test_hud_contract.gd` (drawer API, three tabs, nested egg-section/list nodes and discount banners), `tests/test_souls_scene.gd` and `tests/test_store_scene.gd` (gated rows stay in their normal tab, first click spends Souls, second click arms gold), `tests/test_m5_scene.gd` (Buy Egg never Souls-gated) |
| Sell flow (shipped) | `tests/test_sell_scene.gd` (BUILD-only SELL affordance on monster/trap/corridor hover, pinning that survives hovering elsewhere, UNEQUIP for 50% item refund and combined SELL for 50% monster + 50% item refund via `BuildSystem` with signal identity, disabled cut-edge, active locked-door `SELL LOCK 60g` at 100% refund + auto-arm LOCK + KEY, eggs refused, RAID no-mutation) |
| EQUIP hint (shipped) | `tests/test_equip_hint_scene.gd` (armed item suppresses SELL/MOVE and shows only EQUIP on the hovered monster, hint survives hovering its own button, clicking buys/equips the exact token; pinned popups survive hovering elsewhere and clear on a stock pick; held item refuses; phase/other-stock scoped; hint itself reads no rules) |
| Forged popup layer (shipped) | `tests/test_forged_popup_layer.gd` (UnitView owns an absolute-z ForgedPopups child above BuildOverlay's absolute-z RoomLabels layer and RaidView, so PLACE HERE never hides behind room name/open labels) |
| Trap detection cue (shipped) | `tests/test_trap_detect_fx_scene.gd` (hero-detected trap draws a blue pulsing room border in BuildOverlay, a cyan eye badge + ring in UnitView, and a transient cyan SPOTTED callout in VfxLayer; pulse math and anchors are pure and raid-only, `end_raid()` clears the reveal, no gold/corridor/sim mutation) |
| Move monster (shipped) | `tests/test_move_monster_scene.gd` (forged MOVE button beside SELL, armed monster drawn disabled, CANCEL flips, invalid rooms stay armed, free move preserves id/item/stats and emits `monster_moved`, roamer home/roam reset, stock pick and leaving BUILD clear it, no-destination greyed state) |
| Trap permanence / Silent Maw (shipped) | `tests/test_m2.gd` (no uses counters, cooldown/re-arm), `tests/test_sell_scene.gd` (refund authority), `tests/test_store_scene.gd` (permanent cards), `tests/test_silent_maw.gd` (two-per-dungeon cap, undetectable, max-HP burst, cooldown/re-arm), `tests/test_souls.gd` / `tests/test_souls_scene.gd` (vault-gated trap) |
| Item equip flow (shipped) | `tests/test_item_equip_scene.gd` (both click orders buy + equip on the exact monster, one-item limit, card disarms on successful buy, room-click fallback, selection cleared by phase/new run) |
| Sim holds (shipped) | `tests/test_sim_hold.gd` (visible tutorial freezes the whole raid; ULT hold advances only its own clock; `RaidSim.step()` unchanged) |
| Boss intro hold (shipped) | `tests/test_boss_spawn_delay.gd` (L5/10/15/20 hold 180 ticks in `SPAWN`, only the fixed tick advances, release then movement; regular and endless waves never hold; `WaveSpawner.is_boss_level()` list) + `tests/test_m7_scene.gd` (the L20 raid starts held with boss music selected, and one 3x frame still advances a single tick) |
| Ranged/melee (shipped) | `tests/test_ranged_melee.gd` (Imp/Magician/Seer/Wizard hit across the room, including doorway shots fired while walking to the room centre before the room entry/FIGHT; melee attackers outside `MELEE_RANGE_PX` step toward the target and spend no pre-FIGHT attack; shared `CombatLayout` positions; ranged emits `ranged_attacked` with style id, melee emits none) + `tests/test_signal_contract.gd` (`ranged_attacked` arity/relay) + updated cleric/shaman/m9 fixtures that pin actors into melee range |
| Fast-forward (shipped) | `tests/test_raid_speed.gd` (always-visible 1x/3x toggle, signal/setter wiring, tick multiplier with float slack, ULT exemption, no sim-rule reads) + `tests/test_hud_contract.gd` (`speed_pressed` / `set_speed_multiplier` / `speed_button`) |
| Tutorial copy (shipped) | `tests/test_tutorial_scene.gd` (L11â†’L12 BUILD return shows the one-shot `ARMOR` card with exact copy, dismisses, and does not retrigger) + `tests/test_hoard_tutorial_scene.gd` (the Hoard-is-health card on the first paid BUILD purchase, again on the first danger-band drop, one-shot per run, and re-armed by a fresh run) |
| Hoard coin pile (shipped) | `tests/test_loot_pile.gd` (three prebuilt stacks in the Hoard room, one coin per 10g through 100g then per 100g past that, 30-sprite cap, live gold polling through earn/spend, empty Hoard clears the pile) |
| Hover status console (shipped) | `tests/test_sell_scene.gd` (BUILD monster hover string unchanged) + `tests/test_raid_hover_stats.gd` (RAID guards report current/max HP, heroes add `Name Ln` ATK/HP/reload/speed/detect with optional armor/pierce/ranged, per-frame refresh keeps damage live, the hover line outranks raid event messages, overlapping hero/defender resolves by nearest anchor, and leaving RAID clears the override) |
| Fullscreen (shipped) | `tests/test_fullscreen_scene.gd` (F11 / Alt+Enter / numpad Enter recognition, physical-key fallback, release/echo ignored, windowedâ†”fullscreen mode math, controller wiring) |
| Endless mode (shipped) | `tests/test_endless_mode.gd` (VICTORY continues the same run/seed/Hoard/Souls with no extra award, six non-boss heroes, seeded waves, capped rewards, empty-Hoard loss) + `tests/test_endless_mode_scene.gd` (victory-only HUD button/signal wiring and same-run continuation) + `tests/test_hud_contract.gd` (`endless_pressed` faÃ§ade) |
| Debug jumps (shipped) | `tests/test_debug_jump_scene.gd` (final/endless HUD jump buttons, signal wiring, level/flag state, board/seed/Souls/vault preserved, live raid and run-end state cleared, no extra award) + `tests/test_hud_contract.gd` (debug signals/nodes) |
| Demo flag (shipped) | `tests/test_demo_mode.gd` (`[demo] enabled` / `demo.enabled` config flag, normal rules off, L5 victory before empty Hoard, 0 Souls on win/loss, ENDLESS MODE hidden and refused) |
| Debug save profile (shipped) | `tests/test_souls_save.gd` (two real raids sum the four RESULTS stats, silent auto-save, Souls/vault persistence, HUD LOAD/CLEAR signal wiring and drawer totals, corrupt/versioned/bad-schema fail-closed, empty path disables IO) + `tests/test_hud_contract.gd` (save signals/setter/nodes) |
| Run save/resume (shipped) | `tests/test_run_save.gd` (headless boot never autosaves, explicit save round-trips seed/gold/Souls/corridors/rooms/monsters/items/eggs/traps/reserve/instance counters/spent ULT rep, unsupported version fails closed without clobbering the live run, RESULTS save resumes on the next BUILD with the level advanced, headless autosave skipped) |
| M3 (shipped) | `tests/test_m3.gd` (bounty/theft rules derived from data, zero-level bounty, Hoard never negative, downed/escape no-bounty, deterministic summary) + `tests/test_m3_scene.gd` (empty-Hoard loss, majority escapes with breach disabled, RUN_END store block, R restart) |
| M5 (shipped) | `tests/test_m5.gd` (four-row egg pool shape/no level gate, HP/destruction, slot sharing/XOR/cap, A* neutrality, incubation/hatch/reserve timing, free deploy, no-credit rules, cleanup ordering) + `tests/test_m5_scene.gd` (Monsters-tab EGGS section description/exact copy, nested position between direct stock and UNLOCKABLE, top-of-tab reserve section/header non-overlap, four Buy Egg cards with yellow discount banners, Souls never gates eggs, smashed eggs, hatch in BUILD returns on the Monsters tab scrolled to the top reserve with the `egg_hatched` card, reserve deploy, loss keeps eggs, R reset) |
| M6 (shipped) | `tests/test_m6.gd` (lock only on built corridors, entrance-side farthest Key Room, content rules, sale guards, 100% lock sell/refund/clear/corridor-retain/re-buy, blocked-edge A*, backtrack/reroute, seeded wizard pick, boss refusal, per-raid re-lock) + `tests/test_m6_scene.gd` (lock card in Traps tab, corridor gating, signal-backed status feed, lock sale via forged button re-arming LOCK + KEY and re-buy relocation, re-lock, R reset) |
| M7 (shipped) | `tests/test_m7.gd` (seeded L6â€“20 draws, repeat/reroll, fixed boss levels/archetypes, elite determinism, Turtle Knight L12+/endless gate and 65% base armor) + `tests/test_m7_scene.gd` (fresh vs. explicit seed, escaped-boss VICTORY, L20 win priority over empty Hoard, VICTORY/no store fade, Souls award/carry via state and signals) |
| Souls spend (shipped) | `tests/test_souls.gd` (vault validation/gating, Souls-only spend, stale-vault refusal, Blue Dragon direct-stock gate) + `tests/test_souls_scene.gd` (drawer seed/outcome card, two-step unlockâ†’gold buy, Buy Egg never gated) |
| M8 harness (shipped) | `tests/test_balance_harness.gd` (CLI parsing, all seven policies including `half`/`items`/`expensive_items`/`bait_and_key`, a full-run smoke plus a funded BUILD phase checking the mixed roster + bait + lock + two traps, default `none` vs `--ult=good`, `all` expansion, report paths, aggregate shape/ULT counts, breach reported only, shared scoring helpers, RESULTSâ†’BUILD advance) |
| M9 modules (shipped) | `tests/test_m9.gd` (module validation without base-table rewrite, base percent armor/chip floor and pierce with every module off, Turtle Knight base armor, shipped default-on config and per-run flags, one damage hook, Fighter/Dwarf 25 and Cleric 2 hero armor, Spike Pit/Skullsplitter trap pierce, +1 ATK data, module overrides and base-field restore) |
| Refactor contracts (shipped) | `tests/test_refactor_goldens.gd` (seed replay golden for summary/input log/final state) + `tests/test_signal_contract.gd` (EventBus names/arities + relay) + `tests/test_hud_contract.gd` (faÃ§ade/signals/nodes/selection mirrors) + `tests/test_build_contract.gd` (controller/HUD/ghost selection mirrors) |
| Build route overlay (shipped) | `tests/test_build_route_overlay.gd` (default-off view-only Hoard/Key guard routes, blocked lock edge, phase-gated labels, no gold/phase/board mutation) |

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
enough â€” no command list to update. One-offs still call Godot directly:

```powershell
& $env:GODOT --headless --path . --script res://scripts/tools/validate_data.gd
& $env:GODOT --headless --path . --script res://scripts/tools/balance_harness.gd -- --seeds=3 --strategy=all --out=build/report.json
```

---

## 12. Build order (maps to `PLAN.md` Â§14)

| M | Code deliverable | Files first touched |
|---|------------------|---------------------|
| 0 | âœ… Board + tilemap + starting L + room unlocks (`tests/test_m0*.gd`) | `game_state`, `data_db`, `build_system`, `dungeon.tscn` |
| 1 | âœ… Graph, A*, loot + teleport out (`tests/test_m1*.gd`) | `dungeon_graph`, `pathfinder`, `loot_system`, `raid_sim` |
| 2 | âœ… Monsters, combat, ultimate, validator (`tests/test_m2*.gd`); wave slice: six archetypes + L1-L5 parties (`tests/test_m1*.gd`) | `monster_def`, `monster_state`, `room_state`, `raid_sim`, `rhythm_ultimate`, `wave_spawner`, `hero_state`, `unit_view` |
| 3 | âœ… Economy, lose curve, bounties (`tests/test_m3*.gd`) | `data/economy.json`, `loot_system`, `game_state`, `raid_sim` |
| 4 | âœ… Traps, items, bait routing | `trap_system`, `trap_def`/`trap_state`, `item_def`, `data/items.json` |
| 5 | âœ… Eggs, incubation, reserve (`tests/test_m5*.gd`) | `eggs` data, `egg_def`, `egg_state`, `build_system`, `hud`, `unit_view` |
| 6 | âœ… Key/lock backtrack + wizard pick (`tests/test_m6*.gd`) | `dungeon_graph`, `room_validator`, `build_system`, `pathfinder`, `hero_state`, `raid_sim`, `hud`, `build_overlay` |
| 7 | âœ… Run loop, bosses, Souls â€” seeded L6-20 waves + elites, Turtle Knight L12+ draw, any completed L20 raid wins before an empty Hoard, Souls award/carry/display, fresh seeds, UNLOCKS drawer/seed card, and two-step gated direct stock shipped (`tests/test_m7*.gd`, `tests/test_souls*.gd`); boss room-breaking shelved | `game_state`, `wave_spawner`, `hero_state`, `dungeon_run`, `run_scoring`, `hud`, `soul_vault`, `souls` data |
| 8 | âœ… Balance harness shipped; Souls row/cost tuning and juice remain flagged | `balance_harness`, `test_balance_harness`, `run_scoring` |
| 9 | âœ… Base percent armor/pierce fields + combat modules: framework + `armor_pierce` shipped on by default (`tests/test_m9.gd`, `tests/test_tutorial_scene.gd`); override values confirmed, other Â§16.2 modules remain unshipped | `combat_modules`, `data/combat/armor_pierce.json`, `data_db`, `game_state`, `raid_sim`, `trap_system`, `monster_def`/`monster_state`, `hero_state`, `trap_state`, `dungeon_controller` |
| 9+ | âœ… Opt-in endless mode from VICTORY: L21+ six-hero seeded waves, compounding Ã—1.11 HP/ATK, L20-capped rewards (`tests/test_endless_mode*.gd`); not Rebirth/prestige | `dungeon_run`, `hero_state`, `wave_spawner`, `game_state`, `raid_sim`, `hud`, `dungeon_controller` |
| 9++ | âœ… Ranged/melee split (Imp/Magician/Seer/Wizard ranged, including doorway shots fired while walking to the room centre before entry/FIGHT; everyone else melee at 32px) with shared `CombatLayout` and `ranged_attacked` projectile VFX (`tests/test_ranged_melee.gd`), plus the always-visible 1x/3x fast-forward toggle (`tests/test_raid_speed.gd`) | `raid_sim`, `combat_layout`, `hero_state`, `monster_def`/`monster_state`, `data/monsters.json`, `event_bus`, `fact_relay`, `dungeon_controller`, `hud`, `raid_fx`, `vfx_layer` |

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
- Keep functions â‰¤ ~40 lines; split by system, never by convenience.
- `.tscn`: unique node names, no inline `script` on anonymous nodes, no
  `@tool`, stable paths for `@onready`.

---

## 14. Decisions and open questions (post-M0)

1. **Monster perma-death** â€” settled by directive: every placed monster
   `restore()`s to full HP at the next build phase, downed or wounded.
   Perma-death remains unshipped; reopening it would change `MonsterState`
   lifetime and the Store sell flow.
2. **Item stacking reading** â€” plan allows *copies across monsters* (max 1 per
   monster), not multiple items on one monster. Confirm before coding the
   item slot UI.
3. **Art direction** â€” scenes are 16px top-down; `CREDITS.md` still mentions
   64px isometric. Confirm before wiring visuals.
4. ~~**Scene file names**~~ â€” settled: one root scene, `dungeon.tscn`; the
   store was merged into its sidebar by directive, and `store.tscn` is gone.
5. ~~**Key Room auto-selection**~~ â€” settled by directive: the key is placed
   like the lock, with the second click of the LOCK + KEY card. The controller
   stages the built corridor, then `RoomValidator.key_room_error()` accepts any
   open, non-fixed room reachable from the Entrance without crossing the door.
   `key_room_for_lock()` remains only as a headless/tool fallback.
6. **Elite tuning** â€” `PLAN.md` only says "elite detect buffs (L16+)". M7 ships
   a seeded **25%** of non-boss draws at L16-19, **+10 percentage points**
   `detect` (capped at 100%), and an "Elite" name prefix. Flagged; the constants
   live in `WaveSpawner`.
7. **L4 seeded draw** â€” Â§6 says the L4 rarity roll can spike, but the seeded
   slice keeps L4 as the fixed fighter + two peasants (the draw starts at L6 by
   directive). Confirm whether L4 should join the seeded pool.
8. **Souls award** â€” settled this pass: **21 on a win**, **level âˆ’ 1 on a loss**
   (floored at 0, so an L1 loss pays nothing). Revisit only with an explicit
   directive; changing it touches `RunScoring.souls_award()` and the win/loss
   award checks in `tests/test_m7_scene.gd` / `tests/test_balance_harness.gd`.
9. **Souls unlock rows and costs** â€” the shipped vault reuses Boulder (8 Souls),
   Gas Vent (10), Seer (20), Mimic (18), and Blue Dragon (21) to exercise the
   options-only loop.
   Flagged for confirmation; edits belong in `data/souls.json` and
   `tests/test_souls.gd`, not in statlines or gold prices.
10. **M9 base fields and first module** â€” "combat modules" was requested without
	naming one. Base `armor`/`pierce` fields now live on monster/hero rows (and
	`pierce` on `TrapState`) and **always apply**: armor is a 0â€“100 integer
	percent with a 1-damage floor, pierce ignores it, and all hits use one
	`damage_calc` hook. Turtle Knight's **65% armor** is a locked base rule; its
	other statline numbers and draw weight are flagged. `armor_pierce` was
	confirmed as the standalone priority-1 module with the clearest acceptance
	case (the module-armored Golem still takes chip damage). Its confirmed
	percent-point overrides in `data/combat/armor_pierce.json` only attach to raid
	instances; no other Â§16.2 module ships in M9. A later tuning directive turned
	the module on by default in `project.godot`, gave Fighter/Dwarf 25 hero armor,
	put base pierce on Spike Pit / Skullsplitter, added +1 ATK to the 11
	non-piercing monsters, and added the L12 BUILD `ARMOR` card. All are confirmed
	except Turtle Knight's other statline numbers and draw weight.
11. **Monster sell refund** â€” the directive set "50%" without a rounding rule.
	The build uses **50% of roster price rounded down with a 1g floor** (25g â†’
	12g, 90g â†’ 45g), adds half the equipped item's base price on SELL (or refunds just that item half via UNEQUIP), refuses eggs, and exposes the action as
	a BUILD-only hover/click SELL button like the raid ULT cue. Traps use the
	same affordance for **50% of their base price** (25g â†’ 12g, 35g â†’ 17g,
	90g â†’ 45g, 75g â†’ 37g), and the key is a free marker that never consumes room
	capacity. Traps are permanent/cooldown-gated rows with no uses or re-arm
	fees; prices are 25/35/90/75g cheap and 320/250g masterwork (confirmed by
	directive).
12. **Egg UX** â€” the directive suggested "maybe expanding a description under
	the egg button if hovered over". The build does exactly that for **Buy Egg**,
	repeats the same copy in the button tooltip after every refresh, and reads
	"room tooltip" as a lightweight BUILD hover warning drawn by `BuildOverlay`
	plus matching help-strip copy. The later egg redesign drops the separate EGGS
	tab: all four fixed rows (`bat`, `skeleton`, `zombie`/Frank, `dragon_whelp`/Red
	Dragon; no `min_level` gate) become Buy Egg cards in an **EGGS** section inside
	the Monsters tab between direct stock and UNLOCKABLE, with the exact
	description `Place in room and keep them safe till they hatch!`, a `BUY EGGS`
	divider, and a bright yellow per-card
	`N% OFF Â· WAS Ng` discount banner derived from `100 -
	egg_price_percent` (currently 45% OFF) and the hatch monster's roster cost.
	The conditional `HATCHED MONSTERS!` reserve is its own section pinned above
	direct stock at the top of the Monsters tab and hidden while empty, with its
	header resting at local y 0 inside that section so the entrance animation
	never overlaps the EGGS heading. The `zombie` monster's display name is Frank.
	No egg rule, price formula,
	or slot changes; the section placement, description copy, and banner styling
	are flagged as interpretation of the directive.
13. **Trap rebalance (confirmed)** â€” trap prices are **25/35/90/75g** for the
	cheap four and **320/250g** for the two masterworks. Both masterworks lose
	`uses_per_raid`/`trap_rearm`: every trap is permanent and cooldown-gated.
	Refunds follow the shared 50% rounded-down 1g-floor rule.
14. **Endless mode (settled)** â€” the VICTORY screen's ENDLESS MODE continues the
	same run at L21 with six seeded non-boss heroes per wave. HP/ATK compound
	Ã—1.11 per level above 20; bounty, theft, and Souls stay at L20 values, and
	entering endless pays no extra award. It is a difficulty continuation, not
	Rebirth or prestige; bosses and elites never appear, and an empty Hoard still
	ends the run.
15. **L20 run end (settled)** â€” **any** completed regular L20 raid wins, final
	boss downed or escaped, and the win is checked **before** an empty Hoard so
	VICTORY always offers NEW RUN and ENDLESS MODE. An escaped boss no longer
	leaves level 20 retryable; endless waves have no fixed boss and lose only on
	an empty Hoard.
16. **Lock sale (interpretation)** â€” the directive asked to sell/relocate the
	locked door in BUILD with a 100% refund and auto-rearm. `sell_lock()` is
	separate from `sell_corridor()` (which still refuses the locked link): the
	locked corridor's forged button stays active and reads `SELL LOCK 60g`,
	refunds the full 60g pair, clears the key marker, keeps the corridor built,
	and auto-arms LOCK + KEY (reserving 60g again immediately; cancelling the
	card returns the full refund). Selling a non-locked corridor still uses the
	50% 1g-floor rule and refuses to strand the Hoard or Key Room.
17. **Monster move (interpretation)** â€” the free relocation of a placed monster
	is BUILD-only: a forged **MOVE** button sits beside SELL on the hovered/pinned
	token; arming it disarms stock picks, draws that monster disabled, and flips
	the button to CANCEL. The next legal room click relocates the same instance
	(id, stats, item, room/home retargeting, roam state cleared) through
	`BuildSystem.move_monster()`; invalid rooms keep it armed.

---

## 15. What this plan deliberately does not do

- No premature ECS, event sourcing, or save-migration framework.
- No unshipped module is enabled in the base game: the other flags stay `false`
  and `armor_pierce` ships on by default with raid-instance overrides only.
  Base `armor`/`pierce` are **not** modules â€” they always apply through the one
  hook. M9 ships the framework plus `armor_pierce`; `status_engine`, `slow`,
  `elements`, and `paralysis` are still unshipped/off.
- No networking, no localization, no analytics.
- No Rebirth/prestige loop; opt-in ENDLESS MODE is the same run continuing at
  L21 with capped rewards, not a reset or a second progression axis.
- No code generation from `PLAN.md`; the YAML block is a summary, not a build
  input.
