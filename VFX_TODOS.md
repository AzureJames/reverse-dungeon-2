# VFX / UI juice checklist

Brainstorm captured from the UI/VFX ideas session. Presentation-only: every item
must stay visual and be driven from `EventBus` signals or view scripts — never
from sim rules, build legality, or 30 Hz timing. Done items are checked; the
rest are queued.

## Done

- [x] **Floating damage numbers** — white for hits on monsters/eggs, red for hits
  on heroes, orange for traps, gold for the ultimate. `VfxLayer.spawn_damage()`
  drifts/fades a short-lived `Label` above the hit; fed by `unit_damaged` and
  `hero_damaged` (plus trap damage in the controller).
- [x] **Coin popups + fly-to-Hoard** — `+Ng` bounty and `-Ng` theft readouts arc
  from the hero toward the Hoard plate. `VfxLayer.spawn_coin()` is fed by
  `bounty_paid` / `theft_taken` and anchored by `HUD.hoard_screen_position()`.
- [x] **Ultimate verdict stamp** — `PERFECT!`, `GOOD`, `HIT`, or `MISS` stamp pops
  over the room when the sweep resolves (`VfxLayer.spawn_verdict()`, driven by
  `ultimate_resolved`).

## Highest impact / low risk

- [x] **Hoard plate pulse** — `HUD.pulse_hoard()` flashes the Hoard plate green
  on bounty income and red with a tiny shake on theft; when the Hoard is at or
  below 20g the border pulses red until it recovers.
- [x] **Hit flash + squash/stretch** — monsters, eggs, and heroes flash white and
  do a brief scale punch on hit, driven by `unit_damaged` / `hero_damaged` in
  `UnitView` and `RaidView` (including trap damage, now re-emitted as
  `hero_damaged`).
- [x] **Build ghost preview** — monster/trap/egg follows the cursor with a green
  valid / red invalid tint.
- [x] **Corridor gap shimmer** — dashed animated highlight on purchasable gaps.
- [x] **Ultimate windup VFX** — a gold ring fills around the room during the
  seeded windup, then a pale sweep crosses the 0.6 s preview bar before the real
  tap marker appears; the `PERFECT!` verdict stamp stays. `RaidView` reads
  `RhythmUltimate.windup_progress()` / `preview_progress()`; the sim never reads
  the view.
- [x] **Egg hatch/shatter burst** — shell fragments + sparkle on hatch, dark dust
  on destruction.
- [x] **Trap trigger VFX** — `VfxLayer.spawn_trap_effect()` draws rising spikes
  for step/threshold traps, blooming fog for vents, and a rolling boulder with a
  dust ring. Fed by `trap_activated`; the 0.5 s effect frees itself.
- [x] **Camera shake** — a tiny 0.18 s `Camera2D.offset` kick on hero/unit downs,
  a larger one on boss spawn and a perfect ULT. `camera_rig.gd` listens to the
  existing EventBus facts, decays the offset, and clears on phase snap; followed
  position/zoom and the sim never change.

## HUD / sidebar juice

- [x] **Centre-screen tutorial card** — a small translucent, click-through card
  teaches the easy-to-miss rules once per scene (Hoard-as-health, stock picking,
  corridor gaps, fragile eggs, lock/wizard, routing, traps, ULT timing, 0g loss)
  and re-arms on a fresh run. The HUD owns copy/fade; the controller picks the
  moment; no sim or build rule reads it.
- [x] **Tab switch wipe** — a thin gold band sweeps across the sidebar while the
  incoming Monsters/Traps/Items/Souls list fades up. `hud.gd` swaps the stock at
  once and owns the 0.18 s sweep; rapid switches restore every list to full alpha
  first. No gold, phase, or stock rule reads it.
- [x] **Card hover lift** — stock cards and monster rows tween up 2px and gain a
  warm gold edge glow. `hud.gd` shares one 0.12 s lift helper, restores the
  container's y on exit, and ignores disabled cards; hover selects no stock and
  touches no gold or phase.
- [x] **Selected card sheen** — a soft gold band loops across the one selected
  stock card. `hud.gd` adds a click-through gradient overlay lazily, moves it on
  a 1.6 s loop, and hides/stops it when selection clears or changes; the
  selection and stock rules never read it.
- [x] **Button press squash** — Buy Monster, Buy Egg, and START NEXT WAVE briefly
  compress toward their baseline on `button_down` and spring back on `button_up`.
  `hud.gd` tweens scale/pivot only; the existing `pressed()` handlers still own
  every build/raid rule.
- [x] **Reserve card pop** — a genuinely new reserve card scales in from a small
  overshoot and bounces back to 1 with a short back-ease. `hud.gd` tracks known
  reserve ids so a same-signature refresh or a deploy rebuild never re-pops old
  cards; only scale/pivot animate, so no build rule reads it.
- [x] **`HATCHED MONSTERS!` entrance** — header drops in when the first reserve
  appears; disappears cleanly when empty.
- [x] **Incubation pip tick** — egg count pulse when a raid completes incubation.
- [x] **Souls count-up** — Souls total rolls upward on win/loss instead of snapping.
- [x] **Seed copy flash** — COPY button flashes and the card briefly reads `COPIED`.
- [x] **Live Hoard danger state** — plate edge turns red/pulses when `gold <= 20g`.
  (Same effect already covered by the checked Hoard plate pulse above.)

## Build-board juice

- [ ] **Room hover rim light** — open rooms glow on hover; fixed rooms show a cool
  locked rim.
- [ ] **Placement stamp** — monster appears with a dust ring and quick down-squash.
- [ ] **Invalid placement shake** — small red wobble when a room is full or trap-XOR blocks it.
- [x] **Bought corridor connector sprite** — bought gaps spawn the baked
  square-tile connector halves from `dungeon_tiles.png` with a brief fade-in;
  side-by-side gaps use the 3-row art, stacked gaps add a top lintel row so the
  one-tile link is not short. Starting links keep their tilemap art and sales/new
  runs clear the sprites.
- [ ] **Room unlock reveal** — tile wipe/bright flash when a corridor opens a room.
- [x] **Corridor purchase trail** — short gold streak runs the bought gap while
  the connector tiles fade in, then cleans itself up.
- [x] **Lock glint** — padlock shines periodically; locked corridor faintly pulses red.
- [x] **Key Room marker** — floating key glyph with a gentle gold bob and a soft
  pulsing halo.
- [ ] **Sell button forge gleam** — BUILD-only SELL button sweeps on hover.
- [ ] **Reserve deploy arrow** — dotted arc from reserve card to the chosen room.

## Raid VFX

- [ ] **Hero spawn portal** — entrance ring burst on spawn.
- [ ] **Route line pulse** — living hero path glows; baited segments shimmer gold.
- [ ] **Target reticle** — tiny bracket on a hero's targeted defender.
- [ ] **Attack arcs** — melee slash, wizard bolt, cleric sparkle, dwarf thud ring.
- [ ] **Bat trail** — faint wing streak while roaming; stronger flutter on landing.
- [ ] **Boss entrance** — nameplate slam, red aura ring, short camera zoom/shake.
  The short camera shake ships (checked Camera shake); nameplate and aura do not.
- [ ] **Elite outline** — thin gold/white rim plus slow ember spark.
- [ ] **Death puff + coin burst** — hero dissolves into pixels + coins; monster
  puffs into dust.
- [ ] **Loot teleport** — after stealing, an afterimage ring then instant vanish.
- [ ] **Monster regen** — tiny green `+1` and soft pulse each regen tick.
- [ ] **Full-HP restore** — green sweep across every token at RESULTS→BUILD.

## Egg-specific juice

- [ ] **Shell shimmer** while incubating.
- [ ] **Crack pips** — shell cracks increase as `raids_left` decreases.
- [ ] **Ready glow** — gold ring when incubation completes. The ring is drawn in
  `UnitView` for `raids_left <= 0`, but `advance_eggs()` hatches and removes the
  egg the moment it reaches 0, so no BUILD frame ever shows it. Needs a lifecycle
  decision (rule change) before this can read as a VFX.
- [x] **Hatch burst** — shell fragments fly out on hatch (the reserve-card pop in
  the sidebar is already shipped above). Covered by the checked Egg hatch/shatter
  burst: `VfxLayer.spawn_egg_hatch()` is fired from the controller.
- [ ] **Destroyed egg** — sharp crack, dark puff, no coins/credit; red `NO HATCH`
      flash near the room. The dark puff ships (`spawn_egg_shatter()`); only the
      red `NO HATCH` room flash remains.

## Ultimate juice

- [x] **`ULT!` button heartbeat** during the 4s ready window. The already-shipped
  ready signal pulses the beveled button gold/white on a sine.
- [x] **Windup ring** tightening toward the preview. Covered by the checked
  Ultimate windup VFX: `RaidView._draw_windup_ring()` fills the ring.
- [x] **Preview band sweep** with a distinct perfect-centre marker. Covered by the
  checked Ultimate windup VFX: the pale preview sweep plus the cyan perfect band
  in `_draw_timing_meter()`.
- [ ] **Sweeping slash arc** across the room.
- [ ] **Impact freeze** — 1–2 frame hold on perfect timing.
- [x] **Verdict stamps** — `PERFECT`, `GOOD`, or `MISS` over the room. Covered by
  the checked Ultimate verdict stamp plus `RaidView._draw_last_ultimate()`.
- [ ] **Gold vignette** on perfect; muted gray flash on miss.

## Results / transition juice

- [ ] **Results stat tickers** — kills, theft, bounty, breaches count in sequentially.
- [ ] **Souls award card flip** with purple glow.
- [ ] **Level banner** — `LEVEL 2` slams in before the fade back to BUILD.
- [ ] **VICTORY burst** — gold particles + pulsing victory chip at L20.
- [ ] **Fade motes** — tiny drifting embers during the 2s black fade.
- [ ] **Board reveal** — rooms fade in row-by-row when BUILD returns. A whole-board
  0.4 s fade from black already ships; only the row-by-row stagger is missing.

## Guardrails

- [x] Keep all VFX **presentation-only** — `EventBus`/view scripts only; never feed
  back into `RaidSim`, pathing, or build legality. Verified across shipped items;
  every animation is driven by view/HUD state, not sim or build rules.
- [x] Keep the central `VfxLayer` above board units but below the HUD; cap
  particles and shake so 30 Hz + many units stays readable. `VfxLayer` sits at
  z-index 5 under the HUD's CanvasLayer and caps labels at `MAX_LABELS = 80`;
  shake uses fixed pixel/duration constants in `camera_rig.gd`.
- [ ] Add a **Reduce Motion** option later — disable shake/squash, keep color/text cues.
