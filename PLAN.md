# REVERSE DUNGEON 2 — Game Plan

> A dungeon manager / tower defense / roguelite where YOU are the dungeon.
> There is no player character. Heroes invade your dungeon and you kill them with it.

**Engine:** Godot 4.7 (GL Compatibility renderer, already configured)
**Art:** 16×16 tiles — `dungeon_tiles.png` (23×24 tiles), `roguelikecreatures.png` (8×9 sprites). Credit: monsters tiles by @JoeCreates (see `credit.txt`).

---

## 1. Pitch (one paragraph)

You inherit a pathetic hole in the ground with one room and a pile of gold
(the Hoard — your health bar).
Adventurers raid it. You build rooms, wire them together with connections, stock them
with monsters, traps, and items, and let the dungeon do the killing. Every raid is a
tower-defense wave you must *architect* — and the building system is the weapon:
door lockouts, forced loops, and key rooms that make heroes walk your gauntlet twice.
Die, keep meta-progression, go deeper.

## 2. Design Pillars

1. **No player character.** The dungeon is the character. All interaction is
   build-mode (placement, connections) and raid-mode — watching the sim, with
   one active moment: the **rhythm ultimate** (§10). Your gold visibly drains
   as heroes loot the Hoard.
2. **The graph is the game.** Rooms and their connections form a digraph. Routing
   heroes through it (or trapping them in it) is the core puzzle.
3. **Every raid is a run.** Short raids (1–3 min), runs of N raids, instant restart.
   Roguelite death = dungeon wiped, not run over.
4. **Cheap eggs, delayed power.** The economy tempts you to buy cheap eggs now that
   hatch into monsters later — an investment curve that creates tension.
5. **8-bit clarity.** One screen, readable at a glance, chunky pixels, no UI soup.

## 3. Core Loop

```
┌────────────┐   ┌────────────┐   ┌────────────┐   ┌──────────────┐
│ BUILD PHASE│──▶│ RAID PHASE │──▶│ RESULTS    │──▶│ STORE/META   │
│ place rooms│   │ heroes walk│   │ loot,kills │   │ spend gold,  │
│ wire links │◀──│ (sim runs) │   │ damage done│◀──│ buy eggs,    │
│ set stock  │   │            │   │            │   │ unlock tech  │
└────────────┘   └────────────┘   └──────────────┘   └──────────────┘
		▲                                                  │
		└────────────── next raid (harder wave) ◀──────────┘
```

- **Build phase:** paused, top-down editor in the Dungeon scene. Placement and
  connections cost gold (the Hoard).
- **Raid phase:** heroes spawn at the top-left entrance, pathfind through your
  graph, fight/flee/die, and loot the Hoard as they go.
- **Store phase:** separate scene, between raids — spend gold on upgrades.
- **Run structure:** a run = **20 levels**, with **bosses at 5 / 10 / 15 / 20**.
  Level 20 is the final boss and wins the run (→ **Rebirth**, §11.1). Fail
  (Hoard emptied, or a majority breach at level 3+) → roguelite reset with
  meta-currency carried over.

## 4. Dungeon Graph & Building

### 4.1 Rules

- The dungeon is a **directed graph of rooms connected by door tiles**.
- Every room has **at most 2 monsters OR 1 trap** (hard invariant — never both,
  never 3 monsters). Enforced in code (`RoomValidator`), not just UI.
- Connections are one-way or two-way door links between adjacent-or-wired rooms.
- The **Entrance** always exists and sits at the **top-left room** of the board
  (fixed position). Heroes spawn there.
- The **Hoard** (the keeper's loot hoard) always exists and must be reachable
  from the Entrance. Heroes who reach it **steal loot, then teleport/exit-door
  out instantly** — there is no loot-carrying return trip. Run is lost when the
  hoard is emptied, or (from level 3) when **most of the party breaches**
  your defenses (§6, §10).
- **One key, one lock (signature mechanic):** the dungeon holds **at most one
  locked door bound to one Key Room** — heroes can't be sent running around
  forever. Heroes who hit the lock must **backtrack** to the Key Room and
  re-walk the inbound gauntlet *before* the Hoard; the backtrack doubles their
  exposure on the way in, and ends the moment they loot (instant escape).
  - **Only a wizard can pick the lock** — and only with a **~25% chance per
    attempt**. Every other archetype is hard-blocked and must fetch the key.
    (The wizard is the glass cannon, so the party pays a body for the shortcut.)
  - **Locks regenerate after every raid:** a picked or key-opened lock is
    re-locked at the start of the next build phase. The one key/lock budget
    therefore resets each level — you never permanently "use up" the mechanic.

### 4.2 Room types

| Room type    | Contents allowed (monsters/traps only) | Notes |
|--------------|----------------------------------------|-------|
| Entrance     | nothing (fixed)                   | Top-left room; heroes spawn here. |
| Hoard        | keeper's loot (fixed)             | Heroes steal from it; empty = run lost. |
| Corridor     | 0 contents (traversal only)       | Purchased link; see §4.3. |
| Monster room | ≤2 monsters                       | Standard combat room. An **incubating egg occupies one monster slot**. |
| Trap room    | exactly 1 trap                    | Silent until triggered. |
| Key room     | 1 key (+ optionally 1 monster)    | Max 1 key/lock per dungeon. |

This table is the **monster/trap cap** and nothing else. Items (§8) are
**equipped to monsters**, never to rooms, and are never counted here. **Eggs
(§7) are not a room type** — an incubating egg just takes up a monster slot.

### 4.3 Corridors & connections

- **Corridors are pure traversal:** heroes pass through them; nothing can be
  placed in them (no monsters, traps, or items — see §4.2 Corridor row).
  They are the connective tissue, not content. (DECIDED §15)
- **Corridors are purchased:** a corridor link is a purchasable connection at
  **one fixed price (15g)**. Corridors have a **single fixed length and cost** —
  no scaling for length or straightness. One clean gold sink, one predictable
  number to plan around. This is the main early-game gold sink.
- Reinforced door: pricier, +HP (heroes must break it).
- One-way doors: allowed but the graph validator warns if the dungeon becomes
  **hero-trap-forever** (unwinnable); the game must stay beatable — heroes that
  truly cannot progress "give up" and retreat, awarding partial loot but flagging
  a soft-lock warning to the player.
- Max graph size grows with run depth (start 6 rooms → 12 by level 5).
- **Two build identities (graph archetypes):** **The Gauntlet** — a long linear
  path that maximizes exposure and makes the key-backtrack charge every room
  twice; **The Labyrinth** — branching routes that split the party for easier
  kills but open more ways to the Hoard. Each has a signature counter, so the
  shape you choose is a real decision, not just a bigger grid.

## 5. Monsters

Data-driven from one roster table (sprites from `roguelikecreatures.png`, 8×9
sprites → 72 monster frames available; 12 types at MVP). **Role coverage is
mandatory:** every roster must include at least one tank, one glass cannon, and
one healer (same rule for heroes, §10).

| ID | Name        | Role        | HP | ATK | Speed | Atk Spd (s) | Trait                                   | Cost |
|----|-------------|-------------|----|-----|-------|-------------|-----------------------------------------|------|
| m1 | Slime       | growth      | 20 |  3  | slow  | 1.2 | If it survives a level (day) alone in its room, splits into 2 | 15 |
| m2 | Bat         | harasser    | 10 |  2  | fast  | 0.7 | Ignores room borders, flies             | 20   |
| m3 | Skeleton    | tank        | 30 |  5  | med   | 1.0 | Revives once if room not cleared        | 30   |
| m4 | Goblin      | harasser    | 25 |  2  | fast  | 0.7 | Fast, low-ATK harasser (was a gold-thief) | 25   |
| m5 | Spider      | controller  | 18 |  3  | med   | 1.0 | Webs hero: slow in this room            | 25   |
| m6 | Zombie      | tank        | 40 |  4  | slow  | 1.2 | Grapples: hero can't retreat            | 35   |
| m7 | Wraith      | glass cannon| 22 |  6  | fast  | 0.7 | Phase: 50% dodge (evasive, high damage) | 45   |
| m8 | Golem       | tank        | 70 |  8  | slow  | 1.2 | Blocks the room's exit until killed     | 60   |
| m9 | Mimic       | trap        | 35 |  7  | med   | 1.0 | Disguises as a **trap chest** (§8)      | 50   |
| m10| Dragon whelp| artillery   | 50 | 10 | med   | 1.0 | Room-scale burn, unlocks via egg only   | —    |
| m11| Shaman      | healer      | 25 |  2  | med   | 1.0 | Heals all monsters in its room 3 HP/s   | 55   |
| m12| Imp         | glass cannon| 12 | 10 | fast  | 0.7 | Ranged; hits from the back row          | 40   |

`Atk Spd (s)` mirrors the hero table: **slow = 1.2 s, med = 1.0 s, fast =
0.7 s** (seconds between attacks).

- **Room cap:** ≤2 monsters/room. Two cheap monsters > one expensive one is a
  valid strategy; the cap creates placement puzzles, not shopping lists.
- Monsters are **stationary guards** that engage when a hero enters their room.
  **Bats are the exception:** they are laired in a room but **travel through**
  adjacent corridors. Nothing is ever *placed* in a corridor (§4.3) — bats
  merely pass through.
- **Slime growth (day rule):** a *day* = one completed level/raid. If a slime is
  the **only monster in its room** when the level ends, it splits into two
  slimes during the next build phase (room cap applies). Left alone, a cheap
  slime pays for itself — but the room remains "occupied" and the split is
  visible to the player, so it's free value with a planning cost.
- **Veterans:** generalize the slime idea to every monster — one that survives
  **3 completed levels** earns a **veteran pip** (+10% HP and a trait upgrade),
  capped at 2 pips. Attachment and a reason not to sell. Slime growth is the
  special case that grants a whole extra body instead.
- **Module-ready:** optional combat-module fields (`armor`, `damage_type`,
  `resistances`, `statuses`) attach to this table only when a module is enabled
  (§16.2). The base table is canonical; modules never rewrite it.

## 6. Gold Economy & the Store Scene

- **One gold pool.** The Keeper's Hoard IS your player gold — building and hero
  theft all pull from the same pile. The hoard is your wallet and the heroes'
  prize.
- **Two scenes, no diegetic shop:** the **Dungeon scene** (build + raids) and a
  separate **Store scene** where you spend gold between raids to upgrade the
  dungeon (rooms, corridor links, monsters, traps, items, eggs, re-arms).
  Heroes never shop in your dungeon.
- **No mid-raid hero leveling.** Heroes do **not** level up during a raid —
  there is no in-raid gold sink and no "stop them before they level" clock.
  A hero's level is fixed when the wave spawns, and that level is what its
  kill bounty and stat scaling are based on. (DECIDED §15)
- **Theft (formulaic):** every hero that reaches the Hoard steals
  **`5g × hero level`** from the pile. That is the *only* gold heroes touch —
  there is no carry-slot cap, no percent-of-hoard cap. A level-1 peasant takes
  5g; a level-20 hero takes 100g. The Hoard's pile is the whole prize.
- **Lose curve:**
  - **Levels 1–2 (safe):** theft only. The run cannot be lost — the breach
	rule isn't lethal yet, and 2–3 peasants can't drain a starting pile.
  - **Levels 3–20 (lethal):** if **most of the party breaches your defenses**
	(a majority reaches the Hoard), **you lose the level** — run over,
	roguelite reset. Partial breaches still cost gold but don't end it.
  - Escaping heroes **teleport/door to safety instantly** after looting — no
	return gauntlet to punish the exit.
- **Kill bounties scale linearly:** defeating heroes pays
  `10g × hero level` — e.g. 10/20/50/100/200 per hero at levels 1/2/5/10/20.
  A wave's total is `10g × level × kills`, so a wiped 8-hero level-10 party is
  worth 800g. Linear, not quadratic: late-run defense is still the best income
  engine, but bounties never explode into a snowball that trivializes the
  economy (§6.1).
- Consequences: every room you place is a gamble with your own wallet, and
  stopping heroes **before** they reach the Hoard is economically optimal —
  a kill pays a bounty *and* prevents theft.
- **No loot recovery:** gold only ever leaves through a hero who reaches the
  Hoard and exits. Killing a hero pays the bounty but **never** returns loot
  already stolen — there is no "killed heroes drop carried gold" mechanic.
- **Refunds:** selling a room / monster / trap returns **~50%** of its gold, so
  a 20-level run can pivot when a strategy's counter arrives (§11.2).

### 6.1 Cost table (`data/economy.json`)

Single source of truth for prices. Numbers are targets, not final.

| Item | Cost | Notes |
|------|------|-------|
| Starting gold | 100g | beginning of a run |
| Room | 25g | stamp a room template (§4.2) |
| Corridor link | 15g | fixed price, no length scaling (§4.3) |
| Reinforced door | +20g | added to a door link; +HP, heroes must break it |
| Lock + key (pair) | 60g | the one allowed lock + its Key Room |
| Monster | see §5 | per-monster cost column |
| Egg | **~½ of the monster it hatches into** | occupies a **monster slot** while incubating, useless 1–2 raids (§7) |
| Trap: Spike pit (t1) | 20g | permanent, single-hero |
| Trap: Arrow wall (t2) | 30g | permanent, single-hero |
| Trap: Boulder (t3) | 40g | permanent, single-hero, corridor-facing |
| Trap: Gas vent (t4) | 35g | permanent, whole-room, less each |
| Trap re-arm | masterwork: 10g (Silent Maw) / 15g (Skullsplitter) | between raids |

**Trap hit values** (flat damage per trigger, before hero HP scaling):

| Trap | Hit |
|------|-----|
| Spike pit (t1) | 25 |
| Arrow wall (t2) | 35 |
| Boulder (t3) | 45 |
| Gas vent (t4) | 10 / s for 3 s (DoT, whole room) |

## 7. Eggs

- **Cheap eggs, delayed power:** an egg costs **~½ the gold of the monster it
  hatches into**, but it is a gamble with a real cost:
  - it **occupies a monster slot** in a room (respecting the ≤2 cap) while it
    incubates — a slot you could fill with a working monster now;
  - it is **useless for 1–2 raids** while it incubates.
- **No egg nests** — eggs are placed directly into a room's monster slot. A
  room with 2 eggs has no active defenders until they hatch.
- Incubation progresses **per completed raid**, so buying eggs is a bet on
  surviving long enough to collect. An egg bought on level 1 hatches around
  level 2–3; an egg bought on level 10 hatches by 11–12.
- Eggs roll from a pool weighted by run depth; deeper waves → better monster
  pools. One rare egg type per biome/run-seed.
- Hatched monsters are auto-stocked into a "reserve" you drag into rooms
  (respecting the ≤2 cap). Unhatched eggs **die on dungeon wipe** — the tension.

## 8. Items (monster equipment)

Items are **equipped to monsters**, not placed as room loot. **One item per
monster** (a full room of 2 monsters can hold 2 items). Heroes never pick items
up, and killing the holder drops nothing.

| ID | Item        | Holder effect                              |
|----|-------------|--------------------------------------------|
| i1 | Gold pile   | Holder hoards gold: heroes detour toward it |
| i2 | Heal potion | Holder regenerates over time               |
| i3 | Hero bait   | Holder gains +taunt radius: heroes prefer this room |

- Items never count against the monster/trap cap — they ride on a monster.
- Items are the routing layer: a **baited monster** bends hero pathing without
  blocking it. No item exists without a monster to hold it.
- **Trap chests are not items.** They are openable props: a hero that reaches
  one **opens it** and triggers its payload. The **Poison chest** is the MVP
  trap chest (opener is poisoned). Heroes open trap chests but never pick up
  monster equipment — the two are different layers.
- The **Mimic** (§5) disguises itself as a trap chest, so "chest" bait fights
  back. The **Rusty key** is not an item — it is the lock objective (§4.1).

## 9. Traps

One per trap-room, silent until triggered. MVP set:

| ID | Trap       | Target      | Price | Trigger            | Effect                      |
|----|------------|-------------|-------|--------------------|-----------------------------|
| t1 | Spike pit  | single-hero | 20g   | step on tile       | flat damage (25)            |
| t2 | Arrow wall | single-hero | 30g   | step in room       | ranged burst (35)           |
| t3 | Boulder    | single-hero | 40g   | tripwire at door   | rolls along the corridor (45) |
| t4 | Gas vent   | **whole room** | 35g | timer while hero inside | DoT (10/s ×3s) + vision fog, **less per hero** |

Trap chests (§8, e.g. the Poison chest) are an openable-prop variant, not a
trap-room trap.

- **Two trap families:** **single-hero** traps (t1–t3) hit **one hero** for
  full value; **whole-room** traps (t4 gas vent) hit **every hero in the room**
  but for **less damage each**. Single-hero = burst and pick-offs; whole-room =
  attrition and anti-clumping. This split is the base rule; masterworks extend
  it below.

- **Cheap traps are weak, not consumable.** t1–t4 are **permanent**
  (cooldown-gated, never used up) but individually low-impact — they are
  attrition, not damage spikes. Only the **masterworks** have limited **uses
  per raid** and must be re-armed between raids. Cheap early defense stays
  honest without turning the dungeon into a shopping list of one-shot spikes.

- **Premium tier (masterworks):** exactly **two varieties are always for sale**
  in the Store scene from the start — one sneaky single-target, one
  double-damage single-target:

  | Variant | Flag | Target | Effect | Price | Uses/raid | Re-arm |
  |---------|------|--------|--------|-------|-----------|--------|
  | **Silent Maw** (sneaky) | `stealth+` | single-hero | Undetectable by any `detect` roll; burst = 50% of the hero's max HP | 130g | 2 | 10g |
  | **Skullsplitter** (brute) | `double` | single-hero | Revealable; **2× a base trap hit** on one hero | 100g | 3 | 15g |

  Both are room-defining (one trap room beats two mid monsters when timed).
  `stealth+` is capped at **1 per dungeon** (§16.1); Skullsplitter is uncapped.
  These anchor the "Kill Floor" strategy (§11.2) and cover two anti-hero
  identities: beat detection (sneaky) and delete-one-target (brute). Cheap
  traps stay detectable; the detect stat stays honest against them, so hero
  `detect` is a real stat, not a dead one.

  > **Renamed (confirmed):** the former AoE masterwork **"Chain Reactor"** is now
  > the single-target brute **"Skullsplitter"** (`double`, 2× a base trap hit) —
  > per the "change one masterwork trap to 2× damage instead of AoE" directive.
  > The whole-room role is now carried by the cheap **gas vent (t4)**, not a
  > masterwork.

- **Detection is a hero stat, not a global rule** (DECIDED §15): every
  **non-dwarf** archetype has a **1–10% `detect`** chance; the **dwarf** is the
  dedicated detector (~75%). On entering a room's threshold, each hero rolls
  `detect` vs trap stealth: pass → the trap is revealed, and **heroes talk —
  a single detection shares the trap with the whole party** (all avoid it from
  then on); fail → silent trigger. Avoidance is local: revealed heroes **step
  around the trap and still walk the room** — `detect` never changes which
  rooms are chosen. `stealth+` masterworks (§9 premium tier) cannot be shared
  or revealed at all.

## 10. Hero AI (the tower-defense side)

- Heroes pathfind toward the Keeper's Hoard, weighted by: distance, danger
  estimate (visible monsters), gold/item lure weight, locked doors, and
  revealed traps. On reaching the Hoard they loot it and **teleport/door out
  instantly** — no exit gauntlet.
- **Per-hero stats:** HP, ATK, Atk Spd, speed, greed (lure weight multiplier),
  and `detect` (trap detection). See archetype table below.
- State machine: `approach → fight → loot → exit (teleport/door)`. Wounded
  heroes may **flee** — a hero that flees before reaching the Hoard steals
  nothing (there is no carried gold to lose; theft happens only at the pile).
  There is **no in-raid level-up step** (levels are fixed at spawn, §6).
- **Kill bounty:** defeating a hero pays `10g × hero level` (see §6) — a flat
  linear payout, so a kill always pays and theft is always worth preventing.
- Wave composition scales per level; **bosses sit on levels 5, 10, 15, and
  20** — each a named Boss Hero with breaking tools (**room destruction, AoE**).
  Bosses do **not** unlock doors — the lock is answered only by the key, or by
  a wizard's 25% pick (§4.1). Defeating the level-20 boss wins the run and
  opens **Rebirth** (§11.1).

### Hero archetypes (levels draw from these)

| ID | Archetype | Role         | HP | ATK | Atk Spd (s) | detect | Trait |
|----|-----------|--------------|----|-----|-------------|--------|-------|
| h1 | Peasant   | fodder       | 20 | 2   | 1.2         | 1%     | Weak; walks into everything |
| h2 | Fighter   | bruiser      | 45 | 5   | 1.0         | 3%     | Melee, balanced — the core damage |
| h3 | Wizard    | glass cannon | 18 | 10  | 0.7         | 10%    | Ranged glass cannon; AoE; the only lock-picker |
| h4 | Cleric    | healer       | 30 | 5   | 0.7         | 4%     | Heals allies for **25% max HP (AoE), once per room** |
| h5 | Dwarf     | tank         | 65 | 4   | 0.8         | 75%    | Tank; the dedicated trap detector |

`Atk Spd (s)` = seconds between attacks (Wizard/Cleric fastest, Peasant slowest).

**Mandatory role coverage:** tank = **Dwarf**, glass cannon = **Wizard**,
healer = **Cleric**. The monster roster mirrors this in §5 (Skeleton/Zombie/
Golem = tank, Wraith/Imp = glass cannon, Shaman = healer).

**Module-ready:** optional fields (`armor`, `resistances`, `statuses`) attach
to this table only when the relevant combat module is enabled (§16.2); the base
statline is unchanged.

**Archetype rarity (wave draw weights — random draws from level 4; level 3 is
the scripted dwarf + peasant):**

| Archetype | Rarity % |
|-----------|----------|
| Peasant   | 20 |
| Fighter   | 30 |
| Wizard    | 20 |
| Cleric    | 20 |
| Dwarf     | 10 |

> Levels 1–2 are **peasants only**.

> Detection is **shared party knowledge** — one success reveals the trap to
> everyone. Non-dwarves are 1–10%; the dwarf is the reliable answer.

### Level scaling (harder every level, 20-level run)

Waves start tiny and ramp slowly. Levels 1–2 are a couple of peasants; level 3
is a single **dwarf + peasant** pair (the dwarf is guaranteed here — one
scripted hint that dwarves find traps); from level 4 waves are **2+ heroes** and
grow. From level 3 the fail state changes from "theft" to "breach with a
majority".

| Levels | Party | Composition sketch          | Theft/hero | Notes |
|--------|-------|------------------------------|-----------|-------|
| 1–2    | 2–3   | Peasants only                | 5–10g     | run safe — theft only |
| 3      | 2     | **Dwarf + Peasant**          | 15g       | dwarf **guaranteed** (the one-time trap hint); majority breach = level lost |
| 4      | 3     | + Fighter                    | 20g       | fighters start appearing |
| **5**  | 3 + **Boss** | Peasant Boss + 2 escorts   | 25g       | boss: 3× base HP |
| 6–9    | 3–5   | + Cleric, Wizard             | 30–45g    | cleric 25% AoE heal; wizard joins L6 (AoE + lock-pick) |
| **10** | 5 + **Boss** | Fighter Boss + 4 escorts   | 50g       | boss phase 2: 2× HP, 2× ATK, AoE melee |
| 11–14  | 5–6   | full roster                  | 55–70g    | dwarves now **random** (10%) |
| **15** | 6 + **Boss** | Dwarf Boss + 5 escorts     | 75g       | boss: 4× HP |
| 16–19  | 6–7   | elite variants               | 80–95g    | elite detect buffs |
| **20** | 7 + **Final Boss** | Wizard Final Boss + 6 | 100g      | 3× ATK, 3× HP. win → Rebirth unlocked |

- **Breach rule (levels 3+):** if **most of the party** (majority of living
  heroes) reaches the Hoard and escapes, the level is lost. Fewer than half =
  partial gold theft only.
- **Rebirth scaling:** the table assumes Rebirth 0. Each Rebirth adds **+1 hero
  to every row** (party sizes stack linearly), while bosses and the vault
  unlocks scale as described in §11.1.
- **Dwarf cadence:** guaranteed at L3 only; from L4 on, dwarves are a random
  draw (10%, §10 rarity). So the trap-detection threat is a rare spike, not a
  permanent answer — revealable traps stay viable most levels.
- Escalation: L2 focus-fire the weakest guard; **L3 the guaranteed dwarf
  arrives** (trap detection enters the game); L4 fighters add real DPS; **L6
  wizard joins** (AoE + the only lock-picker); L5 boss smashes rooms, not locks.
  Bosses at 10/15/20 add one new rule each (adds, room destruction, final
  escalation).

### Rhythm ultimate (active raid input, once per room)

The raid phase is mostly watching — this is the player's one active moment.
When a room's **highest-ATK monster** is charged, a **ready signal flashes**
over that room (once per room, per raid). Pressing **spacebar / clicking** then
**activates** the ultimate and the **timing meter begins**; tap inside the meter
to pick the band. Activation is optional — skipping (or letting the signal
lapse) is a normal attack — but the window only opens while the signal flashes.

**Bands (hit-anywhere-in-bar model):**

| Band | Multiplier | Meaning |
|------|-----------|---------|
| Perfect | **225%** | Centre window — the skill shot |
| Good | **125%** | Band extending out from perfect |
| Baseline | **100%** | Anywhere else on the bar |
| Miss the bar | standard attack | No ultimate this room |

**Perfect-window width scales inversely with monster cost** — chaff is easy,
premium monsters demand precision:

| Monster tier | Cost | Perfect (225%) window | Good (125%) band |
|--------------|------|----------------------|------------------|
| Chaff | ≤25g | 400 ms (easy) | ±400 ms |
| Mid | 26–59g | 250 ms | ±250 ms |
| Elite | ≥60g | **100 ms** | ±150 ms |

- **One activation per room** per raid; the eligible monster is the one with
  the highest ATK (ties → highest cost, then seeded roll). Room composition
  matters: pairing a high-ATK monster with support means only the high-ATK one
  gets the ultimate.
- **Damage:** `ATK × 3 × band` → 3.0× / 3.75× / 6.75× a normal hit. Tune the
  base multiplier, not the bands (bands are the readable promise).
- **Determinism:** timing inputs are recorded as events in the raid log, so
  replays/seeds stay reproducible (`seed + input log`). Skipping is allowed
  and counts as a miss.
- 8-bit presentation: the bar is a chunky pixel gauge over the room, visible
  for ~1 s; no pause, no player character — the dungeon still fights itself
  unless you nail the beat.
- **Streak → overdrive:** each consecutive **perfect** ultimate builds a streak.
  Filling the streak meter charges one **dungeon-wide overdrive** per level (all
  rooms ult at once / a free re-arm). Gives the player a reason to engage every
  room and a comeback lever against a breach spiral.


## 11. Roguelite Meta

- On dungeon wipe: keep **Souls** (meta-currency) = f(rooms built, monsters
  spawned, heroes killed, levels survived).
- Spend Souls on permanent unlocks: new monster types, extra egg slot, starting
  gold, trap re-arm, reinforced entrance door (slows the level's breach clock).
- Run seed visible + shareable (the graph layout is the replay hook).

### 11.1 Rebirth (prestige loop)

- **Trigger:** defeat the level-20 final boss → Rebirth becomes available.
  A run is **20 levels with bosses at 5 / 10 / 15 / 20**; 20 is the win.
- **On Rebirth:** dungeon, gold, and run progress reset; **Souls and unlocked
  content carry over**.
- **Permanent escalation per Rebirth:**
  - **+2 trap types** unlocked (from the locked vault pool).
  - **+2 monster types** unlocked (from the locked vault pool).
  - **+1 extra hero per level** — every wave fields one more body, stacking
	linearly with each Rebirth.
- **Effect:** later Rebirths are richer (more build options) but louder (more
  heroes, more breach pressure) — the difficulty knob scales with the content
  knob. Content pools live in data (`rebirth_vault`), so adding more unlocks
  later is a data edit, not a code change.
- Rebirth count is displayed on the seed card; leaderboard/seed sharing keyed
  on it.

### 11.2 Strategy meta-loops (drafts)

Run-level build strategies. Each is a compounding investment loop with a
signature counterplay. Drafted for playtest; numbers are targets, not final.

**Loop A — "The Kill Floor" (premium traps vs. detectors).**
The anti-detection strat: expensive traps that specifically beat `detect`.

- Core buys: the two masterworks — **Silent Maw** (130g, `stealth+`, single
  target 50% max HP) or **Skullsplitter** (100g, `double`, 2× a base trap hit
  on one hero), plus cheap permanent traps to soften the approach.
- The loop: cheap traps (t1–t3) are **permanent** — they chip every wave that
  walks in, forever, with no re-arm cost. Masterworks sit in the rooms only
  smart parties reach and finish what the chaff started. A dwarf that detects
  nothing pushes his party deeper — confidence becomes the weapon.
- Compounding: place masterworks on the **inbound key-backtrack path** (see
  Loop B synergy) — one expensive trap charges twice, both passes before loot.
- Counterplay: a **dwarf** (10% draw from L4; guaranteed only at L3) reveals
  revealable traps team-wide, so Skullsplitter is the counterable one. **Silent
  Maw (`stealth+`) cannot be detected** — the only answers are tanking it with
  the dwarf/HP or routing around it. Swarms spread single-target hits across
  many bodies; the player must keep re-arming masterworks (10–15g) or they go
  quiet.

**Loop B — "The Roach Motel" (key/lockout backtracker).**
One lock, one key: heroes hit the door, walk back through the gauntlet for the
key, then walk it again inbound. They check in, but they don't get to leave.

- Core buys: the **single** locked door + key room (expensive), plus ghoulish
  traffic furniture: zombie grapples (no retreat), golem door-blocks, webs to
  slow the mid-dungeon trip.
- The loop: every gold spent on *slowdown* pays twice because the key run
  traverses the same rooms twice — and every expensive trap on that route
  charges twice. Looted heroes then teleport out, so this build must win on
  the inbound path: the Hoard must be **past** the lock, not near the exit.
- Anti-detect twist: detection doesn't help when there is no alternative route
  — the one key forces the re-walk regardless of what the dwarf knows.
- Counterplay: no boss unlocks the door, so the only answers are the key (slow,
  gauntlet-charging) or a **wizard's 25% pick** — and the wizard is a fragile
  glass cannon the player can delete. With one key allowed, the build must
  still pivot to raw monsters by level 4 or the lock becomes a speed bump.

**Loop C — "The Hatchery" (egg compounding, detect-immune).**
Monsters beat detectors by not being traps — `detect` does nothing here.

- Core buys: skip traps almost entirely; flood the graph with cheap eggs early
  (each ~½ the cost of the monster it hatches), hatch into reserve monsters by
  level 3, then spend saved gold on quality monsters (mimics, golems).
- The loop: weakest early (eggs incubating during levels 1–2 are dead gold that
  also tie up a monster slot if a raid goes badly — unhatched eggs die on
  wipe), strongest late with a monster roster no wave can "detect" around.
- Mimic tech: disguise monsters as trap chests — bait that fights back, tuned
  to punish any loot-first archetype (peasants, greedy pathing).
- Counterplay: wizard AoE and boss waves; also economic — the player is soft
  for two levels, and from level 3 breach-majority can end the run.

```yaml
meta_loops:
  kill_floor:
	buys: [silent_maw(stealth+), skullsplitter(double), cheap_trap(permanent)]
	beats: [peasants, low_hp_archetypes]
	countered_by: [dwarf_reveals_revealable_traps, tanking_silent_maw, swarm_spread]
	synergy: "place on inbound key-backtrack path (charges twice)"
  roach_motel:
	buys: [locked_door(one_only), key_room, zombie, golem, web]
	beats: [all_detect_archetypes]     # detection useless: no alt route
	countered_by: [wizard_lockpick_25pct, level4_pivot]
  hatchery:
	buys: [egg(half_monster_cost, xN), mimic, golem]
	beats: [detect_stat_is_irrelevant_vs_monsters, loot_first_pathing]
	countered_by: [boss_waves, wizard_aoe, level3_breach_rule]
locks:
  max_per_dungeon: 1
  opener: wizard_only
  pick_chance_pct: 25
  regenerate: after_every_raid
  others: "hard-blocked; must fetch the key and backtrack"
```

**Counter clock.** Each loop's counter is telegraphed by level, so pivoting is a
skill rather than a gotcha: guaranteed dwarf + breach-majority (L3), boss
room-smash (L5), **wizard joins — AoE + the 25% lock-pick** (L6), dwarves become
random draws (L4+), elite detect buffs (L16+). No counter is ever "the boss
unlocks your door."

### 11.3 Rival adventurers (nemesis)

Heroes that **escape** are remembered. An escaped hero is promoted to a named
**rival** with a portrait and a grudge: it returns 2–5 levels later, +1 level
and better gear, and prefers the room that hurt it. Rivals reuse the
deterministic replay data and give long runs a story; killing one for good pays
a boosted bounty.

## 12. Addictive-loop checklist (why it sticks)

- Raid = 1–3 min; full run = 20 levels ≈ 25–40 min; one-more-run restart < 5 sec.
- Gold drains from the Hoard in real time as heroes loot it — the watching
  phase stays tense without input, and the per-room **rhythm ultimate** gives
  one skill-expression beat at a time (easy for chaff, 100 ms for elites).
- **Raid recap ("kill cam"):** after each raid, replay a 10-second deterministic
  highlight from the input log — biggest hit, breach point, near-miss.
- Egg timers create scheduled return hooks *within* a session.
- Graph layouts are shareable/puzzly — screenshot bait.
- Escalation: each level changes one hero rule; bosses at 5/10/15/20 are
  milestone spikes, and Rebirth turns a completed run into a stronger next one.

## 13. Tech Plan (Godot 4.7)

- **Scenes:** exactly **two real scenes** — the **Dungeon scene** (`dungeon.tscn`,
  exists: build + raids) and the **Store scene** (`store_scene.tscn`). Raid sim
  and meta UI are **components/overlays inside those scenes**, not separate
  scenes (`raid_sim.tscn` / `meta_ui.tscn` are at most sub-scenes).
- **Data:** all content tables (§5, §8, §9, §10) live in `data/*.tres` (Godot
  Resources) or JSON — data-driven, not hard-coded, so AI/agents can edit
  balance without touching scenes.
- **Data schema:** one frozen schema per content type (monsters, heroes, traps,
  items, eggs) with a `schema_version`. Combat modules (§16.2) may only **add**
  optional fields; the base schema never changes shape.
- **Determinism:** separate seeded RNG streams per system (`spawn`, `detect`,
  `loot`, `crit`) so tuning one system never invalidates unrelated replays.
- **Balance harness:** a headless CLI sim runs N seeds × fixed build strategies
  and reports per-level breach/win rates; the §16.3 acceptance tests run here.
- **Persistence:** mid-run save/restore (runs are 25–40 min) + versioned seed
  cards (`seed + rebirth + module flags`).
- **Hero budget:** a max-concurrent-hero cap (e.g. 12); Rebirth overflow converts
  to elite upgrades instead of unbounded bodies.
- **Accessibility:** wider-window rhythm mode, input-lag compensation, and
  colorblind-safe ultimate bands (the 100 ms elite window needs an out).
- **Combat modules:** later systems (armor/pierce, slow, elements, paralysis)
  are opt-in modules (§16.2) — `combat.modules.<id>` config flags + files in
  `data/combat/`. The base sim must run and pass tests with all modules off.
- **Tilemap:** `dungeon_tiles.png` with a TileSet resource; creature sheet as
  `SpriteFrames`/AtlasTextures for monsters and heroes.
- **Sim:** deterministic tick simulation (fixed 30 Hz) so replays and seeds work;
  hero pathfinding = A* over the room graph, local movement = simple steering.
  Rhythm-ultimate timing inputs are logged as events (`seed + input log`) so
  replays remain deterministic.
- **Invariants enforced in one place** (`RoomValidator`): ≤2 monsters OR 1 trap,
  hoard reachable, key exists for every lock.

### 13.1 As-built state (decoded from `dungeon.tscn`)

- Two `TileMapLayer`s: main (floors) + `TileMapLayerTop` (wall tops, y-sorted,
  `z_index=2`). Both share one `TileSet` from `dungeon_tiles.png`.
- Current map = **4×3 grid of 12 identical rooms** (~8×6 tiles each, from the
  room-template block at atlas `(2,2)–(6,6)`) with doorway gaps
  (`(2,10)/(4,10)` pairs) between them, surrounded by plain void floor
  (atlas `(16,3)`).
- **Top-left room = hero entrance** (heroes spawn there every raid).
- The sprite at (575, 496) is the **Keeper's loot hoard** (from
  `roguelikecreatures.png`) — not a hero. Heroes steal from it during raids and
  teleport out; **hoard empty or level-3+ majority breach = run over**
  (roguelite wipe).
- Reusable tile inventory (atlas coords @16px):
  - **Stairs** (~17–19, 2–4) → Entrance / Hoard markers
  - **Pit squares** (~20,2 / 22–23, 2–3) → spike pit trap (t1) visual
  - **Round ring + blue portal** (~17–20, 5–6) → incubating-egg visual (an egg
	takes a monster slot; there is no separate nest room)
  - **Chest** (~13, 8–9) → poison chest / mimic disguise
  - **Torch, campfire, barrels, crates, tables, anvil** (~8–15, 8–14) →
	room dressing, egg / chest furniture
  - **Character sprites** (green/red/blue, ~14–16, 10–11) → hero NPCs
	(dungeon sheet already contains hero art, not just `roguelikecreatures.png`)
  - **Pillars, fences, small wall chunks** (left/bottom columns) →
	corridor dressing for purchased corridor links
- Implication: the room-template approach matches the §4 graph model —
  building = stamping room templates + buying corridor links between them.

## 14. Milestones

| M | Deliverable                                        | Done when |
|---|----------------------------------------------------|-----------|
| 0 | Board + tilemap render, room placement             | rooms stamp from templates (test grid exists: 4×3 rooms) |
| 1 | Graph + hero pathfind, loot + teleport-out        | a hero walks Entrance→Hoard, loots, teleports out |
| 2 | Monsters + combat + rhythm ultimate + ≤2-cap validator | slime & skeleton kill a hero; a 225% ultimate lands |
| 3 | Gold economy (lose curve, linear bounties)        | hoard drains; kill bounties = 10g × hero level |
| 4 | Traps, items, bait-weighted routing                | gold pile changes a hero's route; traps dodge locally |
| 5 | Eggs + incubation + reserves                       | egg hatches between levels |
| 6 | Single key/lock + inbound backtrack + wizard pick   | hero backtracks to key, re-walks gauntlet, then loots; lock regenerates next raid |
| 7 | Run structure: 20 levels, bosses 5/10/15/20, Souls meta | full loop, restart in <5 s |
| 8 | Rebirth + content vault (2 traps + 2 monsters, +1 hero/level), balance, juice | rebirth run completes; "one more run" |

## 15. Design Decisions (locked)

- **Corridors:** pure traversal only — nothing placeable in them. Corridors
  themselves are a purchased resource at **one fixed price (15g)** — no
  length/straightness scaling.
- **Locks:** max **one lock + one key** per dungeon. **Only a wizard can pick a
  lock, at ~25% per attempt**; all other archetypes must fetch the key and
  backtrack inbound. **Locks regenerate after every raid** (budget resets each
  level). Bosses never unlock doors — their tools are room destruction and AoE.
- **Trap detection:** every **non-dwarf** archetype has a **1–10% `detect`**
  chance; the **dwarf** is the dedicated detector (~75%, trap-detector tank).
  **Detection is shared knowledge** — if one hero detects a trap, the whole
  party knows and avoids it. **Avoidance is local** — a hero steps around the
  trap but still walks the room; `detect` never reroutes the graph.
- **Rhythm ultimate:** once per room per raid, the room's **highest-ATK
  monster** flashes a **ready signal**; spacebar/click **activates** it and
  starts the **timing meter**. Bands: **225% (perfect) / 125% (good) / 100%
  (baseline)**. Perfect window: chaff 400 ms, mid 250 ms, elite **100 ms**.
  Damage = `ATK × 3 × band`; inputs are logged for deterministic replays.
- **One key/lock max** per dungeon — heroes cannot loop the dungeon forever.
- **No trap disarming — avoidance is enough.** Wizards/bosses cannot remove
  traps; `detect` only lets a hero step around a revealed trap in the same
  room. Traps must be answered by routing, chaff, or tanking them.
- **Looted heroes teleport/door out instantly** — no post-loot backtracking.
  Backtracking exists only for the inbound key run.
- **Lose curve:** levels 1–2 theft only (run safe); levels 3+ a **majority
  breach** loses the level. Hero kill bounties scale **linearly**
  (`10g × hero level`).
- **Theft:** a looting hero steals `5g × hero level` from the Hoard. No carry
  cap, no percent cap — the pile is the only thing touched.
- **No mid-raid leveling:** heroes do not level up during a raid; their level is
  fixed at spawn and drives bounty + scaling.
- **Hero roster:** peasant (weak), fighter (melee balanced), wizard (ranged
  glass cannon, only lock-picker), cleric (25% AoE heal, once per room), dwarf
  (trap-detector tank).
- **Run length:** 20 levels; **bosses at levels 5 / 10 / 15 / 20**; level-20
  victory unlocks **Rebirth** — each Rebirth unlocks **+2 traps and +2
  monsters** from the vault and **+1 hero in every wave** (stacking).
- **Escalation:** each level changes one hero rule. Waves are tiny early: 2–3
  peasants (L1–2), a **guaranteed dwarf + peasant** (L3), then 2+ heroes (L4+).
  From L4 dwarves are a random 10% draw.
- **Traps:** cheap traps (t1–t4) are weak but **permanent**; only masterworks
  are consumable (uses/raid + re-arm). Traps split into **single-hero** (t1–t3)
  and **whole-room, less-per-hero** (t4 gas vent). No disarming.
- **Eggs:** cost ~**½ of the monster** they hatch into, hatch in **1–2 raids**,
  and occupy a **monster slot** while incubating (useless while they do). No
  separate nest room.
- **No loot recovery:** gold leaves only via a hero that reaches the Hoard and
  exits; kills pay bounties only.
- **Two real scenes:** Dungeon + Store (raid sim / meta UI are overlays).
- **Graph archetypes:** The Gauntlet (linear, max exposure) vs. The Labyrinth
  (branching, splits the party).
- **Rivals:** escaped heroes return as named rivals, stronger, with a grudge.
- **Items:** monster equipment (1 per monster), not room loot — heroes never
  pick them up and kills drop nothing.
- **Trap chests:** openable props (e.g. the Poison chest) — heroes **do** open
  these and eat the payload. Distinct from monster equipment. The Mimic
  disguises itself as one.

## 16. Later-Iteration Complexity (proposals, not locked)

### 16.1 Premium trap audit (current state)

**What the plan currently says:** base traps t1–t4 (spike pit, arrow wall,
boulder, gas vent) are **permanent** and low-impact; **t4 gas vent is the only
whole-room trap** (less damage each). Two masterworks always for sale —
**Silent Maw** (130g, `stealth+`, single target 50% max HP, 2 uses) and
**Skullsplitter** (100g, `double`, single target 2× a base hit, 3 uses). No
disarming.

**Gaps to close before adding more trap types:**

1. **Numbers are now specified for both varieties** (Silent Maw 130g/2 uses/
   10g re-arm; Skullsplitter 100g/3 uses/15g re-arm). Keep them room-defining:
   one trap room must beat two mid monsters when timed.
2. **`stealth+` is the strongest flag in the game.** Shared detection (§9)
   makes anti-detect traps more valuable, and nothing counters `stealth+`
   except chaff-drain. Cap enforced: **max 1 stealth+ trap per dungeon** (2 at
   Rebirth 2+).
3. **Two varieties now cover two identities** — sneaky single-target (beats
   detection) and brute single-target (delete one hero fast). Later premium
   variants should add *different* identities: elemental, armor-ignoring,
   status (slow/stun), zone control. The whole-room role is already served by
   the cheap **gas vent (t4)**, so masterworks can stay single-target.
4. **Room-cap asymmetry** (1 trap vs 2 monsters) means traps should be
   *burstier*, not grindier — cooldown-based DoT traps (gas vent) are the
   exception and should be the cheapest whole-room archetype.
5. **Boulder is the only corridor-facing trap** — keep it; it's the exception
   that makes corridors matter without placing content there.

### 16.2 Combat module contract (opt-in, data-driven)

Every later combat system is a **self-contained module**, off by default. The
base game (M0–M8) runs with all modules disabled. A module:

- flips on via one config entry (`combat.modules.<id> = true`),
- lives in `data/combat/<module>.json`,
- attaches through a single sim hook (`damage_calc`, `speed_calc`,
  `status_apply`), and **never mutates base tables** — it only adds optional
  fields (`armor`, `resistances`, `damage_type`, `statuses`).
- ships with its own acceptance test and can be toggled per-run.

**Module matrix**

| Module | Depends on | Hook | Optional fields | Priority |
|--------|-----------|------|-----------------|----------|
| `status_engine` | — | `status_apply` | `statuses[]` | 0 — foundation |
| `armor_pierce` | — | `damage_calc` | `armor`, `pierce` | 1 |
| `slow` | `status_engine` | `speed_calc` | `slow_pct`, `slow_ms` | 2 |
| `elements` | `armor_pierce` | `damage_calc` | `damage_type`, `resistances` | 3 |
| `paralysis` | `status_engine` | `status_apply` | `stun_ms`, `stun_icd_ms` | 4 |

**Status schema (inside `status_engine`):**
`{ id, duration_ms, stack_rule: refresh | stack | immune, tick_ms, icon,
resist_stat }`. Statuses tick in fixed order at 30 Hz. Slow, burn/poison, and
stun are all payloads; no bespoke code per effect.

### 16.3 Module specs

**`armor_pierce` — flat armor, keyword pierce**
- `armor`: 0–15, flat reduction, min 1 damage per hit.
- `pierce`: keyword (not a stat) on 2–3 units/traps (Imp, boss, one trap);
  ignores armor entirely. **AP is deliberately not a stat** — attack power is
  already ATK, and armor penetration as a keyword avoids a second scaling
  number on every unit.
- Integration: monster table (§5), hero table (§10), trap table (§9).
- Acceptance: armored Golem takes chip damage from peasants; Imp's pierce
  ignores it. Player can read both on the unit card.

**`slow` — first status module, safest CC**
- `slow_pct` 20–40%, `slow_ms` 2000–3000; stacks refresh up to a 40% cap;
  affects move + attack speed; visible snowflake/clock icon.
- Integration: Spider web (m5), gas vent (t4), future frost traps. Works on
  heroes and monsters symmetrically.
- Acceptance: slow never removes control — a slowed hero still acts; sim
  remains deterministic.

**`elements` — four tags, resistance model**
- `damage_type` ∈ {physical, fire, frost, poison};
- `resistances` per unit: weak (1.5×) / normal (1×) / resistant (0.5×), no
  immunities;
- Retrofit: dragon whelp = fire, gas vent = poison, wraith = frost.
- Integration: monster/hero/trap tables + enemy cards show one icon;
  wave composition telegraphs element before the raid.
- Acceptance: a fire-heavy roster visibly struggles vs. frost-resistant
  waves; the UI explains it without tooltip archaeology.

**`paralysis` — last, tightly capped**
- `stun_ms` 500–1500, `stun_icd_ms` ~8000, diminishing returns on repeats,
  bosses immune, only one premium trap/boss mechanic may apply it.
- Integration: status engine only; never a baseline monster attack.
- Acceptance: no perma-lock possible in a 30 s sim; stun is a punctuation
  mark, not a strategy.

**Balance warnings**
- Armor + healer in a 2-slot room can become unkillable; cap armor stacking and
  keep heals short/flat (Shaman 3 HP/s already).
- Elements multiply the balance surface (4 tags × 17+ units). Keep resistances
  coarse and data-driven; don't do immunity charts.
- Any CC needs a **resistance stat** on heroes/monsters before it ships, or the
  rhythm ultimate becomes the only counterplay.
- Do not add these until the core 20-level loop + Rebirth is proven (M8+).
  Each module roughly doubles playtest combinations; that's why each is
  independently toggleable.

---

## 17. Open Questions

- Balance: is `5g × hero level` the right theft constant, and do the tiny early
  waves (2–3 peasants) + linear bounties give enough income to build a real
  dungeon by the L5 boss?
- Is one key/lock enough mid-run exposure by level 4, now that the only
  shortcuts are the key or a wizard's 25% pick (and locks regenerate each raid)?
- Rhythm ultimate: is once per room **per raid** the right reset (current), or
  should a room recharge it once per level so long runs keep the beat?
- Rebirth vault: how many total trap/monster types should exist for N rebirths,
  and does +1 hero/wave need a cap before runs become unwinnable?

---

### Machine-readable summary (for AI collaborators)

```yaml
game: reverse-dungeon-2
engine: godot-4.7-gl-compatibility
perspective: topdown-8bit
player_character: false
core_invariants:
  - "room.contents: monsters<=2 XOR traps==1 (items equip to monsters, 1 per monster; an incubating egg uses a monster slot)"
  - "graph.hoard must be reachable from graph.entrance (top-left room)"
  - "at most 1 locked door + 1 key room per dungeon; every lock has a key"
  - "raid is winnable by heroes (soft-lock -> hero retreat + player warning)"
  - "heroes that loot the hoard teleport/door out instantly (no post-loot backtrack)"
  - "trap avoidance is local (step around trap, same room); never graph rerouting"
  - "lose: hoard emptied, OR level>=3 and majority of party breaches"
phases: [build, raid, results, store_scene]
economy:
  single_pool: "hoard == player gold (build costs and theft drain the same pile)"
  hero_leveling: false   # heroes do NOT level up mid-raid; level fixed at spawn
  theft: "5g * hero level per looting hero (no carry cap, no percent cap)"
  lose_curve: "levels 1-2 theft only (run safe); levels 3-20 majority breach = level lost"
  kill_bounty: "10g * hero level per hero; wave total = 10g * level * kills (linear)"
  loot_recovery: none   # gold leaves only via a hero that reaches the hoard and exits
  refunds: "sell room/monster/trap -> ~50% gold back"
  diegetic_store: false  # store is a separate scene, heroes never shop
  costs:
	start_gold: 100
	room: 25
	corridor: 15            # fixed; no length/straightness scaling
	reinforced_door: "+20 over a normal door link"
	lock_and_key: 60        # the one allowed lock + its key room
	egg: "~half the cost of the monster it hatches into; uses a monster slot"
	traps: {spike_pit: 20, arrow_wall: 30, boulder: 40, gas_vent: 35}
	trap_rearm: {silent_maw: 10, skullsplitter: 15}
  trap_hits: {spike_pit: 25, arrow_wall: 35, boulder: 45, gas_vent: "10/s x3s (whole room)"}
run:
  levels_per_run: 20
  bosses_on: [5, 10, 15, 20]
  on_fail: "hoard emptied or majority breach -> keep souls -> restart"
rebirth:
  trigger: "defeat level-20 final boss"
  per_rebirth: {unlock_traps: 2, unlock_monsters: 2, extra_heroes_per_wave: 1}
  carries_over: [souls, unlocked_content]
  resets: [dungeon, gold, run_progress]
heroes:
  roster: [peasant, fighter, wizard, cleric, dwarf]
  roles: {tank: dwarf, glass_cannon: wizard, healer: cleric, bruiser: fighter, fodder: peasant}
  stats:   # hp, atk, atk_spd_s, detect_pct
	peasant: {hp: 20, atk: 2, atk_spd_s: 1.2, detect_pct: 1}
	fighter: {hp: 45, atk: 5, atk_spd_s: 1.0, detect_pct: 3}
	wizard:  {hp: 18, atk: 10, atk_spd_s: 0.7, detect_pct: 10}   # only lock-picker (25%)
	cleric:  {hp: 30, atk: 5, atk_spd_s: 0.7, detect_pct: 4, heal: "25% max HP AoE, once per room"}
	dwarf:   {hp: 65, atk: 4, atk_spd_s: 0.8, detect_pct: 75}
  rarity_pct: {peasant: 20, fighter: 30, wizard: 20, cleric: 20, dwarf: 10}
  dwarf_cadence: "guaranteed at L3 only; random 10% draw from L4+"
  levels_1_2: peasants_only
  level_up_mid_raid: false
monsters:
  roster: [slime, bat, skeleton, goblin, spider, zombie, wraith, golem, mimic, dragon_whelp, shaman, imp]
  roles:
	tank: [golem, zombie, skeleton]
	glass_cannon: [wraith, imp]
	healer: [shaman]
  slime_rule: "if sole monster in room at end of a level (day), splits into 2 at next build (cap applies)"
  atk_spd_s: {slow: 1.2, med: 1.0, fast: 0.7}   # mirrors hero table; per-monster column in §5
  goblin: "fast, low-ATK harasser (former gold-thief trait removed)"
detection:
  non_dwarf_pct: [1, 10]     # inclusive range across archetypes
  dwarf_pct: 75              # dedicated detector
  shared_knowledge: true     # one detection reveals to whole party
  avoidance: "local (same room); never graph rerouting"
  undetectable: ["stealth+ masterworks"]
rhythm_ultimate:
  trigger: "ready signal flashes on room's highest-ATK monster; spacebar/click activates; timing meter then runs; once per room per raid"
  bands_pct: {perfect: 225, good: 125, baseline: 100}
  perfect_window_ms: {chaff: 400, mid: 250, elite: 100}
  good_band_ms: {chaff: 400, mid: 250, elite: 150}
  damage_formula: "ATK * 3 * band"
  miss: "standard attack only"
  determinism: "timing inputs logged (seed + input log)"
masterworks:
  varieties_for_sale: [silent_maw_sneaky, skullsplitter_brute]
  silent_maw: {flag: stealth+, target: single_hero, price: 130, uses_per_raid: 2, rearm: 10, effect: "single target 50% max HP"}
  skullsplitter: {flag: double, target: single_hero, price: 100, uses_per_raid: 3, rearm: 15, effect: "2x a base trap hit on one hero"}
  renamed_from: chain_reactor   # was AoE; now single-target 2x damage
  stealth_plus_cap_per_dungeon: 1
traps:
  cheap: "t1-t4 permanent, cooldown-gated, low impact (weak, not consumable)"
  prices: {t1_spike_pit: 20, t2_arrow_wall: 30, t3_boulder: 40, t4_gas_vent: 35}
  families:
	single_hero: [t1_spike_pit, t2_arrow_wall, t3_boulder]
	whole_room_less_each: [t4_gas_vent]
  trap_chests: "openable props (poison chest) heroes DO open; not monster equipment; Mimic disguises as one"
  masterworks: "limited uses per raid, re-armed between raids"
scenes: [dungeon, store]   # exactly two real scenes; raid sim + meta UI are overlays
architecture:
  rng_streams: [spawn, detect, loot, crit]   # independent seeded streams
  balance_harness: "headless CLI: N seeds x fixed strategies -> per-level breach/win rates"
  persistence: "mid-run save/restore + versioned seed cards (seed + rebirth + module flags)"
  hero_budget_cap: 12   # rebirth overflow -> elite upgrades
  data_schema_versioned: true
  accessibility: "wide-window rhythm mode, input-lag compensation, colorblind-safe bands"
graph_archetypes:
  gauntlet: "long linear; max exposure; key-backtrack charges twice"
  labyrinth: "branching; splits party for easier kills; more routes to hoard"
counter_clock: {guaranteed_dwarf: 3, breach_majority: 3, dwarves_random_from: 4, boss_room_smash: 5, wizard_aoe_and_lockpick_25pct: 6, elite_detect: 16}
monsters_veterans: "survive 3 levels -> veteran pip (+10% HP + trait), max 2"
rivals: "escaped heroes return as named rivals 2-5 levels later, +1 level, grudge; boosted bounty on permakill"
streak_overdrive: "consecutive perfect ults charge one dungeon-wide overdrive per level"
future_systems:
  modules_off_by_default: true
  contract: "data/combat/<id>.json + combat.modules.<id> flag + one sim hook"
  modules:
	status_engine: {depends: [], hook: status_apply, priority: 0}
	armor_pierce: {depends: [], hook: damage_calc, priority: 1}
	slow: {depends: [status_engine], hook: speed_calc, priority: 2}
	elements: {depends: [armor_pierce], hook: damage_calc, priority: 3}
	paralysis: {depends: [status_engine], hook: status_apply, priority: 4}
  status_schema: {id: string, duration_ms: int, stack_rule: [refresh, stack, immune], tick_ms: int, icon: string, resist_stat: string}
  armor: "flat reduction 0-15, min 1 damage"
  ap: "not a stat; use pierce keyword on 2-3 units/traps"
  elements: [physical, fire, frost, poison]  # resistance tags: weak/normal/resistant
  paralysis: "0.5-1.5s, 8s ICD, diminishing, bosses immune"
  earliest_milestone: M8
tick_rate_hz: 30
sim: deterministic, seed-driven
art:
  tiles: dungeon_tiles.png   # 23x24 tiles @16px; room templates, stairs, pit,
							 # portal, chest, furniture, hero sprites (see 13.1)
  creatures: roguelikecreatures.png  # 8x9 sprites @16px
  credit: "@JoeCreates (see credit.txt)"
content_tables: [monsters(12+rebirth_pool), traps(4 + 2 masterworks + rebirth_pool), items(3, monster-equipped), heroes(5), eggs(pool, ~half monster cost, uses a monster slot)]
decisions:
  - "role coverage mandatory: >=1 tank, >=1 glass cannon, >=1 healer per side"
  - "slime: splits after surviving a level alone in its room"
  - "corridors: traversal only, purchased connections at one fixed price (15g); no length scaling"
  - "trap detection: per-hero chance (non-dwarf 1-10%, dwarf 75%); shared party knowledge; local avoidance only"
  - "no trap disarming — avoiding a revealed trap is the only counter"
  - "locks: max 1 lock+key; only a wizard can pick (25%); locks regenerate after every raid; no boss door-unlock; inbound backtrack only (pre-loot)"
  - "rhythm ultimate: once per room, highest-ATK monster, 225/125/100% bands, 100ms elite perfect window"
  - "each level changes one hero rule (escalation: 2-3 peasants L1-2, guaranteed dwarf+peasant L3, 2+ heroes L4+, dwarves random 10% from L4)"
  - "heroes do NOT level up mid-raid; level is fixed at spawn"
  - "kill rewards scale linearly with level: 10g x hero level"
  - "theft: each looting hero steals 5g x hero level from the hoard; no carry cap"
  - "traps: single-hero (t1-t3) vs whole-room-less-each (t4); prices 20/30/40/35g; masterworks: Silent Maw (stealth+, single) and Skullsplitter (double, single, 2x base hit)"
  - "trap chests are openable props (poison chest) heroes open; not monster equipment"
  - "eggs cost ~half the monster they hatch into; hatch in 1-2 raids; occupy a monster slot while useless (no nest room)"
  - "late combat systems are opt-in modules; base game ships with all off"
  - "cheap traps are weak but permanent; only masterworks are consumable (uses + re-arm)"
  - "two real scenes: Dungeon + Store (raid sim / meta UI are overlays)"
  - "ult flow: ready signal -> spacebar/click activates -> timing meter; eligible = highest-ATK monster"
  - "no loot recovery; heroes steal only at the hoard and exit immediately"
  - "escaped heroes become named rivals (nemesis), returning stronger"
  - "graph archetypes: Gauntlet (linear) vs Labyrinth (branching)"
  - "items are monster equipment (1 per monster), not room loot"
  - "20 levels; bosses on 5/10/15/20; rebirth = +2 traps, +2 monsters, +1 hero/wave"
milestone_count: 9  # M0..M8, see §14
```
