extends SceneTree

## Headless M5 scene check: the EGGS tab carries the egg description, the egg
## status, the reserve, and Buy Egg cards (no Buy Monster control); the Monsters
## tab lists direct stock only. Eggs share the four monster slots, survive
## RESULTS and hatch straight into BUILD; a living egg can be smashed by heroes
## with no hatch or credit; a lost run keeps its eggs until R starts a fresh run.
## Run: godot --headless --path . --script res://tests/test_m5_scene.gd

const HeroStateScript = preload("res://scripts/model/hero_state.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var state = root.get_node_or_null("GameState")
	var data = root.get_node_or_null("DataDB")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null or data == null:
		_finish()
		return
	state.new_run(3)
	var fresh_gold: int = state.run.gold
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
	var egg_status_label: Label = hud.egg_status_label
	var reserve_list: VBoxContainer = hud.reserve_list
	var egg_list: VBoxContainer = hud.egg_list
	var monster_list: VBoxContainer = hud.monster_rows["slime"].get_parent()
	var trap_list: VBoxContainer = hud.trap_list
	var items_list: VBoxContainer = hud.items_list
	var soul_list: VBoxContainer = hud.soul_list
	var unlock_button: Button = hud.unlock_layer_button
	_check(hud.status_label != null, "the HUD status strip exists")
	_check(hud.reserve_header != null and hud.monsters_header != null, "the hatched section widgets exist")
	_check(egg_status_label != null, "the EGGS tab has an incubation line")
	_check(reserve_list != null, "the EGGS tab has a reserve list")
	_check(reserve_list != null and reserve_list.get_parent() == egg_list, "the reserve lives on the EGGS tab")
	_check(
		hud.egg_description_label != null
			and hud.egg_description_label.text.contains("hatch"),
		"the EGGS tab leads with a description of what eggs are"
	)
	_check(
		not TestHelpers.has_property(hud, "egg_offer_card"),
		"there is no deterministic egg offer card"
	)
	var status_empty: String = egg_status_label.text if egg_status_label != null else ""
	if egg_status_label == null or reserve_list == null:
		dungeon.queue_free()
		_finish()
		return

	var tab_buttons: Dictionary = hud.tab_buttons
	_check(tab_buttons.size() == 4, "the sidebar has exactly four stock tabs")
	_check(tab_buttons.has(hud.TAB_MONSTERS), "the Monsters tab is registered")
	_check(tab_buttons.has(hud.TAB_TRAPS), "the Traps tab is registered")
	_check(tab_buttons.has(hud.TAB_ITEMS), "the Items tab is registered")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(unlock_button != null, "the UNLOCKS layer is a separate button")
	_check(tab_buttons.has(hud.TAB_EGGS), "the EGGS tab is registered")
	_check(
		hud.get_script().get_script_constant_map().has("TAB_EGGS"),
		"the TAB_EGGS constant exists"
	)
	var monsters_tab: Button = tab_buttons.get(hud.TAB_MONSTERS)
	var traps_tab: Button = tab_buttons.get(hud.TAB_TRAPS)
	var items_tab: Button = tab_buttons.get(hud.TAB_ITEMS)
	var eggs_tab: Button = tab_buttons.get(hud.TAB_EGGS)
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the layer starts hidden")
	_check(monster_list.is_visible_in_tree(), "monsters are the default tab")
	_check(not trap_list.is_visible_in_tree(), "traps start hidden")
	_check(not items_list.is_visible_in_tree(), "items start hidden")
	_check(not egg_list.is_visible_in_tree(), "eggs start hidden")

	var egg_buttons: Dictionary = hud.monster_egg_buttons
	var slime_egg_button: Button = egg_buttons["slime"]
	_check(slime_egg_button != null, "each monster has a Buy Egg card")
	_check(not slime_egg_button.disabled, "cheap eggs are buyable at level 1")
	_check(not hud.monster_buttons.has("dragon_whelp"), "Dragon Whelp has no direct Buy Monster")
	_check(not egg_buttons["dragon_whelp"].disabled, "the whelp egg opens at level 1")
	var deep_monster_id: String = "golem"
	var deep_egg_min_level: int = data.get_egg_def("%s_egg" % deep_monster_id).min_level
	_check(deep_egg_min_level > 1, "the deep egg carries a depth gate")
	_check(egg_buttons[deep_monster_id].disabled, "a deep egg is gated below its min level")
	_check(egg_status_label.text == status_empty, "the tab starts empty")

	# Souls gates direct stock only; min_level gates Buy Egg only.
	var gold_before_gates: int = state.run.gold
	var wraith_egg_level: int = maxi(1, data.get_egg_def("wraith_egg").min_level)
	state.run.level = wraith_egg_level
	controller._refresh()
	_check(not hud.monster_buttons["wraith"].disabled, "the gated wraith row stays clickable")
	_check(not egg_buttons["wraith"].disabled, "Souls do not gate the wraith egg")
	state.run.level = deep_egg_min_level
	controller._refresh()
	_check(not egg_buttons[deep_monster_id].disabled, "the deep egg opens at its data min level")
	state.run.level = maxi(1, deep_egg_min_level - 1)
	controller._refresh()
	_check(egg_buttons[deep_monster_id].disabled, "the deep egg closes below its data min level")
	_check(state.run.gold == gold_before_gates, "the gate checks spend no gold")
	state.run.level = 1
	controller._refresh()

	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(trap_list.is_visible_in_tree(), "the traps tab opens")
		_check(not monster_list.is_visible_in_tree(), "the monsters list hides")
	if items_tab != null:
		items_tab.pressed.emit()
		_check(items_list.is_visible_in_tree(), "the items tab opens")
		_check(not trap_list.is_visible_in_tree(), "the traps list hides")
	if eggs_tab != null:
		eggs_tab.pressed.emit()
		_check(egg_list.is_visible_in_tree(), "the EGGS tab opens")
		_check(not items_list.is_visible_in_tree(), "the items list hides")
		_check(not hud.is_soul_layer_open(), "a stock tab closes the layer")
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
	_check(egg_status_label.text != status_empty, "the incubation line reflects the egg")
	_check(room.content_slot_count() == 1, "the egg uses a monster slot")
	for index in 3:
		controller.hovered_room = 1
		slime_egg_button.pressed.emit()
		controller._handle_click()
	_check(room.eggs.size() == 4, "repeat purchases fill all four slots")
	_check(state.run.gold == start_gold - egg_price * 4, "four eggs charge four prices")
	var status_four_eggs: String = egg_status_label.text
	_check(status_four_eggs != status_empty, "the incubation line counts four eggs")
	var untouched_eggs: Array = room.eggs.duplicate()
	for egg in untouched_eggs:
		_check(egg.hp == egg.max_hp and egg.is_alive(), "a fresh egg starts untouched at full HP")

	controller.hovered_room = 1
	slime_egg_button.pressed.emit()
	controller._handle_click()
	_check(room.eggs.size() == 4, "a fifth egg is rejected")
	_check(egg_status_label.text == status_four_eggs, "a rejected egg does not change the line")
	_check(state.run.gold == start_gold - egg_price * 4, "the rejected egg costs nothing")

	controller._select_monster("slime")
	controller._handle_click()
	_check(room.monsters.is_empty(), "a guard cannot join a full egg room")

	controller.hovered_room = 0
	slime_egg_button.pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(0).eggs.is_empty(), "the entrance cannot hold an egg")

	# Surviving eggs wait through RESULTS and hatch when the fade lands in BUILD.
	# Clear any queued hint so the hatch card is the next one presented.
	hud.reset_tutorials()
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the egg raid")
	_check(state.raid != null and state.raid.heroes.size() == 2, "the L1 wave has two peasants")
	# The wave-start HEROES card would otherwise still own screen centre and the
	# hatch card would queue behind it; clear it so the hatch card is next.
	hud.dismiss_tutorial()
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
		_check(egg.raids_left > 0, "incubation is counted only at RESULTS -> BUILD")
	_check(state.build.reserve.is_empty(), "results leave the reserve empty")

	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RESULTS, "results wait for a click before the fade")
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the fade returns straight to BUILD")
	_check(state.run.level == 2, "the run advances to level 2")
	_check(room.eggs.is_empty(), "the four eggs hatch at RESULTS -> BUILD")
	_check(state.build.incubating_count() == 0, "nothing is left incubating")
	_check(state.build.reserve.size() == 4, "four monsters wait in the reserve")
	_check(state.last_hatched.size() == 4, "the transition records four hatches")
	for hatch in state.last_hatched:
		_check(int(hatch.get("room_id", -1)) >= 0, "each hatch records its room")
	var status_hatched: String = egg_status_label.text
	_check(status_hatched != status_four_eggs, "the incubation line reflects the reserve")
	_check(hud.reserve_buttons.size() == 4, "the reserve lists four deployable cards")
	_check(egg_list.is_visible_in_tree(), "a hatch returns on the EGGS tab")
	_check(not monster_list.is_visible_in_tree(), "the monster roster stays behind the EGGS tab")
	_check(not TestHelpers.has_property(state.build, "egg_offer"), "no offer card is refreshed")
	# A hatch announces where the reserve lives: the EGGS tab is already open and
	# a one-shot tutorial card points at its top section.
	_check(hud.is_tutorial_visible(), "a hatch shows the find-your-monster tutorial")
	_check(
		hud.tutorial_title.text == "HATCHED MONSTERS!",
		"the hatch tutorial is titled HATCHED MONSTERS!"
	)
	_check(
		hud.tutorial_body.text.contains("top of the EGGS tab"),
		"the hatch tutorial points at the top of the EGGS tab"
	)
	hud.dismiss_tutorial()
	_check(not hud.is_tutorial_visible(), "the hatch tutorial can be dismissed")

	# Deploy one hatched monster for free by clicking its reserve card, then a room.
	var reserve_id: int = int(hud.reserve_buttons.keys()[0])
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
	_check(egg_status_label.text != status_hatched, "the incubation line reflects the deployment")

	# A fresh egg is a damageable defender: heroes smash it with no hatch/credit.
	# Top up so the egg is under test rather than the Hoard running dry mid-raid.
	state.run.gold = 9999
	controller.hovered_room = 1
	hud.monster_egg_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(room.eggs.size() == 1, "the combat-test egg is placed")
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
	controller._advance_results_exit(999.0)
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD and state.run.level == 3, "the next wave is armed")
	_check(state.build.reserve.size() == reserve_before, "the destroyed egg stays destroyed")

	# The wipe-test buys one more egg after two raids; budget from its data price.
	state.run.gold = data.get_egg_def("slime_egg").price
	# A lost run never reaches the fade: its egg stays put until R wipes the run.
	var status_before_wipe_egg: String = egg_status_label.text
	controller.hovered_room = 2
	hud.monster_egg_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(2).eggs.size() == 1, "the wipe-test egg is placed")
	_check(egg_status_label.text != status_before_wipe_egg, "the tab counts the wipe-test egg")
	state.run.gold = 0
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the broke run starts a raid")
	_down_heroes(state.raid)
	state.raid.step()
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.graph.get_room(2).eggs.size() == 1, "a lost run leaves its egg unhatched")
	_check(state.build.reserve.size() == reserve_before, "a lost run does not hatch into the reserve")
	_check(state.last_hatched.is_empty(), "a lost run clears the hatch record")
	_check(state.run.level == 3, "a loss never advances the level")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run")
	_check(state.run.level == 1, "the fresh run restarts at level 1")
	_check(state.run.gold == fresh_gold, "the fresh run refills the hoard")
	_check(state.graph.get_room(2).eggs.is_empty(), "the fresh run drops unhatched eggs")
	_check(state.build.reserve.is_empty(), "the fresh run drops the reserve")
	_check(state.build.incubating_count() == 0, "the fresh run has nothing incubating")
	_check(egg_status_label.text == status_empty, "the tab resets")
	_check(hud.reserve_buttons.is_empty(), "the reserve cards reset")

	dungeon.queue_free()
	_finish()


func _down_heroes(raid) -> void:
	for hero in raid.heroes:
		hero.state = HeroStateScript.State.DOWNED
		hero.hp = 0


func _finish() -> void:
	if _failures == 0:
		print("M5 scene checks passed (four stock tabs, EGGS tab, slot sharing, hatch in BUILD, smashed eggs, loss keeps eggs).")
		quit(0)
	else:
		push_error("M5 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
