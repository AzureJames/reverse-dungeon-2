class_name RaidFx
extends RefCounted

## Pure presentation data for the raid cues: target brackets, per-archetype
## attack shapes, boss entrance, elite ember, spawn/loot/regen rings, and
## death/coin particle points. The sim never reads it; RaidView and VfxLayer turn
## these values into draw calls. Shared envelopes live in FxMath, and a new hero
## variation is one ATTACK_STYLES row (with its boss override), never a new path.

## Shared primitives, keyed by hero def_id (§10: h1..h6). Bosses inherit the
## archetype's shape and swap in the row's hotter tint / extra sparks.
const ATTACK_STYLES: Dictionary = {
	"h1": {
		"shape": "slash", "color": Color(0.95, 0.95, 1.0, 1.0), "sparks": 2,
		"boss_color": Color(1.0, 0.46, 0.24, 1.0), "boss_sparks": 5,
	},
	"h2": {
		"shape": "slash", "color": Color(1.0, 0.78, 0.42, 1.0), "sparks": 4,
		"boss_color": Color(1.0, 0.36, 0.18, 1.0), "boss_sparks": 6,
	},
	"h3": {
		"shape": "bolt", "color": Color(0.62, 0.72, 1.0, 1.0), "sparks": 3,
		"boss_color": Color(0.78, 0.44, 1.0, 1.0), "boss_sparks": 5,
	},
	"h4": {
		"shape": "sparkle", "color": Color(1.0, 0.94, 0.62, 1.0), "sparks": 5,
		"boss_color": Color(1.0, 0.66, 0.3, 1.0), "boss_sparks": 7,
	},
	"h5": {
		"shape": "thud", "color": Color(0.92, 0.62, 0.38, 1.0), "sparks": 3,
		"boss_color": Color(1.0, 0.3, 0.22, 1.0), "boss_sparks": 5,
	},
	"h6": {
		"shape": "thud", "color": Color(0.55, 0.72, 0.62, 1.0), "sparks": 2,
		"boss_color": Color(0.75, 0.9, 0.55, 1.0), "boss_sparks": 4,
	},
}
const DEFAULT_ATTACK_STYLE: String = "h1"

const RETICLE_GAP: float = 2.6
const RETICLE_ARM: float = 3.4
const ATTACK_LIFETIME: float = 0.22
const ATTACK_REACH: float = 14.0
## Ranged projectile styles, keyed by the attacker's def id. A ranged hero or
## monster fires one short flight with a bright head and a fading trail; the
## impact ring blooms at the end. Purely presentational.
const RANGED_STYLES: Dictionary = {
	"h3": {
		"color": Color(0.62, 0.72, 1.0, 1.0), "trail": 4, "size": 2.4,
	},
	"imp": {
		"color": Color(1.0, 0.48, 0.22, 1.0), "trail": 3, "size": 2.0,
	},
	"magician": {
		"color": Color(0.78, 0.5, 1.0, 1.0), "trail": 5, "size": 2.2,
	},
	"seer": {
		"color": Color(0.7, 0.55, 1.0, 1.0), "trail": 5, "size": 2.3,
	},
}
const DEFAULT_RANGED_STYLE: String = "h3"
const RANGED_LIFETIME: float = 0.24
const RANGED_TRAIL_STEP: float = 0.055
const RANGED_IMPACT_RADIUS: float = 11.0
const BOSS_ENTRANCE_SECONDS: float = 0.65
const BOSS_AURA_MIN: float = 0.22
const BOSS_AURA_RANGE: float = 0.30
const DEATH_PARTICLES: int = 9
const DEATH_LIFETIME: float = 0.42
const DEATH_RADIUS: float = 16.0
const COIN_PARTICLES: int = 7
const COIN_BURST_LIFETIME: float = 0.5
const COIN_BURST_RADIUS: float = 13.0
## Elite outline: a thin gold rim and one slow ember drifting around the token.
const ELITE_RIM_COLOR: Color = Color(1.0, 0.92, 0.55, 0.92)
const ELITE_EMBER_COLOR: Color = Color(1.0, 0.68, 0.26, 1.0)
const ELITE_EMBER_PERIOD: float = 1.4
const ELITE_EMBER_RADIUS: float = 9.0
## Entrance portal on wave spawn: a cool ring blooms outward and fades.
const SPAWN_PORTAL_SECONDS: float = 0.5
const SPAWN_PORTAL_MIN_RADIUS: float = 4.0
const SPAWN_PORTAL_MAX_RADIUS: float = 26.0
## Loot teleport: a warm afterimage rises and vanishes where the hero stole.
const LOOT_AFTERIMAGE_SECONDS: float = 0.45
const LOOT_AFTERIMAGE_MIN_RADIUS: float = 5.0
const LOOT_AFTERIMAGE_MAX_RADIUS: float = 18.0
const LOOT_AFTERIMAGE_RISE: float = 12.0
## Regen tick: a soft green pulse under the monster, paired with a +N label.
const REGEN_PULSE_SECONDS: float = 0.55
const REGEN_PULSE_MIN_RADIUS: float = 3.0
const REGEN_PULSE_MAX_RADIUS: float = 14.0
## Living hero routes breathe on a view clock; baited room entries shimmer gold.
const ROUTE_PULSE_PERIOD: float = 1.2
const BAIT_SHIMMER_PERIOD: float = 0.7
## Roaming bat streak and landing flutter, both derived from read-only sim state.
const BAT_STREAKS: int = 3
const BAT_FLUTTER_PERIOD: float = 0.34
const BAT_FLUTTER_MIN_RADIUS: float = 2.0
const BAT_FLUTTER_MAX_RADIUS: float = 6.0


## Resolves one style row; `attack_style(def_id, is_boss)` is the stable API.
## Bosses are override fields on the base row, not a second table.
static func attack_style(def_id: String, is_boss: bool = false) -> Dictionary:
	var base: Dictionary = ATTACK_STYLES.get(def_id, ATTACK_STYLES[DEFAULT_ATTACK_STYLE])
	if not is_boss:
		return base
	return {
		"shape": base["shape"],
		"color": base["boss_color"],
		"sparks": base["boss_sparks"],
	}


static func attack_shape(def_id: String, is_boss: bool = false) -> String:
	return str(attack_style(def_id, is_boss)["shape"])


static func attack_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress)


## Eight bracket corners around a target, in clockwise order: four L-shaped
## pairs. Pure so a headless check can verify the reticle stays symmetrical.
static func reticle_corners(center: Vector2, radius: float) -> Array[Vector2]:
	var inner: float = radius + RETICLE_GAP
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
				points.append(centre + FxMath.radial_point(angle, radius))
			points.append(points[0])
		"thud":
			var centre: Vector2 = from + direction * (reach * 0.5)
			var radius: float = 4.0 + 9.0 * p
			for index in 17:
				var angle: float = TAU * float(index) / 16.0
				points.append(centre + FxMath.radial_point(angle, radius))
		_:
			points.append(from)
	return points


## Resolves one ranged style row. Unknown ids fall back to the wizard orb so a
## new ranged monster without art still fires something readable.
static func ranged_style(style_id: String) -> Dictionary:
	return RANGED_STYLES.get(style_id, RANGED_STYLES[DEFAULT_RANGED_STYLE])


static func ranged_color(style_id: String) -> Color:
	return ranged_style(style_id)["color"]


static func ranged_head(from: Vector2, to: Vector2, progress: float) -> Vector2:
	return from.lerp(to, clampf(progress, 0.0, 1.0))


## `count` trailing motes behind the head, evenly spaced back along the flight.
static func ranged_trail(
	from: Vector2, to: Vector2, progress: float, count: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var clamped: float = clampf(progress, 0.0, 1.0)
	for index in maxi(count, 0):
		var behind: float = clamped - RANGED_TRAIL_STEP * float(index + 1)
		points.append(from.lerp(to, clampf(behind, 0.0, 1.0)))
	return points


## Fades in over the launch and out as the shot lands, so the trail never pops.
static func ranged_alpha(progress: float) -> float:
	var p: float = clampf(progress, 0.0, 1.0)
	if p < 0.1:
		return p / 0.1
	return 1.0 - smoothstep(0.75, 1.0, p)


## The impact ring only exists in the last stretch of the flight.
static func ranged_impact_radius(progress: float) -> float:
	var late: float = clampf((progress - 0.72) / 0.28, 0.0, 1.0)
	return RANGED_IMPACT_RADIUS * (1.0 - pow(1.0 - late, 2.0))


static func ranged_impact_alpha(progress: float) -> float:
	return FxMath.fade_alpha((clampf(progress, 0.0, 1.0) - 0.72) / 0.28)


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
	var back: float = FxMath.back_overshoot(p / 0.35)
	return 0.45 + 0.55 * back


static func boss_nameplate_alpha(elapsed: float) -> float:
	var p: float = boss_entry_progress(elapsed)
	return clampf(p / 0.18, 0.0, 1.0)


static func death_point(index: int, progress: float, kind: String) -> Vector2:
	var seed: float = FxMath.particle_seed(index)
	var angle: float = FxMath.particle_angle(index)
	var radius: float = DEATH_RADIUS * (0.35 + 0.65 * seed) * clampf(progress, 0.0, 1.0)
	var drift: float = -8.0 * progress if kind == "monster" else 0.0
	return FxMath.radial_point(angle, radius) + Vector2(0.0, drift)


static func death_alpha(progress: float) -> float:
	return FxMath.fade_alpha(progress)


static func coin_burst_point(index: int, progress: float) -> Vector2:
	var seed: float = FxMath.particle_seed(index)
	var angle: float = FxMath.particle_angle(index)
	var radius: float = COIN_BURST_RADIUS * (0.4 + 0.6 * seed) * clampf(progress, 0.0, 1.0)
	return FxMath.radial_point(angle, radius, 0.7) - Vector2(0.0, 10.0 * progress)


static func coin_burst_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress)


## Elite ember: fades in and out on one slow loop, drifting around the rim.
static func elite_ember_alpha(time: float) -> float:
	return FxMath.pulse_alpha(FxMath.loop_progress(time, ELITE_EMBER_PERIOD))


static func elite_ember_offset(time: float, index: int) -> Vector2:
	var progress: float = FxMath.loop_progress(time, ELITE_EMBER_PERIOD)
	return FxMath.radial_point(
		FxMath.particle_angle(index), ELITE_EMBER_RADIUS * (0.55 + 0.45 * progress)
	) + Vector2(0.0, -4.0 * progress)


## Shared ease-out bloom used by spawn, loot, and regen rings.
static func raid_ring_radius(progress: float, min_radius: float, max_radius: float) -> float:
	return FxMath.ring_radius(progress, min_radius, max_radius)


static func spawn_portal_radius(progress: float) -> float:
	return raid_ring_radius(progress, SPAWN_PORTAL_MIN_RADIUS, SPAWN_PORTAL_MAX_RADIUS)


static func spawn_portal_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress)


static func loot_afterimage_radius(progress: float) -> float:
	return raid_ring_radius(
		progress, LOOT_AFTERIMAGE_MIN_RADIUS, LOOT_AFTERIMAGE_MAX_RADIUS
	)


## The afterimage fades from full as it rises, then vanishes on teleport-out.
static func loot_afterimage_alpha(progress: float) -> float:
	return FxMath.fade_alpha(progress)


static func loot_afterimage_offset(progress: float) -> Vector2:
	return Vector2(0.0, -LOOT_AFTERIMAGE_RISE * clampf(progress, 0.0, 1.0))


static func regen_pulse_radius(progress: float) -> float:
	return raid_ring_radius(progress, REGEN_PULSE_MIN_RADIUS, REGEN_PULSE_MAX_RADIUS)


static func regen_pulse_alpha(progress: float) -> float:
	return 0.75 * FxMath.pulse_alpha(progress)


## Route glow breathes between a dim trace and a bright pulse. The hero id
## offsets the phase so a crowded raid does not pulse in lockstep.
static func route_pulse_alpha(time: float, hero_id: int) -> float:
	var phase: float = FxMath.loop_progress(
		time + float(hero_id) * 0.17, ROUTE_PULSE_PERIOD
	)
	return 0.05 * FxMath.pulse_alpha(phase)


## A route segment entering a baited room shimmers gold. Only the view reads the
## bait flag; pathing and item rules are untouched.
static func bait_shimmer_alpha(time: float, seed: int) -> float:
	var phase: float = FxMath.loop_progress(
		time + float(seed) * 0.23, BAIT_SHIMMER_PERIOD
	)
	return 0.25 + 0.70 * FxMath.pulse_alpha(phase)


## Three short chevrons trailing a flying bat. The sim only supplies the current
## point and target room, so the streak is purely presentational.
static func bat_streak_points(
	position: Vector2, travel_direction: Vector2
) -> Array[PackedVector2Array]:
	var forward: Vector2 = (
		travel_direction.normalized()
		if travel_direction.length_squared() > 0.01 else Vector2.LEFT
	)
	var back: Vector2 = -forward
	var perp: Vector2 = Vector2(-back.y, back.x)
	var strokes: Array[PackedVector2Array] = []
	for index in BAT_STREAKS:
		var distance: float = 4.0 + float(index) * 5.0
		var spread: float = 3.0 + float(index) * 1.2
		var center: Vector2 = position + back * distance
		strokes.append(PackedVector2Array([
			center + perp * spread,
			center + back * 2.0,
			center - perp * spread,
		]))
	return strokes


## A newly landed bat flutters harder than one merely pausing in a room. The
## ratio comes from the sim's landing timer; the sine loop is view-only.
static func bat_flutter_alpha(time: float, pause_ratio: float, seed: int) -> float:
	var pulse: float = FxMath.pulse_alpha(FxMath.loop_progress(
		time + float(seed) * 0.11, BAT_FLUTTER_PERIOD
	))
	return clampf(0.12 + 0.75 * clampf(pause_ratio, 0.0, 1.0) * pulse, 0.0, 1.0)


static func bat_flutter_radius(time: float, pause_ratio: float, seed: int) -> float:
	var pulse: float = FxMath.pulse_alpha(FxMath.loop_progress(
		time + float(seed) * 0.11, BAT_FLUTTER_PERIOD
	))
	return lerpf(
		BAT_FLUTTER_MIN_RADIUS, BAT_FLUTTER_MAX_RADIUS,
		clampf(pause_ratio, 0.0, 1.0) * pulse
	)
