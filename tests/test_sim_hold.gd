extends TestBase

## The controller freezes raid state while a centre-screen tutorial card is on
## screen, and freezes everything except the rhythm ULT clock/minigame while the
## ring or bar owns screen centre. Both holds are presentation-driven: `RaidSim`
## keeps its pure `step()` for headless tests and the balance harness.
## Run: godot --headless --path . --script res://tests/test_sim_hold.gd

var controller: Node


func _run() -> void:
	await _test_tutorial_freeze()
	await _test_ultimate_freeze()
	_finish("Tutorial and rhythm-ULT sim holds passed.")


func _snapshot(sim: RaidSim, state: Node) -> Dictionary:
	var heroes: Array = []
	for hero in sim.heroes:
		heroes.append({
			"id": hero.id,
			"room": hero.room_id,
			"pos": hero.position_px,
			"hp": hero.hp,
			"hero_state": hero.state,
			"theft": hero.theft_gold,
			"cooldown": hero.attack_cooldown_ticks,
		})
	var monsters: Array = []
	for room_id in sim.graph.room_ids():
		for monster in sim.graph.get_room(room_id).monsters:
			monsters.append({
				"id": monster.instance_id,
				"room": monster.room_id,
				"hp": monster.hp,
				"pos": monster.position_px,
				"monster_state": monster.state,
			})
	return {
		"tick": sim.tick,
		"gold": state.run.gold,
		"theft": sim.theft_total,
		"bounty": sim.bounty_total,
		"regen": sim.monster_regen_total,
		"trap_damage": 0 if sim.traps == null else sim.traps.trap_damage_total,
		"heroes": heroes,
		"monsters": monsters,
	}


func _without_tick(snapshot: Dictionary) -> Dictionary:
	var copy: Dictionary = snapshot.duplicate(true)
	copy.erase("tick")
	return copy


func _test_tutorial_freeze() -> void:
	var boot: Dictionary = await boot_dungeon(41)
	var state: Node = boot.get("state")
	var dungeon: Node = boot.get("dungeon")
	var hud: Node = boot.get("hud")
	if state == null or dungeon == null or hud == null:
		return
	dungeon.set_process(false)
	controller = dungeon  # convenient local for the manual `_process` drive

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the raid under a tutorial")
	var sim: RaidSim = state.raid
	if sim == null:
		return
	_check(
		bool(hud.call("is_tutorial_visible")),
		"the hero-routing hint is on screen at raid start"
	)
	var before: Dictionary = _snapshot(sim, state)
	for _index in 5:
		controller._process(0.2)
	_check(
		before == _snapshot(sim, state),
		"a visible tutorial freezes ticks, movement, damage, regen, traps, loot and gold"
	)
	_check(hud.call("dismiss_tutorial"), "the tutorial can still be dismissed")
	_check(
		not bool(hud.call("is_tutorial_visible")),
		"dismissing clears the sim hold"
	)
	controller._process(0.2)
	_check(sim.tick > int(before["tick"]), "the sim resumes once the hint closes")
	dungeon.queue_free()


func _test_ultimate_freeze() -> void:
	var boot: Dictionary = await boot_dungeon(43)
	var state: Node = boot.get("state")
	var dungeon: Node = boot.get("dungeon")
	var hud: Node = boot.get("hud")
	if state == null or dungeon == null or hud == null:
		return
	dungeon.set_process(false)
	controller = dungeon
	hud.call("reset_tutorials")

	controller._select_monster("skeleton")
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 1, "a skeleton guards room 1")
	controller._handle_space()
	var sim: RaidSim = state.raid
	if sim == null:
		return
	var guard: int = 0
	while sim.ultimate.ready_room() != 1 and guard < 1200:
		sim.step()
		guard += 1
	_check(guard < 1200, "a hero reaches the guarded room")
	# The ready event queues the ULT hint; clear banners so this check isolates
	# the minigame hold rather than the tutorial hold.
	hud.call("reset_tutorials")
	controller.hovered_room = 1
	controller._handle_click()
	_check(sim.is_ultimate_active(), "a click activates the rhythm ULT")
	if not sim.is_ultimate_active():
		return

	var before: Dictionary = _snapshot(sim, state)
	for _index in 6:
		controller._process(0.1)
	var during: Dictionary = _snapshot(sim, state)
	_check(sim.tick > int(before["tick"]), "the ULT clock keeps ticking")
	_check(sim.is_ultimate_active(), "the ring/bar is still live")
	_check(
		_without_tick(before) == _without_tick(during),
		"the ULT hold freezes hero/monster HP and positions, regen, traps, loot and gold"
	)

	# The minigame still reaches its own resolution without any sim combat.
	var frames: int = 0
	while sim.is_ultimate_active() and frames < 90:
		controller._process(0.1)
		frames += 1
	_check(not sim.is_ultimate_active(), "the ULT resolves on its own clock")
	dungeon.queue_free()
