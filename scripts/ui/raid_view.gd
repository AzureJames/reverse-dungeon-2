class_name RaidView
extends Node2D

## Raid overlay: hero tokens and routes, monster combat feedback, the ultimate
## ready signal and timing meter, and the end-of-raid theft marker. Reads
## GameState directly; dungeon_controller advances the sim and requests redraws.
## BuildOverlay owns rooms/corridors, UnitView owns monster tokens.

## Hero tokens sit in a three-column stagger so even L20's seven heroes stay
## three rows. Columns are 44px apart and the rows are anchored above room centre
## so the last row keeps ~20px of clearance from the defender row below; bosses
## stay centred for their full nameplate.
## VFX origins share this offset through hero_world_position(), so numbers, coins,
## and attack arcs start at the token the player actually sees.
const HERO_FORMATION_COLUMNS: int = 3
const HERO_FORMATION_SPACING_X: float = 44.0
const HERO_FORMATION_SPACING_Y: float = 18.0
const HERO_FORMATION_ORIGIN_Y: float = -36.0
## In a corridor the lateral stagger tapers away, but heroes still trail the
## party leader by this much each so they cannot collapse onto one token.
const CORRIDOR_FOLLOW_DISTANCE: float = 25.0
## The stagger holds full spread inside this fraction of the room half-size, so
## small sim offsets (trap dodge, one combat step) never partly collapse the fan
## and then snap when a route leg turns.
const HERO_FORMATION_PLATEAU: float = 0.3
## A trailed token stops this many px short of the room art's trailing wall.
const HERO_ROOM_MARGIN: float = 3.0
const HERO_RADIUS: float = 5.0
const HERO_COLOR: Color = Color(0.88, 0.95, 1.0, 1.0)
const HERO_OUTLINE: Color = Color(0.02, 0.03, 0.05, 0.9)
const DOWNED_COLOR: Color = Color(0.5, 0.5, 0.55, 0.9)
const PATH_COLOR: Color = Color(0.549, 0.851, 1.0, 0.427)
const ROUTE_GLOW_COLOR: Color = Color(0.651, 0.922, 1.0, 0.443)
const ROUTE_GLOW_WIDTH: float = 3.5
const BAIT_GLOW_COLOR: Color = Color(1.0, 0.84, 0.30, 1.0)
const LOOT_COLOR: Color = Color(1.0, 0.82, 0.25, 1.0)
const HP_BACK: Color = Color(0.02, 0.03, 0.05, 0.9)
const HP_GOOD: Color = Color(0.35, 0.9, 0.45, 1.0)
const HP_HURT: Color = Color(0.95, 0.72, 0.2, 1.0)
const HP_LOW: Color = Color(0.95, 0.28, 0.22, 1.0)
## All visible raid/ULT copy follows the shared 12px visible-text floor. Optional
## inline hero names (off by default, bosses keep their nameplate) rise a few
## extra pixels so the larger glyphs still clear the defender HP bars below.
const UI_TEXT := preload("res://scripts/ui/ui_text.gd")
const LABEL_SIZE: int = UI_TEXT.MIN_SIZE
const HERO_LABEL_RISE: float = 4.0
const HP_WIDTH: float = 15.0
const HP_HEIGHT: float = 3.0
## The hero overlay half-height already carries a 2px pad above the tallest art,
## so this offset leaves the bar just a few pixels over the sprite's head.
const HP_OFFSET_Y: float = 4.0

const READY_COLOR: Color = Color(1.0, 0.9, 0.3, 1.0)
const METER_BACK: Color = Color(0.03, 0.04, 0.06, 0.92)
const METER_GOOD: Color = Color(0.95, 0.6, 0.15, 0.9)
const METER_PERFECT: Color = Color(0.25, 0.95, 1.0, 0.95)
## 1-tick "critical" sweet spot at the exact centre (harder than perfect).
const METER_CRITICAL: Color = Color(1.0, 0.35, 0.95, 0.98)
const METER_EDGE: Color = Color(1.0, 1.0, 1.0, 0.9)
const METER_MARKER: Color = Color(1.0, 1.0, 1.0, 1.0)
const METER_WIDTH: float = 96.0
const METER_HEIGHT: float = 10.0
## The bar prompt borrows the circle prompt's font treatment: opaque glyphs with
## the same hard 2px shadow, never the small unshadowed fallback-font caption.
const METER_LABEL_FONT_SIZE: int = 14
const ULT_BUTTON_FONT_SIZE: int = 13
const WEAK_ULT_BUTTON_FONT_SIZE: int = UI_TEXT.MIN_SIZE
const TRAP_HIT_FONT_SIZE: int = UI_TEXT.MIN_SIZE
const THEFT_FONT_SIZE: int = UI_TEXT.MIN_SIZE
const METER_LABEL_COLOR: Color = READY_WHITE
const METER_LABEL_PREVIEW_COLOR: Color = READY_COLOR
## Circle phase ring and the parked preview hold that telegraphs the real bar.
## The ring is a colour-coded track (one hue per multiplier band). Every part of
## it is opaque now — the old translucent fill and labels washed out over the
## tile art — and the better bands still thicken/bulge so the target reads fast.
const CIRCLE_RADIUS: float = 24.0
const CIRCLE_WIDTH: float = 3.5
const CIRCLE_FILL_ALPHA: float = 1.0
const CIRCLE_TRACK_ALPHA: float = 1.0
## Band colours (§10): red first half, yellow next, lime for the strong band,
## **bright green for the peak (x2.5)**, and a maroon sliver on the too-late
## overshoot. Kept as named constants so the pure view checks can assert the
## mapping without rendering a frame. The lime STRONG hue is a flagged read of
## "green is the peak" — it keeps a visible ramp up to the brighter peak green.
const CIRCLE_COLOR_EARLY: Color = UltimateFx.CIRCLE_COLORS[RhythmUltimate.CIRCLE_EARLY]
const CIRCLE_COLOR_STEADY: Color = UltimateFx.CIRCLE_COLORS[RhythmUltimate.CIRCLE_STEADY]
const CIRCLE_COLOR_STRONG: Color = UltimateFx.CIRCLE_COLORS[RhythmUltimate.CIRCLE_STRONG]
const CIRCLE_COLOR_PEAK: Color = UltimateFx.CIRCLE_COLORS[RhythmUltimate.CIRCLE_PEAK]
const CIRCLE_COLOR_LATE: Color = UltimateFx.CIRCLE_COLORS[RhythmUltimate.CIRCLE_LATE]
const CIRCLE_TARGET_WIDTH: float = 12.0
## The bright-green peak band now runs all the way to the sim's 1.0 late
## boundary, so green always means x2.5. The maroon too-late cap is purely
## view-only and starts exactly at 1.0, keeping colour and payout in lockstep.
const CIRCLE_OVERSHOOT_TAIL_PX: float = 5.0
const CIRCLE_OVERSHOOT_TAIL_FRACTION: float = (
	CIRCLE_OVERSHOOT_TAIL_PX / (TAU * CIRCLE_RADIUS)
)
const CIRCLE_LATE_DRAW_END: float = (
	RhythmUltimate.CIRCLE_LATE_START + CIRCLE_OVERSHOOT_TAIL_FRACTION
)
## The parked preview marker: it pulses in place during the hold, then the real
## METER_MARKER takes over for the one sweep.
const PREVIEW_HOLD_COLOR: Color = Color(1.0, 0.9, 0.35, 0.65)
## Opaque backing for the ring track (not a label plate). The bright board art
## and colour ring need a hard font shadow on the glyphs, not a dark rectangle.
const CIRCLE_BACK_COLOR: Color = Color(0.02, 0.03, 0.05, 1.0)
const CIRCLE_TEXT_SHADOW: Color = Color(0.0, 0.0, 0.0, 1.0)
const CIRCLE_TEXT_SHADOW_OFFSET: float = 2.0
## Eight tight samples make a hard 2px font shadow that follows the glyph shapes.
const CIRCLE_TEXT_SHADOW_OFFSETS: Array[Vector2] = [
	Vector2(CIRCLE_TEXT_SHADOW_OFFSET, CIRCLE_TEXT_SHADOW_OFFSET),
	Vector2(-CIRCLE_TEXT_SHADOW_OFFSET, CIRCLE_TEXT_SHADOW_OFFSET),
	Vector2(CIRCLE_TEXT_SHADOW_OFFSET, -CIRCLE_TEXT_SHADOW_OFFSET),
	Vector2(-CIRCLE_TEXT_SHADOW_OFFSET, -CIRCLE_TEXT_SHADOW_OFFSET),
	Vector2(CIRCLE_TEXT_SHADOW_OFFSET, 0.0),
	Vector2(-CIRCLE_TEXT_SHADOW_OFFSET, 0.0),
	Vector2(0.0, CIRCLE_TEXT_SHADOW_OFFSET),
	Vector2(0.0, -CIRCLE_TEXT_SHADOW_OFFSET),
]
const CIRCLE_MARK_UNREACHED: Color = Color(0.35, 0.36, 0.4, 1.0)
## Derived from the sim's canonical boundaries, so the ring cannot disagree with
## what a tap actually pays. The hint itself appears at the first mark.
const CIRCLE_MARKS: Array[float] = [
	RhythmUltimate.CIRCLE_STEADY_START,
	RhythmUltimate.CIRCLE_STRONG_START,
	RhythmUltimate.CIRCLE_PEAK_START,
]
## Start/end fraction of each drawn zone. Green ends exactly where the sim stops
## paying peak; only the maroon cap past 100% is view-only.
const CIRCLE_BAND_SPANS: Dictionary = {
	RhythmUltimate.CIRCLE_EARLY: [0.0, RhythmUltimate.CIRCLE_STEADY_START],
	RhythmUltimate.CIRCLE_STEADY: [
		RhythmUltimate.CIRCLE_STEADY_START, RhythmUltimate.CIRCLE_STRONG_START
	],
	RhythmUltimate.CIRCLE_STRONG: [
		RhythmUltimate.CIRCLE_STRONG_START, RhythmUltimate.CIRCLE_PEAK_START
	],
	RhythmUltimate.CIRCLE_PEAK: [
		RhythmUltimate.CIRCLE_PEAK_START, RhythmUltimate.CIRCLE_LATE_START
	],
	RhythmUltimate.CIRCLE_LATE: [RhythmUltimate.CIRCLE_LATE_START, CIRCLE_LATE_DRAW_END],
}

const BUTTON_FONT = preload("res://MedievalSharp-Regular.ttf")
const BUTTON_WIDTH: float = 54.0
const BUTTON_HEIGHT: float = 20.0
const BUTTON_EDGE: Color = Color(0.04, 0.03, 0.02, 0.98)
const BUTTON_FILL: Color = Color(0.16, 0.12, 0.05, 0.97)
const BUTTON_FILL_DARK: Color = Color(0.07, 0.05, 0.02, 0.97)
const READY_WHITE: Color = Color(1.0, 1.0, 1.0, 1.0)

## Hero hit feedback mirrors the defender tokens through HitFx: a quick white
## flash and a short scale punch, driven by hero_damaged signals only.

## Target bracket + boss entrance. All driven by RaidFx time math and read-only
## hero state; neither touches combat, targeting, spawning, or phase rules.
const RETICLE_COLOR: Color = Color(1.0, 0.42, 0.30, 0.95)
## ULT targeting uses the same bracket shape in warm yellow so it never reads as
## the red melee-target reticle.
const ULT_RETICLE_COLOR: Color = Color(1.0, 0.92, 0.18, 0.98)
const RETICLE_RADIUS: float = 6.0
const ULT_RETICLE_RADIUS: float = 6.0
const BOSS_AURA_COLOR: Color = Color(0.96, 0.2, 0.16, 1.0)
const BOSS_AURA_RADIUS: float = 16.0
const BOSS_NAME_COLOR: Color = Color(1.0, 0.86, 0.5, 1.0)
const BOSS_NAME_SIZE: int = UI_TEXT.MIN_SIZE
## Presentation-only boss framing: a subtle warm tint and a soft ground shadow.
## The tint is applied before hit flash so damage flashes still read white.
const BOSS_TINT: Color = Color(1.0, 0.86, 0.82)
const BOSS_SHADOW_COLOR: Color = Color(0.05, 0.02, 0.02, 0.28)

## Hero routes are useful for debugging but noisy in play. Kept as a view-only
## toggle so the pathing sim and VFX anchors never depend on the overlay.
@export var hero_routes_visible: bool = false
## Non-boss hero name labels are noise over the board and are hidden by default;
## bosses keep their slammed nameplate. Also view-only, never read by the sim.
@export var hero_names_visible: bool = false

var _hero_hits: Dictionary = {}
var _raid_time: float = 0.0
var _boss_entries: Dictionary = {}
var _elite_ids: Dictionary = {}
var _unit_view: UnitView = null
## Per-hero clip tracking: attack/death store a raid-clock start; the walk clip
## is derived from the hero's read-only movement state each frame.
var _hero_attack_start: Dictionary = {}
var _hero_death_start: Dictionary = {}


func _ready() -> void:
	BoardFont.oversample_default_sans()
	set_process(true)
	# Registered hero sheets are atlas art drawn down onto the hero row.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var bus = get_node_or_null("/root/EventBus")
	if bus != null:
		bus.hero_damaged.connect(_on_hero_damaged)
		bus.hero_downed.connect(_on_hero_downed)
		bus.hero_attacked.connect(_on_hero_attacked)
		bus.wave_spawned.connect(_on_wave_spawned)
	# UnitView is the sibling that owns defender token positions; the reticle
	# reads it, never the sim. It may be absent in a bare headless view test.
	_unit_view = get_node_or_null("../UnitView") as UnitView


func _process(delta: float) -> void:
	var animating: bool = false
	# Raid clock drives the boss aura pulse and entrance slam. Reset on each wave
	# so a new boss entry always starts its animation at zero.
	if GameState.phase == GameState.Phase.RAID:
		_raid_time += maxf(delta, 0.0)
		# Living routes pulse every frame, so a live raid always redraws. Boss and
		# elite cues still use the same clock but no longer gate animation.
		animating = GameState.raid != null
	if HitFx.decay_hits(_hero_hits, delta):
		animating = true
	if animating:
		queue_redraw()


func _on_hero_damaged(hero_id: int, _room_id: int, _damage: int, _source: String) -> void:
	_hero_hits[hero_id] = HitFx.new_hit()
	queue_redraw()


func _on_hero_downed(hero_id: int, _room_id: int) -> void:
	_hero_death_start[hero_id] = _raid_time
	queue_redraw()


func _on_hero_attacked(hero_id: int, _room_id: int, _def_id: String, _is_boss: bool) -> void:
	_hero_attack_start[hero_id] = _raid_time
	queue_redraw()


## GameState emits this once the RAID phase is armed. Track every boss present
## at spawn so the entrance flourish can be drawn from read-only hero state.
func _on_wave_spawned(_count: int) -> void:
	if GameState.phase != GameState.Phase.RAID:
		return
	_raid_time = 0.0
	_boss_entries.clear()
	_elite_ids.clear()
	_hero_attack_start.clear()
	_hero_death_start.clear()
	var raid: RaidSim = GameState.raid
	if raid == null:
		return
	for hero in raid.heroes:
		if hero == null:
			continue
		if hero.is_boss:
			_boss_entries[hero.id] = 0.0
		if hero.elite:
			_elite_ids[hero.id] = true
	queue_redraw()


## Read-only hooks for headless checks: a boss entry is present only after the
## wave signal, and the clock restarts for every raid.
func boss_entry_count() -> int:
	return _boss_entries.size()


func elite_count() -> int:
	return _elite_ids.size()


func raid_clock() -> float:
	return _raid_time


func _draw() -> void:
	if GameState.phase != GameState.Phase.RAID and GameState.phase != GameState.Phase.RESULTS:
		return
	var raid: RaidSim = GameState.raid
	if raid == null:
		return
	# Draw downed heroes first so living heroes/HP bars stay readable on top.
	# Sort by Y within each pass so lower bodies render over higher ones.
	var downed: Array[Dictionary] = []
	for hero in raid.heroes:
		if hero == null or hero.state != HeroState.State.DOWNED:
			continue
		var visual_position: Vector2 = hero_world_position(hero)
		downed.append({"hero": hero, "pos": visual_position, "y": visual_position.y, "id": hero.id})
	downed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("y", 0.0)), float(b.get("y", 0.0))):
			return float(a.get("y", 0.0)) < float(b.get("y", 0.0))
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	for item in downed:
		var hero: HeroState = item["hero"]
		var hit: Dictionary = _hero_hits.get(hero.id, {})
		_draw_downed_hero(item["pos"], HitFx.scale(hit) * _hero_display_scale(hero), hero)

	var living: Array[Dictionary] = []
	for hero in raid.heroes:
		if hero == null or hero.state == HeroState.State.EXIT or hero.state == HeroState.State.DOWNED:
			continue
		var visual_position: Vector2 = hero_world_position(hero)
		living.append({"hero": hero, "pos": visual_position, "y": visual_position.y, "id": hero.id})
	living.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("y", 0.0)), float(b.get("y", 0.0))):
			return float(a.get("y", 0.0)) < float(b.get("y", 0.0))
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	if hero_routes_visible:
		for item in living:
			var hero: HeroState = item["hero"]
			_draw_route(hero, item["pos"])
	for item in living:
		var hero: HeroState = item["hero"]
		var visual_position: Vector2 = item["pos"]
		var hit: Dictionary = _hero_hits.get(hero.id, {})
		_draw_hero(hero, visual_position, hit, false)
	for item in living:
		var hero: HeroState = item["hero"]
		_draw_hp_bar(item["pos"], hero, _hero_half_extents(hero, HitFx.scale(_hero_hits.get(hero.id, {})) * _hero_display_scale(hero)).y)
	_draw_target_reticle(raid)
	_draw_ultimate_target_reticle(raid)
	_draw_boss_entries(raid)
	_draw_traps(raid)
	_draw_ultimate(raid)
	if GameState.phase == GameState.Phase.RESULTS:
		_draw_theft_marker()


## How much of the lateral hero stagger a drawn token keeps at this sim position.
## Near a room centre it is 1 (full spacing); the inner [constant
## HERO_FORMATION_PLATEAU] band keeps 1 so tiny offsets do not nibble at the fan.
## It tapers to 0 at the room edge and stays 0 in the narrow corridor gaps, where
## the single-file follow spacing takes over instead. View-only; the sim never
## reads it.
static func hero_formation_weight(point: Vector2, graph: DungeonGraph) -> float:
	if graph == null:
		return 1.0
	var closest: float = 999999.0
	for room_id in graph.room_ids():
		var rect: Rect2 = graph.room_rect_px(room_id)
		if rect.size == Vector2.ZERO:
			continue
		var center: Vector2 = rect.get_center()
		var half: Vector2 = rect.size * 0.5
		var dx: float = absf(point.x - center.x) / maxf(half.x, 1.0)
		var dy: float = absf(point.y - center.y) / maxf(half.y, 1.0)
		closest = minf(closest, maxf(dx, dy))
	if closest > 1000.0:
		return 1.0
	var taper: float = maxf(1.0 - HERO_FORMATION_PLATEAU, 0.01)
	return clampf((1.0 - closest) / taper, 0.0, 1.0)


## Stable view-only slot for a hero index. Three columns keep the largest party
## to three rows, so heroes never spill into the defender row below.
static func hero_formation_offset(index: int) -> Vector2:
	var safe_index: int = maxi(0, index)
	var column: int = safe_index % HERO_FORMATION_COLUMNS
	var row: int = floori(float(safe_index) / float(HERO_FORMATION_COLUMNS))
	var middle: float = float(HERO_FORMATION_COLUMNS - 1) * 0.5
	return Vector2(
		(float(column) - middle) * HERO_FORMATION_SPACING_X,
		HERO_FORMATION_ORIGIN_Y + float(row) * HERO_FORMATION_SPACING_Y
	)


## Direction this hero is travelling on its current route leg, toward the next
## room centre. Zero when there is no next room, so a hero looting the Hoard or
## waiting in a room never picks up a corridor trail.
static func travel_direction(hero: HeroState, graph: DungeonGraph) -> Vector2:
	if hero == null or graph == null:
		return Vector2.ZERO
	var next_index: int = hero.route_index + 1
	if next_index < 0 or next_index >= hero.route.size():
		return Vector2.ZERO
	var delta: Vector2 = graph.room_center_px(hero.route[next_index]) - hero.position_px
	if delta.length_squared() <= 0.0001:
		return Vector2.ZERO
	return delta.normalized()


## Single-file corridor spacing: the leader (rank 0) stays on the sim point and
## each later rank trails CORRIDOR_FOLLOW_DISTANCE px further back along the
## travel direction. The view blends this in as the lateral stagger tapers out.
static func corridor_follow_offset(index: int, direction: Vector2) -> Vector2:
	if index <= 0 or direction == Vector2.ZERO:
		return Vector2.ZERO
	return -direction * (CORRIDOR_FOLLOW_DISTANCE * float(index))


## Distance from `point` along `direction` to where the ray leaves `rect`.
## The origin may sit outside the rect (a hero in a corridor gap trails back
## through the room it came from); the result is the entry-to-exit travel, or 0
## when the ray never crosses the rect ahead. This is the view-only bound that
## stops a trailed follower from being flung past a room wall.
static func ray_rect_exit_distance(
	point: Vector2, direction: Vector2, rect: Rect2
) -> float:
	if (
		direction.length_squared() <= 0.00001
		or rect.size.x <= 0.0 or rect.size.y <= 0.0
	):
		return 0.0
	var d: Vector2 = direction.normalized()
	var enter: float = -INF
	var exit_t: float = INF
	if absf(d.x) > 0.00001:
		var tx1: float = (rect.position.x - point.x) / d.x
		var tx2: float = (rect.end.x - point.x) / d.x
		enter = maxf(enter, minf(tx1, tx2))
		exit_t = minf(exit_t, maxf(tx1, tx2))
	elif point.x < rect.position.x or point.x > rect.end.x:
		return 0.0
	if absf(d.y) > 0.00001:
		var ty1: float = (rect.position.y - point.y) / d.y
		var ty2: float = (rect.end.y - point.y) / d.y
		enter = maxf(enter, minf(ty1, ty2))
		exit_t = minf(exit_t, maxf(ty1, ty2))
	elif point.y < rect.position.y or point.y > rect.end.y:
		return 0.0
	if exit_t <= 0.0 or enter > exit_t:
		return 0.0
	return exit_t


## Authoritative world-space anchor for a drawn hero. Views and VFX callers both
## use this, so floating numbers, coins, and attack arcs never drift off-token.
## Bosses stay on the raw sim point so their wide nameplate remains in-room;
## ordinary heroes fill non-boss slots in party order — that same rank makes the
## corridor leader deterministic, with followers 25px apart behind it. The
## single-file trail is then trimmed to the room art it crosses, so a deep
## follower never slides through a wall ahead of its sim point.
func hero_world_position(hero: HeroState) -> Vector2:
	if hero == null:
		return Vector2.ZERO
	if hero.is_boss:
		return hero.position_px
	var index: int = 0
	var raid: RaidSim = GameState.raid
	if raid != null:
		for other in raid.heroes:
			if (
				other != null and other.id < hero.id
				and not (other as HeroState).is_boss
			):
				index += 1
	else:
		index = maxi(0, hero.id - 1)
	var graph: DungeonGraph = GameState.graph
	var spread: float = hero_formation_weight(hero.position_px, graph)
	var formation: Vector2 = hero_formation_offset(index) * spread
	var follow: Vector2 = corridor_follow_offset(
		index, travel_direction(hero, graph)
	) * (1.0 - spread)
	if graph != null and follow != Vector2.ZERO:
		# The stagger alone already fits inside a room (the plateau guarantees
		# it); it is the single-file trail that can be flung through a wall. Bound
		# the trail against the room the hero came from: the ray may start in a
		# corridor gap and cross that room, but it stops [constant
		# HERO_ROOM_MARGIN] px short of the far wall. This is continuous across
		# the doorway, so entering a room never snaps the follower forward.
		var source_rect: Rect2 = graph.room_rect_px(hero.room_id)
		if source_rect.size.x > 0.0 and source_rect.size.y > 0.0:
			var allowance: float = maxf(
				0.0,
				ray_rect_exit_distance(hero.position_px, follow, source_rect)
				- HERO_ROOM_MARGIN
			)
			if follow.length() > allowance:
				follow = (
					follow.normalized() * allowance
					if allowance > 0.0 else Vector2.ZERO
				)
	if graph != null and formation != Vector2.ZERO:
		# Trim the last pixel of stagger at a wall too. The plateau already keeps
		# the fan in-room, so this is normally a no-op and only matters for the
		# tallest row in the biggest party.
		for room_id in graph.room_ids():
			var rect: Rect2 = graph.room_rect_px(room_id)
			if not rect.has_point(hero.position_px):
				continue
			var allowance: float = maxf(
				0.0,
				ray_rect_exit_distance(hero.position_px, formation, rect)
				- HERO_ROOM_MARGIN
			)
			if formation.length() > allowance:
				formation = (
					formation.normalized() * allowance
					if allowance > 0.0 else Vector2.ZERO
				)
			break
	if graph != null:
		# The trail and stagger are each bounded, but their sum can still cross a
		# near wall by a pixel when the hero is settled in its own room. Trim the
		# whole vector there; in transit the room id still names the last room, so
		# the total is left to the component bounds above.
		var own_rect: Rect2 = graph.room_rect_px(hero.room_id)
		if own_rect.has_point(hero.position_px):
			var delta: Vector2 = formation + follow
			var allowance: float = maxf(
				0.0,
				ray_rect_exit_distance(hero.position_px, delta, own_rect)
				- HERO_ROOM_MARGIN
			)
			if delta.length() > allowance:
				var trimmed: Vector2 = (
					delta.normalized() * allowance
					if allowance > 0.0 else Vector2.ZERO
				)
				formation = Vector2.ZERO
				follow = trimmed
	return hero.position_px + formation + follow


## Id-based form used by controller VFX handlers after the raid has cleared.
func hero_world_position_for_id(hero_id: int, fallback_room: int) -> Vector2:
	var raid: RaidSim = GameState.raid
	if raid != null:
		for hero in raid.heroes:
			if hero != null and hero.id == hero_id:
				return hero_world_position(hero)
	if fallback_room >= 0 and GameState.graph != null:
		return GameState.graph.room_center_px(fallback_room)
	return Vector2.ZERO


## Read-only hit test for the RAID console line. It uses the same drawn anchors
## as the draw pass, so the pointer covers the body that is actually on screen.
## Downed bodies stay hoverable (their final statline still reads); heroes that
## already teleported out do not.
func hero_at_position(position: Vector2) -> HeroState:
	if GameState.phase != GameState.Phase.RAID:
		return null
	var raid: RaidSim = GameState.raid
	if raid == null:
		return null
	var best: HeroState = null
	var best_distance: float = 0.0
	for hero in raid.heroes:
		if hero == null or hero.state == HeroState.State.EXIT:
			continue
		var distance: float = hero_world_position(hero).distance_to(position)
		if distance > _hero_hover_radius(hero):
			continue
		if best == null or distance < best_distance:
			best = hero
			best_distance = distance
	return best


## Generous pointer radius: the geometric token, or the sprite's half extents so
## the tall LPC frames stay hoverable around their whole body.
func _hero_hover_radius(hero: HeroState) -> float:
	var half: Vector2 = _hero_half_extents(hero, _hero_display_scale(hero))
	return maxf(maxf(half.x, half.y) + 2.0, HERO_RADIUS + 4.0)


func _draw_route(hero: HeroState, start: Vector2) -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	var points := PackedVector2Array()
	points.append(start)
	var room_ids: Array[int] = []
	for index in range(hero.route_index + 1, hero.route.size()):
		var room_id: int = hero.route[index]
		room_ids.append(room_id)
		points.append(graph.room_center_px(room_id))
	if points.size() <= 1:
		return
	draw_polyline(points, PATH_COLOR, 2.0, true)
	# The living route breathes on the view clock; the hero id offsets its phase
	# so several heroes never flash in lockstep.
	var glow: Color = ROUTE_GLOW_COLOR
	glow.a = RaidFx.route_pulse_alpha(_raid_time, hero.id)
	draw_polyline(points, glow, ROUTE_GLOW_WIDTH, true)
	# A segment entering a room with a living, settled baited guard shimmers gold.
	# The bait flag is read only; routing and item rules stay in the sim.
	for index in room_ids.size():
		var room_id: int = room_ids[index]
		if not _room_has_baited_defender(room_id):
			continue
		var bait: Color = BAIT_GLOW_COLOR
		bait.a = RaidFx.bait_shimmer_alpha(_raid_time, hero.id * 31 + room_id)
		draw_line(points[index], points[index + 1], bait, ROUTE_GLOW_WIDTH, true)


## Read-only bait check shared by every drawn route segment. An innate Mimic
## lure or an item-baited guard only matters while alive and settled, matching
## MonsterState.is_baited()'s contract.
func _room_has_baited_defender(room_id: int) -> bool:
	if GameState.graph == null:
		return false
	var room: RoomState = GameState.graph.get_room(room_id)
	if room == null:
		return false
	for monster in room.monsters:
		if (
			monster != null and monster.is_alive()
			and not monster.is_roaming() and monster.is_baited()
		):
			return true
	return false


func _hero_display_scale(hero: HeroState) -> float:
	return 1.18 if hero != null and hero.is_boss else 1.0


## Soft ground shadow under bosses so they read heavier without new sprites.
func _draw_boss_shadow(position: Vector2, half: Vector2) -> void:
	var shadow_w: float = maxf(7.0, half.x * 0.95)
	var shadow_h: float = maxf(3.0, half.y * 0.32)
	var center: Vector2 = position + Vector2(0.0, half.y * 0.72)
	var points: PackedVector2Array = PackedVector2Array()
	for i in 12:
		var angle: float = TAU * float(i) / 12.0
		points.append(center + Vector2(cos(angle) * shadow_w, sin(angle) * shadow_h))
	draw_colored_polygon(points, BOSS_SHADOW_COLOR)


func _draw_hero(hero: HeroState, position: Vector2, hit: Dictionary = {}, draw_hp_bar: bool = true) -> void:
	var scale: float = HitFx.scale(hit) * _hero_display_scale(hero)
	var flash: float = HitFx.flash_alpha(hit)
	var r: float = HERO_RADIUS * scale
	var half: Vector2 = _hero_half_extents(hero, scale)
	var clip: String = _hero_clip(hero)
	var is_boss: bool = hero != null and hero.is_boss
	if is_boss:
		_draw_boss_shadow(position, half)
	var sprite_texture: Texture2D = HeroArt.clip_texture_for(hero.def_id, clip)
	if sprite_texture != null:
		_draw_hero_sprite(position, hero, sprite_texture, scale, flash, clip)
	else:
		var base: Color = BOSS_TINT if is_boss else HERO_COLOR
		var color: Color = base.lerp(Color.WHITE, flash)
		draw_circle(position, r + 1.5, HERO_OUTLINE)
		draw_circle(position, r, color)
	# Elites (L16–19) wear a thin gold rim with one slow ember. Both are drawn
	# from RaidFx time math over read-only hero state; combat never reads it.
	if hero.elite:
		draw_arc(position, half.y + 2.0, 0.0, TAU, 24, RaidFx.ELITE_RIM_COLOR, 1.6, true)
		var ember_alpha: float = RaidFx.elite_ember_alpha(_raid_time)
		if ember_alpha > 0.0:
			var ember_base: Color = RaidFx.ELITE_EMBER_COLOR
			draw_circle(
				position + RaidFx.elite_ember_offset(_raid_time, hero.id),
				1.6, Color(ember_base.r, ember_base.g, ember_base.b, ember_alpha)
			)
	# Bosses get the dedicated slammed nameplate below. Every other hero's small
	# inline name is hidden by default (noisy over the board); bosses always read.
	if _show_hero_name(hero):
		draw_string(
			ThemeDB.fallback_font,
			position + Vector2(half.x + 4.0, -half.y - HERO_LABEL_RISE),
			hero.display_name,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			LABEL_SIZE,
			Color(1.0, 1.0, 1.0, 0.9)
		)
	if draw_hp_bar:
		_draw_hp_bar(position, hero, half.y)


## Non-boss inline names are opt-in; bosses always keep their nameplate.
func _show_hero_name(hero: HeroState) -> bool:
	return hero != null and hero_names_visible and not hero.is_boss


## Overlay anchor around a hero: the geometric token, or half the registered
## sprite size (plus its offset and a 2px gap) so labels, HP bars, and elite rims
## clear the tallest art instead of painting over its head.
func _hero_half_extents(hero: HeroState, scale: float) -> Vector2:
	var half: Vector2 = Vector2(HERO_RADIUS, HERO_RADIUS) * scale
	if hero == null or not HeroArt.has_art(hero.def_id):
		return half
	var art_size: Vector2 = HeroArt.draw_size_for(hero.def_id) * scale
	var art_offset: Vector2 = HeroArt.draw_offset_for(hero.def_id)
	half.x = maxf(half.x, art_size.x * 0.5)
	half.y = maxf(half.y, art_size.y * 0.5 - art_offset.y + 2.0)
	return half


## Draws one registered atlas frame on the existing hero anchor. The clip picks
## the sheet/frame/age; the name, elite rim, HP bar, boss nameplate, and VFX
## anchors keep their old geometry.
func _draw_hero_sprite(
	position: Vector2,
	hero: HeroState,
	texture: Texture2D,
	scale: float,
	flash: float,
	clip: String = "idle"
) -> void:
	var time: float = _hero_clip_time(hero, clip)
	var phase: int = 0
	if HeroArt.clip_loops(hero.def_id, clip):
		phase = hero.id
	var frame: int = HeroArt.clip_frame_index(hero.def_id, clip, time, phase)
	var region: Rect2 = HeroArt.clip_region_for(hero.def_id, clip, frame)
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		return
	var size: Vector2 = HeroArt.clip_draw_size_for(hero.def_id, clip) * scale
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var center: Vector2 = position + HeroArt.clip_draw_offset_for(hero.def_id, clip)
	var base: Color = BOSS_TINT if hero != null and hero.is_boss else HERO_COLOR
	var tint: Color = base.lerp(Color.WHITE, clampf(flash, 0.0, 1.0))
	draw_texture_rect_region(texture, Rect2(center - size * 0.5, size), region, tint)


## The state clip RaidView draws for this hero. Downed beats attacking beats
## walking; absent clips fall back to idle so a hero row needs only the states
## it has art for.
func _hero_clip(hero: HeroState) -> String:
	if hero == null:
		return "idle"
	if hero.state == HeroState.State.DOWNED and HeroArt.has_clip(hero.def_id, "death"):
		return "death"
	if HeroArt.has_clip(hero.def_id, "attack"):
		var attack_start: Variant = _hero_attack_start.get(hero.id, null)
		if attack_start is float or attack_start is int:
			if (
				_raid_time - float(attack_start)
				< HeroArt.clip_duration_s(hero.def_id, "attack")
			):
				return "attack"
	if HeroArt.has_clip(hero.def_id, "walk") and _hero_is_moving(hero):
		return "walk"
	return "idle"


## The sim's own movement states are the walk cue; walking through a corridor and
## backtracking for the key both count. FIGHT/LOOT/SPAWN stand still.
static func _hero_is_moving(hero: HeroState) -> bool:
	return (
		hero.state == HeroState.State.ADVANCE
		or hero.state == HeroState.State.FLEE
		or hero.state == HeroState.State.FETCH_KEY
	)


func _hero_clip_time(hero: HeroState, clip: String) -> float:
	if clip == "attack":
		var start: Variant = _hero_attack_start.get(hero.id, _raid_time)
		return maxf(0.0, _raid_time - float(start))
	if clip == "death":
		var start: Variant = _hero_death_start.get(hero.id, _raid_time)
		return maxf(0.0, _raid_time - float(start))
	return _raid_time


func _draw_hp_bar(position: Vector2, hero: HeroState, radius: float = HERO_RADIUS) -> void:
	if hero.max_hp <= 0:
		return
	var ratio: float = clampf(float(hero.hp) / float(hero.max_hp), 0.0, 1.0)
	var top_left := position + Vector2(-HP_WIDTH * 0.5, -radius - HP_OFFSET_Y)
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH, HP_HEIGHT)), HP_BACK, true)
	if ratio <= 0.0:
		return
	var fill_color: Color = HP_GOOD
	if ratio <= 0.3:
		fill_color = HP_LOW
	elif ratio <= 0.6:
		fill_color = HP_HURT
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH * ratio, HP_HEIGHT)), fill_color, true)


func _draw_downed_hero(
	position: Vector2, scale: float = 1.0, hero: HeroState = null
) -> void:
	if hero != null and HeroArt.has_clip(hero.def_id, "death"):
		_draw_hero_sprite(
			position, hero, HeroArt.clip_texture_for(hero.def_id, "death"),
			scale, 0.0, "death"
		)
		return
	var d: float = 4.0 * scale
	draw_line(position + Vector2(-d, -d), position + Vector2(d, d), DOWNED_COLOR, 2.0)
	draw_line(position + Vector2(d, -d), position + Vector2(-d, d), DOWNED_COLOR, 2.0)


## Red corner brackets around whatever defender a fighting hero is hitting.
## The anchor comes from UnitView's token layout and the shape from RaidFx; the
## sim's target fields are only read, never written.
func _draw_target_reticle(raid: RaidSim) -> void:
	if _unit_view == null:
		return
	for hero in raid.heroes:
		var fighting: bool = hero != null and hero.state == HeroState.State.FIGHT
		var ranged_shot: bool = (
			hero != null and hero.ranged and hero.is_active()
			and hero.state != HeroState.State.FIGHT
		)
		if not fighting and not ranged_shot:
			continue
		if hero.target_kind == HeroState.TargetKind.NONE or hero.target_unit_id <= 0:
			continue
		var kind: String = UnitView.target_kind_string(hero.target_kind)
		var point: Vector2 = _unit_view.defender_position(hero.target_unit_id, kind)
		if point == Vector2.ZERO:
			continue
		_draw_reticle(point, RETICLE_RADIUS, RETICLE_COLOR)


## Yellow corner brackets around the hero an active or charged ultimate would
## damage. Only the ULT's read-only target is read; the sim never sees this.
func _draw_ultimate_target_reticle(raid: RaidSim) -> void:
	if raid == null or raid.ultimate == null:
		return
	if GameState.phase != GameState.Phase.RAID:
		return
	var rooms: Array[int] = raid.ultimate.ready_rooms()
	var active_room: int = raid.ultimate.active_room()
	if active_room >= 0 and not rooms.has(active_room):
		rooms.append(active_room)
	for room_id in rooms:
		var hero: HeroState = raid.ultimate_target_for_room(room_id)
		if hero == null:
			continue
		_draw_reticle(hero_world_position(hero), ULT_RETICLE_RADIUS, ULT_RETICLE_COLOR)


## Shared bracket shape: four L-shaped corner pairs from [RaidFx].
func _draw_reticle(point: Vector2, radius: float, color: Color) -> void:
	var corners: Array[Vector2] = RaidFx.reticle_corners(point, radius)
	for index in range(0, corners.size(), 4):
		draw_line(corners[index], corners[index + 1], color, 1.6, true)
		draw_line(corners[index + 2], corners[index + 3], color, 1.6, true)


## Bosses enter under a pulsing red aura and a nameplate that slams down to
## full size. Both use RaidFx envelopes, so the flourish is pure presentation.
func _draw_boss_entries(raid: RaidSim) -> void:
	if GameState.phase != GameState.Phase.RAID:
		return
	for hero in raid.heroes:
		if hero == null or not hero.is_boss or not _boss_entries.has(hero.id):
			continue
		if not hero.is_active():
			_boss_entries.erase(hero.id)
			continue
		var elapsed: float = maxf(0.0, _raid_time - float(_boss_entries[hero.id]))
		var position: Vector2 = hero_world_position(hero)
		var aura_radius: float = BOSS_AURA_RADIUS * _hero_display_scale(hero)
		var aura: Color = BOSS_AURA_COLOR
		aura.a = RaidFx.boss_aura_alpha(_raid_time)
		draw_arc(position, aura_radius, 0.0, TAU, 28, aura, 2.4, true)
		var fill: Color = BOSS_AURA_COLOR
		fill.a = aura.a * 0.16
		draw_circle(position, aura_radius - 2.0, fill)
		var plate: Color = BOSS_NAME_COLOR
		plate.a = RaidFx.boss_nameplate_alpha(elapsed)
		if plate.a <= 0.0:
			continue
		var text: String = "%s" % hero.display_name
		var size: int = UI_TEXT.clamp_size(
			int(round(float(BOSS_NAME_SIZE) * RaidFx.boss_nameplate_scale(elapsed)))
		)
		var width: float = BUTTON_FONT.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, size
		).x
		var label_pos := Vector2(
			position.x - width * 0.5, position.y - aura_radius - 12.0
		)
		var shadow: Color = Color(0.05, 0.01, 0.01, plate.a)
		draw_string_outline(
			BUTTON_FONT, label_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			size, 3, shadow
		)
		draw_string(
			BUTTON_FONT, label_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, plate
		)


## Active vents tint their whole room (gas gets a thicker fog), and the last
## trap hit floats above the room for a moment.
func _draw_traps(raid: RaidSim) -> void:
	if raid.traps == null or GameState.graph == null:
		return
	for room_id in raid.traps.active_room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room == null or room.trap == null:
			continue
		var fog: bool = room.trap.def.fog
		var rect: Rect2 = GameState.graph.room_rect_px(room_id).grow(-1.0)
		draw_rect(rect, Color(0.55, 0.80, 0.35, 0.22) if fog else Color(0.6, 0.72, 0.58, 0.14), true)
		if fog:
			draw_rect(rect, Color(0.7, 0.9, 0.5, 0.45), false, 1.0)
	var event: Dictionary = raid.traps.last_event
	if event.get("type", "") != "hit":
		return
	var event_tick: int = int(event.get("tick", -1))
	if event_tick < 0 or raid.tick - event_tick > 45:
		return
	var trap_id: String = str(event.get("trap_id", ""))
	var damage: int = int(event.get("damage", 0))
	var position: Vector2 = GameState.graph.room_center_px(int(event.get("room_id", -1)))
	draw_string(
		ThemeDB.fallback_font,
		position + Vector2(-28.0, -48.0),
		"%s -%d" % [trap_id.replace("_", " ").to_upper(), damage],
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		TRAP_HIT_FONT_SIZE,
		Color(0.95, 0.4, 0.3, 1.0)
	)


## World-space x of the monster that owns a charged room's ultimate. The token
## row from UnitView is the authoritative x, so the box hangs over the body the
## player is actually watching fire; a missing carrier or a bare headless view
## falls back to the room-centre x. Presentation-only; the sim never reads it.
func _ult_carrier_x(room_id: int) -> float:
	if room_id < 0 or GameState.graph == null:
		return NAN
	if GameState.raid != null and GameState.raid.ultimate != null:
		var info: Dictionary = GameState.raid.ultimate.room_info(room_id)
		var monster: MonsterState = info.get("monster", null) as MonsterState
		if monster != null and _unit_view != null:
			var token: Vector2 = _unit_view.defender_position(monster.instance_id, "monster")
			if token != Vector2.ZERO:
				return token.x
	return GameState.graph.room_center_px(room_id).x


## ULT minigame anchor. The y stays the visible viewport centre; the x sits over
## the monster that owns the active room's ultimate, so the ring/bar do not hide
## the carrier in the middle of the screen. It is recomputed on every redraw, so
## the RAID camera pan/shake never leaves it behind. The VFX result stamps share
## this x through [method VfxLayer.center_local]. Presentation-only.
func ult_center_local(room_id: int = -1) -> Vector2:
	return VfxLayer.center_local(self, _ult_carrier_x(room_id))


func _draw_ultimate(raid: RaidSim) -> void:
	if raid.ultimate == null:
		return
	if GameState.phase == GameState.Phase.RAID:
		for room_id in raid.ultimate.ready_rooms():
			_draw_ready_signal(room_id, raid.tick, raid.ultimate.uses_circle(room_id))
		var active_room: int = raid.ultimate.active_room()
		if active_room >= 0:
			if raid.ultimate.is_circling():
				_draw_circle(active_room, raid.ultimate, raid.tick)
			else:
				_draw_timing_meter(active_room, raid.ultimate, raid.tick)


func _draw_ready_signal(room_id: int, now: int, has_circle: bool = true) -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	var rect: Rect2 = graph.room_rect_px(room_id)
	# Pulse between the dungeon's gold and white so a charged room is unmissable.
	var flash: float = 0.5 + 0.5 * sin(float(now) * 0.45)
	var pulse_color: Color = READY_COLOR.lerp(READY_WHITE, flash)
	var room_edge := Color(pulse_color.r, pulse_color.g, pulse_color.b, 0.30 + 0.50 * flash)
	draw_rect(rect.grow(-2.0), room_edge, false, 2.0)
	_draw_ultimate_button(rect, pulse_color, flash, has_circle)


## Beveled, textured button that reads as the ultimate affordance. The room
## click/Space handler stays unchanged; this is the visual for that affordance.
func _draw_ultimate_button(
	room_rect: Rect2, glow: Color, flash: float, has_circle: bool = true
) -> void:
	var button := Rect2(
		Vector2(
			room_rect.get_center().x - BUTTON_WIDTH * 0.5,
			room_rect.end.y - BUTTON_HEIGHT + 11.0
		),
		Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	)
	_draw_button_face(button, glow, flash)
	_draw_button_bevel(button, glow, flash)
	_draw_button_label(button, glow, has_circle)


func _draw_button_face(button: Rect2, glow: Color, flash: float) -> void:
	# Outer pulse halo.
	draw_rect(
		button.grow(1.0 + 2.0 * flash),
		Color(glow.r, glow.g, glow.b, 0.18 + 0.38 * flash),
		false,
		2.0
	)
	# Drop shadow and recessed face.
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size),
		Color(0.0, 0.0, 0.0, 0.60),
		true
	)
	draw_rect(button, BUTTON_FILL_DARK, true)
	var top_half := Rect2(
		button.position + Vector2(2.0, 2.0),
		Vector2(button.size.x - 4.0, button.size.y * 0.5 - 2.0)
	)
	draw_rect(top_half, BUTTON_FILL, true)
	# The face itself pulses gold -> white so the whole button reads as charged.
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size - Vector2(4.0, 4.0)),
		Color(glow.r, glow.g, glow.b, 0.14 + 0.36 * flash),
		true
	)
	# Faint horizontal grain gives the flat rect a forged texture.
	for index in 3:
		var line_y: float = button.position.y + button.size.y * (0.34 + 0.18 * float(index))
		draw_line(
			Vector2(button.position.x + 4.0, line_y),
			Vector2(button.end.x - 4.0, line_y),
			Color(1.0, 0.9, 0.6, 0.07),
			1.0
		)


func _draw_button_bevel(button: Rect2, glow: Color, flash: float) -> void:
	# Dark frame, lit top/left, shaded bottom/right.
	draw_rect(button, BUTTON_EDGE, false, 1.0)
	var highlight := Color(glow.r, glow.g, glow.b, 0.45 + 0.45 * flash)
	var top_left: Vector2 = button.position + Vector2(1.0, 1.0)
	var top_right: Vector2 = Vector2(button.end.x - 1.0, button.position.y + 1.0)
	var bottom_left: Vector2 = Vector2(button.position.x + 1.0, button.end.y - 1.0)
	var bottom_right: Vector2 = button.end - Vector2(1.0, 1.0)
	draw_line(top_left, top_right, highlight, 1.0)
	draw_line(top_left, bottom_left, highlight, 1.0)
	draw_line(bottom_left, bottom_right, BUTTON_EDGE, 1.0)
	draw_line(top_right, bottom_right, BUTTON_EDGE, 1.0)
	# Corner rivets catch the same pulse.
	var rivet_color := Color(glow.r, glow.g, glow.b, 0.45 + 0.55 * flash)
	for offset in [
		Vector2(4.0, 4.0),
		Vector2(button.size.x - 4.0, 4.0),
		Vector2(4.0, button.size.y - 4.0),
		Vector2(button.size.x - 4.0, button.size.y - 4.0),
	]:
		draw_circle(button.position + offset, 1.3, rivet_color)


func _draw_button_label(button: Rect2, glow: Color, has_circle: bool = true) -> void:
	# Weak ults advertise that only the bar is coming, so players do not wait
	# for a ring that never appears.
	var label: String = "ULT" if has_circle else "WEAK ULT"
	var font_size: int = ULT_BUTTON_FONT_SIZE if has_circle else WEAK_ULT_BUTTON_FONT_SIZE
	var label_size: Vector2 = BUTTON_FONT.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	)
	var baseline: float = button.get_center().y + (
		BUTTON_FONT.get_ascent(font_size) - BUTTON_FONT.get_descent(font_size)
	) * 0.5
	var text_position := Vector2(button.get_center().x - label_size.x * 0.5, baseline)
	draw_string_outline(
		BUTTON_FONT, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, 3, Color(0.02, 0.01, 0.0, 0.95)
	)
	draw_string(
		BUTTON_FONT, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, glow
	)


## The first tap of the ultimate is a colour-coded fill: each bonus zone is
## tinted in advance, every part of the ring stays opaque, and the better bands
## thicken/bulge toward the enlarged peak target. The bar stays hidden until the
## ring is tapped or fills, matching the sim's phase hand-off.
func _draw_circle(room_id: int, ultimate: RhythmUltimate, now: int) -> void:
	var center: Vector2 = ult_center_local(room_id)
	var progress: float = ultimate.circle_progress(now)
	var band: String = RhythmUltimate.circle_band_for(progress)
	var glow: Color = circle_band_color(band)
	draw_arc(center, CIRCLE_RADIUS, 0.0, TAU, 48, CIRCLE_BACK_COLOR, CIRCLE_WIDTH, true)
	# Show every multiplier zone before the fill reaches it, so the player can
	# aim for the bright peak instead of guessing where the bonus lives.
	for zone_band in CIRCLE_BAND_SPANS:
		var span: Array = CIRCLE_BAND_SPANS[zone_band]
		var zone_color: Color = circle_band_color(str(zone_band))
		draw_arc(
			center, CIRCLE_RADIUS,
			-PI * 0.5 + TAU * float(span[0]),
			-PI * 0.5 + TAU * float(span[1]),
			12, Color(zone_color.r, zone_color.g, zone_color.b, CIRCLE_TRACK_ALPHA),
			CIRCLE_WIDTH, true
		)
	# The narrow peak window gets a deliberately oversized target bracket.
	var target_radius: float = CIRCLE_RADIUS + 3.0
	var peak_color: Color = circle_band_color(RhythmUltimate.CIRCLE_PEAK)
	draw_arc(
		center, target_radius,
		-PI * 0.5 + TAU * RhythmUltimate.CIRCLE_PEAK_START,
		-PI * 0.5 + TAU * RhythmUltimate.CIRCLE_LATE_START,
		6, peak_color,
		CIRCLE_TARGET_WIDTH, true
	)
	# Green now ends exactly at the sim's late boundary. A thick, dark-outlined
	# maroon cap starts at that same point and runs ~5px past it, so the visual
	# never says "too late" while the tap would still pay peak. The cap is
	# view-only; the sim keeps paying peak below 1.0 and late from 1.0.
	var tail_end: float = circle_overshoot_tail_end()
	draw_arc(
		center, target_radius,
		-PI * 0.5 + TAU * RhythmUltimate.CIRCLE_LATE_START,
		-PI * 0.5 + TAU * tail_end,
		6, CIRCLE_BACK_COLOR,
		CIRCLE_TARGET_WIDTH + 4.0, true
	)
	draw_arc(
		center, target_radius,
		-PI * 0.5 + TAU * RhythmUltimate.CIRCLE_LATE_START,
		-PI * 0.5 + TAU * tail_end,
		6, circle_band_color(RhythmUltimate.CIRCLE_LATE),
		CIRCLE_TARGET_WIDTH, true
	)
	if progress > 0.0:
		var alpha: float = circle_fill_alpha(progress)
		var fill_radius: float = circle_draw_radius(band)
		draw_arc(
			center, fill_radius, -PI * 0.5, -PI * 0.5 + TAU * progress, 48,
			Color(glow.r, glow.g, glow.b, alpha), circle_fill_width(band), true
		)
		# A thin bright leading edge marks the moving tip against the fill.
		draw_arc(
			center, fill_radius,
			-PI * 0.5 + TAU * maxf(0.0, progress - 0.02),
			-PI * 0.5 + TAU * progress,
			6, READY_WHITE,
			1.2, true
		)
	for mark in CIRCLE_MARKS:
		var angle: float = -PI * 0.5 + TAU * float(mark)
		var direction: Vector2 = Vector2(cos(angle), sin(angle))
		var mark_color: Color = (
			circle_band_color(RhythmUltimate.circle_band_for(float(mark) + 0.001))
			if progress >= float(mark) else CIRCLE_MARK_UNREACHED
		)
		draw_line(
			center + direction * (CIRCLE_RADIUS - 5.0),
			center + direction * (CIRCLE_RADIUS + 7.0),
			mark_color, 2.0, true
		)
	draw_circle(center, 2.0 + 3.0 * progress, glow)
	# Both labels are opaque text with a hard 2px font shadow. The old 1px
	# translucent shadow vanished over the tile art and the bright ring, and a
	# rectangle plate looked boxy, so the shadow now follows the glyph shapes.
	# Only the halfway point switches the prompt to TAP / SPACE.
	var hint: bool = ultimate.is_circle_hint_visible(now)
	var label: String = "TAP / SPACE" if hint else "WAIT"
	_draw_ult_label(
		center + Vector2(0.0, -CIRCLE_RADIUS - 16.0), label,
		14 if hint else 13, READY_WHITE if hint else Color(1.0, 0.98, 0.92, 1.0)
	)
	# The current multiplier sits under the ring so every colour has a legible
	# name, including the dark maroon overshoot.
	var band_label: String = RhythmUltimate.circle_label(band)
	_draw_ult_label(
		center + Vector2(0.0, CIRCLE_RADIUS + 17.0), band_label, 12,
		Color(glow.r, glow.g, glow.b, 1.0).lerp(READY_WHITE, 0.35)
	)


## One shared label treatment for the circle prompt, band name, and bar prompt:
## a hard 2px font shadow drawn around the glyphs, then opaque text on top. No
## dark plate, so the lettering stays legible without a boxy backing.
func _draw_ult_label(
	center: Vector2, text: String, font_size: int, color: Color
) -> void:
	var extent: Vector2 = BUTTON_FONT.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	)
	var origin: Vector2 = center - Vector2(extent.x * 0.5, 0.0)
	for offset in CIRCLE_TEXT_SHADOW_OFFSETS:
		draw_string(
			BUTTON_FONT, origin + offset, text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, CIRCLE_TEXT_SHADOW
		)
	draw_string(
		BUTTON_FONT, origin, text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color
	)


## Pure view math: the ring is opaque at every progress. The helper stays the
## single source for the alpha so draws and pure checks cannot disagree.
static func circle_fill_alpha(_progress: float) -> float:
	return CIRCLE_FILL_ALPHA


## Better bands draw a thicker arc so the target area grows with the reward.
static func circle_fill_width(band: String) -> float:
	if band == RhythmUltimate.CIRCLE_PEAK:
		return CIRCLE_WIDTH + 8.0
	if band == RhythmUltimate.CIRCLE_STRONG:
		return CIRCLE_WIDTH + 5.0
	if band == RhythmUltimate.CIRCLE_STEADY:
		return CIRCLE_WIDTH + 2.0
	return CIRCLE_WIDTH + 1.0


## The peak arc also bulges outward; early/late stay on the base radius.
static func circle_draw_radius(band: String) -> float:
	if band == RhythmUltimate.CIRCLE_PEAK:
		return CIRCLE_RADIUS + 2.0
	if band == RhythmUltimate.CIRCLE_STRONG:
		return CIRCLE_RADIUS + 1.0
	return CIRCLE_RADIUS


## View-only end of the maroon too-late cap: 5px of arc past the sim's 1.0
## timeout. The billing boundaries in [RhythmUltimate] are untouched.
static func circle_overshoot_tail_end() -> float:
	return CIRCLE_LATE_DRAW_END


## Arc length of the drawn cap. Kept as a helper so the test can assert the cue
## is visibly 5px after 100% and that no maroon is drawn before it.
static func circle_overshoot_tail_px() -> float:
	return (
		(circle_overshoot_tail_end() - RhythmUltimate.CIRCLE_LATE_START)
		* TAU * CIRCLE_RADIUS
	)


## Pure view math for the parked preview marker: over the hold it only pulses in
## place (no horizontal travel), so the bar never looks like it moves twice.
static func preview_marker_pulse(progress: float) -> float:
	return 0.55 + 0.45 * sin(clampf(progress, 0.0, 1.0) * PI)


static func circle_band_color(band: String) -> Color:
	match band:
		RhythmUltimate.CIRCLE_EARLY:
			return CIRCLE_COLOR_EARLY
		RhythmUltimate.CIRCLE_STEADY:
			return CIRCLE_COLOR_STEADY
		RhythmUltimate.CIRCLE_STRONG:
			return CIRCLE_COLOR_STRONG
		RhythmUltimate.CIRCLE_PEAK:
			return CIRCLE_COLOR_PEAK
		_:
			return CIRCLE_COLOR_LATE


func _draw_timing_meter(room_id: int, ultimate: RhythmUltimate, now: int) -> void:
	var info: Dictionary = ultimate.room_info(room_id)
	if info.is_empty():
		return
	var center: Vector2 = ult_center_local(room_id) + Vector2(0.0, -44.0)
	var left: float = center.x - METER_WIDTH * 0.5
	var top: float = center.y - METER_HEIGHT * 0.5
	var ticks_to_px: float = METER_WIDTH / float(RhythmUltimate.METER_TICKS)
	var perfect_half: float = float(int(info["perfect_half"])) * ticks_to_px
	var good_half: float = float(int(info["good_half"])) * ticks_to_px
	var bar := Rect2(Vector2(left, top), Vector2(METER_WIDTH, METER_HEIGHT))
	draw_rect(bar, METER_BACK, true)
	draw_rect(Rect2(
		Vector2(center.x - good_half, top), Vector2(good_half * 2.0, METER_HEIGHT)
	), METER_GOOD, true)
	draw_rect(Rect2(
		Vector2(center.x - perfect_half, top), Vector2(perfect_half * 2.0, METER_HEIGHT)
	), METER_PERFECT, true)
	if not bool(info.get("single_ult", false)):
		var critical_half: float = ticks_to_px * 0.5
		draw_rect(Rect2(
			Vector2(center.x - critical_half, top), Vector2(critical_half * 2.0, METER_HEIGHT)
		), METER_CRITICAL, true)
	var previewing: bool = ultimate.is_previewing()
	if previewing:
		# The marker waits parked at the start for the whole preview hold; only
		# its pulse advances. The one real sweep starts when the hold ends, so the
		# bar never appears to move twice in a row.
		var hold: float = ultimate.preview_progress(now)
		var pulse: float = preview_marker_pulse(hold)
		draw_line(
			Vector2(left, top - 2.0),
			Vector2(left, top + METER_HEIGHT + 2.0),
			Color(
				PREVIEW_HOLD_COLOR.r, PREVIEW_HOLD_COLOR.g, PREVIEW_HOLD_COLOR.b,
				0.55 + 0.40 * pulse
			),
			2.0
		)
		draw_circle(
			Vector2(left, top + METER_HEIGHT * 0.5),
			2.0 + 1.2 * pulse,
			Color(
				PREVIEW_HOLD_COLOR.r, PREVIEW_HOLD_COLOR.g, PREVIEW_HOLD_COLOR.b,
				0.22 + 0.30 * pulse
			)
		)
	draw_rect(bar, METER_EDGE, false, 1.0)
	if not previewing:
		var marker_x: float = left + ultimate.meter_progress(now) * METER_WIDTH
		draw_line(
			Vector2(marker_x, top - 3.0),
			Vector2(marker_x, top + METER_HEIGHT + 3.0),
			METER_MARKER,
			2.0
		)
	var label: String = "GET READY" if previewing else "TAP/SPACE"
	_draw_ult_label(
		Vector2(center.x, top - 8.0), label, METER_LABEL_FONT_SIZE,
		METER_LABEL_PREVIEW_COLOR if previewing else METER_LABEL_COLOR
	)


func _draw_theft_marker() -> void:
	var theft: int = int(GameState.last_raid_summary.get("theft", 0))
	if theft <= 0:
		return
	var hoard_position: Vector2 = GameState.graph.room_center_px(DungeonGraph.HOARD_ID)
	draw_circle(hoard_position, 7.0, LOOT_COLOR)
	draw_string(
		ThemeDB.fallback_font,
		hoard_position + Vector2(-24.0, -12.0),
		"-%dg stolen" % theft,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		THEFT_FONT_SIZE,
		LOOT_COLOR
	)
