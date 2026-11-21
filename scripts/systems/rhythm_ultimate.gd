class_name RhythmUltimate
extends RefCounted

## One active raid input: each room's highest-ATK monster can fire a timed
## ultimate once per raid (§10 PLAN.md).
##
## Charge trigger (M2): the first hero entry into a room with a living monster
## opens a 4 s ready window. Activating starts a seeded 0-1 s windup before the
## bar appears, then a 0.6 s preview, then the 1 s sweep (perfect centre 0.5 s
## into the sweep). Taps resolve to perfect / good / baseline bands; letting a
## window lapse spends the room and counts as a miss. Timing is expressed in
## 30 Hz ticks so the whole system stays deterministic and headless-testable.

enum RoomState { DORMANT, READY, WINDUP, PREVIEW, METER, SPENT }

const TICKS_PER_SECOND: int = 30
const READY_TICKS: int = 4 * TICKS_PER_SECOND
## Seeded randf() windup, at least one tick so the delay is always visible.
const WINDUP_MAX_TICKS: int = 1 * TICKS_PER_SECOND
const PREVIEW_TICKS: int = 18
const METER_TICKS: int = 1 * TICKS_PER_SECOND
const METER_CENTER_TICKS: int = 15

const BAND_PERFECT: String = "perfect"
const BAND_GOOD: String = "good"
const BAND_BASELINE: String = "baseline"
const BAND_MISS: String = "miss"

const BAND_MULTIPLIERS: Dictionary = {
	BAND_PERFECT: 2.25,
	BAND_GOOD: 1.25,
	BAND_BASELINE: 1.0,
	BAND_MISS: 0.0,
}

const DAMAGE_BASE_MULTIPLIER: float = 3.0
const CHAFF_MAX_COST: int = 25
const MID_MAX_COST: int = 59
const PERFECT_WINDOW_MS: Dictionary = {
	"chaff": 400,
	"mid": 250,
	"elite": 100,
}
const GOOD_WINDOW_MS: Dictionary = {
	"chaff": 400,
	"mid": 250,
	"elite": 150,
}

## room_id -> {room, monster, state, ready_tick, meter_tick, windup_ticks, perfect_half, good_half}
var _entries: Dictionary = {}
var _meter_room: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var hits: int = 0
var perfects: int = 0
var misses: int = 0


func _init(graph: DungeonGraph, rng: RandomNumberGenerator = null) -> void:
	if rng != null:
		_rng = rng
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
			"state": RoomState.DORMANT,
			"ready_tick": -1,
			"meter_tick": -1,
			"windup_ticks": 0,
			"perfect_half": perfect_half_ticks(monster.cost),
			"good_half": good_half_ticks(monster.cost),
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


## True during the seeded delay after activation, before the bar appears.
func is_winding_up() -> bool:
	if _meter_room == -1:
		return false
	var entry: Dictionary = _entries[_meter_room]
	return int(entry["state"]) == RoomState.WINDUP


## Seeded windup length in ticks; 0 for a room that has not been activated.
func windup_ticks(room_id: int) -> int:
	if not _entries.has(room_id):
		return 0
	return int((_entries[room_id] as Dictionary).get("windup_ticks", 0))


## True while the bar is on screen but the sweep has not started yet.
func is_previewing() -> bool:
	if _meter_room == -1:
		return false
	var entry: Dictionary = _entries[_meter_room]
	return int(entry["state"]) == RoomState.PREVIEW


## Starts the seeded windup before the timing bar. Only one room can be active
## at a time; taps stay ignored until the preview begins.
func activate(room_id: int, now: int) -> bool:
	if _meter_room != -1 or not is_ready(room_id):
		return false
	var entry: Dictionary = _entries[room_id]
	entry["state"] = RoomState.WINDUP
	entry["meter_tick"] = now
	entry["windup_ticks"] = _next_windup_ticks()
	_meter_room = room_id
	return true


## Resolves the active meter. Returns an empty dictionary during the preview or
## when nothing is active, so an early tap is ignored rather than wasted.
func tap(now: int) -> Dictionary:
	if _meter_room == -1:
		return {}
	var room_id: int = _meter_room
	var entry: Dictionary = _entries[room_id]
	var state: int = int(entry["state"])
	if state == RoomState.WINDUP or state == RoomState.PREVIEW:
		return {}
	_meter_room = -1
	entry["state"] = RoomState.SPENT
	var monster: MonsterState = entry["monster"]
	if monster == null or not monster.is_alive():
		misses += 1
		return _resolution(room_id, BAND_MISS, 0, now)
	var elapsed: int = now - int(entry["meter_tick"]) - PREVIEW_TICKS
	if elapsed < 0 or elapsed >= METER_TICKS:
		misses += 1
		return _resolution(room_id, BAND_MISS, 0, now)
	var distance: int = absi(elapsed - METER_CENTER_TICKS)
	var band: String = BAND_BASELINE
	if distance <= int(entry["perfect_half"]):
		band = BAND_PERFECT
		perfects += 1
	elif distance <= int(entry["good_half"]):
		band = BAND_GOOD
	hits += 1
	var damage: int = damage_for(monster.attack, band)
	return _resolution(room_id, band, damage, now)


## Expires ready windows and meters that were not used. Returns one event per
## room spent this tick so the sim can emit a miss.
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
		elif state == RoomState.WINDUP and room_id == _meter_room:
			var windup_monster: MonsterState = entry["monster"]
			if windup_monster == null or not windup_monster.is_alive():
				entry["state"] = RoomState.SPENT
				_meter_room = -1
				misses += 1
				events.append(_miss_event(room_id, now))
			elif now >= int(entry["meter_tick"]) + int(entry["windup_ticks"]):
				entry["state"] = RoomState.PREVIEW
				entry["meter_tick"] = now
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
				events.append(_miss_event(room_id, now))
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


func monster_for(room_id: int) -> MonsterState:
	if not _entries.has(room_id):
		return null
	return (_entries[room_id] as Dictionary)["monster"] as MonsterState


## 0.0 at the start of the bar, 1.0 at the end. Holds at 0.0 during the preview.
func meter_progress(now: int) -> float:
	if _meter_room == -1:
		return 0.0
	var entry: Dictionary = _entries[_meter_room]
	var state: int = int(entry["state"])
	if state == RoomState.WINDUP or state == RoomState.PREVIEW:
		return 0.0
	var elapsed: int = now - int(entry["meter_tick"]) - PREVIEW_TICKS
	return clampf(float(elapsed) / float(METER_TICKS), 0.0, 1.0)


## 0.0 at activation, 1.0 when the preview bar appears. Read-only view feed.
func windup_progress(now: int) -> float:
	if _meter_room == -1:
		return 0.0
	var entry: Dictionary = _entries[_meter_room]
	if int(entry["state"]) != RoomState.WINDUP:
		return 0.0
	var total: int = maxi(1, int(entry["windup_ticks"]))
	return clampf(float(now - int(entry["meter_tick"])) / float(total), 0.0, 1.0)


## 0.0 at the left edge of the preview bar, 1.0 when the tap sweep starts.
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


## Damage rounds to the nearest integer; perfect is 6.75x a normal hit.
static func damage_for(attack: int, band: String) -> int:
	if attack <= 0 or band == BAND_MISS:
		return 0
	return roundi(float(attack) * DAMAGE_BASE_MULTIPLIER * multiplier_for(band))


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


## One seeded randf() roll per activation: 1..WINDUP_MAX_TICKS (0.03-1 s).
func _next_windup_ticks() -> int:
	var roll: float = _rng.randf()
	return clampi(ceilf(roll * float(WINDUP_MAX_TICKS)), 1, WINDUP_MAX_TICKS)


func _resolution(room_id: int, band: String, damage: int, now: int) -> Dictionary:
	var entry: Dictionary = _entries[room_id]
	var monster: MonsterState = entry["monster"]
	return {
		"tick": now,
		"room_id": room_id,
		"monster_id": 0 if monster == null else monster.instance_id,
		"monster_name": "" if monster == null else monster.display_name,
		"band": band,
		"damage": damage,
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
