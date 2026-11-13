# AGENTS.md

Onboarding for AI coding agents working in **reverse-dungeon-2**. Read this
first, then `PLAN.md`.

## What this project is

A **Godot 4.7** game: a dungeon manager / tower defense / roguelite where *you
are the dungeon*. There is **no player character** — interaction is build-mode
placement plus watching raids (with one active input, the rhythm ultimate).

**Status: design-first.** There is no GDScript in the repo yet. The design lives
entirely in `PLAN.md`, which is the **single source of truth**. The two scenes
are skeletons.

## Read order

1. `PLAN.md` — the whole game design (§1–§17 + a machine-readable YAML summary).
2. This file — conventions and gotchas.
3. `CREDITS.md` / `credit.txt` — asset licenses (see "Discrepancies" below).

## Repo map

| Path | What it is |
|------|------------|
| `PLAN.md` | **The design doc.** Prose + tables + a fenced YAML block at the end. |
| `dungeon.tscn` | Main scene (set in `project.godot`): build + raids. 4×3 test room grid. |
| `store.tscn` | Store scene (between-raid upgrades). Traps/Monsters `ItemList`s. |
| `dungeon_tiles.png` | 16×16 tileset used by `dungeon.tscn` (23×24 tiles). |
| `roguelikecreatures.png` | 8×9 @16px creature sheet; also the hoard sprite. |
| `egg.png`, `wolf_pup.png`, `painting-16.jpg` | Loose assets, not yet wired into scenes. |
| `isometric-parts-02/`, `496_RPG_icons_cc0/`, `rpg_sound_pack/` | Third-party asset packs (see `CREDITS.md`). |
| `MedievalSharp-Regular.ttf` | Project font. |
| `project.godot` | Godot 4.7, GL Compatibility renderer, main scene = `dungeon.tscn`. |
| `CREDITS.md`, `credit.txt` | License/attribution lines. |

`.gitignore` and `.gitattributes` exist, but **there is no `.git` directory** —
the project is not a git repo. Don't commit, push, or open PRs unless asked.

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
- **YAML indentation:** the existing YAML block mixes 2-space keys with **tab**
  indentation for nested mappings. Match the surrounding block's style when
  editing; don't reformat the whole file.
- After a batch of edits, **sanity-check for stale references** (grep for the
  old term you replaced) and re-run any numbers the change affects.

## Hard invariants (never break these)

- **Room cap:** ≤2 monsters **OR** exactly 1 trap per room — never both, never
  3 monsters. An **incubating egg uses one monster slot**. Enforced by a single
  `RoomValidator` (§4.1, §13).
- **No player character.** The dungeon is the character.
- **The Hoard = the player's gold = the health bar.** One pool. Looted heroes
  **teleport out instantly** (no post-loot return trip).
- **Exactly one key + one lock** per dungeon. Only a **wizard** can pick it
  (**25%**); locks **regenerate after every raid**. Bosses never unlock doors.
- **No trap disarming** — detection only lets a hero step around a trap.
- **Two real scenes only:** Dungeon + Store. Raid sim / meta UI are overlays.
- **Later combat systems are opt-in modules, off by default, M8+.**
- **Heroes do not level up mid-raid.**

## Economy / balance quick reference

All prices live in §6.1 (`data/economy.json` in the plan). Key numbers:
start **100g**, room **25g**, corridor **15g** (fixed), lock+key **60g**,
egg **~½ the monster it hatches into**. Kill bounty = `10g × hero level`.
Theft = `5g × hero level` per looting hero. Run = **20 levels**, bosses at
**5/10/15/20**.

## Environment & tooling

- **OS:** Windows; the shell is **PowerShell**.
- **Engine:** Godot **4.7**, GL Compatibility renderer.
- Prefer the pre-approved temp dir for scratch files:
  `C:\Users\azure\AppData\Local\Temp\opencode`.
- There is no build/test tooling yet (no scripts). Once GDScript lands, the plan
  calls for a headless balance harness (§13) — update this file when that exists.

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
