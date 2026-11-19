# VFX / UI juice checklist

Brainstorm captured from the UI/VFX ideas session. Presentation-only: every item
must stay visual and be driven from `EventBus` signals or view scripts — never
from sim rules, build legality, or 30 Hz timing. The first two items are done;
the rest are queued.

## Done

- [x] **Floating damage numbers** — white for hits on monsters/eggs, red for hits
  on heroes, orange for traps, gold for the ultimate. `VfxLayer.spawn_damage()`
  drifts/fades a short-lived `Label` above the hit; fed by `unit_damaged` and
  `hero_damaged` (plus trap damage in the controller).
- [x] **Coin popups + fly-to-Hoard** — `+Ng` bounty and `-Ng` theft readouts arc
  from the hero toward the Hoard plate. `VfxLayer.spawn_coin()` is fed by
  `bounty_paid` / `theft_taken` and anchored by `HUD.hoard_screen_position()`.

## Highest impact / low risk

- [x] **Hoard plate pulse** — `HUD.pulse_hoard()` flashes the Hoard plate green
  on bounty income and red with a tiny shake on theft; when the Hoard is at or
  below 20g the border pulses red until it recovers.
- [x] **Hit flash + squash/stretch** — monsters, eggs, and heroes flash white and
  do a brief scale punch on hit, driven by `unit_damaged` / `hero_damaged` in
  `UnitView` and `RaidView` (including trap damage, now re-emitted as
  `hero_damaged`).
- [ ] **Build ghost preview** — monster/trap/egg follows the cursor with a green
  valid / red invalid tint.
- [ ] **Corridor gap shimmer** — dashed animated highlight on purchasable gaps.
- [ ] **Ultimate windup VFX** — gold ring fills during windup, preview bar sweeps,
  `PERFECT!` stamp.
- [ ] **Egg hatch/shatter burst** — shell fragments + sparkle on hatch, dark dust
  on destruction.
- [ ] **Trap trigger VFX** — spikes shoot, gas clouds bloom, boulder dust ring.
- [ ] **Camera shake** — tiny shake on heavy hits, boss spawn, perfect ultimate.

## HUD / sidebar juice

- [ ] **Tab switch wipe** — small slide/fade when changing Monsters/Traps/Items/Souls.
- [ ] **Card hover lift** — stock cards raise 1–2px and gain a warm edge glow.
- [ ] **Selected card sheen** — slow gold shimmer across the selected card.
- [ ] **Button press squash** — Buy Monster/Buy Egg/START NEXT WAVE compress on click.
- [ ] **Reserve card pop** — newly hatched monsters scale in with a bounce.
- [ ] **`HATCHED MONSTERS!` entrance** — header drops in when the first reserve
  appears; disappears cleanly when empty.
- [ ] **Incubation pip tick** — egg count pulse when a raid completes incubation.
- [ ] **Souls count-up** — Souls total rolls upward on win/loss instead of snapping.
- [ ] **Seed copy flash** — COPY button flashes and the card briefly reads `COPIED`.
- [ ] **Live Hoard danger state** — plate edge turns red/pulses when `gold <= 20g`.

## Build-board juice

- [ ] **Room hover rim light** — open rooms glow on hover; fixed rooms show a cool
  locked rim.
- [ ] **Placement stamp** — monster appears with a dust ring and quick down-squash.
- [ ] **Invalid placement shake** — small red wobble when a room is full or trap-XOR blocks it.
- [ ] **Room unlock reveal** — tile wipe/bright flash when a corridor opens a room.
- [ ] **Corridor purchase trail** — light streak between endpoints, then corridor
  tiles fade in.
- [ ] **Lock glint** — padlock shines periodically; locked corridor faintly pulses red.
- [ ] **Key Room marker** — floating key glyph with a gentle gold bob.
- [ ] **Sell button forge gleam** — BUILD-only SELL button sweeps on hover.
- [ ] **Reserve deploy arrow** — dotted arc from reserve card to the chosen room.

## Raid VFX

- [ ] **Hero spawn portal** — entrance ring burst on spawn.
- [ ] **Route line pulse** — living hero path glows; baited segments shimmer gold.
- [ ] **Target reticle** — tiny bracket on a hero's targeted defender.
- [ ] **Attack arcs** — melee slash, wizard bolt, cleric sparkle, dwarf thud ring.
- [ ] **Bat trail** — faint wing streak while roaming; stronger flutter on landing.
- [ ] **Boss entrance** — nameplate slam, red aura ring, short camera zoom/shake.
- [ ] **Elite outline** — thin gold/white rim plus slow ember spark.
- [ ] **Death puff + coin burst** — hero dissolves into pixels + coins; monster
  puffs into dust.
- [ ] **Loot teleport** — after stealing, an afterimage ring then instant vanish.
- [ ] **Monster regen** — tiny green `+1` and soft pulse each regen tick.
- [ ] **Full-HP restore** — green sweep across every token at RESULTS→BUILD.

## Egg-specific juice

- [ ] **Shell shimmer** while incubating.
- [ ] **Crack pips** — shell cracks increase as `raids_left` decreases.
- [ ] **Ready glow** — gold ring when incubation completes.
- [ ] **Hatch burst** — shell fragments fly out; reserve card pops in the sidebar.
- [ ] **Destroyed egg** — sharp crack, dark puff, no coins/credit; red `NO HATCH`
      flash near the room.

## Ultimate juice

- [ ] **`ULT!` button heartbeat** during the 4s ready window.
- [ ] **Windup ring** tightening toward the preview.
- [ ] **Preview band sweep** with a distinct perfect-centre marker.
- [ ] **Sweeping slash arc** across the room.
- [ ] **Impact freeze** — 1–2 frame hold on perfect timing.
- [ ] **Verdict stamps** — `PERFECT`, `GOOD`, or `MISS` over the room.
- [ ] **Gold vignette** on perfect; muted gray flash on miss.

## Results / transition juice

- [ ] **Results stat tickers** — kills, theft, bounty, breaches count in sequentially.
- [ ] **Souls award card flip** with purple glow.
- [ ] **Level banner** — `LEVEL 2` slams in before the fade back to BUILD.
- [ ] **VICTORY burst** — gold particles + pulsing victory chip at L20.
- [ ] **Fade motes** — tiny drifting embers during the 2s black fade.
- [ ] **Board reveal** — rooms fade in row-by-row when BUILD returns.

## Guardrails

- [ ] Keep all VFX **presentation-only** — `EventBus`/view scripts only; never feed
  back into `RaidSim`, pathing, or build legality.
- [ ] Keep the central `VfxLayer` above board units but below the HUD; cap
  particles and shake so 30 Hz + many units stays readable.
- [ ] Add a **Reduce Motion** option later — disable shake/squash, keep color/text cues.
