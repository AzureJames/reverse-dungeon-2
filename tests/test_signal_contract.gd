extends TestBase

## Phase 0 characterization: every EventBus fact keeps its declared name and
## arity, and real raid facts still reach the bus through GameState's relays.
## The Phase 1 FactRelay extraction must not change either contract.

const EXPECTED_ARITIES: Dictionary = {
	"phase_changed": 2,
	"hoard_changed": 1,
	"room_unlocked": 1,
	"corridor_bought": 4,
	"corridor_sold": 3,
	"lock_placed": 4,
	"purchase_made": 3,
	"purchase_refunded": 3,
	"monster_sold": 3,
	"trap_sold": 2,
	"wave_spawned": 1,
	"hero_downed": 2,
	"unit_downed": 2,
	"egg_destroyed": 2,
	"ultimate_ready": 1,
	"ultimate_circle_resolved": 3,
	"ultimate_resolved": 3,
	"trap_activated": 2,
	"trap_triggered": 4,
	"trap_revealed": 3,
	"unit_damaged": 4,
	"hero_damaged": 4,
	"hero_healed": 3,
	"hero_attacked": 4,
	"unit_attacked": 3,
	"ranged_attacked": 6,
	"monster_regenerated": 3,
	"monsters_restored": 1,
	"bounty_paid": 3,
	"theft_taken": 3,
	"lock_blocked": 2,
	"lock_picked": 2,
	"key_retrieved": 2,
	"raid_ended": 1,
	"run_ended": 2,
}

class Capture:
	var events: Array[Dictionary] = []

	func one(a: Variant, signal_name: String) -> void:
		events.append({"signal": signal_name, "args": [a]})

	func two(a: Variant, b: Variant, signal_name: String) -> void:
		events.append({"signal": signal_name, "args": [a, b]})

	func three(a: Variant, b: Variant, c: Variant, signal_name: String) -> void:
		events.append({"signal": signal_name, "args": [a, b, c]})

	func four(a: Variant, b: Variant, c: Variant, d: Variant, signal_name: String) -> void:
		events.append({"signal": signal_name, "args": [a, b, c, d]})

	func six(
		a: Variant, b: Variant, c: Variant, d: Variant, e: Variant, f: Variant,
		signal_name: String
	) -> void:
		events.append({"signal": signal_name, "args": [a, b, c, d, e, f]})


func _run() -> void:
	var state: Node = root.get_node_or_null("GameState")
	var bus: Node = root.get_node_or_null("EventBus")
	_check(state != null and bus != null, "GameState and EventBus autoloads exist")
	if state == null or bus == null:
		_finish("Signal contract checks failed (missing autoload).")
		return

	for signal_name in EXPECTED_ARITIES.keys():
		_check(bus.has_signal(signal_name), "EventBus declares %s" % signal_name)
		_check(
			_declared_arity(bus, signal_name) == int(EXPECTED_ARITIES[signal_name]),
			"%s keeps its declared arity" % signal_name
		)

	var capture := Capture.new()
	_connect_all(bus, capture)
	state.new_run(17)
	_check(state.build.place_monster(1, "slime"), "signal run places a slime")
	_check(state.build.place_trap(5, "spike_pit"), "signal run places a trap")
	_check(state.start_raid(), "signal run starts the raid")
	var raid: RaidSim = state.raid
	if raid != null:
		var guard: int = 0
		while not raid.call("is_finished") and guard < 6000:
			raid.call("step")
			guard += 1

	for required in ["phase_changed", "hoard_changed", "wave_spawned", "unit_damaged", "hero_damaged", "raid_ended"]:
		_check(_seen(capture, str(required)), "a real raid relays %s" % required)
	for event in capture.events:
		_check(
			int(event["args"].size()) == int(EXPECTED_ARITIES[str(event["signal"])]),
			"%s arrived with %d args" % [event["signal"], event["args"].size()]
		)
	_finish("Signal contract checks passed (names, arities, live relay path).")


func _declared_arity(bus: Node, signal_name: String) -> int:
	for info in bus.get_signal_list():
		if str(info.get("name", "")) == signal_name:
			return int(info.get("args", []).size())
	return -1


func _connect_all(bus: Node, capture: Capture) -> void:
	var methods := {
		1: Callable(capture, "one"),
		2: Callable(capture, "two"),
		3: Callable(capture, "three"),
		4: Callable(capture, "four"),
		6: Callable(capture, "six"),
	}
	for signal_name in EXPECTED_ARITIES.keys():
		var arity: int = int(EXPECTED_ARITIES[signal_name])
		bus.connect(signal_name, methods[arity].bind(signal_name))


func _seen(capture: Capture, signal_name: String) -> bool:
	for event in capture.events:
		if str(event["signal"]) == signal_name:
			return true
	return false

