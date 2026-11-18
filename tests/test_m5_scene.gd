extends SceneTree

## Headless M5 scene check: the EGGS tab offer, repeatable egg purchases that
## share the four monster slots, incubation at RESULTS -> STORE, hatched monsters
## deploying from the reserve by click, the offer refreshing each level, and a
## lost run keeping its eggs unhatched until R starts a fresh run.
## Run: godot --headless --path . --script res://tests/test_m5_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var state = root.get_node_or_null("GameState")
	var data = root.get_node_or_null("DataDB")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null or data == null:
		_finish()
		return
	state.new_run()
	_check(not data.has_errors(), "DataDB loads without errors")

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	await process_frame
	var controller: Node = dungeon
	controller.set_process(false)
	var hud = dungeon.get_node_or_null("UI/HUD")
	_check(hud != null, "the dungeon HUD exists")
	if hud == null:
		dungeon.queue_free()
		_finish()
		return
	var status_label: Label = hud.status_label
	var egg_offer_card: Button = hud.egg_offer_card
	var egg_status_label: Label = hud.egg_status_label
	var egg_list: VBoxContainer = hud.egg_list
	var reserve_list: VBoxContainer = hud.reserve_list
	_check(status_label != null, "the HUD status strip exists")
	_check(egg_offer_card != null, "the EGGS tab has one offer card")
	_check(egg_status_label != null, "the EGGS tab has an incubation line")
	_check(egg_list != null, "the EGGS tab list exists")
	_check(reserve_list != null, "the reserve list exists")
	if egg_offer_card == null or egg_status_label == null or egg_list == null:
		dungeon.queue_free()
		_finish()
		return

	var tab_buttons: Dictionary = hud.tab_buttons
	_check(tab_buttons.size() == 5, "the sidebar has five tabs")
	var eggs_tab: Button = tab_buttons.get("eggs", null)
	_check(eggs_tab != null and eggs_tab.text == "EGGS", "the eggs tab is labelled")
	_check(not egg_list.is_visible_in_tree(), "the eggs list starts hidden")
	var offer: EggDef = state.build.egg_offer
	_check(offer != null, "level 1 has an egg offer")
	if offer == null:
		dungeon.queue_free()
		_finish()
		return
	_check(offer.min_level == 1, "the level-1 offer is a cheap row")
	_check(egg_offer_card.get_node("Name").text == offer.display_name, "the card names the offer")
	_check(egg_offer_card.get_node("Price").text == "%dg" % offer.price, "the card shows the price")
	_check("Hatches in 1 raid" in egg_offer_card.get_node("Subtitle").text, "the card shows incubation")
	_check(egg_status_label.text == "0 incubating · 0 reserve", "the tab starts empty")
	_check(not egg_offer_card.disabled, "the offer card is clickable in build")

	if eggs_tab != null:
		eggs_tab.pressed.emit()
		_check(egg_list.is_visible_in_tree(), "the eggs tab shows the offer and reserve")
		_check(not hud.monster_buttons["slime"].get_parent().is_visible_in_tree(), "the roster hides")
		_check(not hud.trap_list.is_visible_in_tree(), "the traps stay hidden")
		_check(not hud.items_list.is_visible_in_tree(), "the items stay hidden")

	# Buy the offered egg four times; eggs and guards share the same four slots.
	var room: RoomState = state.graph.get_room(1)
	var start_gold: int = state.run.gold
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	egg_offer_card.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_EGG, "the offer card selects the egg")
	controller._handle_click()
	_check(room.eggs.size() == 1, "a click places the egg")
	_check(state.run.gold == start_gold - offer.price, "the egg charges half the monster")
	_check("hatches in 1 raid" in status_label.text, "the HUD explains the incubation")
	_check(egg_status_label.text == "1 incubating · 0 reserve", "the tab counts the egg")
	_check(room.content_slot_count() == 1, "the egg uses a monster slot")
	for index in 3:
		controller.hovered_room = 1
		egg_offer_card.pressed.emit()
		controller._handle_click()
	_check(room.eggs.size() == 4, "repeat purchases fill all four slots")
	_check(state.run.gold == start_gold - offer.price * 4, "four eggs charge four prices")
	_check(egg_status_label.text == "4 incubating · 0 reserve", "the tab counts four eggs")

	controller.hovered_room = 1
	egg_offer_card.pressed.emit()
	controller._handle_click()
	_check(room.eggs.size() == 4, "a fifth egg is rejected")
	_check("already holds 4 monster slots" in status_label.text, "the HUD explains the slot cap")
	_check(state.run.gold == start_gold - offer.price * 4, "the rejected egg costs nothing")

	controller._select_monster("slime")
	controller._handle_click()
	_check(room.monsters.is_empty(), "a guard cannot join a full egg room")
	_check("monster slots" in status_label.text, "the guard refusal explains the slots")

	controller.hovered_room = 0
	egg_offer_card.pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(0).eggs.is_empty(), "the entrance cannot hold an egg")
	_check("cannot hold" in status_label.text, "the HUD explains fixed rooms")

	# A level-1 raid walks past the inert eggs. They survive RESULTS and only
	# hatch when the store opens.
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the egg raid")
	_check(state.raid != null and state.raid.heroes.size() == 2, "the L1 wave has two peasants")
	if state.raid == null:
		dungeon.queue_free()
		_finish()
		return
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RESULTS, "the egg raid reaches results")
	_check(room.eggs.size() == 4, "eggs do not hatch while results hold")
	_check(state.build.reserve.is_empty(), "results leave the reserve empty")

	controller._advance_results_exit(1.0)
	_check(state.phase == state.Phase.RESULTS, "results hold before the fade")
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.STORE, "the fade opens the store in place")
	_check(state.run.level == 2, "the store advances the level")
	_check(room.eggs.is_empty(), "the four eggs hatch at RESULTS -> STORE")
	_check(state.build.incubating_count() == 0, "nothing is left incubating")
	_check(state.build.reserve.size() == 4, "four monsters wait in the reserve")
	_check(state.last_hatched.size() == 4, "the transition records four hatches")
	_check(egg_status_label.text == "0 incubating · 4 reserve", "the tab counts the reserve")
	_check(hud.reserve_buttons.size() == 4, "the reserve lists four deployable cards")
	_check(not reserve_list.is_visible_in_tree(), "the store opens on the monsters tab")
	if eggs_tab != null:
		eggs_tab.pressed.emit()
		_check(egg_list.is_visible_in_tree(), "the eggs tab shows the reserve")
	_check(state.build.egg_offer_level == 2, "the store rolls a level-2 offer")
	_check(
		egg_offer_card.get_node("Name").text == state.build.egg_offer.display_name,
		"the card follows the refreshed offer"
	)

	# Deploy one hatched monster for free by clicking its reserve card, then a room.
	var reserve_id: int = int(hud.reserve_buttons.keys()[0])
	var reserve_name: String = state.build.find_reserve(reserve_id).display_name
	var gold_before: int = state.run.gold
	hud.reserve_buttons[reserve_id].pressed.emit()
	_check(controller.selected_kind == hud.SELECT_RESERVE, "a reserve card selects the monster")
	_check(controller.selected_reserve_id == reserve_id, "the selected reserve id is kept")
	controller.hovered_room = 5
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(state.graph.get_room(5).monsters.size() == 1, "a click deploys the reserve monster")
	var deployed: MonsterState = state.graph.get_room(5).monsters[0]
	_check(deployed.instance_id == reserve_id, "the deployed instance is the reserve one")
	_check(deployed.home_room_id == 5, "deployment moves the monster's home")
	_check(state.run.gold == gold_before, "reserve deployment is free")
	_check(state.build.reserve.size() == 3, "deployment empties one reserve slot")
	_check(hud.reserve_buttons.size() == 3, "the reserve card disappears")
	_check("%s deployed" % reserve_name in status_label.text, "the HUD confirms the deployment")
	_check(egg_status_label.text == "0 incubating · 3 reserve", "the tab counts the deployed reserve")

	hud.action_button.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "BACK TO DUNGEON returns to build")
	_check(hud.action_button.text == "START RAID", "the action button restarts raids")
	_check(state.run.level == 2, "the build keeps the advanced level")
	_check(egg_list.is_visible_in_tree() == false, "the build tab resets to monsters")
	var level_two_offer: EggDef = state.build.egg_offer
	_check(
		level_two_offer != null and level_two_offer.is_offered_at(2),
		"the level-2 offer is live"
	)

	# A lost run never reaches the store: its egg stays put until R wipes the run.
	controller.hovered_room = 2
	egg_offer_card.pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(2).eggs.size() == 1, "the wipe-test egg is placed")
	_check(egg_status_label.text == "1 incubating · 3 reserve", "the tab counts the wipe-test egg")
	deployed.attack = 0
	deployed.max_hp = 1
	deployed.hp = 1
	state.run.gold = 0
	controller._refresh()
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the broke run starts a raid")
	guard = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check("hoard is empty" in status_label.text, "the HUD explains the loss")
	_check(state.graph.get_room(2).eggs.size() == 1, "a lost run leaves its egg unhatched")
	_check(state.build.reserve.size() == 3, "a lost run does not hatch into the reserve")
	_check(state.last_hatched.is_empty(), "a lost run clears the hatch record")
	_check(state.run.level == 2, "a loss never advances the level")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run")
	_check(state.run.level == 1, "the fresh run restarts at level 1")
	_check(state.run.gold == 120, "the fresh run refills the hoard")
	_check(state.graph.get_room(2).eggs.is_empty(), "the fresh run drops unhatched eggs")
	_check(state.build.reserve.is_empty(), "the fresh run drops the reserve")
	_check(state.build.incubating_count() == 0, "the fresh run has nothing incubating")
	_check(state.build.egg_offer != null and state.build.egg_offer_level == 1, "the fresh offer is level 1")
	_check(egg_status_label.text == "0 incubating · 0 reserve", "the tab resets")
	_check(hud.reserve_buttons.is_empty(), "the reserve cards reset")

	dungeon.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M5 scene checks passed (EGGS tab, slot sharing, hatch at store, reserve deploy, loss keeps eggs, R resets).")
		quit(0)
	else:
		push_error("M5 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
