class_name TestBase
extends SceneTree

## Shared harness for headless `tests/test_*.gd` scripts. Extend this instead of
## SceneTree to inherit the failure counter, `_check()`, `_finish()`, and the
## dungeon bootstrap. A new scene test is then just its own assertions.
## The runner ignores this folder (it only discovers `tests/test_*.gd`).

var _failures: int = 0


func _initialize() -> void:
	# Subclasses that define _run() get the same deferred start the old
	# per-file boilerplate provided. Tests with a custom _initialize() override.
	if has_method("_run"):
		call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)


func _finish(message: String = "") -> void:
	if _failures == 0:
		if not message.is_empty():
			print(message)
		quit(0)
	else:
		push_error("Test checks failed: %d" % _failures)
		quit(1)


## Boots a fresh run and `dungeon.tscn` into the tree. Call with `await`, then
## pull `state`, `data`, `dungeon`, and `hud` from the returned Dictionary.
## Failures are recorded via `_check()` so a missing node still ends with the
## right exit code; callers should return early when a node they need is null.
func boot_dungeon(seed_value: int = 17) -> Dictionary:
	root.size = Vector2i(1152, 648)
	var state: Node = root.get_node_or_null("GameState")
	var data: Node = root.get_node_or_null("DataDB")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null:
		return {}
	state.new_run(seed_value)
	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		return {}
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame
	var hud: Node = dungeon.get_node_or_null("UI/HUD")
	_check(hud != null, "the dungeon has a HUD")
	return {
		"state": state,
		"data": data,
		"dungeon": dungeon,
		"hud": hud,
	}


## Common HUD VFX assertion: a control has returned to its normal scale.
func at_rest(control: Control) -> bool:
	return control.scale.is_equal_approx(Vector2.ONE)
