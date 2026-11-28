extends SceneTree

## Headless Souls spend check: DataDB loads the options table, SoulVault gates
## only the listed store rows, and GameState spends Souls without touching gold
## or any unit statline. Run: godot --headless --path . --script res://tests/test_souls.gd

const DataDBScript = preload("res://scripts/autoload/data_db.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data = root.get_node_or_null("DataDB")
	var state = root.get_node_or_null("GameState")
	_check(data != null, "DataDB autoload exists")
	_check(state != null, "GameState autoload exists")
	if data == null or state == null:
		_finish()
		return
	_check(not data.has_errors(), "DataDB loads without errors")
	if data.has_errors():
		for message in data.get_errors():
			push_error(str(message))

	_test_data(data)
	_test_duplicate_ref_validation()
	_test_vault(data)
	_test_purchase(data, state)
	_finish()


func _test_data(data: Node) -> void:
	var defs: Dictionary = data.get_soul_unlocks()
	_check(defs.size() == 4, "the first-pass vault has four options")
	var expected: Dictionary = {
		"unlock_boulder": [SoulUnlockDef.KIND_TRAP, "boulder", 8],
		"unlock_gas_vent": [SoulUnlockDef.KIND_TRAP, "gas_vent", 10],
		"unlock_wraith": [SoulUnlockDef.KIND_MONSTER, "wraith", 20],
		"unlock_mimic": [SoulUnlockDef.KIND_MONSTER, "mimic", 18],
	}
	for unlock_id in expected:
		var row: Array = expected[unlock_id]
		var def: SoulUnlockDef = data.get_soul_unlock(unlock_id)
		_check(def != null, "%s loads" % unlock_id)
		if def == null:
			continue
		_check(def.kind == str(row[0]), "%s points at a %s" % [unlock_id, str(row[0])])
		_check(def.ref_id == str(row[1]), "%s points at %s" % [unlock_id, str(row[1])])
		_check(def.cost == int(row[2]), "%s costs %d Souls" % [unlock_id, int(row[2])])
		_check(not def.display_name.is_empty(), "%s has a name" % unlock_id)
		_check(not def.subtitle_text.is_empty(), "%s explains the option" % unlock_id)
		var ref_def = null
		if def.kind == SoulUnlockDef.KIND_MONSTER:
			ref_def = data.get_monster_def(def.ref_id)
		else:
			ref_def = data.get_trap_def(def.ref_id)
		_check(ref_def != null, "%s has a real store row" % unlock_id)
	_check(data.get_soul_unlock("missing_unlock") == null, "an unknown unlock id is null")


func _test_duplicate_ref_validation() -> void:
	# Duplicate ids are already rejected; two ids for the same store row must be
	# rejected too, or the last-wins HUD gate can disagree with the first-wins vault.
	var probe := DataDBScript.new()
	probe._errors.clear()
	var table: Dictionary = {
		"unlocks": [
			{
				"id": "unlock_probe_a", "kind": "trap", "ref_id": "boulder",
				"name": "Boulder A", "cost": 8, "subtitle": "first row"
			},
			{
				"id": "unlock_probe_b", "kind": "trap", "ref_id": "boulder",
				"name": "Boulder B", "cost": 8, "subtitle": "duplicate row"
			},
		]
	}
	probe._validate_souls(table)
	_check(probe.has_errors(), "a duplicate unlock ref fails validation")
	_check(str(probe.get_errors()).contains("repeats unlock for"), "the error names the duplicate ref")
	_check(probe.get_soul_unlock("unlock_probe_a") != null, "the first row is kept")
	_check(probe.get_soul_unlock("unlock_probe_b") == null, "the duplicate row is skipped")


func _test_vault(data: Node) -> void:
	var vault := SoulVault.new(data.get_soul_unlocks())
	_check(vault.defs().size() == 4, "the vault keeps the option table")
	_check(vault.is_content_unlocked("monster", "slime"), "ungated stock is always available")
	_check(vault.is_content_unlocked("trap", "spike_pit"), "ungated traps are always available")
	_check(not vault.is_content_unlocked("trap", "boulder"), "Boulder starts Souls-locked")
	_check(not vault.is_content_unlocked("monster", "wraith"), "Wraith starts Souls-locked")
	_check(vault.unlock("unlock_boulder"), "a Souls purchase unlocks once")
	_check(not vault.unlock("unlock_boulder"), "the same unlock cannot be bought twice")
	_check(vault.is_content_unlocked("trap", "boulder"), "the unlocked trap joins direct stock")
	_check(not vault.is_content_unlocked("monster", "wraith"), "other locks stay closed")
	_check(not vault.unlock("missing_unlock"), "unknown unlocks are refused")


func _test_purchase(data: Node, state: Node) -> void:
	# A fresh vault keeps the option set isolated from other headless checks.
	state.soul_vault = SoulVault.new(data.get_soul_unlocks())
	state.new_run(12345)
	_check(state.build.soul_vault == state.soul_vault, "the build shares the session vault")
	_check(state.phase == state.Phase.BUILD, "Souls can be spent in BUILD")

	state.run.souls = 30
	var gold_before: int = state.run.gold
	var slime_attack: int = data.get_monster_def("slime").attack
	var boulder_damage: int = data.get_trap_def("boulder").damage
	_check(state.buy_soul_unlock("unlock_boulder"), "Boulder buys for 8 Souls")
	_check(state.run.souls == 22, "the Souls total falls by the option cost")
	_check(state.run.gold == gold_before, "a Souls purchase never spends gold")
	_check(state.soul_vault.is_unlocked("unlock_boulder"), "the vault records the purchase")
	_check(not state.buy_soul_unlock("unlock_boulder"), "a second purchase is refused")
	_check(state.run.souls == 22, "a refused purchase does not spend Souls")
	_check(data.get_monster_def("slime").attack == slime_attack, "unlocks never change unit stats")
	_check(data.get_trap_def("boulder").damage == boulder_damage, "unlocks never change trap damage")

	_check(state.build.place_trap(1, "boulder"), "an unlocked trap can be placed with gold")
	_check(state.run.gold == gold_before - 89, "the unlocked trap still costs its gold price")
	_check(not state.build.place_monster(2, "wraith"), "a Souls-locked monster is refused")
	_check("locked" in state.build.last_error, "the locked placement explains why")

	state.run.souls = 19
	_check(not state.buy_soul_unlock("unlock_wraith"), "an unaffordable unlock is refused")
	_check(state.run.souls == 19, "an unaffordable unlock does not spend Souls")
	_check(not state.soul_vault.is_unlocked("unlock_wraith"), "the failed unlock stays closed")

	# A vault that does not know the option must fail closed, not silently debit.
	var live_vault = state.soul_vault
	state.run.souls = 30
	state.soul_vault = SoulVault.new({})
	var before_stale: int = state.run.souls
	_check(not state.buy_soul_unlock("unlock_gas_vent"), "a stale vault refuses the purchase")
	_check(state.run.souls == before_stale, "a stale vault does not spend Souls")
	state.soul_vault = live_vault
	state.run.souls = 1

	state.run.gold = 400
	_check(state.soul_vault.unlock("unlock_wraith"), "the Wraith option opens in the vault")
	# A missing vault in BuildSystem must match the HUD's locked presentation.
	var live_build_vault = state.build.soul_vault
	state.build.soul_vault = null
	_check(state.build.can_place_monster(2, "wraith").contains("locked"), "a missing vault keeps gated stock locked")
	_check(not state.build.place_monster(2, "wraith"), "a missing vault refuses gated placement")
	_check(state.run.gold == 400, "a missing-vault refusal spends no gold")
	state.build.soul_vault = live_build_vault
	_check(state.build.place_monster(2, "wraith"), "an unlocked monster can be bought")
	_check(
		state.run.gold == 16,
		"the unlocked monster costs its 384g roster price"
	)


func _finish() -> void:
	if _failures == 0:
		print("Souls checks passed (data, vault, gating, Souls-only purchases).")
		quit(0)
	else:
		push_error("Souls checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
