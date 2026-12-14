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

const STARTING_ROOMS := [0, 1, 2, 3, 7, 11, 15]
const STARTING_LINKS := [
	Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 7), Vector2i(7, 11), Vector2i(11, 15)
]

var _failures: int = 0
var _data = null


func _initialize() -> void:
	_data = root.get_node_or_null("DataDB")
	_check(_data != null, "DataDB autoload supplies economy costs")
	_test_board_shape()
	if _data != null:
		_test_corridor_flow()
		_test_gating()
		_test_affordability()
	if _failures == 0:
		print("M0 build checks passed (board, starting L, corridors, gold).")
		quit(0)
	else:
		push_error("M0 build checks failed: %d" % _failures)
		quit(1)


func _economy_costs() -> Dictionary:
	if _data == null:
		return {}
	return _data.get_costs()


func _test_board_shape() -> void:
	var graph = DungeonGraphScript.new()
	_check(graph.rooms.size() == 16, "board has 16 rooms")
	_check(graph.get_room(0).kind == RoomStateScript.Kind.ENTRANCE, "room 0 is the entrance")
	_check(graph.get_room(15).kind == RoomStateScript.Kind.HOARD, "room 15 is the hoard")
	for room_id in STARTING_ROOMS:
		_check(graph.get_room(room_id).unlocked, "starting room %d is open" % room_id)
	for edge in STARTING_LINKS:
		_check(graph.has_corridor(edge.x, edge.y), "starting corridor %d-%d exists" % [edge.x, edge.y])
	_check(graph.corridor_count() == 6, "starts with six corridors")
	_check(graph.is_reachable(0, 15), "hoard is reachable at start")
	_check(not graph.get_room(4).unlocked, "room 4 starts locked")
	_check(not graph.get_room(5).unlocked, "room 5 starts locked")
	_check(not graph.get_room(10).unlocked, "room 10 starts locked")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "board invariants pass")
	_check(graph.room_at_tile(Vector2i(7, 8)) == 0, "tile (7, 8) is the entrance")
	_check(graph.room_at_tile(Vector2i(5, 8)) == -1, "wall tiles hit no room")
	_check(graph.are_adjacent(0, 1) and graph.are_adjacent(0, 4), "entrance neighbours")
	_check(not graph.are_adjacent(0, 5), "diagonals are not links")
	_check(
		graph.edge_at_tile(Vector2i(16, 10)) == Vector2i(0, 1),
		"a horizontal gap maps to its room pair"
	)
	_check(
		graph.edge_at_tile(Vector2i(10, 14)) == Vector2i(0, 4),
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
	var costs: Dictionary = _economy_costs()
	var corridor_cost: int = int(costs.get("corridor", -1))
	_check(corridor_cost > 0, "economy supplies a positive corridor cost")
	if corridor_cost <= 0:
		return
	var graph = DungeonGraphScript.new()
	var start_gold: int = corridor_cost * 8
	var run = DungeonRunScript.new(0, start_gold)
	var build = BuildSystemScript.new(graph, run, costs)
	_check(not build.buy_corridor(0, 1), "an existing corridor cannot be bought again")
	_check(run.gold == start_gold, "failed repeat costs nothing")
	_check(not build.buy_corridor(0, 5), "non-adjacent rooms cannot be linked")
	_check(run.gold == start_gold, "an invalid edge costs nothing")
	_check(build.buy_corridor(0, 4), "buy the 0-4 gap")
	_check(run.gold == start_gold - corridor_cost, "a bought corridor charges the economy cost")
	_check(graph.get_room(4).unlocked, "room 4 unlocked")
	_check(graph.has_corridor(0, 4), "corridor 0-4 recorded")
	_check(graph.corridor_count() == 7, "seven corridors on the board")
	_check(build.buy_corridor(4, 5), "buy the 4-5 gap from open room 4")
	_check(graph.get_room(5).unlocked, "room 5 unlocks from its open endpoint")
	_check(run.gold == start_gold - 2 * corridor_cost, "second bought corridor charged")
	_check(build.buy_corridor(1, 5), "buy the open-to-open 1-5 shortcut")
	_check(graph.has_corridor(1, 5), "the shortcut is recorded")
	_check(run.gold == start_gold - 3 * corridor_cost, "the shortcut costs the economy price")
	_check(not build.buy_corridor(1, 5), "a shortcut cannot be bought twice")
	_check(run.gold == start_gold - 3 * corridor_cost, "the duplicate charges nothing")
	_check(build.buy_corridor(5, 6), "buy corridor to room 6")
	_check(graph.get_room(6).unlocked, "room 6 unlocked from room 5")
	_check(build.buy_corridor(6, 10), "buy corridor to room 10")
	_check(graph.get_room(10).unlocked, "room 10 unlocked from room 6")
	_check(build.buy_corridor(10, 14), "buy corridor to room 14")
	_check(graph.get_room(14).unlocked, "room 14 unlocked from room 10")
	_check(build.buy_corridor(13, 14), "buy corridor to room 13")
	_check(graph.get_room(13).unlocked, "room 13 unlocked from room 14")
	_check(build.buy_corridor(11, 10), "buy the open-to-open 10-11 shortcut")
	_check(graph.corridor_count() == 14, "six starting + eight bought corridors")
	_check(run.gold == 0, "eight bought corridors exhaust the starting Hoard")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "full board invariants pass")


func _test_gating() -> void:
	var costs: Dictionary = _economy_costs()
	var corridor_cost: int = int(costs.get("corridor", -1))
	_check(corridor_cost > 0, "economy supplies a positive corridor cost")
	if corridor_cost <= 0:
		return
	var graph = DungeonGraphScript.new()
	var start_gold: int = corridor_cost * 8
	var run = DungeonRunScript.new(0, start_gold)
	var build = BuildSystemScript.new(graph, run, costs)
	_check(not build.buy_corridor(5, 6), "5-6 has no open endpoint")
	_check(not build.last_error.is_empty(), "a sealed-to-sealed edge reports a reason")
	_check(run.gold == start_gold, "failed purchase costs nothing")
	_check(not build.buy_corridor(9, 10), "9-10 has no open endpoint")
	_check(run.gold == start_gold, "failed second purchase costs nothing")
	_check(not build.buy_corridor(4, 5), "4-5 has no open endpoint before either side opens")
	_check(run.gold == start_gold, "failed third purchase costs nothing")


func _test_affordability() -> void:
	var costs: Dictionary = _economy_costs()
	var corridor_cost: int = int(costs.get("corridor", -1))
	_check(corridor_cost > 1, "the corridor cost leaves room for an unaffordable remainder")
	if corridor_cost <= 1:
		return
	var graph = DungeonGraphScript.new()
	var start_gold: int = 2 * corridor_cost - 1
	var run = DungeonRunScript.new(0, start_gold)
	var build = BuildSystemScript.new(graph, run, costs)
	_check(build.buy_corridor(0, 4), "one corridor is affordable")
	_check(run.gold == start_gold - corridor_cost, "one corridor charges the economy cost")
	_check(not build.buy_corridor(1, 5), "a second corridor is unaffordable at the remainder")
	_check(run.gold == start_gold - corridor_cost, "failed purchase costs nothing")
	_check(not build.last_error.is_empty(), "unaffordable corridor reports a reason")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
