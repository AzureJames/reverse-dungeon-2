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
- [x] **Ultimate verdict stamp** — one large medieval `PERFECT! 13.13x` /
  `GOOD` / `HIT` / `MISS` stamp pops over the **ultimate carrier's token**
  **only on sweep resolution** (`VfxLayer.spawn_verdict()`, driven by
  `ultimate_resolved`; ready/circle events paint no result). The total multiplier
  versus a normal attack comes from `UltimateFx.verdict_text()` and lives in that
  same large stamp and the HUD — no separate small multiplier caption.
- [x] **Crisp oversampled text** — every visible UI label and button uses at
  least **12px** (the monster-row body size), including board and ULT copy. The
  project `MedievalSharp` face and the HUD serif body `SystemFont` rasterize
  glyphs at **2× oversampling**, so that copy stays readable at the existing
  layout sizes. Hidden metadata labels remain exempt. Pure presentation: no
  MSDF, no layout, economy, or sim changes.
- [x] **Status console hover stats** — the bottom-left status strip uses **16px**
  copy in the same rect; hovering a placed monster in BUILD temporarily shows
  `Name: ATK n HP n Reload ns Value ng Item: name` with live item-boosted stats.
  During a RAID the same line now works on guards (HP reads current/max as the
  fight runs) and on heroes (`Name Ln: ATK n HP n/m Reload ns Speed n Detect
  n%`, plus `Armor`/`Pierce`/`Ranged` when the archetype has them). A hero and
  a defender overlapping resolve to the closer anchor, the controller
  re-resolves the line every RAID frame so damage stays live, and any hover
  line outranks the normal event feed until the pointer leaves the body.
  `HUD.set_hover_status()` restores the last normal status on hover exit, and no
  build, economy, or sim rule reads the line.

## Highest impact / low risk

- [x] **Hoard plate pulse** — `HUD.pulse_hoard()` flashes the Hoard plate green
  on bounty income and red with a tiny shake on theft; when the Hoard is at or
  below 20g the border pulses red until it recovers.
- [x] **Hoard coin pile** — the Hoard room holds three stacks of CC0 coin
  sprites that follow the live gold total: one coin per 10g through 100g, then
  one coin per 100g past that, capped at 30 sprites. `loot_pile.gd` polls
  `GameState.run.gold` each frame, pops new coins in with a short overshoot, and
  hides rows on theft; no rule reads it.
- [x] **Hit flash + squash/stretch** — monsters, eggs, and heroes flash white and
  do a brief scale punch on hit, driven by `unit_damaged` / `hero_damaged` in
  `UnitView` and `RaidView` (including trap damage, now re-emitted as
  `hero_damaged`).
- [x] **Build ghost preview** — monster/trap/egg follows the cursor with a green
  valid / red invalid tint.
- [x] **PLACE HERE popup** — armed Buy Monster or Buy Egg hovers pop a forged
  button above that stock's ghost, reusing the SELL style with grey disabled
  copy for illegal rooms; it is view-only and the click still takes the normal
  room path.
- [x] **EQUIP hint** — an armed item hover pops a matching forged EQUIP button
  beside the exact monster token, greyed when the buy would be refused.
- [x] **Corridor gap shimmer** — every legal purchase gap gets a soft tinted fill,
  a stronger pulsing dashed seam (gold for an unlock, blue for an open-to-open
  shortcut), and a dark **+15g** plate, so the gap reads as a click target before
  the tutorial hint appears. Hover brightens the seam; `build_overlay.gd` drives
  it from `_time` and no corridor rule reads it.
- [x] **Ultimate circle VFX** — the ring appears and **holds still for 0.5 s**
  (taps ignored) so its **band colours** read before the fill: early **red** →
  steady **yellow** → strong **lime** → **bright green through 100%** on the
  x2.5 peak → **maroon** only after the late boundary, with 50/75/95% marks.
  The maroon cap is **dark-outlined and 5px past 100%**; it starts exactly where
  the label flips to **TOO LATE** (x1), so colour and payout agree. The track, fill, backing and marks are now **fully opaque**, and the arc
  thickens/bulges into an oversized green peak target bracket; both the main
  **CIRCLE / TAP / SPACE** prompt and the band name are opaque text with hard
  **2px black font shadows** (no backing rectangles) so they stay readable over
  the tile art during the hold — the prompt switches to **TAP / SPACE** only at
  **halfway**. The bar's **GET READY / TAP/SPACE** prompt now uses that same
  button font, opaque fill and hard 2px glyph shadow instead of the old small
  fallback-font caption. The ring, bar, and both result stamps use the shared
  `VfxLayer.center_local()` anchor to keep their y at the **viewport centre**
  (following the RAID camera) while their x sits over the **ultimate carrier's
  token**. The circle tap now spawns its own outlined **band label**
  (e.g. **`PERFECT! x2.5`** or **`TOO LATE`**) just above that anchor for ~1 s,
  in the matching ring colour, so the
  first multiplier reads independently before the later `PERFECT!` verdict;
  both stamps stay. The bar marker then **parks at the start** for the 0.6 s
  preview (only a pulse animates), so there is one real sweep instead of two
  moving bars. `RaidView` reads
  `RhythmUltimate.circle_progress()` / `is_circle_leading()` /
  `is_circle_hint_visible()` / `preview_progress()`; the sim never reads the view.
- [x] **ULT impact particles** — `VfxLayer.spawn_ultimate()` now throws a short
  world-space burst at the charged room alongside the style arc and vignette.
  Monster-style glyphs alternate with the band colour: bright green + gold for
  perfect, yellow for good, off-white for baseline, muted grey for a miss (which
  emits none). Counts come from the pure `UltimateFx.particle_recipe()`: the
  style's spark count × band multiplier, then **+6 perfect / +2 good**, **+4**
  for ATK ≥ 13 (flagged upper-quartile roster cut), and another **+6** for ATK
  ≥ 40 (flagged dragon tier), capped at 28. Particles use deterministic
  `FxMath` envelopes and set an `ultimate_particle` meta tag for headless
  checks; no combat, economy, or build rule reads them.
- [x] **Egg hatch/shatter burst** — shell fragments + sparkle on hatch, dark dust
  on destruction.
- [x] **Trap trigger VFX** — `VfxLayer.spawn_trap_effect()` draws rising spikes
  for step/threshold traps, blooming fog for vents, and a rolling boulder with a
  dust ring. Fed by `trap_activated`; the 0.5 s effect frees itself.
- [x] **Camera shake** — a tiny 0.18 s `Camera2D.offset` kick on hero/unit downs,
  a larger one on boss spawn and a perfect ULT. `camera_rig.gd` listens to the
  existing EventBus facts, decays the offset, and clears on phase snap; followed
  position/zoom and the sim never change.
- [x] **Split-party zoom-out** — when any two living heroes are ~400px apart, the
  RAID camera eases from its 2.0× follow frame to a just-fits full-board zoom and
  centres the dungeon, then returns to 2.0× when they regroup. The spread and fit
  math is pure; no build or sim rule reads the camera.

## HUD / sidebar juice

- [x] **Centre-screen tutorial card** — a small translucent, click-through card
  teaches the easy-to-miss rules once per scene (Hoard-as-health, stock picking,
  corridor gaps, fragile eggs, lock/wizard, routing, traps, ULT timing, 0g loss)
  and re-arms on a fresh run; the first L12 BUILD return adds the one-shot
  `ARMOR` card about armor penetration. Cards hold 7 s, overlapping hints queue instead
  of cutting each other off, and click/Space advances them (the click still
  lands on the board). While the ULT ring/bar is live, the live card hides and
  the queue waits until the verdict resolves, so a 0.35 s inter-card gap cannot
  cover the circle text. The HUD owns copy/fade and reports visibility; the
  controller picks the moment and freezes the raid while a card is visible
  (and freezes all but the ULT clock during the ring/bar). No build or economy
  rule reads it.
- [x] **Tab switch wipe** — a thin gold band sweeps across the sidebar while the
  incoming visible list fades up (Monsters/Traps/Items/Eggs; the separate UNLOCKS
  drawer is not a tab). `hud.gd` swaps the stock at once and owns the 0.18 s
  sweep; rapid switches restore every list to full alpha first. No gold, phase,
  or stock rule reads it.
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
- [x] **Hatched reserve gold border** — a monster in the reserve (i.e. hatched)
  carries a distinct gold rim on its card so it reads as earned, not purchasable;
  the roster's Buy Monster cards keep the neutral edge. `hud.gd` applies the rim
  in `_apply_card_style(..., hatched=true)` and re-applies it on every selection
  refresh; purely visual, so no build/gold rule reads it.
- [x] **Reserve card pop** — a genuinely new reserve card holds at rest for
  0.5 s (so its gold rim reads first), then scales in from a small overshoot and
  bounces back to 1 with a short back-ease. `hud.gd` tracks known reserve ids so
  a same-signature refresh or a deploy rebuild never re-pops old cards; only
  scale/pivot animate, so no build rule reads it.
- [x] **`HATCHED MONSTERS!` entrance** — header drops in when the first reserve
  appears (after the same 0.5 s delay); disappears cleanly when empty.
- [x] **Incubation pip tick** — egg count pulse when a raid completes incubation.
- [x] **Souls count-up** — Souls total rolls upward on win/loss instead of snapping.
- [x] **Fast-forward toggle** — an always-visible **1x / 3x** chevron button
  sits under the phase chip, independent of the F1 dev rows. `HUD.speed_pressed`
  and `set_speed_multiplier()` drive the controller's wall-clock step scaling;
  every step is still the same fixed 30 Hz tick and the ULT minigame stays at
  1x. No build, economy, or combat rule reads it.
- [x] **Seed copy flash** — COPY button flashes and the card briefly reads `COPIED`.
- [x] **Resume status line** — a boot that restores the real run save shows
  `Run resumed — level N · Ng · seed S` in the status strip (and restores the
  RUN_END award card when the save ended the run) instead of the welcome tutorial.
  Presentation-only; the save/load rules live in `GameState`.
- [x] **Live Hoard danger state** — plate edge turns red/pulses when `gold <= 20g`.
  (Same effect already covered by the checked Hoard plate pulse above.)

## Build-board juice

- [x] **Room hover rim light** — an open room gets a warm gold rim and a gently
  breathing soft fill; a sealed/fixed room gets a cool locked-blue rim. `build_overlay.gd`
  colours from the room's unlocked flag and `_time`; no room rule reads it.
- [x] **Raid room-label cleanup** — the "Room N" name and its `open` / `available`
  / content / `· key` status line are dropped during RAID, then restored on the
  same board at RESULTS. The key glyph hides once a hero grabs the key for that
  raid (and returns at the next BUILD); the lock gate stays; the pure
  `BuildOverlay.room_label_texts()` helper drives both lines.
- [x] **Placement stamp** — a bought or reserve-deployed monster lands with a
  flat -> tall -> settle vertical squash and a short expanding dust ring. `unit_view.gd`
  drives the token squash, `vfx_layer.gd` the ring; both fire only after a
  successful placement.
- [x] **Invalid placement shake** — a room that refuses a body (full monster
  slots or trap-XOR) gets a short damped red wobble. `build_overlay.gd` draws it
  from pure elapsed-time math; the controller fires it only on a refusal.
- [x] **Corridor connector sprite** — every graph gap (including the free
  starting L) spawns the square-tile connector halves from `dungeon_tiles.png`
  with a brief fade-in; side-by-side gaps use the 3-row art, stacked gaps add a
  top lintel row so the one-tile link is not short. Only bought links flash a
  gold streak; the baked tilemap art is gone, the entrance→Hoard path is checked
  in graph data, and sales/new runs clear stale sprites.
- [x] **Room unlock reveal** — a warm bright wipe sweeps a room the corridor
  purchase just opened. `vfx_layer.gd` draws the expanding/fading wipe from pure
  time math; the controller spawns it on `corridor_bought` only when a room was
  actually unlocked (a pure shortcut spawns none).
- [x] **Corridor purchase trail** — short gold streak runs the bought gap while
  the connector tiles fade in, then cleans itself up.
- [x] **Lock glint** — padlock shines periodically; locked corridor faintly pulses red.
- [x] **Key Room marker** — floating key glyph with a gentle gold bob and a soft
  pulsing halo.
- [x] **Hoard/Key guard routes** — a gold Entrance→Hoard line and a paler
  Entrance→Key Room line can be toggled with
  `BuildOverlay.validation_routes_visible` (off by default). Both mirror the
  corridor-sale guards from pure BFS helpers; no sale or board rule reads them.
- [x] **Sell button forge gleam** — a thin bright slash sweeps the live forged
  SELL button on a loop. `unit_view.gd` advances the gleam clock only while a
  sell target is hovered, so nothing animates while idle or during a raid.
- [x] **Reserve deploy arrow** — a dotted arc flies from the reserve card to the
  room a hatched monster joins. `hud.gd` exposes the card's screen anchor,
  `vfx_layer.gd` draws the lifted arc; the spawn is presentation-only after the
  free deploy has already succeeded.

## Raid VFX

- [x] **Hero spawn portal** — a cool entrance ring blooms at each hero's drawn
  anchor on `wave_spawned`. `VfxLayer.spawn_entrance_portal()` shares `WorldRingFx`
  with the other raid ring cues; all timing comes from `RaidFx`.
- [x] **Route line pulse** — living hero path glows; baited segments shimmer gold.
  `RaidView._draw_route()` overlays a breathing blue glow on the remaining route
  and a gold shimmer on segments entering a settled, baited room. Both read only
  hero/room state through `RaidFx.route_pulse_alpha()` /
  `bait_shimmer_alpha()`, and the view clock advances only during RAID.
- [x] **Target reticle** — red corner brackets on a fighting hero's targeted
  defender. `RaidView._draw_target_reticle()` anchors on `UnitView`'s token slot
  via `defender_position()` and gets the four symmetric corner pairs from pure
  `RaidFx.reticle_corners()`; hero target fields are read only.
- [x] **ULT target reticle** — warm-yellow corner brackets on the hero an active
  or charged ultimate would damage, using the same shape as the red target
  reticle. `RaidView._draw_ultimate_target_reticle()` reads only
  `RaidSim.ultimate_target_for_room()` (the lowest-HP living hero in that room)
  and `hero_world_position()`, sized to the hero's drawn extents; shown while the
  ready window or the circle/bar minigame is live.
- [x] **Attack arcs** — slash, bolt, sparkle, and thud ring drawn from four shared
  primitives. `EventBus.hero_attacked` (a VFX-only fact re-emitted by GameState)
  feeds `VfxLayer.spawn_attack_arc()`; `RaidFx.ATTACK_STYLES` keys all six
  archetypes (including Turtle Knight `h6`) and each row carries its boss
  tint/spark overrides, so a new hero is one registry row, never a new animation
  path. Arcs start at `RaidView.hero_world_position()` and land on the shared
  `UnitView` target anchor.
- [x] **Roamer trail** — faint streak while roaming; stronger flutter on landing
  for both Bats and Ghosts. `UnitView._draw_bat_cues()` reads the sim's roaming
  target/pause timer and draws three chevrons behind a roaming monster in flight,
  then a stronger double-wing flutter as it lands. `RaidFx.bat_streak_points()` /
  `bat_flutter_*()` keep the shape and timing purely presentational; targeting and
  flight rules are untouched.
- [x] **Boss entrance** — nameplate slam and pulsing red aura ring in
  `RaidView._draw_boss_entries()`, tracked from `wave_spawned` and driven by pure
  `RaidFx` envelopes. The short camera shake already ships (checked Camera
  shake); the boss-entrance zoom idea remains unshipped.
- [x] **Elite outline** — L16–19 elites wear a thin gold rim with one slow ember
  in `RaidView._draw_hero()`, tracked from read-only `hero.elite` on
  `wave_spawned`. `RaidFx.ELITE_RIM_COLOR` / ember math drive the loop.
- [x] **Ranged projectile trail** — every ranged hit (Wizard orb, Imp/Magician
  bolt) fires one short flight with a bright head and fading trail, then an
  impact ring. `RaidSim`'s VFX-only `ranged_attacked` fact is relayed through
  `GameState` to the controller, which calls `VfxLayer.spawn_ranged_shot()`;
  `RaidFx.RANGED_STYLES` keys colour/trail/size per attacker id and the pure
  `ranged_head()` / `ranged_trail()` / impact helpers own the geometry. Melee
  attackers draw no shot; the sim never reads the cue.
- [x] **Death puff + coin burst** — hero specks + decorative coin spray, monster
  dust. `VfxLayer.spawn_death_puff()` is fed by `hero_downed` / `unit_downed`;
  coins are visual only — bounty/theft were already settled by their own signals.
- [x] **Loot teleport** — theft leaves a warm afterimage ring and hollow hero
  silhouette before the instant vanish. The controller spawns
  `VfxLayer.spawn_loot_afterimage()` from `theft_taken`; the Hoard and teleport
  rules are untouched.
- [x] **Monster regen** — each passive regen tick shows a tiny green `+N` and a
  soft pulse. `RaidSim`'s VFX-only `monster_regenerated` fact is re-emitted by
  `GameState` and drawn by `VfxLayer.spawn_regen()`.
- [x] **Cleric heal popup** — a cleric's flat heal shows the same green `+N` over
  each ally that actually gained HP. `RaidSim.hero_healed` is relayed through
  `GameState` to the controller, which calls `VfxLayer.spawn_regen()`; an
  overhealed ally emits no fact, and the sim never reads the popup.
- [x] **Full-HP restore** — green sweep across every token at RESULTS→BUILD.
  `GameState._restore_monsters()` returns the occupied rooms and emits the VFX-only
  `monsters_restored` fact after HP is already full; the controller hands each room's
  token row to `VfxLayer.spawn_restore_sweep()`. The band shape and fade come from
  pure `VfxLayer.restore_sweep_*()` math, so the restore rule itself never reads it.

## Egg-specific juice

- [x] **Shell shimmer** while incubating — a soft glint sweeps the shell on a loop.
  `UnitView._draw_egg()` reads `EggFx.shimmer_center_x()` / `shimmer_alpha()` from
  a view-only clock; shimmer stops when the egg leaves the room.
- [x] **Crack pips** — shell cracks increase as `raids_left` decreases.
  `EggFx.crack_count()` maps completed incubation raids to a bounded zigzag
  (`EggFx.crack_points()`), drawn over the shell in `UnitView`.
- [x] **Ready glow** — gold ring on the final incubation raid (`raids_left == 1`),
  reading as **about to hatch**. A `raids_left == 0` frame never exists because
  `advance_eggs()` hatches immediately, so the ring is shown one raid early —
  a presentation-only choice confirmed by directive, with no lifecycle change.
  `EggFx.ready_glow_alpha()` drives the breathing pulse.
- [x] **Hatch burst** — shell fragments fly out on hatch (the reserve-card pop in
  the sidebar is already shipped above). Covered by the checked Egg hatch/shatter
  burst: `VfxLayer.spawn_egg_hatch()` is fired from the controller.
- [x] **Destroyed egg** — sharp crack, dark puff, no coins/credit; red `NO HATCH`
      flash near the room. `spawn_egg_shatter()` ships the dark puff, and
      `VfxLayer.spawn_no_hatch_flash()` adds the red room flash + rising caption on
      `egg_destroyed`; `EggFx.no_hatch_alpha()` / `no_hatch_offset()` own the timing.

## Ultimate juice

- [x] **`ULT!` button heartbeat** during the 4s ready window. The already-shipped
  ready signal pulses the beveled button gold/white on a sine.
- [x] **Circle ring** tightening toward the preview. Covered by the checked
  Ultimate circle VFX: `RaidView._draw_circle()` holds the fully opaque
  band-coloured ring still for 0.5 s, then fills it at constant opacity while
  the width/bulge grows into the peak bracket, and switches the opaque label
  with its 2px font shadow (no plate) to TAP / SPACE at halfway.
- [x] **Weak-ult readability** — Slime/Bat/Goblin/Skeleton/Spider (`single_ult`)
  skip the circle:
  the ready button reads `WEAK ULT`, activation opens the bar preview directly,
  and the status/tutorial copy says no ring is coming. The bar stays identical.
- [x] **Parked preview hold** with a distinct perfect-centre marker. Covered by
  the checked Ultimate circle VFX: the marker waits at the left edge for the
  0.6 s preview (pulse only), then makes one sweep past the cyan perfect band in
  `_draw_timing_meter()`.
- [x] **Sweeping slash arc** across the room. `VfxLayer.spawn_ultimate()` draws a
  style-driven `UltimateBurstFx` arc at the room; `UltimateFx` maps each monster
  to one of six shared shapes (crescent/wave/fangs/bolt/spiral/ring), so a new
  monster variation is one registry row and never a new code path.
- [x] **Impact freeze** — 1–2 frame hold on perfect timing. The controller sets
  `_ult_freeze_frames` from `UltimateFx.freeze_frames()` and consumes them in
  `_process()` before stepping the sim; presentation-only, so ticks/gold/rules
  are untouched.
- [x] **Verdict stamps** — `PERFECT`, `GOOD`, or `MISS` on resolution only.
  Covered by the checked Ultimate verdict stamp; the small fallback-font
  `RaidView._draw_last_ultimate()` caption is gone.
- [x] **Gold vignette** on perfect; muted gray flash on miss. `UltimateFx`
  band profiles tint a four-edge `UltimateVignetteFx` pinned to the screen
  edges; misses draw no arc/sparks, only the muted gray flash.

## Results / transition juice

- [x] **Results stat tickers** — earnings, breaches, gold lost, kills count in
  sequentially.
  `ResultsFx.stats_from_summary()`/`ticker_value()` drive four HUD labels on one
  tween clock; the summary is already final, so this only counts readouts in.
- [x] **Souls award card flip** with purple glow. `HUD.show_souls_award()` flips
  the card edge-on to full with a purple shadow that settles to white on RUN_END.
- [x] **Level banner** — `LEVEL 2` slams in before the fade back to BUILD.
  `HUD.show_level_banner()` takes the controller's capped `run.level + 1` and
  uses `ResultsFx.banner_scale()`/`banner_alpha()` for the overshoot slam.
- [x] **VICTORY burst** — gold particles + pulsing victory chip at L20.
  `VfxLayer.spawn_victory_burst()` radiates deterministic gold specks from the
  Hoard while `HUD.pulse_victory()` swells the already-VICTORY phase chip.
- [x] **Fade motes** — tiny drifting embers during the 2s black fade.
  `VfxLayer.spawn_fade_motes()` draws them on a CanvasLayer at 101 (above the
  black `FadeLayer` at 100), started when the fade begins, not during the hold.
- [x] **Board reveal** — rooms fade in row-by-row when BUILD returns. The whole-
  board 0.4 s fade from black still ships; `VfxLayer.begin_board_reveal()` adds
  staggered world-space row shutters whose alpha comes from
  `ResultsFx.row_reveal_alpha()`.

## Guardrails

- [x] Keep all VFX **presentation-only** — `EventBus`/view scripts only; never feed
  back into `RaidSim`, pathing, or build legality. Verified across shipped items;
  every animation is driven by view/HUD state, not sim or build rules.
- [x] Keep the central `VfxLayer` above board units but below the HUD; cap
  particles and shake so 30 Hz + many units stays readable. `VfxLayer` sits at
  z-index 5 under the HUD's CanvasLayer and caps labels at `MAX_LABELS = 80`;
  shake uses fixed pixel/duration constants in `camera_rig.gd`. The one deliberate
  exception is the transition embers: only fade motes use a child CanvasLayer at
  101 (above the black `FadeLayer` at 100), and they self-clean after the fade.
- [ ] Add a **Reduce Motion** option later — disable shake/squash, keep color/text cues.
