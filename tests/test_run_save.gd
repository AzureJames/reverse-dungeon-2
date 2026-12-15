extends TestBase

## Run save/resume checks: an explicit save round-trips the board, gold, Souls,
## vault/module flags, and instance counters; a RESULTS save resumes on the next
## BUILD; a bad save fails closed; headless autosave stays off.
## Run: godot --headless --path . --script res://tests/test_run_save.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(4242)
	var state: Node = ctx.get("state", null)
	var dungeon: Node = ctx.get("dungeon", null)
	if state == null or dungeon == null:
		_finish("Run save checks failed (no scene).")
		return
	dungeon.set_process(false)

	var path: String = "user://test_run_save_%d.json" % Time.get_ticks_usec()
	_remove(path)
	state.run_save_path = path
	_check(
		not FileAccess.file_exists(path),
		"headless boot never auto-writes the run save"
	)

	# Build a small board with every content kind so the round-trip covers
	# corridors, monsters, items, eggs, and traps.
	state.run.souls = 77
	state.run.ult_assist_used = true
	_check(state.build.buy_corridor(0, 4), "test buys a corridor")
	_check(state.build.place_monster(1, "slime"), "test places a slime")
	_check(state.build.buy_item(1, "hero_bait"), "test equips a bait item")
	_check(state.build.place_egg(5, "slime_egg"), "test places an egg")
	_check(state.build.place_trap(6, "spike_pit"), "test places a trap")

	var saved_seed: int = state.run.run_seed
	var saved_gold: int = state.run.gold
	var saved_attack: int = state.graph.get_room(1).monsters[0].attack
	var saved_next_monster: int = state.build.next_monster_id()
	var saved_next_egg: int = state.build.next_egg_id()
	_check(state.save_run(), "save_run writes the run file")
	_check(FileAccess.file_exists(path), "the run file exists on disk")
	var good_text: String = _read(path)

	# A fresh run must not clobber the file (headless autosave is gated), so the
	# following load really reads the saved board.
	state.new_run(999)
	_check(state.run.run_seed != saved_seed, "new_run starts a different seed")
	_check(FileAccess.file_exists(path), "new_run left the save file intact")

	_check(state.load_run(), "load_run restores the saved run")
	_check(state.resumed_from_save, "a loaded run flags itself for boot messaging")
	_check(state.run.run_seed == saved_seed, "the run seed round-trips")
	_check(state.run.gold == saved_gold, "the Hoard round-trips")
	_check(state.run.souls == 77, "Souls round-trip with the run")
	_check(state.run.ult_assist_used, "the spent practice ULT rep round-trips")
	_check(state.phase == state.Phase.BUILD, "a BUILD save resumes in BUILD")
	_check(state.graph.has_corridor(0, 4), "the purchased corridor round-trips")
	_check(state.graph.get_room(4).unlocked, "the unlocked room stays open")
	var slime: MonsterState = null
	if state.graph.get_room(1).monsters.size() == 1:
		slime = state.graph.get_room(1).monsters[0]
	_check(slime != null and slime.def_id == "slime", "the placed slime round-trips")
	_check(slime != null and slime.item_id == "hero_bait", "the equipped item round-trips")
	_check(
		slime != null and slime.attack == saved_attack,
		"equipped-item stats round-trip"
	)
	_check(
		state.graph.get_room(6).trap != null
			and state.graph.get_room(6).trap.def_id == "spike_pit",
		"the placed trap round-trips"
	)
	_check(
		state.graph.get_room(5).eggs.size() == 1
			and state.build.incubating_count() == 1,
		"the incubating egg round-trips"
	)
	_check(
		state.build.next_monster_id() == saved_next_monster
			and state.build.next_egg_id() == saved_next_egg,
		"instance counters round-trip so new placements stay unique"
	)

	# A malformed save must not replace the live run.
	_write(path, "{\n  \"version\": 999\n}\n")
	_check(not state.load_run(), "an unsupported save version is refused")
	_check(
		state.run.run_seed == saved_seed and state.phase == state.Phase.BUILD,
		"a refused save leaves the live run untouched"
	)
	_write(path, good_text)

	# RESULTS saves normalize into the next BUILD: the completed raid's cleanup
	# and level advance run on load instead of being lost by a quit.
	state.run.gold = 500
	_check(state.start_raid(), "the resumed board can start its next raid")
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RESULTS, "the raid reaches RESULTS")
	var level_before: int = state.run.level
	_check(state.save_run(), "a RESULTS state can be saved")
	state.new_run(321)
	_check(state.load_run(), "the RESULTS save loads")
	_check(
		state.phase == state.Phase.BUILD
			and state.run.level == level_before + 1,
		"a RESULTS save resumes on the next BUILD with the level advanced"
	)

	# Headless autosave is skipped, while an explicit save still writes.
	_remove(path)
	state._autosave_run()
	_check(not FileAccess.file_exists(path), "headless autosave is skipped")
	_check(state.save_run(), "explicit save_run still works in headless")
	_remove(path)
	_finish("Run save checks passed (round-trip, RESULTS resume, fail-closed).")


func _read(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

