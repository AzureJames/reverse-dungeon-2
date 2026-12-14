extends SceneTree

## Headless M0 scene check: the main scene boots, the HUD reads run state, and
## the starting L (top row + right column) is open while the remaining rooms
## can be bought with corridors.
## Run: godot --headless --path . --script res://tests/test_m0_scene.gd

const STARTING_ROOMS := [0, 1, 5, 6, 10, 11, 15]

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	_check(state.phase == state.Phase.BUILD, "the run starts in build")
	var start_gold: int = state.run.gold
	_check(state.graph.rooms.size() == 16, "board has 16 rooms")
	_check(state.graph.corridor_count() == 6, "starting zigzag has six corridors")
	for room_id in STARTING_ROOMS:
		_check(state.graph.get_room(room_id).unlocked, "starting room %d is open" % room_id)
	_check(not state.graph.get_room(4).unlocked, "room 4 starts locked")

	var overlay = scene.get_node_or_null("BuildOverlay")
	_check(overlay != null, "the build overlay exists")

	var hud = scene.get_node_or_null("UI/HUD")
	_check(hud != null, "the HUD is a contained scene node")
	if hud == null:
		scene.queue_free()
		_finish()
		return
	var gold_label: Label = hud.gold_label
	var status_label: Label = hud.status_label
	var help_label: Label = hud.help_label
	var phase_label: Label = hud.phase_label
	var controller: Node = scene
	_check(
		gold_label != null and status_label != null and help_label != null and phase_label != null,
		"HUD widgets exist"
	)
	if gold_label == null or status_label == null or help_label == null or phase_label == null:
		scene.queue_free()
		_finish()
		return
	var data = root.get_node_or_null("DataDB")
	_check(data != null, "DataDB autoload exists")
	if data != null:
		var direct_stock: int = 0
		for def_id in data.get_monster_defs():
			if not data.get_monster_defs()[def_id].egg_only:
				direct_stock += 1
		_check(
			hud.monster_buttons.size() == direct_stock,
			"the Monsters tab lists every direct-stock monster"
		)

	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(0, 4)
	controller._handle_click()
	_check(state.graph.get_room(4).unlocked, "click unlocks room 4 from its gap")
	_check(state.graph.has_corridor(0, 4), "the clicked gap buys corridor 0-4")
	_check(state.run.gold < start_gold, "buying a corridor spends gold")
	var gold_after_first: int = state.run.gold

	_check(not state.build.buy_corridor(0, 4), "an existing corridor cannot be bought again")
	_check(state.run.gold == gold_after_first, "a repeat corridor purchase charges nothing")

	controller.hovered_room = 2
	controller.hovered_edge = Vector2i(-1, -1)
	controller._handle_click()
	_check(not state.graph.get_room(2).unlocked, "a sealed-room click does not buy")
	_check(state.run.gold == gold_after_first, "the sealed-room refusal costs nothing")

	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(4, 8)
	controller._handle_click()
	_check(state.graph.get_room(8).unlocked, "click unlocks room 8 from room 4")
	_check(state.graph.has_corridor(4, 8), "the clicked 4-8 gap is recorded")
	_check(state.run.gold < gold_after_first, "the second corridor spends gold")

	hud.new_run_button.pressed.emit()
	_check(state.run.gold == start_gold, "new run restores starting gold")
	_check(not state.graph.get_room(4).unlocked, "new run resets the board")
	_check(state.graph.corridor_count() == 6, "new run restores the starting zigzag")

	scene.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M0 scene checks passed (starting L, HUD, corridors).")
		quit(0)
	else:
		push_error("M0 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
