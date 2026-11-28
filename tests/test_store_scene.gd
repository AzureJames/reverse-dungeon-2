extends SceneTree

## Headless no-store check: RESULTS holds for 1 s, fades for 2 s, then the same
## board and sidebar return directly to BUILD (no STORE phase, no scene switch).
## The sidebar has three stock tabs (Monsters/Traps/Items) plus an UNLOCKS drawer; the Monsters tab holds
## Buy Monster / Buy Egg rows, the egg status and the free reserve. The action
## button always reads START NEXT WAVE and starts the raid immediately.
## Run: godot --headless --path . --script res://tests/test_store_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	var bus = root.get_node_or_null("EventBus")
	var theft_events: Array = []
	var bounty_events: Array = []
	if bus != null:
		bus.theft_taken.connect(
			func(amount: int, room_id: int, hero_id: int) -> void:
				theft_events.append([amount, room_id, hero_id])
		)
		bus.bounty_paid.connect(
			func(amount: int, room_id: int, hero_id: int) -> void:
				bounty_events.append([amount, room_id, hero_id])
		)
	state.new_run(17)
	var phases: Dictionary = state.Phase
	_check(phases.size() == 5 and not phases.has("STORE"), "the phase table has no STORE phase")
	_check(state.has_method("finish_results"), "results finish directly into build")
	_check(
		not state.has_method("enter_store") and not state.has_method("leave_store"),
		"the store phase hooks are gone"
	)
	_check(state.phase == state.Phase.BUILD, "the run starts in build")

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame

	var controller: Node = dungeon
	controller.set_process(false)
	var hud = dungeon.get_node_or_null("UI/HUD")
	_check(hud != null, "the dungeon HUD exists")
	if hud == null:
		_finish()
		return
	var vfx = dungeon.get_node_or_null("VfxLayer")
	_check(vfx != null, "a VfxLayer sits above the raid views")
	_check(
		vfx != null and vfx.get_index() == dungeon.get_node("RaidView").get_index() + 1,
		"the VFX layer sits directly after the raid view"
	)
	_check(
		vfx != null and vfx.z_index > dungeon.get_node("RaidView").z_index,
		"the VFX layer draws above the z-indexed raid view"
	)
	var hoard_anchor: Vector2 = hud.hoard_screen_position()
	_check(
		hoard_anchor.x > 0.0 and hoard_anchor.y > 0.0,
		"the Hoard plate exposes a screen-space anchor for coin flights"
	)
	_check(
		is_finite((vfx.get_global_transform_with_canvas().affine_inverse() * hoard_anchor).x),
		"the Hoard anchor converts into VFX layer space"
	)
	vfx.spawn_damage(Vector2(100.0, 100.0), 12, "ultimate")
	_check(vfx.get_child_count() == 1, "spawn_damage adds a transient label")
	var damage_label: Label = vfx.get_child(0)
	_check(damage_label.text == "-12!", "the ultimate number is gold-stamped")
	_check(
		damage_label.get_theme_color("font_color") == Color(1.0, 0.88, 0.32, 1.0),
		"the ultimate number uses the gold palette"
	)
	vfx.spawn_coin(Vector2(100.0, 100.0), 10, true, hoard_anchor)
	_check(vfx.get_child_count() == 2, "spawn_coin adds a coin label")
	var coin_label: Label = vfx.get_child(1)
	_check(coin_label.text == "+10g", "bounty coins read +Ng")
	_check(
		coin_label.get_theme_color("font_color") == Color(0.55, 0.95, 0.55, 1.0),
		"income coins use the green palette"
	)
	# A callable target is re-resolved on each tick, so a moving raid camera
	# cannot leave coins short of the HUD plate.
	var moving_target: Array[Vector2] = [Vector2(120.0, 140.0)]
	vfx.spawn_coin(
		Vector2(100.0, 100.0), 5, true, func() -> Vector2: return moving_target[0]
	)
	var tracked_coin: Label = vfx.get_child(2)
	moving_target[0] = Vector2(300.0, 240.0)
	vfx._move_coin(tracked_coin, Vector2(100.0, 80.0), (
		func() -> Vector2: return moving_target[0]
	), 1.0)
	var tracked_target: Vector2 = (
		vfx.get_global_transform_with_canvas().affine_inverse() * moving_target[0]
	)
	_check(
		tracked_coin.position.distance_to(tracked_target) < 0.01,
		"coin flights can retarget against the live HUD anchor"
	)
	# Hoard plate pulse: green on income, red on theft, red danger at <= 20g.
	hud.pulse_hoard(true)
	_check(
		hud.hoard_style.border_color == Color(0.35, 0.9, 0.45, 1.0),
		"income pulses the Hoard plate green"
	)
	hud.pulse_hoard(false)
	_check(
		hud.hoard_style.border_color == Color(1.0, 0.32, 0.24, 1.0),
		"theft pulses the Hoard plate red"
	)
	hud.set_hoard(15)
	_check(hud.get("_hoard_danger"), "a Hoard at or below 20g is in the danger state")
	_check(
		hud.hoard_style.border_color == Color(0.95, 0.28, 0.22, 1.0),
		"a near-empty Hoard pulses red"
	)
	hud.set_hoard(50)
	_check(not hud.get("_hoard_danger"), "recovering above 20g clears the danger pulse")
	var slime_buy_initial: Button = hud.monster_buttons["slime"]
	_check(slime_buy_initial.focus_mode == Control.FOCUS_NONE, "Buy Monster never takes keyboard focus")
	_check(
		dungeon.get_viewport().gui_get_focus_owner() != slime_buy_initial,
		"the slime Buy Monster button is not the initial focus owner"
	)
	_check(
		hud.get("_selected_kind") == "" and hud.get("_selected_monster_id") == "",
		"no stock card is selected on init"
	)
	_check(
		controller.selected_kind == hud.SELECT_NONE
		and controller.selected_monster_id.is_empty()
		and controller.selected_trap_id.is_empty()
		and controller.selected_egg_id.is_empty()
		and controller.selected_reserve_id == -1,
		"the controller has no silent Slime selection on init"
	)
	_check(
		dungeon.get_node("BuildOverlay").ghost_kind == hud.SELECT_NONE,
		"the build ghost stays empty until a stock pick"
	)
	var start_gold: int = state.run.gold
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(
		hud.status_label.text == "Pick a monster, trap, egg, or item first.",
		"clicking a room with no stock pick gives a hint"
	)
	_check(
		state.run.gold == start_gold and state.graph.get_room(1).monsters.is_empty(),
		"the no-selection room click buys nothing"
	)
	controller.hovered_room = -1
	slime_buy_initial.pressed.emit()
	_check(
		hud.get("_selected_kind") == "monster" and hud.get("_selected_monster_id") == "slime",
		"clicking Buy Monster is what selects slime"
	)
	var help_label: Label = hud.help_label
	var status_label: Label = hud.status_label
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null, "the merged store sidebar exists")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar lives on the build board")
	_check(
		hud.action_button != null and hud.action_button.text == "START NEXT WAVE",
		"the build action starts the next wave"
	)
	_check(
		"CONTINUE" not in hud.action_button.text and "BACK TO DUNGEON" not in hud.action_button.text,
		"there is no continue or back-to-dungeon step"
	)

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the level-1 raid")
	_check(state.raid != null, "the raid sim exists")
	if state.raid == null:
		_finish()
		return
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RESULTS, "the level-1 raid ends in results")
	_check(state.run.gold == 81, "two peasants loot 14g by the end of the raid")
	_check(theft_events.size() == 2, "both looting peasants emit a theft coin event")
	for event in theft_events:
		_check(int(event[0]) == 7, "the theft readout is 7g per level-1 hero")
	_check(bounty_events.is_empty(), "no bounty coins are paid without defenders")
	_check(vfx.get_child_count() > 2, "coin labels are spawned for the theft events")
	# The tracked-coin check leaves a live tween bound to this layer; free it now
	# so its lambda cannot fire after the headless test has torn down the scene.
	vfx.free()
	_check("Raid over" in status_label.text, "the results line is visible")
	_check(not hud.action_button.is_visible_in_tree(), "the results HUD hides the action button")
	_check(help_label.text.strip_edges().is_empty(), "the results help stays quiet")

	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the dungeon has a fade overlay")
	controller._advance_results_exit(10.0)
	_check(state.phase == state.Phase.RESULTS, "the results screen waits for a click")
	_check(fade != null and is_zero_approx(fade.color.a), "the stats stay fully visible before the click")
	_check(
		hud.results_prompt_label != null and hud.results_prompt_label.visible,
		"the results panel shows the click prompt"
	)
	controller._handle_click_at(Vector2.ZERO)
	for step in 8:
		controller._advance_results_exit(0.25)
	_check(state.phase == state.Phase.BUILD, "the fade returns directly to BUILD")
	_check(fade != null and fade.color.a > 0.99, "the board starts fully black behind the fade")
	_check(controller.get("_results_exiting"), "the board reveal still runs after BUILD")
	_check(current_scene == dungeon, "the board never switches scenes")
	_check(state.run.level == 2, "the fade advances the run level")
	_check(state.raid == null, "the finished raid is cleared")
	controller._advance_results_exit(0.2)
	_check(
		fade != null and is_equal_approx(fade.color.a, 0.5),
		"the board fades back in over 0.4s"
	)
	controller._advance_results_exit(0.2)
	_check(not controller.get("_results_exiting"), "the transition is done")
	_check(fade != null and is_zero_approx(fade.color.a), "the reveal ends fully clear")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar returns with the board")
	_check(
		hud.action_button.is_visible_in_tree() and hud.action_button.text == "START NEXT WAVE",
		"the returned action starts the next wave"
	)
	_check(
		hud.store_level_label != null
		and hud.store_level_label.is_visible_in_tree()
		and "LEVEL 2" in hud.store_level_label.text,
		"the sidebar names the next raid level"
	)
	_check(hud.gold_label.text == "81g", "the sidebar shows the live Hoard")
	_check(
		controller.selected_kind == hud.SELECT_NONE
		and hud.get("_selected_kind") == hud.SELECT_NONE,
		"the results fade clears both controller and HUD stock selection"
	)

	var tab_buttons: Dictionary = hud.tab_buttons
	var monster_list: VBoxContainer = hud.monster_rows["slime"].get_parent()
	var trap_list: VBoxContainer = hud.trap_list
	var items_list: VBoxContainer = hud.items_list
	var soul_list: VBoxContainer = hud.soul_list
	var unlock_button: Button = hud.unlock_layer_button
	_check(tab_buttons.size() == 3, "the sidebar has exactly three stock tabs")
	_check(tab_buttons.has(hud.TAB_MONSTERS), "the monsters tab id is registered")
	_check(tab_buttons.has(hud.TAB_TRAPS), "the traps tab id is registered")
	_check(tab_buttons.has(hud.TAB_ITEMS), "the items tab id is registered")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"the old Souls tab constant is gone"
	)
	_check(
		unlock_button != null and unlock_button.text == "UNLOCKS",
		"the UNLOCKS layer is a separate button"
	)
	_check(not tab_buttons.has("eggs"), "there is no eggs tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_EGGS"),
		"the TAB_EGGS constant is gone"
	)
	_check(
		not TestHelpers.has_property(hud, "egg_list") and not TestHelpers.has_property(hud, "egg_offer_card"),
		"the EGGS tab widgets are gone"
	)
	var monsters_tab: Button = tab_buttons.get(hud.TAB_MONSTERS)
	var traps_tab: Button = tab_buttons.get(hud.TAB_TRAPS)
	var items_tab: Button = tab_buttons.get(hud.TAB_ITEMS)
	_check(monsters_tab != null and monsters_tab.text == "MONSTERS", "the monsters tab is labelled")
	_check(traps_tab != null and traps_tab.text == "TRAPS", "the traps tab is labelled")
	_check(items_tab != null and items_tab.text == "ITEMS", "the items tab is labelled")
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the layer list is hidden")
	var visible_tabs: int = 0
	for tab_id in tab_buttons:
		if (tab_buttons[tab_id] as Button).is_visible_in_tree():
			visible_tabs += 1
	_check(visible_tabs == 3, "all three stock tabs are visible by default")

	var monster_rows: Dictionary = hud.monster_rows
	var buy_buttons: Dictionary = hud.monster_buttons
	var egg_buttons: Dictionary = hud.monster_egg_buttons
	_check(
		monster_rows.size() == 14 and buy_buttons.size() == 14 and egg_buttons.size() == 14,
		"the roster has 14 rows with a Buy Monster and Buy Egg button each"
	)
	_check(
		monster_list != null and monster_list.get_child_count() == 18,
		"the Monsters tab carries the rows, egg status, hatched section and divider"
	)
	var reserve_header: Label = monster_list.get_node_or_null("ReserveHeader")
	var monsters_header: Label = monster_list.get_node_or_null("MonstersHeader")
	_check(
		reserve_header != null and reserve_header.text == "HATCHED MONSTERS!",
		"the hatched heading reads HATCHED MONSTERS!"
	)
	_check(
		monsters_header != null and monsters_header.text == "MONSTERS",
		"the roster divider reads MONSTERS"
	)
	_check(
		monster_list.get_child(0) == reserve_header
		and monster_list.get_child(1) == hud.egg_status_label
		and monster_list.get_child(2) == hud.reserve_list
		and monster_list.get_child(3) == monsters_header,
		"the hatched block, incubation line and divider lead the roster"
	)
	_check(
		not reserve_header.is_visible_in_tree()
		and not hud.reserve_list.is_visible_in_tree()
		and not monsters_header.is_visible_in_tree(),
		"an empty reserve hides the hatched section and its divider"
	)
	_check(
		monster_rows["slime"].get_index() > monsters_header.get_index(),
		"the monster roster follows the divider"
	)
	var slime_row: Panel = monster_rows["slime"]
	var slime_buy: Button = buy_buttons["slime"]
	_check(slime_row != null, "the slime row is a panel")
	_check(
		slime_buy != null and slime_buy.get_node_or_null("Name") != null
		and slime_buy.get_node_or_null("Price") != null
		and slime_buy.get_node_or_null("Action") != null,
		"the Buy Monster button has Name, Price and Action labels"
	)
	_check(
		slime_row.find_child("Hotkey", true, false) == null
		and slime_row.find_child("Key", true, false) == null,
		"the store row draws no numeric hotkey badge"
	)
	var title: Control = slime_row.find_child("Title", true, false)
	var title_name: Label = title.get_node("Name")
	var title_price: Label = title.get_node("Price")
	_check(title_name.text == "Slime", "the row title names the monster")
	_check(title_price.text == "26g", "the row title shows its price")

	# Every row ends with a footer: a 32px icon, then ATK/HP/SPD, ROF/REGEN, and
	# the roster description copy.
	var descriptions: Dictionary = hud.monster_descriptions
	_check(descriptions.size() == 14, "every roster row has a description footer")
	var slime_description: Label = descriptions.get("slime", null)
	_check(
		slime_description != null and slime_description.is_visible_in_tree(),
		"the slime footer is visible"
	)
	_check(
		slime_description != null
		and "ATK: 3" in slime_description.text
		and "HP: 25" in slime_description.text
		and "SPD: slow" in slime_description.text
		and "ROF: 1.2s · REGEN: 1" in slime_description.text,
		"the footer lists the slime's combat stats"
	)
	_check(
		slime_description != null
		and slime_description.text.ends_with("Splits if it survives. Weak ult."),
		"the footer ends with the slime description"
	)
	_check(
		slime_description != null and slime_description.get_visible_line_count() == 3,
		"the footer shows all three lines without clipping"
	)
	var footer_actions: Control = slime_row.find_child("Actions", true, false)
	_check(
		slime_description != null and footer_actions != null
		and slime_description.get_global_rect().position.y
			>= footer_actions.get_global_rect().end.y - 0.5,
		"the description sits below the Buy buttons"
	)
	_check(
		slime_description != null
		and slime_description.size.x >= slime_row.size.x - hud.ICON_SIZE - 12.0,
		"the description fills the width left by its icon"
	)
	var slime_icon: TextureRect = hud.monster_icons.get("slime", null)
	_check(
		slime_icon != null and slime_icon.texture != null,
		"the slime footer carries a loaded CC0 icon"
	)
	_check(
		slime_icon != null
		and is_equal_approx(slime_icon.custom_minimum_size.x, hud.ICON_SIZE)
		and is_equal_approx(slime_icon.custom_minimum_size.y, hud.ICON_SIZE)
		and slime_icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"the monster icon is a crisp 32px chip"
	)
	_check(
		slime_icon != null and slime_description != null
		and slime_icon.get_global_rect().end.x
			<= slime_description.get_global_rect().position.x + 0.5
		and absf(slime_icon.get_global_rect().position.x - slime_row.get_global_rect().position.x)
			<= 2.0,
		"the monster icon sits left of the stat/description text"
	)
	var missing_monster_icons: Array[String] = []
	for def_id in hud.monster_rows:
		var icon: TextureRect = hud.monster_icons.get(def_id, null)
		if icon == null or icon.texture == null:
			missing_monster_icons.append(str(def_id))
	_check(
		missing_monster_icons.is_empty(),
		"all 14 monsters have icons (missing: %s)" % ", ".join(missing_monster_icons)
	)
	for def_id in descriptions:
		var footer: Label = descriptions[def_id]
		var def = root.get_node("DataDB").get_monster_def(def_id)
		_check(
			def != null
			and "ATK:" in footer.text
			and "HP:" in footer.text
			and footer.text.ends_with(def.desc),
			"%s footer carries stats and its description" % def_id
		)
	_check(
		slime_buy.text.replace("\n", " ") == "BUY MONSTER",
		"the inline action reads BUY MONSTER"
	)
	var name_rect: Rect2 = title_name.get_global_rect()
	var buy_rect: Rect2 = slime_buy.get_global_rect()
	var egg_button: Button = egg_buttons["slime"]
	var egg_rect: Rect2 = egg_button.get_global_rect()
	_check(
		buy_rect.position.x >= name_rect.position.x + name_rect.size.x - 1.0,
		"Buy Monster sits to the right of the monster title"
	)
	_check(
		egg_rect.position.x >= buy_rect.position.x + buy_rect.size.x - 1.0,
		"Buy Egg sits inline to the right of Buy Monster"
	)
	_check(
		absf(egg_rect.position.y - buy_rect.position.y) <= 2.0,
		"Buy Egg shares the monster row"
	)
	# The row panels must stay inside the sidebar's 12px inner margin; a long
	# reserve header once forced the scroll container wider than the panel.
	var content_right: float = sidebar.get_global_rect().end.x - 12.0
	var overflowing: Array[String] = []
	for id in monster_rows.keys():
		var row: Panel = monster_rows[id]
		var actions: Control = row.find_child("Actions", true, false)
		var row_buy: Button = buy_buttons[id]
		var row_egg: Button = egg_buttons[id]
		var right_edge: float = maxf(
			row.get_global_rect().end.x,
			maxf(
				actions.get_global_rect().end.x,
				maxf(row_buy.get_global_rect().end.x, row_egg.get_global_rect().end.x)
			)
		)
		if right_edge > content_right + 0.5:
			overflowing.append(str(id))
	_check(
		overflowing.is_empty(),
		"monster rows fit the sidebar width (overflow: %s)" % ", ".join(overflowing)
	)
	_check(
		egg_button != null and egg_button.text.begins_with("BUY EGG ·"),
		"the Buy Egg button is labelled with its price"
	)
	_check(hud.egg_status_label != null and hud.reserve_list != null, "the reserve lives on this tab")
	_check(
		hud.reserve_list.get_parent() == monster_list,
		"the reserve list is inside the Monsters tab"
	)
	_check(
		hud.egg_status_label.text == "0 incubating · 0 reserve",
		"the egg status starts empty"
	)

	var whelp_buy: Button = buy_buttons["dragon_whelp"]
	var whelp_egg: Button = egg_buttons["dragon_whelp"]
	_check(whelp_buy.disabled, "Dragon Whelp has no direct Buy Monster")
	_check(whelp_buy.get_node("Price").text == "EGG ONLY", "the whelp card reads EGG ONLY")
	_check(whelp_egg != null and whelp_egg.text.begins_with("BUY EGG ·"), "the whelp has a Buy Egg button")
	_check(not whelp_egg.disabled, "the whelp egg is open at level 2")

	# Depth gates and Souls gates are independent: Souls locks direct stock only.
	state.run.level = 1
	controller._refresh()
	_check(not egg_buttons["slime"].disabled, "cheap eggs are buyable at level 1")
	_check(egg_buttons["zombie"].disabled, "a level-4 egg is gated at level 1")
	_check(not egg_buttons["dragon_whelp"].disabled, "the whelp egg is buyable at level 1")
	state.run.level = 6
	controller._refresh()
	_check(not buy_buttons["wraith"].disabled, "the gated wraith row is clickable for its unlock")
	_check(
		buy_buttons["wraith"].get_node("Price").text == "20 SOULS",
		"the gated wraith row prices its unlock in Souls"
	)
	_check(not egg_buttons["wraith"].disabled, "Souls do not gate the wraith egg")
	state.run.level = 12
	controller._refresh()
	_check(not egg_buttons["golem"].disabled, "the level-10 golem egg stays open at level 12")
	state.run.level = 2
	controller._refresh()
	_check(not whelp_egg.disabled, "the whelp egg stays open at level 2")
	_check(hud.gold_label.text == "81g", "the gate checks spend no gold")

	_check(monster_list.is_visible_in_tree(), "monsters are the default tab")
	_check(trap_list != null and not trap_list.is_visible_in_tree(), "traps start hidden")
	_check(items_list != null and not items_list.is_visible_in_tree(), "items start hidden")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the Souls layer starts hidden")

	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(trap_list != null and trap_list.is_visible_in_tree(), "the traps tab shows traps")
		_check(not monster_list.is_visible_in_tree(), "the monsters list hides")
		await process_frame
		var spike_card: Button = hud.trap_buttons.get("spike_pit", null)
		_check(spike_card != null, "the traps tab lists the spike pit")
		_check(hud.lock_button != null and hud.lock_button.get_parent() == trap_list, "the lock card is here")
		if spike_card != null:
			var spike_price: Label = spike_card.get_node_or_null("Price")
			_check(spike_price != null and spike_price.text == "25g", "the spike pit card shows 25g")
			var spike_subtitle: Label = spike_card.get_node_or_null("SubtitleClip/Subtitle")
			_check(
				spike_subtitle != null and "permanent" in spike_subtitle.text
				and "re-arm" not in spike_subtitle.text,
				"trap cards read permanent with no re-arm price or uses"
			)
		for stock_id in hud.trap_buttons:
			_check_stock_icon(hud.trap_buttons[stock_id], hud, str(stock_id))
		_check_stock_icon(hud.lock_button, hud, "lock")
	if items_tab != null:
		items_tab.pressed.emit()
		_check(items_list != null and items_list.is_visible_in_tree(), "the items tab shows the stock")
		_check(trap_list != null and not trap_list.is_visible_in_tree(), "traps hide again")
		await process_frame
		for stock_id in hud.item_buttons:
			_check_stock_icon(hud.item_buttons[stock_id], hud, str(stock_id))
	if unlock_button != null:
		unlock_button.pressed.emit()
		_check(hud.is_soul_layer_open(), "the UNLOCKS button opens the layer")
		_check(soul_list != null and soul_list.is_visible_in_tree(), "the layer shows the vault")
		_check(items_list != null and not items_list.is_visible_in_tree(), "items hide again")
		_check(hud.seed_card_label != null, "the layer carries the seed card")
	if monsters_tab != null:
		monsters_tab.pressed.emit()
		_check(not hud.is_soul_layer_open(), "picking a stock tab closes the layer")
		_check(monster_list.is_visible_in_tree(), "the monsters tab returns")

	# The sidebar still spends on the board, now in plain BUILD.
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	slime_buy.pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 1, "a build click places a slime")
	_check(state.run.gold == 55, "the placement charges 26g")
	_check("Slime placed" in status_label.text, "the HUD confirms the placement")

	hud.action_button.pressed.emit()
	_check(state.phase == state.Phase.RAID, "START NEXT WAVE starts the raid at once")
	_check(state.raid != null and state.raid.heroes.size() == 3, "level 2 fields three heroes")
	_check(hud.action_button.text == "START NEXT WAVE", "the action label never changes")
	_check(not sidebar.is_visible_in_tree(), "the sidebar hides during a raid")

	_finish()


func _check_stock_icon(card: Button, hud, stock_id: String) -> void:
	var icon: TextureRect = card.get_node_or_null("Icon")
	_check(icon != null and icon.texture != null, "%s card carries a loaded CC0 icon" % stock_id)
	if icon == null or icon.texture == null:
		return
	_check(
		icon.texture.resource_path.begins_with("res://496_RPG_icons_cc0/"),
		"%s icon comes from the CC0 pack" % stock_id
	)
	_check(
		is_equal_approx(icon.custom_minimum_size.x, hud.ICON_SIZE)
		and is_equal_approx(icon.custom_minimum_size.y, hud.ICON_SIZE),
		"%s icon is 32px" % stock_id
	)
	_check(
		icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"%s icon uses nearest filtering" % stock_id
	)
	var card_rect: Rect2 = card.get_global_rect()
	var icon_rect: Rect2 = icon.get_global_rect()
	var right_gap: float = card_rect.end.x - icon_rect.end.x
	_check(
		right_gap >= 4.0 and right_gap <= hud.STOCK_ICON_INSET + 2.0,
		"%s icon is right-justified" % stock_id
	)
	var price: Label = card.get_node_or_null("Price")
	var subtitle: Label = hud.call("_stock_subtitle", card)
	_check(
		price != null and icon_rect.position.x >= price.get_global_rect().end.x - 0.5,
		"%s icon clears the price" % stock_id
	)
	# Icon cards keep the label inside a fixed-width clip; the clip is the
	# visible text column that has to stay clear of the chip.
	var subtitle_rect: Rect2 = subtitle.get_parent().get_global_rect()
	if subtitle.get_parent() == card:
		subtitle_rect = subtitle.get_global_rect()
	_check(
		subtitle != null and icon_rect.position.x >= subtitle_rect.end.x - 0.5,
		"%s icon clears the subtitle" % stock_id
	)


func _finish() -> void:
	if _failures == 0:
		print("Store scene checks passed (no STORE phase, three stock tabs plus UNLOCKS drawer, Buy Monster/Buy Egg, direct BUILD raid).")
		quit(0)
	else:
		push_error("Store scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
