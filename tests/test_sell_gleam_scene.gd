extends TestBase

## Headless check for the BUILD-only SELL button forge gleam. A thin bright
## slash sweeps the live button on a loop; its clock only advances while a sell
## target is hovered, so no animation runs during a raid or while idle. The
## sweep is pure time math and never touches the sale/economy path.
## Run: godot --headless --path . --script res://tests/test_sell_gleam_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	if state == null or dungeon == null:
		_finish()
		return
	var view = dungeon.get_node_or_null("UnitView")
	if view == null:
		_finish()
		return

	# The sweep loops in [0, 1) and fades at both ends so the wrap is invisible.
	var period: float = view.SELL_GLEAM_PERIOD_SECONDS
	_check(
		view.sell_gleam_progress(0.0) == 0.0
		and view.sell_gleam_progress(period * 0.999) < 1.0,
		"the gleam phase loops within [0, 1)"
	)
	_check(
		absf(view.sell_gleam_progress(period * 1.5) - 0.5) < 0.0001,
		"the gleam phase wraps on its period"
	)
	_check(view.sell_gleam_alpha(0.0) < 0.02, "the gleam is dark at the sweep start")
	_check(view.sell_gleam_alpha(period * 0.5) > 0.8, "the gleam peaks mid-sweep")
	_check(view.sell_gleam_alpha(period * 0.999) < 0.02, "the gleam fades before wrapping")

	# Place a monster and hover it so the forged button goes live.
	_check(state.build.place_monster(1, "skeleton"), "place a skeleton for the gleam test")
	var room: RoomState = state.graph.get_room(1)
	if room.monsters.is_empty():
		_finish()
		return
	var monster_id: int = room.monsters[0].instance_id
	view.set_hovered_monster(monster_id)
	_check(view.has_sell_button(), "hovering the monster arms the gleam clock")

	var gold_before: int = state.run.gold
	var t0: float = view._sell_time
	view._process(0.6)
	_check(view._sell_time > t0 + 0.5, "the gleam clock advances while hovered")
	_check(view.sell_gleam_alpha(view._sell_time) > 0.0, "a live button shows a gleam")
	_check(state.run.gold == gold_before, "the sweep spends no gold")

	# Clearing the hover stops the clock (no idle animation).
	view.set_hovered_monster(-1)
	_check(not view.has_sell_button(), "clearing hover hides the sell button")
	var held: float = view._sell_time
	view._process(0.6)
	_check(view._sell_time == held, "the gleam clock holds when nothing is hovered")

	# RAID disables the affordance entirely, so the clock cannot advance.
	view.set_hovered_monster(monster_id)
	state.start_raid()
	view.clear_sell_target()
	_check(not view.has_sell_button(), "the sell button is hidden during a raid")
	var raid_time: float = view._sell_time
	view._process(0.6)
	_check(view._sell_time == raid_time, "the gleam clock is frozen during a raid")
	_check(state.phase == state.Phase.RAID, "the gleam leaves the phase alone")
	_finish("Sell button forge gleam checks passed (looping sweep, hover-only clock, no economy reads).")
