class_name RaidSim
extends RefCounted

## Fixed-step raid simulation: heroes path Entrance -> Hoard, fight the monsters
## guarding a room, loot, and teleport out (Â§7 CODE_PLAN.md).
##
## Plain RefCounted, stepped at a fixed 30 Hz; never reads real time. Randomness
## comes only from run-seeded RNGs, so explicit seeds still replay. The scene
## accumulates delta and calls [method step]. Per-tick combat stays local; only
## the signals below leave the sim.

signal raid_finished(summary: Dictionary)
signal hero_downed(hero_id: int, room_id: int)
signal unit_downed(unit_id: int, room_id: int)
signal egg_destroyed(egg_id: int, room_id: int)
signal ultimate_ready(room_id: int)
## The circle phase resolves without damage; the timing bar still follows.
signal ultimate_circle_resolved(room_id: int, circle_band: String, circle_multiplier: float)
signal ultimate_resolved(room_id: int, band: String, damage: int)
signal trap_activated(room_id: int, trap_id: String)
signal trap_triggered(room_id: int, trap_id: String, hero_id: int, damage: int)
signal trap_revealed(room_id: int, trap_id: String, hero_id: int)
signal unit_damaged(unit_id: int, room_id: int, damage: int, source: String)
signal hero_damaged(hero_id: int, room_id: int, damage: int, source: String)
## A cleric's flat heal replaces its attack when a non-cleric ally shares the room.
signal hero_healed(hero_id: int, room_id: int, amount: int)
## Presentation-only facts: emitted for landed hero attacks and each monster's
## passive regen tick; neither is read by the sim or affects its rules.
signal hero_attacked(hero_id: int, room_id: int, def_id: String, is_boss: bool)
## VFX-only: a monster landed an attack (melee or ranged). UnitView uses it to
## start the attack clip; the sim never reads the effect.
signal unit_attacked(unit_id: int, room_id: int, def_id: String)
## VFX-only: a ranged attacker fired at a target. The controller resolves both
## anchors from the live views and draws a projectile; no sim rule reads it.
signal ranged_attacked(
	attacker_kind: String,
	attacker_id: int,
	room_id: int,
	target_kind: String,
	target_id: int,
	style_id: String
)
signal monster_regenerated(unit_id: int, room_id: int, amount: int)
## A shaman's flat heal replaces its attack when a non-shaman monster ally shares
## the room (the monster-side mirror of the cleric's heal).
signal monster_healed(unit_id: int, room_id: int, amount: int)
signal bounty_paid(amount: int, room_id: int, hero_id: int)
signal theft_taken(amount: int, room_id: int, hero_id: int)
signal lock_blocked(hero_id: int, room_id: int)
signal lock_picked(hero_id: int, room_id: int)
signal key_retrieved(hero_id: int, room_id: int)

const TICKS_PER_SECOND: int = 30
const SECONDS_PER_TICK: float = 1.0 / float(TICKS_PER_SECOND)
## Boss waves keep the party at the entrance for six seconds so the boss track
## can establish itself before combat starts. Flagged first-pass tuning (Â§10).
const BOSS_SPAWN_DELAY_TICKS: int = 6 * TICKS_PER_SECOND
const ARRIVAL_EPSILON: float = 0.01
## Wizard lock-pick chance per encounter (Â§4.1). Every other archetype must
## fetch the key.
const LOCK_PICK_PERCENT: int = 25
## A bat waits this long in a room before choosing its next corridor hop.
const ROAM_PAUSE_TICKS: int = 30
## Revealed traps are stepped around locally; this offset keeps heroes off the
## trap centre without changing the room route.
const TRAP_DODGE_OFFSET: Vector2 = Vector2(0.0, 14.0)
## Melee attackers must be within this many pixels of their target; ranged
## attackers can hit any living target in the same room.
const MELEE_RANGE_PX: float = 32.0

var graph: DungeonGraph
var run: DungeonRun
var loot: LootSystem
var heroes: Array[HeroState] = []
var ultimate: RhythmUltimate = null
var traps: TrapSystem = null
## True when this raid should offer the run's one practice ULT (slower circle,
## wider good band). GameState sets it from `DungeonRun.ult_assist_used`;
## direct constructions default off so tests keep the shipped windows.
var ult_assist: bool = false
## Damage hook plus per-run opt-in module overrides. Default construction keeps
## base armor/pierce active without any tuned module data.
var modules: CombatModules = null
var tick: int = 0
## Boss waves start with [constant BOSS_SPAWN_DELAY_TICKS] of held time. During
## the hold only [member tick] advances: heroes sit in [enum HeroState.State.SPAWN]
## and traps, regen, roamers, combat, and finish checks stay frozen. Zero on
## every regular wave.
var spawn_delay_ticks: int = 0
var spawn_hold_ticks: int = 0
var theft_total: int = 0
var bounty_total: int = 0
var escaped_total: int = 0
var kills: int = 0
var monsters_downed_total: int = 0
var eggs_destroyed_total: int = 0
var monster_regen_total: int = 0
var monster_heal_total: int = 0
var hero_heal_total: int = 0
var spawned_total: int = 0
var lock_blocks_total: int = 0
var lock_picks_total: int = 0
var keys_fetched_total: int = 0
var input_log: Array[Dictionary] = []
var last_ultimate: Dictionary = {}
## Most recent circle outcome (tap or too-late timeout), for view feedback.
var last_circle: Dictionary = {}
## Optional per-room ULT target override selected by player input (left/right).
## Overrides the default lowest-HP pick while the chosen hero remains a valid
## living target in that room; invalid overrides fall back to the default.
var ult_target_overrides: Dictionary = {}
var last_error: String = ""

var _downed_hero_ids: Dictionary = {}
var _finished: bool = false
var _roam_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _lock_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _ult_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Seeded source for the wizard's random route (Â§10). Consumed in party order so
## the same run seed replays the same routes.
var _path_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Seeded Mimic lure activation roll.
var _lure_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Deterministic tie-break for target selection when defenders are undamaged.
var _target_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(
	p_graph: DungeonGraph,
	p_run: DungeonRun,
	p_loot: LootSystem,
	p_heroes: Array[HeroState],
	p_modules: Variant = null,
	p_module_data: Dictionary = {},
	p_ult_assist: bool = false
) -> void:
	graph = p_graph
	run = p_run
	loot = p_loot
	heroes = p_heroes
	ult_assist = p_ult_assist
	if p_modules is CombatModules:
		modules = p_modules
	elif p_modules is Dictionary:
		modules = CombatModules.new(p_modules, false, p_module_data)
	else:
		modules = CombatModules.new({}, false)
	traps = TrapSystem.new(modules)
	traps.trap_activated.connect(_on_trap_activated)
	traps.trap_triggered.connect(_on_trap_triggered)
	traps.trap_revealed.connect(_on_trap_revealed)
	traps.hero_damaged.connect(_on_trap_hero_damaged)
	traps.trap_gold_granted.connect(_on_trap_gold_granted)
	for index in heroes.size():
		heroes[index].id = index + 1


## Places every hero at the entrance and routes it to the Hoard. Returns false
## when the board has no corridor path, leaving the sim unstarted.
func start() -> bool:
	last_error = ""
	if _finished or graph == null or run == null or loot == null:
		last_error = "The raid is not ready to start."
		return false
	if heroes.is_empty():
		last_error = "The wave is empty."
		return false
	var route: Array[int] = Pathfinder.find_path(
		graph, DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID
	)
	if route.is_empty():
		last_error = "No corridor path from the entrance to the hoard."
		return false
	tick = 0
	spawn_delay_ticks = (
		BOSS_SPAWN_DELAY_TICKS
		if run != null and not run.endless and WaveSpawner.is_boss_level(run.level)
		else 0
	)
	spawn_hold_ticks = spawn_delay_ticks
	theft_total = 0
	bounty_total = 0
	escaped_total = 0
	kills = 0
	monsters_downed_total = 0
	eggs_destroyed_total = 0
	monster_regen_total = 0
	monster_heal_total = 0
	hero_heal_total = 0
	lock_blocks_total = 0
	lock_picks_total = 0
	keys_fetched_total = 0
	spawned_total = heroes.size()
	input_log.clear()
	last_ultimate = {}
	last_circle = {}
	ult_target_overrides.clear()
	_downed_hero_ids.clear()
	# Same seed + same inputs => the same bat path, lock-pick rolls, and
	# ultimate circles. Every raid starts with bats in their lairs and the lock
	# re-locked.
	_roam_rng.seed = run.run_seed
	_lock_rng.seed = (run.run_seed * 2654435761) ^ 0x10C4
	_ult_rng.seed = (run.run_seed * 1013904223) ^ 0x7A11
	_path_rng.seed = (run.run_seed * 2246822519) ^ 0x51A7
	_lure_rng.seed = (run.run_seed * 3266489917) ^ 0x4D1C
	_target_rng.seed = (run.run_seed * 1597334677) ^ 0xA11C
	if graph != null:
		graph.reset_lock()
	# Base fields are restored and optional overrides copied here, never onto
	# the immutable base defs.
	if modules != null:
		modules.attach_to_raid(graph, heroes)
	ultimate = RhythmUltimate.new(graph, _ult_rng, ult_assist)
	traps.begin_raid(graph, run.run_seed)
	traps.set_heroes(heroes)
	_roll_mimic_lures()
	# Fog-of-knowledge (Option B, 1-room peek): heroes do not know the Hoard
	# location at spawn. They reveal the entrance + adjacent rooms, then pick a
	# local next step by strategy. Once the Hoard is peeked/entered, they route
	# to it with A*. This keeps routes deterministic (seeded RNG) without a
	# global loot magnet.
	for hero in heroes:
		hero.route = [DungeonGraph.ENTRANCE_ID]
		hero.route_index = 0
		hero.prev_room_id = -1
		hero.room_id = DungeonGraph.ENTRANCE_ID
		hero.position_px = graph.room_center_px(DungeonGraph.ENTRANCE_ID)
		hero.state = (
			HeroState.State.SPAWN if spawn_hold_ticks > 0 else HeroState.State.ADVANCE
		)
		hero.theft_gold = 0
		hero.target_unit_id = 0
		hero.target_kind = HeroState.TargetKind.NONE
		hero.attack_cooldown_ticks = 0
		hero.kills = 0
		hero.hp = hero.max_hp
		hero.fetching_key = false
		hero.lock_attempts = 0
		hero.seen_rooms.clear()
		hero.visited_rooms.clear()
		_reveal_around(hero, DungeonGraph.ENTRANCE_ID)
	# Leaders decide first so followers can copy their local next step.
	for hero in heroes:
		if hero.path_strategy == HeroState.STRATEGY_FOLLOW:
			continue
		_ensure_route(hero)
	for hero in heroes:
		if hero.path_strategy != HeroState.STRATEGY_FOLLOW:
			continue
		_ensure_route(hero)
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster == null:
				continue
			monster.begin_raid()
			if monster.roams_between_rooms:
				monster.roam_target_room = -1
				monster.roam_last_room = -1
				monster.roam_pause_ticks = 0
				monster.position_px = graph.room_center_px(monster.room_id)
		# Settled guards start on the shared token row, so melee range is measured
		# from the body the view actually draws. Roamer types keep their centre.
		CombatLayout.stamp_settled_positions(graph, room)
	return true


func step() -> void:
	if _finished:
		return
	tick += 1
	# Boss intro: hold every sim rule so the boss music can establish itself.
	# Only the fixed tick advances; the party leaves SPAWN on the last hold tick.
	if spawn_hold_ticks > 0:
		spawn_hold_ticks -= 1
		if spawn_hold_ticks == 0:
			_release_spawn_hold()
		return
	_advance_ultimate()
	for hero in heroes:
		_step_hero(hero)
	# Traps resolve between movement and combat (Â§7.1): detection happens on
	# entry, then vents/poison tick before the monsters act.
	traps.set_heroes(heroes)
	traps.step(tick)
	_resolve_trap_downs()
	_regen_phase()
	_monster_phase()
	_check_finished()


## True while a boss wave is still holding the party at the entrance.
func spawn_hold_active() -> bool:
	return spawn_hold_ticks > 0


func _release_spawn_hold() -> void:
	for hero in heroes:
		if hero != null and hero.state == HeroState.State.SPAWN:
			hero.state = HeroState.State.ADVANCE


## Advances only the deterministic ULT clock while the timing minigame owns
## screen centre. Heroes, traps, regen, monsters, theft/bounty, and finish
## checks stay frozen; taps still resolve through [method tap_ultimate], so the
## ring/bar can finish without any movement or combat happening behind it.
func step_ultimate_only() -> void:
	if _finished or not is_ultimate_active():
		return
	tick += 1
	_advance_ultimate()


## True while a circle, parked preview, or timing bar is live. The controller
## uses this to freeze movement/damage without freezing the minigame itself.
func is_ultimate_active() -> bool:
	return ultimate != null and ultimate.active_room() >= 0


func is_finished() -> bool:
	return _finished


func summary() -> Dictionary:
	return {
		"tick": tick,
		"heroes": heroes.size(),
		"spawned": spawned_total,
		"escaped": escaped_total,
		"downed": kills,
		"theft": theft_total,
		"bounty": bounty_total,
		"monsters_downed": monsters_downed_total,
		"eggs_destroyed": eggs_destroyed_total,
		"monster_regen": monster_regen_total,
		"monster_heal": monster_heal_total,
		"hero_heal": hero_heal_total,
		"ultimates": 0 if ultimate == null else ultimate.hits,
		"perfects": 0 if ultimate == null else ultimate.perfects,
		"ultimate_misses": 0 if ultimate == null else ultimate.misses,
		"traps_triggered": 0 if traps == null else traps.traps_triggered_total,
		"trap_damage": 0 if traps == null else traps.trap_damage_total,
		"traps_revealed": 0 if traps == null else traps.traps_revealed_total,
		"lock_blocks": lock_blocks_total,
		"lock_picks": lock_picks_total,
		"keys_fetched": keys_fetched_total,
		"modules": {} if modules == null else modules.snapshot(),
	}


## Starts the timing meter for a charged room. Applied at the current tick and
## appended to [member input_log] for deterministic replays.
func activate_ultimate(room_id: int) -> bool:
	if ultimate == null:
		return false
	if not ultimate.activate(room_id, tick):
		return false
	if ultimate.assist_used and run != null:
		# The run's practice rep is spent; a later raid (or a resume) must not
		# hand out a second one.
		run.ult_assist_used = true
	input_log.append({
		"type": "activate",
		"tick": tick,
		"room_id": room_id,
	})
	return true


## First tap locks the circle multiplier (no damage, the bar still runs); the
## second resolves the bar and applies ATK x 3 x circle x band damage to a hero
## in that room. Returns empty when nothing is tappable.
func tap_ultimate() -> Dictionary:
	if ultimate == null:
		return {}
	var result: Dictionary = ultimate.tap(tick)
	if result.is_empty():
		return {}
	var room_id: int = int(result["room_id"])
	if str(result.get("type", "")) == "circle":
		input_log.append(result.duplicate(true))
		last_circle = result.duplicate(true)
		ultimate_circle_resolved.emit(
			room_id, str(result["circle_band"]), float(result["circle_mult"])
		)
		return result
	var band: String = str(result["band"])
	var damage: int = int(result["damage"])
	var hero: HeroState = _hero_target_for_room(room_id)
	result["hero_id"] = 0 if hero == null else hero.id
	if hero != null and damage > 0:
		var final_damage: int = damage if modules == null else modules.damage_calc(
			damage, null, hero, "ultimate"
		)
		result["damage"] = final_damage
		damage = final_damage
		var was_downed: bool = hero.take_damage(final_damage)
		hero_damaged.emit(hero.id, room_id, final_damage, "ultimate")
		if was_downed:
			_down_hero(hero)
	else:
		result["damage"] = 0
		damage = 0
	input_log.append(result.duplicate(true))
	last_ultimate = result.duplicate(true)
	ultimate_resolved.emit(room_id, band, damage)
	return result


func _advance_ultimate() -> void:
	if ultimate == null:
		return
	var events: Array[Dictionary] = ultimate.advance(tick)
	for event in events:
		var room_id: int = int(event["room_id"])
		if str(event.get("type", "")) == "circle":
			# Too late on the circle: no bonus, but the bar still starts.
			input_log.append(event.duplicate(true))
			last_circle = event.duplicate(true)
			ultimate_circle_resolved.emit(
				room_id, str(event["circle_band"]), float(event["circle_mult"])
			)
			continue
		event["hero_id"] = 0
		input_log.append(event.duplicate(true))
		last_ultimate = event.duplicate(true)
		ultimate_resolved.emit(room_id, RhythmUltimate.BAND_MISS, 0)


func _step_hero(hero: HeroState) -> void:
	if not hero.is_active():
		return
	if hero.state == HeroState.State.FIGHT:
		_fight(hero)
		return
	# Another hero picked the lock or fetched the key while this one was already
	# backtracking: head for the Hoard again. Only reroute once the hero is
	# settled in a room â€” rerouting mid-corridor would send it diagonally from
	# its in-between point to the new target, cutting across walls and ignoring
	# corridors. A mid-transit hero finishes the current corridor at the next
	# room centre, then resumes on a later tick.
	if hero.state == HeroState.State.FETCH_KEY and graph.lock_open:
		var settled_room: RoomState = graph.get_room(hero.room_id)
		if settled_room == null or _is_at_room_center(hero, settled_room):
			_resume_advance(hero)
	if (
		hero.state != HeroState.State.ADVANCE
		and hero.state != HeroState.State.FLEE
		and hero.state != HeroState.State.FETCH_KEY
	):
		return
	# A roamer can land in a room after the hero has entered it, so re-check the
	# current room before moving on. In-transit heroes keep walking; a fight only
	# starts once they are settled at the room centre.
	var current_room: RoomState = graph.get_room(hero.room_id)
	if current_room != null:
		if current_room.has_living_defenders():
			if hero.ranged:
				_try_ranged_hero_attack(hero)
			if current_room.has_living_defenders() and _is_at_room_center(hero, current_room):
				_engage(hero)
				return
		# The key is picked up only after the hero deliberately backtracks here.
		if (
			hero.state == HeroState.State.FETCH_KEY
			and hero.room_id == graph.key_room_id
			and _is_at_room_center(hero, current_room)
			and not current_room.has_living_defenders()
		):
			_retrieve_key(hero)
			return
	if hero.route_index + 1 >= hero.route.size():
		if hero.room_id == DungeonGraph.HOARD_ID:
			_loot(hero)
			return
		# Fog route exhausted: pick the next local step from what this hero knows.
		_ensure_route(hero)
		if hero.route_index + 1 >= hero.route.size():
			return
	var target_id: int = hero.route[hero.route_index + 1]
	if (
		graph.has_lock()
		and not graph.lock_open
		and graph.is_lock_edge(hero.room_id, target_id)
	):
		_encounter_lock(hero)
		return
	var target: Vector2 = _room_goal_px(target_id)
	var move_goal: Vector2 = target
	var move_goal_room_id: int = target_id
	var cutting_through: bool = false
	if (
		_is_empty_passthrough_room(hero, target_id)
		and hero.route_index + 2 < hero.route.size()
	):
		var after_id: int = int(hero.route[hero.route_index + 2])
		var after_edge := Vector2i(mini(target_id, after_id), maxi(target_id, after_id))
		var lock_blocks_after: bool = (
			graph.has_lock()
			and not graph.lock_open
			and after_edge == graph.lock_edge
		)
		if not lock_blocks_after:
			move_goal = _room_goal_px(after_id)
			move_goal_room_id = after_id
			cutting_through = true
	var step_px: float = hero.speed_tiles * DungeonGraph.TILE_SIZE * SECONDS_PER_TICK
	hero.position_px = hero.position_px.move_toward(move_goal, step_px)
	# When cutting straight through an empty room, register entry as soon as the
	# hero crosses into it so reveal/triggers/room state stay deterministic.
	if cutting_through and hero.room_id != target_id and graph.room_rect_px(target_id).has_point(hero.position_px):
		hero.route_index += 1
		hero.prev_room_id = hero.room_id
		hero.room_id = target_id
		_reveal_around(hero, target_id)
		_on_room_entered(hero)
		if not hero.is_active() or hero.state != HeroState.State.ADVANCE:
			return
	if hero.position_px.distance_to(move_goal) > ARRIVAL_EPSILON:
		# A ranged hero shares the room geometrically as soon as its token crosses
		# the doorway, so it opens fire while still walking to the room centre.
		# Melee heroes wait for the room-centre engagement below.
		if not cutting_through and hero.ranged and hero.room_id != target_id:
			var next_room: RoomState = graph.get_room(target_id)
			if (
				next_room != null
				and next_room.has_living_defenders()
				and graph.room_rect_px(target_id).has_point(hero.position_px)
			):
				_try_ranged_hero_attack(hero, next_room)
		return
	hero.position_px = move_goal
	if cutting_through:
		if hero.room_id != target_id:
			hero.route_index += 1
			hero.prev_room_id = hero.room_id
			hero.room_id = target_id
			_reveal_around(hero, target_id)
			_on_room_entered(hero)
			if not hero.is_active() or hero.state != HeroState.State.ADVANCE:
				return
		hero.route_index += 1
		hero.prev_room_id = hero.room_id
		hero.room_id = move_goal_room_id
		_reveal_around(hero, move_goal_room_id)
		_on_room_entered(hero)
		return
	hero.route_index += 1
	hero.prev_room_id = hero.room_id
	hero.room_id = target_id
	_reveal_around(hero, target_id)
	_on_room_entered(hero)


## One hero's route for its archetype strategy (Â§10). A follower copies the
## party's route only at raid start; later legs (key run, Hoard resume) use the
## standard avoiding route because the leader may be elsewhere in the dungeon.
## 1 mimic = 50% chance to lure, 4+ = guaranteed. Rolled once per raid (seeded).
func _roll_mimic_lures() -> void:
	if graph == null:
		return
	var mimics: Array[MonsterState] = []
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster != null and monster.draws_heroes:
				mimics.append(monster)
	if mimics.is_empty():
		return
	var count: int = mimics.size()
	var chance: float = 1.0 if count >= 4 else clampf(0.5 + float(count - 1) * (0.5 / 3.0), 0.0, 1.0)
	var active: bool = _lure_rng.randf() < chance
	for mimic in mimics:
		mimic.lure_active = active


## Fog-of-knowledge (Option B, 1-room peek): mark the current room and its
## corridor neighbors as seen. Content of peeked neighbors is "visible" for the
## next local choice, but the Hoard is only known once peeked/entered.
func _reveal_around(hero: HeroState, room_id: int) -> void:
	if hero == null or graph == null:
		return
	hero.seen_rooms[room_id] = true
	hero.visited_rooms[room_id] = int(hero.visited_rooms.get(room_id, 0)) + 1
	for n in graph.corridor_neighbors(room_id):
		hero.seen_rooms[n] = true


func _hoard_seen(hero: HeroState) -> bool:
	return hero != null and hero.seen_rooms.has(DungeonGraph.HOARD_ID)


func _key_seen(hero: HeroState) -> bool:
	return hero != null and graph != null and graph.has_lock() and hero.seen_rooms.has(graph.key_room_id)


## Ensures the hero has a route to follow. When the Hoard (or key, while
## fetching) is seen, route by A* to that known target. Otherwise pick one local
## next room based on 1-room peek visibility and strategy (no global loot pull).
func _ensure_route(hero: HeroState) -> void:
	if hero == null or graph == null or not hero.is_active():
		return
	# If the current route still has a next step, keep it unless knowledge changed
	# the goal (handled by callers on lock/key events).
	if hero.route_index + 1 < hero.route.size():
		return
	var from_id: int = hero.room_id
	var blocked: Vector2i = graph.lock_edge if (graph.has_lock() and not graph.lock_open) else DungeonGraph.INVALID_EDGE
	var goal_id: int = -1
	if hero.fetching_key:
		if graph.lock_open:
			hero.fetching_key = false
		elif _key_seen(hero):
			goal_id = graph.key_room_id
	else:
		if _hoard_seen(hero):
			goal_id = DungeonGraph.HOARD_ID
	if goal_id >= 0:
		var path: Array[int] = _route_for(hero, from_id, goal_id, blocked)
		if path.is_empty() and blocked != DungeonGraph.INVALID_EDGE:
			# Known goal is behind the locked door: walk to the door, then handle it.
			var through_lock: Array[int] = _route_for(hero, from_id, goal_id, DungeonGraph.INVALID_EDGE)
			if through_lock.size() >= 2:
				var trimmed: Array[int] = [int(through_lock[0])]
				for i in range(1, through_lock.size()):
					var a: int = int(through_lock[i - 1])
					var b: int = int(through_lock[i])
					trimmed.append(b)
					var pair := Vector2i(mini(a, b), maxi(a, b))
					if pair == blocked:
						break
				hero.route = trimmed
				hero.route_index = 0
				return
			hero.route = [from_id]
			hero.route_index = 0
			return
		hero.route = path
		hero.route_index = 0
		return
	var next_id: int = -1
	# Option B fog: when the goal is still unknown, walk toward the nearest
	# unvisited frontier (BFS over seen rooms) instead of bouncing locally.
	# Follow keeps its copy-leader behavior; frontier is the fallback for others.
	var goal_unknown: bool = (
		(hero.fetching_key and not _key_seen(hero))
		or ((not hero.fetching_key) and not _hoard_seen(hero))
	)
	if goal_unknown and hero.path_strategy != HeroState.STRATEGY_FOLLOW:
		next_id = _frontier_step(hero, from_id, blocked)
	if next_id < 0:
		next_id = _pick_local_next_room(hero, from_id, blocked)
	if next_id < 0:
		# Dead end / fully blocked: stay put (fight/loot handlers may resolve it).
		hero.route = [from_id]
		hero.route_index = 0
		return
	hero.route = [from_id, next_id]
	hero.route_index = 0


## Local 1-peek choice. Candidates are corridor neighbors not blocked by the
## closed lock. Preference: unseen frontier first, then least-recently visited,
## with strategy-specific content bias from peeked room contents.
func _pick_local_next_room(hero: HeroState, from_id: int, blocked: Vector2i) -> int:
	var options: Array[int] = []
	for next_id in graph.corridor_neighbors(from_id):
		if blocked != DungeonGraph.INVALID_EDGE:
			var pair := Vector2i(mini(from_id, next_id), maxi(from_id, next_id))
			if pair == blocked:
				continue
		options.append(next_id)
	if options.is_empty():
		return -1
	var came_from: int = _came_from_room(hero)
	if came_from >= 0 and options.size() > 1:
		var forward: Array[int] = []
		for option in options:
			if option != came_from:
				forward.append(option)
		if not forward.is_empty():
			options = forward

	# No unseen frontier ahead: keep came_from out unless it is the only option
	# (dead end). This prevents immediate A<->B backtracking loops.

	# Strategy-driven pick.
	if hero.path_strategy == HeroState.STRATEGY_RANDOM:
		return _pick_weighted_local(graph, options, hero, _path_rng)
	if hero.path_strategy == HeroState.STRATEGY_FOLLOW:
		# Follow: copy leader's current next step if valid, else random local.
		var leader_next: int = _leader_next_room(hero, options)
		if leader_next >= 0:
			return leader_next
		return _pick_weighted_local(graph, options, hero, _path_rng)
	# seek / avoid: score deterministically, break ties by lowest room id.
	var best_id: int = int(options[0])
	var best_score: int = -2147483648
	for option in options:
		var opt_id: int = int(option)
		var unseen: bool = not hero.visited_rooms.has(opt_id)
		var score: int = _local_room_score(hero, opt_id, unseen)
		if score > best_score or (score == best_score and opt_id < best_id):
			best_score = score
			best_id = opt_id
	return best_id


func _came_from_room(hero: HeroState) -> int:
	if hero != null and hero.prev_room_id >= 0:
		return int(hero.prev_room_id)
	if hero.route.size() >= 2 and hero.route_index >= 1:
		return int(hero.route[hero.route_index - 1])
	return -1


func _leader_next_room(follower: HeroState, options: Array[int]) -> int:
	for other in heroes:
		if other == null or other == follower:
			continue
		if other.path_strategy == HeroState.STRATEGY_FOLLOW:
			continue
		# If leader already has a chosen next room and it's valid here, copy it.
		if other.route_index + 1 < other.route.size():
			var candidate: int = int(other.route[other.route_index + 1])
			if options.has(candidate):
				return candidate
		# Or if leader is currently in an adjacent option room, follow there.
		if options.has(other.room_id):
			return other.room_id
	return -1


func _edge_blocked(a: int, b: int, blocked: Vector2i) -> bool:
	if blocked == DungeonGraph.INVALID_EDGE:
		return false
	return Vector2i(mini(a, b), maxi(a, b)) == blocked


func _has_unseen_neighbor(hero: HeroState, room_id: int, blocked: Vector2i) -> bool:
	if hero == null or graph == null:
		return false
	for n in graph.corridor_neighbors(room_id):
		if _edge_blocked(room_id, n, blocked):
			continue
		if not hero.visited_rooms.has(n):
			return true
	return false


func _local_room_score(hero: HeroState, option: int, unseen: bool) -> int:
	var room: RoomState = graph.get_room(option)
	var visit_count: int = int(hero.visited_rooms.get(option, 0))
	var score: int = 0
	if unseen:
		score += 100
	else:
		score -= 40 + 25 * (visit_count - 1)
		# Light anti-bounce: avoid immediately stepping back unless forced.
		if hero.prev_room_id == option:
			score -= 15
	if room != null:
		var revealed_trap: bool = room.trap != null and room.trap.revealed
		if hero.path_strategy == HeroState.STRATEGY_SEEK:
			if room.has_living_monsters() or room.has_baited_monster() or room.has_innate_lure_monster():
				score += 30
			if revealed_trap:
				score -= 50
			elif room.has_trap():
				score -= 2
		else:
			# avoid (and default): dodge guards, accept empty/traps.
			if room.has_living_monsters():
				score -= 30
			if room.has_baited_monster() or room.has_innate_lure_monster():
				score -= 10
			if revealed_trap:
				score -= 50
			elif room.has_trap():
				score -= 2
	if unseen:
		# Small seeded jitter among equals to avoid total lockstep, deterministic.
		score += int(_path_rng.randi() % 3)
	return score


func _pick_unseen_neighbor(hero: HeroState, from_id: int, blocked: Vector2i) -> int:
	var options: Array[int] = []
	for n in graph.corridor_neighbors(from_id):
		if _edge_blocked(from_id, n, blocked):
			continue
		if not hero.visited_rooms.has(n):
			options.append(n)
	if options.is_empty():
		return -1
	var best_id: int = int(options[0])
	var best_score: int = -2147483648
	for option in options:
		var score: int = _local_room_score(hero, int(option), true)
		if score > best_score or (score == best_score and int(option) < best_id):
			best_score = score
			best_id = int(option)
	return best_id


## BFS over seen rooms to the nearest room bordering an unvisited passable
## neighbor. Returns the first step from from_id toward that frontier, so fog
## exploration makes progress instead of oscillating between familiar rooms.
func _frontier_step(hero: HeroState, from_id: int, blocked: Vector2i) -> int:
	if hero == null or graph == null:
		return -1
	var queue: Array[int] = [from_id]
	var came: Dictionary = {from_id: -1}
	var target: int = -1
	var head: int = 0
	while head < queue.size():
		var cur: int = int(queue[head])
		head += 1
		if _has_unseen_neighbor(hero, cur, blocked):
			target = cur
			break
		for n in graph.corridor_neighbors(cur):
			if came.has(n):
				continue
			if _edge_blocked(cur, n, blocked):
				continue
			# Traverse known/seen rooms; avoid leaking fully unknown layout.
			if not hero.seen_rooms.has(n) and n != from_id:
				continue
			came[n] = cur
			queue.append(n)
	if target < 0:
		return -1
	if target == from_id:
		return _pick_unseen_neighbor(hero, from_id, blocked)
	var cur: int = target
	var guard: int = 0
	while int(came.get(cur, -1)) != from_id and int(came.get(cur, -1)) != -1 and guard < 64:
		cur = int(came[cur])
		guard += 1
	if int(came.get(cur, -1)) == from_id:
		return cur
	return -1


func _pick_weighted_local(
	g: DungeonGraph, options: Array[int], hero: HeroState, rng: RandomNumberGenerator
) -> int:
	var total: int = 0
	var weights: Array[int] = []
	for option in options:
		var room: RoomState = g.get_room(int(option)) if g != null else null
		var visit_count: int = int(hero.visited_rooms.get(option, 0))
		var unseen: bool = visit_count <= 0
		var weight: int = 4 if unseen else maxi(1, 2 - visit_count)
		if room != null:
			# Discovered traps are strongly avoided; backtracking stays possible.
			if room.trap != null and room.trap.revealed:
				weight -= 3
			# Mild content bias for random walkers (they still wander).
			if room.has_innate_lure_monster():
				weight += 6
			elif room.has_baited_monster():
				weight += 2
		weights.append(maxi(1, weight))
		total += maxi(1, weight)
	var roll: int = rng.randi_range(1, maxi(1, total))
	var running: int = 0
	for index in range(options.size()):
		running += int(weights[index])
		if roll <= running:
			return int(options[index])
	return int(options[options.size() - 1])


func _route_for(
	hero: HeroState,
	from_id: int,
	to_id: int,
	blocked_edge: Vector2i = DungeonGraph.INVALID_EDGE
) -> Array[int]:
	# When routing to a known goal (Hoard seen, or key seen), use A* over the
	# real graph. Strategy still flavors the cost (seek/avoid/random) so hero
	# identity remains visible even after discovery.
	if hero.path_strategy == HeroState.STRATEGY_RANDOM:
		# Random still wanders, but bounded and must reach the known goal.
		return Pathfinder.find_random_path(
			graph, from_id, to_id, _path_rng, blocked_edge
		)
	if hero.path_strategy == HeroState.STRATEGY_SEEK:
		return Pathfinder.find_path(
			graph, from_id, to_id, blocked_edge, HeroState.STRATEGY_SEEK
		)
	return Pathfinder.find_path(graph, from_id, to_id, blocked_edge)


## The hero is at the last room before the locked door. Wizards roll their 25%
## pick once; a success opens the door for the raid. Everyone else â€” and a wizard
## who fails â€” walks back to the Key Room and then re-runs the gauntlet. Bosses
## never pick, even when their base archetype is a wizard (Â§15).
func _encounter_lock(hero: HeroState) -> void:
	lock_blocks_total += 1
	lock_blocked.emit(hero.id, hero.room_id)
	if hero.def_id == HeroState.WIZARD and not hero.is_boss:
		hero.lock_attempts += 1
		if _lock_rng.randi_range(1, 100) <= LOCK_PICK_PERCENT:
			graph.lock_open = true
			lock_picks_total += 1
			lock_picked.emit(hero.id, hero.room_id)
			# Door opened for the whole party; fetching heroes can resume.
			for other in heroes:
				if other == null or not other.is_active():
					continue
				if other.fetching_key:
					other.fetching_key = false
					other.route = [other.room_id]
					other.route_index = 0
			hero.fetching_key = false
			hero.route = [hero.room_id]
			hero.route_index = 0
			_ensure_route(hero)
			return
	# No pick: backtrack/fetch key. Under fog, only route to key if seen.
	hero.fetching_key = true
	hero.state = HeroState.State.FETCH_KEY
	hero.route = [hero.room_id]
	hero.route_index = 0
	if hero.room_id == graph.key_room_id and not graph.key_taken:
		_retrieve_key(hero)
		return
	_ensure_route(hero)
	# If key is known but unreachable (should not happen on valid board), fail open.
	if hero.route.size() <= 1 and _key_seen(hero):
		push_error("RaidSim: the Key Room is unreachable from room %d." % hero.room_id)
		graph.lock_open = true
		_resume_advance(hero)


## Picks up the key and turns the hero back toward the Hoard. The lock opens for
## the whole party, so other backtrackers resume on their next step.
func _retrieve_key(hero: HeroState) -> void:
	if graph == null or hero == null:
		return
	graph.lock_open = true
	graph.key_taken = true
	keys_fetched_total += 1
	key_retrieved.emit(hero.id, hero.room_id)
	# Refresh everyone who was fetching so they don't keep targeting the key.
	# Mid-corridor heroes keep their current corridor leg and reroute only once
	# they reach the next room centre (see _step_hero) to avoid cutting walls.
	for other in heroes:
		if other == null or not other.is_active() or not other.fetching_key:
			continue
		other.fetching_key = false
		var other_room: RoomState = graph.get_room(other.room_id)
		if other_room != null and not _is_at_room_center(other, other_room):
			continue
		other.route = [other.room_id]
		other.route_index = 0
	_resume_advance(hero)
	# The key room is not the Hoard, so a valid board always has a route from
	# here once the door is open (or at least local options exist).
	if hero.route.size() <= 1 and _hoard_seen(hero):
		push_error("RaidSim: the Hoard is unreachable from the Key Room.")


## Recomputes a route to the Hoard from the hero's current room. The lock is
## treated as passable because the caller only runs after it has opened.
func _resume_advance(hero: HeroState) -> void:
	# Door is open now. Under fog, only route directly to the Hoard if it has
	# been seen; otherwise resume local exploration.
	hero.fetching_key = false
	hero.state = HeroState.State.ADVANCE
	hero.route = [hero.room_id]
	hero.route_index = 0
	_reveal_around(hero, hero.room_id)
	_ensure_route(hero)


func _on_room_entered(hero: HeroState) -> void:
	var room: RoomState = graph.get_room(hero.room_id)
	if room == null:
		return
	# Fog reveal happens on entry (also done by movement step, safe to repeat).
	_reveal_around(hero, hero.room_id)
	if traps != null:
		traps.set_heroes(heroes)
		traps.on_hero_entered(hero)
		_resolve_trap_downs()
		if not hero.is_active():
			return
	# A revealed trap never triggers: the hero steps around it locally, inside
	# the same room, and the graph route is unchanged (A9).
	if room.trap != null and room.trap.revealed:
		hero.position_px = _room_goal_px(room.id)
	if room.has_living_defenders():
		if hero.ranged:
			_try_ranged_hero_attack(hero)
		if room.has_living_defenders():
			_engage(hero)
			# Eggs are fragile incubating defenders, not ultimate carriers: only a living guard
			# charges the rhythm window (A10).
			if (
				ultimate != null
				and room.has_living_monsters()
				and ultimate.charge(hero.room_id, tick)
			):
				ultimate_ready.emit(hero.room_id)
			return
	if hero.state == HeroState.State.FETCH_KEY and hero.room_id == graph.key_room_id and not graph.key_taken:
		_retrieve_key(hero)
		return
	if hero.room_id == DungeonGraph.HOARD_ID:
		_loot(hero)
		return
	# If knowledge now reveals a goal, refresh local routing.
	if hero.route_index + 1 >= hero.route.size():
		_ensure_route(hero)
	elif hero.fetching_key and _key_seen(hero):
		hero.route = [hero.room_id]
		hero.route_index = 0
		_ensure_route(hero)
	elif not hero.fetching_key and _hoard_seen(hero):
		# Replan toward known hoard (keeps strategy flavor via _route_for).
		var blocked: Vector2i = graph.lock_edge if (graph.has_lock() and not graph.lock_open) else DungeonGraph.INVALID_EDGE
		var path: Array[int] = _route_for(hero, hero.room_id, DungeonGraph.HOARD_ID, blocked)
		if path.is_empty() and blocked != DungeonGraph.INVALID_EDGE:
			var through_lock: Array[int] = _route_for(hero, hero.room_id, DungeonGraph.HOARD_ID, DungeonGraph.INVALID_EDGE)
			if through_lock.size() >= 2:
				var trimmed: Array[int] = [int(through_lock[0])]
				for i in range(1, through_lock.size()):
					var a: int = int(through_lock[i - 1])
					var b: int = int(through_lock[i])
					trimmed.append(b)
					var pair := Vector2i(mini(a, b), maxi(a, b))
					if pair == blocked:
						break
				hero.route = trimmed
				hero.route_index = 0
			else:
				hero.route = [hero.room_id]
				hero.route_index = 0
		elif not path.is_empty():
			hero.route = path
			hero.route_index = 0


func _room_goal_px(room_id: int) -> Vector2:
	var goal: Vector2 = graph.room_center_px(room_id)
	var room: RoomState = graph.get_room(room_id)
	if room != null and room.trap != null and room.trap.revealed:
		goal += TRAP_DODGE_OFFSET
	return goal


func _engage(hero: HeroState) -> void:
	hero.state = HeroState.State.FIGHT
	hero.target_unit_id = 0
	hero.target_kind = HeroState.TargetKind.NONE


func _is_at_room_center(hero: HeroState, room: RoomState) -> bool:
	return hero.position_px.distance_to(_room_goal_px(room.id)) <= ARRIVAL_EPSILON


## Empty rooms can be crossed in a straight line (no center stop/spread) as long
## as they have no defender/trap and are not a destination the hero must stop in.
func _is_empty_passthrough_room(hero: HeroState, room_id: int) -> bool:
	if hero == null or graph == null:
		return false
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return false
	if room_id == DungeonGraph.HOARD_ID:
		return false
	if hero.state == HeroState.State.FETCH_KEY and room_id == graph.key_room_id:
		return false
	if room.has_living_defenders():
		return false
	# Keep trapped rooms on the normal center path so reveal/trigger/dodge stays stable.
	if room.trap != null:
		return false
	return true


func _fight(hero: HeroState) -> void:
	var room: RoomState = graph.get_room(hero.room_id)
	if room == null:
		_post_fight_state(hero)
		return
	# A cleric with a non-cleric ally in this room spends its attack tick healing
	# instead. The room still charges the ultimate, but no defender takes damage.
	# After many heal actions, attack instead to avoid softlock.
	var heal_targets: Array[HeroState] = []
	if hero.is_cleric() and hero.heal_actions < HeroState.MAX_HEAL_ACTIONS:
		heal_targets = cleric_heal_targets(hero)
	var target: Variant = null
	if heal_targets.is_empty():
		target = _target_for_hero(room, hero)
		if target == null:
			_post_fight_state(hero)
			return
		if not _is_in_attack_range(
			hero.ranged, hero.position_px, _target_combat_pos(target, room)
		):
			# Melee attackers close in; ranged attackers never take this branch.
			hero.attack_cooldown_ticks = maxi(hero.attack_cooldown_ticks, 1)
			var step_px: float = (
				hero.speed_tiles * DungeonGraph.TILE_SIZE * SECONDS_PER_TICK
			)
			hero.position_px = hero.position_px.move_toward(
				_target_combat_pos(target, room), step_px
			)
			return
	hero.attack_cooldown_ticks -= 1
	if hero.attack_cooldown_ticks > 0:
		return
	hero.attack_cooldown_ticks = _interval_ticks(hero.attack_interval_s)
	if not heal_targets.is_empty():
		_apply_cleric_heal(room, hero, heal_targets)
		if target == null or not room.has_living_defenders():
			_post_fight_state(hero)
		return
	_perform_hero_attack(hero, room, target)
	if not room.has_living_defenders():
		_post_fight_state(hero)


## Every living non-cleric in the cleric's room. Excludes the cleric itself, so
## two clerics never heal each other, and excludes exited/downed heroes.
func cleric_heal_targets(cleric: HeroState) -> Array[HeroState]:
	var targets: Array[HeroState] = []
	if cleric == null or not cleric.is_cleric() or not cleric.is_active():
		return targets
	for ally in heroes:
		if (
			ally == null or ally == cleric or ally.is_cleric()
			or not ally.is_active() or not ally.is_alive()
			or ally.room_id != cleric.room_id
		):
			continue
		targets.append(ally)
	return targets


## Flat ATK heal per ally, capped by [method HeroState.apply_heal]. The actual
## restored HP is what the summary and the VFX-only fact report.
func _apply_cleric_heal(
	room: RoomState, cleric: HeroState, targets: Array[HeroState]
) -> void:
	if cleric != null:
		cleric.heal_actions += 1
		# Presentation cue: healing uses the same action beat as an attack.
		hero_attacked.emit(cleric.id, room.id, cleric.def_id, cleric.is_boss)
	for ally in targets:
		var amount: int = ally.apply_heal(cleric.attack)
		if amount <= 0:
			continue
		hero_heal_total += amount
		hero_healed.emit(ally.id, room.id, amount)


## Resolves the hero's explicit target kind first. Monster and egg instance ids
## both start at 1, so the kind is required to avoid cross-targeting.
func _target_for_hero(room: RoomState, hero: HeroState) -> Variant:
	var target: Variant = null
	if hero.target_kind == HeroState.TargetKind.MONSTER:
		target = _monster_by_id(room, hero.target_unit_id)
	elif hero.target_kind == HeroState.TargetKind.EGG:
		target = _egg_by_id(room, hero.target_unit_id)
	if target != null and _target_is_valid(target):
		return target
	var pick: Dictionary = _lowest_hp_defender(room)
	hero.target_kind = int(pick.get("kind", HeroState.TargetKind.NONE))
	hero.target_unit_id = int(pick.get("id", 0))
	return pick.get("unit", null)


func _target_is_valid(target: Variant) -> bool:
	if target is EggState:
		return (target as EggState).is_alive()
	if target is MonsterState:
		var monster: MonsterState = target
		return monster.is_alive() and not monster.is_roaming()
	return false


## Ranged heroes fire while moving through a room: same-room, no FIGHT state.
## The shared cooldown and [method _perform_hero_attack] keep this identical to
## the in-combat path apart from the room-centre engagement gate. [param room]
## lets the doorway approach fire into the room being entered before the sim
## moves the hero's `room_id` there; it defaults to the hero's current room.
func _try_ranged_hero_attack(hero: HeroState, room: RoomState = null) -> void:
	if not hero.ranged or not hero.is_active() or hero.state == HeroState.State.FIGHT:
		return
	if room == null:
		room = graph.get_room(hero.room_id)
	if room == null or not room.has_living_defenders():
		return
	var target: Variant = _target_for_hero(room, hero)
	if target == null:
		return
	hero.attack_cooldown_ticks -= 1
	if hero.attack_cooldown_ticks > 0:
		return
	hero.attack_cooldown_ticks = _interval_ticks(hero.attack_interval_s)
	_perform_hero_attack(hero, room, target)
	if not room.has_living_defenders():
		_post_fight_state(hero)


func _perform_hero_attack(hero: HeroState, room: RoomState, target: Variant) -> void:
	hero_attacked.emit(hero.id, room.id, hero.def_id, hero.is_boss)
	if hero.ranged:
		var ranged_target_kind: String = "egg" if target is EggState else "monster"
		ranged_attacked.emit(
			"hero", hero.id, room.id, ranged_target_kind,
			int(target.instance_id), hero.def_id
		)
	var damage: int = hero.attack if modules == null else modules.damage_calc(
		hero.attack, hero, target, "hero_attack"
	)
	if target is EggState:
		var egg: EggState = target
		if egg.is_alive() and damage > 0:
			unit_damaged.emit(egg.instance_id, room.id, damage, "hero")
		if not egg.take_damage(damage):
			return
		room.eggs.erase(egg)
		eggs_destroyed_total += 1
		hero.target_unit_id = 0
		hero.target_kind = HeroState.TargetKind.NONE
		egg_destroyed.emit(egg.instance_id, room.id)
	else:
		var monster: MonsterState = target
		if monster.is_alive() and damage > 0:
			unit_damaged.emit(monster.instance_id, room.id, damage, "hero")
		if not monster.take_damage(damage):
			return
		monsters_downed_total += 1
		hero.kills += 1
		hero.target_unit_id = 0
		hero.target_kind = HeroState.TargetKind.NONE
		unit_downed.emit(monster.instance_id, monster.room_id)


## After combat, a key-fetcher resumes the backtrack instead of walking to the
## Hoard as if the lock had never blocked it.
## Snap back to the room goal: melee combat can displace a hero toward a target,
## which would break center-based key pickup / reroute checks and leave them stuck.
## Only a hero that was actually fighting here is displaced â€” a ranged hero that
## clears the room ahead while still walking in keeps its travel position, or it
## would teleport backwards to the room it just left.
func _post_fight_state(hero: HeroState) -> void:
	if hero.state == HeroState.State.FIGHT and graph != null:
		hero.position_px = _room_goal_px(hero.room_id)
	hero.state = (
		HeroState.State.FETCH_KEY if hero.fetching_key else HeroState.State.ADVANCE
	)


## Passive self-heal (Â§5): once per second, every living monster regains its
## roster regen, capped at max HP. Fractional HP carries inside MonsterState.
func _regen_phase() -> void:
	if tick % TICKS_PER_SECOND != 0:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster == null:
				continue
			var healed: int = monster.apply_regen_second()
			if healed > 0:
				monster_regen_total += healed
				monster_regenerated.emit(monster.instance_id, room_id, healed)


func _monster_phase() -> void:
	_move_roamers()
	_plan_roamers()
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			_step_monster(monster, room)


## Advances every bat that is currently in flight. On arrival the instance moves
## from the source room's array to the target's, so room targeting sees it in
## exactly one place; the flight itself is untargetable.
func _move_roamers() -> void:
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters.duplicate():
			if monster == null or not monster.is_alive() or not monster.is_roaming():
				continue
			_step_roamer_flight(monster, room)


func _step_roamer_flight(monster: MonsterState, room: RoomState) -> void:
	var target: RoomState = graph.get_room(monster.roam_target_room)
	if target == null:
		monster.roam_target_room = -1
		return
	# A hero can enter the corridor after takeoff. A bat that would pass that
	# hero mid-corridor returns to its current room and fights there instead.
	if _roam_corridor_has_hero(monster.room_id, target.id):
		_hold_roamer_in_room(monster, room)
		return
	var target_px: Vector2 = graph.room_center_px(target.id)
	var step_px: float = monster.speed_tiles * DungeonGraph.TILE_SIZE * SECONDS_PER_TICK
	monster.position_px = monster.position_px.move_toward(target_px, step_px)
	if monster.position_px.distance_to(target_px) > ARRIVAL_EPSILON:
		return
	room.monsters.erase(monster)
	monster.room_id = target.id
	monster.position_px = target_px
	if not target.monsters.has(monster):
		target.monsters.append(monster)
	monster.roam_last_room = room.id
	monster.roam_target_room = -1
	monster.roam_pause_ticks = ROAM_PAUSE_TICKS


## Settled roamers hold position while a hero shares the room, then pick another
## corridor-linked unlocked room after a pause. The run seed drives the choice.
func _plan_roamers() -> void:
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster == null or not monster.is_alive():
				continue
			if not monster.roams_between_rooms or monster.is_roaming():
				continue
			if _hero_target_for_room(room.id) != null:
				monster.roam_pause_ticks = ROAM_PAUSE_TICKS
				continue
			# A hero already walking an incident corridor is about to meet the
			# bat at its doorway. Hold the hop so the fight happens in the room.
			if _hero_uses_incident_corridor(room.id):
				monster.roam_pause_ticks = ROAM_PAUSE_TICKS
				continue
			if monster.roam_pause_ticks > 0:
				monster.roam_pause_ticks -= 1
				continue
			var next_room: int = _choose_roam_target(monster)
			if next_room < 0:
				continue
			monster.roam_last_room = room.id
			monster.roam_target_room = next_room


## Picks a random corridor-linked unlocked room, preferring not to reverse the
## last hop unless the lair is a dead end. Corridors already carrying a hero are
## skipped so the bat never chooses a hop that would pass by that hero.
func _choose_roam_target(monster: MonsterState) -> int:
	var options: Array[int] = []
	for neighbor_id in graph.corridor_neighbors(monster.room_id):
		var room: RoomState = graph.get_room(neighbor_id)
		if room == null or not room.unlocked:
			continue
		if _roam_corridor_has_hero(monster.room_id, neighbor_id):
			continue
		options.append(neighbor_id)
	if options.size() > 1:
		options.erase(monster.roam_last_room)
	if options.is_empty():
		return -1
	return options[_roam_rng.randi_range(0, options.size() - 1)]


## A bat in flight keeps its source room as [member MonsterState.room_id], so an
## aborted hop settles it back there with a fresh pause. Presentation reads the
## settled token row instead of the flight position.
func _hold_roamer_in_room(monster: MonsterState, room: RoomState) -> void:
	monster.position_px = graph.room_center_px(room.id)
	monster.roam_target_room = -1
	monster.roam_pause_ticks = ROAM_PAUSE_TICKS


## True while any active hero is walking the corridor between the two rooms.
## A hero settled at a room centre is not in the corridor; its room fight is
## handled by [method _hero_target_for_room] instead.
func _roam_corridor_has_hero(room_a: int, room_b: int) -> bool:
	for hero in heroes:
		if _hero_uses_corridor(hero, room_a, room_b):
			return true
	return false


func _hero_uses_incident_corridor(room_id: int) -> bool:
	for neighbor_id in graph.corridor_neighbors(room_id):
		if _roam_corridor_has_hero(room_id, neighbor_id):
			return true
	return false


func _hero_uses_corridor(hero: HeroState, room_a: int, room_b: int) -> bool:
	if not hero.is_active() or hero.route_index + 1 >= hero.route.size():
		return false
	var from_id: int = hero.room_id
	var to_id: int = hero.route[hero.route_index + 1]
	var matches_a_to_b: bool = from_id == room_a and to_id == room_b
	var matches_b_to_a: bool = from_id == room_b and to_id == room_a
	if not matches_a_to_b and not matches_b_to_a:
		return false
	var from_room: RoomState = graph.get_room(from_id)
	return from_room != null and not _is_at_room_center(hero, from_room)


func _step_monster(monster: MonsterState, room: RoomState) -> void:
	if monster == null or not monster.is_alive():
		return
	if monster.is_roaming():
		return
	var target: HeroState = _hero_target_for_room(room.id)
	# A ranged guard also sees an approaching hero whose token has crossed this
	# room's doorway but whose `room_id` is still the previous room until the
	# room-centre arrival. Melee guards keep waiting for that arrival.
	if target == null and monster.ranged:
		target = _hero_inside_room_bounds(room.id)
	if target == null:
		monster.attack_cooldown_ticks = 0
		return
	# A shaman with a non-shaman monster ally in this room spends its attack tick
	# healing instead (the monster-side mirror of the cleric's swap).
	var heal_targets: Array[MonsterState] = []
	if monster.is_shaman():
		heal_targets = shaman_heal_targets(monster, room)
	if heal_targets.is_empty() and not _is_in_attack_range(
		monster.ranged, monster.position_px, target.position_px
	):
		# Melee guards step toward the hero; ranged guards never take this branch.
		monster.attack_cooldown_ticks = maxi(monster.attack_cooldown_ticks, 1)
		var step_px: float = (
			monster.speed_tiles * DungeonGraph.TILE_SIZE * SECONDS_PER_TICK
		)
		monster.position_px = monster.position_px.move_toward(
			target.position_px, step_px
		)
		return
	monster.attack_cooldown_ticks -= 1
	if monster.attack_cooldown_ticks > 0:
		return
	monster.attack_cooldown_ticks = _interval_ticks(monster.attack_interval_s)
	if not heal_targets.is_empty():
		_apply_shaman_heal(room, monster, heal_targets)
		return
	unit_attacked.emit(monster.instance_id, room.id, monster.def_id)
	if monster.ranged:
		ranged_attacked.emit(
			"monster", monster.instance_id, room.id, "hero", target.id,
			monster.def_id
		)
	# Brimstone Flames makes a basic attack hit every living hero in the room
	# (including a ranged target that has crossed the doorway but is not yet
	# settled). Without it this is the ordinary single-target hit.
	var targets: Array[HeroState] = []
	if monster.has_item_effect(ItemDef.EFFECT_AOE_BASIC):
		targets = ult_target_heroes(room.id)
		if target != null and not targets.has(target):
			targets.append(target)
	else:
		targets.append(target)
	var dealt: int = 0
	for hit_target in targets:
		if hit_target == null or not hit_target.is_active():
			continue
		var damage: int = monster.attack if modules == null else modules.damage_calc(
			monster.attack, monster, hit_target, "monster_attack"
		)
		var target_downed: bool = hit_target.take_damage(damage)
		hero_damaged.emit(hit_target.id, room.id, damage, "monster")
		dealt += damage
		if target_downed:
			_down_hero(hit_target)
	# Thirsting Collar heals its wearer for a share of the damage just dealt.
	# This is basic-attack only: ults, traps and shaman heals never leech.
	var lifesteal: float = monster.get_item_effect_value(
		ItemDef.EFFECT_LIFESTEAL, 0.0
	)
	if dealt > 0 and lifesteal > 0.0:
		var healed: int = monster.apply_heal(roundi(float(dealt) * lifesteal))
		if healed > 0:
			monster_heal_total += healed
			monster_healed.emit(monster.instance_id, room.id, healed)


## Every living non-shaman monster in the shaman's room. Excludes the shaman
## itself, so two shamans never heal each other, and excludes in-flight roamers.
func shaman_heal_targets(shaman: MonsterState, room: RoomState) -> Array[MonsterState]:
	var targets: Array[MonsterState] = []
	if shaman == null or not shaman.is_shaman() or not shaman.is_alive() or room == null:
		return targets
	for ally in room.living_monsters():
		if ally == null or ally == shaman or ally.is_shaman():
			continue
		targets.append(ally)
	return targets


## Flat ATK heal per ally, capped by [method MonsterState.apply_heal]. The actual
## restored HP is what the summary and the VFX-only fact report.
func _apply_shaman_heal(
	room: RoomState, shaman: MonsterState, targets: Array[MonsterState]
) -> void:
	# Presentation cue: healing uses the same action beat as an attack.
	unit_attacked.emit(shaman.instance_id, room.id, shaman.def_id)
	for ally in targets:
		var amount: int = ally.apply_heal(shaman.attack)
		if amount <= 0:
			continue
		monster_heal_total += amount
		monster_healed.emit(ally.instance_id, room.id, amount)


## A downed hero pays its tapered bounty into the Hoard (Â§6, L8+ flagged).
## Bounty income lands in the same tick as the kill, so it can cover theft from
## the same raid.
func _down_hero(hero: HeroState) -> void:
	if _downed_hero_ids.has(hero.id):
		return
	_downed_hero_ids[hero.id] = true
	hero.hp = 0
	hero.state = HeroState.State.DOWNED
	hero.target_unit_id = 0
	kills += 1
	# Endless heroes keep their rising level for stats, but rewards stay capped
	# at the L20 rate like every other endless payout (Â§6, Â§11).
	var bounty: int = loot.pay_bounty(run, hero.reward_level())
	bounty_total += bounty
	if bounty > 0:
		bounty_paid.emit(bounty, hero.room_id, hero.id)
	hero_downed.emit(hero.id, hero.room_id)


func _resolve_trap_downs() -> void:
	if traps == null:
		return
	for hero in traps.take_downed_heroes():
		_down_hero(hero)


func _on_trap_activated(room_id: int, trap_id: String) -> void:
	trap_activated.emit(room_id, trap_id)


func _on_trap_triggered(
	room_id: int, trap_id: String, hero_id: int, damage: int
) -> void:
	trap_triggered.emit(room_id, trap_id, hero_id, damage)


func _on_trap_revealed(room_id: int, trap_id: String, hero_id: int) -> void:
	trap_revealed.emit(room_id, trap_id, hero_id)


func _on_trap_hero_damaged(hero_id: int, room_id: int, damage: int, source: String) -> void:
	hero_damaged.emit(hero_id, room_id, damage, source)


func _on_trap_gold_granted(room_id: int, trap_id: String, hero_id: int, amount: int) -> void:
	if run == null or amount <= 0:
		return
	run.earn(amount)
	# Reuse bounty VFX path for gold gain feedback; not counted as kill bounty.
	bounty_paid.emit(amount, room_id, hero_id)


## Loot happens the tick the hero reaches the Hoard, then the hero leaves
## immediately â€” there is no return trip (Â§10, Â§15 PLAN.md).
func _loot(hero: HeroState) -> void:
	if hero.state == HeroState.State.EXIT or hero.state == HeroState.State.DOWNED:
		return
	var stolen: int = loot.steal(run, hero.reward_level())
	hero.theft_gold = stolen
	theft_total += stolen
	if stolen > 0:
		theft_taken.emit(stolen, hero.room_id, hero.id)
	hero.state = HeroState.State.EXIT
	escaped_total += 1


func _is_in_attack_range(attacker_ranged: bool, attacker_pos: Vector2, target_pos: Vector2) -> bool:
	if attacker_ranged:
		return true
	return attacker_pos.distance_to(target_pos) <= MELEE_RANGE_PX


func _target_combat_pos(target: Variant, room: RoomState) -> Vector2:
	if target is MonsterState:
		var monster: MonsterState = target as MonsterState
		if monster.position_px != Vector2.ZERO:
			return monster.position_px
		return CombatLayout.defender_position(graph, room, monster)
	if target is EggState:
		return CombatLayout.defender_position(graph, room, target)
	if target is HeroState:
		return (target as HeroState).position_px
	return graph.room_center_px(room.id)


func _monster_by_id(room: RoomState, unit_id: int) -> MonsterState:
	if unit_id <= 0:
		return null
	for monster in room.monsters:
		if (
			monster != null
			and monster.instance_id == unit_id
			and monster.is_alive()
			and not monster.is_roaming()
		):
			return monster
	return null


func _egg_by_id(room: RoomState, egg_id: int) -> EggState:
	if egg_id <= 0:
		return null
	for egg in room.eggs:
		if egg != null and egg.instance_id == egg_id and egg.is_alive():
			return egg
	return null


## Lowest-HP living monster wins; ties use the instance id. A monster wearing
## Combat Lure is targeted before non-lure monsters. Eggs are targetable
## defenders but are picked only when no living non-roaming monster remains.
func _lowest_hp_defender(room: RoomState) -> Dictionary:
	var monsters: Array[MonsterState] = []
	for monster in room.monsters:
		if monster == null or not monster.is_alive() or monster.is_roaming():
			continue
		monsters.append(monster)
	if not monsters.is_empty():
		var lured: Array[MonsterState] = []
		for monster in monsters:
			if monster.has_item_effect(ItemDef.EFFECT_COMBAT_LURE):
				lured.append(monster)
		var pool: Array[MonsterState] = lured if not lured.is_empty() else monsters
		var all_full_hp: bool = true
		for monster in pool:
			if monster.hp != monster.max_hp:
				all_full_hp = false
				break
		var picked: MonsterState = null
		if all_full_hp:
			# Focus fire: join an existing hero's valid target in this pool so
			# fresh picks don't spread 1-hit chip across random full-HP monsters.
			for hero in heroes:
				if hero == null or not hero.is_active() or hero.room_id != room.id:
					continue
				if hero.target_kind != HeroState.TargetKind.MONSTER:
					continue
				for monster in pool:
					if monster.instance_id == hero.target_unit_id:
						picked = monster
						break
				if picked != null:
					break
			if picked == null:
				picked = pool[_target_rng.randi_range(0, pool.size() - 1)]
		else:
			for monster in pool:
				if picked == null or monster.hp < picked.hp or (
					monster.hp == picked.hp and monster.instance_id < picked.instance_id
				):
					picked = monster
		if picked != null:
			return {
				"kind": HeroState.TargetKind.MONSTER,
				"id": picked.instance_id,
				"unit": picked,
			}

	var best_kind: int = HeroState.TargetKind.NONE
	var best_unit: Variant = null
	var best_id: int = 1 << 30
	var best_hp: int = 1 << 30
	for egg in room.eggs:
		if egg == null or not egg.is_alive():
			continue
		if egg.hp < best_hp or (egg.hp == best_hp and egg.instance_id < best_id):
			best_kind = HeroState.TargetKind.EGG
			best_unit = egg
			best_id = egg.instance_id
			best_hp = egg.hp
	return {"kind": best_kind, "id": best_id, "unit": best_unit}


## Read-only ULT targeting for presentation: the hero an ultimate charged or
## firing in [param room_id] would damage if it resolved now. Mirrors the pick
## [method tap_ultimate] uses, without mutating any combat state.
func ultimate_target_for_room(room_id: int) -> HeroState:
	return _hero_target_for_room(room_id)


## Living heroes in a room in stable id order (the cycle order for ULT target).
func ult_target_heroes(room_id: int) -> Array[HeroState]:
	var targets: Array[HeroState] = []
	for hero in heroes:
		if hero != null and hero.room_id == room_id and hero.is_active():
			targets.append(hero)
	targets.sort_custom(func(a: HeroState, b: HeroState) -> bool: return a.id < b.id)
	return targets


## Cycles the ULT target override for a room left/right across living heroes.
## Returns the selected hero id, or 0 when the room has no valid target.
func cycle_ultimate_target(room_id: int, direction: int) -> int:
	var targets: Array[HeroState] = ult_target_heroes(room_id)
	if targets.is_empty():
		ult_target_overrides.erase(room_id)
		return 0
	var step: int = -1 if direction < 0 else 1
	var current: HeroState = _hero_target_for_room(room_id)
	var index: int = 0
	for i in range(targets.size()):
		if current != null and targets[i].id == current.id:
			index = i
			break
	var next_index: int = posmod(index + step, targets.size())
	var selected: HeroState = targets[next_index]
	ult_target_overrides[room_id] = selected.id
	return selected.id


## Sets the ULT target override for a room to a specific living hero.
## Returns the selected hero id, or 0 when the hero is not a valid target.
func set_ultimate_target(room_id: int, hero_id: int) -> int:
	for hero in heroes:
		if hero == null:
			continue
		if hero.id == hero_id and hero.room_id == room_id and hero.is_active():
			ult_target_overrides[room_id] = hero_id
			return hero_id
	return 0


func _hero_target_for_room(room_id: int) -> HeroState:
	var override_id: int = int(ult_target_overrides.get(room_id, 0))
	if override_id > 0:
		for hero in heroes:
			if hero != null and hero.id == override_id and hero.room_id == room_id and hero.is_active():
				return hero
		ult_target_overrides.erase(room_id)
	var best: HeroState = null
	for hero in heroes:
		if hero.room_id != room_id or not hero.is_active():
			continue
		if best == null or hero.hp < best.hp:
			best = hero
		elif hero.hp == best.hp and hero.id < best.id:
			best = hero
	return best


## Ranged-only pre-entry targeting: the lowest-HP active hero physically inside
## the room's rectangle, even before its `room_id` updates at the room centre.
func _hero_inside_room_bounds(room_id: int) -> HeroState:
	var rect: Rect2 = graph.room_rect_px(room_id)
	var best: HeroState = null
	for hero in heroes:
		if not hero.is_active() or hero.room_id == room_id:
			continue
		if not rect.has_point(hero.position_px):
			continue
		if best == null or hero.hp < best.hp:
			best = hero
		elif hero.hp == best.hp and hero.id < best.id:
			best = hero
	return best


func _interval_ticks(seconds: float) -> int:
	return maxi(1, roundi(seconds * TICKS_PER_SECOND))


func _check_finished() -> void:
	if _finished:
		return
	for hero in heroes:
		if hero.state != HeroState.State.EXIT and hero.state != HeroState.State.DOWNED:
			return
	_finished = true
	# Shared trap knowledge ends with the raid; the summary still reports how
	# many reveals happened during it.
	if traps != null:
		traps.end_raid()
	raid_finished.emit(summary())
