# AGENTS.md

Onboarding for AI coding agents working in **reverse-dungeon-2**. Start with the
read order below, then follow the conventions in this file.

## What this project is

A **Godot 4.7** game: a dungeon manager / tower defense / roguelite where *you
are the dungeon*. There is **no player character** — interaction is build-mode
placement plus watching raids (with one active input, the rhythm ultimate).

**Status: M3 implemented — economy, bounties, and run-ending rules.**
The board + build layer is in GDScript: the fixed 12-room board (starting
top-row/right-column L open), corridor-gated unlocks, HUD, and headless checks.
M1 adds deterministic A* room routing, Hoard theft, instant teleport-out, and
raid playback. M2 adds the 12-monster roster, room content caps (≤4 monsters XOR
1 trap), stationary combat with roaming bats as the one moving exception, the
rhythm ultimate, slime splits between raids, build-mode monster placement,
`UnitView`, the 2.5× party-follow raid camera, priority-weighted hero routing,
all five hero archetypes with level scaling, L1–L5 scripted waves plus an L6–20
preview (bosses at 5/10/15/20), and RESULTS→STORE level advancement. M3 adds the
Hoard economy: kill bounties of **10g × hero level** paid into the same pool as
theft, an **empty Hoard** loss at any level, and a **level-3+ strict majority
breach** loss over the wave as spawned, both judged when the raid ends. RESULTS
now holds for **1 s**, fades for **1 s**, then opens the **store sidebar in
place on the same board** — there is no Continue button and no scene switch.
The design lives in `PLAN.md`, the **single source of truth**; `CODE_PLAN.md` is
the implementation map. The right-hand sidebar is the one store UI: Monsters/
Traps/Items tabs in BUILD and STORE, with store placements spending on the map.
Trap/item purchases are still M4 work.

## Read order

1. `PROMPT.md` — the standing agent pre-prompt (code-quality contract).
2. `PLAN.md` — the whole game design (§1–§17 + a machine-readable YAML summary).
3. `CODE_PLAN.md` — the high-level implementation plan (files, systems, build order).
4. This file — conventions and gotchas.
5. `CREDITS.md` / `credit.txt` — asset licenses (see "Discrepancies" below).

## Repo map

| Path | What it is |
|------|------------|
| `PLAN.md` | **The design doc.** Prose + tables + a fenced YAML block at the end. |
| `CODE_PLAN.md` | Implementation map: target tree, systems, data shapes, build order, conventions. |
| `PROMPT.md` | Standing agent pre-prompt (the code-quality contract, fenced JSON). |
| `dungeon.tscn` | Main scene (set in `project.godot`): build + raids + the in-place store sidebar. 4×3 room grid = the fixed 12-room board. |
| `data/economy.json` | §6.1 prices; loaded and validated by `DataDB` at boot. |
| `data/monsters.json` | §5 12-row monster roster (stats, traits, prices); validated by `DataDB`. |
| `scripts/autoload/` | `EventBus` (signals), `DataDB` (JSON), `GameState` (phase/gold/board/active raid). |
| `scripts/model/` | `RoomState`, `DungeonGraph` (fixed 12-room lattice), `DungeonRun` (gold + level), `HeroState` (five archetypes, scaling, bosses), `MonsterDef`/`MonsterState` (M2 monsters). |
| `scripts/systems/` | `RoomValidator` (board + content invariants), `BuildSystem` (corridors + monsters), `Pathfinder` (priority-weighted A*), `LootSystem` (theft + kill bounties), `RaidSim` (30 Hz combat), `RhythmUltimate` (charge/meter/bands), `WaveSpawner` (L1–L20 parties). |
| `scripts/ui/` | `hud.gd` (contained HUD: panels, tabbed store sidebar, monster cards, action buttons, status), `dungeon_controller.gd` (clicks/raid stepping/ultimate/results fade/in-place store), `camera_rig.gd` (build framing + raid zoom/follow), `build_overlay.gd` (room overlays), `unit_view.gd` (monster tokens + HP), `raid_view.gd` (heroes, route, meter). |
| `tests/` | Headless checks: `test_m0.gd` / `test_m0_scene.gd` (board + build), `test_m1.gd` / `test_m1_scene.gd` (A* + waves + raid + level advance + no-continue results), `test_m2.gd` / `test_m2_scene.gd` (monsters + priority routing + combat + roaming + ultimate), `test_m3.gd` / `test_m3_scene.gd` (bounties + hoard-empty/breach losses + R restart), `test_store_scene.gd` (1 s hold → 1 s fade → in-place tabbed store → store spending → back to build). |
| `dungeon_tiles.png` | 16×16 tileset used by `dungeon.tscn` (23×24 tiles). |
| `roguelikecreatures.png` | 8×9 @16px creature sheet; also the hoard sprite. |
| `egg.png`, `wolf_pup.png`, `painting-16.jpg` | Loose assets, not yet wired into scenes. |
| `isometric-parts-02/`, `496_RPG_icons_cc0/`, `rpg_sound_pack/` | Third-party asset packs (see `CREDITS.md`). |
| `MedievalSharp-Regular.ttf` | Project font. |
| `project.godot` | Godot 4.7, GL Compatibility renderer, main scene = `dungeon.tscn`. |
| `CREDITS.md`, `credit.txt` | License/attribution lines. |

`.gitignore` and `.gitattributes` exist, and this **is** a git repo (a single
`Initial commit`). All design work is uncommitted working-tree edits — don't
commit, push, or open PRs unless asked.

## Working on `PLAN.md` (the main job)

The user iterates on the design by dictating directives. Treat the doc as a
living artifact and follow these rules:

- **Never blow away user edits.** The user edits `PLAN.md` directly and adds
  their own tables/rows. Merge into what's there; don't rewrite a section from
  scratch. When a table already exists, edit cells/rows rather than replacing it.
- **Keep it human *and* machine readable.** Prose + tables for humans, plus the
  fenced ```yaml summary at the very end for agents. **Every rule change must be
  reflected in both places** (and in §15 "Design Decisions (locked)" when it's a
  decision).
- **State your interpretation and flag ambiguity.** The user's phrasing is
  terse ("maybe fast, low atk goblin"). Say what you took it to mean, and mark
  anything uncertain (e.g. "flagged for confirmation") rather than silently
  guessing.
- **Prefer targeted edits.** Match existing style: markdown tables, `×` for
  multiplication, em dashes, **bold** key terms, `§N` cross-references. Keep
  `§N` references valid when sections move.
- **Don't re-litigate locked decisions.** §15 and the YAML `decisions:` list are
  settled; build on them unless the user explicitly reopens one.
- **YAML summary:** use **2-space nesting and valid YAML** (parse it after
  editing). Keep it trimmed — prose/tables are the detail, the block is the
  machine index; don't duplicate per-unit numbers that already live in tables.
- After a batch of edits, **sanity-check for stale references** (grep for the
  old term you replaced) and re-run any numbers the change affects.

## Hard invariants (never break these)

- **Room cap:** ≤4 monsters **OR** exactly 1 trap per room — never both, never
  5 monsters. An **incubating egg uses one monster slot**. Enforced by a single
  `RoomValidator` (§4.1, §13).
- **No player character.** The dungeon is the character.
- **The Hoard = the player's gold = the health bar.** One pool. Looted heroes
  **teleport out instantly** (no post-loot return trip).
- **Exactly one key + one lock** per dungeon. Only a **wizard** can pick it
  (**25%**); locks **regenerate after every raid**. Bosses never unlock doors.
- **No trap disarming** — detection only lets a hero step around a trap.
- **One real scene:** `dungeon.tscn` owns build, raid, results, and the
  in-place store sidebar. Raid sim / meta UI are overlays; `store.tscn` is gone.
- **No general doors** — corridors are the only links and are what open a room
  for content placement; rooms already exist, so corridors are the **only board
  purchase**. A corridor is bought in the **specific gap between two adjacent
  rooms** at 15g; at least one endpoint must already be open (the other unlocks,
  or two open rooms gain a shortcut). The single locked door is the only door.
  Board cap **12 rooms**, fixed for the whole run. The **starting layout** opens
  the top row + right column (0-1-2-5-8-11) for free; the other six rooms cost
  15g each.
- **Later combat systems are opt-in modules, off by default, M8+.**
- **Heroes do not level up mid-raid.**
- **Monsters do not level either** — no XP/veteran pips; sell (~50%) and buy a
  bigger body. A downed monster **restores next build phase** (no perma-death;
  flagged for confirmation).
- **No Rebirth/prestige loop.** A run ends at level 20 (win) or a wipe; **Souls**
  unlock options, never flat power.
- **Breach majority = of the wave as spawned**, not survivors — killing heroes
  never tightens it, and exactly 50% is not a majority. **L1–3 are the
  onboarding window** (base hero stats, no scalar; start 120g; §6.2).

## M2 combat & ultimate quick reference

- **Build UI:** keys **1/2/3** select Slime (15g) / Bat (20g) / Skeleton (35g);
  click an open room to place. Click the **gap between two adjacent rooms** to
  buy that specific 15g corridor — a sealed endpoint unlocks, two open endpoints
  add a routing shortcut. The right-hand store sidebar scrolls the full
  12-monster roster cheapest-first — only the starter trio has hotkeys, and the
  egg-only Dragon Whelp card is locked ("EGG ONLY") — plus a START RAID button.
  The same sidebar opens in **STORE** with Monsters/Traps/Items tabs and a
  BACK TO DUNGEON button; it hides during RAID and RESULTS.
- **HUD:** `scripts/ui/hud.gd` owns every overlay widget — Hoard plate, phase
  chip, the tabbed store sidebar (name/price, hotkey for 1/2/3), action + new-run
  buttons, and one short status strip. It exposes
  `gold_label` / `status_label` / `help_label` / `phase_label` and emits
  `monster_pressed`, `action_pressed`, `new_run_pressed`; the controller never
  touches raw scene Labels. There is **no CONTINUE button** — RESULTS is a
  read-only beat that opens the store sidebar automatically.
- **Waves:** `WaveSpawner` scripts the party for every level. L1 = 2 peasants,
  L2 = 3, L3 = dwarf + peasant, L4 = fighter + 2 peasants, L5 = **Peasant Boss**
  (3× HP, 2× ATK) + 2 fighters; L6–20 preview the §10 party sizes. Bosses sit on
  5/10/15/20 and **replace the level scalar** with their multipliers. The party
  is fixed per level (deterministic), and **RESULTS→STORE advances `run.level`**
  (capped at 20); the store then hands off to BUILD for the next wave, the phase
  chip shows `BUILD · 2`, and theft/bounty use the hero's level. Seeded
  archetype draws + elite variants are still M7.
- **Results → store:** when the raid ends, the results screen holds for **1 s**,
  a full-screen black overlay fades in over **1 s**, then the **store sidebar
  opens in place on the same board** (no scene switch) and the screen fades back
  in. `GameState.enter_store()` owns the between-raid cleanup (roamer return →
  slime splits → downed restore → level advance) and `leave_store()` returns to
  BUILD. The sidebar shows the live Hoard, the next raid level, the
  Monsters/Traps/Items stock tabs, and a BACK TO DUNGEON button; monster
  placement spends gold in STORE, while trap/item purchases remain M4.
- **Camera:** `scripts/ui/camera_rig.gd` is presentation-only. BUILD/RESULTS/
  STORE show the whole board at **1.0×**; RAID zooms to **2.5×** (about half the
  board) and follows the **centroid of living heroes**, clamped to the board.
  It snaps on phase changes, then smooth-follows during RAID; the 30 Hz sim
  never reads camera state.
- **Hero pathing:** `Pathfinder` is priority-weighted A*. Entering a room costs
  `1 - priority`: monster **-1**, nothing **-0.1**, trap **-0.1**, baited
  monster **+0.2**. A living baited monster overrides the monster penalty;
  lower total wins, ties go to the lowest room id. Traps stay graph-neutral
  because avoidance is local. Routes are chosen at raid start; `MonsterState`
  carries `hero_bait` in `item_id` until the M4 item shop exists.
- **Combat:** monsters are stationary guards. Heroes act before monsters each
  tick; heroes target the lowest-HP monster, monsters the lowest-HP hero in the
  room. A downed monster is restored at full HP next build phase.
- **Bat roaming:** bats are the one moving exception. During a raid a bat leaves
  its lair and flies a **seeded-random path through corridor-linked unlocked
  rooms** (RNG seeded from `DungeonRun.run_seed`), avoiding an immediate
  backtrack when another room is available, and pauses to fight in whichever
  room it occupies. A bat in flight is **not targetable**; a settled hero
  re-engages when one lands in its room. At RESULTS→STORE every bat **returns to
  its lair** before slime splitting/restore, keeping `RoomValidator` legal.
- **Slime split:** at RESULTS→STORE, a **living** slime that was the only
  monster in its room splits into a free second slime, **before** downed
  monsters restore. A downed slime never splits.
- **Ultimate:** the first hero entry into a room with a living monster opens a
  **4 s ready window**; a beveled **ULT! button flashes gold/white** over the
  room. Space/click activates a **1 s bar preview**, then a **1 s sweep** starts
  (perfect centre at 0.5 s). Early taps during the preview are ignored. Perfect
  **225%** / good **125%** / baseline **100%**; damage is
  `round(ATK × 3 × band)`. Once per room per raid; a lapse or missed sweep is a
  miss. Inputs are logged in `RaidSim.input_log` for deterministic replays.

## Economy / balance quick reference

All prices live in §6.1 (`data/economy.json` in the plan). Key numbers:
start **120g**, corridor **15g** (fixed; one specific gap between adjacent rooms
— the only board purchase, since room slots already exist; the starting
top-row/right-column L is free), lock+key **60g**, monsters
**15–150g** (wide ladder = late-game sink), items **20–45g per copy** (no
purchase cap, 1 per monster), egg **~½ the monster it hatches into**.
Traps **20/20/40/35g** (spike/choke/boulder/gas). Kill bounty =
`10g × hero level`. Theft = `5g × hero level` per looting hero. Run = **20
levels**, bosses at **5/10/15/20**.

**Loss rules (M3):** the Hoard is the health bar, so `gold == 0` at raid end
ends the run at **any** level. From level 3, a **strict majority of the wave as
spawned** escaping also ends it — `escaped × 2 > spawned`, so exactly 50% is
not a majority and levels 1–2 ignore the breach rule. Both checks run when the
raid ends, after same-raid bounty income. A loss enters `RUN_END` (no store
fade); **R** starts a fresh run.

## Environment & tooling

- **OS:** Windows; the shell is **PowerShell**.
- **Engine:** Godot **4.7**, GL Compatibility renderer.
- **Godot binary:** `C:\Users\azure\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
  (the `.exe`-named item is a **directory**; the console build is not on PATH).
- Prefer the pre-approved temp dir for scratch files:
  `C:\Users\azure\AppData\Local\Temp\opencode`.

Headless commands (PowerShell, repo root):

```powershell
$godot = 'C:\Users\azure\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --import              # first run / new assets
& $godot --headless --path . --script res://tests/test_m0.gd
& $godot --headless --path . --script res://tests/test_m0_scene.gd
& $godot --headless --path . --script res://tests/test_m1.gd
& $godot --headless --path . --script res://tests/test_m1_scene.gd
& $godot --headless --path . --script res://tests/test_m2.gd
& $godot --headless --path . --script res://tests/test_m2_scene.gd
& $godot --headless --path . --script res://tests/test_m3.gd
& $godot --headless --path . --script res://tests/test_m3_scene.gd
& $godot --headless --path . --script res://tests/test_store_scene.gd
& $godot --headless --path . --quit-after 10       # boot smoke test
```

- `--import` prints pre-existing `._*.wav` errors from `rpg_sound_pack`; they
  are harmless macOS resource-fork files.
- **Never hand-edit `tile_map_data`** in a `.tscn`: it is a base64
  `PackedByteArray`. Decode it with a headless `SceneTree` script instead.
- Tests and tools are `extends SceneTree` scripts using `_initialize()` and
  exiting with `quit(0)` / `quit(1)`; `.godot/` is regenerated by `--import`
  and is gitignored.

## Discrepancies to verify with the user (don't assume)

1. **Art direction.** `PLAN.md` specifies **16×16 top-down 8-bit** and the live
   scenes use the 16px tilesets. But `CREDITS.md` describes **64×64 isometric**
   assets and a "keeper" 8-direction character. Confirm which direction is
   current before wiring art or building visuals.
2. **`CREDITS.md` references paths that don't exist** (`content/`, `world/dungeon.gd`,
   `ui/theme.tres`, `content/sfx.json`). Treat `CREDITS.md` as a planned/aspirational
   layout, not the current tree.
3. **"Keeper" character.** `PLAN.md` says no player character; `CREDITS.md`
   mentions a wired keeper sprite. Clarify whether the keeper is a UI/hoard
   avatar or a scope change.

When in doubt, ask the user rather than guessing — they move fast and correct
the doc directly.
