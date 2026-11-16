extends SceneTree

## Headless M0 acceptance check: fixed board, starting L layout, corridor-gated
## room unlocks. The top row + right column start open and connected; the other
## six rooms are bought with corridors.
## Run: godot --headless --path . --script res://tests/test_m0.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const RoomStateScript = preload("res://scripts/model/room_state.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")

const COSTS := {"corridor": 15, "lock_and_key": 60}
const STARTING_ROOMS := [0, 1, 2, 5, 8, 11]
const STARTING_LINKS := [
	Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 5), Vector2i(5, 8), Vector2i(8, 11)
]

var _failures: int = 0


func _initialize() -> void:
	_test_board_shape()
	_test_corridor_flow()
	_test_gating()
	_test_affordability()
	if _failures == 0:
		print("M0 build checks passed (board, starting L, corridors, gold).")
		quit(0)
	else:
		push_error("M0 build checks failed: %d" % _failures)
		quit(1)


func _test_board_shape() -> void:
	var graph = DungeonGraphScript.new()
	_check(graph.rooms.size() == 12, "board has 12 rooms")
	_check(graph.get_room(0).kind == RoomStateScript.Kind.ENTRANCE, "room 0 is the entrance")
	_check(graph.get_room(11).kind == RoomStateScript.Kind.HOARD, "room 11 is the hoard")
	for room_id in STARTING_ROOMS:
		_check(graph.get_room(room_id).unlocked, "starting room %d is open" % room_id)
	for edge in STARTING_LINKS:
		_check(graph.has_corridor(edge.x, edge.y), "starting corridor %d-%d exists" % [edge.x, edge.y])
	_check(graph.corridor_count() == 5, "starts with five corridors")
	_check(graph.is_reachable(0, 11), "hoard is reachable at start")
	_check(not graph.get_room(3).unlocked, "room 3 starts locked")
	_check(not graph.get_room(6).unlocked, "room 6 starts locked")
	_check(not graph.get_room(9).unlocked, "room 9 starts locked")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "board invariants pass")
	_check(graph.room_at_tile(Vector2i(7, 8)) == 0, "tile (7, 8) is the entrance")
	_check(graph.room_at_tile(Vector2i(5, 8)) == -1, "wall tiles hit no room")
	_check(graph.are_adjacent(0, 1) and graph.are_adjacent(0, 3), "entrance neighbours")
	_check(not graph.are_adjacent(0, 4), "diagonals are not links")
	_check(
		graph.edge_at_tile(Vector2i(16, 10)) == Vector2i(0, 1),
		"a horizontal gap maps to its room pair"
	)
	_check(
		graph.edge_at_tile(Vector2i(10, 14)) == Vector2i(0, 3),
		"a vertical gap maps to its room pair"
	)
	_check(
		graph.edge_at_tile(Vector2i(7, 8)) == DungeonGraphScript.INVALID_EDGE,
		"a room tile is not a corridor gap"
	)
	_check(
		graph.edge_at_tile(Vector2i(1, 1)) == DungeonGraphScript.INVALID_EDGE,
		"outside the board is not a corridor gap"
	)


func _test_corridor_flow() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS)
	_check(not build.buy_corridor(0, 1), "an existing corridor cannot be bought again")
	_check(run.gold == 120, "failed repeat costs nothing")
	_check(not build.buy_corridor(0, 4), "non-adjacent rooms cannot be linked")
	_check(run.gold == 120, "an invalid edge costs nothing")
	_check(build.buy_corridor(0, 3), "buy the 0-3 gap")
	_check(run.gold == 105, "corridor costs 15g")
	_check(graph.get_room(3).unlocked, "room 3 unlocked")
	_check(graph.has_corridor(0, 3), "corridor 0-3 recorded")
	_check(graph.corridor_count() == 6, "six corridors on the board")
	_check(build.buy_corridor(4, 5), "buy the 4-5 gap from open room 5")
	_check(graph.get_room(4).unlocked, "room 4 unlocks from its open endpoint")
	_check(run.gold == 90, "second bought corridor charged")
	_check(build.buy_corridor(3, 4), "buy the open-to-open 3-4 shortcut")
	_check(graph.has_corridor(3, 4), "the shortcut is recorded")
	_check(run.gold == 75, "the shortcut costs the same 15g")
	_check(not build.buy_corridor(3, 4), "a shortcut cannot be bought twice")
	_check(run.gold == 75, "the duplicate charges nothing")
	_check(build.buy_corridor(4, 7), "buy corridor to room 7")
	_check(graph.get_room(7).unlocked, "room 7 unlocked from room 4")
	_check(build.buy_corridor(6, 7), "buy corridor to room 6")
	_check(graph.get_room(6).unlocked, "room 6 unlocked from room 7")
	_check(build.buy_corridor(6, 9), "buy corridor to room 9")
	_check(graph.get_room(9).unlocked, "room 9 unlocked from room 6")
	_check(build.buy_corridor(9, 10), "buy corridor to room 10")
	_check(graph.get_room(10).unlocked, "room 10 unlocked from room 9")
	_check(build.buy_corridor(10, 11), "buy the open-to-open hoard shortcut")
	_check(graph.corridor_count() == 13, "five starting + eight bought corridors")
	_check(run.gold == 0, "eight bought corridors cost 120g")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "full board invariants pass")


func _test_gating() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS)
	_check(not build.buy_corridor(3, 6), "3-6 has no open endpoint")
	_check(not build.last_error.is_empty(), "a sealed-to-sealed edge reports a reason")
	_check(run.gold == 120, "failed purchase costs nothing")
	_check(not build.buy_corridor(6, 9), "6-9 has no open endpoint")
	_check(run.gold == 120, "failed second purchase costs nothing")
	_check(not build.buy_corridor(3, 4), "3-4 has no open endpoint before either side opens")
	_check(run.gold == 120, "failed third purchase costs nothing")


func _test_affordability() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 20)
	var build = BuildSystemScript.new(graph, run, COSTS)
	_check(build.buy_corridor(0, 3), "corridor affordable with 20g")
	_check(run.gold == 5, "gold down to 5g")
	_check(not build.buy_corridor(4, 5), "second corridor unaffordable at 5g")
	_check(run.gold == 5, "failed purchase costs nothing")
	_check(not build.last_error.is_empty(), "unaffordable corridor reports a reason")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
