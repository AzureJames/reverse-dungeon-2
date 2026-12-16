extends TestBase

## Debug profile checks: every completed raid silently adds its four RESULTS
## ticker numbers to the saved lifetime sum, Souls/vault unlocks persist, and the
## HUD LOAD/CLEAR buttons are the only restore/reset paths. Boot never auto-loads
## and there is no start screen.
## Run: godot --headless --path . --script res://tests/test_souls_save.gd

const RAID_STAT_KEYS: Array[String] = ["downed", "theft", "bounty", "escaped"]


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(913)
	var state: Node = ctx.get("state", null)
	var hud: Node = ctx.get("hud", null)
	var dungeon: Node = ctx.get("dungeon", null)
	if state == null or hud == null or dungeon == null:
		_finish("Souls save checks failed (no scene).")
		return

	dungeon.set_process(false)
	var path: String = "user://test_souls_save_%d.json" % Time.get_ticks_usec()
	state.save_path = path
	_remove_save(path)
	_check(not state.has_saved_profile(), "boot does not create or load a profile")
	_check(hud.debug_save_load_button.get_parent() == hud, "LOAD is a HUD-level debug button")
	_check(hud.debug_save_clear_button.get_parent() == hud, "CLEAR is a HUD-level debug button")

	# Two real raids post their summaries; the save file sums both, including
	# their gold/theft/bounty/escape reads, without a manual save button.
	var summaries: Array[Dictionary] = []
	for raid_index in 2:
		_check(state.phase == state.Phase.BUILD, "raid %d starts from BUILD" % (raid_index + 1))
		_check(state.start_raid(), "raid %d starts" % (raid_index + 1))
		TestHelpers.step_raid_to_end(state)
		_check(
			state.phase == state.Phase.RESULTS or state.phase == state.Phase.RUN_END,
			"raid %d finishes" % (raid_index + 1)
		)
		summaries.append(state.last_raid_summary.duplicate(true))
		_check(state.has_saved_profile(), "raid %d auto-saves the profile" % (raid_index + 1))
		if state.phase == state.Phase.RESULTS:
			_check(state.finish_results(), "RESULTS returns to BUILD for the next raid")

	var expected: Dictionary = {"raids": 2}
	for key in RAID_STAT_KEYS:
		expected[key] = 0
	for summary in summaries:
		for key in RAID_STAT_KEYS:
			expected[key] = int(expected[key]) + maxi(0, int(summary.get(key, 0)))
	for key in expected:
		_check(
			int(state.lifetime_stats.get(key, -1)) == int(expected[key]),
			"lifetime stat %s sums both post-raid screens" % key
		)

	var payload: Dictionary = _read_payload(path)
	_check(not payload.is_empty(), "the auto-saved profile is JSON")
	_check(int(payload.get("version", -1)) == int(state.SAVE_SCHEMA_VERSION), "profile version is saved")
	_check(int(payload.get("souls", -1)) == int(state.STARTING_SOULS), "the fresh run starts with starting Souls")
	var saved_stats: Dictionary = payload.get("stats", {})
	for key in expected:
		_check(
			int(saved_stats.get(key, -1)) == int(expected[key]),
			"saved stat %s matches the lifetime sum" % key
		)

	# A Souls purchase spends meta-currency and saves the owned vault option.
	state.run.souls = 40
	_check(state.buy_soul_unlock("unlock_boulder"), "a vault option is bought with Souls")
	_check(int(state.run.souls) == 32, "the unlock spends Souls")
	payload = _read_payload(path)
	_check(int(payload.get("souls", -1)) == 32, "the Souls spend is saved")
	var vault_ids: Array = payload.get("vault", [])
	_check(vault_ids.has("unlock_boulder"), "the owned vault option is saved")

	# Manual LOAD is the only restore path: mutate live state first, then press
	# the debug button and confirm Souls, vault, and the summed stats come back.
	state.run.souls = 0
	state.lifetime_stats = state._empty_lifetime_stats()
	state.soul_vault.restore_purchased([])
	hud.debug_save_load_button.pressed.emit()
	_check(int(state.run.souls) == 32, "LOAD restores Souls")
	_check(state.soul_vault.is_unlocked("unlock_boulder"), "LOAD restores the vault option")
	_check(
		int(state.lifetime_stats.get("raids", 0)) == 2,
		"LOAD restores the summed raid count"
	)
	_check(
		int(state.lifetime_stats.get("theft", 0)) == int(expected["theft"]),
		"LOAD restores the summed raid stats"
	)
	_check(hud.saved_totals_label.text.contains("32 SOULS"), "the drawer echoes the loaded profile")

	# A corrupt file fails closed and leaves the live state alone.
	_write_text(path, "[]")
	_check(not state.load_profile(), "a non-object profile is refused")
	_check(state.last_save_error != "", "a non-object profile reports why")
	_check(int(state.run.souls) == 32, "a corrupt load does not change Souls")
	_write_text(path, JSON.stringify({
		"version": state.SAVE_SCHEMA_VERSION + 1, "souls": 999,
		"vault": [], "stats": {"raids": 99}
	}))
	_check(not state.load_profile(), "an unsupported profile version is refused")
	_check(int(state.run.souls) == 32, "a bad version does not change Souls")

	# CLEAR deletes the file and resets the in-memory debug profile to a fresh
	# game; with no file left, LOAD reports a clear error instead of restoring
	# stale state.
	_check(state.save_profile(), "a valid profile is rewritten for CLEAR")
	hud.debug_save_clear_button.pressed.emit()
	_check(not state.has_saved_profile(), "CLEAR deletes the save file")
	_check(int(state.run.souls) == int(state.STARTING_SOULS), "CLEAR resets to starting Souls")
	_check(not state.soul_vault.is_unlocked("unlock_boulder"), "CLEAR resets the vault")
	for key in state.SAVE_STAT_KEYS:
		_check(int(state.lifetime_stats.get(key, -1)) == 0, "CLEAR zeroes %s" % key)
	hud.debug_save_load_button.pressed.emit()
	_check(
		hud.status_label.text.contains("No save file"),
		"LOAD with no file reports the miss in the status strip"
	)

	# An empty path disables IO so headless tools and tests cannot write profiles.
	state.save_path = ""
	_check(not state.save_profile(), "an empty save path disables writes")
	_check(not state.has_saved_profile(), "a disabled path has no profile")
	_check(not state.load_profile(), "an empty save path disables loads")

	_remove_save(path)
	_finish("Souls save checks passed (post-raid sums, Souls/vault, LOAD/CLEAR, fail-closed IO).")


func _remove_save(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var error: int = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(error == OK, "the isolated test profile can be removed")


func _read_payload(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "the isolated test profile can be written")
		return
	file.store_string(text)
	file.close()
