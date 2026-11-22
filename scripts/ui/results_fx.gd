class_name ResultsFx
extends RefCounted

## Pure presentation data for the RESULTS beat and the RESULTS -> BUILD fade.
## The controller feeds the HUD/VfxLayer a raid summary and these helpers turn it
## into ticker values, banner envelopes, mote drift, and burst points. Nothing
## here reads or writes sim, economy, phase, or build state. Adding a new results
## readout is one TICKER_STATS row plus a label, never a new animation path.

## The four sequential readouts, in the order they count in. `key` is a RaidSim
## summary key; the loss rule (breach) is disabled but the readout still shows
## the escaped count as BREACHES.
const TICKER_STATS: Array[Dictionary] = [
	{"key": "downed", "label": "HEROES DOWNED"},
	{"key": "theft", "label": "GOLD STOLEN"},
	{"key": "bounty", "label": "BOUNTY"},
	{"key": "escaped", "label": "BREACHES"},
]
const TICKER_SECONDS: float = 0.24
const TICKER_GAP_SECONDS: float = 0.04

## LEVEL banner: a short overshoot slam, a hold, then a quick fade before BUILD.
const BANNER_SECONDS: float = 0.9
const BANNER_SLAM_FRACTION: float = 0.28
const BANNER_FADE_FRACTION: float = 0.78

## Souls award card: flip in with a purple glow that settles to a slow breath.
const AWARD_FLIP_SECONDS: float = 0.45
const AWARD_GLOW_SECONDS: float = 1.6
const AWARD_PURPLE: Color = Color(0.72, 0.60, 1.0, 1.0)

## VICTORY chip pulse on a level-20 win.
const VICTORY_PULSE_SECONDS: float = 0.16
const VICTORY_PULSES: int = 3

## Fade motes: deterministic embers drifting up across the two-second black fade.
const FADE_MOTES: int = 26
const FADE_MOTE_RISE: float = 74.0
const FADE_MOTE_COLOR: Color = Color(1.0, 0.74, 0.36, 1.0)

## VICTORY burst: gold specks radiating from the Hoard.
const VICTORY_PARTICLES: int = 36
const VICTORY_BURST_SECONDS: float = 1.0
const VICTORY_RADIUS: float = 86.0
const VICTORY_COLOR: Color = Color(1.0, 0.86, 0.36, 1.0)

## Row-by-row board reveal layered on top of the whole-board 0.4 s fade. The
## controller keeps the existing linear fade rect (headless checks read it) and
## adds these staggered black shutters so the top row clears first.
const REVEAL_ROWS: int = 4
const REVEAL_ROW_STAGGER: float = 0.15
const REVEAL_ROW_SPAN: float = 0.40


## Cover alpha for one board row during the reveal: 1 is still black, 0 is fully
## revealed. Rows start staggered so the sweep runs top-to-bottom.
static func row_reveal_alpha(row: int, progress: float) -> float:
	var start: float = float(maxi(row, 0)) * REVEAL_ROW_STAGGER
	var p: float = clampf(
		(clampf(progress, 0.0, 1.0) - start) / REVEAL_ROW_SPAN, 0.0, 1.0
	)
	return 1.0 - p * p * (3.0 - 2.0 * p)


## Extracts the four readout values from a RaidSim summary, clamped non-negative.
static func stats_from_summary(summary: Dictionary) -> Dictionary:
	return {
		"downed": maxi(0, int(summary.get("downed", 0))),
		"theft": maxi(0, int(summary.get("theft", 0))),
		"bounty": maxi(0, int(summary.get("bounty", 0))),
		"escaped": maxi(0, int(summary.get("escaped", 0))),
	}


## Start/end time of one stat's counting window on the shared ticker clock.
static func ticker_window(index: int) -> Vector2:
	var start: float = float(index) * (TICKER_SECONDS + TICKER_GAP_SECONDS)
	return Vector2(start, start + TICKER_SECONDS)


## Total ticker duration; the HUD drives one tween to this on `create_tween()`.
static func ticker_total_seconds() -> float:
	return ticker_window(TICKER_STATS.size() - 1).y


## Eased value of one stat at a point on the ticker clock. Pure so a headless
## check can verify the sequential ramp without inspecting Label nodes.
static func ticker_value(target: int, elapsed: float, index: int) -> int:
	var window: Vector2 = ticker_window(index)
	var p: float = clampf(
		(elapsed - window.x) / maxf(window.y - window.x, 0.001), 0.0, 1.0
	)
	var eased: float = 1.0 - pow(1.0 - p, 3.0)
	return int(roundf(float(maxi(target, 0)) * eased))


## Overshoot scale for the LEVEL slam: small at first, briefly past full, then 1.
static func banner_scale(progress: float) -> float:
	var p: float = clampf(progress, 0.0, 1.0)
	if p >= BANNER_SLAM_FRACTION:
		return 1.0
	var k: float = p / BANNER_SLAM_FRACTION
	var c1: float = 1.70158
	var c3: float = c1 + 1.0
	var back: float = 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)
	return 0.35 + 0.65 * back


## Alpha envelope for the LEVEL banner: quick in, hold, quick fade.
static func banner_alpha(progress: float) -> float:
	var p: float = clampf(progress, 0.0, 1.0)
	if p < 0.1:
		return p / 0.1
	if p > BANNER_FADE_FRACTION:
		return (1.0 - p) / (1.0 - BANNER_FADE_FRACTION)
	return 1.0


## Deterministic 0..1 seed from an index (golden-ratio fractional), so motes and
## burst specks replay identically without storing per-particle RNG state.
static func particle_seed(index: int) -> float:
	return fmod(float(index) * 0.6180339887498949, 1.0)


## Screen-space point for one drifting ember. Rises from the bottom edge with a
## gentle sideways sway; progress is the fade's 0..1 clock.
static func mote_point(index: int, progress: float, screen: Rect2) -> Vector2:
	var seed: float = particle_seed(index)
	var x: float = screen.position.x + seed * screen.size.x
	var drift: float = sin(progress * TAU + seed * TAU) * 7.0
	var y: float = screen.end.y - progress * FADE_MOTE_RISE * (0.5 + seed)
	return Vector2(x + drift, y)


## Twinkling alpha for one ember over the fade clock.
static func mote_alpha(progress: float, index: int) -> float:
	var seed: float = particle_seed(index)
	var twinkle: float = 0.6 + 0.4 * sin(
		progress * TAU * (2.0 + seed * 3.0) + seed * TAU
	)
	return clampf(sin(clampf(progress, 0.0, 1.0) * PI), 0.0, 1.0) * twinkle


## Local-space point for one VICTORY speck radiating from the burst centre.
static func burst_point(index: int, progress: float, radius: float) -> Vector2:
	var seed: float = particle_seed(index)
	var angle: float = TAU * seed
	var eased: float = 1.0 - pow(1.0 - clampf(progress, 0.0, 1.0), 2.0)
	var dist: float = radius * eased * (0.55 + 0.45 * seed)
	return Vector2(cos(angle), sin(angle)) * dist


static func burst_alpha(progress: float) -> float:
	return 1.0 - clampf(progress, 0.0, 1.0)
