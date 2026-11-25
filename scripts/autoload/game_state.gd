extends Node

## Owns the one active run: phase, gold, board graph, build system, and the
## current raid. Only this node writes [member phase]; systems mutate the run
## and graph and report through their own signals, which are forwarded to
## [EventBus]. (Phase table: §4.1 CODE_PLAN.md.)

enum Phase { BOOT, BUILD, RAID, RESULTS, RUN_END }

var phase: int = Phase.BOOT
var run: DungeonRun = null
var graph: DungeonGraph = null
var build: BuildSystem = null
var raid: RaidSim = null
## Per-run opt-in combat modules (§16.2). Rebuilt by [method new_run].
var combat_modules: CombatModules = null
## Session-wide Souls unlocks; survives [method new_run] like the Souls total.
var soul_vault: SoulVault = null
var last_raid_summary: Dictionary = {}
## Rooms where a lone slime split on the last RESULTS -> BUILD transition.
var last_split_rooms: Array[int] = []
## Eggs that hatched on the last RESULTS -> BUILD transition. Each entry is a
## {name, room_id, monster_id, monster_instance_id} dictionary from BuildSystem.
var last_hatched: Array[Dictionary] = []
## Why the run ended: "hoard_empty", "win", or the legacy "breach" (currently
## disabled, see [method _run_end_reason]). The live state is [member phase].
var end_reason: String = ""
## Souls paid out for the last run that ended (0 while a run is live).
var last_souls_award: int = 0
var last_error: String = ""

## Sentinel for [method new_run]: roll a fresh seed instead of replaying one.
const AUTO_SEED: int = -1

var _run_counter: int = 0
var _last_generated_seed: int = -1


func _ready() -> void:
	soul_vault = SoulVault.new(DataDB.get_soul_unlocks())
	new_run()


## Starts a fresh run on the fixed 12-room board. Replaces the previous one.
## Souls are meta-currency: they carry across runs started in this session.
## Pass any non-negative [param run_seed] for a deterministic replay; the default
## rolls a new seed so each run sees different L6+ draws and seeded events.
func new_run(run_seed: int = AUTO_SEED, module_flags: Dictionary = {}) -> void:
	var seed_value: int = run_seed
	if seed_value == AUTO_SEED:
		seed_value = _generate_run_seed()
	var carried_souls: int = 0 if run == null else run.souls
	run = DungeonRun.new(seed_value, _start_gold())
	run.souls = carried_souls
	combat_modules = CombatModules.new(module_flags)
	graph = DungeonGraph.new()
	build = BuildSystem.new(
		graph,
		run,
		DataDB.get_costs(),
		DataDB.get_monster_defs(),
		DataDB.get_trap_defs(),
		DataDB.get_item_defs(),
		DataDB.get_rearm_costs(),
		DataDB.get_egg_defs(),
		soul_vault
	)
	raid = null
	last_raid_summary = {}
	last_split_rooms.clear()
	last_hatched.clear()
	end_reason = ""
	last_souls_award = 0
	last_error = ""
	run.gold_changed.connect(_on_gold_changed)
	build.room_unlocked.connect(_on_room_unlocked)
	build.corridor_bought.connect(_on_corridor_bought)
	build.corridor_sold.connect(_on_corridor_sold)
	build.lock_placed.connect(_on_lock_placed)
	build.purchase_made.connect(_on_purchase_made)
	build.purchase_refunded.connect(_on_purchase_refunded)
	build.monster_placed.connect(_on_monster_placed)
	build.monster_sold.connect(_on_monster_sold)
	build.trap_sold.connect(_on_trap_sold)
	build.reserve_placed.connect(_on_reserve_placed)
	_set_phase(Phase.BUILD)
	EventBus.hoard_changed.emit(run.gold)


## Flips one combat module for the current run only. A new run re-reads config.
func set_combat_module(module_id: String, enabled: bool) -> bool:
	last_error = ""
	if phase == Phase.RAID or phase == Phase.RESULTS:
		last_error = "Combat modules can only change between raids."
		return false
	if combat_modules == null:
		last_error = "Combat modules are not ready."
		return false
	if not combat_modules.set_enabled(module_id, enabled):
		last_error = combat_modules.last_error
		return false
	return true


func is_combat_module_enabled(module_id: String) -> bool:
	return combat_modules != null and combat_modules.is_enabled(module_id)


## Spends Souls on a session-wide store option. Existing gold is untouched.
func buy_soul_unlock(unlock_id: String) -> bool:
	last_error = ""
	if phase != Phase.BUILD:
		last_error = "Souls can only be spent between raids."
		return false
	if soul_vault == null or run == null:
		last_error = "The Souls vault is not ready."
		return false
	var def: SoulUnlockDef = DataDB.get_soul_unlock(unlock_id)
	if def == null:
		last_error = "Unknown Souls unlock."
		return false
	if soul_vault.is_unlocked(unlock_id):
		last_error = "%s is already unlocked." % def.display_name
		return false
	if run.souls < def.cost:
		last_error = "Need %d Souls for %s; the vault holds %d." % [
			def.cost, def.display_name, run.souls
		]
		return false
	run.souls -= def.cost
	soul_vault.unlock(unlock_id)
	return true


## Leaves BUILD for a raid. The party comes from [WaveSpawner] for the run's
## current level. Returns false with [member last_error] when the board or data
## are not ready.
func start_raid() -> bool:
	last_error = ""
	if phase != Phase.BUILD:
		last_error = "A raid can only start during the build phase."
		return false
	var board_errors: PackedStringArray = RoomValidator.board_errors(graph)
	if not board_errors.is_empty():
		last_error = board_errors[0]
		return false
	var theft_per_level: int = DataDB.get_theft_per_hero_level()
	if theft_per_level < 0:
		push_error("GameState: economy data has no theft_per_hero_level.")
		last_error = "Theft data is missing from economy.json."
		return false
	var bounty_per_level: int = DataDB.get_bounty_per_hero_level()
	if bounty_per_level < 0:
		push_error("GameState: economy data has no bounty_per_hero_level.")
		last_error = "Bounty data is missing from economy.json."
		return false
	var bounty_reduced_from_level: int = DataDB.get_bounty_reduced_from_level()
	if bounty_reduced_from_level < 1:
		push_error("GameState: economy data has no bounty_reduced_from_level.")
		last_error = "Bounty growth data is missing from economy.json."
		return false
	var late_bounty_per_level: int = DataDB.get_late_bounty_per_hero_level()
	if late_bounty_per_level < 0:
		push_error("GameState: economy data has no late_bounty_per_hero_level.")
		last_error = "Late bounty data is missing from economy.json."
		return false
	var heroes: Array[HeroState] = WaveSpawner.spawn_for_level(run.level, run.run_seed)
	raid = RaidSim.new(
		graph, run,
		LootSystem.new(
			theft_per_level, bounty_per_level,
			bounty_reduced_from_level, late_bounty_per_level
		),
		heroes, combat_modules
	)
	raid.raid_finished.connect(_on_raid_finished)
	raid.hero_downed.connect(_on_hero_downed)
	raid.unit_downed.connect(_on_unit_downed)
	raid.egg_destroyed.connect(_on_egg_destroyed)
	raid.ultimate_ready.connect(_on_ultimate_ready)
	raid.ultimate_circle_resolved.connect(_on_ultimate_circle_resolved)
	raid.ultimate_resolved.connect(_on_ultimate_resolved)
	raid.trap_activated.connect(_on_trap_activated)
	raid.trap_triggered.connect(_on_trap_triggered)
	raid.trap_revealed.connect(_on_trap_revealed)
	raid.unit_damaged.connect(_on_unit_damaged)
	raid.hero_damaged.connect(_on_hero_damaged)
	raid.hero_attacked.connect(_on_hero_attacked)
	raid.monster_regenerated.connect(_on_monster_regenerated)
	raid.bounty_paid.connect(_on_bounty_paid)
	raid.theft_taken.connect(_on_theft_taken)
	raid.lock_blocked.connect(_on_lock_blocked)
	raid.lock_picked.connect(_on_lock_picked)
	raid.key_retrieved.connect(_on_key_retrieved)
	if not raid.start():
		last_error = raid.last_error
		raid = null
		return false
	last_raid_summary = {}
	last_split_rooms.clear()
	last_hatched.clear()
	_set_phase(Phase.RAID)
	EventBus.wave_spawned.emit(heroes.size())
	return true


## RESULTS -> BUILD. The post-raid cleanup runs behind the results fade, then
## the same board and sidebar return directly to build mode — there is no
## separate store phase or Back to Dungeon step. Growth traits run before every
## monster is restored to full HP, so only a slime that survived the raid can
## split (§5).
## Roamers go home first so the returned room layout is legal. Surviving eggs
## count one completed raid here and hatch into the reserve; destroyed eggs were
## already erased by RaidSim, so they never hatch. The run advances here, so the
## board immediately describes the next wave.
func finish_results() -> bool:
	if phase != Phase.RESULTS:
		return false
	# The locked door regenerates for the next raid (§4.1).
	if graph != null:
		graph.reset_lock()
	last_split_rooms.clear()
	last_hatched.clear()
	if build != null:
		build.return_roamers()
		last_split_rooms = build.split_slimes()
		last_hatched = build.advance_eggs()
	var restored_rooms: Array[int] = _restore_monsters()
	run.advance_level()
	raid = null
	_set_phase(Phase.BUILD)
	if not restored_rooms.is_empty():
		# VFX-only: the HP restore already happened above; views draw a sweep.
		EventBus.monsters_restored.emit(restored_rooms)
	return true


## Restores every monster and returns the occupied room ids for the VFX sweep.
func _restore_monsters() -> Array[int]:
	var restored_rooms: Array[int] = []
	if graph == null:
		return restored_rooms
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and not room.monsters.is_empty():
			room.restore_monsters()
			restored_rooms.append(room_id)
	return restored_rooms


func _start_gold() -> int:
	var start_gold: int = DataDB.get_start_gold()
	if start_gold < 0:
		push_error("GameState: economy data did not load; starting with 0 gold.")
		return 0
	return start_gold


func _set_phase(next_phase: int) -> void:
	if next_phase == phase:
		return
	var previous_phase: int = phase
	phase = next_phase
	EventBus.phase_changed.emit(previous_phase, next_phase)


func _on_gold_changed(gold: int) -> void:
	EventBus.hoard_changed.emit(gold)


func _on_room_unlocked(room_id: int) -> void:
	EventBus.room_unlocked.emit(room_id)


func _on_corridor_bought(room_a: int, room_b: int, unlocked_room: int, cost: int) -> void:
	EventBus.corridor_bought.emit(room_a, room_b, unlocked_room, cost)


func _on_corridor_sold(room_a: int, room_b: int, refund: int) -> void:
	EventBus.corridor_sold.emit(room_a, room_b, refund)


func _on_lock_placed(room_a: int, room_b: int, key_room_id: int, cost: int) -> void:
	EventBus.lock_placed.emit(room_a, room_b, key_room_id, cost)


func _on_purchase_made(kind: String, room_id: int, cost: int) -> void:
	EventBus.purchase_made.emit(kind, room_id, cost)


func _on_purchase_refunded(kind: String, room_id: int, amount: int) -> void:
	EventBus.purchase_refunded.emit(kind, room_id, amount)


func _on_monster_sold(monster_id: int, room_id: int, refund: int) -> void:
	EventBus.monster_sold.emit(monster_id, room_id, refund)


func _on_trap_sold(room_id: int, refund: int) -> void:
	EventBus.trap_sold.emit(room_id, refund)


## Run totals for the Souls award: paid placements and free reserve deploys
## both count as a monster fielded. Eggs are counted when they hatch + deploy.
func _on_monster_placed(_room_id: int, _def_id: String) -> void:
	if run != null:
		run.monsters_spawned += 1


func _on_reserve_placed(_monster_id: int, _room_id: int) -> void:
	if run != null:
		run.monsters_spawned += 1


func _on_hero_downed(hero_id: int, room_id: int) -> void:
	EventBus.hero_downed.emit(hero_id, room_id)


func _on_unit_downed(unit_id: int, room_id: int) -> void:
	EventBus.unit_downed.emit(unit_id, room_id)


func _on_egg_destroyed(egg_id: int, room_id: int) -> void:
	EventBus.egg_destroyed.emit(egg_id, room_id)


func _on_ultimate_ready(room_id: int) -> void:
	EventBus.ultimate_ready.emit(room_id)


func _on_ultimate_circle_resolved(
	room_id: int, circle_band: String, circle_multiplier: float
) -> void:
	EventBus.ultimate_circle_resolved.emit(room_id, circle_band, circle_multiplier)


func _on_ultimate_resolved(room_id: int, band: String, damage: int) -> void:
	EventBus.ultimate_resolved.emit(room_id, band, damage)


func _on_trap_activated(room_id: int, trap_id: String) -> void:
	EventBus.trap_activated.emit(room_id, trap_id)


func _on_trap_triggered(
	room_id: int, trap_id: String, hero_id: int, damage: int
) -> void:
	EventBus.trap_triggered.emit(room_id, trap_id, hero_id, damage)


func _on_trap_revealed(room_id: int, trap_id: String, hero_id: int) -> void:
	EventBus.trap_revealed.emit(room_id, trap_id, hero_id)


func _on_hero_attacked(hero_id: int, room_id: int, def_id: String, is_boss: bool) -> void:
	EventBus.hero_attacked.emit(hero_id, room_id, def_id, is_boss)


func _on_monster_regenerated(unit_id: int, room_id: int, amount: int) -> void:
	EventBus.monster_regenerated.emit(unit_id, room_id, amount)


func _on_unit_damaged(unit_id: int, room_id: int, damage: int, source: String) -> void:
	EventBus.unit_damaged.emit(unit_id, room_id, damage, source)


func _on_hero_damaged(hero_id: int, room_id: int, damage: int, source: String) -> void:
	EventBus.hero_damaged.emit(hero_id, room_id, damage, source)


func _on_bounty_paid(amount: int, room_id: int, hero_id: int) -> void:
	EventBus.bounty_paid.emit(amount, room_id, hero_id)


func _on_theft_taken(amount: int, room_id: int, hero_id: int) -> void:
	EventBus.theft_taken.emit(amount, room_id, hero_id)


func _on_lock_blocked(hero_id: int, room_id: int) -> void:
	EventBus.lock_blocked.emit(hero_id, room_id)


func _on_lock_picked(hero_id: int, room_id: int) -> void:
	EventBus.lock_picked.emit(hero_id, room_id)


func _on_key_retrieved(hero_id: int, room_id: int) -> void:
	EventBus.key_retrieved.emit(hero_id, room_id)


func _on_raid_finished(summary: Dictionary) -> void:
	if phase != Phase.RAID:
		return
	last_raid_summary = summary.duplicate(true)
	run.heroes_killed += int(last_raid_summary.get("downed", 0))
	var reason: String = _run_end_reason(last_raid_summary)
	if reason != "":
		end_reason = reason
		last_souls_award = _award_souls(reason)
		_set_phase(Phase.RUN_END)
		EventBus.raid_ended.emit(last_raid_summary)
		EventBus.run_ended.emit(reason, last_raid_summary)
		return
	_set_phase(Phase.RESULTS)
	EventBus.raid_ended.emit(last_raid_summary)


## The Hoard is the health bar, so an empty pile ends the run at any level.
## Beating the level-20 final boss wins; the boss must be downed, not merely
## escaped, so a failed L20 raid stays on level 20 and can be retried from BUILD.
##
## Breach loss is temporarily disabled by directive: heroes may loot and leave
## even in majority from level 3+, making the Hoard the only loss condition.
## Re-enable the commented block (and the §11/§15/doc checks) when wanted.
## Exactly 50% is not a majority.
func _run_end_reason(_summary: Dictionary) -> String:
	if run == null:
		return ""
	if run.gold <= 0:
		return "hoard_empty"
	if run.level >= DungeonRun.MAX_LEVEL and _boss_defeated():
		return "win"
	# Breach disabled for now (user directive). Uncomment to restore:
	# if run.level < 3:
	# 	return ""
	# var spawned: int = int(_summary.get("spawned", 0))
	# var escaped: int = int(_summary.get("escaped", 0))
	# if spawned > 0 and escaped * 2 > spawned:
	# 	return "breach"
	return ""


## True when the level's boss is downed. Bosses are fixed on 5/10/15/20; only
## the final one turns the raid end into a run win.
func _boss_defeated() -> bool:
	if raid == null:
		return false
	for hero in raid.heroes:
		if hero.is_boss and hero.state == HeroState.State.DOWNED:
			return true
	return false


## First-pass Souls formula (§11): levels cleared + rooms opened beyond the
## starting L + heroes killed + monsters fielded. A win counts the L20 clear.
## Numbers are flagged for balance tuning; Souls still buy options, never power.
func _award_souls(reason: String) -> int:
	if run == null:
		return 0
	var levels_cleared: int = (
		run.level if reason == "win" else maxi(run.level - 1, 0)
	)
	var award: int = (
		levels_cleared + _rooms_opened() + run.heroes_killed + run.monsters_spawned
	)
	run.souls += award
	return award


## Rolls a positive, non-repeating seed for a default [method new_run] call.
## The tick keeps runs distinct across restarts; the counter guarantees a new
## value even when two runs start in the same microsecond (R spam, tests).
func _generate_run_seed() -> int:
	_run_counter += 1
	var candidate: int = (
		(Time.get_ticks_usec() * 31)
		^ (_run_counter * 2654435761)
		^ 0x5EED
	) & 0x7FFFFFFF
	if candidate <= 0:
		candidate = 1
	if candidate == _last_generated_seed:
		candidate = 1 if candidate >= 0x7FFFFFFF else candidate + 1
	_last_generated_seed = candidate
	return candidate


## Rooms bought beyond the free starting top-row/right-column L.
func _rooms_opened() -> int:
	if graph == null:
		return 0
	var unlocked: int = 0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.unlocked:
			unlocked += 1
	return maxi(0, unlocked - DungeonGraph.STARTING_ROOM_IDS.size())
