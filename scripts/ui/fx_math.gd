class_name FxMath
extends RefCounted

## Shared pure math for the presentation layer. Every helper is deterministic and
## scene-free, so pure FX modules and view clocks use the same envelopes without
## copying constants. Nothing here reads sim, build, economy, or phase state.

const PARTICLE_GOLDEN_RATIO: float = 0.6180339887498949
const BACK_OVERSHOOT: float = 1.70158
const MIN_PERIOD: float = 0.001

## Stable 0..1 seed from an index; motes, puffs, and specks replay identically.
static func particle_seed(index: int) -> float:
	return fmod(float(index) * PARTICLE_GOLDEN_RATIO, 1.0)


## Angle for one deterministic particle, sharing the seed with its radius/size.
static func particle_angle(index: int) -> float:
	return TAU * particle_seed(index)


## Normalised 0..1 loop phase. Negative time reads as the start of the loop.
static func loop_progress(time: float, period: float) -> float:
	var safe_period: float = maxf(period, MIN_PERIOD)
	return fposmod(maxf(time, 0.0), safe_period) / safe_period


## Sine envelope that fades in and out over one 0..1 pass.
static func pulse_alpha(progress: float) -> float:
	return sin(clampf(progress, 0.0, 1.0) * PI)


## Linear 1 -> 0 fade. Shared by fading motes, afterimages, and BUILD dust.
static func fade_alpha(progress: float) -> float:
	return 1.0 - clampf(progress, 0.0, 1.0)


## Ease-out ring growth from a minimum to a maximum radius. Every transient ring
## (BUILD dust, spawn portal, loot afterimage, regen pulse) uses this one curve.
static func ring_radius(progress: float, min_radius: float, max_radius: float) -> float:
	var eased: float = 1.0 - pow(fade_alpha(progress), 3.0)
	return lerpf(min_radius, max_radius, eased)


## Canonical ease-out-back overshoot, used by banners and boss nameplates.
static func back_overshoot(k: float, overshoot: float = BACK_OVERSHOOT) -> float:
	var t: float = clampf(k, 0.0, 1.0)
	var c1: float = overshoot
	var c3: float = c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)


## Radial point with an optional vertical squash (coin specks arc shallower).
static func radial_point(angle: float, radius: float, scale_y: float = 1.0) -> Vector2:
	return Vector2(cos(angle) * radius, sin(angle) * radius * scale_y)
