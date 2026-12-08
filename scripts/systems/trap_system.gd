class_name TrapSystem
extends RefCounted

## Trap detection and resolution (§9 PLAN.md), stepped between hero movement
## and combat.
##
## Detection is per hero on room entry: a successful roll reveals the trap to
## the whole party, and a revealed trap is stepped around locally (it never
## reroutes the graph). Silent Maw ignores detection entirely. Shared reveals
## clear at raid end; cooldown and vent windows reset at the next raid start.
## Every trap is permanent and cooldown-gated; masterworks are just pricier
## rows. All randomness comes from the run seed.

signal trap_activated(room_id: int, trap_id: String)
signal trap_triggered(room_id: int, trap_id: String, hero_id: int, damage: int)
signal trap_revealed(room_id: int, trap_id: String, hero_id: int)
## Presentation feed for hero-hit VFX; the raid sim re-emits it to the bus.
signal hero_damaged(hero_id: int, room_id: int, damage: int, source: String)
## Mine-style trap: grants gold instead of dealing damage.
signal trap_gold_granted(room_id: int, trap_id: String, hero_id: int, amount: int)

const TICKS_PER_SECOND: int = 30

var graph: DungeonGraph
## Optional module hook owner. Null keeps the base trap damage path unchanged.
var modules: CombatModules = null
var last_event: Dictionary = {}
var traps_triggered_total: int = 0
var trap_damage_total: int = 0
var traps_revealed_total: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## hero_id -> {hero, trap, trap_id, room_id, ticks_left, next_in, damage}
var _poison: Dictionary = {}
var _downed_heroes: Array[HeroState] = []
## Set by RaidSim before each step so room-wide triggers see the live party.
var _active_heroes: Array[HeroState] = []


func _init(p_modules: CombatModules = null) -> void:
	modules = p_modules


## Resets raid-only trap state; every trap starts each raid armed.
func begin_raid(p_graph: DungeonGraph, run_seed: int) -> void:
	graph = p_graph
	_rng.seed = run_seed + 0x7A11
	last_event = {}
	traps_triggered_total = 0
	trap_damage_total = 0
	traps_revealed_total = 0
	_poison.clear()
	_downed_heroes.clear()
	_active_heroes.clear()
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.trap != null:
			room.trap.begin_raid()


## Clears shared reveal state when the raid finishes (before RESULTS/RUN_END),
## so views draw every trap armed again. Cooldowns and vent windows still clear
## at the next [method begin_raid].
func end_raid() -> void:
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.trap != null:
			room.trap.end_raid()


## Rolls detection when a hero crosses a trap room's threshold, then either
## reveals the trap (local dodge) or activates it. Room vents also poison any
## hero that enters while the cloud is still active.
func on_hero_entered(hero: HeroState) -> void:
	if graph == null or hero == null or not hero.is_alive():
		return
	var room: RoomState = graph.get_room(hero.room_id)
	if room == null or room.trap == null:
		return
	var trap: TrapState = room.trap
	var is_mine: bool = trap.def != null and trap.def.damage < 0
	if trap.revealed:
		return
	if trap.active_ticks > 0 and trap.def.is_dot():
		_apply_poison(hero, trap)
		return
	if trap.cooldown_ticks > 0 and not is_mine:
		return
	if not trap.def.undetectable and _rng.randf() < hero.detect:
		trap.revealed = true
		traps_revealed_total += 1
		last_event = {
			"type": "revealed",
			"trap_id": trap.def_id,
			"room_id": room.id,
			"hero_id": hero.id,
		}
		trap_revealed.emit(room.id, trap.def_id, hero.id)
		return
	_activate(trap, room, hero)


## Advances vent durations and poison ticks. Returns nothing; RaidSim drains
## [method take_downed_heroes] after this and hero movement.
func step(tick: int) -> void:
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null or room.trap == null:
			continue
		var trap: TrapState = room.trap
		if trap.cooldown_ticks > 0:
			trap.cooldown_ticks -= 1
		if trap.active_ticks > 0:
			trap.active_ticks -= 1
	_tick_poison(tick)


func take_downed_heroes() -> Array[HeroState]:
	var result: Array[HeroState] = _downed_heroes.duplicate()
	_downed_heroes.clear()
	return result


## Rooms with a vent currently filling the air (gas fog / UI).
func active_room_ids() -> Array[int]:
	var ids: Array[int] = []
	if graph == null:
		return ids
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.trap != null and room.trap.active_ticks > 0:
			ids.append(room_id)
	return ids


func _activate(trap: TrapState, room: RoomState, hero: HeroState) -> void:
	trap.trigger_count += 1
	traps_triggered_total += 1
	var is_mine: bool = trap.def.damage < 0
	if not is_mine:
		trap.cooldown_ticks = trap.def.cooldown_ticks()
	last_event = {
		"type": "activated",
		"trap_id": trap.def_id,
		"room_id": room.id,
		"hero_id": hero.id,
	}
	trap_activated.emit(room.id, trap.def_id)
	# Mine: negative damage is a special case that grants gold instead.
	if is_mine:
		var gold: int = 5
		last_event = {
			"type": "mine",
			"trap_id": trap.def_id,
			"room_id": room.id,
			"hero_id": hero.id,
			"gold": gold,
		}
		trap_gold_granted.emit(room.id, trap.def_id, hero.id, gold)
		trap_triggered.emit(room.id, trap.def_id, hero.id, 0)
		return
	if trap.def.is_dot():
		trap.active_ticks = trap.def.duration_ticks()
		for target in _heroes_in_room(room.id):
			_apply_poison(target, trap)
		return
	_strike(hero, trap, _burst_damage(trap.def, hero))


func _burst_damage(def: TrapDef, hero: HeroState) -> int:
	var damage: int = def.damage
	if def.damage_percent > 0.0:
		damage = maxi(damage, roundi(float(hero.max_hp) * def.damage_percent))
	## Skullsplitter's masterwork flag doubles the resolved burst on one hero.
	if def.double_damage:
		damage *= 2
	return damage


func _apply_poison(hero: HeroState, trap: TrapState) -> void:
	if hero == null or not hero.is_alive():
		return
	if _poison.has(hero.id):
		return
	_poison[hero.id] = {
		"hero": hero,
		"trap": trap,
		"trap_id": trap.def_id,
		"room_id": trap.room_id,
		"ticks_left": trap.def.duration_ticks(),
		"next_in": 0,
		"damage": trap.def.dot_per_second,
	}


func _tick_poison(tick: int) -> void:
	var ids: Array[int] = []
	for hero_id in _poison:
		ids.append(int(hero_id))
	ids.sort()
	for hero_id in ids:
		var entry: Dictionary = _poison[hero_id]
		var hero: HeroState = entry["hero"]
		if hero == null or not hero.is_alive():
			_poison.erase(hero_id)
			continue
		entry["ticks_left"] = int(entry["ticks_left"]) - 1
		entry["next_in"] = int(entry["next_in"]) - 1
		if int(entry["next_in"]) <= 0:
			entry["next_in"] = TICKS_PER_SECOND
			_strike(hero, entry["trap"], int(entry["damage"]), tick)
		if int(entry["ticks_left"]) <= 0:
			_poison.erase(hero_id)


func _strike(hero: HeroState, trap: TrapState, damage: int, tick: int = -1) -> void:
	if hero == null or not hero.is_alive() or damage <= 0:
		return
	var final_damage: int = damage if modules == null else modules.damage_calc(
		damage, trap, hero, "trap"
	)
	var applied: int = mini(final_damage, hero.hp)
	hero.take_damage(applied)
	trap_damage_total += applied
	if applied > 0:
		hero_damaged.emit(hero.id, trap.room_id, applied, "trap")
	if not hero.is_alive() and not _downed_heroes.has(hero):
		_downed_heroes.append(hero)
	last_event = {
		"type": "hit",
		"trap_id": trap.def_id,
		"room_id": trap.room_id,
		"hero_id": hero.id,
		"damage": applied,
		"tick": tick,
	}
	trap_triggered.emit(trap.room_id, trap.def_id, hero.id, applied)


func _heroes_in_room(room_id: int) -> Array[HeroState]:
	var result: Array[HeroState] = []
	if graph == null:
		return result
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return result
	# Heroes are passed in by the sim rather than stored here; RaidSim owns the
	# roster. The poison pass is seeded from whatever is currently in the room.
	for hero in _active_heroes:
		if hero.room_id == room_id and hero.is_active():
			result.append(hero)
	return result


func set_heroes(heroes: Array[HeroState]) -> void:
	_active_heroes = heroes
