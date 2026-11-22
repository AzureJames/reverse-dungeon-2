class_name RaidFx
extends RefCounted

## Pure presentation data for the raid cues: target brackets, per-archetype
## attack shapes, boss entrance envelopes, and death/coin particle points. The
## sim never reads it; RaidView and VfxLayer turn these values into draw calls.
## A new hero variation is one ATTACK_STYLES row, never a new animation path.

## Four shared primitives, keyed by hero def_id (§10: h1..h5). Bosses inherit
## their archetype's shape; the controller passes the def_id straight through.
const ATTACK_STYLES: Dictionary = {
	"h1": {"shape": "slash", "color": Color(0.95, 0.95, 1.0, 1.0), "sparks": 2},
	"h2": {"shape": "slash", "color": Color(1.0, 0.78, 0.42, 1.0), "sparks": 4},
	"h3": {"shape": "bolt", "color": Color(0.62, 0.72, 1.0, 1.0), "sparks": 3},
	"h4": {"shape": "sparkle", "color": Color(1.0, 0.94, 0.62, 1.0), "sparks": 5},
	"h5": {"shape": "thud", "color": Color(0.92, 0.62, 0.38, 1.0), "sparks": 3},
}
## Boss variants reuse the same four primitives with a hotter tint and more
## sparks. A new variation is one registry row, never a new draw path.
const BOSS_ATTACK_STYLES: Dictionary = {
	"h1": {"shape": "slash", "color": Color(1.0, 0.46, 0.24, 1.0), "sparks": 5},
	"h2": {"shape": "slash", "color": Color(1.0, 0.36, 0.18, 1.0), "sparks": 6},
	"h3": {"shape": "bolt", "color": Color(0.78, 0.44, 1.0, 1.0), "sparks": 5},
	"h4": {"shape": "sparkle", "color": Color(1.0, 0.66, 0.3, 1.0), "sparks": 7},
	"h5": {"shape": "thud", "color": Color(1.0, 0.3, 0.22, 1.0), "sparks": 5},
}
const DEFAULT_ATTACK_STYLE: String = "h1"

const RETICLE_GAP: float = 2.6
const RETICLE_ARM: float = 3.4
const ATTACK_LIFETIME: float = 0.22
const ATTACK_REACH: float = 14.0
const BOSS_ENTRANCE_SECONDS: float = 0.65
const BOSS_AURA_MIN: float = 0.22
const BOSS_AURA_RANGE: float = 0.30
const DEATH_PARTICLES: int = 9
const DEATH_LIFETIME: float = 0.42
const DEATH_RADIUS: float = 16.0
const COIN_PARTICLES: int = 7
const COIN_BURST_LIFETIME: float = 0.5
const COIN_BURST_RADIUS: float = 13.0


static func attack_style(def_id: String, is_boss: bool = false) -> Dictionary:
	if is_boss and BOSS_ATTACK_STYLES.has(def_id):
		return BOSS_ATTACK_STYLES[def_id]
	return ATTACK_STYLES.get(def_id, ATTACK_STYLES[DEFAULT_ATTACK_STYLE])


static func attack_shape(def_id: String, is_boss: bool = false) -> String:
	return str(attack_style(def_id, is_boss)["shape"])


static func attack_alpha(progress: float) -> float:
	return sin(clampf(progress, 0.0, 1.0) * PI)


## Eight bracket corners around a target, in clockwise order: four L-shaped
## pairs. Pure so a headless check can verify the reticle stays symmetrical.
static func reticle_corners(center: Vector2, radius: float) -> Array[Vector2]:
	var inner: float = radius + RETICLE_GAP
	var outer: float = inner + RETICLE_ARM
	var corners: Array[Vector2] = []
	for quadrant in 4:
		var sx: float = 1.0 if quadrant == 0 or quadrant == 3 else -1.0
		var sy: float = 1.0 if quadrant == 0 or quadrant == 1 else -1.0
		var corner: Vector2 = center + Vector2(sx * inner, sy * inner)
		corners.append(corner)
		corners.append(corner + Vector2(-sx * RETICLE_ARM, 0.0))
		corners.append(corner)
		corners.append(corner + Vector2(0.0, -sy * RETICLE_ARM))
	return corners


## Shape points in world space. All four primitives are drawn from the same
## pure formula so a busy raid stays bounded and the style registry is enough.
static func attack_points(
	def_id: String, from: Vector2, to: Vector2, progress: float, is_boss: bool = false
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var p: float = clampf(progress, 0.0, 1.0)
	var delta: Vector2 = to - from
	var direction: Vector2 = Vector2.RIGHT if delta.length_squared() <= 0.01 else delta.normalized()
	var perp: Vector2 = Vector2(-direction.y, direction.x)
	var style: String = attack_shape(def_id, is_boss)
	var reach: float = minf(delta.length(), ATTACK_REACH)
	match style:
		"slash":
			var centre: Vector2 = from + direction * (reach * (0.35 + 0.5 * p))
			for index in 9:
				var angle: float = lerpf(-0.9, 0.9, float(index) / 8.0)
				points.append(centre + direction.rotated(angle) * (7.0 + reach * 0.4))
		"bolt":
			var head: Vector2 = from + direction * (reach * p)
			points.append(from)
			for index in 5:
				var wobble: float = float(1 - index % 2 * 2) * 2.4
				points.append(
					lerp(from, head, float(index + 1) / 6.0) + perp * wobble
				)
			points.append(head)
		"sparkle":
			var centre: Vector2 = from + direction * (reach * 0.5)
			for index in 11:
				var angle: float = TAU * float(index) / 11.0
				var radius: float = 5.0 if index % 2 == 0 else 2.2
				points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
			points.append(points[0])
		"thud":
			var centre: Vector2 = from + direction * (reach * 0.5)
			var radius: float = 4.0 + 9.0 * p
			for index in 17:
				var angle: float = TAU * float(index) / 16.0
				points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
		_:
			points.append(from)
	return points


static func boss_aura_alpha(time: float) -> float:
	var pulse: float = sin(maxf(time, 0.0) * TAU / 1.1)
	return clampf(BOSS_AURA_MIN + BOSS_AURA_RANGE * pulse, 0.0, 1.0)


static func boss_entry_progress(elapsed: float) -> float:
	return clampf(elapsed / BOSS_ENTRANCE_SECONDS, 0.0, 1.0)


## Overshoot nameplate slam: starts narrow, briefly passes full, settles at 1.
static func boss_nameplate_scale(elapsed: float) -> float:
	var p: float = boss_entry_progress(elapsed)
	if p >= 0.35:
		return 1.0
	var k: float = p / 0.35
	var c1: float = 1.7
	var c3: float = c1 + 1.0
	var back: float = 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)
	return 0.45 + 0.55 * back


static func boss_nameplate_alpha(elapsed: float) -> float:
	var p: float = boss_entry_progress(elapsed)
	return clampf(p / 0.18, 0.0, 1.0)


## Deterministic 0..1 seed per particle, shared by puffs and coin bursts.
static func particle_seed(index: int) -> float:
	return fmod(float(index) * 0.6180339887498949, 1.0)


static func death_point(index: int, progress: float, kind: String) -> Vector2:
	var seed: float = particle_seed(index)
	var angle: float = TAU * seed
	var radius: float = DEATH_RADIUS * (0.35 + 0.65 * seed) * clampf(progress, 0.0, 1.0)
	var drift: float = -8.0 * progress if kind == "monster" else 0.0
	return Vector2(cos(angle), sin(angle)) * radius + Vector2(0.0, drift)


static func death_alpha(progress: float) -> float:
	return 1.0 - clampf(progress, 0.0, 1.0)


static func coin_burst_point(index: int, progress: float) -> Vector2:
	var seed: float = particle_seed(index)
	var angle: float = TAU * seed
	var radius: float = COIN_BURST_RADIUS * (0.4 + 0.6 * seed) * clampf(progress, 0.0, 1.0)
	return Vector2(cos(angle), sin(angle) * 0.7) * radius - Vector2(0.0, 10.0 * progress)


static func coin_burst_alpha(progress: float) -> float:
	return sin(clampf(progress, 0.0, 1.0) * PI)
