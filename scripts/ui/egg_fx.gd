class_name EggFx
extends RefCounted

## Pure presentation math for incubating eggs and the destroyed-egg flash. No
## scene dependencies and no rule reads: UnitView draws the shimmer/cracks/ready
## ring from these helpers, and VfxLayer draws the red NO HATCH flash from them.
## One new egg cue is one helper plus a draw call, never a new rule path.

## Shell shimmer: a soft glint slides left-to-right over the shell on a loop.
const SHIMMER_PERIOD: float = 1.6
const SHIMMER_HALF_WIDTH: float = 4.0
const SHIMMER_ALPHA: float = 0.5

## Cracks: one extra jagged segment per completed incubation raid (max four).
const CRACK_SEGMENTS_MAX: int = 4
const CRACK_COLOR: Color = Color(0.28, 0.20, 0.14, 0.9)

## About-to-hatch ring: the final incubation raid reads as a pulsing gold ring.
## A true `raids_left == 0` frame never exists (advance_eggs hatches immediately),
## so the ring reads as "about to hatch" instead — no lifecycle/rule change.
const READY_PULSE_PERIOD: float = 1.2
const READY_GLOW_MIN: float = 0.42
const READY_GLOW_RANGE: float = 0.38

## Destroyed egg: a sharp red room flash with a short rising NO HATCH label.
const NO_HATCH_LIFETIME: float = 0.7
const NO_HATCH_COLOR: Color = Color(0.95, 0.24, 0.2, 1.0)
const NO_HATCH_RISE: float = 12.0


static func shimmer_progress(time: float) -> float:
	return fposmod(maxf(time, 0.0), SHIMMER_PERIOD) / SHIMMER_PERIOD


## Horizontal sweep position relative to the shell centre, in local pixels.
static func shimmer_center_x(time: float) -> float:
	return lerpf(-SHIMMER_HALF_WIDTH, SHIMMER_HALF_WIDTH, shimmer_progress(time))


## The glint fades in and out so its wrap back to the left is invisible.
static func shimmer_alpha(time: float) -> float:
	return sin(shimmer_progress(time) * PI) * SHIMMER_ALPHA


## How many incubation raids this egg has already completed (pure ints).
static func incubation_elapsed(raids_left: int, incubation_raids: int) -> int:
	var total: int = maxi(incubation_raids, 1)
	return clampi(total - maxi(raids_left, 0), 0, total)


## Crack segments grow with incubation progress: none on a fresh egg, all four
## on the last day. Clamped so bad data can never draw an unbounded zigzag.
static func crack_count(raids_left: int, incubation_raids: int) -> int:
	var total: int = maxi(incubation_raids, 1)
	var done: int = incubation_elapsed(raids_left, total)
	return clampi(
		int(roundf(float(done) / float(total) * float(CRACK_SEGMENTS_MAX))),
		0, CRACK_SEGMENTS_MAX
	)


## Jagged crack polyline inside an egg ellipse. Fewer than two segments draws
## nothing; points stay in local shell space so UnitView can offset them.
static func crack_points(
	center: Vector2, radius_x: float, radius_y: float, count: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var segments: int = clampi(count, 0, CRACK_SEGMENTS_MAX)
	if segments < 2:
		return points
	var start: Vector2 = center + Vector2(-radius_x * 0.45, -radius_y * 0.7)
	var step_y: float = radius_y * 1.4 / float(segments)
	for index in segments + 1:
		var zigzag: float = radius_x * (0.28 if index % 2 == 0 else -0.14)
		points.append(start + Vector2(zigzag, float(index) * step_y))
	return points


## Breathing gold ring alpha for an egg with one raid left.
static func ready_glow_alpha(time: float) -> float:
	var pulse: float = sin(fposmod(maxf(time, 0.0), READY_PULSE_PERIOD)
		/ READY_PULSE_PERIOD * TAU)
	return clampf(READY_GLOW_MIN + READY_GLOW_RANGE * pulse, 0.0, 1.0)


static func no_hatch_alpha(progress: float) -> float:
	return sin(clampf(progress, 0.0, 1.0) * PI)


static func no_hatch_offset(progress: float) -> Vector2:
	return Vector2(0.0, -NO_HATCH_RISE * clampf(progress, 0.0, 1.0))
