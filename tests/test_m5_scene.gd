extends SceneTree

## Headless M5 scene check: the Monsters tab carries Buy Monster/Buy Egg rows,
## the egg status and the reserve (no EGGS tab or offer card); eggs share the
## four monster slots, survive RESULTS and hatch straight into BUILD; a living
## egg can be smashed by heroes with no hatch or credit; a lost run keeps its
## eggs until R starts a fresh run.
## Run: godot --headless --path . --script res://tests/test_m5_scene.gd

const HeroStateScript = preload("res://scripts/model/hero_state.gd")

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
	state.new_run(3)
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
	var egg_status_label: Label = hud.egg_status_label
	var reserve_header: Label = hud.reserve_header
	var reserve_list: VBoxContainer = hud.reserve_list
	var monsters_header: Label = hud.monsters_header
	var monster_list: VBoxContainer = hud.monster_rows["slime"].get_parent()
	var trap_list: VBoxContainer = hud.trap_list
	var items_list: VBoxContainer = hud.items_list
	var soul_list: VBoxContainer = hud.soul_list
	var unlock_button: Button = hud.unlock_layer_button
	_check(status_label != null, "the HUD status strip exists")
	_check(egg_status_label != null, "the Monsters tab has an incubation line")
	_check(reserve_list != null, "the Monsters tab has a reserve list")
	_check(reserve_list != null and reserve_list.get_parent() == monster_list, "the reserve lives on the Monsters tab")
	_check(
		not TestHelpers.has_property(hud, "egg_list") and not TestHelpers.has_property(hud, "egg_offer_card"),
		"there is no EGGS tab offer machinery"
	)
	if egg_status_label == null or reserve_list == null:
		dungeon.queue_free()
		_finish()
		return

	var tab_buttons: Dictionary = hud.tab_buttons
	_check(tab_buttons.size() == 3, "the sidebar has exactly three stock tabs")
	_check(tab_buttons.has(hud.TAB_MONSTERS), "the Monsters tab is registered")
	_check(tab_buttons.has(hud.TAB_TRAPS), "the Traps tab is registered")
	_check(tab_buttons.has(hud.TAB_ITEMS), "the Items tab is registered")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(
		unlock_button != null and unlock_button.text == "UNLOCKS",
		"the UNLOCKS layer is a separate button"
	)
	_check(not tab_buttons.has("eggs"), "there is no EGGS tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_EGGS"),
		"the TAB_EGGS constant is gone"
	)
	var monsters_tab: Button = tab_buttons.get(hud.TAB_MONSTERS)
	var traps_tab: Button = tab_buttons.get(hud.TAB_TRAPS)
	var items_tab: Button = tab_buttons.get(hud.TAB_ITEMS)
	_check(monsters_tab != null and monsters_tab.text == "MONSTERS", "the monsters tab is labelled")
	_check(traps_tab != null and traps_tab.text == "TRAPS", "the traps tab is labelled")
	_check(items_tab != null and items_tab.text == "ITEMS", "the items tab is labelled")
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the layer starts hidden")
	_check(monster_list.is_visible_in_tree(), "monsters are the default tab")
	_check(not trap_list.is_visible_in_tree(), "traps start hidden")
	_check(not items_list.is_visible_in_tree(), "items start hidden")

	var egg_buttons: Dictionary = hud.monster_egg_buttons
	var slime_egg_button: Button = egg_buttons["slime"]
	_check(slime_egg_button.text.begins_with("BUY EGG ·"), "each monster row has a Buy Egg button")
	_check(not slime_egg_button.disabled, "cheap eggs are buyable at level 1")
	_check(egg_buttons["zombie"].disabled, "a level-4 egg is gated at level 1")
	_check(hud.monster_buttons["dragon_whelp"].disabled, "Dragon Whelp has no direct Buy Monster")
	_check(not egg_buttons["dragon_whelp"].disabled, "the whelp egg opens at level 1")
	_check(egg_buttons["golem"].disabled, "the level-10 golem egg is gated at level 1")
	_check(egg_status_label.text == "0 incubating · 0 reserve", "the tab starts empty")
	_check(
		not reserve_header.is_visible_in_tree()
		and not reserve_list.is_visible_in_tree()
		and not monsters_header.is_visible_in_tree(),
		"no hatched monsters means no hatched section or roster divider"
	)

	# Souls gates direct stock only; min_level gates Buy Egg only.
	var gold_before_gates: int = state.run.gold
	state.run.level = 6
	controller._refresh()
	_check(not hud.monster_buttons["wraith"].disabled, "the gated wraith row stays clickable")
	_check(
		hud.monster_buttons["wraith"].get_node("Price").text == "20 SOULS",
		"the wraith row still prices its Souls unlock"
	)
	_check(not egg_buttons["wraith"].disabled, "Souls do not gate the wraith egg")
	state.run.level = 10
	controller._refresh()
	_check(not egg_buttons["golem"].disabled, "the golem egg opens at level 10")
	state.run.level = 1
	controller._refresh()
	_check(egg_buttons["golem"].disabled, "the golem egg closes again at level 1")
	_check(egg_buttons["wraith"].disabled, "the wraith egg closes again at level 1")
	_check(state.run.gold == gold_before_gates, "the gate checks spend no gold")

	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(trap_list.is_visible_in_tree(), "the traps tab opens")
		_check(not monster_list.is_visible_in_tree(), "the monsters list hides")
	if items_tab != null:
		items_tab.pressed.emit()
		_check(items_list.is_visible_in_tree(), "the items tab opens")
		_check(not trap_list.is_visible_in_tree(), "the traps list hides")
	if unlock_button != null:
		unlock_button.pressed.emit()
		_check(hud.is_soul_layer_open(), "the UNLOCKS button opens the layer")
		_check(soul_list.is_visible_in_tree(), "the layer opens")
		_check(hud.seed_card_label != null, "the layer carries the seed card")
	if monsters_tab != null:
		monsters_tab.pressed.emit()
		_check(not hud.is_soul_layer_open(), "a stock tab closes the layer")
		_check(monster_list.is_visible_in_tree(), "the monsters tab returns")

	# Buy the slime egg four times; eggs and guards share the same four slots.
	var room: RoomState = state.graph.get_room(1)
	var start_gold: int = state.run.gold
	var egg_price: int = data.get_egg_def("slime_egg").price
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	slime_egg_button.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_EGG, "the Buy Egg button selects the egg")
	_check(controller.selected_egg_id == "slime_egg", "the selected egg id is kept")
	controller._handle_click()
	_check(room.eggs.size() == 1, "a click places the egg")
	_check(state.run.gold == start_gold - egg_price, "the egg charges half the monster")
	_check("hatches in 1 raid" in status_label.text, "the HUD explains the incubation")
	_check(egg_status_label.text == "1 incubating · 0 reserve", "the tab counts the egg")
	_check(room.content_slot_count() == 1, "the egg uses a monster slot")
	for index in 3:
		controller.hovered_room = 1
		slime_egg_button.pressed.emit()
		controller._handle_click()
	_check(room.eggs.size() == 4, "repeat purchases fill all four slots")
	_check(state.run.gold == start_gold - egg_price * 4, "four eggs charge four prices")
	_check(egg_status_label.text == "4 incubating · 0 reserve", "the tab counts four eggs")
	var untouched_eggs: Array = room.eggs.duplicate()
	for egg in untouched_eggs:
		_check(egg.hp == egg.max_hp and egg.is_alive(), "a fresh egg starts untouched at full HP")

	controller.hovered_room = 1
	slime_egg_button.pressed.emit()
	controller._handle_click()
	_check(room.eggs.size() == 4, "a fifth egg is rejected")
	_check("already holds 4 monster slots" in status_label.text, "the HUD explains the slot cap")
	_check(state.run.gold == start_gold - egg_price * 4, "the rejected egg costs nothing")

	controller._select_monster("slime")
	controller._handle_click()
	_check(room.monsters.is_empty(), "a guard cannot join a full egg room")
	_check("monster slots" in status_label.text, "the guard refusal explains the slots")

	controller.hovered_room = 0
	slime_egg_button.pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(0).eggs.is_empty(), "the entrance cannot hold an egg")
	_check("cannot hold" in status_label.text, "the HUD explains fixed rooms")

	# Surviving eggs wait through RESULTS and hatch when the fade lands in BUILD.
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the egg raid")
	_check(state.raid != null and state.raid.heroes.size() == 2, "the L1 wave has two peasants")
	if state.raid == null:
		dungeon.queue_free()
		_finish()
		return
	_down_heroes(state.raid)
	state.raid.step()
	_check(state.phase == state.Phase.RESULTS, "the egg raid reaches results")
	_check(room.eggs.size() == 4, "eggs do not hatch while results hold")
	for egg in untouched_eggs:
		_check(egg.hp == egg.max_hp and egg.is_alive(), "an untouched egg survives the raid unscathed")
		_check(egg.raids_left == 1, "incubation is counted only at RESULTS -> BUILD")
	_check(state.build.reserve.is_empty(), "results leave the reserve empty")

	controller._advance_results_exit(10.0)
	_check(state.phase == state.Phase.RESULTS, "results wait for a click before the fade")
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.BUILD, "the fade returns straight to BUILD")
	_check(state.run.level == 2, "the run advances to level 2")
	_check(room.eggs.is_empty(), "the four eggs hatch at RESULTS -> BUILD")
	_check(state.build.incubating_count() == 0, "nothing is left incubating")
	_check(state.build.reserve.size() == 4, "four monsters wait in the reserve")
	_check(state.last_hatched.size() == 4, "the transition records four hatches")
	for hatch in state.last_hatched:
		_check(
			str(hatch.get("name", "")) == "Slime"
			and int(hatch.get("room_id", -1)) >= 0,
			"each untouched slime egg hatches into a slime with a room"
		)
	_check(egg_status_label.text == "0 incubating · 4 reserve", "the tab counts the reserve")
	_check(hud.reserve_buttons.size() == 4, "the reserve lists four deployable cards")
	_check(
		reserve_header.is_visible_in_tree() and reserve_list.is_visible_in_tree(),
		"hatched monsters reveal the HATCHED MONSTERS! section"
	)
	_check(monsters_header.is_visible_in_tree(), "the MONSTERS divider appears with the hatched section")
	_check(
		reserve_header.get_index() < egg_status_label.get_index()
		and egg_status_label.get_index() < reserve_list.get_index()
		and reserve_list.get_index() < monsters_header.get_index()
		and monsters_header.get_index() < hud.monster_rows["slime"].get_index(),
		"the divider separates the hatched block from the roster"
	)
	_check(monster_list.is_visible_in_tree(), "the board returns on the monsters tab")
	_check(hud.action_button.text == "START NEXT WAVE", "the action starts the next wave")
	_check(not TestHelpers.has_property(state.build, "egg_offer"), "no offer card is refreshed")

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
	_check(
		reserve_header.is_visible_in_tree() and monsters_header.is_visible_in_tree(),
		"the hatched section stays visible with three reserve monsters"
	)
	_check("%s deployed" % reserve_name in status_label.text, "the HUD confirms the deployment")
	_check(egg_status_label.text == "0 incubating · 3 reserve", "the tab counts the deployed reserve")

	# A fresh egg is a damageable defender: heroes smash it with no hatch/credit.
	# Top up so the rescaled egg price does not leave the Hoard short of the
	# level-2 thefts that end this raid in RESULTS.
	state.run.gold = 100
	controller.hovered_room = 1
	hud.monster_egg_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(room.eggs.size() == 1, "the combat-test egg is placed")
	var egg_id: int = room.eggs[0].instance_id
	var spawned_before: int = state.run.monsters_spawned
	var reserve_before: int = state.build.reserve.size()
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-2 raid starts")
	for hero in state.raid.heroes:
		hero.attack = 50
		hero.hp = 9999
		hero.max_hp = 9999
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RESULTS, "the egg combat raid finishes")
	_check(room.eggs.is_empty(), "the hero smashes the egg")
	_check(state.raid == null or state.raid.eggs_destroyed_total == 1, "the sim counts the smashed egg")
	_check(int(state.last_raid_summary.get("eggs_destroyed", 0)) == 1, "the summary reports one egg")
	_check(int(state.last_raid_summary.get("downed", 0)) == 0, "no hero kill is credited")
	_check(state.run.monsters_spawned == spawned_before, "no monster-fielded credit")
	_check(state.build.reserve.size() == reserve_before, "the smashed egg never hatches")
	_check("smashed" in status_label.text, "the HUD reports the smashed egg")
	_check(egg_id > 0, "the smashed egg had its own instance id")
	controller._advance_results_exit(10.0)
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.BUILD and state.run.level == 3, "the next wave is armed")
	_check(state.build.reserve.size() == reserve_before, "the destroyed egg stays destroyed")

	# The wipe-test buys one more egg after two raids; top up so the egg is the
	# thing under test rather than the smaller 95g starting Hoard.
	state.run.gold = 40
	# A lost run never reaches the fade: its egg stays put until R wipes the run.
	controller.hovered_room = 2
	hud.monster_egg_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(2).eggs.size() == 1, "the wipe-test egg is placed")
	_check(
		egg_status_label.text == "1 incubating · %d reserve" % reserve_before,
		"the tab counts the wipe-test egg"
	)
	state.run.gold = 0
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the broke run starts a raid")
	_down_heroes(state.raid)
	state.raid.step()
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check("hoard is empty" in status_label.text, "the HUD explains the loss")
	_check(state.graph.get_room(2).eggs.size() == 1, "a lost run leaves its egg unhatched")
	_check(state.build.reserve.size() == reserve_before, "a lost run does not hatch into the reserve")
	_check(state.last_hatched.is_empty(), "a lost run clears the hatch record")
	_check(state.run.level == 3, "a loss never advances the level")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run")
	_check(state.run.level == 1, "the fresh run restarts at level 1")
	_check(state.run.gold == 95, "the fresh run refills the hoard")
	_check(state.graph.get_room(2).eggs.is_empty(), "the fresh run drops unhatched eggs")
	_check(state.build.reserve.is_empty(), "the fresh run drops the reserve")
	_check(state.build.incubating_count() == 0, "the fresh run has nothing incubating")
	_check(egg_status_label.text == "0 incubating · 0 reserve", "the tab resets")
	_check(hud.reserve_buttons.is_empty(), "the reserve cards reset")
	_check(
		not reserve_header.is_visible_in_tree()
		and not reserve_list.is_visible_in_tree()
		and not monsters_header.is_visible_in_tree(),
		"a fresh run hides the hatched section again"
	)
	_check(hud.action_button.text == "START NEXT WAVE", "the fresh run arms the next wave")

	dungeon.queue_free()
	_finish()


func _down_heroes(raid) -> void:
	for hero in raid.heroes:
		hero.state = HeroStateScript.State.DOWNED
		hero.hp = 0


func _finish() -> void:
	if _failures == 0:
		print("M5 scene checks passed (three stock tabs, Buy Egg rows, slot sharing, hatch in BUILD, smashed eggs, loss keeps eggs).")
		quit(0)
	else:
		push_error("M5 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
