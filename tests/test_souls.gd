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
	_check(not defs.is_empty(), "the vault loads an options table")
	for unlock_id in defs:
		var def: SoulUnlockDef = data.get_soul_unlock(unlock_id)
		_check(def != null, "%s loads" % unlock_id)
		if def == null:
			continue
		_check(
			def.kind == SoulUnlockDef.KIND_TRAP
				or def.kind == SoulUnlockDef.KIND_MONSTER
				or def.kind == SoulUnlockDef.KIND_ITEM,
			"%s targets a valid stock kind" % unlock_id
		)
		_check(not def.ref_id.is_empty(), "%s names a store row" % unlock_id)
		_check(def.cost > 0, "%s has a Souls cost" % unlock_id)
		var ref_def = null
		if def.kind == SoulUnlockDef.KIND_MONSTER:
			ref_def = data.get_monster_def(def.ref_id)
		elif def.kind == SoulUnlockDef.KIND_TRAP:
			ref_def = data.get_trap_def(def.ref_id)
		elif def.kind == SoulUnlockDef.KIND_ITEM:
			ref_def = data.get_item_def(def.ref_id)
		_check(ref_def != null, "%s has a real store row" % unlock_id)
	_check(
		data.get_monster_def("blue_dragon") != null
			and not data.get_monster_def("blue_dragon").egg_only,
		"the Blue Dragon is a direct-stock monster"
	)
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
				"name": "A", "cost": 1, "subtitle": "first row"
			},
			{
				"id": "unlock_probe_b", "kind": "trap", "ref_id": "boulder",
				"name": "B", "cost": 1, "subtitle": "duplicate row"
			},
		]
	}
	probe._validate_souls(table)
	_check(probe.has_errors(), "a duplicate unlock ref fails validation")
	_check(probe.get_soul_unlock("unlock_probe_a") != null, "the first row is kept")
	_check(probe.get_soul_unlock("unlock_probe_b") == null, "the duplicate row is skipped")


func _test_vault(data: Node) -> void:
	var vault := SoulVault.new(data.get_soul_unlocks())
	_check(
		vault.defs().size() == data.get_soul_unlocks().size(),
		"the vault keeps the option table"
	)
	_check(vault.is_content_unlocked("monster", "slime"), "ungated stock is always available")
	_check(vault.is_content_unlocked("trap", "spike_pit"), "ungated traps are always available")
	_check(not vault.is_content_unlocked("trap", "boulder"), "Boulder starts Souls-locked")
	_check(not vault.is_content_unlocked("monster", "seer"), "Seer starts Souls-locked")
	_check(vault.unlock("unlock_boulder"), "a Souls purchase unlocks once")
	_check(not vault.unlock("unlock_boulder"), "the same unlock cannot be bought twice")
	_check(vault.is_content_unlocked("trap", "boulder"), "the unlocked trap joins direct stock")
	_check(not vault.is_content_unlocked("monster", "seer"), "other locks stay closed")
	_check(
		not vault.is_content_unlocked("monster", "blue_dragon"),
		"Blue Dragon starts Souls-locked"
	)
	_check(vault.unlock("unlock_blue_dragon"), "the Blue Dragon unlock can be bought")
	_check(
		vault.is_content_unlocked("monster", "blue_dragon"),
		"the Blue Dragon joins direct stock"
	)
	_check(not vault.unlock("missing_unlock"), "unknown unlocks are refused")


func _test_purchase(data: Node, state: Node) -> void:
	# A fresh vault keeps the option set isolated from other headless checks.
	state.soul_vault = SoulVault.new(data.get_soul_unlocks())
	state.new_run(12345)
	_check(state.build.soul_vault == state.soul_vault, "the build shares the session vault")
	_check(state.phase == state.Phase.BUILD, "Souls can be spent in BUILD")

	var boulder_option: SoulUnlockDef = data.get_soul_unlock("unlock_boulder")
	var seer_option: SoulUnlockDef = data.get_soul_unlock("unlock_seer")
	var boulder_price: int = data.get_trap_price("boulder")
	var seer_price: int = data.get_monster_def("seer").cost
	state.run.souls = boulder_option.cost + seer_option.cost
	var gold_before: int = state.run.gold
	var souls_before: int = state.run.souls
	var slime_attack: int = data.get_monster_def("slime").attack
	var boulder_damage: int = data.get_trap_def("boulder").damage
	_check(state.buy_soul_unlock("unlock_boulder"), "an affordable option buys")
	_check(state.run.souls == souls_before - boulder_option.cost, "the Souls total falls by the option cost")
	_check(state.run.gold == gold_before, "a Souls purchase never spends gold")
	_check(state.soul_vault.is_unlocked("unlock_boulder"), "the vault records the purchase")
	_check(not state.buy_soul_unlock("unlock_boulder"), "a second purchase is refused")
	_check(state.run.souls == souls_before - boulder_option.cost, "a refused purchase does not spend Souls")
	_check(data.get_monster_def("slime").attack == slime_attack, "unlocks never change unit stats")
	_check(data.get_trap_def("boulder").damage == boulder_damage, "unlocks never change trap damage")

	state.run.earn(boulder_price)
	var gold_before_placement: int = state.run.gold
	_check(state.build.place_trap(1, "boulder"), "an unlocked trap can be placed with gold")
	_check(
		state.run.gold == gold_before_placement - boulder_price,
		"the unlocked trap still costs its gold price"
	)
	_check(not state.build.place_monster(5, "seer"), "a Souls-locked monster is refused")

	state.run.souls = seer_option.cost - 1
	var souls_short: int = state.run.souls
	_check(not state.buy_soul_unlock("unlock_seer"), "an unaffordable unlock is refused")
	_check(state.run.souls == souls_short, "an unaffordable unlock does not spend Souls")
	_check(not state.soul_vault.is_unlocked("unlock_seer"), "the failed unlock stays closed")

	# A vault that does not know the option must fail closed, not silently debit.
	var live_vault = state.soul_vault
	state.run.souls = boulder_option.cost + seer_option.cost
	state.soul_vault = SoulVault.new({})
	var before_stale: int = state.run.souls
	var stale_option_id: String = "unlock_gas_vent"
	_check(data.get_soul_unlock(stale_option_id) != null, "the stale-check option exists in the table")
	_check(not state.buy_soul_unlock(stale_option_id), "a stale vault refuses the purchase")
	_check(state.run.souls == before_stale, "a stale vault does not spend Souls")
	state.soul_vault = live_vault

	state.run.earn(500)
	var gold_after_topup: int = state.run.gold
	_check(state.soul_vault.unlock("unlock_seer"), "the Seer option opens in the vault")
	# A missing vault in BuildSystem must keep gated stock unavailable.
	var live_build_vault = state.build.soul_vault
	state.build.soul_vault = null
	_check(not state.build.can_place_monster(5, "seer").is_empty(), "a missing vault keeps gated stock locked")
	_check(not state.build.place_monster(5, "seer"), "a missing vault refuses gated placement")
	_check(state.run.gold == gold_after_topup, "a missing-vault refusal spends no gold")
	state.build.soul_vault = live_build_vault
	_check(state.build.place_monster(5, "seer"), "an unlocked monster can be bought")
	_check(
		state.run.gold == gold_after_topup - seer_price,
		"the unlocked monster costs its roster price"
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

