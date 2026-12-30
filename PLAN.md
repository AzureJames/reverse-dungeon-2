# REVERSE DUNGEON 2 â€” Game Plan

> A dungeon manager / tower defense / roguelite where YOU are the dungeon.
> There is no player character. Heroes invade your dungeon and you kill them with it.

**Engine:** Godot 4.7 (GL Compatibility renderer, already configured)
**Art:** 16Ã—16 tiles â€” `dungeon_tiles.png` (23Ã—24 tiles), `roguelikecreatures.png` (8Ã—9 sprites). Credit: monsters tiles by @JoeCreates (see `credit.txt`).

---

## 1. Pitch (one paragraph)

You inherit a pathetic hole in the ground with one room and a pile of gold
(the Hoard â€” your health bar).
Adventurers raid it. You open rooms, wire them together with connections, stock them
with monsters, traps, and items, and let the dungeon do the killing. Every raid is a
tower-defense wave you must *architect* â€” and the building system is the weapon:
door lockouts, forced loops, and key rooms that make heroes walk your gauntlet twice.
Die, keep meta-progression, go deeper.

## 2. Design Pillars

1. **No player character.** The dungeon is the character. All interaction is
   build-mode (placement, connections) and raid-mode â€” watching the sim, with
   one active moment: the **rhythm ultimate** (Â§10). Your gold visibly drains
   as heroes loot the Hoard.
2. **The graph is the game.** Rooms and their corridors form a graph. Routing
   heroes through it (or trapping them in it) is the core puzzle.
3. **Every raid is a run.** Short raids (1â€“3 min), runs of N raids, instant restart.
   Roguelite death = dungeon wiped, not run over.
4. **Cheap eggs, delayed power.** The economy tempts you to buy cheap eggs now that
   hatch into monsters later â€” an investment curve that creates tension.
5. **8-bit clarity.** One screen, readable at a glance, chunky pixels, no UI soup.
   All visible text is at least **12px** â€” the monster-row body size â€” and is
   rasterized at **3Ã— glyph oversampling** (project face, HUD body face, and the
   default sans face used by dungeon room labels/tooltips), so copy stays crisp
   without rescaling the layout.

## 3. Core Loop

```
â”Œâ”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”   â”Œâ”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”   â”Œâ”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”
â”‚ BUILD PHASEâ”‚â”€â”€â–¶â”‚ RAID PHASE â”‚â”€â”€â–¶â”‚ RESULTS    â”‚
â”‚ place room â”‚   â”‚ heroes walkâ”‚   â”‚ loot,kills â”‚
â”‚ wire links â”‚â—€â”€â”€â”‚ (sim runs) â”‚   â”‚ damage doneâ”‚
â”‚ buy stock  â”‚   â”‚            â”‚   â”‚            â”‚
â””â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”˜   â””â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”˜   â””â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”˜
		â–²                                 â”‚
		â””â”€â”€â”€â”€â”€â”€ next raid (harder wave) â—€â”€â”€â”˜
```

- **Build phase:** paused, top-down editor in the Dungeon scene. Placement and
  connections cost gold (the Hoard); the same board and sidebar return after
  every raid, so shopping is part of BUILD.
- **Raid phase:** heroes spawn at the top-left entrance, pathfind through your
  graph, fight/flee/die, and loot the Hoard as they go.
- **Results phase:** a short read-only recap with a **CLICK TO CONTINUE**
  prompt. It stays fully visible until a click/Space, fades to black over **2 s**,
  then the same BUILD board and sidebar return with the next wave armed â€” there
  is no store phase, Continue button, or Back step.
- **Between raids:** BUILD is the shop: spend gold on corridors, **Buy Monster**
  cards on the Monsters tab, **Buy Egg** cards in the egg section of the Monsters tab, traps, and items
  from the sidebar; Souls-gated stock stays in its normal Monsters/Traps row and
  takes Souls on the first click for a permanent session unlock. Vault cards and
  the seed/outcome readout live in an **UNLOCKS** drawer, never a stock tab.
- **Run structure:** a run = **20 levels**, with **bosses at 5 / 10 / 15 / 20**.
  Level 20 is the final boss and wins the run (Â§11.1). Fail (Hoard emptied; the
  level-3+ majority breach is currently disabled in the build) â†’ run over;
  **Souls** carry over and unlock options, not power.

## 4. Dungeon Graph & Building

### 4.1 Rules

- The dungeon is a **graph of rooms linked by purchased corridors** (Â§4.3).
  **Corridors are the only connections â€” there is no general door.**
- Every room has **at most 4 monsters OR 1 trap** (hard invariant â€” never both,
  never 5 monsters). Enforced in code (`RoomValidator`), not just UI.
- **The board is 12 rooms, fixed for the whole run.** The room slots already
  exist; buying the corridor across the **gap between two adjacent rooms**
  unlocks a sealed endpoint for content placement. Buying a gap between two open
  rooms adds a **routing shortcut** instead. You do not need to stock it â€” gold
  is the limiter, so 6â€“9 stocked rooms is a normal mid-run board (Â§4.3, Â§6.1).
- **Starting layout:** a **zigzag stair-step** (rooms 0, 1, 5, 6, 10, 11, 15)
  starts **open and connected** as a free path from the Entrance to the Hoard,
  going one room right, then alternating down/right. The other nine rooms start
  sealed; one 15g gap purchase opens each (Â§4.3, Â§6.1).
- The **Entrance** always exists and sits at the **top-left room** of the board
  (fixed position). Heroes spawn there.
- The **Hoard** (the keeper's loot hoard) always exists and must be reachable
  from the Entrance. Heroes who reach it **steal loot, then teleport out
  instantly** â€” there is no loot-carrying return trip. Run is lost when the
  hoard is emptied, or (from level 3) when **most of the party breaches**
  your defenses (Â§6, Â§10; temporarily disabled in the build).
- **One key, one lock (signature mechanic):** the dungeon holds **at most one
  locked door bound to one Key Room** â€” heroes can't be sent running around
  forever. Heroes who hit the lock must **backtrack** to the Key Room and
  re-walk the inbound gauntlet *before* the Hoard; the backtrack doubles their
  exposure on the way in, and ends the moment they loot (instant escape).
  - **Only a wizard can pick the lock** â€” and only with a **~25% chance per
	attempt**. Every other archetype is hard-blocked and must fetch the key.
	(The wizard is the glass cannon, so the party pays a body for the shortcut.)
  - **Locks regenerate after every raid:** a picked or key-opened lock is
	re-locked at the start of the next build phase. The one key/lock budget
	therefore resets each level â€” you never permanently "use up" the mechanic.
  - **Placement:** the **60g pair** takes two clicks from the LOCK + KEY card:
	the first puts the lock on a corridor that is
	**already built** â€” the door is not a link purchase. The **Key Room** is
	placed by the second click of the LOCK + KEY card: an open, non-fixed room
	on the entrance side (reachable from the Entrance without crossing the door).
	The Key Room is a player choice, not auto-selected.
	The key is a **free marker** â€” it takes no monster or trap slot â€” so a Key
	Room follows the normal room content rules (Â§4.2), including a trap or a
	full guard room.
  - **Pick:** the wizard's roll is **deterministic from the run seed**, one
	attempt when it first reaches the door. A picked or keyed lock opens **for
	the whole party for the rest of that raid**; bosses never pick.

### 4.2 Room types

| Room type    | Contents allowed (monsters/traps only) | Notes |
|--------------|----------------------------------------|-------|
| Entrance     | nothing (fixed)                   | Top-left room; heroes spawn here. |
| Hoard        | keeper's loot (fixed)             | Heroes steal from it; empty = run lost. |
| Corridor     | 0 contents (traversal only)       | Purchased gap between adjacent rooms; opens a sealed endpoint or adds a routing shortcut (Â§4.3). |
| Monster room | â‰¤4 monsters                       | Standard combat room. An **incubating egg occupies one monster slot**. |
| Trap room    | exactly 1 trap                    | Silent until triggered. |
| Key room     | normal content (â‰¤4 monsters XOR 1 trap) | Max 1 key/lock per dungeon; the key is a free marker and uses no slot. |

This table is the **monster/trap cap** and nothing else. Items (Â§8) are
**equipped to monsters**, never to rooms, and are never counted here. **Eggs
(Â§7) are not a room type** â€” an incubating egg just takes up a monster slot.

### 4.3 Corridors & connections

- **Corridors are pure traversal:** heroes pass through them; nothing can be
  placed in them (no monsters, traps, or items â€” see Â§4.2 Corridor row).
  Corridors are **two-way** (the key backtrack needs the return trip), and they
  are the connective tissue, not content. (DECIDED Â§15)
- **Corridors are purchased by edge:** a corridor link is bought in the **gap
  between two specific adjacent rooms** at **one fixed price (15g)**. At least
  one endpoint must already be open, so every purchase grows from the reachable
  board. Corridors have a **single fixed length and cost** â€” no scaling for
  length or straightness. One clean gold sink, one predictable number to plan
  around. This is the main early-game gold sink. In BUILD every legal gap is a
  **tinted click target** with a pulsing dashed seam and a **+15g** plate, so it
  reads as purchasable before the tutorial hint appears.
- **Corridors unlock rooms:** buying a gap with one sealed endpoint opens that
  room for content placement. The room slot itself is already on the board â€”
  there is no separate room purchase. Buying a gap between two **already open**
  rooms adds a **routing shortcut** (a loop), which is how the Labyrinth
  archetype gets its branching routes. The starting top-row/right-column L is
  pre-connected for free; only further gaps cost gold. Layout order is
  therefore a spend order: pay for the route, then pay for the monsters or trap
  that hold it.
- **Corridors and the lock can be sold in BUILD:** a built link refunds **50%
  of its 15g price (7g)** through the same forged **SELL** hover/pin affordance
  as monsters and traps. A corridor carrying the one locked door cannot be sold
  as a link while locked; its forged button instead reads **SELL LOCK 60g** and
  sells the lock + key pair at a **100% refund**, leaves the corridor built,
  clears the Key Room marker, and immediately **re-arms the LOCK + KEY card** so
  the pair can be placed elsewhere. Corridor sales are disabled for any non-locked
  link whose removal would leave the Entrance without a board path to the Hoard
  or the Key Room (the locked door still counts as a link once the key is
  fetched). Rooms stay open; only the link disappears. An isolated room keeps
  whatever it already holds but **refuses new monsters, eggs, traps, and items**
  until another corridor reconnects it.
- **Board cap is 12 rooms, fixed** (no depth growth): the 4Ã—3 board is the whole
  board for all 20 levels. The cap is **not** the constraint â€” gold is. With
  monster/trap/upgrade prices doing the limiting, 12 rooms is comfortably more
  than a run can fill (Â§6.1, Â§17).
- **Validator invariants** (one `RoomValidator`): the Hoard is reachable from the
  Entrance, and the Key Room is reachable **without crossing the one lock**.
  There is no soft-lock state to warn about â€” with no general doors and a fixed
  board, the graph can't be walled off, and corridor sales run the same
  reachability guard before removing a link.
- **Two build identities (graph archetypes):** **The Gauntlet** â€” a long linear
  path that maximizes exposure and makes the key-backtrack charge every room
  twice; **The Labyrinth** â€” branching routes that split the party for easier
  kills but open more ways to the Hoard. Each has a signature counter, so the
  shape you choose is a real decision, not just a bigger grid.

## 5. Monsters

Data-driven from one roster table (sprites from `roguelikecreatures.png`, 8Ã—9
sprites â†’ 72 monster frames available; 16 types in the shipped roster). **Role coverage is
mandatory:** every roster must include at least one tank, one glass cannon, and
one healer (same rule for heroes, Â§10).

| ID | Name        | Role        | HP  | ATK | Speed | Atk Spd (s) | Regen/s | Trait                                   | Cost |
|----|-------------|-------------|-----|-----|-------|-------------|---------|-----------------------------------------|------|
| m1 | Slime       | growth      | 25  |  4  | slow  | 1.2 | 1.0 | If it survives a level (day) alone in its room, splits into 2 | 25 |
| m2 | Bat         | harasser    | 30  |  5  | fast  | 0.7 | 1.0 | Flies a random path through unlocked rooms | 40 |
| m3 | Skeleton    | fighter     | 65  |  8  | med   | 0.7 | 1.0 | Revives once if room not cleared        | 100 |
| m4 | Goblin      | harasser    | 15  |  3  | fast  | 0.7 | 0   | Fast, low-ATK harasser                  | 10 |
| m5 | Hyenafolk   | harasser    | 110 | 22  | fast  | 0.7 | 1.5 | Powerful, fast fighter                  | 400 |
| m6 | Spider      | controller  | 30  |  6  | med   | 1.0 | 1.5 | Webs hero: slow in this room            | 67 |
| m7 | Frank       | tank        | 130 |  8  | slow  | 1.2 | 4.5 | Grapples: hero can't retreat            | 170 |
| m8 | Seer        | glass cannon| 105 | 13  | fast  | 0.7 | 1.0 | Phases: 50% dodge; ranged (evasive, high damage)| 380 |
| m9 | Golem       | tank        | 255 | 14  | slow  | 1.2 | 2.5 | Blocks the room's exit until killed     | 600 |
| m10| Mimic       | trap        | 85  |  9  | med   | 1.0 | 1.5 | Disguises as a **trap chest**; innate hero **lure** (Â§8, Â§10) | 190 |
| m11| Dragon whelp| artillery   | 580 | 47  | med   | 1.5 | 5.0 | Room-scale burn, unlocks via egg only   | 1818* |
| m12| Shaman      | healer      | 100 |  5  | med   | 1.2 | 1.5 | With a non-shaman monster in its room, heals every such ally for its ATK instead of attacking; alone/with only shamans it attacks | 265 |
| m13| Satan       | glass cannon| 60  | 16  | fast  | 1.0 | 1.5 | Ranged; hits from the back row          | 300 |
| m14| Magician    | wizard       | 45  |  7  | med   | 0.9 | 0.5 | Ranged; hits from the back row          | 120 |
| m15| Ghost       | harasser    | 60  |  7  | med   | 1.0 | 3.5 | Grapples: hero can't retreat; roams     | 200 |
| m16| Blue Dragon | artillery   | 1500| 201 | med   | 2.0 | 9.0 | Room-scale burn; Souls-gated direct stock | 2500 |

\* Dragon whelp is **egg-only**: its 1818g is the value used for egg pricing
(Â§7; 55% â†’ **1000g**), never a direct store purchase.

Table names are the **display names**; the data ids stay stable so art and
saves keep pointing at the same rows (**m13 `imp` reads Satan**, **m5
`goblin_chief` reads Hyenafolk**, **m7 `zombie` reads Frank**).

\*\* Blue Dragon is **direct stock** (not egg-only) but starts **Souls-locked**:
its `unlock_blue_dragon` row costs **21 Souls** (Â§11), after which it is bought
for **2500g** like any other monster. It is the roster's top body and the only
row priced above the egg-only whelp.

Every monster row also stores **base `armor` and `pierce` fields** in
`data/monsters.json`: all 16 rows have `armor: 0`, and **Hyenafolk, Seer,
Dragon Whelp, Blue Dragon, and Ghost** carry base `pierce: true` (the other
eleven are `false`). The M9 armor tuning gave the 11 non-piercing rows
**+1 ATK**; later playtest tuning sets the current values in the table above
(Skeleton 8, Spider 6, Frank 5), while the five piercing rows keep their ATK. `armor` is an integer
**percent** reduction (0â€“100, Turtle Knight uses 65 on the hero side) and
`pierce` ignores armor; both always apply through the one `damage_calc` hook. The
`armor_pierce` module is **on by default** and may override them on raid
instances (Â§16.2) but never rewrites this table.

`Atk Spd (s)` is per row (seconds between attacks). Most rows follow
**slow = 1.2 s, med = 1.0 s, fast = 0.7 s**; **Magician (med 0.9 s), Satan (fast
1.0 s), Dragon whelp (med 1.5 s), and Blue Dragon (med 2.0 s)** are the current
exceptions.

**Ranged vs melee:** **Satan** and **Magician** are ranged and hit any target
anywhere in their room, including before the room-centre fight begins; every
other monster is melee and must close to within **32px (two tiles)** of its
target, spending a tick to step toward it until in range. The hero side mirrors
this: the **Wizard** is ranged, every other archetype is melee (Â§10).

`Regen/s` is passive self-heal **during a raid**: a living monster regains that
many HP each second, capped at max HP. Fractions carry between seconds (**0.5
HP/s = 1 HP every 2 s**); a downed monster never regenerates. **Every monster
returns to full HP during the next BUILD** â€” downed or merely wounded â€” so no
wound carries between raids. This is separate from the Shaman's flat room heal:
with a non-shaman monster in its room, the Shaman spends its attack tick healing
**every such ally for its ATK** (capped at max HP), mirroring the Cleric; alone
or with only other Shamans it attacks normally.

`single_ult` is the per-row **weak-ult flag** (default false): **Slime, Bat,
Goblin, Skeleton, and Spider** are `true` and their descriptions end with **Weak
ult.** They fire the **bar only**; every other monster fires the full **circle Ã—
bar** (Â§10).

- **Room cap:** â‰¤4 monsters/room. Four slots let cheap bodies stack as chaff and
  item carriers, so a room's power budget is **gold, not slots** â€” the price
  ladder (Â§6.1) is what retires chaff. *(Raised 2â†’4 by directive; wave and trap
  balance have not been re-tuned for four-body rooms â€” flagged.)*
- **The price ladder is the progression.** With no levelling (Â§15), power comes
  from a bigger body: the roster runs **10g chaff â†’ 2500g Souls-gated boss** (a
  250Ã— spread). Cheap bodies stay useful as item carriers and chaff; the expensive
  tail is the late-run purchase, which is what soaks late bounty income (Â§6.3)
  instead of letting the 12-room cap cap your wallet.
- **Cheap tier must trade (L1â€“3):** the onboarding window (Â§6.2) must be
  winnable with a pair of cheap monsters â€” L1's cheapest clears are
  **slime + slime (50g)** and **slime + bat (60g)**. A *single* cheap body loses
  to a pair of peasants by design: the second body is the purchase.
- Monsters are **stationary guards** that engage when a hero enters their room.
  **Bats and Ghosts are the exceptions:** they lair in a room but **fly a random
  path along corridor links through unlocked rooms** during a raid, pausing to
  fight in whichever room they occupy. A roamer in flight is **not targetable**;
  once it lands it fights like any room guard. **Roamers never pass by heroes
  in a corridor:** a settled roamer holds its hop while a hero walks any
  corridor into its room, and a roamer already in flight aborts back to its room
  if a hero enters that same corridor; it then fights there when the hero
  arrives. (Flagged interpretation: any hero mid-corridor counts as a collision
  risk, including one moving the same direction â€” the roamer does not chase
  down a hero it has already passed.) Nothing is ever *placed* in a corridor
  (Â§4.3) â€” roamers only fly through it between rooms. At RESULTSâ†’BUILD every
  roamer **returns to its lair** before slime splits and the full-HP monster
  restore, so the board stays legal for BUILD. The path uses a deterministic RNG
  seeded from `DungeonRun.run_seed`.
- **Slime growth (day rule):** a *day* = one completed level/raid. If a slime is
  the **only monster in its room** when the level ends, it splits into two
  slimes **during the next build phase, before every monster is restored to
  full HP** (room cap applies). A slime that was downed in the raid never splits;
  a split is free. Left alone, a cheap slime pays for itself â€” but the room
  remains "occupied" and the split is visible to the player, so it's free value
  with a planning cost.
- **No monster levels.** Monsters never gain XP, ranks, or veteran pips. When a
  room is maxed out, the upgrade path is **sell the old body for 50% of its
  roster price (rounded down, 1g floor; Â§6) and buy a bigger one** â€” the roster
  itself is the progression ladder. This
  keeps monster identity mechanical (role + trait) instead of a numbers grind,
  and keeps the Store about *choices*, not maintenance (Â§15).
- **No permanent death:** every placed monster returns to **100% HP** at the
  start of the next build phase, downed or merely wounded (directed). Losing a
  room should cost you *gold and tempo*, not a re-buy chore every single level.
  The alternative (perma-death + re-buy) is a gold sink but taxes the player for
  watching, not for planning.
- **Base and module-ready combat fields:** `armor` and `pierce` are now base
  fields on every monster row (currently 0/false) and always apply through the
  shared damage hook. Later optional fields (`damage_type`, `resistances`,
  `statuses`) attach only when a module is enabled (Â§16.2). The base table is
  canonical; modules never rewrite it.

## 6. Gold Economy & the Store Sidebar

- **One gold pool.** The Keeper's Hoard IS your player gold â€” building and hero
  theft all pull from the same pile. The hoard is your wallet and the heroes'
  prize.
- **One scene, no diegetic shop:** the **Dungeon scene** owns building, raids,
  and the between-raid shop. The right-hand **store sidebar** stays on the board
  in BUILD (including right after RESULTS) and is where you spend gold on
  corridors (bought on board gaps), monsters, eggs, traps, items, and Souls unlocks.
  The sidebar registers three stock tabs â€” **Monsters / Traps / Items** â€” plus
  an **UNLOCKS** button on the row below that opens a drawer starting closed;
  there is no Souls tab and no separate EGGS tab. Each tab carries a small
  nearest-filtered chip above its label â€” `Ac_Medal04` for Monsters,
  `I_Crystal03` for Traps, and `S_Buff12` for Items (presentation-only).
  Gated stock stays clickable in its normal tab, and the combined Hoard/Souls plate and
  run-end award are unaffected. The Monsters tab makes each direct-stock roster
  row itself the **Buy Monster** control â€” a title row of icon, name, and gold
  price over stat lines and the roster description â€” with no visible 1/2/3 badges.
  The Monsters tab opens with a conditional **HATCHED MONSTERS!** reserve
  section at the very top (hidden while empty), followed by the direct-stock
  rows. Between the direct-stock rows and the **UNLOCKABLE** section sits the
  **EGGS** section: the exact line **â€œPlace in room and keep them safe till they hatch!â€**,
  the incubation/reserve status, a **BUY EGGS** divider, and four fixed
  **Buy Egg** cards (Bat, Skeleton, Frank,
  and Red Dragon / Dragon Whelp). Each egg card carries a bright yellow discount
  banner showing the real configured discount (currently `egg_price_percent` 55
  â†’ **45% OFF · WAS Ng** for its original monster price). Every egg is open from
  level 1 (no `min_level` gate), repeatable, never Souls-gated, and has no
  deterministic offer; Dragon Whelp is egg-only and appears only in this egg
  section. There is **no separate store scene or phase**. Heroes never shop in
  your dungeon.
- **No mid-raid hero leveling.** Heroes do **not** level up during a raid â€”
  there is no in-raid gold sink and no "stop them before they level" clock.
  A hero's level is fixed when the wave spawns, and that level is what its
  kill bounty and stat scaling (Â§10 scalar) are based on. (DECIDED Â§15)
- **Theft (formulaic):** every hero that reaches the Hoard steals
  **`6g Ã— hero level`** from the pile. That is the *only* gold heroes touch â€”
  there is no carry-slot cap, no percent-of-hoard cap. A level-1 peasant takes
  6g; a level-20 hero takes 120g. The Hoard's pile is the whole prize. *(Retuned
  from 7g to 6g; the harness measured 7g at a 51% L20 break-even kill rate, above
  what a plain defense could reach. Flagged Â§17.)*
- **Lose curve:**
  - **Levels 1â€“2 (safe):** theft only. The **breach** rule isn't lethal yet; only
	an emptied Hoard (the health bar) can end the run, and 2â€“3 peasants can't
	drain a starting pile.
  - **Levels 3â€“20 (lethal):** if **most of the party breaches your defenses**
	(a majority of the **wave as spawned** reaches the Hoard), **you lose the
	level** â€” run over, roguelite reset. Partial breaches still cost gold but
	don't end it. The denominator is fixed at spawn, so killing heroes never
	tightens the threshold; exactly 50% is **not** a majority. *(Currently
	disabled in the build; re-enable the commented check to restore.)*
  - Escaping heroes **teleport out instantly** after looting â€” no return
	gauntlet to punish the exit.
  - **Outcome timing:** the loss check runs when the **raid ends**, after all
	bounty income for that raid â€” a kill bounty can refill the pile before an
	empty Hoard is judged. The Hoard-empty rule applies at every level; only
	the majority-breach rule waits for level 3.
- **Kill bounty growth tapers from L8 (flagged Â§17):** through L7 defeating a
  hero pays `10g Ã— hero level` â€” e.g. 10/20/50/70 per hero at levels 1/2/5/7.
  From L8 the increase drops to **5g per level**, so the payout is
  `10g Ã— 7 + 5g Ã— (L âˆ’ 7)`: 75g at L8 and 135g at L20. A wave's total is
  `bounty Ã— kills`; a wiped 8-hero level-10 party is worth **680g** (85g each).
  Late-run defense is still the best income engine, but bounties no longer
  snowball as hard as the playtest's 8k-gold level-20 hoard (Â§6.1).
- Consequences: every room you place is a gamble with your own wallet, and
  stopping heroes **before** they reach the Hoard is economically optimal â€”
  a kill pays a bounty *and* prevents theft.
- **No loot recovery:** gold only ever leaves through a hero who reaches the
  Hoard and exits. Killing a hero pays the bounty but **never** returns loot
  already stolen â€” there is no "killed heroes drop carried gold" mechanic.
- **Refunds:** during BUILD, hovering or clicking a placed monster, trap, **or
  built corridor** pops a forged **SELL 50%** button like the raid ULT button;
  clicking it refunds **50% of the base purchase price, rounded down to whole
  gold with a 1g floor** (monster 25g â†’ 12g, 90g â†’ 45g; trap 25g â†’ 12g, 90g â†’ 45g;
  75g â†’ 37g; corridor 15g â†’ 7g). Clicking the token, glyph, or gap itself
  **pins** the button so it stays reachable. On a placed monster the pin keeps
  its forged popups (UNEQUIP/SELL + MOVE) live until one of those buttons is
  clicked, another token is clicked, or a stock card is selected; hovering
  elsewhere never steals them. An equipped monster stacks a forged **UNEQUIP
  +Ng** button (50% of the item's base price) above **SELL** + **MOVE**:
  UNEQUIP refunds half the item and keeps the monster, while **SELL** refunds
  **half the monster's roster price plus half its equipped item's base price**
  (both rounded down with a 1g floor) and removes both. On the one locked corridor the
  button reads **SELL LOCK 60g** and sells the lock + key pair at **100%** of the
  60g cost, keeps the corridor built, clears the key marker, and auto-arms the
  **LOCK + KEY** card so a new pair can be placed. Non-locked corridor sales are
  disabled when the link is the only board path to the Hoard or Key Room.
  Eggs are not sellable, and a trap sale
  refunds only its base price â€” every trap is permanent, so there are no fees or spent uses to lose. Corridor
  sales leave every room open and remove only the link. Monster sales let a
  20-level run pivot when a strategy's counter arrives (Â§11.2); trap sales let a
  room change roles; corridor sales undo a route that no longer earns its keep.
- **Free monster move:** during BUILD, a placed monster's forged **MOVE**
  button sits beside **SELL** (same forged style). Clicking MOVE disarms any
  stock/placed pick, draws that monster disabled/dim, greys out its SELL, and
  flips the button to **CANCEL**; clicking any valid room then relocates the
  monster there for **free**. Target legality matches placement (unlocked,
  connected, non-fixed, no trap, up to 4 monster slots) and the source room is
  refused; invalid clicks keep the move armed and shake the room. The move
  keeps the monster's instance id, stats, and equipped item, retargets its
  room/home (roamers included) and clears transient roam state, emits
  `BuildSystem.monster_moved`, and autosaves. MOVE is greyed when no legal
  destination exists; CANCEL, any stock pick, leaving BUILD, or starting a
  raid clears an armed move.

### 6.1 Cost table (`data/economy.json`)

Single source of truth for prices. Numbers are targets, not final.

| Item | Cost | Notes |
|------|------|-------|
| Starting gold | **120g** | beginning of a run â€” funds the Â§6.2 cheapest opening (flagged reconciliation) |
| Corridor link | 15g | fixed price, no length scaling (Â§4.3); one specific gap between adjacent rooms; **the only board purchase â€” room slots already exist** |
| Lock + key (pair) | 60g | the one allowed lock + its Key Room |
| Monster | **10â€“2500g** | per-monster column in Â§5; the wide ladder is the late-game sink (Â§6.3) |
| Egg | **`egg_price_percent` of the hatch monster's roster cost** (55% now â†’ 45% off; rounded, 1g floor) | bought from its **Buy Egg** card in the Monsters-tab egg section between direct stock and UNLOCKABLE (no level gate, repeatable, never Souls-gated); occupies a **monster slot** and is a fragile, destructible defender for 1â€“2 raids (Â§7); yellow banner shows the actual percent off and original price |
| Item | **20â€“200g per copy** | 1 per monster, no purchase cap; master stat copies at 3Ã— swing and a 25% price bump over their old 2Ã— tier (Â§8) |
| Trap: Spike pit (t1) | 25g | permanent, single-hero |
| Trap: Choke vent (t2) | 35g | permanent, whole-room â€” the **cheap gas** |
| Trap: Boulder (t3) | 90g | permanent, single-hero, corridor-facing |
| Trap: Gas vent (t4) | 75g | permanent, whole-room, less each |
| Trap: Silent Maw (masterwork) | 320g | permanent, undetectable single-hero burst |
| Trap: Skullsplitter (masterwork) | 250g | permanent, 2Ã— single-hero burst |

**Sell refund:** a placed monster returns 50% of its roster price, a placed trap
returns 50% of its base price, and a built corridor returns 50% of its 15g price,
each rounded down with a 1g floor (Slime 25g â†’ 12g, Skeleton 90g â†’ 45g; Spike pit
25g â†’ 12g, Choke vent 35g â†’ 17g, Boulder 90g â†’ 45g, Gas vent 75g â†’ 37g; corridor
15g â†’ 7g). The lock + key pair sells back at **100%** of its 60g price through
the locked corridor's **SELL LOCK 60g** button, leaving the corridor built and
re-arming the LOCK + KEY card. This is a
BUILD-only hover/click affordance; items are lost, eggs cannot be sold, and a
non-locked corridor sale is refused when it would strand the Hoard or Key Room.
Rooms stay open after a corridor
sale, but an isolated room refuses new content and item purchases until it is
reconnected.

**Trap hit values** (flat damage per trigger, before hero HP scaling):

| Trap | Hit |
|------|-----|
| Spike pit (t1) | 25 |
| Choke vent (t2) | 6 / s for 3 s (DoT, whole room) |
| Boulder (t3) | 45 |
| Gas vent (t4) | 10 / s for 3 s (DoT, whole room) |

### 6.2 Level 1â€“3 tuning (onboarding window)

Levels 1â€“3 are the **onboarding window**: heroes use **base statlines** (no
level scalar, Â§10), so threat rises by **composition only** while the player
learns the graph. The window is tuned against one test: a level must be
clearable by **one room of â‰¤4 monsters** (the cheapest clears still use two
bodies, Â§5) built from gold already in hand â€” no traps, no rhythm ultimate, no
luck. The window's job is to *bank* for L4â€“L5, not to force spending.

| Level | Party | Party HP / DPS | Cheapest clear (one room) | Clear cost | Pays out | Bank at level start |
|-------|-------|----------------|---------------------------|-----------|----------|---------------------|
| 1 | 2 peasants | 40 / 3.3 | slime + slime (50g) or slime + bat (60g) | **50g** | 20g | ~70g |
| 2 | 3 peasants | 60 / 5.0 | skeleton + slime (the L1 room holds) | **115g** | 60g | ~90g |
| 3 | **dwarf + peasant** | 85 / 6.7 | skeleton + slime (+ a second room is comfortable) | **115g** | 60g | ~150g |

Bank column = the bank-first line under the shipped 120g start: opening slime +
slime (50g), then the wave is held each level; skeleton + slime (115g) fits in
the starting pile but is still flagged for a clear-line balance pass. The
starting top-row/right-column L is
free. ("Clear cost" = gold of the cheapest 2-monster room that **holds** the
wave â€” no majority breach, no trap, no ultimate; survivors may be wounded.
The L3 minimum line lets the dwarf limp through for 18g, which is why the
~150g bank matters: it stocks the second room that stops him. *Flagged:* the
L2â€“L3 skeleton + slime clear line is carried over from the old ladder and needs
a balance pass under the 120g opening and rescaled prices.)

**Budget rules (the window's invariants):**

- **L1 has no wrong first buy:** the two cheapest pairs â€” 2 slimes (50g) and
  slime + bat (60g) â€” both clear it. A single 25g slime does not, and a lone
  10g goblin does not either: cheap is not free, and one body is not a wall
  (Â§5).
- **One growth step per level from L2 on:** the rescaled ladder puts the next
  body above a single 60g payout â€” a **67g Spider** is the first step up from
  the 25â€“35g cheap tier, so one payout plus change buys it; a 15g corridor can
  come from the same budget when a second room is needed (flagged). L1's 25g
  buys one cheap body; start gold is 120g, so slime + slime (50g) is the
  bank-first opening while skeleton + slime (115g) is affordable but still
  flagged for a clear-line balance pass.
- **No trap requirement:** every L1â€“3 wave clears with monsters alone. The L3
  dwarf's 75% `detect` makes a trap-first opening a wasted 25â€“90g â€” the
  window's one deliberate mistake, telegraphed in Â§10.
- **No ultimate requirement:** the rhythm ultimate is upside in the window,
  never a tax; a passive-defense clear must always exist.
- **Banking is the point:** the cheapest opening holds L1 outright; the L2â€“L3
  skeleton + slime hold line is flagged for a balance pass, but banking its
  payouts still leaves a competent player ~**210g** at L4. That is the budget
  answer to "can you build by the L5 boss?" â€” yes, if L1â€“3 are banked.

**Why these numbers** (targets, not sacred â€” Â§15 holds the rules): the shipped
**120g start** leaves ~70g after the cheapest two-body opening (flagged
reconciliation from the old 95g line);
slime **25 HP** and bat **20 HP** keep the two cheapest pairs (50g / 60g) able to
trade with a peasant pair without making either a wall; skeleton **90g** is the
first real body rather than the only correct buy; and L1â€“3 skip the hero
level scalar (Â§10) so the window teaches the graph, not the math. Breach
majority counts the wave **as spawned** (Â§6, Â§10), so killing heroes can never
make the fail state stricter.

L4+ is **out of scope** for this tune: the L4 rarity roll is the first wave that
can spike (2 peasants + wizard â‰ˆ 17.6 party DPS), and L5's boss must
out-threaten L3's dwarf rather than undercut it (Â§10).

### 6.3 Buyable depth vs. income (where late gold goes)

A fixed 16-room (4x4) board caps *space*, so the buyable pool has to absorb the income
instead. Three levers do that:

1. **A widened monster ladder.** Prices run **10g â†’ 2500g** (250Ã—, Â§5), so late
   bounties buy a *bigger body*, not another slime. Elite bodies (Blue Dragon
   2500g Souls-gated, Dragon Whelp 1818g via egg, Golem 600g, Hyenafolk 400g,
   Seer 380g, Satan 300g, Shaman 265g, Mimic 190g) are the second half of the
   run's shopping. The cheapest row stays 10g, the middle is retuned, and the
   ceiling is the 2500g Souls-gated Blue Dragon.
2. **Repeatable items.** Items cost **20â€“200g per copy** with **no purchase cap**
   (base stat rows 30/45/35g, master rows 75/113/88g) â€” one per monster, so a
   fully stocked board holds up to **40 copies**
   (10 placeable rooms Ã— 4 monster slots, Â§8). Item
   gold scales with roster breadth instead of dead-ending at 4 purchases.
3. **A priced permanent trap tier.** Traps now cost **25/35/90/75g** for the
   cheap four (spike/choke/boulder/gas) and **320/250g** for the two masterworks
   (Silent Maw/Skullsplitter, Â§9). Because every trap
   is permanent and cooldown-gated, better traps are one-time buys rather than a
   per-raid re-arm chore; their price is the sink.

Rough capacity check: a fully stocked board is ~**6â€“10k one-time** (corridors +
40 bodies + 40 items) plus premium traps, and eggs/pivots (50% refund tax, Â§6)
absorb the rest of a ~**11k** gross bounty ceiling. The point is not to force the
player to spend it all â€” it's that **there is always a next upgrade worth
buying**, which is what a capped board otherwise takes away.

## 7. Eggs

- **Cheap eggs, fragile incubation:** an egg costs **`economy.egg_price_percent`
  of the gold of the monster it hatches into** (55% now, i.e. **45% off**;
  rounded to the nearest gold, 1g floor), but it is a gamble with a real cost:
  - it **occupies a monster slot** in a room (respecting the â‰¤4 cap) while it
	incubates â€” a slot you could fill with a working monster now;
  - it is **targetable and damageable**: an egg has
	`max(5, roundi(0.5 Ã— base monster HP))` HP and heroes target it like a
	monster. Its HP bar shows during RAID/RESULTS. A destroyed egg is erased
	from the room immediately with **no refund, no hatch, no bounty, no hero
	`kills`, and no `monsters_fielded` credit**;
  - it still delivers no monster's attacks or traits while incubating, so a
	surviving egg becomes useful only when it hatches in 1â€“2 raids.
- **No egg nests** â€” eggs are placed directly into a room's monster slot. A
  room full of eggs (up to 4) has four fragile eggs, not four grown monsters.
- Incubation progresses **per completed raid**, so buying eggs is a bet on
  surviving long enough to collect. An egg bought on level 1 hatches around
  level 2â€“3; an egg bought on level 10 hatches by 11â€“12.
- Eggs come from a **four-row fixed egg pool** (`data/eggs.json`): **Bat**
  (1 raid), **Skeleton** (1 raid), **Frank** (`zombie` id, 2 raids), and
  **Red Dragon** (`dragon_whelp` id, 2 raids). Every row is open from level 1 â€”
  there is no `min_level` gate, separate biome, rare-egg table, or weighted draw.
  Display names are `Bat Egg`, `Skeleton Egg`, `Frank Egg`, and `Red Dragon Egg`.
  - **Buy Egg in the Monsters tab's egg section:** the Monsters tab opens with
	the conditional **HATCHED MONSTERS!** reserve at the very top (hidden while
	empty), then the normal direct-stock rows, then an **EGGS** section before
	**UNLOCKABLE**. The egg section leads with the exact description **â€œPlace in
	room and keep them safe till they hatch!â€**, then the incubation line, a
	**BUY EGGS** divider, and one **Buy Egg** card per egg row (Bat,
	Skeleton, Frank, Red Dragon). Each egg can be bought repeatedly while the
	price and a free monster slot allow it. There is **no deterministic per-level
	offer**, and Souls never gate Buy Egg. Every egg card carries a bright yellow
	**discount banner** that states the actual discount from
	`economy.egg_price_percent` and the original monster price (currently
	**`45% OFF · WAS 40g`**, and so on) so the saving is obvious before purchase.
	There is no separate EGGS tab; Dragon Whelp is egg-only and appears solely as
	the Red Dragon Buy Egg card in this section.
  - **Egg warning hover:** hovering **Buy Egg** expands **FRAGILE. INCUBATES FOR
	1â€“2 RAIDS.** followed by its HP/no-attacks line and **NO REFUND Â· DESTROYED =
	NO HATCH**; the card tooltip repeats the warning, so the gamble is visible
	before the purchase.
  - **Room tooltip:** in BUILD, hovering a room that holds incubating eggs also
	draws the same warning on the board and echoes it in the help strip, so the
	slot you are filling reads as a fragile egg, not a refundable monster.
  - **Price = `egg_price_percent` of the hatch monster's roster cost**, rounded
	to the nearest gold with a **1g floor** (`economy.egg_price_percent` is 55
	now, so the banner says **45% OFF**): Bat 40g â†’ 22g, Skeleton 100g â†’ 55g,
	Frank 170g â†’ 94g, Red Dragon 1818g â†’ 1000g. Souls never gate Buy Egg, and
	eggs have no level gate.
- Hatched monsters are auto-stocked into a **reserve** section at the top of
  the Monsters tab, above direct stock. Click a reserve card, then an open room,
  to deploy one **for free**
  (same â‰¤4 cap and trap XOR as a bought monster). Unhatched eggs **die on
  dungeon wipe** â€” they never hatch on a lost run (hoard empty or breach); only
  RESULTSâ†’BUILD advances incubation for eggs that survived the raid. A raid that
  hatches eggs returns BUILD on the Monsters tab and scrolls the sidebar to the
  top reserve so the gold-bordered card is visible.

## 8. Items (monster equipment)

Items are **equipped to monsters**, not placed as room loot. **One item per
monster** (a full room of 4 monsters can hold 4 items). Heroes never pick items
up, and killing the holder drops nothing.

| ID | Item        | Price | Holder effect                              |
|----|-------------|-------|--------------------------------------------|
| i1 | Hero bait   | 20g   | Holder gains +taunt radius: heroes prefer this room |
| i2 | Whetstone   | 30g   | **+25% ATK**                               |
| i3 | Quickening charm | 45g | **âˆ’20% attack interval** (faster swings) |
| i4 | Vitality totem | 35g | **+25% max HP**                          |
| i5 | Master Whetstone | 75g | **+75% ATK** (2Ã— base price +25%, 3Ã— the bonus)   |
| i6 | Master Quickening | 113g | **âˆ’60% attack interval** (2Ã— base price +25%, 3Ã— the bonus) |
| i7 | Master Vitality | 88g | **+75% max HP** (2Ã— base price +25%, 3Ã— the bonus) |
| i8 | Tankmaster | 200g | **+50% max HP, +2 regen, combat bait** (heroes target it first) |
| i9 | Spellbook | 200g | **ULT fires twice in a row** (one extra ready window per raid) |
| i10 | Brimstone Flames | 200g | **basic attacks splash every hero in the room** |
| i11 | Vampire Pentagram | 20g | **+1 regen** |
| i12 | Glass Cannon (cursed) | 200g | **2Ã— ATK, âˆ’20% rate of fire, âˆ’25% max HP, âˆ’25% regen** |
| i13 | Thirsting Collar (cursed) | 100g | **35% lifesteal on basic attacks, 0 regen** |
| i14 | Stonify (cursed) | 100g | **2Ã— max HP, âˆ’20% ATK, âˆ’20% rate of fire** |

- Items never count against the monster/trap cap â€” they ride on a monster.
- **Two-click equip in BUILD:** click a placed monster to select it (gold
  selection ring; its forged popups stay pinned), then click an item card to
  **buy + equip** that exact monster; the reverse order â€” item card first, then
  the monster â€” does the same. A room click still equips the first empty holder.
  A successful buy disarms the item card and clears the monster pick, so the
  next board click cannot buy a stray second copy. Prices, gold checks, and the
  one-item limit stay in
  `BuildSystem.buy_item()`.
- **No purchase cap: copies stack across the roster.** The same item can be
  bought repeatedly and equipped on different monsters (still max **1 per
  monster**), so every monster slot is also an item slot â€” up to **40 item
  copies** on a fully stocked board. Items are the income sink that grows with
  your roster, not a one-time shopping list (Â§6.3).
- **Master stat tier (flagged):** the ATK, attack-interval, and max-HP items each
   have a **master copy at 3Ã— the base stat swing** (i5â€“i7 above: +75% ATK,
   âˆ’60% interval, +75% max HP) and a price **25% above the old 2Ã— master price**
   (75/113/88g, nearest gold). Same effects, one-item limit, and two-click equip
   flow as the base rows â€” no new effect types and no extra gating, just a
   stronger late-game gold sink.
- **Hero bait is the routing item**; the base three are stat items (ATK,
  attack speed, HP). The new rows add **sustain and cursed trades** (i8â€“i14):
  +regen, lifesteal, a second ULT, room-wide basic attacks, and paired
  penalties. No item generates gold, so every item slot remains a *defensive*
  choice. A cursed item's regen/HP cuts are flagged first-pass tuning.
- Items are the routing layer: a **baited monster** bends hero pathing without
  blocking it. No item exists without a monster to hold it.
- **Trap chests are not items.** They are openable props: a hero that reaches
  one **opens it** and triggers its payload. The **Poison chest** is the MVP
  trap chest (opener is poisoned). Heroes open trap chests but never pick up
  monster equipment â€” the two are different layers.
- The **Mimic** (Â§5) disguises itself as a trap chest, so "chest" bait fights
  back: it **innately lures heroes to its room** (Â§10) without equipping an item.
  The **Rusty key** is not an item â€” it is the lock objective (Â§4.1).

## 9. Traps

One per trap-room, silent until triggered. MVP set:

| ID | Trap       | Target      | Price | Trigger            | Effect                      |
|----|------------|-------------|-------|--------------------|-----------------------------|
| t1 | Spike pit  | single-hero | 25g   | step on tile       | flat damage (25)            |
| t2 | Choke vent | **whole room** | 36g | while hero in room | cheap DoT (6/s Ã—3s), **less per hero** |
| t3 | Boulder    | single-hero | 89g   | tripwire at room threshold | rolls along the corridor (45) |
| t4 | Gas vent   | **whole room** | 73g | while hero in room | DoT (10/s Ã—3s) + vision fog, **less per hero** |

Trap chests (Â§8, e.g. the Poison chest) are an openable-prop variant, not a
trap-room trap.

- **Two trap families:** **single-hero** traps (**t1 spike, t3 boulder**) hit
  **one hero** for full value; **whole-room** traps (**t2 choke vent, t4 gas
  vent**) hit **every hero in the room** but for **less damage each**.
  Single-hero = burst and pick-offs; whole-room = attrition and anti-clumping.
  **Arrow wall is gone** â€” the choke vent is literally the cheaper gas vent (same
  shape, 25g vs 73g, 6/s vs 10/s), so the whole-room family is a price ladder
  instead of a second single-target trap. This split is the base rule;
  masterworks extend it below.

- **Armor piercing:** **Spike Pit** and **Skullsplitter** carry base
  `pierce: true` (also mirrored in `armor_pierce.json`), so their burst ignores
  hero armor even with every module off. The other four traps use the normal
  percent-armor damage path (Â§16.2).

- **Every trap is permanent, not consumable.** t1â€“t4 are cooldown-gated and
  individually low-impact â€” attrition, not damage spikes. The **masterworks** are
  pricier room-defining rows, not limited-use purchases with a re-arm fee. Cheap
  early defense stays honest without turning the dungeon into a shopping list of
  one-shot spikes.

- **Premium tier (masterworks):** exactly **two varieties are always for sale**
  in the store sidebar from the start â€” one sneaky single-target, one
  double-damage single-target:

  | Variant | Flag | Target | Effect | Price |
  |---------|------|--------|--------|-------|
  | **Silent Maw** (sneaky) | `stealth+` | single-hero | Undetectable by any `detect` roll; burst = 50% of the hero's max HP | 320g |
  | **Skullsplitter** (brute) | `double` | single-hero | Revealable; **2Ã— a base trap hit** on one hero | 250g |

  Both are permanent and cooldown-gated like every other trap; no uses or
  re-arm fees.

  Both are room-defining (one trap room beats a stack of mid monsters when timed).
  `stealth+` is capped at **2 per dungeon** (Â§16.1) â€” `BuildSystem` refuses a
  third undetectable trap and the card reads "2 per dungeon"; Skullsplitter
  is uncapped.
  These anchor the "Kill Floor" strategy (Â§11.2) and cover two anti-hero
  identities: beat detection (sneaky) and delete-one-target (brute). Cheap
  traps stay detectable; the detect stat stays honest against them, so hero
  `detect` is a real stat, not a dead one.

  > **Renamed (confirmed):** the former AoE masterwork **"Chain Reactor"** is now
  > the single-target brute **"Skullsplitter"** (`double`, 2Ã— a base trap hit) â€”
  > per the "change one masterwork trap to 2Ã— damage instead of AoE" directive.
  > The whole-room role is now carried by the cheap **choke vent (t2)** and
  > **gas vent (t4)** â€” a price ladder, not a masterwork.

- **Detection is a hero stat, not a global rule** (DECIDED Â§15): every
  **non-dwarf** archetype has a **1â€“10% `detect`** chance; the **dwarf** is the
  dedicated detector (~75%). On entering a room's threshold, each hero rolls
  `detect` vs trap stealth: pass â†’ the trap is revealed, and **heroes talk â€”
  a single detection shares the trap with the whole party** (all avoid it from
  then on); fail â†’ silent trigger. Avoidance is local: revealed heroes **step
  around the trap and still walk the room** â€” `detect` never changes which
  rooms are chosen. `stealth+` masterworks (Â§9 premium tier) cannot be shared
  or revealed at all. Shared detection is **discarded when the raid ends**, so
  every trap reads undetected again in RESULTS/BUILD; cooldown and vent windows
  still reset at the next raid start. **Presentation (shipped):** a shared reveal
  lights a **breathing blue room border**, a **cyan eye badge + ring** on the trap
  glyph, and a transient cyan `SPOTTED` callout so detection is obvious at a
  glance; all three are view-only and clear with the raid-end reveal.

## 10. Hero AI (the tower-defense side)

- Heroes pathfind toward the Keeper's Hoard, weighted by: distance, danger
  estimate (visible monsters), gold/item lure weight, locked doors, and
  revealed traps. On reaching the Hoard they loot it and **teleport out
  instantly** â€” no exit gauntlet.
- **Priority pathing (M2 implemented, retuned):** A* scores each room it enters
  as `1 - priority` (in tenths): monster **0.0**, nothing **-0.1**, trap **-0.1**,
  baited monster **+0.2**; an **avoid** hero (Dwarf/Turtle Knight) instead pays
  **-0.4** for a guard, and a **seek** hero (Fighter) treats any guard as **+1.0**.
  In costs: a guard is 1.0 vs an empty room's 1.1, so a plain monster build
  actually fights the wave; `avoid` heroes pay 1.4 and still dodge when a shorter
  route exists; bait (0.8) pulls harder and `seek` enters free (0.0). A living
  baited monster â€” item-baited or the **Mimic's innate chest lure** â€” overrides
  the guard row: the lure is the routing signal, not the guard. Both use the
  same **+0.2** weight (flagged; not a stronger pull), and the Mimic needs no item
  slot. Lower total cost wins; ties go to the lowest room id. Traps keep the
  empty-room graph weight because avoidance is **local** (Â§9); the route is
  chosen at raid start. *(Retuned from monster -1.0 by the balance harness:
  the old penalty let equal-length routes bypass guards, making bait/lock-key
  trapping effectively mandatory. Flagged Â§17.)*
- **Archetype path strategies (M9+):** the A* weights above are the **avoid
  strategy**: prefer **empty or trapped halls** and walk around living monsters
  on the way to the Hoard. **Dwarves and Turtle Knights** use `avoid`. The
  **Peasant** and **Wizard** use `random`: a seeded random walk through
  corridor-linked rooms that can still reach the Hoard, capped at the shortest
  route **+4 rooms** so it stays a detour, not a stall. The **Fighter** uses
  `seek`: a living monster room becomes a **free entry** (priority **+1**), so
  it charges guards and then loots. The **Cleric** uses `follow`: it copies a
  party member's raid-start route, or takes the random route when fighting
  **alone**. Every strategy still ends at the Hoard; bosses inherit their
  archetype's strategy. Later legs (key run and post-unlock resume) use the
  hero's own strategy, except a follower (the leader may be elsewhere) which
  falls back to the avoiding route.
- **Per-hero stats:** HP, ATK, Atk Spd, speed, greed (lure weight multiplier),
  and `detect` (trap detection). See archetype table below.
- State machine: `approach â†’ fight â†’ loot â†’ exit (teleport out)`. Wounded
  heroes may **flee** â€” a hero that flees before reaching the Hoard steals
  nothing (there is no carried gold to lose; theft happens only at the pile).
  There is **no in-raid level-up step** (levels are fixed at spawn, Â§6).
- **Combat (M2):** heroes act **before** monsters each tick. A fighting hero
  targets the **lowest-HP living monster** in its room, or the **lowest-HP egg**
  only when no living non-roaming monster remains (ties â†’ lowest instance id);
  monsters hit the **lowest-HP hero** in their room.
  Melee attackers â€” every monster except **Satan/Magician/Seer** and every hero
  except the **Wizard** â€” must close to within **32px (two tiles)** of the target
  and spend a tick stepping toward it until in range; ranged attackers (**Satan**,
  **Magician**, **Seer**, **Wizard**) hit any target in the same room, even
  before general combat begins: a ranged attacker opens fire as soon as the two
  tokens share the room, including while a hero is still walking from the doorway
  to the room centre (the hero's `room_id` updates only at the centre). Each
  ranged hit emits the VFX-only
  `ranged_attacked` fact for its projectile cue; the sim never reads it.
  Monsters are stationary guards **except roamers â€” Bats and Ghosts** (Â§5); a
  roamer in flight cannot be targeted, and a landed roamer engages heroes in its
  new room. A roamer that would meet a hero in a corridor holds or aborts the
  hop and fights in its room instead (Â§5). Every monster returns to full HP in
  the next build phase, downed or wounded (Â§5). Base `armor`/`pierce` fields
  apply to every hit through the shared `damage_calc` hook (Â§16.2).
- **Kill bounty:** defeating a hero pays the Â§6 taper â€” `10g Ã— hero level`
  through L7, then +`5g Ã— level` from L8 (flagged Â§17) â€” so a kill always pays
  and theft is always worth preventing. Endless heroes carry a rising level for
  stats but bounty, theft, and Souls all use the capped **L20** rate (Â§11.1).
- Wave composition scales per level; **bosses sit on levels 5, 10, 15, and
  20** â€” each a named Boss Hero using its archetype abilities and stat
  multipliers. **Room destruction is shelved**; bosses do not smash rooms.
  Bosses do **not** unlock doors â€” the lock is answered only by the key, or by
  a wizard's 25% pick (Â§4.1). Defeating the level-20 boss wins the run
  (Â§11.1); opt-in endless mode then starts at L21 with no further bosses.

### Hero archetypes (levels draw from these)

| ID | Archetype | Role         | HP | ATK | Atk Spd (s) | detect | Trait | Path strategy |
|----|-----------|--------------|----|-----|-------------|--------|-------|---------------|
| h1 | Peasant   | fodder       | 20 | 2   | 1.2         | 1%     | Weak; walks into everything | `random` â€” seeded corridor walk, shortest +4 rooms |
| h2 | Fighter   | bruiser      | 45 | 5   | 1.0         | 3%     | Melee, balanced â€” the core damage | `seek` â€” monsters first, then loot |
| h3 | Wizard    | glass cannon | 18 | 10  | 0.7         | 10%    | Ranged glass cannon; AoE; the only lock-picker | `random` â€” seeded random route |
| h4 | Cleric    | healer       | 30 | 5   | 0.7         | 4%     | With a non-cleric hero in the same room, heals **every such ally for its ATK** instead of attacking; alone/with only clerics it attacks | `follow` â€” a party member, else random |
| h5 | Dwarf     | tank         | 65 | 4   | 0.8         | 75%    | Tank; the dedicated trap detector | `avoid` â€” empty/trapped halls around guards |
| h6 | Turtle Knight | tank     | 80 | 5   | 1.0         | 5%     | Armored tank (**65% base armor**); joins the draw at L12 | `avoid` â€” walks around guards |

`Atk Spd (s)` = seconds between attacks (Wizard/Cleric fastest, Peasant
slowest). Turtle Knight's HP/ATK/interval/speed/detect and draw weight are
flagged first-pass tuning; **65% armor is the specified rule**.

**Path-strategy interpretations (flagged for confirmation):** "random" is a
seeded random walk bounded to the shortest route **+4 rooms**; "follow" copies
the first party member's **raid-start** route (a lone cleric rolls the random
route); "monsters then loot" keeps the **Hoard as every route's final goal**,
with monster rooms simply made cheap. Fear/trap detection stays local and never
changes a route.

**Mandatory role coverage:** tank = **Dwarf** and **Turtle Knight**, glass
cannon = **Wizard**, healer = **Cleric**. The monster roster mirrors this in Â§5
(Frank/Golem = tank, Skeleton = fighter, Seer/Satan = glass cannon, Shaman =
healer).

**Base and module-ready combat fields:** `armor` is an integer **percent**
(0â€“100; Turtle Knight 65) and `pierce` ignores armor; both are base fields copied
from the archetype row and always apply through the shared `damage_calc` hook.
The shipped, **default-on** `armor_pierce` module overrides raid instances with
**Fighter 25 / Cleric 2 / Dwarf 25** hero armor; later optional fields
(`resistances`, `statuses`) attach only when their module is enabled (Â§16.2).
Base tables are never rewritten.

**Archetype rarity (wave draw weights â€” random draws from L6; L1â€“L5 are
scripted):**

| Archetype | Rarity % | Gate |
|-----------|----------|------|
| Peasant   | 20 | â€” |
| Fighter   | 30 | â€” |
| Wizard    | 20 | â€” |
| Cleric    | 20 | â€” |
| Dwarf     | 10 | â€” |
| Turtle Knight | 10 (flagged) | L12+ |

The first five rows keep their original weights and sum to 100; Turtle Knight
adds **10 eligible weight from L12 on** (endless waves inherit the gate), so
later draws renormalize over the eligible pool.

> Levels 1â€“2 are **peasants only** (L1 = 2 bodies, L2 = 3 â€” the level's one rule
> change). They are base-statline and cannot scale: see the onboarding window,
> Â§6.2.

> Detection is **shared party knowledge** â€” one success reveals the trap to
> everyone. Non-dwarves are 1â€“10%; the dwarf is the reliable answer.

**Hero level scaling (stat scalar).** A hero's level multiplies its base
statline â€” **HP and ATK only** (atk speed, move speed, and `detect` never
scale):

`base(L) = 1.0` at L1â€“3, then `1 + 0.08 Ã— (L âˆ’ 3)` from L4 on; the effective
`scale(L)` is `base(L)` times a retuned tier multiplier â€” **Ã—1.00 through L5,
Ã—1.10 at L6â€“10, then a smooth +0.04 per level from L11 to Ã—1.50 at L20**
(replacing the old Ã—1.50 / Ã—1.75 late steps, flagged Â§17).

| Level | 1â€“3 | 4 | 5 | 10 | 15 | 20 |
|-------|-----|---|---|----|----|----|
| Scale (HP, ATK) | Ã—1.00 | Ã—1.08 | Ã—1.16 | Ã—1.716 | Ã—2.548 | Ã—3.54 |

Levels 1â€“3 are the **onboarding window** (Â§6.2): fully base statlines, so a
L1 and a L3 peasant hit identically â€” threat grows by **composition only**.
A level-20 peasant is Ã—3.54 (71 HP / 7 ATK); a level-20 dwarf is 230 HP.
Bosses replace `base(L)` with the multipliers in the level table below, take
the same tier multiplier, then apply a global **+30% HP / +15% ATK boss buff**
on top (e.g. the L20 fighter final boss is 395 HP / 39 ATK after its 4.5Ã—/4.5Ã—
boss multipliers). **L10's early-tier grouping, the boss-after-table
application, the new L11â€“20 ramp, and the boss buff are flagged for
confirmation (Â§17)**.

**L1â€“10 difficulty trim (flagged).** Every hero spawned at level **10 or below**
takes one extra flat **Ã—0.90** multiplier on its final HP and ATK, layered on the
level scalar and any boss multipliers. It is a separate onboarding trim, not a
change to the scalar itself: L1 peasants are **18 HP / 2 ATK**, an L5 boss is
weakened, and an L10 boss is weakened. **L11+ is unaffected**, and **Turtle
Knight is exempt** (it only appears from L12 anyway). Rounded with the usual
`maxi(1, roundi(...))` floor. Flagged tuning (Â§17).

**Boss stat buff (flagged).** Every boss takes a global **Ã—1.30 HP / Ã—1.15
ATK** multiplier applied **after** its table multipliers, tier multiplier, and
early weaken, so the per-boss table values stay the design baselines. Current
results: L5 peasant boss **70 HP / 4 ATK**, L15 dwarf boss **439 HP / 6 ATK**,
and the L20 fighter final boss **395 HP / 39 ATK**. The constants live on
`HeroState` (`BOSS_HP_BUFF` / `BOSS_ATTACK_BUFF`) and apply only through
`HeroState.boss()`, never to regular archetypes or endless waves.

**Boss intro hold (flagged).** A regular boss wave (**5 / 10 / 15 / 20**) keeps
the party in `HeroState.State.SPAWN` at the Entrance for **6 seconds (180 fixed
30 Hz ticks)** so the boss track can establish itself before combat starts.
During the hold **only the deterministic tick advances** â€” no movement, traps,
regen, roaming, combat, or finish checks â€” and the party leaves `SPAWN` on the
release tick, moving on the next one. The intro runs at **1x even when
fast-forward is on**, so the six seconds are real wall-clock time. The hold is
**zero everywhere else** (L1â€“4, L6â€“19, and every endless wave);
`WaveSpawner.is_boss_level()` owns the regular-boss list. Flagged
presentation-driven tuning (Â§17).

**Endless stat scaling (settled opt-in).** The L20 statline is the endless
baseline: L21 pays **Ã—1.11**, L22 **Ã—1.2321**, L23 **Ã—1.367631**, compounding by
**Ã—1.11 each level above 20**. Only **HP and ATK** scale; speed, attack speed,
and `detect` stay fixed. The same multiplier applies to every archetype in the
wave, and `hero.level` keeps climbing for display while every reward reads the
capped L20 rate. This is not Rebirth: no second currency, no reset, no flat
power bought with Souls (Â§11.1).

### Level scaling (harder every level, 20-level run + opt-in endless)

Waves start tiny and ramp slowly. Level 1 is **2 peasants**, level 2 is **3**
(the level's one rule change: +1 body); level 3 is a single **dwarf + peasant**
pair (the dwarf is guaranteed here â€” one scripted hint that dwarves find traps);
from level 4 waves are **3+ heroes** and grow. The breach loss is currently
disabled, so the live fail state is the empty Hoard; L1â€“3 are budgeted level by
level in Â§6.2.

| Levels | Party total | Composition sketch          | Theft/hero | Notes |
|--------|-------------|------------------------------|-----------|-------|
| 1â€“2    | 2 / 3       | Peasants only                | 6â€“12g     | run safe â€” theft only; L2 is the first payday (60g bounty) |
| 3      | 2           | **Dwarf + Peasant**          | 18g       | dwarf **guaranteed** (the one-time trap hint); lost only if **both** breach |
| 4      | 3           | + Fighter                    | 24g       | fighters start appearing; L4 onward use seeded rarity draws |
| **5**  | 3           | Peasant Boss (3Ã— HP, **2Ã— ATK**) + 2 fighters | 30g | boss must **out-threaten the L3 dwarf**, not undercut it (Â§6.2) |
| 6â€“9    | 3 / 4 / 5   | + Cleric, Wizard             | 36â€“54g    | cleric flat ATK heal instead of attacking when sharing a room with non-clerics; wizard joins L6 (AoE + lock-pick) |
| **10** | 5           | Wizard Boss + 4 escorts      | 60g       | boss: 2Ã— HP, 2Ã— ATK, AoE caster |
| 11â€“14  | 5 / 6       | full weighted roster         | 66â€“84g    | **Turtle Knight joins at L12** with 65% armor (flagged weight) |
| **15** | 6           | Dwarf Boss + 5 escorts       | 90g       | boss: 4Ã— HP |
| 16â€“19  | 6 / 7       | elite variants               | 96â€“114g   | elite detect buffs |
| **20** | 7           | Fighter Final Boss + 6       | 120g      | 4.5Ã— ATK, 4.5Ã— HP (1.5Ã— the old final multipliers, flagged). any completed raid wins â†’ run complete |
| **21+** | 6          | endless seeded non-boss draw | 120g capped | opt-in from VICTORY; Ã—1.11 compounding HP/ATK per level; no bosses or elites; L20 rewards |

**Implemented (wave slice):** `HeroState` carries all six archetypes â€” the five
original rows plus **Turtle Knight (`h6`)** from L12 â€” the base `+8%`-per-level
scalar from L4, and boss multipliers, with an extra HP/ATK tier multiplier of
**Ã—1.10 at L6â€“10, then +0.04 per level up to Ã—1.50 at L20** (retuned from the
old Ã—1.50/Ã—1.75 steps by the balance harness, flagged Â§17); bosses take the tier
multiplier **after** their table multipliers. L1â€“L5 stay **scripted** from the table's onboarding/boss parties.
From **L6** `WaveSpawner` draws the non-boss slots from the Â§10 rarity table,
seeded by `run_seed + level`, with the Â§10 party sizes and bosses at 10/15/20;
Turtle Knight's 10 weight is eligible only at L12+ (endless inherits the gate).
**L16â€“19 elites** are a seeded 25% of non-boss heroes with **+10 percentage
points detect** and an "Elite" name prefix (numbers flagged for confirmation).
The RESULTSâ†’BUILD transition advances `run.level` (capped at 20 in regular runs,
uncapped in endless) and the store hands back to BUILD. **M7's run loop**
is in: **any completed regular L20 raid wins â€” even an escaped final boss â€” and
that win outranks an empty Hoard**, so **VICTORY** always reaches NEW RUN and
ENDLESS MODE; an empty Hoard still loses before L20 or in endless, and both a
win and a loss pay **Souls** â€” **21** on a win, **level âˆ’ 1** on a loss
(L20-capped in endless) â€” that carry into the next run and show in the HUD
(Â§11). Each default run now rolls a **fresh seed**; passing an explicit
non-negative seed still replays deterministically. The breach rule is
**currently disabled** (the code keeps it commented). **Boss room-breaking is
shelved**: bosses keep their archetype abilities and still never unlock doors.
**Endless mode is in:** the victory screen's **ENDLESS MODE** button continues
the same board and Hoard at L21 with six seeded non-boss heroes; every endless
level compounds the L20 HP/ATK statline by Ã—1.11 and all rewards stay at their
L20 values (Â§11.1).

- **Breach rule (levels 3+):** if **most of the party** breaches and escapes,
  the level is lost. The denominator is the **wave as spawned**, not the
  survivors â€” killing a hero must never make the threshold stricter (otherwise
  killing 1 of 2 turns the last survivor into "the majority"). Exactly 50% is
  **not** a majority: a 2-hero wave (L3) is only lost if **both** breach; from
  L4 (3+ heroes) two breaches end the run. Fewer than half = partial gold
  theft only. *(Currently disabled in the build by directive; the rule is kept
  commented in `GameState._run_end_reason()` for an easy restore.)*
- **No prestige scaling:** the regular 20-level table is the whole run. There is
  no Rebirth multiplier â€” difficulty comes from the **seeded level roll** (Â§13),
  not from repeating the run. The voluntary **endless** continuation is the one
  post-win difficulty knob: it adds harder waves, not Souls power or a second
  progression axis (Â§11.1; settled Â§17).
- **Dwarf cadence:** guaranteed at L3 only; from L4 on, dwarves are a random
  draw (10%, Â§10 rarity). So the trap-detection threat is a rare spike, not a
  permanent answer â€” revealable traps stay viable most levels.
- Escalation: L2 focus-fire the weakest guard; **L3 the guaranteed dwarf
  arrives** (trap detection enters the game); L4 fighters add real DPS; **L6
  wizard joins** (AoE + the only lock-picker); L5 brings the boss's archetype
  kit, not a lock bypass (**room-smash shelved**). Bosses at 10/15/20 keep their
  archetype kits and scaled statlines (adds, AoE, final escalation).

### Rhythm ultimate (active raid input, once per room)

The raid phase is mostly watching â€” this is the player's one active moment.
When a room's **highest-ATK monster** is charged, a beveled **ULT! button
flashes gold/white** over that room (once per room, per raid). Pressing
**spacebar / clicking** then **activates** the ultimate: a colour-coded ring
appears and **holds still for 0.5 s** so its bands can be read, then a seeded
**circle fills around the room**; a second tap locks its multiplier (the
**TAP / SPACE** cue appears **halfway through**). The circle hands off to the
**timing bar**, whose
marker **parks at the start** for a **0.6 s hold**, then makes one **sweep**;
tap during the sweep to pick the bar band. The two multipliers **multiply**. Activation is optional â€” skipping
(or letting the signal lapse) is a normal attack â€” but the window only opens
while the signal flashes.

**Single vs double ult (per-monster flag):** every monster row carries
`single_ult` (default **false** = **double ult**: circle Ã— bar). **Slime, Bat,
Goblin, Skeleton, and Spider** are `true` (**single ult / weak ult**): activation opens the **bar
preview directly** with no circle roll, no circle multiplier (bar damage uses
x1), and no circle log event. **Every monster still gets the bar.** Their roster
descriptions end with **Weak ult.** and the ready button reads **WEAK ULT** so
the player is not waiting for a ring that never comes. Flagged: "single ult" was
interpreted as skipping the circle entirely rather than shortening it.

**First ULT practice rep (flagged, Â§17):** the **first activation of each run**
is a gentler teaching rep. Its circle fills **50% slower** (the seeded 20â€“30
tick roll becomes **30â€“45 ticks**, about 1â€“1.5 s) and the bar's **good band gains
4 ticks** (clamped to the bar), while the perfect window, band multipliers, and
damage stay unchanged. The rep is spent at **activation**, not at the tap, so a
lapse still uses up the practice attempt and no later room grants a second one.
The bar view reads the widened good half, so the orange band visibly matches the
payout. The ULT tutorial card names the assist, and the ready/activation status
reads **PRACTICE ULT**. Direct `RhythmUltimate` / `RaidSim` constructions keep
the shipped windows; only raids started through `GameState` inherit the rep.
The rep is stored on the run (`DungeonRun.ult_assist_used`) and round-trips
through the run save, so a resume never grants a second one.

- **Ready â†’ lead-in â†’ circle â†’ preview â†’ sweep (M2 ship values):** the first
  hero to enter a room with a living monster opens a **4 s ready window**.
  Activating shows the ring and **holds it at zero fill for 0.5 s** so the
  colour bands read before anything moves (taps ignored in this lead-in), then
  a seeded **20â€“30 tick (0.67â€“1 s) circle** fills â€” a flagged floor (Â§17) so
  every band, including 95%â€“<100%, is reachable. A tap locks the circle band and
  **parks the bar marker at the start for a 0.6 s hold** (taps ignored), then
  the **1 s sweep** begins with the perfect centre at **0.5 s into the sweep**. Hitting **100%** is **too late**
  (x1, no bonus) but the bar still runs â€” it is not a miss; an unused ready
  window or an un-tapped sweep spends the room (**miss**). A **single-ult** room starts at the preview step â€” same preview and sweep, no circle. All five lengths are
  strong defaults, flagged for playtest tuning (Â§17).

**Circle bands (tap as the ring fills):**

| Fill | Band | Multiplier | Colour | Meaning |
|------|------|-----------|--------|---------|
| 0â€“50% | Early | **x1** | **Red** | Too soon â€” no bonus |
| 50â€“75% | Steady | **x1.5** | **Yellow** | Solid charge; TAP / SPACE cue opens here |
| 75â€“95% | Strong | **x2** | **Lime** | Near the peak (flagged hue) |
| 95â€“<100% | Peak | **x2.5** | **Bright green** | The narrow skill-shot sliver; green runs to the late boundary |
| 100% | Too late | **x1** | **Maroon** | Overshoot â€” no bonus; the bar still runs |

Both the main **CIRCLE / TAP / SPACE** prompt and the band name are drawn in a
larger **opaque white font** with a hard **2px black font shadow** that follows
the glyphs â€” no backing rectangle â€” so the ring stays legible over the tile art
during the lead-in; only the halfway mark swaps the prompt to **TAP / SPACE**.
The **bright-green peak now runs to the 100% boundary**, so a green ring always
pays **x2.5** and the ring never turns maroon while the tap would still be peak.
The thick **dark-outlined maroon cap** starts at that same point and runs about
**5px past 100%**, so the **TOO LATE** label (x1) has an unmistakable visual cue. The cap is
**view-only** and never moves the paid peak (95â€“<100%) or late (100%) boundaries.

**Bar bands (hit-anywhere-in-bar model):**

| Band | Multiplier | Meaning |
|------|-----------|---------|
| Perfect | **175%** | Centre window â€” the skill shot |
| Good | **115%** | Band extending out from perfect |
| Baseline | **100%** | Anywhere else on the bar |
| Miss the bar | standard attack | No ultimate this room |

**Perfect-window width scales inversely with monster cost** â€” the easy chaff
sweet spot was halved because it was too forgiving; premium monsters still
demand precision:

| Monster tier | Cost | Perfect (175%) window | Good (115%) band |
|--------------|------|----------------------|------------------|
| Chaff | â‰¤25g | **200 ms** | Â±400 ms |
| Mid | 26â€“59g | 250 ms | Â±250 ms |
| Elite | â‰¥60g | **100 ms** | Â±150 ms |

On the **first ULT of a run** the good band is widened by **4 ticks** (clamped
to the bar), while the perfect window is unchanged â€” the flagged practice rep
above. The table's values are the normal windows every later ULT uses.

- **One activation per room** per raid; the eligible monster is the one with
  the highest ATK (ties â†’ highest cost, then lowest placement id). Room
  composition matters: pairing a high-ATK monster with support means only the
  high-ATK one gets the ultimate.
- **Damage:** `ATK Ã— 3 Ã— circle Ã— band` â†’ bar-only 5.25Ã— / 3.45Ã— / 3.0Ã— a normal
  hit (perfect / good / baseline), multiplied by the circle's x1â€“x2.5
  (peak + perfect = 13.125Ã—). Tune the base multiplier, not the bands (bands
  are the readable promise).
- **Determinism:** both taps and the circle roll are recorded as events in the
  raid log, so replays/seeds stay reproducible (`seed + input log`). Skipping
  is allowed and counts as a miss.
- 8-bit presentation: the ring is a **fully opaque band-coloured track** (early
  red, steady yellow, strong lime, peak bright green, overshoot maroon) with the
  three thresholds marked; the live arc stays **opaque at every progress** and
  **thickens/bulges** toward an oversized green peak target bracket, followed by
  a **~5px dark-outlined maroon too-late cap past 100%**, with the current
  multiplier named beneath it. The **ring and bar keep their y at the viewport
  centre** and follow the RAID camera, while their **x sits over the monster
  that owns the ultimate** so the box hangs on the body firing it. The first tap
  also stamps its own outlined **band label** (e.g. **PERFECT! x2.5** or
  **TOO LATE**) just above that anchor for about **1 s**, so the circle
  multiplier reads independently before the bar verdict; the final verdict
  stamps at the same carrier anchor with the **total multiplier** (base Ã— circle Ã— bar) in the
  one large medieval line â€” no separate small multiplier caption. On resolution
  the charged room also throws short-lived **style-glyph impact particles** in
  the band palette (perfect **bright green + gold**, good **yellow**, baseline
  **off-white**; a miss emits none), with more particles for a perfect tap or a
  high-ATK carrier (Â§15). Both ring labels use opaque text with hard 2px font shadows and no
  backing rectangle. Centre-screen tutorial hints are held while the ring/bar
  is live and resume after the resolution verdict, so no banner lands on the
  circle text. During the minigame the raid advances only the ULT clock:
  movement, hero/monster damage, regen, traps, theft and finish checks stay
  frozen, while taps and the ring/bar still resolve. A **visible tutorial card
  freezes the whole raid** (including the ready clock) until it is read or
  dismissed.
  The bar then appears as a chunky pixel gauge for ~1 s; the hold is scoped to
  the minigame/tutorial, never a generic pause menu, and there is still no
  player character â€” the dungeon fights itself unless you nail the beat.

## 11. Roguelite Meta

- When a run ends (wipe or win): keep **Souls** (meta-currency) by a flat award â€”
  **21 on a win**, **level âˆ’ 1 on any loss** (floored at 0, so an L1 loss pays
  nothing). Rooms opened, heroes killed, and monsters fielded are still reported
  by the balance harness but no longer change the payout. Endless levels use the
  **capped L20 reward level**, so a later endless loss still pays **19 Souls**;
  bounty and theft stay at the L20 rates too (Â§6). Souls are carried across runs
  in this session and the HUD shows the running total.
- **Souls unlock options, not power:** new monster types, new trap varieties
  added to the store pool, an extra egg slot, new starting layouts/themes.
  Souls never sell flat stats â€” a fresh run is never weaker because you haven't
  ground yet. This is the whole meta layer.
- **First-pass vault (in, no Souls tab):** a session-wide vault reuses five
  existing store rows rather than authoring new art: **Boulder (8 Souls)**,
  **Gas Vent (10)**, **Seer (20)**, **Mimic (18)**, and **Blue Dragon (21)**.
  An unlock adds that row to **direct stock only**; stats, gold prices, and the
  egg pool are unchanged,
  and a bought option stays owned across **R/new runs** in the session. Gated
  rows stay visible and clickable in their normal Monsters/Traps tab with their
  **Souls unlock price in purple** (`8 SOULS` / `10 SOULS` / `20 SOULS` /
  `18 SOULS` / `21 SOULS`) in place of a gold price until unlocked. The **first click** spends
  Souls permanently; the **second click** arms the ordinary gold purchase, and
  the following room/monster click completes it through `BuildSystem` *(flagged
  interpretation of "clicking again buys them with gold")*. The separate
  **UNLOCKS** drawer holds the vault cards and keeps the unlock loop visible
  without adding a Souls stock tab. **The five rows and their costs are flagged
  for confirmation** â€” they were chosen to ship the options-only loop, not
  derived from a balance pass.
- Run seed visible + shareable (the graph layout is the replay hook). The
  **UNLOCKS** drawer carries an **UNLOCKS** header and a **seed card** showing
  `SEED Â· <n>` with a **COPY** button, plus the last run's outcome and Souls award.
- **Debug-only disk profile (not a full save):** `user://souls_debug.json` stores
  `{version, souls, vault, stats}`. `stats` sums the four **RESULTS** ticker rows
  (`downed`, `theft`, `bounty`, `escaped`) plus a `raids` count for every completed
  raid, including the run-ending one. Souls spends and raid endings write it
  silently; boot never loads it, and the drawer echoes the totals. Two dev buttons
  under the phase chip (the dev rows stay hidden until **F1** reveals them),
  **LOAD** and **CLEAR**, are the only restore/reset paths â€”
  no start screen. Bad versions, non-object files, unknown vault ids, and invalid
  stat values fail closed. CLEAR erases the debug profile, erases the real run
  save, and starts a fresh game (flagged debug convenience).
- **Run save/resume (auto):** `user://run_save.json` is a separate real run save,
  written silently when the run enters BUILD (fresh run, RESULTSâ†’BUILD, endless
  continuation), after every successful BUILD purchase/refund or Souls spend, and
  on RESULTS/RUN_END. It stores the seed, level, endless flag, Hoard, Souls,
  lifetime totals, vault ids, combat-module flags, corridors, unlocked rooms, the
  lock/key pair, every room's monsters/eggs/trap (including equipped items and
  remaining incubation), the hatched reserve, instance counters, and whether the
  run's practice ULT rep is spent. Boot
  auto-resumes it with a short status line instead of the first-run **welcome**
  card. A RESULTS save finishes the interrupted between-raid cleanup and level
  advance on load, so quitting on the recap keeps the completed raid; a RUN_END
  save restores the victory/loss screen. Headless tests and tools never auto-load
  or auto-save, and explicit `save_run()` / `load_run()` remain available.

### 11.1 Run end (no prestige)

- **Win:** complete the level-20 raid. A run is **20 levels with bosses at
  5 / 10 / 15 / 20**; 20 is the win. **Any** completed regular L20 raid wins â€”
  the final boss may be downed or escaped â€” and the win is checked **before**
  the empty-Hoard loss so VICTORY always reaches NEW RUN and ENDLESS MODE. An
  escaped boss no longer leaves level 20 retryable. Endless waves have no fixed
  boss and still lose only on an empty Hoard.
- **Endless continuation (opt-in):** the VICTORY screen offers **ENDLESS MODE**
  beside **NEW RUN**. ENDLESS keeps the same board, Hoard, Souls, vault, seed,
  and defenders, runs the normal between-raid cleanup, and jumps to **level 21**
  with six seeded non-boss heroes. HP/ATK compound **Ã—1.11 per endless level**;
  bounty, theft, and any eventual loss Souls stay at their **L20** values. No
  extra Souls are paid for entering endless â€” the L20 win already paid 21. An
  empty Hoard still ends the run at any endless level, and bosses never appear.
- **Loss:** the Hoard is emptied (the level-3+ majority breach is currently
  disabled by directive; re-enable it in Â§10/Â§15 when wanted).
- **Either way:** the run ends, **Souls are awarded**, and unlocks carry over.
  There is **no Rebirth**: no second currency, no stacked "new game+" multiplier,
  no re-locking of content. Endless is a voluntary continuation of the same run,
  not a prestige reset; a finished run is a score plus Souls, not a harder copy
  of the game bought with power.
- **Demo flag (opt-in config, not a rule change):** `[demo] enabled` / `demo.enabled`
  in `project.godot` (default false) ends any regular run in **VICTORY after the
  level-5 raid** (win checked before the empty-Hoard loss) and pays **0 Souls** on
  either outcome, with ENDLESS MODE hidden and refused. Normal 20-level and Souls
  rules stay untouched when off. *(Flagged: short build/demo switch only.)*
- Souls are spent from gated stock rows or the sidebar's **UNLOCKS** drawer
  (Â§6, Â§13), never flat stats. The drawer's seed card shows the run seed, a COPY
  button, and whether the last run was won or lost â€” the share hook is the
  layout, not a prestige count. *(The award/carry/HUD readout, the vault layer,
  and the seed card are in; the unlock rows/costs and the second-click gold-buy
  interpretation are flagged for confirmation.)*

**Why cut Rebirth:** it duplicated the 20-level run with a bigger number while
adding a second progression axis to balance. The roguelite loop already ends in
a fresh board and a new seed each run; Souls give the long-term pull.

### 11.2 Strategy meta-loops

Three compounding build identities. Numbers are targets, not final.

| Loop | Core buys | Compounding | Counter |
|------|-----------|-------------|---------|
| **The Kill Floor** | Silent Maw / Skullsplitter + cheap permanent traps | Masterworks on the inbound key path charge twice per raid | Dwarf reveals `Skullsplitter`; `stealth+` can only be tanked or routed around; swarms spread single-target hits |
| **The Roach Motel** | one lock + Key Room, Frank's grapple, golem block, webs | Slowdown pays twice â€” the key run re-walks every room | No boss opens doors; wizard's 25% pick; must pivot to raw monsters by L4 |
| **The Hatchery** | cheap eggs + mimics, golems | `detect` is irrelevant against monsters; strongest late roster | Wizard AoE, boss waves, and the L3 breach rule while the board is soft |

**Counter clock.** Each loop's counter is telegraphed by level, so pivoting is a
skill rather than a gotcha: guaranteed dwarf + breach-majority (L3), boss
archetype kit at L5 (**room-smash shelved**), **wizard joins â€” AoE + the 25%
lock-pick** (L6), dwarves become random draws (L4+), elite detect buffs (L16+).
No counter is ever "the boss unlocks your door."

### 11.3 Hero names

Heroes draw a name from a **per-class name pool** at spawn, so a wave reads as
"Bryn the Peasant" rather than "peasant #3". Names are cosmetic only: an escaped
hero carries nothing forward, and a used name **may be reused** by a later
same-class hero of the same or higher level â€” same name, new body, no
continuity. No portraits, no grudges, no returning nemesis. The only persistent
identity in the game is the dungeon.

## 12. Addictive-loop checklist (why it sticks)

- Raid = 1â€“3 min; full run = 20 levels â‰ˆ 25â€“40 min; one-more-run restart < 5 sec.
- Gold drains from the Hoard in real time as heroes loot it â€” the watching
  phase stays tense without input, and the per-room **rhythm ultimate** gives
  one skill-expression beat at a time (easy for chaff, 100 ms for elites).
- Egg timers create scheduled return hooks *within* a session.
- Graph layouts are shareable/puzzly â€” screenshot bait.
- Escalation: each level changes one hero rule; bosses at 5/10/15/20 are
  milestone spikes, and every run ends in a fresh board, new seed, more Souls.

## 13. Tech Plan (Godot 4.7)

- **Scenes:** exactly **one real scene** â€” the **Dungeon scene**
  (`dungeon.tscn`, exists: build + raids + the in-board sidebar). The shop is an
  **in-scene sidebar overlay** in BUILD, including the lap immediately after
  RESULTS, not a separate scene or phase. Raid sim and meta UI are
  **components/overlays inside that scene**, not separate scenes
  (`raid_sim.tscn` / `meta_ui.tscn` are at most sub-scenes).
- **Window/display:** starts **windowed**; **F11** or **Alt+Enter** toggles
  fullscreen from any phase through `scripts/ui/display_mode.gd`, and the status
  strip reports the new mode. Presentation-only â€” no sim, build, or economy rule
  reads it.
- **Data:** all content tables (Â§5, Â§8, Â§9, Â§10) live in `data/*.tres` (Godot
  Resources) or JSON â€” data-driven, not hard-coded, so AI/agents can edit
  balance without touching scenes.
- **Data schema:** one frozen schema per content type (monsters, heroes, traps,
  items, eggs) with a `schema_version`. Combat modules (Â§16.2) may only **add**
  optional fields; the base schema never changes shape.
- **Determinism:** separate seeded RNG streams per system (`spawn`, `detect`,
  `loot`, `crit`) so tuning one system never invalidates unrelated replays.
- **Balance harness (first pass shipped):** a headless CLI sim (`scripts/tools/
  balance_harness.gd`) runs N seeds Ã— fixed `balanced` / `monsters` / `traps` /
  `half` / `items` / `expensive_items` / `bait_and_key` build policies (`all`
  runs the seven) through the real raid loop and prints per-level win/breach/
  theft/bounty/gold/ULT rows plus a JSON report. `traps` and `monsters` are
  pure-stock runs, `half` alternates trap and monster rooms, `items` fills
  monsters then equips the cheapest affordable item on each holder (one per
  monster), and `expensive_items` uses the same build but tries the **priciest**
  affordable item first (falling back down the price ladder when gold is short).
  `bait_and_key` is the advanced ceiling: it reserves **150g** before corridor
  buys, installs the one lock on the last free-L corridor (8â€“11), keeps rooms 2
  and 5 as traps on the key run, fills the other rooms from a rotated **mix of
  monster types**, and baits the room-1 guard so a hero that misses the seeded
  wizard pick crosses both trap rooms twice. Corridor buys in the other policies
  stop once only **65g** remains, reserving enough Hoard to field two cheap
  defenders; otherwise every policy is an identical level-1 wipe. Breach is a
  reported metric only (the loss stays disabled), no ULT taps are sent by
  default, and invariant failures exit non-zero; the Â§16.2 acceptance tests run
  here. `--ult=good` is a flagged harness-only estimate: every ready room gets
  one scripted **GOOD** circle (steady Ã—1.5) + **GOOD** bar (Ã—1.15) tap with the
  raid frozen for the minigame, exactly as the UI does; it does not change the
  shipped ULT rules or input handling.
- **Persistence (shipped scope):** Souls and vault unlocks carry across
  R / **NEW RUN** in memory, and `user://run_save.json` auto-resumes the live
  gold/board/level/seed run on the next boot (no start screen). It is written on
  BUILD entry, after BUILD purchases/Souls spends, and on RESULTS/RUN_END; a
  RESULTS save finishes the interrupted cleanup and level advance on load, while
  a RUN_END save restores the victory/loss screen. Headless tools skip both the
  autosave and the boot resume. The separate debug profile at
  `user://souls_debug.json` still silently saves Souls, vault ids, and the
  lifetime sum of the four RESULTS stats plus raid count; its **LOAD** / **CLEAR**
  buttons remain the only manual file paths. Versioned seed cards
  (`seed + module flags + outcome`) remain the shareable replay format.
- **Hero budget:** a max-concurrent-hero cap (e.g. 12); a wave that would exceed
  it converts the overflow to elite upgrades instead of unbounded bodies.
- **Accessibility:** wider-window rhythm mode, input-lag compensation, and
  colorblind-safe ultimate bands (the 100 ms elite window needs an out). The
  shipped **first-ULT practice rep** is the first slice of this: a slower opening
  circle and a +4-tick good band, flagged for tuning.
- **Combat modules:** later systems (armor/pierce, slow, elements, paralysis)
  are opt-in modules (Â§16.2) â€” `combat.modules.<id>` config flags + files in
  `data/combat/`. The base sim must run and pass tests with all modules off.
- **Tilemap:** `dungeon_tiles.png` with a TileSet resource; creature sheet as
  `SpriteFrames`/AtlasTextures for monsters and heroes.
- **Sim:** deterministic tick simulation (fixed 30 Hz) so replays and seeds work;
  hero pathfinding = priority-weighted A* over the room graph (Â§10), local
  movement = simple steering. Rhythm-ultimate timing inputs are logged as events
  (`seed + input log`) so replays remain deterministic.
- **Invariants enforced in one place** (`RoomValidator`): â‰¤4 monsters OR 1 trap,
  board â‰¤12 rooms, hoard reachable, key room reachable **without crossing the
  lock**, exactly one key per lock.

### 13.1 As-built state (decoded from `dungeon.tscn`)

- Two `TileMapLayer`s: main (floors) + `TileMapLayerTop` (wall tops, y-sorted,
  `z_index=2`). Both share one `TileSet` from `dungeon_tiles.png`.
- Current map = a **4Ã—3 grid of 12 identical rooms** (~8Ã—6 tiles each) â€” this is
  already the **fixed 16-room (4x4) board cap** (Â§4.1), not a test grid to grow. Gaps
  between rooms are where purchased corridor links sit; there are no general
  doors.
- **Top-left room = hero entrance.** The sprite at (575, 496) is the **Keeper's
  loot hoard** â€” not a hero. Heroes steal from it during raids and teleport out;
  **hoard empty = run over** (the level-3+ majority breach is currently disabled
  in the build).
- **Starting layout:** a zigzag stair-step (0-1-5-6-10-11-15) is open and
  linked for free, starting one room right then alternating down/right; the other
  nine rooms need purchased corridors (M0).
- **Corridor sprite:** the tilemap-baked starting-L connectors have been erased;
  a reusable `CorridorSprites` layer now spawns one square-tile sprite for **every**
  graph corridor, including the five free starting links, at its gap. It reuses
  the old atlas halves (3 rows for side-by-side rooms, 2 rows for stacked rooms
  so the one-tile gap gets a top lintel) with a brief fade-in. Purchased links add
  a short gold gap streak; starting links do not. Sales and new runs drop stale
  sprites. The graph still owns the link, and a valid entranceâ†’Hoard path is
  required even with no baked art; the sim never reads the sprite.
- **Contained HUD:** `scripts/ui/hud.gd` owns the overlay â€” a combined
  Hoard + Souls plate (Souls right-justified), phase
  chip, the **store sidebar** (three stock tabs â€”
  **Monsters / Traps / Items** â€” plus an **UNLOCKS** button on the row below that
  opens a drawer starting closed; there is no separate EGGS tab), action buttons,
  and one short status strip. The
  sidebar is the one store UI and shows in **BUILD**; RAID and RESULTS hide it.
  Its Monsters tab scrolls every direct-stock monster cheapest-first as
  per-monster cards that are themselves the **Buy Monster** control. Every roster
  card puts a **32px CC0 icon, name, and gold price** in its title row, then two
  stat lines (`ATK` / `HP` / `SPD`, then `ATK SPD` / `REGEN`), optional
  **PIERCE** / **RANGED** keyword pills, and the roster description at one size
  above the floor. The Monsters tab opens with the conditional **HATCHED
  MONSTERS!** reserve section above direct stock (hidden while empty); between
  the direct-stock rows and **UNLOCKABLE** sits the
  **EGGS** section (inside the same Monsters scroll): the `EGGS` header, exact
  description **â€œPlace in room and keep them safe till they hatch!â€**, the
  incubation count, a **BUY EGGS** divider, and four **Buy Egg** cards (Bat,
  Skeleton, Frank, Red Dragon) with bright yellow **45% OFF Â· WAS Ng**
  discount banners computed from `economy.egg_price_percent`. Traps
  lists the six Â§6.1 trap cards; Items lists the fourteen Â§8 items, and each
  trap/item card carries a **32px CC0 icon right-justified** beside its price
  and subtitle (the LOCK + KEY card gets one too). The three tab labels carry
  **14px nearest-filtered chips**: `Ac_Medal04` / `I_Crystal03` / `S_Buff12` for
  Monsters/Traps/Items. Stock icons come from `496_RPG_icons_cc0/`; all sidebar
  icons are presentation-only.
  Click a placed monster to select it (gold ring + pinned popups), then click an
  item card to buy + equip; item card then monster works the same way (Â§8).
  The **UNLOCKS** drawer holds the session vault cards and the seed card. No numeric hotkey chip
  is drawn in the store; the starter **1/2/3** shortcuts stay active but
  unlabelled. The egg-only Dragon Whelp has no Monsters-tab direct-stock row and
  appears only as the Red Dragon **Buy Egg** card in the egg section, open from
  level 1; Souls-gated direct-stock rows sit under **UNLOCKABLE** and show their
  Souls unlock price in purple (`8 SOULS` / `10 SOULS` / `18 SOULS` / `20 SOULS` /
  `21 SOULS`) until the first click unlocks them permanently, and the second
  click arms the normal gold purchase (Buy Egg is never Souls-gated). Hovering a
  Buy Egg card expands the fragile/incubation/no-refund warning beneath it; a
  hovered egg room draws the same warning on the board. The **LOCK + KEY** card
  expands a matching hover detail with **PLACE LOCK** / **PLACE KEY** steps; the
  key is a free marker and only wizards may pick. With the card armed, hovering a
  built corridor draws
  **PLACE LOCK HERE Â· CLICK TO STAGE THE KEY**; while the corridor is staged, an
  eligible room draws **PLACE KEY IN ROOM**. Once placed,
  hovering the lock or Key Room echoes the pick/backtrack rule in the help strip
  and on the board.
  The action button reads **START NEXT WAVE**. An always-visible **1x / 3x**
  fast-forward button sits directly under the phase chip, independent of the F1
  dev rows; it scales playback pacing only (the sim still runs fixed 30 Hz
  ticks) and the ULT minigame stays at 1x. Four
  dev buttons sit below it behind an **F1** toggle (hidden by
  default so normal play reads as the game): **DBG L20** jumps the
  current run straight to level 20 with **6000g**, clearing endless and restoring
  the normal boss/win rules, while **DBG ENDLESS** skips the boss and jumps the
  same run straight to endless L21 with the same **6000g** stipend. Both preserve
  the board, seed, Souls, and vault, clear run-end/live-raid state back to BUILD,
  and pay no extra Souls. The second row holds **LOAD** / **CLEAR** for the debug
  profile. They are dev shortcuts, not economy rules. At RUN_END the HUD adds
  **NEW RUN** on either outcome and **ENDLESS MODE** only on VICTORY, beside the
  Souls award card; the controller feeds it state and reacts to its signals. UI
  is rectangles and short copy, not a long control-sentence bar.
- **Sell affordance:** `scripts/ui/unit_view.gd` draws a forged gold/white
   **SELL <refund>g** button above a hovered placed monster, trap glyph, **or
   built corridor gap** in BUILD, using the same button language as the raid ULT
   cue. Hovering arms it; clicking the token, glyph, or gap pins it (on a monster
   the pin outranks hovering elsewhere until one of its buttons is clicked,
   another token is clicked, or a stock card is selected); clicking the
   button calls `BuildSystem.sell_monster()` / `sell_trap()` / `sell_corridor()`
   for a 50% refund (1g floor). A corridor whose sale would cut the only path to
   the Hoard or Key Room draws a grey disabled button and never sells. On the
   locked corridor the button is live and reads **SELL LOCK 60g**: it calls
   `BuildSystem.sell_lock()` for a **100%** refund, keeps the corridor built,
   clears the lock + key marker, and re-arms the **LOCK + KEY** card. Eggs never
   draw the button, items are lost, and the whole affordance clears during
   RAID/RESULTS.
- **Move affordance:** `scripts/ui/unit_view.gd` draws a matching forged
  **MOVE** button immediately right of **SELL** on a hovered or pinned monster.
  While a move is armed that monster draws dim/disabled, SELL is greyed, and
  the button reads **CANCEL**. Clicking a valid room calls
  `BuildSystem.move_monster()` for free, keeping the monster's id, stats, and
  item; invalid rooms keep the move armed. It is BUILD-only and greys the MOVE
  button when no legal destination exists.
- **Results â†’ BUILD:** RESULTS waits for a click/Space with a **CLICK TO CONTINUE**
  prompt, then a full-screen overlay fades in over **2 s** and the same board and sidebar return with the next wave
  armed (no scene switch, store phase, or Back button). `GameState` runs the
  between-raid cleanup behind the fade (roamer return, slime split, surviving-egg
  hatch, full-HP monster restore, level advance); the sidebar shows the live
  Hoard and the next level. Placements spend gold immediately (a reserve deploy
  is free), every Buy Egg card in the Monsters-tab egg section is open from
  level 1, and corridor purchases stay available on board gaps.
- **Raid camera:** presentation-only `scripts/ui/camera_rig.gd` on `Camera2D`.
  BUILD/RESULTS frame the whole board at **1.2Ã—**; during a raid it zooms to
  **2.0Ã—** (about half the board) and smoothly follows the **centroid of living
  heroes**, clamped to the board.
  Snaps on phase changes, follows during RAID; the sim never reads camera state,
  so replays and fixed-step tests stay deterministic.
- Implication: building = buying the specific 15g corridor gap that opens a
  room, then filling its slot, and the existing tilemap is the whole playfield.
  Open-to-open gaps are routing shortcuts. No map growth code, no room-template
  purchase, no door tiles to author.

## 14. Milestones

| M | Deliverable                                        | Done when |
|---|----------------------------------------------------|-----------|
| 0 | Board + tilemap render, starting zigzag, corridor unlocks | 16-room (4x4) board exists; starting zigzag open; further rooms behind corridors |
| 1 | Graph + hero pathfind, loot + teleport-out        | a hero walks Entranceâ†’Hoard, loots, teleports out |
| 2 | Monsters + combat + regen + rhythm ultimate + â‰¤4-cap validator | slime & skeleton kill a hero; a lone slime splits; a circle Ã— bar ultimate lands |
| 3 | âœ… Gold economy (lose curve, tapered bounties)    | hoard drains; kill bounties = 10g Ã— level through L7, then +5g/level (flagged); hoard-empty ends the run; L3+ majority breach is currently disabled |
| 4 | âœ… Traps, items, bait-weighted routing                | hero bait changes a hero's route; traps dodge locally |
| 5 | âœ… Eggs + incubation + reserves                       | egg hatches at RESULTSâ†’BUILD; the hatched monster deploys free from the reserve; Buy Egg hover and egg-room hover warn about the fragile/incubation/no-refund gamble |
| 6 | âœ… Single key/lock + inbound backtrack + wizard pick   | hero backtracks to key, re-walks gauntlet, then loots; lock regenerates next raid |
| 7 | âœ… Run structure: 20 levels, bosses 5/10/15/20, Souls meta | full loop, restart in <5 s |
| 8 | âœ… Headless balance harness; Souls vault (2 traps + 2 monsters), balance, juice | harness sweeps N seeds Ã— fixed policies and reports per-level rows; vault/seed card in; unlock rows/costs, tuning, and juice remain flagged |
| 9 | âœ… Combat modules: framework + default-on `armor_pierce`; base armor/pierce fields; Turtle Knight | `armor_pierce` ships on via config but accepts per-run flags to override; `data/combat/<id>.json` loads through one sim hook; base percent armor (including Turtle Knight's 65%) and pierce always apply; module rows only override raid instances; other modules remain unshipped |

**M0â€“M6 are implemented:** `DungeonGraph` models the fixed board and starts
the top-row/right-column L open, `BuildSystem` purchases specific 15g corridor
gaps (unlocking a sealed endpoint, or adding an open-to-open shortcut) and can
sell them back, and
`dungeon.tscn` renders buys via `BuildOverlay` + HUD. M1
adds `Pathfinder` (deterministic A*), `LootSystem` (`6g Ã— level`), and `RaidSim`
(30 Hz, Entrance â†’ Hoard â†’ loot â†’ teleport out), played back through
`RaidView` and Space-to-raid controls. The A* now applies the Â§10 priority
weights per room: monsters repel, empty/trap rooms are baseline, and a baited
monster lures heroes onto its route. M2 adds the 16-row monster roster
(`data/monsters.json`), room contents behind the â‰¤4-monster-XOR-1-trap
validator, stationary monster combat (heroes first; lowest-HP targeting) with
passive per-second regen on every living guard, and roaming Bats and Ghosts as
the moving exceptions (run-seeded corridor hops, untargetable
in flight, lair return at RESULTSâ†’BUILD), the rhythm ultimate (4 s ready â†’
seeded 20â€“30 tick circle (x1â€“x2.5) â†’ 0.6 s parked preview â†’ 1 s sweep â†’ 175/115/100 bar), slime splits between raids (before
the full-HP monster restore), monster placement (a scrollable cheapest-first
roster of **Buy Monster** rows with no visible 1/2/3 badges; the starter
shortcuts stay active, Buy Egg cards live in the Monsters-tab egg section
between direct stock and UNLOCKABLE, and Dragon Whelp is
egg-only), and `UnitView`. The wave slice adds all six hero archetypes with the
HP/ATK scalar and boss multipliers (plus the flagged late tier multipliers),
scripts L1â€“L5, and advances `run.level` at RESULTSâ†’BUILD (the phase chip shows
the level). M7 adds the seeded L6â€“20 rarity
draws and L16â€“19 elite variants. RESULTS
is read-only: it stays visible until a click/Space, fades for **2 s**, then the
same BUILD board and sidebar return with the next wave armed â€” no Continue button, store phase,
or scene switch. The sidebar registers the **Monsters / Traps / Items**
tabs plus an **UNLOCKS** drawer, the live Hoard, the next level, and a
**START NEXT WAVE** button;
placements spend gold immediately. The HUD is contained in
`scripts/ui/hud.gd` as compact panels, tabbed stock lists, and one short status
strip; the sidebar shows in BUILD only. Acceptance is headless
(`tests/test_m0*.gd` â€¦ `tests/test_m6*.gd`, `tests/test_store_scene.gd`): the
five-wave parties and boss statlines, slime + skeleton down a peasant, a lone
slime splits at RESULTSâ†’BUILD, a bat roams a seeded path and returns to its
lair, a perfect skeleton ultimate lands for 41, and results wait/fade directly
into a level-2 build with the same three-stock-tab sidebar plus UNLOCKS drawer
(closed by default). M3 adds the Hoard
economy: a downed hero pays the tapered bounty (`10g Ã— level` through L7, then
+`5g Ã— level` from L8, flagged) into the same pile as theft (`6g Ã— hero level`),
and an empty Hoard ends the run at any level. The
level-3+ **strict majority of the spawned wave** breach loss is currently
**disabled by directive** (the rule stays commented; levels 1â€“2 were always
safe). The loss check runs at raid end, so same-raid bounty income counts
first; RUN_END hides the sidebar and offers a **NEW RUN** button (or **R**) for
a fresh run. M4 adds the
four traps + two masterworks, the
item shop (hero bait, attack/interval/max-HP gear), local trap avoidance, and
the baited-monster route override. M5 adds **eggs**: `data/eggs.json` is a
four-row fixed pool (Bat, Skeleton, Frank, Red Dragon) whose rows are bought from
the **Buy Egg** cards in an **EGGS** section inside the Monsters tab (between
direct stock and UNLOCKABLE, with the description â€œPlace in room and keep them
safe till they hatch!â€ and yellow **N% OFF Â· WAS Ng** discount banners from
`egg_price_percent`); eggs share the room's four monster slots as
fragile destructible defenders, incubation counts only surviving completed raids
at RESULTSâ†’BUILD, and hatched monsters deploy free from a reserve. Destroyed or
unhatched eggs never hatch; R starts clean. M6 adds **the one key/lock pair**: the 60g pair takes two clicks from the LOCK +
KEY card â€” a built corridor for the lock, then a player-chosen open, non-fixed
room on the entrance side for the key (a free marker that uses no monster or trap
slot) â€” wizards roll a seeded 25% pick,
everyone else backtracks to the key and re-walks the gauntlet, and the door
re-locks at the next raid. Bosses never pick. **M7 shipped:** L6â€“20
parties now draw from the Â§10 rarity table seeded by `run_seed + level` (L1â€“5
stay scripted), Turtle Knight joins at L12 with 65% armor, and L16â€“19 elites add
+10 detect to a seeded 25% of non-boss heroes (numbers flagged for confirmation).
The **L20 win + Souls core** is in: **any completed regular L20 raid wins**,
boss downed or escaped, and that win outranks an empty Hoard so VICTORY always
reaches NEW RUN and ENDLESS MODE; wins pay **21 Souls** and losses pay
**level âˆ’ 1**, the total carries across session runs, and the HUD shows it. Each
default run rolls a fresh seed; explicit seeds still replay deterministically.
Boss room-breaking is **shelved**: bosses keep their archetype abilities and
still never unlock doors. The closed UNLOCKS drawer and seed card carry the
four gated store rows (rows/costs flagged). M9 adds base `armor`/`pierce` fields
on monsters and heroes plus `armor_pierce` module overrides; the module ships
**on by default** with Fighter/Dwarf 25 armor, Spike Pit/Skullsplitter trap
pierce, and +1 ATK on the eleven non-piercing monsters. The first L12 BUILD
return teaches the counter with the one-shot `ARMOR` card.

## 15. Design Decisions (locked)

- **Corridors:** pure traversal only â€” nothing placeable in them. Corridors
  themselves are a purchased resource at **one fixed price (15g)** â€” no
  length/straightness scaling. Each purchase is the **gap between two specific
  adjacent rooms**; at least one endpoint must already be open. Buying a gap
  with a sealed endpoint **unlocks that room** for content placement, while two
  open endpoints buy a **routing shortcut**. The room slot itself already
  exists, so corridors are the **only board purchase**. The **starting layout**
  is a zigzag stair-step (0-1-5-6-10-11-15), already open and connected for free,
  starting one room right then alternating down/right; the other nine rooms cost
  one 15g corridor each.
- **No general doors:** corridors are the only connections. The single **locked
  door** (Â§4.1) is the only door in the game; there are no normal, one-way, or
  reinforced doors. The board is **12 rooms, fixed for the whole run** â€” gold,
  not space, limits the build, so 6â€“9 filled rooms is a normal board.
- **Locks:** max **one lock + one key** per dungeon. **Only a wizard can pick a
  lock, at ~25% per attempt**; all other archetypes must fetch the key and
  backtrack inbound. **Locks regenerate after every raid** (budget resets each
  level). The **60g pair** takes two clicks from the LOCK + KEY card: first an
  **already-built corridor** for the door, then any open, non-fixed room on the
  entrance side that is reachable from the Entrance without crossing the door.
  The **Key Room** is a **player choice**; a refused room leaves the corridor
  staged and costs nothing. The key is a **free marker** â€” it uses no monster or
  trap slot â€” so the room keeps the normal content rules. A picked
  or keyed lock opens **party-wide for that raid**;
  bosses never unlock doors. **Room destruction is shelved** â€” bosses use their
  archetype abilities and stat multipliers only.
- **Bosses use archetype kits:** at **5 / 10 / 15 / 20** a boss brings its
  archetype's normal abilities and scaled statline: Peasant, **Wizard (L10)**,
  Dwarf, and **Fighter Final (L20, 4.5Ã—/4.5Ã—, 1.5Ã— the old final multipliers)**.
  **Room-breaking is shelved**; bosses do not smash rooms, pick locks, or unlock
  doors.
- **Trap detection:** every **non-dwarf** archetype has a **1â€“10% `detect`**
  chance; the **dwarf** is the dedicated detector (~75%, trap-detector tank).
  **Detection is shared knowledge** â€” if one hero detects a trap, the whole
  party knows and avoids it. **Avoidance is local** â€” a hero steps around the
  trap but still walks the room; `detect` never reroutes the graph. Shared
  reveals clear at raid end; cooldown and vent state reset at the next raid
  start.
- **Hero path priority:** entering a room costs `1 - priority`: monster **0.0**,
  nothing **-0.1**, trap **-0.1**, baited monster **+0.2**; `avoid` heroes pay
  **-0.4** for a guard and `seek` heroes treat one as **+1.0**. A living baited
  monster overrides the guard row â€” the lure is the routing signal. Lower total
  wins; ties go to the lowest room id. Traps stay graph-neutral because
  avoidance is local; the route is chosen at raid start.
- **Archetype pathing strategies:** **Peasant and Wizard** use a seeded
  `random` corridor walk capped at the shortest route **+4 rooms**, **Dwarf and
  Turtle Knight** keep the avoiding priority route (empty/trapped halls toward
  loot, around monsters), **Fighter** uses `seek` (monster rooms are free entry â€” monsters
  first, then the Hoard), and **Cleric** uses `follow` (copies a party
  member's raid-start route, random when alone). All strategies end at the
  Hoard, bosses inherit their archetype's, and later key/resume legs reuse the
  strategy except a follower's fallback to `avoid`.
- **Roamer corridor collisions:** a roaming Bat or Ghost never passes a hero in
  a corridor. It holds its roam hop while a hero walks any corridor into its
  settled room, and an in-flight roamer aborts back to that room if a hero enters
  the same corridor; the fight resolves in the room. Any mid-corridor hero counts
  as a collision risk (flagged), so the roamer does not chase a hero travelling
  its direction.
- **Rhythm ultimate:** once per room per raid, the room's **highest-ATK
  monster** flashes a **gold/white ULT! button**; spacebar/click **activates**
  a **0.5 s still-lead-in** then a seeded **20â€“30 tick circle** (x1â€“x2.5;
  red/yellow/lime/bright-green-through-100%/maroon-cap-past-100% bands, TAP / SPACE cue at halfway, 100% = too late x1),
  then the bar marker **parks at the start for 0.6 s** and the **1 s sweep**
  starts. Bar bands:
  **175% (perfect) / 115% (good) / 100% (baseline)**. Perfect window: chaff
  **200 ms**, mid 250 ms, elite **100 ms**. Damage = `ATK Ã— 3 Ã— circle Ã— band`;
  both taps are logged for deterministic replays. The **first activation of each
  run** is a flagged **practice rep**: the circle fills **50% slower** and the
  good band gains **4 ticks** (clamped), with the perfect window and payouts
  unchanged; the rep is spent at activation and persists in the run save.
  **Weak ult** rows
  (`single_ult`: **Slime / Bat / Goblin / Skeleton / Spider**) skip the circle and fire the **bar
  only**; every other row fires the full **circle Ã— bar**. Impact particles are
  presentation-only: style glyphs in band colours, with more particles for
  perfect and high-ATK carriers (**ATK â‰¥ 13** upper-quartile, **â‰¥ 40** dragon-tier;
  cutoffs and flat bonuses flagged), capped at 28.
- **ULT readability (presentation only):** the circle track, fill, backing and
  marks are **fully opaque**, and both the **CIRCLE / TAP / SPACE** prompt and
  band name are opaque text with hard **2px black font shadows**, never a dark
  rectangle plate. Green ends exactly where the sim flips to **TOO LATE** (x1), so
  the label never calls a still-green ring late. Centre-screen tutorial hints
  pause while the ring/bar is live and resume after the verdict; the verdict
  stamp appears on **resolution only**. During the minigame only the ULT clock
  advances â€” movement, combat, regen, traps, loot and finish checks are held â€”
  and a visible tutorial card holds the entire raid until dismissed. **On
  resolution** the room also throws short-lived world-space **impact particles**:
  monster-style glyphs alternating with the band colour (**bright green + gold**
  perfect, **yellow** good, **off-white** baseline, muted grey only for a miss,
  which emits none). Counts start from the style's spark recipe and grow by
  **+6 perfect / +2 good**, plus **+4** for a high-ATK carrier (**ATK â‰¥ 13**, the
  flagged upper-quartile cut of the 16-row roster) and another **+6** for a
  dragon-tier carrier (**ATK â‰¥ 40**, flagged), capped at **28**; a miss emits
  none. The particle recipe is pure presentation data and the sim never reads
  it. Band math and payouts are unchanged.
- **No trap disarming â€” avoidance is enough.** Wizards/bosses cannot remove
  traps; `detect` only lets a hero step around a revealed trap in the same
  room, and the reveal does not outlive the raid. Traps must be answered by
  routing, chaff, or tanking them.
- **Traps are permanent purchases.** All six rows â€” cheap **25/35/90/75g** and
  masterworks **320/250g** â€” are cooldown-gated and never consumed. No uses per
  raid and no re-arm fees; the higher prices, not a per-raid chore, are the gold
  sink. Trap sales refund 50% of those base prices with the shared 1g floor.
- **Looted heroes teleport out instantly** â€” no post-loot backtracking.
  Backtracking exists only for the inbound key run.
- **Results exit waits for confirmation:** after a raid, RESULTS stays fully
  visible until a click/Space (prompted by **CLICK TO CONTINUE**), then fades to
  black over **2 s** and the same **BUILD board and sidebar** return with the next
  wave armed; there is no store phase, Continue button, Back button, or scene
  switch. Between-raid cleanup (roamer return â†’ slime split â†’ surviving-egg
  hatch â†’ full-HP monster restore â†’ level advance) runs behind the fade on RESULTSâ†’BUILD.
  The sidebar action always reads **START NEXT WAVE** and launches the raid
  immediately; corridors are still bought on board gaps.
- **Lose curve:** levels 1â€“2 theft only (run safe); levels 3+ a **majority
  breach** loses the level *(currently disabled in the build by directive â€”
  re-enable with the commented check)*. Hero kill bounties are `10g Ã— level`
  through L7, then grow **5g per level** from L8 (`10g Ã— 7 + 5g Ã— (L âˆ’ 7)`;
  flagged Â§17).
- **Breach denominator:** when enabled, the majority is counted against the
  **wave as spawned**, not against survivors â€” killing heroes never tightens
  the fail state, and exactly 50% is not a majority (so a 2-hero wave loses
  only if both breach).
- **Theft:** a looting hero steals `6g Ã— hero level` from the Hoard. No carry
  cap, no percent cap â€” the pile is the only thing touched.
- **No mid-raid leveling:** heroes do not level up during a raid; their level is
  fixed at spawn and drives bounty + scaling.
- **Hero roster:** peasant (weak), fighter (melee balanced), wizard (ranged
  glass cannon, only lock-picker), cleric (flat ATK heal to every non-cleric in
  the same room instead of attacking), dwarf (trap-detector tank), and **Turtle
  Knight** (65% armored tank, L12+ with flagged draw weight). Peasants and
  wizards roll random routes; dwarves and Turtle Knights avoid guards.
- **Run end:** 20 levels; **bosses at levels 5 / 10 / 15 / 20**; **any completed
  regular level-20 raid wins** (boss downed or escaped) and the win outranks an
  empty Hoard. The VICTORY screen may opt into **endless mode**, continuing the
  same run at L21 with six seeded non-boss heroes whose HP/ATK compound Ã—1.11
  per level above 20; bounty, theft, and Souls stay at their L20 values, and
  no extra win award is paid. It is a difficulty continuation, not **Rebirth /
  prestige** â€” a finished run awards **Souls**, which unlock **options**
  (monster types, trap varieties, an egg slot, layouts), never flat power. The
  shipped first pass gates five direct store rows through a session vault (Â§11);
  a fresh run keeps its base options and is never weaker for lack of grinding.
- **Monsters do not level:** no XP, no veteran pips. A maxed room upgrades by
  **selling a monster for 50% of its roster price (rounded down, 1g floor:
  25g â†’ 12g, 90g â†’ 45g) and buying a bigger body** â€” the roster is the ladder.
  The BUILD-only affordance appears on hover/click of a placed monster; clicking
  the token pins the forged **SELL** button so it stays reachable. Traps use the
  same affordance and refund 50% of their base price. Items are lost and eggs
  are not sellable. A placed monster can also be relocated for free in BUILD
  from the matching **MOVE** button beside SELL, keeping its id, stats, and
  equipped item.
- **Egg risk and discount are explicit UI:** hovering a **Buy Egg** card expands
  **FRAGILE. INCUBATES FOR 1â€“2 RAIDS.**, the egg's HP and no-attacks line, and
  **NO REFUND Â· DESTROYED = NO HATCH** under the card; the tooltip repeats the
  warning after every refresh, and a BUILD hover over a room holding eggs draws
  the same warning plus help-strip copy. Each card also carries a bright yellow
  discount banner showing the real saving derived from
  `economy.egg_price_percent` (currently 55 â†’ **45% OFF Â· WAS Ng**). This is copy
  only â€” it does not change egg rules, pricing, or slots.
- **Hatched reserve is conditional and pinned to the top:** the Monsters tab
  leads with its own **HATCHED MONSTERS!** reserve section above direct stock;
  the whole section stays hidden while no monster has hatched. The **EGGS**
  section sits between the direct-stock rows and **UNLOCKABLE** and carries the
  exact description **â€œPlace in room and keep them safe till they hatch!â€**,
  the incubation line, a **BUY EGGS** divider, and the **Buy Egg** stock. Clicking
  a reserve card then an open room still deploys free. A raid that hatches eggs
  returns BUILD on the Monsters tab scrolled to the top reserve. The header
  animates inside its own section (resting local y 0) so it never overlaps the
  **EGGS** heading. Layout/copy only â€” egg rules are unchanged.
- **Buyable depth:** monster prices span **10â€“2500g**; items cost **20â€“200g per
  copy with no purchase cap** (max 1 per monster, so up to 40 copies). Late
  income always has a home â€” a bigger body, another item copy, a premium trap,
  or an egg. The 16-room cap limits *space*, never the wallet
  (Â§6.3).
- **No monster perma-death:** every placed monster returns at full HP at the next
  build phase, downed or wounded; losing a room costs gold and tempo, not a
  re-buy chore every level. *(Directed; perma-death would need an explicit
  reopen.)*
- **Escalation:** each level changes one hero rule. Waves are tiny early:
  L1 = **2 peasants**, L2 = **3** peasants, a **guaranteed dwarf + peasant**
  (L3), then 3+ heroes (L4+). L6+ draw from the Â§10 rarity table; **Turtle
  Knight enters the eligible pool at L12** with 65% armor (flagged weight).
- **Onboarding window (L1â€“3):** heroes use **base statlines** â€” the level stat
  scalar starts at L4 (Â§10) â€” and the window is budgeted in Â§6.2 (start gold
  120g; the bank-first opening and L2â€“L3 clear costs are flagged for a balance
  pass). Every L1â€“3 level must be clearable by monsters alone, with no trap and
  no ultimate.
- **Traps:** all six rows (t1â€“t4 plus the two masterworks) are **permanent** and
  cooldown-gated; no uses/raid or re-arm fees. Two families: **single-hero**
  (t1 spike, t3 boulder, both masterworks) and **whole-room, less-per-hero**
  (t2 choke vent = cheap gas, t4 gas vent). Arrow wall is cut â€” it is now the
  choke vent. No disarming.
- **Eggs:** cost **`economy.egg_price_percent` of the monster** they hatch into
  (55% now â†’ **45% off**, rounded, 1g floor), hatch in **1â€“2 completed raids**,
  and occupy a **monster slot** while
  incubating. Each egg is a **fragile, targetable defender** with
  `max(5, roundi(0.5 Ã— base monster HP))` HP; heroes target it like a monster. A
  destroyed egg is erased from the room immediately with no refund, hatch,
  bounty, hero `kills`, or `monsters_fielded` credit. No separate nest room.
  Eggs come from one **four-row fixed pool** in `data/eggs.json` — **Bat**
  (1 raid), **Skeleton** (1 raid), **Frank** (`zombie`, 2 raids), and **Red
  Dragon** (`dragon_whelp`, 2 raids) â€” with **no `min_level` gate**; their
  **Buy Egg** cards live in the **EGGS** section inside the Monsters tab between
  direct stock and **UNLOCKABLE**, each with a yellow banner stating the actual
  discount (`N% OFF Â· WAS Ng`) rather than a deterministic offer; purchases are
  repeatable, and Souls never gate them. Hatched monsters wait in a **reserve**
  and deploy **free** by click. Incubation only advances for surviving eggs at
  RESULTSâ†’BUILD, so a destroyed or unhatched egg never hatches on a lost run.
  *(Flagged assumption: eggs do not change A* room priority and do not charge the
  rhythm ultimate â€” only living monsters do.)*
- **No loot recovery:** gold leaves only via a hero that reaches the Hoard and
  exits; kills pay bounties only.
- **Souls:** meta-currency earned when a run ends (win or loss) as **21 on a win**
  or **level âˆ’ 1 on a loss** (floored at 0); spends on **unlocks/options
  only** (monster types, trap varieties, egg slot, layouts) â€” never flat stats.
  The total carries across session runs and shows in the HUD. The five first-pass
  vault rows and their costs are flagged (Â§11).
- **Base and module combat fields (M9):** `armor` is an integer **percent**
  (0â€“100) with a 1-damage floor after rounding, and `pierce` ignores armor;
  both are base fields on monster/hero rows and always apply through one
  `damage_calc` hook. Turtle Knight's **65** is a base rule. The only shipped
  module, `armor_pierce`, is **on by default** (per-run flags can still override)
  and only layers confirmed overrides (**Golem 4 / Mimic 3 / Frank (`zombie`) 0** monster
  armor, **Fighter 25 / Cleric 2 / Dwarf 25** hero armor, pierce on **Wizard,
  Golem, Spike Pit, and Skullsplitter**) onto raid instances; Spike Pit and
  Skullsplitter also carry base trap pierce. The 11 non-piercing monster rows
  gained **+1 ATK**. Base tables are never rewritten and the other Â§16.2 modules
  stay off/unshipped.
- **Ranged vs melee:** ranged attackers â€” **Satan**, **Magician**, **Seer**, and
  the **Wizard** â€” hit any target in the same room, even before general combat
  begins: a ranged attacker fires as soon as the two tokens share the room,
  including while a hero is still walking from the doorway to the room centre
  (the hero's `room_id` updates only at the centre). Every other attacker is melee
  and must close to
  within **32px (two tiles)** of its target, spending a
  tick to step toward it until in range. The one `RaidSim.MELEE_RANGE_PX`
  constant and the shared `CombatLayout` token row keep sim range checks and
  `UnitView` draw positions on the same points. Each ranged hit emits the
  VFX-only `ranged_attacked` fact that spawns a projectile trail; the sim never
  reads the VFX.
- **Fast-forward is presentation-only:** an always-visible **1x / 3x** button
  under the phase chip scales the raid's wall-clock playback while every step
  remains the same deterministic **1/30 s** tick; the rhythm ULT minigame stays
  at **1x** so its bands and taps keep their timing. The button is independent
  of the **F1** dev rows and no build, economy, or combat rule reads it.
- **One real scene, one build board:** the Dungeon scene is the only scene; the
  right-hand sidebar registers exactly **Monsters / Traps / Items** stock
  tabs on the top row plus an **UNLOCKS** button on the row below and stays on
  the BUILD board across the RESULTS fade; the separate
  **UNLOCKS** drawer starts closed (the top-left Souls plate and run-end award
  stay visible). Each direct-stock monster card is itself the **Buy Monster**
  control, its title row carrying icon/name/gold price with no visible 1/2/3
  badges (the starter shortcuts remain active
  but unlabelled). The Monsters tab runs **HATCHED MONSTERS! reserve (when
  non-empty) â†’ direct stock â†’ EGGS section â†’ UNLOCKABLE stock**: the reserve
  section sits above direct stock and hides while empty; the egg section is
  headed **EGGS**, carries the exact
  description **â€œPlace in room and keep them safe till they hatch!â€**, the
  incubation line, a **BUY EGGS** divider, and the four
  **Buy Egg** cards (Bat, Skeleton, Frank, Red Dragon) with yellow discount
  banners computed from `egg_price_percent`; Dragon Whelp is egg-only and appears
  there. There is no separate EGGS tab. Souls-gated
  stock stays in its normal tab: first click spends Souls permanently, second
  click arms the ordinary gold buy. Souls is a drawer only â€” never a stock tab
  or a header card. There is no separate store scene, store phase, or BACK step
  (the separate `store.tscn` is removed). Raid sim / meta UI are overlays.
- **No startup stock selection:** the sidebar and controller open with **no
  stock card selected** â€” not even Slime. Clicking a room before an explicit
  Buy button, hotkey, or stock pick gives a hint instead of buying a silent
  default; the starter 1/2/3 shortcuts and reset paths stay explicit.
- **PLACE HERE hover popup:** with a **Buy Monster** or **Buy Egg** card armed,
  hovering a room shows a forged **PLACE HERE** button above that stock's ghost
  (monster token slot or egg room-centre shell), copying the monster **SELL**
  button style; an illegal room uses the same grey disabled style as a blocked
  corridor sale. Forged BUILD popups draw on `UnitView`'s absolute-z
  `ForgedPopups` child (z 5), above `BuildOverlay`'s room name/open label layer
  (absolute z 4), so the popup is never hidden behind a room label. It is presentation-only â€” the popup is not a separate click
  target, the ordinary room click and `BuildSystem` stay authoritative, and no
  other stock pick arms it.
- **EQUIP hover hint:** with an item card armed, SELL/MOVE popups step aside and
  hovering a placed monster shows **only** a forged **EQUIP** button beside that
  token, sharing the same SELL visual language. It targets that exact monster,
  greys when `BuildSystem` refuses the buy (held item, insufficient Hoard,
  disconnected room), and stays live when the pointer moves onto that button.
  Clicking the hint or the monster body runs the same buy + equip path as the
  two-click flow. No item card or other stock pick arms it.
- **Centre-screen tutorial cards:** a small, translucent, click-through banner
  at screen centre teaches the easy-to-miss rules **once per scene** (re-armed
  on a fresh run): the player is the dungeon, stock must be picked before a room
  click, corridors are bought on room gaps, eggs are fragile, the lock needs a
  built corridor and a wizard, heroes follow the cheapest path, traps cannot be
  disarmed, ULT waits for the bar centre, and a low Hoard ends the run at 0g.
  The **Hoard-is-health** card fires on the **first paid BUILD purchase** and
  again when the Hoard first drops into the **danger band (â‰¤20g)**, so new
  players learn that one gold pool both builds defenses and absorbs theft
  before it bites. The **L12 BUILD return** adds a one-shot card
  titled `ARMOR` with the copy â€œTurtle Knights are heavily armored, make sure
  you have something with armor penetration...â€ (trailing ellipsis kept), and
  the **first egg hatch** of a run adds a one-shot card titled
  `HATCHED MONSTERS!` pointing at the reserve at the top of the Monsters tab
  (â€œYour new monster is waiting at the top of the Monsters tab. Click
  its card, then an open room to deploy.â€), and that return opens on the
  Monsters tab scrolled to the top reserve. Cards
  hold for **7 s**; a hint triggered while
  one is live **queues behind it** (0.35 s gap) instead of replacing the copy
  mid-read, and a board click or Space **advances** the current card early
  without eating that click. While an ULT ring/bar is live, hints are **paused**:
  the live card hides and queued cards wait until the verdict resolves, so the
  0.35 s gap cannot drop a banner over the circle text. A **visible card holds
  the whole raid sim** (movement, damage, regen, traps, loot, and the ULT ready
  clock); queued cards and the inter-card gap do not. The rhythm minigame holds
  everything except its own clock and taps. The HUD only reports visibility;
  the controller owns the hold, so no build or economy rule reads card state.
- **Top-left readouts:** the Hoard and Souls totals share one plate; Souls is
  right-justified inside it and stays a live readout, never a separate chip.
- **Run save/resume:** while a run is live, the game **auto-saves** the whole
  board to `user://run_save.json` between BUILD levels (fresh run, RESULTSâ†’BUILD,
  endless continuation, every successful BUILD purchase or refund, Souls spend,
  module flip, and debug jump) and **auto-resumes** it on the next boot, skipping
  the first-run tutorial and showing a resume status line. It stores seed, level,
  endless flag, Hoard, Souls, run totals, lifetime stats, vault ids, combat-module
  flags, corridors, unlocked rooms, the lock/key pair, every room's monsters/eggs/
  trap (equipped items and remaining incubation included), the hatched reserve,
  instance counters, and the spent practice-ULT flag. A RESULTS save finishes the interrupted between-raid
  cleanup and level advance on load; a RUN_END save restores the end screen.
  Headless tests/tools never auto-load or auto-save, and a malformed/unsupported
  save fails closed without touching the live board. This is the only mid-run
  persistence and never adds a second currency or bought power; the debug profile
  stays separate.
- **Graph archetypes:** The Gauntlet (linear, max exposure) vs. The Labyrinth
  (branching, splits the party).
- **Hero names:** per-class name pools, cosmetic only. A used name **may be
  reused** by a later same-class hero. No rivals, no portraits, no grudges, no
  returning nemesis.
- **Items:** 14 monster-equipped items (1 per monster), not room loot â€” **hero
  bait** (taunt/routing), **+25% ATK**, **âˆ’20% attack interval**, **+25% max
  HP**, plus master copies of the three stat items at **3Ã— the base swing** and
  **25% above the old 2Ã— master price** (75/113/88g; +75% ATK, âˆ’60% interval,
  +75% max HP). The seven added rows are **Tankmaster** (+50% HP, +2 regen,
  combat bait), **Spellbook** (one extra ULT per raid), **Brimstone Flames**
  (room-wide basic attacks), **Vampire Pentagram** (+1 regen), and the cursed
  **Glass Cannon** (2Ã— ATK, âˆ’20% rof, âˆ’25% HP/regen), **Thirsting Collar**
  (35% basic-attack lifesteal, 0 regen), **Stonify** (2Ã— HP, âˆ’20% ATK/rof).
  Heroes never pick them up and kills drop nothing.
- **Trap chests:** openable props (e.g. the Poison chest) â€” heroes **do** open
  these and eat the payload. Distinct from monster equipment. The Mimic
  disguises itself as one.

## 16. Later-Iteration Complexity (proposals, not locked)

### 16.1 Premium trap audit (current state)

**What the plan currently says:** base traps t1â€“t4 (spike pit, choke vent,
boulder, gas vent) are **permanent** and low-impact at **25/35/90/75g**; the
**choke vent and gas vent are the whole-room family** (less damage each, 6/s vs
10/s). Two masterworks always for sale â€” **Silent Maw** (320g, `stealth+`,
single target 50% max HP) and **Skullsplitter** (250g, `double`, single target
2Ã— a base hit). Every trap is permanent and cooldown-gated; no uses or re-arm
fees. No disarming.

**Rules to keep when adding more trap types:**

1. **Numbers are fixed for both masterworks** (Silent Maw 320g, Skullsplitter
   250g). Keep them room-defining: one trap room must beat a stack of mid
   monsters when timed.
2. **`stealth+` is the strongest flag in the game.** Shared detection (Â§9) makes
   it the only trap a dwarf cannot answer. Cap enforced: **max 2 stealth+ traps
   per dungeon**.
3. **Masterworks stay single-target.** The whole-room role is the cheap
   **choke vent (t2) â†’ gas vent (t4)** price ladder, so new premiums add
   *different* identities (elemental, armor-ignoring, status, zone control), not
   another AoE.
4. **Room-cap asymmetry** (1 trap vs up to 4 monsters) means traps are
   *burstier*, not grindier; cooldown DoT vents are the cheap whole-room
   archetype. Trap burst is now measured against a four-body stack â€” flagged
   for a balance pass.
5. **Boulder is the only corridor-facing trap** â€” keep it; it makes corridors
   matter without placing content in them.

### 16.2 Combat module contract (opt-in, data-driven)

Every later combat system is a **self-contained module**, off by default. The
base game (M0â€“M8) runs with all modules disabled. A module:

- flips on via one config entry (`combat.modules.<id> = true`),
- lives in `data/combat/<module>.json`,
- attaches through a single sim hook (`damage_calc`, `speed_calc`,
  `status_apply`), and **never mutates base tables** â€” it only overrides raid
  instance copies or adds optional fields (`resistances`, `damage_type`,
  `statuses`). Base `armor`/`pierce` already apply with every module off.
- ships with its own acceptance test and can be toggled per-run.

**M9 implementation note:** the framework and **`armor_pierce`** are shipped,
with the module **on by default** in `project.godot`; all other matrix rows remain
unshipped and off. `CombatModules` reads `combat.modules.<id>` (plus
project-section aliases) and `GameState.new_run` also accepts explicit per-run
flags. Base `armor`/`pierce` fields live on roster rows, traps, and archetypes
and always apply through `damage_calc`; optional overrides are attached to raid
instances at `RaidSim.start()` and restored on disable. Base tables and
archetypes are never rewritten. The module rows below were retuned after the
first pass and are no longer flagged; Turtle Knight's 65% armor is a base row,
not a module row. The latest tuning gives Fighter/Dwarf **25** hero armor, puts
base pierce on **Spike Pit** and **Skullsplitter**, and adds **+1 ATK** to the
eleven non-piercing monsters.

**Module matrix**

| Module | Depends on | Hook | Optional fields | Priority |
|--------|-----------|------|-----------------|----------|
| `status_engine` | â€” | `status_apply` | `statuses[]` | 0 â€” foundation |
| `armor_pierce` | â€” | `damage_calc` | `armor`, `pierce` | 1 â€” shipped M9, on by default |
| `slow` | `status_engine` | `speed_calc` | `slow_pct`, `slow_ms` | 2 |
| `elements` | `armor_pierce` | `damage_calc` | `damage_type`, `resistances` | 3 |
| `paralysis` | `status_engine` | `status_apply` | `stun_ms`, `stun_icd_ms` | 4 |

**Status schema (inside `status_engine`):**
`{ id, duration_ms, stack_rule: refresh | stack | immune, tick_ms, icon,
resist_stat }`. Statuses tick in fixed order at 30 Hz. Slow, burn/poison, and
stun are all payloads; no bespoke code per effect.

**Module specs (compressed):**

- **`armor_pierce`** â€” base `armor` is a **percent** (0â€“100, min 1 damage after
  rounding) and `pierce` is a **keyword** that ignores armor entirely. The
  shipped, default-on module layers optional overrides on raid instances:
  **Golem 4 / Mimic 3 / Frank (`zombie`) 0** monster armor, **Fighter 25 / Cleric 2 /
  Dwarf 25** hero armor, and pierce on **Wizard, Golem, Spike Pit, and
  Skullsplitter**. Spike Pit and Skullsplitter also carry base trap pierce, so
  they ignore armor even when the module is explicitly disabled. These rows are
  **confirmed** percent points, not flat damage. The hook covers hero attacks,
  monster attacks, trap hits, and the rhythm ultimate even with the module off.
- **`slow`** â€” `slow_pct` 20â€“40%, `slow_ms` 2000â€“3000, refresh up to a 40% cap;
  affects move + attack speed; never removes control.
- **`elements`** â€” `damage_type` âˆˆ {physical, fire, frost, poison}; resistances
  weak 1.5Ã— / normal 1Ã— / resistant 0.5Ã—; **no immunities**.
- **`paralysis`** â€” `stun_ms` 500â€“1500, `stun_icd_ms` ~8000, diminishing
  returns, **bosses immune**, one premium source max.

Each module ships with its own acceptance test: armored golem still takes chip
damage (`tests/test_m9.gd`, shipped with `armor_pierce`), a slowed hero still
acts, a fire roster visibly struggles vs frost, and no perma-lock is possible in
a 30 s sim.

**Balance warnings**
- Armor + healer in a full 4-slot room can become unkillable; cap armor stacking and
  keep heals short/flat (a flat ATK heal is already short).
- Elements multiply the balance surface (4 tags Ã— 17+ units). Keep resistances
  coarse and data-driven; don't do immunity charts.
- Any CC needs a **resistance stat** on heroes/monsters before it ships, or the
  rhythm ultimate becomes the only counterplay.
- Do not add these until the core 20-level loop is proven (M8+). Each module
  roughly doubles playtest combinations; that's why each is independently
  toggleable.

---

## 17. Open Questions

- Balance: the theft constant is now **`6g Ã— hero level`** (playtest retune from
  5g; the harness measured 7g at a **51% L20 break-even kill rate**, above what a
  plain defense reached). With
  the pathing and tier retunes, the six plain policies win **43/120** GOOD-ULT
  runs (was 1/20) and the balanced policy with no ULT wins **4/20**. The new
  `bait_and_key` ceiling wins **20/20** with GOOD ULT and **19/20** with no ULT,
  so advanced play is clearly stronger without being required. Still open:
  whether the L5 boss and L10 spike need a separate pass, and whether that
  advanced ceiling is too wide (it also buys better bodies, not only the lock
  trick).
- Hero level scalar: the base `1 + 0.08 Ã— (L âˆ’ 3)` ramp (HP/ATK, from L4) keeps
  the Ã—1.10 tier at L6â€“10 but now **ramps +0.04 per level from L11 to Ã—1.50 at
  L20**, replacing the old Ã—1.50 / Ã—1.75 steps that made L11 a cliff and L20 a
  wall. Confirm the ramp, the L10 grouping, and the boss-after-table application.
- Bounty taper: the L8 cut (`10g Ã— level` â†’ `5g Ã— level`, L20 = 135g) is kept;
  with theft at 6g the L20 swing from kill-vs-escape is 255g, so a plain defense
  can break even without the key-path double-trap loop. Confirm with playtests.
- Debug profile scope: no save button was requested, so raid endings and Souls
  spends write the profile silently and only **LOAD**/**CLEAR** are exposed.
  CLEAR resetting in-memory Souls/vault/stats (instead of only deleting the file)
  is a flagged interpretation; confirm unless this stays debug-only.
- Cleric heal scope (first pass): the build now heals **every** living non-cleric
  in the cleric's room for its current ATK on the cleric's attack tick, capped at
  max HP, instead of damaging a defender; clerics never heal clerics, and a lone
  cleric attacks normally. Confirm whether one target at a time or a smaller
  fraction is better for late-wave balance.
- Is one key/lock enough mid-run exposure by level 4, now that the only
  shortcuts are the key or a wizard's 25% pick (and locks regenerate each raid)?
- Rhythm ultimate: is once per room **per raid** the right reset (current), or
  should a room recharge it once per level so long runs keep the beat? M2 ships
  a **4 s ready window**, a **0.5 s still-lead-in** (flagged so the ring reads
  before it sweeps), a seeded **20â€“30 tick circle** (flagged 0.67â€“1 s
  floor so the 95%â€“<100% band is reachable), a **0.6 s parked preview** (bar visible,
  marker at the start, taps ignored), and a **1 s sweep** (centre at 0.5 s) â€”
  playtest all five lengths,
  the circle bands/colours, and the reset rule. The **lime** hue on the x2
  Strong band is a flagged read of "green is the peak" â€” confirm whether that
  ramp step should stay lime, go orange, or be dropped.
- **Buyable depth:** Â§6.3 answers the fixed-board surplus (10â€“2500g monster
  ladder, repeatable 20â€“200g items, permanently priced premium traps). Still to
  validate in the harness (Â§13): does ~11k gross actually convert into a
  ~6â€“10k board plus premium traps without the player sitting on idle gold late?
  If not, widen the elite tail further rather than raise bounties.
- **Free starting zigzag vs. start gold:** the zigzag stair-step (0-1-5-6-10-11-15) is now free (4x4 board),
  so the Â§6.2 bank-first opening is slime + slime (50g) and L1 banks ~70g under
  the shipped 120g start; the carried-over skeleton + slime L2â€“L3 clear line is
  flagged. Validate 120g against the 110â€“125g range in the harness before
  touching monster prices again.
- **Monster perma-death:** settled â€” every placed monster restores to full HP at
  the next build phase, no re-buy. If perma-death is wanted, it's a deliberate
  gold sink and an attachment risk that needs an explicit reopen.
- **Post-win difficulty (settled):** opt-in **endless mode** replaces the open
  question. The VICTORY button continues at L21 with six seeded non-boss heroes
  and compounding Ã—1.11 HP/ATK per level; rewards stay capped at L20. Rebirth is
  still cut, so this adds no Souls power or second progression axis.

---

### Machine-readable summary (for AI collaborators)

```yaml
game: reverse-dungeon-2
engine: godot-4.7-gl-compatibility
perspective: topdown-8bit
player_character: false
display:
  fullscreen_toggle: "F11 or Alt+Enter from any phase; starts windowed; presentation-only"

core_invariants:
  - "room.contents: monsters<=4 XOR traps==1 (items equip to monsters, 1 per monster; an incubating egg uses a monster slot)"
  - "board: 16 rooms (4x4), fixed for the whole run; zigzag stair-step (0-1-5-6-10-11-15) starts open/connected, other rooms via corridors"
  - "links are purchased corridors only; the single locked door is the only door"
  - "hoard reachable from entrance (top-left); key room reachable without crossing the lock"
  - "at most 1 locked door + 1 key room per dungeon"
  - "looted heroes teleport out instantly (no post-loot backtrack)"
  - "eggs incubate per completed raid; only surviving eggs hatch at RESULTS->BUILD; destroyed/unhatched/lost-run eggs never hatch"
  - "eggs are targetable fragile incubating defenders: max(5, roundi(0.5 * base monster HP)); no refund/hatch/bounty/kills/monsters_fielded credit when destroyed"
  - "egg risk is explicit UI: Buy Egg hover expands FRAGILE. INCUBATES FOR 1-2 RAIDS. / HP + no attacks / NO REFUND / DESTROYED = NO HATCH; BUILD room hover repeats it"
  - "egg section UI: four Buy Egg cards live in an EGGS section inside the Monsters tab between direct stock and UNLOCKABLE (no separate EGGS tab, no min_level gate); exact description 'Place in room and keep them safe till they hatch!'; the hatched reserve is its own conditional section pinned above direct stock (hidden while empty); each card carries a yellow discount banner showing the real saving from egg_price_percent (currently 55% -> 45% OFF . WAS Ng); a hatched raid returns on the Monsters tab scrolled to the top reserve"
  - "trap avoidance is local (step around, same room); never graph rerouting"
  - "lose: hoard emptied; L3+ majority breach is currently disabled in the build (50% is not a majority when re-enabled)"

phases: [build, raid, results]

economy:
  single_pool: "hoard == player gold"
  hero_leveling: false
  theft: "6g * hero level per looting hero (playtest retune from 5g; the 7g harness run was above the plain-defense line)"
  breach_denominator: spawned_wave
  kill_bounty: "10g * hero level through L7, then 10g*7 + 5g*(L-7) from L8 (flagged); theft stays 6g * hero level"
  loss_check: "at raid end; any completed regular L20 raid wins first (boss downed or escaped, outranks empty Hoard); otherwise hoard empty loses at any level; strict majority of the spawned wave escaping loses from level 3 only when re-enabled (50% is not a majority)"
  loot_recovery: none
  refunds: "monster sell -> 50% of roster price plus 50% of any equipped item's base price (UNEQUIP refunds just the item's half and keeps the monster), trap sell -> 50% of base price, corridor sell -> 50% of its 15g price, lock+key sell -> 100% of its 60g price, all rounded down with a 1g floor (monster 25g->12g, 90g->45g; trap 25g->12g, 35g->17g, 90g->45g, 75g->37g; corridor 15g->7g; lock+key 60g->60g); BUILD-only hover/click SELL button; eggs not sellable; non-locked corridor sales refused when they strand the Hoard or Key Room; selling the lock keeps its corridor built, clears the key marker, and re-arms LOCK + KEY; rooms stay open but an isolated room refuses new content and items until reconnected"
  diegetic_store: false
  costs:
  start_gold: 120
  corridor: 15          # fixed; bought per specific adjacent-room gap; opens a sealed endpoint or adds a shortcut
  lock_and_key: 60
  egg: "economy.egg_price_percent of the hatch monster's roster cost (55 now -> 45% off; bat 40->22, skeleton 100->55, zombie/Frank 170->94, dragon_whelp 1818->1000), rounded, 1g floor"
  monsters: "10-2500 (see monsters.prices)"
  items: "20-200 per copy; no purchase cap; master stat copies 3x base swing, price 25% above the old 2x tier; seven added sustain/cursed rows"
  traps: {spike_pit: 25, choke_vent: 35, boulder: 90, gas_vent: 75, silent_maw: 320, skullsplitter: 250}
  buyable_depth: "widened monster ladder + repeatable items + premium permanent traps absorb late bounty income; board size limits space, not spend"

run:
  levels: 20
  endless_from: 21
  seed: "each default new_run() rolls a fresh positive seed; explicit non-negative seeds replay deterministically"
  level_advance: "RESULTS->BUILD advances run.level, capped at 20; endless runs keep climbing; BUILD resumes immediately"
  results_exit: "RESULTS stays visible until click/Space with CLICK TO CONTINUE prompt -> 2s fade -> same BUILD board/sidebar returns with next wave armed; no store phase, continue, or back button on RESULTS"
  bosses_on: [5, 10, 15, 20]   # regular run only; endless waves have no fixed bosses
  boss_intro_hold_seconds: 6   # party waits in SPAWN at the Entrance so boss music can establish; regular boss waves only
  boss_room_breaking: "shelved; bosses keep archetype abilities and stat multipliers, never unlock doors"
  onboarding_levels: [1, 2, 3]   # base hero stats; threat by composition only
  on_end: "any completed regular L20 raid wins (boss downed or escaped) and outranks an empty Hoard; otherwise lose on an empty hoard; breach loss temporarily disabled; award Souls; no Rebirth; VICTORY may opt into endless at L21 with capped rewards"
  breach_loss: "disabled in the build (rule kept commented); when enabled: L3+ strict majority of spawned wave"

souls:
  earned_on: run_end
  formula: "win: 21 Souls; loss: level - 1 (floored at 0); endless levels use capped L20 reward level, so an endless loss pays 19; no extra award on entering endless"
  carry: session
  display: "right-justified inside the combined top-left Hoard + Souls plate"
  spends_on: "unlocks/options only (monster types, trap varieties, egg slot, layouts)"
  spend_ui: "in; three stock tabs (Monsters/Traps/Items) plus a closed UNLOCKS drawer with a session-wide SoulVault and gated direct stock (no Souls tab, no separate EGGS tab)"
  gated_display: "locked direct-stock cards stay clickable and show their Souls unlock price in purple (e.g. 20 SOULS) instead of a gold price; first click permanently unlocks for the session, second click arms the normal gold buy (flagged interpretation)"
  seed_card: "UNLOCKS drawer with an UNLOCKS header, SEED + COPY button, and last-run outcome/award"
  unlocks: {unlock_boulder: 8, unlock_gas_vent: 10, unlock_seer: 20, unlock_mimic: 18, unlock_blue_dragon: 21}  # rows/costs flagged
  sells_power: false

doors:
  general_doors: false
  links: corridors
  locked_door_max: 1
  placement: "60g pair in two clicks: built corridor gap for the door, then a player-chosen entrance-side room for the key"
  key_room: "player-chosen open non-fixed room reachable from the Entrance without crossing the lock; refused room keeps the corridor staged and costs nothing; the key is a free marker and uses no slot, so normal room content rules still apply"
  hover_ui: "LOCK + KEY card expands PLACE LOCK / PLACE KEY steps and wizard-pick copy; armed card over a built corridor draws PLACE LOCK HERE / CLICK TO STAGE THE KEY, a staged room draws PLACE KEY IN ROOM; the placed lock echoes the consequence on the board and in the help strip, the Key Room in the help strip only; hovering the locked corridor shows SELL LOCK +60g and explains the 100% refund/re-arm"
  sell: "the locked corridor's forged SELL LOCK 60g button sells the lock+key pair at 100% (60g), clears the lock and key marker, keeps the corridor built, and auto-arms the LOCK + KEY card; BuildSystem.sell_corridor still refuses the locked link until the lock is sold"
  opener: wizard_only
  pick_chance_pct: 25
  pick_rng: run_seed
  open_scope: "party-wide for the rest of the raid"
  regenerate: after_every_raid
  bosses_unlock: false

items:   # 1 per monster, monster-equipped, not room loot; repeatable copies
  hero_bait: {price: 20, effect: "taunt radius; heroes prefer this room"}
  whetstone: {price: 30, effect: "+25% ATK"}
  quickening_charm: {price: 45, effect: "-20% attack interval"}
  vitality_totem: {price: 35, effect: "+25% max HP"}
  master_whetstone: {price: 75, effect: "+75% ATK"}
  master_quickening_charm: {price: 113, effect: "-60% attack interval"}
  master_vitality_totem: {price: 88, effect: "+75% max HP"}
  master_tier: "3x base stat swing; price 25% above old 2x tier (nearest gold); no new effects or gating"
  tankmaster: {price: 200, effect: "+50% max HP, +2 regen, combat bait"}
  spellbook: {price: 200, effect: "one extra ULT ready window per raid"}
  brimstone_flames: {price: 200, effect: "basic attacks splash every living hero in the room"}
  vampire_pentagram: {price: 20, effect: "+1 regen"}
  glass_cannon: {price: 200, effect: "cursed: 2x ATK, -20% rate of fire, -25% max HP, -25% regen"}
  thirsting_collar: {price: 100, effect: "cursed: 35% lifesteal on basic attacks, 0 regen"}
  stonify: {price: 100, effect: "cursed: 2x max HP, -20% ATK, -20% rate of fire"}
  purchase_cap: none   # max 1 per monster -> up to 40 copies on a stocked board
  equip_ui: "BUILD: click placed monster (pins its forged popups) then item card, or item card (EQUIP-only hover) then monster body or EQUIP button, to buy + equip; room click equips first empty holder; successful buy disarms the item card and clears the monster pick; pick also clears on phase change/sale/new run/another stock pick"

monsters:
  leveling: false
  perma_death: false   # every placed monster restores to full HP at next build phase (directed)
  full_heal_between_raids: true
  regen: "passive HP/s during raids; fractional carries; capped at max HP; downed monsters do not regen"
  room_cap: 4          # monsters per room; traps still take the room's only trap slot
  price_range: [10, 2500]   # 250x ladder; top is the Souls-gated Blue Dragon
  prices: {slime: 25, bat: 40, skeleton: 100, goblin: 10, goblin_chief: 400, spider: 67, zombie: 170, seer: 380, golem: 600, mimic: 190, dragon_whelp: 1818, blue_dragon: 2500, shaman: 265, imp: 300, magician: 120, ghost: 200}
  display_names: {zombie: Frank, dragon_whelp: "Dragon Whelp", blue_dragon: "Blue Dragon"}
  roster: [slime, bat, skeleton, goblin, goblin_chief, spider, zombie, seer, golem, mimic, dragon_whelp, blue_dragon, shaman, imp, magician, ghost]
  roles: {tank: [golem, zombie], fighter: [skeleton], harasser: [bat, goblin, goblin_chief, ghost], glass_cannon: [seer, imp], healer: [shaman], wizard: [magician], artillery: [dragon_whelp, blue_dragon]}
  base_combat_fields: "armor is an integer percent 0-100 (all current monsters 0); pierce is a bool keyword (true on goblin_chief/seer/dragon_whelp/blue_dragon/ghost, false on the other 11); both always apply through damage_calc, with a 1-damage floor after rounding"
  attack_tuning: "the M9 armor tuning gave the 11 non-piercing monster rows +1 ATK; later playtest tuning sets the current table (skeleton 8, spider 6, zombie 5), while the five piercing rows keep their ATK"
  single_ult_ids: [slime, bat, goblin, skeleton, spider]   # weak ult: bar only; all other rows default false = circle x bar
  ranged_ids: [imp, magician, seer]   # hit anywhere in the room; every other monster is melee (32px)
  slime_rule: "survives a level alone in its room -> splits into 2 at RESULTS->BUILD, before every monster is restored to full HP; downed slimes never split"
  shaman_rule: "with a living non-shaman monster in its room, the shaman spends its attack tick healing every such ally for its ATK (capped at max HP) instead of attacking; excludes itself and other shamans; alone it attacks normally; mirrors the cleric"
  upgrade_path: "sell for 50% of roster price (rounded down, 1g floor) + buy a bigger body"
  sell_refund: "max(1, floor(base_cost * 0.5)); monsters 25g->12g, 90g->45g; traps 25g->12g, 35g->17g, 90g->45g, 75g->37g; corridor 15g->7g; an equipped monster adds max(1, floor(item_price * 0.5)) to its SELL refund and can instead UNEQUIP for that item half alone; eggs refused"
  sell_ui: "BUILD-only forged SELL button above a hovered monster, trap, or built corridor gap; token/glyph/gap click pins it; an equipped monster stacks a forged UNEQUIP +Ng button above SELL + MOVE; corridor button greys out when the sale would cut the only Hoard or Key Room route; the locked corridor's button stays live, reads SELL LOCK 60g, and sells the lock+key pair at 100% while keeping the corridor and re-arming LOCK + KEY; clears in RAID/RESULTS"
  move_ui: "BUILD-only forged MOVE button beside SELL on a hovered/pinned monster; arming dims/disables the monster, greys SELL, flips the button to CANCEL; the next click on a legal room relocates it free using placement room rules (same room refused), preserving instance id/stats/item and retargeting room/home (roamers clear roam state); invalid clicks keep it armed; CANCEL, a stock pick, or leaving BUILD clears it"

eggs:
  pool: data/eggs.json   # four fixed rows: bat (1 raid), skeleton (1 raid), zombie/Frank (2 raids), dragon_whelp/Red Dragon (2 raids); incubation_raids only, no min_level gate
  price: "economy.egg_price_percent (55 now -> 45% off) of hatch monster roster cost, rounded, 1g floor"
  purchase: "Buy Egg cards live in an EGGS section inside the Monsters tab between direct stock and UNLOCKABLE; no separate EGGS tab, no level gate; repeatable; never Souls-gated; no deterministic offer; each card shows a yellow N% OFF . WAS Ng discount banner computed from 100 - egg_price_percent and the original monster cost"
  hp: "max(5, roundi(0.5 * base monster HP)); heroes target eggs like monsters; HP bar shown in RAID/RESULTS"
  destruction: "destroyed egg erased from room.eggs immediately; no refund/hatch/bounty/kills/monsters_fielded credit"
  slots: "uses the room's four monster slots; trap XOR applies; <=4 eggs fills a room"
  incubation: "completed raids (bat 1 / skeleton 1 / Frank 2 / Red Dragon 2); only surviving eggs advance at RESULTS->BUILD"
  reserve: "the Monsters tab opens with a conditional HATCHED MONSTERS! reserve section above direct stock (hidden while empty); deploy free by click into an open slot; a hatching raid returns on the Monsters tab scrolled to the top reserve; below direct stock, the EGGS section carries the exact description 'Place in room and keep them safe till they hatch!', the incubation line, a BUY EGGS divider, and the four Buy Egg cards; the header animates inside its own section (resting local y 0) so it never overlaps the EGGS heading"
  lost_run: "destroyed/unhatched eggs never hatch; a fresh run drops eggs and reserve"
  ux: "Buy Egg card hover expands fragile/no-refund/destroyed-no-hatch under the card; tooltip repeats it; BUILD room hover draws the same warning and echoes it in help"
  flagged: "eggs do not change A* priority and do not charge the ultimate; only living monsters do"

combat:
  order: "heroes before monsters"
  targeting: "lowest HP (monsters or eggs), then lowest instance id; target_kind disambiguates"
  range: "melee attackers (everyone except imp/magician/seer/wizard) must close to within 32px and step toward the target until in range; ranged attackers hit anywhere in the room"
  shot_fact: "each ranged hit emits a VFX-only ranged_attacked(attacker_kind, attacker_id, room_id, target_kind, target_id, style_id) fact for the projectile cue; the sim never reads it"
  monsters_stationary: "all except roamers (bat, ghost)"
  roaming: "random corridor-linked unlocked room per pause; untargetable in flight; holds a hop while a hero walks an incident corridor and aborts an in-flight hop if a hero enters that corridor, then fights in its room; lair return at RESULTS->BUILD before split/restore; RNG seed = run_seed"
  damage_hook: "one damage_calc applies base armor percent (0-100) with pierce bypass and a 1-damage floor; armor_pierce ships on and only overrides raid instances"
  downed_restore: next_build_phase

traps:
  permanent: [t1_spike_pit, t2_choke_vent, t3_boulder, t4_gas_vent, silent_maw, skullsplitter]
  single_hero: [t1_spike_pit, t3_boulder]
  whole_room_less_each: [t2_choke_vent, t4_gas_vent]
  hits: {t1: 25, t2: "6/s x3s", t3: 45, t4: "10/s x3s"}
  masterworks:
	silent_maw: {flag: "stealth+", price: 320, effect: "50% max HP, single hero"}
	skullsplitter: {flag: double, price: 250, effect: "2x base trap hit, single hero"}
  stealth_plus_cap: 2
  base_pierce: [spike_pit, skullsplitter]   # ignore hero armor even with every module off
  disarming: false
  detection_reset: "raid end: clear shared reveal before RESULTS/RUN_END; cooldown/vent reset at next start"
  trap_chests: "openable props (poison chest); Mimic disguises as one"

heroes:
  roster: [peasant, fighter, wizard, cleric, dwarf, turtle_knight]
  level_up_mid_raid: false
  level_scaling: "x1.0 at L1-3; x(1+0.08*(L-3)) from L4, times tier x1.10 at L6-10 then +0.04 per level from L11 to x1.50 at L20 (retuned from the old x1.50/x1.75 steps, flagged); L1-10 heroes also take a flat x0.90 HP/ATK trim (Turtle Knight exempt); endless multiplies L20 HP/ATK by 1.11^(level-20)"
  waves: "L1 2 peasants; L2 3 peasants; L3 dwarf+peasant; L4 3 incl fighter; L5 peasant boss+2 fighters; L6-20 seeded rarity draws (run_seed+level) sized by the party table; Turtle Knight (10 weight, flagged) eligible only at L12+; L16-19 seeded elite variants (+10 detect, 25% of non-boss)"
  elite_variants: "L16-19: 25% of non-boss draws, +10 percentage points detect, Elite name prefix (flagged)"
  turtle_knight: "h6 tank from L12; 80 HP / 5 ATK / 1.0s / 2.4 speed / 5% detect (flagged statline); 65 percent base armor (locked); avoid path"
  endless: "opt-in from VICTORY at L21; six seeded non-boss heroes per level from the same rarity table; no bosses or elites; HP/ATK compound x1.11 per level above 20; bounty/theft/Souls stay at L20 values"
  boss_scaling: "replace level scalar with table multipliers (L5 3x HP/2x ATK; L10 wizard 2x/2x; L15 4x HP; L20 fighter final 4.5x/4.5x, 1.5x the old final multipliers), then apply the hero tier multiplier and a global x1.30 HP / x1.15 ATK boss buff (flagged)"
  detection: "non-dwarf 1-10% (Turtle Knight 5%), dwarf 75%; shared party knowledge; local avoidance"
  path_priorities: {monster: 0.0, avoid_monster: -0.4, nothing: -0.1, trap: -0.1, baited_monster: 0.2, seek_monster: 1.0}
  path_rule: "enter-room cost = 1 - priority; living baited monster (item or innate Mimic lure) overrides monster; lower total wins; ties lowest room id; route chosen at raid start"
  mimic_lure: "the Mimic draws heroes to its room without an item at the same +0.2 as hero bait (strength flagged); the lure ends when it is downed"
  path_strategies: {peasant: random, fighter: seek, wizard: random, cleric: follow, dwarf: avoid, turtle_knight: avoid}
  ranged_ids: [wizard]   # hits anywhere in the room; every other hero is melee (32px)
  module_armor: {fighter: 25, cleric: 2, dwarf: 25}   # armor_pierce raid-instance overrides
  seek_priority: 1.0   # monster room entry is free for fighters; Hoard is still the goal
  random_detour_rooms: 4   # wizard random walk cap beyond the shortest route
  follow_rule: "cleric copies the first party member's raid-start route; random when alone; later legs fall back to avoid"
  cleric_heal: "on its attack tick, a cleric sharing a room with living non-cleric heroes heals each of them for its current ATK (capped at max HP) instead of attacking; no cleric-to-cleric healing; a lone cleric attacks normally (scope flagged)"
  names: "per-class pool, cosmetic only; names may be reused by same-class heroes"
  wizard_lockpick_pct: 25

rhythm_ultimate:
  trigger: "first hero entry into a room with a living monster; highest-ATK monster (ties: cost, then placement id)"
  reset: room_per_raid
  ready_window_s: 4
  circle_lead_ticks: 15   # 0.5 s still-lead-in: ring visible, taps ignored (flagged tweak)
  circle_ticks: "20..30 seeded (0.67-1 s); flagged min so the 95-<100% band is reachable"
  circle_hint_progress: 0.5   # TAP / SPACE cue appears halfway through
  circle_bands: {early: 1.0, steady: 1.5, strong: 2.0, peak: 2.5, late: 1.0}
  circle_fill_ranges: {early: "0-50%", steady: "50-75%", strong: "75-95%", peak: "95-<100%", late: "100%"}
  circle_colors: {early: red, steady: yellow, strong: lime, peak: bright_green, late: maroon}
  circle_drawn_spans: {early: "0-50%", steady: "50-75%", strong: "75-95%", peak: "95-100%", late: "100%-cap"}
  circle_too_late_cap: "view-only dark-outlined maroon cap starts at 100% and runs ~5px past it; green pays x2.5 up to the boundary and maroon never does"
  late_circle: "no bonus but the bar still runs; not a miss"
  ult_types: "single_ult rows (slime, bat, goblin, skeleton, spider) skip the circle and log no circle event; every monster gets the bar at x1 circle"
  first_ult_assist: "flagged practice rep: the first activation of each run fills its circle 50% slower (20-30 -> 30-45 ticks) and adds 4 ticks to the good half (clamped to the bar); perfect window and payouts unchanged; spent at activation; stored on DungeonRun.ult_assist_used and saved/resumed; direct RhythmUltimate/RaidSim constructions default off, only GameState-started raids inherit it"
  circle_vfx: "fully opaque band-coloured track, fill, backing and marks; arc thickens/bulges in better bands; oversized peak target bracket; ~5px dark-outlined maroon too-late cap past 100%; CIRCLE / TAP / SPACE prompt + band name as opaque text with hard 2px black font shadows, no backing rectangle; current multiplier labelled; tutorial hints pause until the resolution verdict"
  ult_anchor: "ring, timing bar, circle result stamp and final verdict keep their y at the viewport centre via the shared CanvasItem screen-centre helper (re-anchoring as the RAID camera follows/shakes) while their x tracks the ultimate carrier's token, so the box hangs over the monster firing; the flashing ULT button stays on the charged room as the click target"
  circle_result_stamp: "circle tap stamps its own outlined band label (e.g. PERFECT! x2.5 / TOO LATE) just above the carrier anchor for ~1s, independent of the later bar verdict; presentation-only"
  final_verdict_stamp: "one large MedievalSharp stamp at the carrier anchor (viewport-centre y, carrier token x) on sweep resolution carries the whole ULT multiplier (base x circle x bar, e.g. PERFECT! 13.13x); no second small multiplier caption is drawn"
  impact_particles: "on resolution only: world-space monster-style glyphs alternating with band colour (perfect bright green + gold, good yellow, baseline off-white, miss grey with no burst); count = style sparks x band spark multiplier + 6 perfect / 2 good, plus 4 for ATK >=13 (flagged upper-quartile cut) and 6 for ATK >=40 (flagged dragon tier), capped 28; pure presentation, sim never reads it"
  preview_s: 0.6      # bar visible, marker parked at the start; taps ignored
  sweep_s: 1          # one real sweep; perfect centre at 0.5 s; a lapse is a miss
  bands_pct: {perfect: 175, good: 115, baseline: 100}
  perfect_window_ms: {chaff: 200, mid: 250, elite: 100}
  damage: "ATK * 3 * circle * band (rounded)"
  determinism: "both taps logged; circle roll comes from the run seed + input log"
  holds: "visible tutorial card freezes the whole raid sim; during circle/preview/bar only the ULT clock and taps advance while movement, damage, regen, traps, loot and finish checks stay frozen; queued hints do not hold the sim"

board:
  room_cap: 12
  rooms_exist: true      # slots are already on the map; only corridors are bought
  corridor_purchase: "specific gap between adjacent rooms; >=1 endpoint open; sealed endpoint unlocks, open-to-open = routing shortcut"
  corridor_sale: "BUILD-only; 50% refund (15g->7g); refused when the sale strands the Hoard or Key Room; rooms stay open but an isolated room refuses new content and items until reconnected; a locked corridor's forged button sells the lock+key pair at 100% (60g), keeps the corridor built, clears the lock/key, and re-arms LOCK + KEY instead of removing the link"
  starting_layout: "zigzag stair-step open/connected (0-1-5-6-10-11-15), starting one room right then down/right, 4x4 board"
  target_filled: "6-9"
  limiter: gold

architecture:
  scenes: [dungeon]
  hud: "one contained script (scripts/ui/hud.gd): combined top-left Hoard + Souls plate with Souls right-justified, rectangle panels, three stock tabs on the top row (14px chips Ac_Medal04/I_Crystal03/S_Buff12 for Monsters/Traps/Items) plus a closed UNLOCKS button on the row below that opens the drawer (no Souls tab; no separate EGGS tab; no stock card selected on init); the Monsters tab is the cheapest-first direct-stock roster where each card is itself the Buy Monster control, led by a conditional HATCHED MONSTERS! reserve section (ReserveSection, hidden while empty) above direct stock, then an egg section headed EGGS with the exact description 'Place in room and keep them safe till they hatch!', the incubation line, a BUY EGGS divider, and four Buy Egg cards (bat/skeleton/zombie/dragon_whelp) each with a yellow discount banner (N% OFF . WAS Ng computed from 100 - egg_price_percent), then UNLOCKABLE direct-stock rows; each monster card stacks a 32px nearest-filtered CC0 icon + name + gold coin price title row over ATK/HP/SPD then ATK SPD/REGEN stat lines, optional PIERCE/RANGED keyword pills, and the roster description at +1 text size, no visible 1/2/3 badges, Dragon Whelp egg-only so it appears only as the Red Dragon Buy Egg card in the egg section, Blue Dragon direct-stock Souls-locked, hover-expanded egg warning, trap/item/lock cards carry a right-justified 32px nearest-filtered CC0 icon, Souls-gated stock stays in its normal tab with the locked price shown in purple as N SOULS; its first click permanently unlocks and its second click arms the normal gold buy (flagged interpretation); UNLOCKS drawer carries vault cards priced as N SOULS, an UNLOCKS header, and the seed/outcome card), centre-screen one-shot tutorial banner (click-through, re-armed on new run, hidden while a live ULT owns screen centre, visibility reported via is_tutorial_visible() for the sim hold), action START NEXT WAVE, an always-visible 1x/3x fast-forward button under the phase chip (independent of F1; playback pacing only, the ULT minigame stays 1x), two tiny dev buttons under the phase chip, hidden until F1 reveals the dev rows (DBG L20 jumps to L20 with 6000g and clears endless; DBG ENDLESS skips the boss to endless L21 with the same stipend; both preserve board/seed/Souls/vault, clear run-end/live-raid state, and pay no extra Souls; a second row adds LOAD/CLEAR for the debug profile), run-end buttons beside the Souls award card (NEW RUN on both outcomes, ENDLESS MODE only on VICTORY; R still restarts), centre-screen RESULTS stats panel with a CLICK TO CONTINUE prompt that clears on confirmation, short copy; sidebar shown in BUILD only, hidden during raids/results; fade returns to the same board after RESULTS"
  camera: "presentation-only; build/results 1.2x full board; raid 2.0x follows living-hero centroid, clamped to board"
  corridor_sprite: "CorridorSprites layer spawns one reusable square-tile sprite per graph corridor, including the five free starting links (no baked tilemap art remains); side-by-side uses 3 rows, stacked adds a top lintel row; purchased links add a brief gold streak; sales/new runs clear stale sprites; entrance-to-Hoard path still required; presentation-only, graph owns the link"
  sell_affordance: "UnitView draws a BUILD-only forged SELL <refund>g button on hover; clicking the monster token, trap glyph, or built corridor gap pins it (a pinned monster's popups outrank hovering elsewhere until one of its buttons is clicked, another token is clicked, or a stock card is selected); the button calls BuildSystem.sell_monster/sell_trap/sell_corridor for a 50% refund; corridor sale is disabled when it is the only Hoard/Key Room route; the locked corridor's live button reads SELL LOCK 60g and calls BuildSystem.sell_lock for a 100% refund, keeping the corridor and re-arming LOCK + KEY"
  move_affordance: "UnitView draws a matching forged MOVE button beside SELL on a hovered/pinned monster; arming disables the monster visually and flips the button to CANCEL; a valid room click calls BuildSystem.move_monster for free while refusals keep the move armed; BUILD-only and clears on CANCEL, stock pick, or phase change"
  place_here_popup: "BUILD-only forged PLACE HERE button above the current ghost while a Buy Monster or Buy Egg card is armed; monster uses the token slot and egg uses the room-centre shell; illegal rooms use the grey disabled style; presentation-only and not a separate click target, so the room click and BuildSystem remain authoritative; traps/items/lock never arm it"
  equip_hint: "BUILD-only forged EQUIP button beside a hovered placed monster while an item card is armed; SELL/MOVE popups step aside so EQUIP is the only popup; exact-token target, greyed when BuildSystem.can_buy_item refuses, hint survives hovering its own button; click or monster-body click runs the normal buy + equip path; no item card or other stock pick leaves it live"
  egg_ux: "Buy Egg card hover expands the fragile/incubation/no-refund warning under the card; tooltips and BUILD room hover repeat it; the Monsters-tab egg section sits between direct stock and UNLOCKABLE with the exact description 'Place in room and keep them safe till they hatch!' and a yellow N% OFF . WAS Ng discount banner on every card derived from economy.egg_price_percent"
  rng_streams: [spawn, wave, detect, loot, crit, roam, lock]
  balance_harness: "headless CLI shipped: N seeds x balanced|monsters|traps|half|items|expensive_items|bait_and_key|all -> per-level win/breach/theft/gold/ULT rows + JSON; corridor buys reserve 65g for defenders (150g for bait_and_key), half alternates trap/monster rooms, items equips cheapest affordable item per monster, expensive_items tries priciest affordable first, bait_and_key mixes monster types + Hero Bait + lock on 8-11 with traps in rooms 2/5; breach reported only; --ult=good is a flagged harness-only GOOD circle+bar estimate, default no ULT taps"
  persistence: "real run save at user://run_save.json auto-resumes seed/level/endless/gold/Souls/lifetime stats/vault/module flags/corridors/unlocked rooms/lock/monsters/eggs/traps/reserve/instance counters/spent practice-ULT flag on boot; written on BUILD entry, after BUILD purchases and Souls spends, and on RESULTS/RUN_END; a RESULTS save finishes between-raid cleanup + level advance on load, a RUN_END save restores the end screen; headless tools skip auto save/load; separate debug-only user://souls_debug.json still saves Souls/vault plus lifetime RESULTS stat sums for the HUD LOAD/CLEAR buttons; no start screen"
  hero_budget_cap: 12
  tick_rate_hz: 30
  fast_forward: "always-visible 1x/3x HUD button under the phase chip, independent of the F1 dev rows; scales wall-clock playback only and keeps the same fixed 30 Hz ticks; the ULT minigame stays 1x"
  sim_holds: "controller._process owns the fixed-step drive and scales the wall clock by the fast-forward multiplier without changing the tick; HUD.is_tutorial_visible() freezes the whole raid; RaidSim.is_ultimate_active()/step_ultimate_only() keeps only the ULT clock and taps live during circle/preview/bar at 1x; RaidSim.step() stays pure for headless tests and the balance harness"

future_modules:   # M8+ framework; armor_pierce ships on, the rest stay off
  contract: "data/combat/<id>.json + combat.modules.<id> flag + one sim hook"
  shipped: [armor_pierce]
  default_on: [armor_pierce]
  modules: [status_engine, armor_pierce, slow, elements, paralysis]
  armor_pierce: "M9; damage_calc; base armor percent 0-100 with pierce bypass and a 1-damage floor always active; shipped on by project config but per-run flags can override; module only layers confirmed overrides onto raid instances from data/combat/armor_pierce.json"

demo:
  flag: "project.godot [demo] enabled (or demo.enabled); default false"
  win_level: 5
  souls_award: 0
  endless_mode: false

art:
  tiles: dungeon_tiles.png
  creatures: roguelikecreatures.png
  font: MedievalSharp-Regular.ttf
  font_oversampling: 3.0   # project face: small UI/VFX glyphs rasterize at 3x then downsample
  body_font_oversampling: 3.0   # HUD serif SystemFont copy matches the project face
  board_sans_oversampling: 3.0   # default sans face used by dungeon room labels/tooltips
  credit: "@JoeCreates (credit.txt)"

decisions:
  - "no general doors; corridors only; bought per specific gap between adjacent rooms (>=1 open endpoint); board cap 12 fixed"
  - "rooms already exist on the 16-room (4x4) board; corridors are the only board purchase; sealed endpoint unlocks, open-to-open gap = routing shortcut"
  - "starting layout: zigzag stair-step (0-1-5-6-10-11-15) open/connected, starting one room right then down/right; other rooms via corridors"
  - "locks: max 1 lock+key; 60g pair takes two clicks from the LOCK + KEY card â€” a built corridor for the door, then a player-chosen open non-fixed room on the entrance side reachable without crossing the door (a refused room leaves the corridor staged and costs nothing); the key is a free marker using no slot, so normal room content rules apply; wizard-only 25% seeded pick; picked/keyed opens party-wide for the raid; regenerate each raid; bosses never pick; selling the lock via its locked corridor's SELL LOCK button refunds 100% (60g), clears lock+key, keeps the corridor built, and auto-arms LOCK + KEY for relocation"
  - "lock/key hover UI: the card expands PLACE LOCK / PLACE KEY steps and wizard copy, an armed card over a built corridor draws PLACE LOCK HERE / CLICK TO STAGE THE KEY, a staged key room draws PLACE KEY IN ROOM on the board; hovering the placed lock echoes the consequence on the board and in the help strip, hovering the Key Room echoes it in the help strip only (no brown hover rect over a keyed room); the locked corridor shows SELL LOCK +60g / RE-ARM CARD; copy only, no rule change"
  - "monsters and traps do not level; sell either in BUILD for 50% of base price (rounded down, 1g floor; an equipped monster also refunds 50% of its item's base price, or can UNEQUIP for the item half alone; eggs refused) + buy bigger; no perma-death"
  - "corridors sell in BUILD for 50% (15g->7g) with the same hover/pin button; the one locked door and any sale that cuts the only Hoard or Key Room path are disabled; rooms stay open but an isolated room refuses new placements and items until reconnected"
  - "BUILD monster move: a forged MOVE button sits beside SELL on a hovered/pinned monster; arming disables it visually and flips the button to CANCEL; the next click on a legal room relocates it for free using placement room rules (source refused), preserving instance id/stats/item and retargeting room/home; invalid clicks keep it armed; CANCEL, a stock pick, or leaving BUILD clears it"
  - "room cap: <=4 monsters XOR 1 trap; four monster slots per room (raised from 2)"
  - "buyable depth: monster prices 10-2500g + repeatable items (20-200g, no cap; master stat copies 3x base swing, price 25% above the old 2x tier) + premium permanent traps absorb late income"
  - "trap families: single-hero t1/t3 vs whole-room t2/t4; arrow wall -> choke vent"
  - "all traps permanent: cheap 25/35/90/75g + masterworks 320/250g; cooldown-gated only, no uses/raid or re-arm fees; sell refunds 50% of those base prices"
  - "items: hero bait + ATK/attack-speed/HP plus master copies of the three stat items (3x base swing; prices 75/113/88g, 25% above the old 2x tier; flagged retune); added Tankmaster (+50% HP/+2 regen/combat bait), Spellbook (one extra ULT per raid), Brimstone Flames (room-wide basic attacks), Vampire Pentagram (+1 regen), and cursed Glass Cannon/Thirsting Collar/Stonify; 20-200g per copy"
  - "eggs: economy.egg_price_percent of hatch monster price (55 now -> 45% off; four fixed rows bat 1 raid, skeleton 1, zombie/Frank 2, dragon_whelp/Red Dragon 2; no min_level gate), share the 4 monster slots, bought per row via Buy Egg cards in the Monsters tab's EGGS section between direct stock and UNLOCKABLE with the exact description 'Place in room and keep them safe till they hatch!' and a yellow N% OFF . WAS Ng banner showing the real percent off (Souls never gates, no offer), fragile destructible defenders at max(5, roundi(0.5 * base HP)), surviving eggs hatch at RESULTS->BUILD into a free-deploy reserve; destroyed/unhatched/lost-run eggs never hatch"
  - "egg targeting (flagged): heroes target eggs like monsters; eggs do not change A* priority or charge the ultimate"
  - "egg risk UI: Buy Egg card hover expands FRAGILE. INCUBATES FOR 1-2 RAIDS. / HP + no attacks / NO REFUND / DESTROYED = NO HATCH; the tooltip and BUILD room hover warn the same way; copy only, no rule change"
  - "Monsters-tab egg section: the sidebar keeps three stock tabs (Monsters/Traps/Items) with UNLOCKS on the row below; there is no separate EGGS tab. The Monsters tab orders a conditional HATCHED MONSTERS! reserve section above direct stock (hidden while empty), then direct-stock Buy Monster rows, then an EGGS section (header EGGS, exact description 'Place in room and keep them safe till they hatch!', incubation line, BUY EGGS divider, and the four Buy Egg cards Bat/Skeleton/Frank/Red Dragon, each showing a yellow discount banner derived from egg_price_percent), then the UNLOCKABLE direct-stock rows; Dragon Whelp is egg-only and appears only as the Red Dragon Buy Egg card; the zombie monster's display name is Frank"
  - "monster display name: the zombie roster row (id zombie) reads Frank; its egg card reads Frank Egg"
  - "hero path priorities: monster 0.0, avoid-monster -0.4, nothing -0.1, trap -0.1, baited monster +0.2, seek monster +1.0; guards are mildly attractive for baseline heroes so plain monster builds engage; living bait overrides the guard; ties lowest room id"
  - "roamer corridor collisions: a settled Bat or Ghost holds its hop while a hero walks an incident corridor, and an in-flight roamer aborts back to its room if a hero enters that corridor; the fight resolves in the room, and any mid-corridor hero counts as a risk (flagged) so the roamer does not chase"
  - "mimic lure (strength flagged): the Mimic draws heroes to its room innately â€” no item slot â€” using the same +0.2 A* weight as hero bait, and stops luring when downed"
  - "no Rebirth; opt-in endless continues the same run from VICTORY at L21 with six seeded non-boss heroes and compounding x1.11 HP/ATK per level; all rewards stay at L20 values and no extra Souls are paid; Souls unlock options only, the session-wide vault gates direct stock rows (rows/costs flagged), and never sells flat power or Buy Egg; seed card shares the run seed"
  - "any completed regular L20 raid wins (boss downed or escaped) and that win outranks an empty Hoard; the VICTORY screen always offers NEW RUN and ENDLESS MODE; Souls award on win or loss, carry across session runs, and show in the HUD (flat 21 on win, level - 1 on loss capped at L20 in endless; L1 loss pays 0)"
  - "hero names reused by same-class heroes; no rivals"
  - "hero late-game retune (flagged, harness retune): keep base x(1+0.08*(L-3)); multiply HP/ATK by tier x1.10 at L6-10, then +0.04 per level from L11 to x1.50 at L20 (was x1.50 at L11-19 and x1.75 at L20); bosses take the tier after table multipliers and then a global x1.30 HP / x1.15 ATK boss buff; L10 shares the early tier"
  - "levels 1-10 field 10% weaker enemies: a separate flat x0.90 HP/ATK trim on top of the scalar and boss multipliers; L11+ unaffected; Turtle Knight exempt"
  - "kill bounty 10g x hero level through L7, then 10g*7 + 5g*(L-7) from L8 (flagged); theft 6g x hero level (playtest retune from 5g); breach = spawned wave"
  - "ranged vs melee: Satan, Magician, Seer, and the Wizard are ranged and hit any target in the same room, even before general combat begins (a ranged hero fires from the tick its token crosses the target room's doorway while still walking to its centre); every other attacker is melee and must close to within 32px (two tiles), spending a tick to step toward the target until in range; RaidSim.MELEE_RANGE_PX plus the shared CombatLayout token row keep sim range checks and UnitView draws on the same points; each ranged hit emits the VFX-only ranged_attacked 6-arg fact for its projectile cue and the sim never reads it"
  - "fast-forward is presentation-only: an always-visible 1x/3x button under the phase chip scales the raid's wall-clock playback while every step stays the same fixed 1/30 s tick; the rhythm ULT minigame stays at 1x so bands and taps keep their timing; the button is independent of the F1 dev rows and no build, economy, or combat rule reads it"
  - "loss check at raid end: hoard empty at any level; the level 3+ strict-majority breach rule is currently disabled in the build (kept commented); same-raid bounties count first"
  - "onboarding L1-3: base stats, start 120g (flagged reconciliation; bank-first opening is slime + slime, with the L2-L3 skeleton + slime clear line pending a balance pass)"
  - "base armor/pierce: armor is an integer percent 0-100 with a 1-damage floor after rounding; pierce ignores armor; both live on monster/hero rows and always apply through damage_calc, even with every module off"
  - "Turtle Knight: hero h6 enters the seeded rarity draw at L12+ with 10 weight (flagged), avoid pathing, 65 percent base armor, and a flagged 80 HP / 5 ATK / 1.0s / 2.4 speed / 5% detect statline"
  - "combat modules: armor_pierce is the only shipped M9 module and is on by default (per-run flags can override); confirmed override rows live in data/combat/armor_pierce.json; base tables are never rewritten and disabling a module restores base fields; other Â§16.2 modules stay off/unshipped"
  - "armor tuning: armor_pierce layers Fighter 25 / Cleric 2 / Dwarf 25 hero armor and pierce on Wizard, Golem, Spike Pit, and Skullsplitter; Spike Pit and Skullsplitter also carry base trap pierce; the 11 non-piercing monsters each gain +1 ATK while the four piercing rows keep their ATK"
  - "waves: 20-level table; RESULTS->BUILD advances level; bosses at 5/10/15/20 replace the level scalar; L10 wizard / L15 dwarf / L20 fighter final, with the final boss at 4.5x HP / 4.5x ATK (1.5x the old final multipliers, flagged) and every boss taking a global x1.30 HP / x1.15 ATK buff after table/tier/weaken (flagged); Turtle Knight is eligible from L12 only; endless from L21 uses six seeded non-boss heroes, no bosses or elites, and x1.11 compounding HP/ATK per level with L20-capped rewards"
  - "boss room-breaking shelved: bosses keep archetype abilities + stat multipliers only; no room destruction, lock-picking, or door unlocking"
  - "results exit: stay visible until click/Space with CLICK TO CONTINUE prompt -> 2s fade -> same BUILD board/sidebar returns and fades in with the next wave armed; no store phase, continue, or back button on RESULTS; ENDLESS MODE appears only on the RUN_END VICTORY screen and returns to BUILD at L21"
  - "between-raid cleanup on RESULTS->BUILD: roamer return, slime split, surviving-egg hatch, full-HP monster restore, level advance; endless continuation reuses the same cleanup before jumping to L21"
  - "merged store: one real scene (dungeon); the shop is the same three-stock-tab Monsters/Traps/Items sidebar used in BUILD plus a closed UNLOCKS drawer, with Buy Monster rows on the Monsters tab, a four-card Buy Egg section between direct stock and UNLOCKABLE on that same tab, and corridors bought on board gaps; store.tscn removed"
  - "souls UI has no Souls tab: gated stock rows stay in their normal Monsters/Traps tab, show purple N SOULS, and take Souls on the first click for a permanent session unlock; the flagged interpretation is that the second click arms the normal gold purchase and the following room/monster click spends gold through BuildSystem; the UNLOCKS drawer holds vault cards, an UNLOCKS header, and the seed/outcome card without touching run state"
  - "store row layout: each direct-stock monster card is itself the Buy Monster control (icon/name/gold-price title row over two stat lines, optional PIERCE/RANGED pills, then the description at +1 text size); the Monsters tab's egg section carries the four Buy Egg cards (Bat/Skeleton/Frank/Red Dragon) with no Buy Monster sibling and a yellow N% OFF . WAS Ng discount banner; no visible 1/2/3 hotkey badges (starter shortcuts stay active but unlabelled)"
  - "no initial stock selection: sidebar and controller start with no selected stock card; room clicks stay inert until an explicit Buy button, hotkey, or stock pick, and resets clear both sides"
  - "centre-screen tutorials: one-shot click-through banner for the easy-to-miss rules (dungeon/Hoard, stock picking, corridors, eggs, lock/key, routing, traps, ULT, low Hoard), with the Hoard-is-health card firing on the first paid BUILD purchase and again on the first danger-band drop (â‰¤20g); plus an L12 BUILD ARMOR card teaching armor penetration with copy 'Turtle Knights are heavily armored, make sure you have something with armor penetration...' and a first-hatch HATCHED MONSTERS! card pointing at the reserve at the top of the Monsters tab (copy: 'Your new monster is waiting at the top of the Monsters tab. Click its card, then an open room to deploy.'); 7s hold, overlapping hints queue, click/Space advances early; paused while the ULT ring/bar is live and resumed after the verdict; re-armed by a fresh run; the HUD owns copy/fade and reports visibility, and a visible card freezes the raid sim"
  - "top-left readouts: Hoard and Souls share one plate; Souls is right-justified inside it and stays a live readout"
  - "full-HP restore: every placed monster returns to 100% HP at RESULTS->BUILD, downed or wounded; eggs are unaffected"
  - "rhythm ultimate: activation first holds the colour-coded ring still for 0.5 s (taps ignored), then a seeded 20-30 tick randf circle (x1-x2.5; red/yellow/lime/bright-green through 100% then a view-only maroon cap, TAP / SPACE cue at halfway, 100% is too late x1 but the bar still runs); the bar bands are 175/115/100 and multiply the circle, with the chaff perfect sweet spot halved to 200 ms; the hardcoded preview drops from 1 s to 0.6 s and the marker parks at the start for that hold before its one sweep; the 4 s ready window and 1 s sweep stay unchanged"
  - "single/double ult: per-monster single_ult flag defaults false (circle x bar); Slime/Bat/Goblin/Skeleton/Spider are true and fire the bar only with no circle roll, while every monster still gets the same bar bands; their descriptions end with 'Weak ult.' and the ready button reads WEAK ULT"
  - "first ULT practice rep: the first activation of each run is a flagged teaching attempt with a 50%-slower circle (30-45 ticks) and a +4-tick good band (clamped to the bar); the perfect window and every payout multiplier stay unchanged, the rep is spent at activation, and it round-trips through DungeonRun.ult_assist_used in the run save; direct RhythmUltimate/RaidSim constructions keep the shipped windows and only GameState-started raids inherit the rep"
  - "ULT readability (presentation only): circle track/fill/marks and both labels are fully opaque; labels use hard 2px black font shadows and no backing rectangle; green runs to the exact late boundary and the ~5px dark-outlined maroon cap starts at 100%, so a ring never looks green while the label says TOO LATE; the ring/bar and both result stamps keep their y at the viewport centre (following the RAID camera) while their x tracks the ultimate carrier's token, so the box hangs over the monster firing, while the flashing ULT button stays on the charged room; the circle tap gets its own outlined band-label stamp (e.g. PERFECT! x2.5 / TOO LATE) just above the carrier anchor for ~1s so it reads independently before the bar verdict; the final bar verdict folds the total multiplier into its one large medieval line with no separate small caption; centre-screen tutorials pause while the ring/bar is live and resume after the resolution verdict; band math and payouts are unchanged, and the ULT hold freezes other sim work while keeping its own clock live"
  - "ULT impact particles (presentation only, flagged tuning): resolution spawns world-space style-tinted glyphs alternating with band colours (perfect bright green + gold, good yellow, baseline off-white, miss grey with no burst); count starts from style sparks x band spark multiplier and adds +6 perfect / +2 good plus +4 for ATK >=13 (upper-quartile cut) and +6 for ATK >=40 (dragon tier), capped at 28; a miss emits none; no sim or economy rule reads the recipe"
  - "text crispness (presentation only): every visible UI label and button is at least 12px (the monster-row body size); MedievalSharp, the HUD body SystemFont, and the default sans face used by dungeon room labels/tooltips rasterize glyphs at 3x oversampling so that copy stays readable at the existing layout sizes; hidden metadata labels are exempt; no MSDF, no sim or layout rules"
  - "sim holds: a visible tutorial card freezes the whole raid sim (movement, damage, regen, traps, loot, ready clock); the rhythm ULT freezes everything except its own clock and taps while the ring/preview/bar is live; pure RaidSim.step() is unchanged for headless tests and the balance harness"
  - "run save/resume: user://run_save.json silently snapshots the live run on BUILD entry, after BUILD purchases/refunds, Souls spends, module flips, debug jumps, and on RESULTS/RUN_END; boot auto-resumes it with no start screen and skips the welcome tutorial, a RESULTS save finishes the interrupted cleanup + level advance on load, a RUN_END save restores the end screen, headless tools skip auto save/load, and a malformed/unsupported save fails closed; the debug-only souls_debug.json profile stays separate"

nice to have:
  - chaotic ai pathfinding within rooms so the game is less on rails. Try adding if game works well with current navigation.
```
