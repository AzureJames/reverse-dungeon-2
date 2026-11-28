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
## Pure build/run/raid -> EventBus fact bridge. Stateful counters and run end
## stay in this autoload.
var facts: FactRelay = null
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
## Debug HUD jump. Level 20 is the final regular wave; the gold value is a fixed
## test stipend, not an economy rule (§6 stays untouched).
const DEBUG_JUMP_LEVEL: int = DungeonRun.MAX_LEVEL
## Second dev shortcut: skip the L20 boss and jump straight into endless waves.
const DEBUG_ENDLESS_LEVEL: int = DungeonRun.ENDLESS_START_LEVEL
const DEBUG_JUMP_GOLD: int = 6000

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
	combat_modules = CombatModules.new(module_flags, true, _combat_module_data())
	graph = DungeonGraph.new()
	build = BuildSystem.new(
		graph,
		run,
		DataDB.get_costs(),
		DataDB.get_monster_defs(),
		DataDB.get_trap_defs(),
		DataDB.get_item_defs(),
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
	facts = FactRelay.new()
	facts.connect_run(run)
	facts.connect_build(build)
	build.monster_placed.connect(_on_monster_placed)
	build.reserve_placed.connect(_on_reserve_placed)
	_set_phase(Phase.BUILD)
	EventBus.hoard_changed.emit(run.gold)


## Continues the level-20 victory as opt-in endless mode. The board, Hoard,
## Souls, vault, seed, and built defenders stay intact; the level jumps to 21 and
## the normal between-raid cleanup still runs. No extra Souls are paid here —
## the L20 win already awarded them (§11).
func continue_endless() -> bool:
	last_error = ""
	if phase != Phase.RUN_END or end_reason != "win" or run == null:
		last_error = "Endless mode can only continue from the level-20 victory."
		return false
	if graph == null:
		last_error = "The dungeon board is not ready."
		return false
	var restored_rooms: Array[int] = _prepare_next_build()
	run.endless = true
	run.level = DungeonRun.ENDLESS_START_LEVEL
	raid = null
	last_raid_summary = {}
	last_split_rooms.clear()
	last_hatched.clear()
	end_reason = ""
	last_souls_award = 0
	_set_phase(Phase.BUILD)
	if not restored_rooms.is_empty():
		EventBus.monsters_restored.emit(restored_rooms)
	EventBus.hoard_changed.emit(run.gold)
	return true


## Tiny debug jump: force the final regular wave with a fixed testing Hoard.
## The current board, seed, Souls, and vault survive; endless is cleared so the
## normal L20 boss/win rules apply again. Leaving a live beat runs the same
## between-raid cleanup as RESULTS so bats, eggs, locks, and HP stay legal.
func debug_jump_to_final() -> bool:
	return _debug_jump(false, DEBUG_JUMP_LEVEL)


## Companion dev jump: enter endless L21 directly, skipping the L20 boss. Same
## run identity and stipend as the L20 shortcut; no second Souls award is paid.
func debug_enter_endless() -> bool:
	return _debug_jump(true, DEBUG_ENDLESS_LEVEL)


## Shared body for both dev jumps. Between-raid cleanup keeps the board legal
## when the shortcut interrupts a RAID, RESULTS, or RUN_END beat.
func _debug_jump(endless: bool, level: int) -> bool:
	last_error = ""
	if run == null:
		last_error = "No run is active."
		return false
	if graph == null:
		last_error = "The dungeon board is not ready."
		return false
	var restored_rooms: Array[int] = []
	if phase != Phase.BUILD:
		restored_rooms = _prepare_next_build()
	run.endless = endless
	run.level = level
	run.gold = DEBUG_JUMP_GOLD
	raid = null
	last_raid_summary = {}
	last_split_rooms.clear()
	last_hatched.clear()
	end_reason = ""
	last_souls_award = 0
	_set_phase(Phase.BUILD)
	if not restored_rooms.is_empty():
		EventBus.monsters_restored.emit(restored_rooms)
	EventBus.hoard_changed.emit(run.gold)
	return true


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
	# Spend only after the session vault confirms it sells this exact option.
	# Its defs are a snapshot, so a later data reload must fail closed instead of
	# silently debiting Souls for an unlock the vault will not record.
	var vault_def: SoulUnlockDef = soul_vault.defs().get(unlock_id, null) as SoulUnlockDef
	if vault_def == null:
		last_error = "%s is not offered by this session's vault." % def.display_name
		return false
	if (
		vault_def.kind != def.kind
		or vault_def.ref_id != def.ref_id
		or vault_def.cost != def.cost
	):
		last_error = "The Souls vault is out of date; start a new session."
		return false
	if soul_vault.is_unlocked(unlock_id):
		last_error = "%s is already unlocked." % def.display_name
		return false
	if run.souls < def.cost:
		last_error = "Need %d Souls for %s; the vault holds %d." % [
			def.cost, def.display_name, run.souls
		]
		return false
	if not soul_vault.unlock(unlock_id):
		last_error = "%s could not be unlocked." % def.display_name
		return false
	run.souls -= def.cost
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
	var heroes: Array[HeroState] = (
		WaveSpawner.spawn_endless(run.level, run.run_seed)
		if run.endless else WaveSpawner.spawn_for_level(run.level, run.run_seed)
	)
	raid = RaidSim.new(
		graph, run,
		LootSystem.new(
			theft_per_level, bounty_per_level,
			bounty_reduced_from_level, late_bounty_per_level
		),
		heroes, combat_modules
	)
	raid.raid_finished.connect(_on_raid_finished)
	facts.connect_raid(raid)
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
	var restored_rooms: Array[int] = _prepare_next_build()
	run.advance_level()
	raid = null
	_set_phase(Phase.BUILD)
	if not restored_rooms.is_empty():
		# VFX-only: the HP restore already happened above; views draw a sweep.
		EventBus.monsters_restored.emit(restored_rooms)
	return true


## Shared between-raid cleanup. RESULTS uses it before advancing the level;
## the L20 victory uses it before jumping into endless mode. Roamers return,
## the lock regenerates, eggs advance, and monsters restore to full HP.
func _prepare_next_build() -> Array[int]:
	if graph != null:
		graph.reset_lock()
	last_split_rooms.clear()
	last_hatched.clear()
	if build != null:
		build.return_roamers()
		last_split_rooms = build.split_slimes()
		last_hatched = build.advance_eggs()
	return _restore_monsters()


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


## Validated optional-module data is injected once per run. The framework never
## reaches into the scene tree for DataDB.
func _combat_module_data() -> Dictionary:
	var data: Dictionary = {}
	for module_id in CombatModules.ALL_MODULES:
		var id: String = str(module_id)
		data[id] = DataDB.get_combat_module(id)
	return data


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


## Run totals reported by the balance harness: paid placements and free reserve
## deploys both count as a monster fielded. Eggs are counted when they hatch + deploy.
func _on_monster_placed(_room_id: int, _def_id: String) -> void:
	if run != null:
		run.monsters_spawned += 1


func _on_reserve_placed(_monster_id: int, _room_id: int) -> void:
	if run != null:
		run.monsters_spawned += 1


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
	# Endless waves have no fixed bosses; only the one L20 final boss wins.
	if (
		not run.endless
		and run.level >= DungeonRun.MAX_LEVEL
		and _boss_defeated()
	):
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


## Awards the flat Souls payout owned by [RunScoring] (§11). Endless levels use
## the L20 cap, so a later loss cannot pay more than a regular L20 loss.
func _award_souls(reason: String) -> int:
	if run == null:
		return 0
	var award: int = RunScoring.souls_award(_reward_level(), reason)
	run.souls += award
	return award


## Level used for all rewards. Endless waves grow in stats only (§6, §11).
func _reward_level() -> int:
	if run == null:
		return 0
	return mini(run.level, DungeonRun.MAX_LEVEL)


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
