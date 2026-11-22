extends TestBase

## Headless check for the reserve deploy arrow: deploying a hatched monster
## flies a dotted arc from its reserve card to the chosen room. The arc shape is
## pure time math and the deploy has already happened when it spawns, so no
## build/gold/phase rule reads the effect.
## Run: godot --headless --path . --script res://tests/test_reserve_deploy_arrow_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var data = ctx.data
	var dungeon = ctx.dungeon
	var hud = ctx.hud
	if state == null or data == null or dungeon == null or hud == null:
		_finish()
		return
	var vfx = dungeon.vfx_layer
	if vfx == null:
		_finish()
		return

	# Pure arc: endpoints fixed, the curve lifts above the straight line.
	var start := Vector2(10.0, 20.0)
	var end := Vector2(110.0, 20.0)
	_check(vfx.deploy_arc_point(start, end, 0.0, 26.0) == start, "the arc starts at the card")
	_check(vfx.deploy_arc_point(start, end, 1.0, 26.0) == end, "the arc ends at the room")
	var mid: Vector2 = vfx.deploy_arc_point(start, end, 0.5, 26.0)
	_check(mid.y < 20.0, "the arc lifts above the straight line")
	_check(vfx.deploy_arrow_alpha(0.0) < 0.0001 and vfx.deploy_arrow_alpha(1.0) < 0.0001,
		"the dots fade at both ends")
	_check(vfx.deploy_arrow_alpha(0.5) > 0.9, "the dots are bright mid-flight")

	# Put a hatched monster in the reserve and show its card.
	var slime_def = data.get_monster_def("slime")
	var hatched: MonsterState = MonsterState.new(slime_def, 0, 9001)
	state.build.reserve.append(hatched)
	dungeon._refresh()
	_check(hud.reserve_buttons.has(9001), "the reserve card is listed")
	var anchor: Vector2 = hud.reserve_card_screen_position(9001)
	_check(anchor != Vector2.ZERO, "the reserve card has a screen anchor")

	# Select the reserve monster and deploy it into room 1.
	dungeon._select_reserve(9001)
	var room: RoomState = state.graph.get_room(1)
	var before: int = vfx.get_child_count()
	dungeon._place_selected_reserve(room)
	_check(room.monsters.size() == 1, "the reserve monster deploys")
	_check(state.run.gold == 120, "the reserve deploy is free")
	_check(vfx.get_child_count() > before, "the deploy spawns the arrow effect")
	_check(state.phase == state.Phase.BUILD, "the arrow leaves the phase alone")
	_finish("Reserve deploy arrow checks passed (lifted arc, card->room spawn, free deploy, no rule reads).")
