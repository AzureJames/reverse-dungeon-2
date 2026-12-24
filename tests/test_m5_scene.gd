extends SceneTree

## Headless M5 scene check: the Monsters tab carries direct stock, then the egg
## section (EGGS header, exact description, incubation line, reserve, and one
## Buy Egg card per egg row with a yellow discount banner), then UNLOCKABLE
## stock. Eggs share the four monster slots, survive RESULTS, and hatch straight
## into BUILD; a living egg can be smashed by heroes with no hatch or credit; a
## lost run keeps its eggs until R starts a fresh run.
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
	_check(egg_status_label != null, "the egg section has an incubation line")
	_check(reserve_list != null, "the Monsters tab has a reserve list")
	var reserve_section: VBoxContainer = hud.reserve_section
	_check(reserve_section != null, "the Monsters tab has a reserve section")
	_check(
		reserve_section != null and reserve_section.get_parent() == monster_list
		and reserve_list.get_parent() == reserve_section,
		"the reserve lives in its own section at the top of the Monsters tab"
	)
	_check(
		reserve_section != null and reserve_section.visible == false,
		"an empty reserve hides the whole reserve section"
	)
	_check(
		hud.egg_description_label != null
			and hud.egg_description_label.text == "Place in room and keep them safe till they hatch!",
		"the egg section shows the exact keep-them-safe description"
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
	_check(tab_buttons.size() == 3, "the sidebar has exactly three stock tabs")
	_check(tab_buttons.has(hud.TAB_MONSTERS), "the Monsters tab is registered")
	_check(tab_buttons.has(hud.TAB_TRAPS), "the Traps tab is registered")
	_check(tab_buttons.has(hud.TAB_ITEMS), "the Items tab is registered")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(unlock_button != null, "the UNLOCKS layer is a separate button")
	_check(not tab_buttons.has("eggs"), "there is no separate EGGS tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_EGGS"),
		"the TAB_EGGS constant is gone"
	)
	var monsters_tab: Button = tab_buttons.get(hud.TAB_MONSTERS)
	var traps_tab: Button = tab_buttons.get(hud.TAB_TRAPS)
	var items_tab: Button = tab_buttons.get(hud.TAB_ITEMS)
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the layer starts hidden")
	_check(monster_list.is_visible_in_tree(), "monsters are the default tab")
	_check(not trap_list.is_visible_in_tree(), "traps start hidden")
	_check(not items_list.is_visible_in_tree(), "items start hidden")
	_check(egg_list.is_visible_in_tree(), "the egg section is visible inside the Monsters tab")
	_check(egg_list.get_parent() == monster_list, "the egg section lives in the Monsters card list")
	_check(
		egg_list.get_child_count() > 0
		and (egg_list.get_child(0) as Label).text == "EGGS",
		"the egg section opens with an EGGS header"
	)
	_check(
		egg_list.get_index() > hud.monster_rows["goblin"].get_index()
		and egg_list.get_index() < hud.monster_rows["seer"].get_index(),
		"the egg section sits between direct stock and UNLOCKABLE"
	)
	_check(
		reserve_section != null and reserve_section.get_index() < hud.monster_rows["goblin"].get_index(),
		"the reserve section sits above direct stock"
	)

	var egg_buttons: Dictionary = hud.monster_egg_buttons
	_check(
		egg_buttons.size() == 4
		and egg_buttons.has("bat") and egg_buttons.has("skeleton")
		and egg_buttons.has("zombie") and egg_buttons.has("dragon_whelp"),
		"the egg section has exactly four cards: Bat, Skeleton, Frank, Red Dragon"
	)
	var bat_egg_button: Button = egg_buttons["bat"]
	_check(bat_egg_button != null, "each egg row has a Buy Egg card")
	_check(not bat_egg_button.disabled, "cheap eggs are buyable at level 1")
	_check(not hud.monster_buttons.has("dragon_whelp"), "Dragon Whelp has no direct Buy Monster")
	_check(not egg_buttons["dragon_whelp"].disabled, "the red dragon egg is available at level 1")
	_check(not egg_buttons["zombie"].disabled, "Frank's egg is available at level 1")
	_check(egg_status_label.text == status_empty, "the section starts empty")
	# The Frank rename flows through direct stock and the egg card.
	var zombie_name: Label = hud.monster_buttons["zombie"].get_node("Actions/Name")
	_check(zombie_name.text == "Frank", "the zombie direct-stock row reads Frank")
	var frank_egg_name: Label = egg_buttons["zombie"].get_node("Actions/Name")
	_check(frank_egg_name.text == "Frank Egg", "the zombie egg card reads Frank Egg")
	# Yellow discount banners derive the real percent off from the economy table.
	var expected_off: int = 100 - int(data.get_egg_price_percent())
	_check(expected_off > 0, "the configured egg share leaves a discount")
	for monster_id in egg_buttons:
		var banner: Label = (egg_buttons[monster_id] as Button).get_node_or_null("DiscountBanner")
		_check(banner != null, "%s has a discount banner" % monster_id)
		if banner == null:
			continue
		var monster_def: MonsterDef = data.get_monster_def(str(monster_id))
		var full_price: int = 0 if monster_def == null else monster_def.cost
		_check(
			banner.text == "%d%% OFF · WAS %dg" % [expected_off, full_price],
			"%s banner shows the real discount and original price" % monster_id
		)
		var style: StyleBoxFlat = banner.get_theme_stylebox("normal") as StyleBoxFlat
		_check(
			style != null and style.bg_color.r > 0.9 and style.bg_color.g > 0.7
			and style.bg_color.b < 0.3,
			"%s banner is bright yellow" % monster_id
		)

	# Souls gates direct stock only; eggs have no level gate.
	var gold_before_gates: int = state.run.gold
	state.run.level = 1
	controller._refresh()
	_check(not hud.monster_buttons["seer"].disabled, "the gated Seer row stays clickable")
	_check(not egg_buttons["zombie"].disabled, "Souls do not gate Frank's egg")
	_check(not egg_buttons["dragon_whelp"].disabled, "deep eggs stay available at level 1")
	_check(state.run.gold == gold_before_gates, "the gate checks spend no gold")
	state.run.level = 1
	controller._refresh()

	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(trap_list.is_visible_in_tree(), "the traps tab opens")
		_check(not monster_list.is_visible_in_tree(), "the monsters list hides")
		_check(not egg_list.is_visible_in_tree(), "the egg section hides with the Monsters tab")
	if items_tab != null:
		items_tab.pressed.emit()
		_check(items_list.is_visible_in_tree(), "the items tab opens")
		_check(not trap_list.is_visible_in_tree(), "the traps list hides")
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
		_check(egg_list.is_visible_in_tree(), "the egg section returns with the Monsters tab")

	# Buy the bat egg four times; eggs and guards share the same four slots.
	var room: RoomState = state.graph.get_room(1)
	var start_gold: int = state.run.gold
	var egg_price: int = data.get_egg_def("bat_egg").price
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	bat_egg_button.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_EGG, "the Buy Egg button selects the egg")
	_check(controller.selected_egg_id == "bat_egg", "the selected egg id is kept")
	controller._handle_click()
	_check(room.eggs.size() == 1, "a click places the egg")
	_check(state.run.gold == start_gold - egg_price, "the egg charges the configured share")
	_check(egg_status_label.text != status_empty, "the incubation line reflects the egg")
	_check(room.content_slot_count() == 1, "the egg uses a monster slot")
	for index in 3:
		controller.hovered_room = 1
		bat_egg_button.pressed.emit()
		controller._handle_click()
	_check(room.eggs.size() == 4, "repeat purchases fill all four slots")
	_check(state.run.gold == start_gold - egg_price * 4, "four eggs charge four prices")
	var status_four_eggs: String = egg_status_label.text
	_check(status_four_eggs != status_empty, "the incubation line counts four eggs")
	var untouched_eggs: Array = room.eggs.duplicate()
	for egg in untouched_eggs:
		_check(egg.hp == egg.max_hp and egg.is_alive(), "a fresh egg starts untouched at full HP")

	controller.hovered_room = 1
	bat_egg_button.pressed.emit()
	controller._handle_click()
	_check(room.eggs.size() == 4, "a fifth egg is rejected")
	_check(egg_status_label.text == status_four_eggs, "a rejected egg does not change the line")
	_check(state.run.gold == start_gold - egg_price * 4, "the rejected egg costs nothing")

	controller._select_monster("slime")
	controller._handle_click()
	_check(room.monsters.is_empty(), "a guard cannot join a full egg room")

	controller.hovered_room = 0
	bat_egg_button.pressed.emit()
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
	_check(monster_list.is_visible_in_tree(), "a hatch returns on the Monsters tab")
	_check(egg_list.is_visible_in_tree(), "the egg section stays visible inside the Monsters tab")
	_check(hud.reserve_section.visible, "a hatch shows the reserve section at the top of the Monsters tab")
	_check(
		hud.reserve_section.get_index() < hud.monster_rows["slime"].get_index(),
		"the reserve section sits above direct stock after a hatch"
	)
	# The header's resting local y is 0 inside ReserveSection; it must never be
	# dragged onto the EGGS heading below direct stock.
	hud._finish_hatched_header_drop()
	await process_frame
	var reserve_header_rect: Rect2 = hud.reserve_header.get_global_rect()
	var egg_header_rect: Rect2 = (egg_list.get_child(0) as Control).get_global_rect()
	_check(
		reserve_header_rect.end.y <= egg_header_rect.position.y,
		"the HATCHED MONSTERS! header does not overlap the EGGS heading"
	)
	_check(
		int(hud._card_scroll.scroll_vertical) == 0,
		"a hatch returns the Monsters tab to the top reserve"
	)
	_check(not TestHelpers.has_property(state.build, "egg_offer"), "no offer card is refreshed")
	# A hatch announces where the reserve lives: the Monsters tab stays open and
	# the one-shot tutorial card points at the top reserve.
	_check(hud.is_tutorial_visible(), "a hatch shows the find-your-monster tutorial")
	_check(
		hud.tutorial_title.text == "HATCHED MONSTERS!",
		"the hatch tutorial is titled HATCHED MONSTERS!"
	)
	_check(
		hud.tutorial_body.text.contains("top of the Monsters tab"),
		"the hatch tutorial points at the top reserve of the Monsters tab"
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
	hud.monster_egg_buttons["bat"].pressed.emit()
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
	state.run.gold = data.get_egg_def("bat_egg").price
	# A lost run never reaches the fade: its egg stays put until R wipes the run.
	var status_before_wipe_egg: String = egg_status_label.text
	controller.hovered_room = 6
	hud.monster_egg_buttons["bat"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(6).eggs.size() == 1, "the wipe-test egg is placed")
	_check(egg_status_label.text != status_before_wipe_egg, "the section counts the wipe-test egg")
	state.run.gold = 0
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the broke run starts a raid")
	_down_heroes(state.raid)
	state.raid.step()
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.graph.get_room(6).eggs.size() == 1, "a lost run leaves its egg unhatched")
	_check(state.build.reserve.size() == reserve_before, "a lost run does not hatch into the reserve")
	_check(state.last_hatched.is_empty(), "a lost run clears the hatch record")
	_check(state.run.level == 3, "a loss never advances the level")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run")
	_check(state.run.level == 1, "the fresh run restarts at level 1")
	_check(state.run.gold == fresh_gold, "the fresh run refills the hoard")
	_check(state.graph.get_room(6).eggs.is_empty(), "the fresh run drops unhatched eggs")
	_check(state.build.reserve.is_empty(), "the fresh run drops the reserve")
	_check(state.build.incubating_count() == 0, "the fresh run has nothing incubating")
	_check(egg_status_label.text == status_empty, "the egg section resets")
	_check(hud.reserve_buttons.is_empty(), "the reserve cards reset")
	_check(not hud.reserve_section.visible, "the empty reserve section hides again")

	dungeon.queue_free()
	_finish()


func _down_heroes(raid) -> void:
	for hero in raid.heroes:
		hero.state = HeroStateScript.State.DOWNED
		hero.hp = 0


func _finish() -> void:
	if _failures == 0:
		print("M5 scene checks passed (three stock tabs, Monsters-tab egg section, discount banners, slot sharing, hatch in BUILD, smashed eggs, loss keeps eggs).")
		quit(0)
	else:
		push_error("M5 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)

