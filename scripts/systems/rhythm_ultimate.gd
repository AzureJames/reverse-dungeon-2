class_name RhythmUltimate
extends RefCounted

## One active raid input: each room's highest-ATK monster can fire a timed
## ultimate once per raid (§10 PLAN.md).
##
## Charge trigger (M2/M10): the first hero entry into a room with a living
## monster opens a 4 s ready window. Activating starts the **circle phase**: the
## colour-coded ring appears and holds still for 0.5 s so it can be read, then a
## seeded 20-30 tick fill sweeps around it. A tap once the fill starts locks a
## circle multiplier (1x / 1.5x / 2x / 2.5x; 100% is too late and gives no
## bonus); the TAP / SPACE cue appears halfway through. The circle hands off to a
## 0.6 s preview where the bar marker stays parked at the start, then the 1 s
## sweep, where a second tap picks perfect / good / baseline. The two
## multipliers multiply: ATK x 3 x circle x bar. Weak-ult monsters
## (Slime/Bat/Goblin/Skeleton/Spider) skip the circle entirely and go straight to the bar, which
## every monster gets. The **first activation of each run** is a flagged practice
## rep: its circle fills 50% slower and its good band is four ticks wider, so a
## new player gets one readable two-phase attempt before normal windows resume.
## A missed circle never spends the room — the bar still runs — but a lapsed
## ready window or sweep is a miss. Timing is in 30 Hz ticks so the whole system
## stays deterministic and headless-testable.

enum RoomState { DORMANT, READY, CIRCLE, PREVIEW, METER, SPENT }

const TICKS_PER_SECOND: int = 30
const READY_TICKS: int = 4 * TICKS_PER_SECOND
## Seeded randf() circle length. The old windup was 1-30 ticks; the minimum is
## now 20 so every band (including the 95%-<100% peak) is reachable. Flagged tweak.
const CIRCLE_MIN_TICKS: int = 20
const CIRCLE_MAX_TICKS: int = 30
## The ring is drawn but held at zero fill for 0.5 s after activation so the
## colour bands can be read before the sweep. Taps in the hold are ignored, the
## same courtesy already extended to the parked bar preview. Flagged tweak.
const CIRCLE_LEAD_TICKS: int = 15
const PREVIEW_TICKS: int = 18
const METER_TICKS: int = 1 * TICKS_PER_SECOND
const METER_CENTER_TICKS: int = 15
## Canonical circle boundaries. The view derives its drawn spans from these so
## the colour track can never drift from the band the sim actually pays out.
const CIRCLE_STEADY_START: float = 0.5
const CIRCLE_STRONG_START: float = 0.75
const CIRCLE_PEAK_START: float = 0.95
const CIRCLE_LATE_START: float = 1.0
## The TAP / SPACE cue shows at the halfway mark (the start of the yellow band)
## rather than the old two-thirds mark, so the prompt matches the readable ring.
const CIRCLE_HINT_PROGRESS: float = CIRCLE_STEADY_START

## Circle bands, in fill order. `late` is the 100% timeout: no bonus, but the
## bar still starts, so it carries the same 1x multiplier as `early`.
const CIRCLE_EARLY: String = "early"
const CIRCLE_STEADY: String = "steady"
const CIRCLE_STRONG: String = "strong"
const CIRCLE_PEAK: String = "peak"
const CIRCLE_LATE: String = "late"
const CIRCLE_MULTIPLIERS: Dictionary = {
	CIRCLE_EARLY: 1.0,
	CIRCLE_STEADY: 1.5,
	CIRCLE_STRONG: 2.0,
	CIRCLE_PEAK: 2.5,
	CIRCLE_LATE: 1.0,
}
const CIRCLE_LABELS: Dictionary = {
	CIRCLE_EARLY: "EARLY x1",
	CIRCLE_STEADY: "GOOD x1.5",
	CIRCLE_STRONG: "GREAT x2",
	CIRCLE_PEAK: "PERFECT! x2.5",
	CIRCLE_LATE: "TOO LATE",
}

const BAND_CRITICAL: String = "critical"
const BAND_PERFECT: String = "perfect"
const BAND_GOOD: String = "good"
const BAND_BASELINE: String = "baseline"
const BAND_MISS: String = "miss"

const BAND_MULTIPLIERS: Dictionary = {
	BAND_CRITICAL: 2.0,
	BAND_PERFECT: 1.75,
	BAND_GOOD: 1.15,
	BAND_BASELINE: 1.0,
	BAND_MISS: 0.0,
}

const DAMAGE_BASE_MULTIPLIER: float = 3.0
const CHAFF_MAX_COST: int = 25
const MID_MAX_COST: int = 59
const PERFECT_WINDOW_MS: Dictionary = {
	"chaff": 200,
	"mid": 250,
	"elite": 100,
}
const GOOD_WINDOW_MS: Dictionary = {
	"chaff": 400,
	"mid": 250,
	"elite": 150,
}
## First-ULT-of-the-run assist (flagged tuning, §17): the opening rep gets a
## circle that fills 50% slower and a good band four ticks wider, so a new
## player can read both phases. Only the first activation per run is affected;
## later ults keep the normal windows and payouts. The bar view reads the
## widened `good_half`, so the drawn orange band always matches the payout.
const ASSIST_CIRCLE_SCALE: float = 1.5
const ASSIST_GOOD_BONUS_TICKS: int = 4

## room_id -> {room, monster, single_ult, state, ready_tick, meter_tick,
## circle_ticks, circle_band, circle_mult, perfect_half, good_half, assist}
var _entries: Dictionary = {}
var _meter_room: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

## First-ULT-of-the-run assist. Direct constructions default off so headless
## tests keep the shipped windows; `RaidSim` enables it from
## `DungeonRun.ult_assist_used` for the live game.
var assist_enabled: bool = false
var assist_used: bool = false
var assist_room: int = -1

var hits: int = 0
var perfects: int = 0
var misses: int = 0


func _init(
	graph: DungeonGraph,
	rng: RandomNumberGenerator = null,
	first_ult_assist: bool = false
) -> void:
	if rng != null:
		_rng = rng
	assist_enabled = first_ult_assist
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		var monster: MonsterState = room.ultimate_monster()
		if monster == null:
			continue
		_entries[room_id] = {
			"room": room,
			"monster": monster,
			"single_ult": monster.single_ult,
			"state": RoomState.DORMANT,
			"ready_tick": -1,
			"meter_tick": -1,
			"circle_ticks": 0,
			"circle_band": CIRCLE_EARLY,
			"circle_mult": 1.0,
			"perfect_half": perfect_half_ticks(monster.cost),
			"good_half": good_half_ticks(monster.cost),
			"extra_ult_used": false,
		}


## Opens the ready window for a room the first time a hero enters it.
func charge(room_id: int, now: int) -> bool:
	if not _entries.has(room_id):
		return false
	var entry: Dictionary = _entries[room_id]
	if int(entry["state"]) != RoomState.DORMANT:
		return false
	var monster: MonsterState = entry["monster"]
	if monster == null or not monster.is_alive():
		return false
	entry["state"] = RoomState.READY
	entry["ready_tick"] = now
	return true


## Earliest charged room that is still ready (ties: lowest room id).
func ready_room() -> int:
	var best_room: int = -1
	var best_tick: int = 1 << 30
	for room_id in _entries:
		var entry: Dictionary = _entries[room_id]
		if int(entry["state"]) != RoomState.READY:
			continue
		var monster: MonsterState = entry["monster"]
		if monster == null or not monster.is_alive():
			continue
		var ready_tick: int = int(entry["ready_tick"])
		if ready_tick < best_tick or (ready_tick == best_tick and room_id < best_room):
			best_tick = ready_tick
			best_room = room_id
	return best_room


func ready_rooms() -> Array[int]:
	var rooms: Array[int] = []
	for room_id in _entries:
		var entry: Dictionary = _entries[room_id]
		if int(entry["state"]) != RoomState.READY:
			continue
		var monster: MonsterState = entry["monster"]
		if monster != null and monster.is_alive():
			rooms.append(room_id)
	rooms.sort()
	return rooms


func is_ready(room_id: int) -> bool:
	if not _entries.has(room_id):
		return false
	var entry: Dictionary = _entries[room_id]
	if int(entry["state"]) != RoomState.READY:
		return false
	var monster: MonsterState = entry["monster"]
	return monster != null and monster.is_alive()


func active_room() -> int:
	return _meter_room


## Double-ult rooms get the circle first; weak-ult rooms go straight to the
## bar. Unknown rooms default to double so the ready hint stays conservative.
func uses_circle(room_id: int) -> bool:
	if not _entries.has(room_id):
		return true
	return not bool((_entries[room_id] as Dictionary).get("single_ult", false))


## True while this run's one practice rep is still available.
func has_pending_assist() -> bool:
	return assist_enabled and not assist_used


## True for the room whose activation spent the practice rep.
func is_assist_room(room_id: int) -> bool:
	return assist_used and assist_room == room_id


## True while the circle is on screen, including its opening lead-in hold.
func is_circling() -> bool:
	if _meter_room == -1:
		return false
	var entry: Dictionary = _entries[_meter_room]
	return int(entry["state"]) == RoomState.CIRCLE


## True during the 0.5 s lead-in: the ring is visible but has not started
## filling, so taps are ignored while the colour bands are being read.
func is_circle_leading(now: int) -> bool:
	if not is_circling():
		return false
	var started: int = int((_entries[_meter_room] as Dictionary)["meter_tick"])
	return now < started + CIRCLE_LEAD_TICKS


## Seeded circle length in ticks; 0 for a room that has not been activated.
func circle_ticks(room_id: int) -> int:
	if not _entries.has(room_id):
		return 0
	return int((_entries[room_id] as Dictionary).get("circle_ticks", 0))


## The TAP / SPACE cue appears halfway through the fill. Pure read for the view.
func is_circle_hint_visible(now: int) -> bool:
	return is_circling() and circle_progress(now) >= CIRCLE_HINT_PROGRESS


## Band for a filled fraction of the circle. Pure so the view and tests agree.
static func circle_band_for(progress: float) -> String:
	var value: float = clampf(progress, 0.0, 1.0)
	if value >= CIRCLE_LATE_START:
		return CIRCLE_LATE
	if value >= CIRCLE_PEAK_START:
		return CIRCLE_PEAK
	if value >= CIRCLE_STRONG_START:
		return CIRCLE_STRONG
	if value >= CIRCLE_STEADY_START:
		return CIRCLE_STEADY
	return CIRCLE_EARLY


static func circle_multiplier_for(band: String) -> float:
	return float(CIRCLE_MULTIPLIERS.get(band, 1.0))


static func circle_label(band: String) -> String:
	return str(CIRCLE_LABELS.get(band, CIRCLE_LABELS[CIRCLE_EARLY]))


## True while the bar is on screen but the sweep has not started yet.
func is_previewing() -> bool:
	if _meter_room == -1:
		return false
	var entry: Dictionary = _entries[_meter_room]
	return int(entry["state"]) == RoomState.PREVIEW


## Starts the seeded circle before the timing bar. Weak-ult monsters skip it
## and open the preview directly (no RNG roll is consumed). Only one room can be
## active at a time; a tap during the preview is always ignored.
func activate(room_id: int, now: int) -> bool:
	if _meter_room != -1 or not is_ready(room_id):
		return false
	var entry: Dictionary = _entries[room_id]
	var has_circle: bool = uses_circle(room_id)
	var assist_here: bool = has_pending_assist()
	entry["state"] = RoomState.CIRCLE if has_circle else RoomState.PREVIEW
	entry["meter_tick"] = now
	entry["circle_ticks"] = _next_circle_ticks(assist_here) if has_circle else 0
	entry["circle_band"] = CIRCLE_EARLY
	entry["circle_mult"] = 1.0
	if assist_here:
		# Spend the run's practice rep at activation, not on the tap: the rep is
		# the readable first attempt even if the player never lands the beat.
		assist_used = true
		assist_room = room_id
		entry["assist"] = true
		entry["good_half"] = mini(
			METER_CENTER_TICKS,
			int(entry["good_half"]) + ASSIST_GOOD_BONUS_TICKS
		)
	_meter_room = room_id
	return true


## First tap locks the circle band and opens the preview; the second resolves
## the bar. Returns empty only during the preview or when nothing is active, so
## an early bar tap is ignored rather than wasted.
func tap(now: int) -> Dictionary:
	if _meter_room == -1:
		return {}
	var room_id: int = _meter_room
	var entry: Dictionary = _entries[room_id]
	var state: int = int(entry["state"])
	if state == RoomState.PREVIEW:
		return {}
	var monster: MonsterState = entry["monster"]
	if state == RoomState.CIRCLE and monster != null and monster.is_alive():
		if is_circle_leading(now):
			return {}  # the lead-in is a look window, not a tappable beat
		var band: String = circle_band_for(circle_progress(now))
		entry["circle_band"] = band
		entry["circle_mult"] = circle_multiplier_for(band)
		entry["state"] = RoomState.PREVIEW
		entry["meter_tick"] = now
		return _circle_resolution(room_id, band, now)
	_meter_room = -1
	entry["state"] = RoomState.SPENT
	var result: Dictionary
	if monster == null or not monster.is_alive():
		misses += 1
		result = _resolution(room_id, BAND_MISS, 0, now)
	else:
		var elapsed: int = now - int(entry["meter_tick"]) - PREVIEW_TICKS
		if elapsed < 0 or elapsed >= METER_TICKS:
			misses += 1
			result = _resolution(room_id, BAND_MISS, 0, now)
		else:
			var distance: int = absi(elapsed - METER_CENTER_TICKS)
			var band: String = BAND_BASELINE
			if distance == 0 and not bool(entry.get("single_ult", false)):
				band = BAND_CRITICAL
				perfects += 1
			elif distance <= int(entry["perfect_half"]):
				band = BAND_PERFECT
				perfects += 1
			elif distance <= int(entry["good_half"]):
				band = BAND_GOOD
			hits += 1
			var damage: int = damage_for(
				monster.attack, band, float(entry.get("circle_mult", 1.0))
			)
			result = _resolution(room_id, band, damage, now)
	if _maybe_rearm(room_id, now):
		result["rearmed"] = true
	return result


## Expires ready windows and meters that were not used, and reports a circle
## that filled to 100% (too late, but the bar still runs). Miss events spend the
## room; circle events do not.
func advance(now: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var room_ids: Array[int] = []
	for room_id in _entries:
		room_ids.append(room_id)
	room_ids.sort()
	for room_id in room_ids:
		var entry: Dictionary = _entries[room_id]
		var state: int = int(entry["state"])
		if state == RoomState.READY:
			var monster: MonsterState = entry["monster"]
			var expired: bool = now >= int(entry["ready_tick"]) + READY_TICKS
			if expired or monster == null or not monster.is_alive():
				entry["state"] = RoomState.SPENT
				misses += 1
				events.append(_miss_event(room_id, now))
		elif state == RoomState.CIRCLE and room_id == _meter_room:
			var circle_monster: MonsterState = entry["monster"]
			if circle_monster == null or not circle_monster.is_alive():
				entry["state"] = RoomState.SPENT
				_meter_room = -1
				misses += 1
				events.append(_miss_event(room_id, now))
			elif now >= int(entry["meter_tick"]) + CIRCLE_LEAD_TICKS + int(entry["circle_ticks"]):
				# 100% is too late: no circle bonus, but the bar still runs and
				# this is not a miss. The event is presentation/input-log only.
				entry["circle_band"] = CIRCLE_LATE
				entry["circle_mult"] = 1.0
				entry["state"] = RoomState.PREVIEW
				entry["meter_tick"] = now
				events.append(_circle_resolution(room_id, CIRCLE_LATE, now))
		elif state == RoomState.PREVIEW and room_id == _meter_room:
			var preview_monster: MonsterState = entry["monster"]
			if preview_monster == null or not preview_monster.is_alive():
				entry["state"] = RoomState.SPENT
				_meter_room = -1
				misses += 1
				events.append(_miss_event(room_id, now))
			elif now >= int(entry["meter_tick"]) + PREVIEW_TICKS:
				entry["state"] = RoomState.METER
		elif state == RoomState.METER and room_id == _meter_room:
			var meter_monster: MonsterState = entry["monster"]
			var sweep_start: int = int(entry["meter_tick"]) + PREVIEW_TICKS
			var meter_expired: bool = now - sweep_start >= METER_TICKS
			if meter_expired or meter_monster == null or not meter_monster.is_alive():
				entry["state"] = RoomState.SPENT
				_meter_room = -1
				misses += 1
				var miss_event: Dictionary = _miss_event(room_id, now)
				if meter_expired and _maybe_rearm(room_id, now):
					miss_event["rearmed"] = true
				events.append(miss_event)
	return events


func state_for(room_id: int) -> int:
	if not _entries.has(room_id):
		return RoomState.DORMANT
	return int((_entries[room_id] as Dictionary)["state"])


## Read-only snapshot for the raid view. The monster reference stays live.
func room_info(room_id: int) -> Dictionary:
	if not _entries.has(room_id):
		return {}
	return (_entries[room_id] as Dictionary).duplicate()


## 0.0 at the start of the sweep, 1.0 at the end. Holds at 0.0 during the circle
## and preview so the bar never appears early.
func meter_progress(now: int) -> float:
	if _meter_room == -1:
		return 0.0
	var entry: Dictionary = _entries[_meter_room]
	var state: int = int(entry["state"])
	if state == RoomState.CIRCLE or state == RoomState.PREVIEW:
		return 0.0
	var elapsed: int = now - int(entry["meter_tick"]) - PREVIEW_TICKS
	return clampf(float(elapsed) / float(METER_TICKS), 0.0, 1.0)


## 0.0 through the lead-in hold, 1.0 when the circle finishes filling. Read-only
## view feed; a tap at 1.0 resolves as `late` (1x) and still hands off to the bar.
func circle_progress(now: int) -> float:
	if _meter_room == -1:
		return 0.0
	var entry: Dictionary = _entries[_meter_room]
	if int(entry["state"]) != RoomState.CIRCLE:
		return 0.0
	var total: int = maxi(1, int(entry["circle_ticks"]))
	var elapsed: int = now - int(entry["meter_tick"]) - CIRCLE_LEAD_TICKS
	return clampf(float(elapsed) / float(total), 0.0, 1.0)


## 0.0 when the parked preview starts, 1.0 when the one real sweep begins. The
## view uses it only for the marker's pulse; the marker itself never moves.
func preview_progress(now: int) -> float:
	if _meter_room == -1:
		return 0.0
	var entry: Dictionary = _entries[_meter_room]
	if int(entry["state"]) != RoomState.PREVIEW:
		return 0.0
	var elapsed: int = now - int(entry["meter_tick"])
	return clampf(float(elapsed) / float(PREVIEW_TICKS), 0.0, 1.0)


static func multiplier_for(band: String) -> float:
	return float(BAND_MULTIPLIERS.get(band, 0.0))


## Total damage multiplier versus one ordinary monster attack: the fixed ULT
## base, the locked circle band, and the tapped bar band all multiply. This is
## presentation data only; damage_for() remains the single damage calculation.
static func total_multiplier(band: String, circle_multiplier: float = 1.0) -> float:
	if band == BAND_MISS:
		return 0.0
	return (
		DAMAGE_BASE_MULTIPLIER
		* maxf(circle_multiplier, 0.0)
		* multiplier_for(band)
	)


## Damage rounds to the nearest integer. The circle multiplier multiplies the
## bar band: ATK x 3 x circle x bar (perfect + peak = 3 x 2.5 x 1.75).
static func damage_for(attack: int, band: String, circle_multiplier: float = 1.0) -> int:
	if attack <= 0 or band == BAND_MISS:
		return 0
	return roundi(
		float(attack) * DAMAGE_BASE_MULTIPLIER
		* maxf(circle_multiplier, 0.0) * multiplier_for(band)
	)


static func tier_for_cost(cost: int) -> String:
	if cost <= CHAFF_MAX_COST:
		return "chaff"
	if cost <= MID_MAX_COST:
		return "mid"
	return "elite"


## Half-width of the perfect window in ticks (erring narrow at 30 Hz).
static func perfect_half_ticks(cost: int) -> int:
	var ms: int = int(PERFECT_WINDOW_MS[tier_for_cost(cost)])
	return maxi(1, floori(float(ms) / 1000.0 * TICKS_PER_SECOND * 0.5))


## Half-width of the good band in ticks.
static func good_half_ticks(cost: int) -> int:
	var ms: int = int(GOOD_WINDOW_MS[tier_for_cost(cost)])
	return maxi(1, floori(float(ms) / 1000.0 * TICKS_PER_SECOND))


## One seeded randf() roll per activation: CIRCLE_MIN..CIRCLE_MAX ticks
## (0.67-1 s). The floor keeps the 95%-<100% peak band reachable. The practice
## rep scales the rolled length, not the RNG range, so the same seed still
## replays the same opening circle (just slower).
func _next_circle_ticks(assist: bool = false) -> int:
	var roll: float = _rng.randf()
	var span: int = CIRCLE_MAX_TICKS - CIRCLE_MIN_TICKS + 1
	var ticks: int = clampi(
		CIRCLE_MIN_TICKS + floori(roll * float(span)),
		CIRCLE_MIN_TICKS,
		CIRCLE_MAX_TICKS
	)
	if assist:
		ticks = ceili(float(ticks) * ASSIST_CIRCLE_SCALE)
	return ticks


## Spellbook's "ULT twice in a row": a room whose ultimate carrier wears the
## `double_ult` item gets exactly one extra ready window per raid, opened as
## soon as the first activation resolves (hit or missed bar). A ready window
## that simply lapses does not spend the extra rep; the player never fired.
func _maybe_rearm(room_id: int, now: int) -> bool:
	if not _entries.has(room_id):
		return false
	var entry: Dictionary = _entries[room_id]
	if bool(entry.get("extra_ult_used", false)):
		return false
	var monster: MonsterState = entry["monster"]
	if (
		monster == null
		or not monster.is_alive()
		or not monster.has_item_effect(ItemDef.EFFECT_DOUBLE_ULT)
	):
		return false
	entry["extra_ult_used"] = true
	entry["state"] = RoomState.READY
	entry["ready_tick"] = now
	return true


func _resolution(room_id: int, band: String, damage: int, now: int) -> Dictionary:
	var entry: Dictionary = _entries[room_id]
	var monster: MonsterState = entry["monster"]
	var circle_band: String = str(entry.get("circle_band", CIRCLE_EARLY))
	return {
		"type": "tap",
		"tick": now,
		"room_id": room_id,
		"single_ult": bool(entry.get("single_ult", false)),
		"monster_id": 0 if monster == null else monster.instance_id,
		"monster_name": "" if monster == null else monster.display_name,
		"band": band,
		"circle_band": circle_band,
		"circle_mult": float(entry.get("circle_mult", 1.0)),
		"damage": damage,
	}


## Circle-only fact: no damage yet, the bar still runs, and this never counts
## as a miss. `RaidSim` logs it and emits a separate presentation signal.
func _circle_resolution(room_id: int, band: String, now: int) -> Dictionary:
	var entry: Dictionary = _entries[room_id]
	var monster: MonsterState = entry["monster"]
	return {
		"type": "circle",
		"tick": now,
		"room_id": room_id,
		"monster_id": 0 if monster == null else monster.instance_id,
		"monster_name": "" if monster == null else monster.display_name,
		"circle_band": band,
		"circle_mult": circle_multiplier_for(band),
	}


func _miss_event(room_id: int, now: int) -> Dictionary:
	return {
		"type": "miss",
		"tick": now,
		"room_id": room_id,
		"monster_id": 0,
		"monster_name": "",
		"band": BAND_MISS,
		"damage": 0,
	}
