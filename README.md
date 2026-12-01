# Reverse Dungeon 2

A Godot 4.7 dungeon-manager / tower-defense roguelite: **you are the dungeon**.
There is no player character — you build rooms and corridors in BUILD mode,
then watch raids and time one rhythm-based ultimate. The Hoard is your health
bar. A run is 20 levels with bosses at 5/10/15/20.

## Setup

- **Engine:** Godot 4.7.2, GL Compatibility renderer. Main scene is `dungeon.tscn`.
- **Godot binary:** the test runner needs the *console* build (the plain `.exe`
  here is just a wrapper directory). It looks in this order:
  1. `$env:GODOT` (full path to the console binary) — set this on your machine,
  2. the documented fallback path in `run_tests.ps1`,
  3. `godot` / `godot4` on `PATH`.

  For this checkout that is:
  ```powershell
  $env:GODOT = 'C:\Users\azure\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
  ```

- On a fresh clone, or after adding/changing assets, import once:
  ```powershell
  & $env:GODOT --headless --path . --import
  ```

## Run the game

Open the project in Godot and press F5 (or run `dungeon.tscn` directly).
Press **F11** or **Alt+Enter** to toggle fullscreen at any time.
For a headless boot smoke test: `& $env:GODOT --headless --path . --quit-after 10`.

## Run the tests

```powershell
.\run_tests.ps1            # all headless tests
.\run_tests.ps1 -Import    # import first, then run all (use on a fresh clone)
.\run_tests.ps1 -Filter tab_wipe -VerboseOutput   # subset by filename
```

The runner auto-discovers `tests/test_*.gd`, prints one PASS/FAIL line per test,
and exits non-zero if any fail. No manual test list to keep in sync.

New scene tests start with `extends TestBase` and `var ctx = await boot_dungeon()`
(`tests/support/test_base.gd`) instead of copying the old bootstrap boilerplate.
See `tests/test_build_contract.gd` for the pattern.

## Validate data tables

```powershell
& $env:GODOT --headless --path . --script res://scripts/tools/validate_data.gd
```

Uses the same `DataDB` validator as boot; exits non-zero and lists every bad
table/key if a JSON file is wrong. Useful before a test run after editing `data/`.

## Balance harness

```powershell
& $env:GODOT --headless --path . --script res://scripts/tools/balance_harness.gd -- --seeds=3 --strategy=all --out=build/report.json
```

Args after Godot's `--` separator; defaults are `--seeds=20 --strategy=balanced
--ult=none`. Strategies are `balanced`, `monsters`, `traps`, `half`, `items`,
`expensive_items`, `all` (`half` alternates trap and monster rooms; `items`
gives each monster the cheapest affordable item; `expensive_items` tries the
priciest affordable item first). `--ult=good` is a harness-only estimate that
fires one scripted GOOD circle + GOOD bar tap per ready room while combat
freezes for the minigame. The harness keeps 65g back from corridor buys so each
policy can field defenders.

## Where things live

| Doc | Purpose |
|-----|---------|
| `PLAN.md` | **The design doc** — rules, tables, and a machine-readable YAML summary. Source of truth. |
| `CODE_PLAN.md` | Implementation map: target tree, systems, data shapes, build order. |
| `VFX_TODOS.md` | Presentation-only polish checklist (done vs. queued). |
| `AGENTS.md` | Deep repo onboarding, conventions, gotchas, and command reference. |
| `PROMPT.md` | Standing pre-prompt / code-quality contract for AI agents. |
| `CREDITS.md` / `credit.txt` | Third-party asset licenses. |

Code layout: `scripts/autoload/` (globals), `scripts/model/` (state/data),
`scripts/systems/` (rules + sim), `scripts/ui/` (all presentation),
`scripts/tools/` (headless CLI), `data/` (validated JSON tables), `tests/`.

## Status

M9 shipped: the combat module framework plus always-on base `armor`/`pierce`
fields (`armor_pierce` ships on by default and only layers percent-point
overrides onto raid instances; per-run flags can override). The roster has 16
monsters (Blue Dragon is Souls-gated direct stock) and six hero archetypes, including Turtle Knight from L12+ with 65%
armor; the first L12 BUILD return teaches armor penetration with a one-shot card.
Any completed regular L20 raid wins, so VICTORY always offers NEW RUN and
ENDLESS MODE. Runs auto-save the board, gold, and Souls between BUILD levels to
`user://run_save.json` and auto-resume on the next boot (headless tools skip
both). The other §16.2 modules remain unshipped; Souls row/cost tuning and
remaining juice are flagged. Design decisions are locked in `PLAN.md` §15 unless
explicitly reopened. Presentation work must stay presentation-only — no sim or
build rule may read it.
