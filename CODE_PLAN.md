# REVERSE DUNGEON 2 — Code Plan

> Companion to `PLAN.md`. **`PLAN.md` is the source of truth for design**; this
> file is the implementation map: how the design becomes Godot 4.7 / GDScript.
> Numbers live in `PLAN.md`; this doc names files, systems, data shapes, and
> build order.

Status: **M3 implemented — economy, bounties, run-ending rules, and the merged
in-place store.** The fixed 12-room board starts with the top row + right column
open and connected, further rooms are corridor-gated, and the contained HUD
(`scripts/ui/hud.gd`) plus headless checks exist. M1 adds deterministic A* room
routing, Hoard theft, instant teleport-out, and raid playback. M2 adds the
monster roster, room content caps, stationary combat with roaming bats, the
rhythm ultimate, build-mode monster placement, `UnitView`, the 2.5x
party-follow raid camera, and priority-weighted hero routing. The wave slice
adds all five hero archetypes, L1-L5 scripted parties (plus an L6-20 preview),
bosses at 5/10/15/20, and RESULTS→STORE level advancement. M3 adds the Hoard
economy: linear `10g x hero level` kill bounties paid into the same pile as
theft, an empty-Hoard loss at any level, and a level-3+ strict-majority breach
loss over the spawned wave, both checked at raid end. RESULTS now holds for
1 s, fades for 1 s, and opens the merged store sidebar **in place on the same
board**; there is no Continue button and no scene switch. The right-hand sidebar
carries the Monsters/Traps/Items tabs, the live Hoard, the next level, and a
BACK TO DUNGEON button; store placement spends gold immediately (item purchases
remain M4). The milestones below remain the build order; M4 is next.

---

## 1. Non-negotiables

These come straight from `PLAN.md` and are enforced in code, not in review:

- **Godot 4.7**, GDScript, GL Compatibility renderer.
- **Exactly one real scene:** `dungeon.tscn` owns build, raid, results, and the
  in-place store sidebar. Everything else is a component or overlay. No second
  scene.
- **No player character.** Input is build-mode placement plus the rhythm
  ultimate during a raid.
- **Deterministic 30 Hz sim.** Same seed + same input log ⇒ identical raid.
- **Data-driven.** All content and prices live in `data/*.json`; scripts never
  hard-code a cost, statline, or wave.
- **One validator.** `RoomValidator` owns the room/graph invariants;
  `DataValidator` owns schema correctness. Nothing else re-implements them.
- **Human-editable scenes.** Named nodes, small scripts, no giant embedded
  sub-resources, no logic in `.tscn` files.

---

## 2. Target project tree

**M3 reality:** the one scene stays at the repo root (`dungeon.tscn`, per
§14.4). Only `data/{economy,monsters}.json`, the three
autoloads, `model/{monster_def,monster_state,room_state,dungeon_graph,dungeon_run,hero_state}`,
`systems/{room_validator,build_system,pathfinder,loot_system,rhythm_ultimate,wave_spawner,raid_sim}`,
`ui/{dungeon_controller,hud,build_overlay,unit_view,raid_view}`, and
`tests/test_m0*.gd` … `tests/test_m3*.gd` plus `tests/test_store_scene.gd` exist
so far; the rest below is still target. The `scenes/components/*.tscn` entries
are not built — the contained `hud.gd` covers the results/raid-HUD/meter roles
today, and `results_panel.tscn` may never be needed.

```
res://
├── project.godot
├── PLAN.md / CODE_PLAN.md / AGENTS.md / PROMPT.md
├── dungeon.tscn              # main scene (project.godot main); build + raid + store sidebar
├── data/
│   ├── economy.json          # §6.1 prices
│   ├── monsters.json         # §5 roster + prices
│   ├── heroes.json           # §10 archetypes, names, level scalar
│   ├── traps.json            # §9 cheap traps + masterworks
│   ├── items.json            # §8 items
│   ├── eggs.json             # §7 pool + incubation
│   ├── waves.json            # per-level party composition
│   ├── names.json            # per-class name pools
│   └── combat/               # optional modules, empty by default (§16.2)
├── scenes/components/
│       ├── build_overlay.tscn
│       ├── raid_hud.tscn
│       ├── timing_meter.tscn
│       └── results_panel.tscn
├── scripts/
│   ├── autoload/
│   │   ├── game_state.gd     # run state + phase machine (single writer)
│   │   ├── data_db.gd        # JSON → typed defs, validated once at boot
│   │   ├── rng_service.gd    # seeded streams
│   │   ├── save_service.gd   # save/load + seed cards
│   │   └── event_bus.gd      # cross-system signals
│   ├── model/
│   │   ├── monster_def.gd    # immutable §5 roster row
│   │   ├── monster_state.gd  # placed monster: hp, room, cooldowns
│   │   ├── room_state.gd
│   │   ├── hero_state.gd     # hero instance + combat fields
│   │   ├── dungeon_graph.gd
│   │   └── dungeon_run.gd    # gold/hoard, level, souls, stats, input log
│   ├── systems/
│   │   ├── build_system.gd
│   │   ├── economy.gd        # prices, refunds, buyable depth
│   │   ├── room_validator.gd # the single invariant owner
│   │   ├── raid_sim.gd       # fixed-step tick loop
│   │   ├── pathfinder.gd     # A* over the room graph
│   │   ├── combat_system.gd
│   │   ├── trap_system.gd
│   │   ├── detect_system.gd
│   │   ├── loot_system.gd
│   │   ├── wave_spawner.gd
│   │   ├── rhythm_ultimate.gd
│   │   └── souls.gd
│   ├── ui/
│   │   ├── dungeon_controller.gd
│   │   ├── hud.gd            # contained HUD: panels, tabbed store sidebar, buttons
│   │   ├── build_cursor.gd
│   │   ├── build_overlay.gd
│   │   ├── unit_view.gd
│   │   ├── raid_view.gd
│   │   ├── raid_hud.gd
│   │   └── timing_meter.gd
│   └── tools/
│       ├── data_validator.gd
│       └── balance_harness.gd
└── tests/
	├── test_m0.gd / test_m0_scene.gd
	├── test_m1.gd / test_m1_scene.gd
	├── test_m2.gd / test_m2_scene.gd
	└── test_{invariants,economy,breach,determinism}.gd   # target
```

Keep the five autoloads to five. If a sixth wants to exist, it belongs in
`systems/` as a plain `RefCounted` owned by `GameState`.

---

## 3. Scene trees

### `dungeon.tscn`

As built through M2 (these node names are stable `@onready` paths):

```
Dungeon (Node2D)              ← dungeon_controller.gd
├── TileMapLayerTop (TileMapLayer, z_index=2, y-sorted)
├── TileMapLayer (TileMapLayer)    ← floors (existing art; never hand-edited)
├── Sprite2D                   ← Hoard sprite at (575, 496)
├── BuildOverlay (Node2D, z_index=3)  ← build_overlay.gd
├── UnitView (Node2D, z_index=3)      ← unit_view.gd (placed monsters + HP)
├── RaidView (Node2D, z_index=4)      ← raid_view.gd (heroes, routes, ultimate button/meter)
├── Camera2D                   ← camera_rig.gd: 1.0x full board in BUILD/RESULTS/STORE; 2.5x party-follow in RAID
├── UI (CanvasLayer)
│	└── HUD (Control)              ← hud.gd owns every widget below
│		├── Hoard plate          ← caption + "120g"
│		├── Phase chip           ← BUILD / RAID / RESULTS / STORE
│		├── Sidebar              ← merged store: Monsters/Traps/Items tabs, roster, BACK TO DUNGEON (BUILD + STORE)
│		├── Status strip         ← one short last-event line
│		└── help_label           ← one short contextual hint
└── FadeLayer (CanvasLayer, layer=100)
	└── Fade (ColorRect)           ← black results→store fade + store reveal
```

Later milestones add `Rooms`, `RaidHUD`, and `ResultsPanel`; the tilemap stays
untouched, `BuildOverlay` draws build state (room tints only during BUILD, so
raids read against the raw tilemap), `UnitView` draws monsters, and `RaidView`
draws heroes, the flashing ultimate button, and the timing meter.
`hud.gd` keeps UI layout and copy in one contained script: compact rectangles,
a tabbed **store sidebar** (Monsters/Traps/Items; full roster sorted cheapest
first, starter hotkeys 1/2/3, egg-only card locked), and clickable actions
instead of a long control-sentence bar. The sidebar is the one store UI and
shows in BUILD and STORE; RAID and RESULTS hide it. There is no CONTINUE button.

RESULTS is read-only for 1 s, then the `FadeLayer` covers the board over 1 s.
When the fade reaches full black, `dungeon_controller._open_store()` calls
`GameState.enter_store()` **in place** (no scene switch) and fades back in with
the store sidebar open. `enter_store()` runs the between-raid cleanup in order:
roamer return, slime splits, downed restore, level advance (`RESULTS→STORE`).

`camera_rig.gd` is presentation-only: BUILD/RESULTS/STORE frame the full board
at 1.0x, while RAID zooms to 2.5x (about half the board) and smoothly follows
the centroid of living heroes, clamped to the board. It snaps on phase changes
so tests and the first raid frame are deterministic, and the simulation never
reads camera state.

### Store sidebar (in `hud.gd`)

The merged store replaces the old `store.tscn`; `dungeon_controller` owns the
phase hand-off and `hud.gd` owns the widgets:

```
Sidebar (Panel)
└── Body (VBox)
	├── StoreTabs        ← MONSTERS / TRAPS / ITEMS inline buttons
	├── StoreLevelLabel  ← "NEXT RAID · LEVEL N" (STORE only)
	├── CardScroll        ← Monsters tab: all 12 defs, cheapest-first, egg-only marked
	├── TrapScroll        ← Traps tab: four economy prices + "arrives in M4" note
	├── ItemsScroll       ← Items tab: M4 preview (four item names, no data table yet)
	├── HelpLabel
	└── ActionButton      ← START RAID (BUILD) / BACK TO DUNGEON (STORE)
```

Exactly one stock list is visible at a time. STORE placements call the same
`BuildSystem.place_monster()` path as BUILD, so spending works on the map; trap
and item purchases remain M4. Future target: **Eggs** and **Meta** tabs plus a
confirm bar, with `GameState.leave_store()` still handing control back to BUILD.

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
| `BUILD` | “Start raid” | `RAID` |
| `RAID` | sim reaches end, run survives | `RESULTS` |
| `RAID` | hoard empty, or level 3+ strict majority of the spawned wave escaped | `RUN_END` |
| `RESULTS` | 1 s hold + 1 s fade → store sidebar opens in place (automatic; no Continue button) | `STORE` |
| `STORE` | BACK TO DUNGEON / next level | `BUILD` |
| `RUN_END` | new run | `BUILD` |

Every transition emits `phase_changed(from, to)`. UI disables itself by phase;
systems assert the phase they are allowed to run in. `GameState.enter_store()`
owns the RESULTS→STORE cleanup (roamer return, slime split, restore, level
advance); `leave_store()` only flips STORE→BUILD.

### 4.2 Signal bus (start small)

`EventBus` carries only cross-system facts, never per-tick chatter:

`room_unlocked`, `purchase_made`, `purchase_refunded`,
`hoard_changed`, `wave_spawned`, `hero_downed`, `unit_downed`,
`trap_triggered`, `raid_ended`, `run_ended`, `phase_changed`.

M0 ships the subset it needs (`phase_changed`, `hoard_changed`, `room_unlocked`,
`purchase_made`); M1 adds `wave_spawned` and `raid_ended`; M2 adds
`hero_downed`, `unit_downed`, `ultimate_ready`, and `ultimate_resolved`; M3
adds `run_ended(reason, summary)`. The rest join with their systems.

Per-unit damage numbers are local to `combat_system` / HUD, not bus events.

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

- `DungeonRun`: `run_seed`, `level`, `gold` (the Hoard — one pool), `souls`.
  `phase` lives in `GameState`. Later: `module_flags`, `stats`, `input_log`,
  `rng_state`.
- `DungeonGraph`: `rooms: Dictionary[int, RoomState]`, `corridors:
  Array[Vector2i]` (sorted low/high id pairs). Entrance/Hoard ids are constants
  (`0`, `11`); M0 seeds `STARTING_ROOM_IDS` (0,1,2,5,8,11) and
  `STARTING_CORRIDORS` (the L path 0-1-2-5-8-11). Later: one optional
  `lock_edge`, one `key_room_id`.
- `RoomState`: `id`, `cell`, `rect`, `kind` (NORMAL/ENTRANCE/HOARD),
  `unlocked`. Room slots exist from the start; a corridor only flips
  `unlocked`. M2 contents: `monsters: Array[MonsterState]` (≤4) **or**
  `trap_id` (≤1), never both; `is_key_room` in M6.
- `HeroState`: `id`, `def_id`, `display_name`, `role`, `is_boss`, `level`, base
  combat stats, `room_id`, `route: Array[int]`, `route_index`, `position_px`,
  `state`, `target_unit_id`, `attack_cooldown_ticks`, `kills`, `theft_gold`.
  `HeroState.archetype(id, level)` builds any of the five §10 rows and applies
  the HP/ATK scalar; `HeroState.boss()` swaps the scalar for the level-table
  multipliers. `HeroState.peasant(level)` stays the small test helper.
  `MonsterState.item_id` carries `hero_bait` for routing until the M4 item
  system lands.
- `WaveSpawner`: deterministic L1-L20 party table. L1-L5 are the scripted
  onboarding/boss waves; L6-L20 preview the §10 party sizes until the M7 run
  loop adds seeded archetype draws and elite variants. M7 also moves this table
  into `data/waves.json`.
- `MonsterDef` / `MonsterState` (M2): the immutable roster row and the placed
  instance (`instance_id`, `def_id`, `hp`, `room_id`, `attack_cooldown_ticks`,
  `state`, `splits_when_alone`). Monsters are stationary except bats: a roamer
  carries `roams_between_rooms`, `home_room_id`, `speed_tiles`, `position_px`,
  `roam_target_room`, `roam_last_room`, and `roam_pause_ticks`. Downed instances
  stay in the room and `restore()` at the next build phase.
  `BuildSystem.split_slimes()` runs at RESULTS→STORE **after**
  `return_roamers()` and **before** `restore()`, adding one free slime to a room
  that held exactly one living slime.
- `RaidSim` (M2): `graph`, `run`, `loot`, `heroes`, `ultimate`, `tick`,
  `theft_total`, `escaped_total`, `kills`, `monsters_downed_total`,
  `input_log`, `last_ultimate`, and `summary()`; emits `raid_finished(summary)`
  once when every hero is `EXIT` or `DOWNED`.

Refunds use the purchase ledger (`purchase_made` entries) so “sell” returns a
consistent ~50% even after price changes.

### 5.3 Validation at boot

`DataValidator` checks: every referenced id exists, role coverage (≥1 tank,
glass cannon, healer per side), price/stat fields present, wave references
valid, and every `schema_version` matches. Fail fast with the file + key.

---

## 6. Build system

`BuildSystem` is the only writer of graph/room state during `BUILD`.

API (M0 ships `buy_corridor`; M2 adds `place_monster`; the rest are later). All
return `bool`: player-facing failures set `last_error` for the HUD, while
missing data is a `push_error` (a bug, not a player answer).

```
buy_corridor(room_a, room_b) -> bool # buys that gap; opens a sealed endpoint or adds a shortcut
place_monster(room_id, def_id, item_id = -1) -> bool
place_trap(room_id, trap_id) -> bool
buy_item(monster_id, item_id) -> bool
place_egg(room_id, egg_def_id) -> bool
sell(thing_id) -> bool             # ~50% refund, via purchase ledger
return_roamers() -> void           # bats go home at RESULTS->STORE
start_raid() -> bool               # GameState: validate board, build raid, flip phase
```

`start_raid` lives on `GameState` because it owns the phase transition;
`BuildSystem` stays the only writer of graph/room state during `BUILD`.

`RoomValidator` (M0: `corridor_error(graph, room_a, room_b)`, `board_errors`;
later a full `validate(run)`) is called before every purchase and before
`start_raid`. `corridor_error` checks that the gap is an orthogonal lattice
edge, is not already linked, and has at least one open endpoint. It enforces:
room content XOR, ≤4 monsters, egg uses a slot,
board ≤12 rooms, Hoard reachable, Key Room reachable without crossing the lock,
exactly one key per lock, and no placement in a corridor.

---

## 7. Raid simulation

### 7.1 Tick loop

`raid_sim.gd` is a plain `RefCounted`, stepped at a fixed 30 Hz. It never reads
`delta` for logic; the scene only accumulates real time and calls
`sim.step()` the right number of times. System order per tick is fixed:

1. expire ultimate ready/meter windows (a lapse = miss)
2. hero FSM + movement
3. combat: heroes attack; roamers move/settle, then monsters attack
4. loot resolution
5. teleport-out / finish check

Detection and traps slot between movement and combat in M4. Changing the order
is a design change, not a refactor. **M2 implements this order.** Ultimate
activation/tap calls are applied immediately between ticks (not queued) and are
logged with their tick for replay. The one moving monster is the bat: it picks a
random corridor-linked unlocked room after a pause, flies there at `speed_tiles`,
is untargetable in flight, and fights once settled. Its RNG is seeded from
`DungeonRun.run_seed`, so a replay takes the same path.

### 7.2 Hero FSM

`SPAWN → ADVANCE → (FIGHT | FLEE) → FETCH_KEY? → ADVANCE → LOOT → EXIT`,
with `DOWNED` as terminal. `FETCH_KEY` exists only when the hero hit the lock
and is not a wizard. `LOOT` subtracts `5g × level` from the Hoard, then queues
`EXIT` (instant teleport out — no return gauntlet). M1 implemented
`SPAWN → ADVANCE → LOOT/EXIT`; **M2 adds `FIGHT`** (a hero stops on entering a
room with a living monster) and `DOWNED`. A settled hero re-checks its room
each tick, so it also engages a bat that lands there mid-raid.

### 7.3 Pathfinding

A* over the room graph using corridor edges. Inside a room, simple steering to
the exit/interactable. Entering a room costs `1 - priority`, with priorities
stored in tenths: monster **-1**, nothing **-0.1**, trap **-0.1**, baited
monster **+0.2**. A living baited monster overrides the room's monster penalty,
so the lure is the routing signal; lower total cost wins, ties go to the lowest
room id, and the route is chosen at raid start. Traps share the empty-room
graph weight because a detected trap adds a local avoidance offset **within the
same room** - it never reroutes the graph. Bats may cross corridor cells;
nothing is ever placed there. M1 ships the room-level A* (`pathfinder.gd`) with
deterministic lowest-id tie-breaks; in-room steering and trap avoidance follow
in M4. M2 moves bats by a seeded random hop between corridor-linked unlocked
rooms (avoiding an immediate backtrack when another option exists); a bat is
untargetable in flight and returns to its lair at RESULTS→STORE.

### 7.4 Breach and end

`spawned_count` is captured at wave spawn. At raid end, `breached >= spawned/2 + 1`
at level ≥3 ends the run. Exactly 50% is not a majority. Kills never change the
denominator. Level 1–2 cannot be lost.

### 7.5 Rhythm ultimate

The eligible room/monster is chosen when the room charges (highest ATK, ties by
cost, then placement id). The first hero entry into a room with a living monster
opens a **4 s ready window**; activation shows the bar for a **1 s preview**
(taps ignored), then runs a **1 s sweep** centred at 0.5 s. Bands are perfect
225% / good 125% / baseline 100%; the window widths come from the monster's
price tier (chaff/mid/elite). Damage is `round(ATK × 3 × band)`. Activation and
tap are appended to `input_log` as `{type, tick, room_id, band, damage}`; an
expired ready window or sweep appends a miss event. Replays feed the same log
back in.

### 7.6 Current slice (M2 + M3)

`GameState.start_raid()` runs `RoomValidator.board_errors`, builds the level
wave from `WaveSpawner` (L1 = two peasants through L5 = peasant boss + two
fighters, then an L6-L20 preview), and steps `RaidSim` from
`dungeon_controller._process` at 30 Hz. `LootSystem` reads `theft_per_hero_level`
and `bounty_per_hero_level` from `economy.json`; a hero that survives the route
loots and exits on the arrival tick, and a downed hero pays its bounty into the
same pile. RESULTS→STORE calls `DungeonRun.advance_level()` (capped at 20), and
STORE→BUILD returns to placement at the new level. `RaidSim` resolves monster
fights (heroes first) and the rhythm ultimate; `RoomValidator` enforces the
room-content XOR/cap. `raid_ended` carries `{tick, heroes, spawned, escaped,
downed, theft, bounty, monsters_downed, ultimates, perfects,
ultimate_misses}`. `GameState._run_end_reason()` checks the loss rules once the
raid finishes: `gold <= 0` is `hoard_empty` at any level, and from level 3
`escaped * 2 > spawned` is `breach`; otherwise the raid goes to RESULTS. A loss
sets `run_over`/`end_reason`, enters `RUN_END`, and emits `run_ended`. There is
no trap or lock logic yet.

---

## 8. Determinism & RNG

- One `RandomNumberGenerator` per stream: `spawn`, `detect`, `loot`, `crit`,
  `ai`. Seeds derive as `hash(run_seed, stream_name, level, index)`.
- No `randi()` / `randf()` / `Time` anywhere in sim code.
- Iteration over rooms/units is by sorted id, never dictionary insertion order.
- Replay payload = `{schema_version, seed, module_flags, input_log}`.
- A CI test runs the same replay twice and compares a state hash.

---

## 9. Save, seed cards, harness

- **Save** at the start of each `BUILD` (JSON, versioned). One autosave slot +
  one manual.
- **Seed card** = `seed + module flags + won/lost` (no prestige count — there is
  no Rebirth).
- **Balance harness** (`scripts/tools/balance_harness.gd`) runs systems
  headless:

```
godot --headless --script res://scripts/tools/balance_harness.gd -- \
  --seeds=200 --strategy=balanced --out=build/report.json
```

It prints per-level win/breach/theft/gold-curve rows and fails on invariant
violations.

---

## 10. UI code notes

- One theme resource shared by both scenes; chunky 16px art, no font scaling
  surprises.
- Build overlay previews validity from `RoomValidator.can_place_*` queries;
  the UI never decides legality itself.
- Raid HUD shows the Hoard pile (same number as gold), breach count, and a
  beveled gold/white **ULT!** button over each charged room; it never pauses
  the sim.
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
| M1 (shipped) | `tests/test_m1.gd` (A* + tie-break, theft cap, raid determinism, teleport-out) + `tests/test_m1_scene.gd` (Space start, HUD, results hold/fade, no Continue, store hand-off, reset) |
| M2 (shipped) | `tests/test_m2.gd` (roster/windows, placement + XOR/cap, priority routing + bait override, slime+skeleton kill, bat clear, bat roaming + seed determinism + lair return, slime split rules, 225% ultimate with 1 s preview, lapse + determinism) + `tests/test_m2_scene.gd` (data load, full 12-card roster, egg-only lock, placement HUD, combat, perfect ultimate, results→store slime split/restore, roaming bat placement) |
| Store flow (shipped) | `tests/test_store_scene.gd` (1 s results hold, 1 s fade, in-place store sidebar with no scene switch, reveal, live Hoard/level, Monsters/Traps/Items tabs, store placement spending, BACK TO DUNGEON to level-2 build, next raid starts) |
| M3 (shipped) | `tests/test_m3.gd` (bounty math, combat bounty, escape pays nothing, deterministic bounty) + `tests/test_m3_scene.gd` (hoard-empty loss at L1, level-2 majority breach is safe, level-3 majority breach loses, RUN_END blocks the store, R restart) |

Tests run headless; no test may depend on real time, audio, or render order.

```
godot --headless --path . --script res://tests/test_m0.gd
godot --headless --path . --script res://tests/test_m0_scene.gd
godot --headless --path . --script res://tests/test_m1.gd
godot --headless --path . --script res://tests/test_m1_scene.gd
godot --headless --path . --script res://tests/test_m2.gd
godot --headless --path . --script res://tests/test_m2_scene.gd
godot --headless --path . --script res://tests/test_m3.gd
godot --headless --path . --script res://tests/test_m3_scene.gd
godot --headless --path . --script res://tests/test_store_scene.gd
```

---

## 12. Build order (maps to `PLAN.md` §14)

| M | Code deliverable | Files first touched |
|---|------------------|---------------------|
| 0 | ✅ Board + tilemap + starting L + room unlocks (`tests/test_m0*.gd`) | `game_state`, `data_db`, `build_system`, `dungeon.tscn` |
| 1 | ✅ Graph, A*, loot + teleport out (`tests/test_m1*.gd`) | `dungeon_graph`, `pathfinder`, `loot_system`, `raid_sim` |
| 2 | ✅ Monsters, combat, ultimate, validator (`tests/test_m2*.gd`); wave slice: five archetypes + L1-L5 parties (`tests/test_m1*.gd`) | `monster_def`, `monster_state`, `room_state`, `raid_sim`, `rhythm_ultimate`, `wave_spawner`, `hero_state`, `unit_view` |
| 3 | ✅ Economy, lose curve, bounties (`tests/test_m3*.gd`) | `economy`, `loot_system`, `game_state`, `raid_sim` |
| 4 | Traps, items, bait routing | `trap_system`, `detect_system`, `items` data |
| 5 | Eggs, incubation, reserve | `eggs` data, `build_system` |
| 6 | Key/lock backtrack + wizard pick | `dungeon_graph`, `pathfinder`, `trap_system` |
| 7 | Run loop, bosses, Souls | `game_state`, `wave_spawner`, `souls`, `hud` (store tabs) |
| 8 | Souls vault, balance, juice | `souls`, harness, polish |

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

1. **Monster perma-death** — plan recommends “downed → restored next build
   phase” (flagged in `PLAN.md` §5/§15/§17). M2 ships the recommended restore at
   full HP; flipping it changes `MonsterState` lifetime and the Store sell flow.
2. **Item stacking reading** — plan allows *copies across monsters* (max 1 per
   monster), not multiple items on one monster. Confirm before coding the
   item slot UI.
3. **Art direction** — scenes are 16px top-down; `CREDITS.md` still mentions
   64px isometric. Confirm before wiring visuals.
4. ~~**Scene file names**~~ — settled: one root scene, `dungeon.tscn`; the
   store was merged into its sidebar by directive, and `store.tscn` is gone.

---

## 15. What this plan deliberately does not do

- No premature ECS, event sourcing, or save-migration framework.
- No module system enabled: `data/combat/` is empty and `module_flags` is all
  `false` until M8.
- No networking, no localization, no analytics.
- No code generation from `PLAN.md`; the YAML block is a summary, not a build
  input.
