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
## Debug-only save profile: Souls, owned vault options, and the summed stats
## posted by every post-raid screen. Boot stays clean (there is no start screen);
## the profile is written silently and restored only by the debug LOAD button.
var lifetime_stats: Dictionary = {}
var save_path: String = "user://souls_debug.json"
var last_save_error: String = ""
## Real run save: auto-written between BUILD levels and on RESULTS/RUN_END, and
## auto-loaded on boot so a part-time player can quit and come back to the same
## board. Kept separate from the debug profile above.
var run_save_path: String = "user://run_save.json"
var last_run_save_error: String = ""
## True for the boot that restored [member run] from [member run_save_path].
var resumed_from_save: bool = false

## Debug save shape. The summed stats are exactly the four RESULTS ticker rows
## (§13) plus the raid count, so the drawer echoes what the post-raid screen showed.
const SAVE_SCHEMA_VERSION: int = 1
## Run-save shape. Independent of the debug profile version above.
const RUN_SAVE_SCHEMA_VERSION: int = 1
## Content ids renamed after launch map to their current id while loading, so an
## older run save or debug profile keeps its board instead of failing closed.
const LEGACY_CONTENT_IDS: Dictionary = {
	"wraith": "seer",
	"unlock_wraith": "unlock_seer",
}
## The four RESULTS ticker rows are summed from each RaidSim summary; `raids`
## is incremented once per completed raid, including the run-ending one.
const RESULTS_STAT_KEYS: Array[String] = ["downed", "theft", "bounty", "escaped"]
const SAVE_STAT_KEYS: Array[String] = [
	"raids", "downed", "theft", "bounty", "escaped"
]

## Sentinel for [method new_run]: roll a fresh seed instead of replaying one.
const AUTO_SEED: int = -1
const STARTING_SOULS: int = 10
## Debug HUD jump. Level 20 is the final regular wave; the gold value is a fixed
## test stipend, not an economy rule (§6 stays untouched).
const DEBUG_JUMP_LEVEL: int = DungeonRun.MAX_LEVEL
## Second dev shortcut: skip the L20 boss and jump straight into endless waves.
const DEBUG_ENDLESS_LEVEL: int = DungeonRun.ENDLESS_START_LEVEL
const DEBUG_JUMP_GOLD: int = 6000
## Demo flag in project.godot (`[demo] enabled` or `demo.enabled`). When on, the
## run wins after DEMO_WIN_LEVEL and run end pays 0 Souls; normal play is untouched.
const DEMO_CONFIG_KEYS: PackedStringArray = ["demo.enabled", "demo/enabled"]
const DEMO_WIN_LEVEL: int = 5

var _run_counter: int = 0
var _last_generated_seed: int = -1


func _ready() -> void:
	soul_vault = SoulVault.new(DataDB.get_soul_unlocks())
	lifetime_stats = _empty_lifetime_stats()
	resumed_from_save = false
	# The real game opens on a start menu (Continue/New Game/Credits/Quit).
	# Keep any existing save intact until the player makes an explicit choice.
	# Headless tests/tools stay deterministic and never auto-resume.
	var saved_path: String = run_save_path
	if _auto_resume_allowed():
		run_save_path = ""
	new_run()
	run_save_path = saved_path


## Starts a fresh run on the fixed 12-room board. Replaces the previous one.
## Souls are meta-currency: they carry across runs started in this session.
## Pass any non-negative [param run_seed] for a deterministic replay; the default
## rolls a new seed so each run sees different L6+ draws and seeded events.
func new_run(run_seed: int = AUTO_SEED, module_flags: Dictionary = {}, reset_souls: bool = false) -> void:
	var seed_value: int = run_seed
	if seed_value == AUTO_SEED:
		seed_value = _generate_run_seed()
	var carried_souls: int = STARTING_SOULS if (run == null or reset_souls) else run.souls
	resumed_from_save = false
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
	build.monster_moved.connect(_on_monster_moved)
	build.reserve_placed.connect(_on_reserve_placed)
	build.purchase_made.connect(_on_build_changed)
	build.purchase_refunded.connect(_on_build_changed)
	_set_phase(Phase.BUILD)
	EventBus.hoard_changed.emit(run.gold)
	_autosave_run()


## Continues the level-20 victory as opt-in endless mode. The board, Hoard,
## Souls, vault, seed, and built defenders stay intact; the level jumps to 21 and
## the normal between-raid cleanup still runs. No extra Souls are paid here —
## the L20 win already awarded them (§11).
func continue_endless() -> bool:
	last_error = ""
	if is_demo_mode():
		last_error = "Endless mode is disabled in demo mode."
		return false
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
	_autosave_run()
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
	_autosave_run()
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
	_autosave_run()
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
	save_profile()
	_autosave_run()
	return true


## Debug save: writes Souls, owned vault options, and the lifetime stat sum to a
## JSON file. An empty [member save_path] disables IO for headless tools, which
## run hundreds of raids without wanting a profile on disk.
func save_profile() -> bool:
	last_save_error = ""
	if save_path.is_empty():
		return false
	if run == null or soul_vault == null:
		last_save_error = "No run is active."
		last_error = last_save_error
		return false
	var payload: Dictionary = {
		"version": SAVE_SCHEMA_VERSION,
		"souls": maxi(0, run.souls),
		"vault": soul_vault.purchased_ids(),
		"stats": _validated_stats(lifetime_stats),
	}
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		last_save_error = "Could not write %s (error %d)." % [
			save_path, FileAccess.get_open_error()
		]
		last_error = last_save_error
		return false
	file.store_string(JSON.stringify(payload, "  ") + "\n")
	file.close()
	return true


## Debug load: replaces the in-memory Souls total, vault options, and stat sum.
## Unknown vault ids and bad stat values are dropped rather than trusted. There
## is deliberately no boot-time load — the debug button is the only load path.
func load_profile() -> bool:
	last_save_error = ""
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		last_save_error = "No save file to load."
		last_error = last_save_error
		return false
	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		last_save_error = "Could not read %s (error %d)." % [
			save_path, FileAccess.get_open_error()
		]
		last_error = last_save_error
		return false
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		last_save_error = "The save file is not a JSON object."
		last_error = last_save_error
		return false
	var payload: Dictionary = parsed
	var version: Variant = payload.get("version", -1)
	if (
		(typeof(version) != TYPE_INT and typeof(version) != TYPE_FLOAT)
		or int(version) != SAVE_SCHEMA_VERSION
	):
		last_save_error = "The save file version is not supported."
		last_error = last_save_error
		return false
	if run == null or soul_vault == null:
		last_save_error = "The run is not ready to load a save."
		last_error = last_save_error
		return false
	var vault_ids: Variant = payload.get("vault", [])
	run.souls = _non_negative_int(payload.get("souls", 0))
	lifetime_stats = _validated_stats(payload.get("stats", {}))
	soul_vault.restore_purchased(_canonical_vault_ids(vault_ids))
	return true


## Debug clear: deletes the profile file and resets the in-memory debug state so
## the button has a visible effect without reloading the scene.
func clear_profile() -> bool:
	last_save_error = ""
	if not save_path.is_empty() and FileAccess.file_exists(save_path):
		var error: int = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(save_path)
		)
		if error != OK:
			last_save_error = "Could not delete %s (error %d)." % [save_path, error]
			last_error = last_save_error
			return false
	lifetime_stats = _empty_lifetime_stats()
	if run != null:
		run.souls = STARTING_SOULS
	if soul_vault != null:
		soul_vault.restore_purchased([])
	return true


func has_saved_profile() -> bool:
	return not save_path.is_empty() and FileAccess.file_exists(save_path)


## Deletes the real run save file so the next boot starts fresh. The live run is
## not touched; callers that want a fresh game should also start a new run.
func clear_run_save() -> bool:
	last_run_save_error = ""
	if run_save_path.is_empty() or not FileAccess.file_exists(run_save_path):
		return true
	var error: int = DirAccess.remove_absolute(
		ProjectSettings.globalize_path(run_save_path)
	)
	if error != OK:
		last_run_save_error = "Could not delete %s (error %d)." % [run_save_path, error]
		last_error = last_run_save_error
		return false
	return true


## Read-only view for the HUD drawer. Never exposes the live dictionaries.
func saved_profile_summary() -> Dictionary:
	return {
		"has_save": has_saved_profile(),
		"souls": 0 if run == null else run.souls,
		"stats": _validated_stats(lifetime_stats),
	}


## Boot resume is for the real game only. Headless tests/tools always start a
## fresh seeded run unless they call load_run() explicitly.
func _auto_resume_allowed() -> bool:
	return not run_save_path.is_empty() and DisplayServer.get_name() != "headless"


## True when a real-run save file exists (used by the start menu Continue button).
func has_saved_run() -> bool:
	return not run_save_path.is_empty() and FileAccess.file_exists(run_save_path)


## Boot helper: resumes the saved run when a readable save exists.
func try_resume_run() -> bool:
	last_run_save_error = ""
	if run_save_path.is_empty() or not FileAccess.file_exists(run_save_path):
		return false
	return load_run()


## Writes the whole live run: seed/level/gold/Souls, board contents, corridors,
## lock, reserve, vault, module flags, and lifetime stats. Called automatically
## between BUILD levels (and on RESULTS/RUN_END), so quitting returns to the same
## board. An empty [member run_save_path] disables IO for tests and tools.
func save_run() -> bool:
	last_run_save_error = ""
	if run_save_path.is_empty():
		last_run_save_error = "No run save path is set."
		return false
	if run == null or graph == null or build == null:
		last_run_save_error = "No run is active."
		return false
	var payload: Dictionary = _run_save_payload()
	var file: FileAccess = FileAccess.open(run_save_path, FileAccess.WRITE)
	if file == null:
		last_run_save_error = "Could not write %s (error %d)." % [
			run_save_path, FileAccess.get_open_error()
		]
		last_error = last_run_save_error
		return false
	file.store_string(JSON.stringify(payload, "  ") + "\n")
	file.close()
	return true


## Restores a saved run. Every room/monster/egg/trap row is validated before the
## live run is replaced, so a malformed save leaves the current board untouched.
## A save taken on RESULTS finishes its between-raid cleanup and resumes on the
## next BUILD; a RUN_END save restores the victory/loss screen.
func load_run() -> bool:
	last_run_save_error = ""
	if run_save_path.is_empty() or not FileAccess.file_exists(run_save_path):
		last_run_save_error = "No run save to load."
		return false
	var file: FileAccess = FileAccess.open(run_save_path, FileAccess.READ)
	if file == null:
		last_run_save_error = "Could not read %s (error %d)." % [
			run_save_path, FileAccess.get_open_error()
		]
		last_error = last_run_save_error
		return false
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		last_run_save_error = "The run save is not a JSON object."
		last_error = last_run_save_error
		return false
	var payload: Dictionary = parsed
	var version: Variant = payload.get("version", -1)
	if (
		(typeof(version) != TYPE_INT and typeof(version) != TYPE_FLOAT)
		or int(version) != RUN_SAVE_SCHEMA_VERSION
	):
		last_run_save_error = "The run save version is not supported."
		last_error = last_run_save_error
		return false
	var seed_value: int = _non_negative_int(payload.get("seed", 0))
	if seed_value <= 0:
		last_run_save_error = "The run save has no seed."
		last_error = last_run_save_error
		return false
	var saved_phase: int = _non_negative_int(payload.get("phase", Phase.BUILD))
	var loaded_run := DungeonRun.new(
		seed_value, _non_negative_int(payload.get("gold", 0))
	)
	loaded_run.level = maxi(1, _non_negative_int(payload.get("level", 1)))
	loaded_run.endless = bool(payload.get("endless", false))
	loaded_run.ult_assist_used = bool(payload.get("ult_assist_used", false))
	loaded_run.souls = _non_negative_int(payload.get("souls", 0))
	loaded_run.heroes_killed = _non_negative_int(payload.get("heroes_killed", 0))
	loaded_run.monsters_spawned = _non_negative_int(
		payload.get("monsters_spawned", 0)
	)
	var loaded_stats: Dictionary = _validated_stats(
		payload.get("lifetime_stats", {})
	)
	var loaded_vault := SoulVault.new(DataDB.get_soul_unlocks())
	var vault_ids: Variant = payload.get("vault", [])
	loaded_vault.restore_purchased(_canonical_vault_ids(vault_ids))
	var saved_modules: Dictionary = {}
	var raw_modules: Variant = payload.get("modules", {})
	if typeof(raw_modules) == TYPE_DICTIONARY:
		saved_modules = raw_modules
	var loaded_modules := CombatModules.new(
		saved_modules, true, _combat_module_data()
	)
	var loaded_graph := DungeonGraph.new()
	# The saved corridor set is authoritative; drop the free starting L first so
	# a sold starting link stays sold across a resume.
	loaded_graph.corridors.clear()
	var saved_corridors: Variant = payload.get("corridors", [])
	if typeof(saved_corridors) == TYPE_ARRAY:
		for raw_edge in saved_corridors:
			if typeof(raw_edge) != TYPE_ARRAY or (raw_edge as Array).size() < 2:
				continue
			var edge: Array = raw_edge
			var room_a: int = int(edge[0])
			var room_b: int = int(edge[1])
			if loaded_graph.are_adjacent(room_a, room_b):
				loaded_graph.add_corridor(room_a, room_b)
	var loaded_build := BuildSystem.new(
		loaded_graph,
		loaded_run,
		DataDB.get_costs(),
		DataDB.get_monster_defs(),
		DataDB.get_trap_defs(),
		DataDB.get_item_defs(),
		DataDB.get_egg_defs(),
		loaded_vault
	)
	var saved_rooms: Variant = payload.get("rooms", [])
	if typeof(saved_rooms) == TYPE_ARRAY:
		for raw_room in saved_rooms:
			if typeof(raw_room) != TYPE_DICTIONARY:
				continue
			var room_entry: Dictionary = raw_room
			var room_id: int = int(room_entry.get("id", -1))
			var room: RoomState = loaded_graph.get_room(room_id)
			if room == null:
				last_run_save_error = "The run save names an unknown room."
				last_error = last_run_save_error
				return false
			room.unlocked = bool(room_entry.get("unlocked", room.unlocked))
			var trap_id: String = str(room_entry.get("trap", ""))
			if not trap_id.is_empty():
				var trap_def: TrapDef = DataDB.get_trap_def(trap_id)
				if trap_def == null:
					last_run_save_error = "The run save names an unknown trap."
					last_error = last_run_save_error
					return false
				room.trap = TrapState.new(trap_def, room.id)
			var raw_monsters: Variant = room_entry.get("monsters", [])
			if typeof(raw_monsters) == TYPE_ARRAY:
				for raw_monster in raw_monsters:
					var monster: MonsterState = _monster_from_save(raw_monster, room.id)
					if monster == null:
						last_run_save_error = (
							"The run save names an unknown monster or item."
						)
						last_error = last_run_save_error
						return false
					monster.position_px = loaded_graph.room_center_px(room.id)
					room.monsters.append(monster)
			var raw_eggs: Variant = room_entry.get("eggs", [])
			if typeof(raw_eggs) == TYPE_ARRAY:
				for raw_egg in raw_eggs:
					var egg: EggState = _egg_from_save(raw_egg, room.id)
					if egg == null:
						last_run_save_error = "The run save names an unknown egg."
						last_error = last_run_save_error
						return false
					room.eggs.append(egg)
	var raw_reserve: Variant = payload.get("reserve", [])
	if typeof(raw_reserve) == TYPE_ARRAY:
		for raw_monster in raw_reserve:
			var reserve_monster: MonsterState = _monster_from_save(raw_monster, -1)
			if reserve_monster == null:
				last_run_save_error = (
					"The run save names an unknown reserve monster or item."
				)
				last_error = last_run_save_error
				return false
			reserve_monster.position_px = Vector2.ZERO
			loaded_build.reserve.append(reserve_monster)
	loaded_build.restore_instance_counters(
		_non_negative_int(payload.get("next_monster_id", 1)),
		_non_negative_int(payload.get("next_egg_id", 1))
	)
	var raw_lock: Variant = payload.get("lock", {})
	if typeof(raw_lock) == TYPE_DICTIONARY and not (raw_lock as Dictionary).is_empty():
		var lock_entry: Dictionary = raw_lock
		var lock_a: int = int(lock_entry.get("a", -1))
		var lock_b: int = int(lock_entry.get("b", -1))
		var key_room: int = int(lock_entry.get("key_room", -1))
		if loaded_graph.are_adjacent(lock_a, lock_b) and key_room >= 0:
			loaded_graph.set_lock(lock_a, lock_b, key_room)
	# Commit only after every row validated.
	run = loaded_run
	graph = loaded_graph
	build = loaded_build
	combat_modules = loaded_modules
	soul_vault = loaded_vault
	lifetime_stats = loaded_stats
	end_reason = str(payload.get("end_reason", ""))
	last_souls_award = _non_negative_int(payload.get("last_souls_award", 0))
	raid = null
	last_raid_summary = {}
	last_split_rooms.clear()
	last_hatched.clear()
	last_error = ""
	facts = FactRelay.new()
	facts.connect_run(run)
	facts.connect_build(build)
	build.monster_placed.connect(_on_monster_placed)
	build.monster_moved.connect(_on_monster_moved)
	build.reserve_placed.connect(_on_reserve_placed)
	build.purchase_made.connect(_on_build_changed)
	build.purchase_refunded.connect(_on_build_changed)
	if saved_phase == Phase.RESULTS:
		# The quit interrupted RESULTS -> BUILD, so finish the same between-raid
		# cleanup and level advance before showing the board.
		_prepare_next_build()
		run.advance_level()
		_set_phase(Phase.BUILD)
	elif saved_phase == Phase.RUN_END:
		_set_phase(Phase.RUN_END)
	else:
		_set_phase(Phase.BUILD)
	EventBus.hoard_changed.emit(run.gold)
	resumed_from_save = true
	_autosave_run()
	return true


## Silent write hook: only the real game writes the player's run save. Empty
## paths and headless tools are skipped; explicit save_run() still works.
func _autosave_run() -> void:
	if run_save_path.is_empty() or DisplayServer.get_name() == "headless":
		return
	if run == null or graph == null or build == null:
		return
	save_run()


## Called by BuildSystem after every successful buy/refund so a BUILD purchase
## survives an immediate quit.
func _on_build_changed(_kind: String, _room_id: int, _amount: int) -> void:
	_autosave_run()


func _run_save_payload() -> Dictionary:
	var corridors: Array = []
	for edge in graph.corridors:
		corridors.append([edge.x, edge.y])
	var rooms: Array = []
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		var monsters: Array = []
		for monster in room.monsters:
			monsters.append(_monster_save_entry(monster))
		var eggs: Array = []
		for egg in room.eggs:
			eggs.append(_egg_save_entry(egg))
		rooms.append({
			"id": room.id,
			"unlocked": room.unlocked,
			"monsters": monsters,
			"eggs": eggs,
			"trap": "" if room.trap == null else room.trap.def_id,
		})
	var reserve: Array = []
	for monster in build.reserve:
		reserve.append(_monster_save_entry(monster))
	var lock: Dictionary = {}
	if graph.has_lock():
		lock = {
			"a": graph.lock_edge.x,
			"b": graph.lock_edge.y,
			"key_room": graph.key_room_id,
		}
	return {
		"version": RUN_SAVE_SCHEMA_VERSION,
		"phase": phase,
		"seed": run.run_seed,
		"level": run.level,
		"endless": run.endless,
		"gold": maxi(0, run.gold),
		"souls": maxi(0, run.souls),
		"ult_assist_used": run.ult_assist_used,
		"heroes_killed": run.heroes_killed,
		"monsters_spawned": run.monsters_spawned,
		"end_reason": end_reason,
		"last_souls_award": last_souls_award,
		"lifetime_stats": _validated_stats(lifetime_stats),
		"vault": soul_vault.purchased_ids() if soul_vault != null else [],
		"modules": combat_modules.snapshot() if combat_modules != null else {},
		"next_monster_id": build.next_monster_id(),
		"next_egg_id": build.next_egg_id(),
		"corridors": corridors,
		"rooms": rooms,
		"reserve": reserve,
		"lock": lock,
	}


func _monster_save_entry(monster: MonsterState) -> Dictionary:
	return {
		"id": monster.instance_id,
		"def": monster.def_id,
		"item": monster.item_id,
		"home": monster.home_room_id,
		"state": monster.state,
		"hp": monster.hp,
		"roam_target": monster.roam_target_room,
		"roam_last": monster.roam_last_room,
	}


func _egg_save_entry(egg: EggState) -> Dictionary:
	var def_id: String = "" if egg.def == null else egg.def.id
	return {
		"id": egg.instance_id,
		"def": def_id,
		"raids_left": egg.raids_left,
		"hp": egg.hp,
	}


func _monster_from_save(raw: Variant, fallback_room_id: int) -> MonsterState:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var entry: Dictionary = raw
	var def: MonsterDef = DataDB.get_monster_def(
		_canonical_content_id(str(entry.get("def", "")))
	)
	var instance_id: int = int(entry.get("id", 0))
	if def == null or instance_id <= 0:
		return null
	var room_id: int = int(entry.get("room", fallback_room_id))
	var monster := MonsterState.new(def, room_id, instance_id)
	var item_id: String = str(entry.get("item", ""))
	if not item_id.is_empty():
		var item_def: ItemDef = DataDB.get_item_def(item_id)
		if item_def == null or not monster.equip_item(item_def):
			return null
	monster.home_room_id = int(entry.get("home", room_id))
	monster.state = MonsterState.State.ALIVE
	monster.hp = monster.max_hp
	if int(entry.get("state", MonsterState.State.ALIVE)) == MonsterState.State.DOWNED:
		monster.state = MonsterState.State.DOWNED
		monster.hp = clampi(int(entry.get("hp", 0)), 0, monster.max_hp)
	monster.roam_target_room = int(entry.get("roam_target", -1))
	monster.roam_last_room = int(entry.get("roam_last", -1))
	return monster


func _egg_from_save(raw: Variant, fallback_room_id: int) -> EggState:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var entry: Dictionary = raw
	var def: EggDef = DataDB.get_egg_def(
		_canonical_content_id(str(entry.get("def", "")))
	)
	var instance_id: int = int(entry.get("id", 0))
	if def == null or instance_id <= 0:
		return null
	var egg := EggState.new(def, fallback_room_id, instance_id)
	egg.raids_left = maxi(0, int(entry.get("raids_left", def.incubation_raids)))
	egg.hp = clampi(int(entry.get("hp", egg.max_hp)), 0, egg.max_hp)
	return egg


func _empty_lifetime_stats() -> Dictionary:
	var stats: Dictionary = {}
	for key in SAVE_STAT_KEYS:
		stats[key] = 0
	return stats


func _validated_stats(raw: Variant) -> Dictionary:
	var stats: Dictionary = _empty_lifetime_stats()
	if typeof(raw) != TYPE_DICTIONARY:
		return stats
	for key in SAVE_STAT_KEYS:
		stats[key] = _non_negative_int((raw as Dictionary).get(key, 0))
	return stats


## Saves and hand-edited files both pass through here, so a string or negative
## stat cannot poison the lifetime sum (or make `int()` complain about a cast).
func _non_negative_int(value: Variant) -> int:
	if typeof(value) == TYPE_FLOAT:
		return maxi(0, int(roundf(float(value))))
	if typeof(value) != TYPE_INT:
		return 0
	return maxi(0, int(value))


## Maps a pre-rename saved content id (see [constant LEGACY_CONTENT_IDS]) to the
## id the live data tables use. Unknown strings pass through unchanged.
func _canonical_content_id(value: String) -> String:
	return str(LEGACY_CONTENT_IDS.get(value, value))


## Maps a saved vault id list; non-arrays become an empty list so a malformed
## profile cannot smuggle anything into [member soul_vault].
func _canonical_vault_ids(raw: Variant) -> Array:
	var ids: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return ids
	for value in raw:
		ids.append(_canonical_content_id(str(value)))
	return ids


## One completed raid contributes one `raids` tick plus the four RESULTS numbers.
## Called for both RESULTS and the run-ending raid, so a final loss/win still
## counts in the saved lifetime sum.
func _record_raid_summary(summary: Dictionary) -> void:
	lifetime_stats["raids"] = int(lifetime_stats.get("raids", 0)) + 1
	for key in RESULTS_STAT_KEYS:
		var amount: int = _non_negative_int(summary.get(key, 0))
		lifetime_stats[key] = int(lifetime_stats.get(key, 0)) + amount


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
		heroes, combat_modules, {}, not run.ult_assist_used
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
	_autosave_run()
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
	# Free deploy mutates the board but emits no purchase signal, so save here too.
	_autosave_run()


## A free BUILD move mutates the board without a purchase/refund event.
func _on_monster_moved(_monster_id: int, _from_room_id: int, _to_room_id: int) -> void:
	_autosave_run()


func _on_raid_finished(summary: Dictionary) -> void:
	if phase != Phase.RAID:
		return
	last_raid_summary = summary.duplicate(true)
	run.heroes_killed += int(last_raid_summary.get("downed", 0))
	_record_raid_summary(last_raid_summary)
	var reason: String = _run_end_reason(last_raid_summary)
	if reason != "":
		end_reason = reason
		last_souls_award = _award_souls(reason)
		_set_phase(Phase.RUN_END)
		save_profile()
		_autosave_run()
		EventBus.raid_ended.emit(last_raid_summary)
		EventBus.run_ended.emit(reason, last_raid_summary)
		return
	_set_phase(Phase.RESULTS)
	save_profile()
	# A RESULTS save is normalized by load_run() into the next BUILD, so quitting
	# on the recap still keeps the completed raid.
	_autosave_run()
	EventBus.raid_ended.emit(last_raid_summary)


## Reads the demo flag from ProjectSettings so it can be toggled without a code
## change. The first configured spelling wins, matching CombatModules.configured_flags().
static func is_demo_mode() -> bool:
	for key in DEMO_CONFIG_KEYS:
		var value: Variant = ProjectSettings.get_setting(key, null)
		if value != null:
			return bool(value)
	return false


## Any completed regular level-20 raid wins, whether the final boss was downed
## or escaped. Taking the win before the empty-Hoard check keeps ENDLESS MODE and
## NEW RUN reachable even when the last raid drains the pile. Endless waves have
## no fixed boss and still end only on an empty Hoard. In demo mode the win moves
## to DEMO_WIN_LEVEL (L5) and endless mode is disabled.
##
## Breach loss is temporarily disabled by directive: heroes may loot and leave
## even in majority from level 3+, making the Hoard the only loss condition.
## Re-enable the commented block (and the §11/§15/doc checks) when wanted.
## Exactly 50% is not a majority.
func _run_end_reason(_summary: Dictionary) -> String:
	if run == null:
		return ""
	if is_demo_mode() and not run.endless and run.level >= DEMO_WIN_LEVEL:
		return "win"
	# Endless waves have no fixed bosses; only the one L20 final raid wins.
	if not run.endless and run.level >= DungeonRun.MAX_LEVEL:
		return "win"
	if run.gold <= 0:
		return "hoard_empty"
	# Breach disabled for now (user directive). Uncomment to restore:
	# if run.level < 3:
	# 	return ""
	# var spawned: int = int(_summary.get("spawned", 0))
	# var escaped: int = int(_summary.get("escaped", 0))
	# if spawned > 0 and escaped * 2 > spawned:
	# 	return "breach"
	return ""


## Awards the flat Souls payout owned by [RunScoring] (§11). Endless levels use
## the L20 cap, so a later loss cannot pay more than a regular L20 loss. Demo
## mode pays no Souls on any outcome.
func _award_souls(reason: String) -> int:
	if run == null or is_demo_mode():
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
