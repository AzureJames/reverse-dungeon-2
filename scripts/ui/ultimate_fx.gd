class_name UltimateFx
extends RefCounted

## Modular presentation data for the rhythm ultimate. Every hit effect is built
## from a [member STYLES] entry selected by the room's charging monster, so a new
## monster variation is one map row (plus an optional style entry) and never a
## new code path. Pure data + helpers only: the sim, economy, and build rules
## never read any of it.

const DEFAULT_STYLE_ID: String = "crescent"

## Palette for the ULT circle bands. Shared by RaidView's ring and VfxLayer's
## independent circle-result stamp so the stamped colour always matches the band
## the player just tapped. Pure data; the sim never reads it.
const CIRCLE_COLORS: Dictionary = {
	RhythmUltimate.CIRCLE_EARLY: Color(0.94, 0.13, 0.13, 1.0),
	RhythmUltimate.CIRCLE_STEADY: Color(1.0, 0.90, 0.12, 1.0),
	RhythmUltimate.CIRCLE_STRONG: Color(0.55, 1.0, 0.25, 1.0),
	RhythmUltimate.CIRCLE_PEAK: Color(0.10, 1.0, 0.35, 1.0),
	RhythmUltimate.CIRCLE_LATE: Color(0.60, 0.05, 0.12, 1.0),
}


static func circle_color(band: String) -> Color:
	return CIRCLE_COLORS.get(band, CIRCLE_COLORS[RhythmUltimate.CIRCLE_EARLY])


## Which style a monster uses. Extend this map to give a new monster its own
## signature arc; an unmapped monster falls back to the default crescent.
const MONSTER_STYLES: Dictionary = {
	"slime": "goo",
	"bat": "flutter",
	"skeleton": "bone",
	"goblin": "jab",
	"spider": "web",
	"zombie": "cleave",
	"wraith": "phase",
	"golem": "quake",
	"mimic": "snap",
	"dragon_whelp": "flame",
	"blue_dragon": "frost",
	"shaman": "arcane",
	"imp": "ember",
	"goblin_chief": "cleave",
	"magician": "arcane",
}

## Drawing recipe per style. `shape` selects one of the shared primitives in
## VfxLayer.UltimateBurstFx; the rest are palette/spark inputs. Adding a monster
## variation means adding an entry here and pointing MONSTER_STYLES at it.
const STYLES: Dictionary = {
	"crescent": {
		"name": "Crescent", "shape": "crescent",
		"tint": Color(1.0, 0.88, 0.52, 1.0), "spark": "*", "sparks": 7, "rings": 1,
	},
	"goo": {
		"name": "Goo Wave", "shape": "wave",
		"tint": Color(0.58, 0.92, 0.52, 1.0), "spark": "·", "sparks": 9, "rings": 2,
	},
	"flutter": {
		"name": "Flutter Fang", "shape": "fangs",
		"tint": Color(0.78, 0.66, 1.0, 1.0), "spark": "·", "sparks": 8, "rings": 1,
	},
	"bone": {
		"name": "Bone Arc", "shape": "crescent",
		"tint": Color(0.94, 0.92, 0.82, 1.0), "spark": "x", "sparks": 6, "rings": 1,
	},
	"jab": {
		"name": "Quick Jab", "shape": "bolt",
		"tint": Color(1.0, 0.72, 0.34, 1.0), "spark": "+", "sparks": 5, "rings": 0,
	},
	"web": {
		"name": "Web Coil", "shape": "spiral",
		"tint": Color(0.48, 0.9, 0.95, 1.0), "spark": "*", "sparks": 10, "rings": 2,
	},
	"cleave": {
		"name": "Heavy Cleave", "shape": "crescent",
		"tint": Color(0.62, 0.82, 0.48, 1.0), "spark": "x", "sparks": 6, "rings": 1,
	},
	"phase": {
		"name": "Phase Rift", "shape": "spiral",
		"tint": Color(0.82, 0.72, 1.0, 1.0), "spark": "·", "sparks": 9, "rings": 2,
	},
	"quake": {
		"name": "Quake Ring", "shape": "ring",
		"tint": Color(0.86, 0.72, 0.46, 1.0), "spark": "*", "sparks": 11, "rings": 3,
	},
	"snap": {
		"name": "Chest Snap", "shape": "fangs",
		"tint": Color(1.0, 0.82, 0.36, 1.0), "spark": "x", "sparks": 7, "rings": 1,
	},
	"flame": {
		"name": "Dragon Flare", "shape": "wave",
		"tint": Color(1.0, 0.52, 0.28, 1.0), "spark": "*", "sparks": 12, "rings": 2,
	},
	"arcane": {
		"name": "Arcane Pulse", "shape": "ring",
		"tint": Color(0.52, 0.92, 0.78, 1.0), "spark": "+", "sparks": 10, "rings": 2,
	},
	"ember": {
		"name": "Ember Bolt", "shape": "bolt",
		"tint": Color(1.0, 0.46, 0.3, 1.0), "spark": "·", "sparks": 7, "rings": 1,
	},
	"frost": {
		"name": "Frost Breath", "shape": "wave",
		"tint": Color(0.42, 0.72, 1.0, 1.0), "spark": "*", "sparks": 12, "rings": 2,
	},
}

## Band -> how hard the effect reads, the screen-vignette tint, and the hitstop
## length. Perfect alone freezes; a miss draws no arc and no sparks, only the
## muted gray flash. Kept in one table so tuning never touches drawing code.
const BANDS: Dictionary = {
	"perfect": {
		"strength": 1.0, "vignette": Color(1.0, 0.84, 0.32, 1.0),
		"freeze_frames": 2, "sparks": 1.5, "arc": true,
	},
	"good": {
		"strength": 0.7, "vignette": Color(0.96, 0.86, 0.58, 1.0),
		"freeze_frames": 0, "sparks": 1.0, "arc": true,
	},
	"baseline": {
		"strength": 0.45, "vignette": Color(0.86, 0.86, 0.82, 1.0),
		"freeze_frames": 0, "sparks": 0.7, "arc": true,
	},
	"miss": {
		"strength": 0.0, "vignette": Color(0.55, 0.56, 0.6, 1.0),
		"freeze_frames": 0, "sparks": 0.0, "arc": false,
	},
}

const VIGNETTE_BAND_THICKNESS: float = 64.0
const VIGNETTE_ALPHA: float = 0.7
const VIGNETTE_SECONDS: float = 0.42


## Style id for one monster. Unknown/null monsters use the default crescent so
## a room with no living carrier still resolves a sane effect.
static func style_id_for_monster(monster: MonsterState) -> String:
	if monster == null:
		return DEFAULT_STYLE_ID
	var id: String = str(MONSTER_STYLES.get(monster.def_id, ""))
	return id if STYLES.has(id) else DEFAULT_STYLE_ID


## Picks the first living monster in the room (stable slot order) as the ULT
## carrier. The controller captures this when the window charges, so a later
## down does not change the effect mid-resolution.
static func style_id_for_room(room: RoomState) -> String:
	if room == null:
		return DEFAULT_STYLE_ID
	for monster in room.monsters:
		if monster != null and monster.is_alive():
			var id: String = style_id_for_monster(monster)
			if id != DEFAULT_STYLE_ID:
				return id
	return DEFAULT_STYLE_ID


static func style(style_id: String) -> Dictionary:
	var id: String = style_id if STYLES.has(style_id) else DEFAULT_STYLE_ID
	return STYLES[id]


static func band_profile(band: String) -> Dictionary:
	return BANDS[band] if BANDS.has(band) else BANDS["miss"]


## One shared verdict line for the HUD strip and the floating world label. The
## multiplier is the whole ULT versus an ordinary monster attack (fixed base x
## circle x bar), not just the circle roll. Damage is shown separately.
static func verdict_text(band: String, circle_multiplier: float = 1.0) -> String:
	var total: float = RhythmUltimate.total_multiplier(band, circle_multiplier)
	match band:
		RhythmUltimate.BAND_PERFECT:
			return "PERFECT! %.2fx" % total
		RhythmUltimate.BAND_GOOD:
			return "GOOD! %.2fx" % total
		RhythmUltimate.BAND_BASELINE:
			return "HIT %.2fx" % total
		_:
			return "MISS"


## Draw-facing combination of monster style and timing band.
static func resolve(room: RoomState, band: String, style_id: String = "") -> Dictionary:
	var chosen: String = style_id if STYLES.has(style_id) else style_id_for_room(room)
	var recipe: Dictionary = style(chosen)
	var profile: Dictionary = band_profile(band)
	return {
		"style_id": chosen,
		"name": str(recipe["name"]),
		"shape": str(recipe["shape"]),
		"tint": recipe["tint"],
		"spark": str(recipe["spark"]),
		"sparks": int(roundf(float(recipe["sparks"]) * float(profile["sparks"]))),
		"rings": int(recipe["rings"]),
		"strength": float(profile["strength"]),
		"vignette": profile["vignette"],
		"freeze_frames": int(profile["freeze_frames"]),
		"arc": bool(profile["arc"]),
	}


## Pure frames-to-hold lookup, used by the controller's presentation-only
## hitstop. Never changes damage, ticks logged, or the raid's own state.
static func freeze_frames(band: String) -> int:
	return int(band_profile(band)["freeze_frames"])


## Four screen-edge bands that form the vignette frame. Pure so a headless
## check can verify coverage without inspecting Canvas draw calls.
static func vignette_band_rects(screen: Rect2, thickness: float) -> Array[Rect2]:
	var t: float = clampf(thickness, 0.0, minf(screen.size.x, screen.size.y) * 0.5)
	return [
		Rect2(screen.position, Vector2(screen.size.x, t)),
		Rect2(Vector2(screen.position.x, screen.end.y - t), Vector2(screen.size.x, t)),
		Rect2(screen.position, Vector2(t, screen.size.y)),
		Rect2(Vector2(screen.end.x - t, screen.position.y), Vector2(t, screen.size.y)),
	]
