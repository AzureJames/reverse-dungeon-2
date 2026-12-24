extends TestBase

## Phase 0 characterization: HUD's public surface is the façade contract that
## the later HUD split must preserve — signals, setters, and test-visible nodes.

const NEW_ITEM_ICONS: Dictionary = {
	"Crab Armor": "A_Armour01.png",
	"Spellbook": "W_Book07.png",
	"Brimstone Flames": "S_Fire01.png",
	"Vampire Pentagram": "S_Magic01.png",
	"Glass Cannon": "I_Cannon01.png",
	"Thirsting Collar": "Ac_Necklace01.png",
	"Light Prism": "I_Crystal02.png",
}

const SIGNALS: Array[String] = [
	"monster_pressed", "trap_pressed", "item_pressed", "egg_pressed",
	"reserve_pressed", "lock_pressed", "soul_unlock_pressed",
	"seed_copy_pressed", "action_pressed", "new_run_pressed", "endless_pressed",
	"speed_pressed", "debug_jump_pressed", "debug_endless_pressed",
	"debug_save_load_pressed", "debug_save_clear_pressed",
]

const SETTERS: Array[String] = [
	"clear_stock_selection", "set_selected_monster", "set_selected_trap",
	"set_selected_item", "set_selected_egg", "set_selected_reserve",
	"set_selected_lock", "select_tab",
	"set_soul_layer_open", "open_soul_layer", "close_soul_layer",
	"toggle_soul_layer", "is_soul_layer_open",
	"set_hoard", "set_souls", "set_phase", "set_status", "set_hover_status", "set_help",
	"show_results", "set_results_confirmed", "show_tutorial", "dismiss_tutorial",
	"is_tutorial_visible", "pulse_hoard", "pulse_egg_status",
	"set_saved_profile", "hoard_screen_position", "reserve_card_screen_position",
	"set_speed_multiplier", "set_debug_visible", "toggle_debug_visible",
	"is_debug_visible",
]

const NODE_FIELDS: Array[String] = [
	"gold_label", "souls_label", "status_label", "help_label", "phase_label",
	"monster_rows", "monster_buttons", "monster_egg_buttons", "monster_egg_details",
	"trap_buttons", "item_buttons", "lock_button", "lock_detail_label", "reserve_buttons",
	"reserve_section", "reserve_header", "reserve_list",
	"egg_list", "egg_description_label",
	"tab_buttons", "unlock_layer_button", "soul_list", "seed_card_label",
	"seed_copy_button", "action_button", "egg_status_label", "speed_button",
	"debug_button", "debug_endless_button", "debug_save_load_button",
	"debug_save_clear_button",
	"saved_totals_label", "results_prompt_label",
]


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var hud: Node = ctx.get("hud", null)
	_check(hud != null, "the façade contract has a HUD")
	if hud == null:
		_finish("HUD contract checks failed (no HUD).")
		return
	for signal_name in SIGNALS:
		_check(hud.has_signal(signal_name), "HUD keeps signal %s" % signal_name)
	for method_name in SETTERS:
		_check(hud.has_method(method_name), "HUD keeps API %s()" % method_name)
	for field_name in NODE_FIELDS:
		_check(hud.get(field_name) != null, "HUD keeps node field %s" % field_name)

	var ticker_keys: Array = []
	for stat in ResultsFx.TICKER_STATS:
		ticker_keys.append(str(stat["key"]))
	_check(
		ticker_keys == ["bounty", "escaped", "theft", "downed"],
		"RESULTS reads earnings, breaches, gold lost, then heroes downed"
	)

	_check(hud.tab_buttons.size() == 3, "the sidebar registers three stock tabs")
	_check(not hud.tab_buttons.has("eggs"), "there is no separate EGGS tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_EGGS"),
		"the retired EGGS tab constant is gone"
	)
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"the retired Souls tab constant is gone"
	)
	var unlock_button: Button = hud.unlock_layer_button
	_check(unlock_button != null, "the drawer has its own button")
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(
		hud.soul_list != null and not hud.soul_list.is_visible_in_tree(),
		"the vault list starts hidden"
	)
	hud.call("open_soul_layer")
	_check(
		hud.is_soul_layer_open() and hud.soul_list.is_visible_in_tree()
			and not hud._card_scroll.visible,
		"opening the drawer shows unlocks instead of stock"
	)
	hud.call("select_tab", hud.TAB_TRAPS)
	_check(
		not hud.is_soul_layer_open() and hud._trap_scroll.visible
			and not hud.soul_list.is_visible_in_tree(),
		"a stock tab closes the drawer"
	)
	hud.call("toggle_soul_layer")
	_check(hud.is_soul_layer_open(), "toggle opens a closed drawer")
	hud.call("close_soul_layer")
	_check(not hud.is_soul_layer_open(), "close leaves the drawer closed")

	_check_selection(hud, "set_selected_monster", ["slime"], "monster", "_selected_monster_id", "slime")
	_check_selection(hud, "set_selected_trap", ["spike_pit"], "trap", "_selected_trap_id", "spike_pit")
	_check_selection(hud, "set_selected_item", ["whetstone"], "item", "_selected_item_id", "whetstone")
	_check_selection(hud, "set_selected_egg", ["bat_egg"], "egg", "_selected_egg_id", "bat_egg")
	_check_selection(hud, "set_selected_reserve", [99], "reserve", "_selected_reserve_id", 99)
	_check_selection(hud, "set_selected_lock", [], "lock", "", "")
	hud.call("clear_stock_selection")
	_check(str(hud.get("_selected_kind")) == "", "clearing leaves no stock armed")

	var lock_card: Button = hud.lock_button
	var lock_detail: Label = hud.lock_detail_label
	_check(not lock_detail.visible, "the lock warning starts collapsed")
	lock_card.mouse_entered.emit()
	_check(lock_detail.visible, "hovering the lock card expands its placement warning")
	lock_card.mouse_exited.emit()
	_check(not lock_detail.visible, "leaving the lock card collapses the warning")

	hud.call("set_status", "normal feed")
	hud.call("set_hover_status", "hovered monster stats")
	_check(
		hud.status_label.text == "hovered monster stats",
		"a monster hover overrides the bottom-left console"
	)
	hud.call("set_hover_status", "")
	_check(
		hud.status_label.text == "normal feed",
		"leaving the monster restores the normal console feed"
	)
	var slime_card: Button = hud.monster_buttons.get("slime", null)
	var slime_stats: Label = hud.monster_descriptions.get("slime", null)
	var data: Node = ctx.get("data", null)
	var slime_def: MonsterDef = null if data == null else data.get_monster_def("slime")
	_check(slime_card != null, "the slime roster card is the Buy Monster control")
	_check(slime_stats != null, "the slime card keeps its description footer")
	_check(
		slime_stats != null and slime_def != null and slime_stats.text == slime_def.desc,
		"the footer is the roster description alone"
	)

	var item_defs: Dictionary = data.get_item_defs()
	for item_id in item_defs:
		var item_def: ItemDef = item_defs[item_id] as ItemDef
		var item_card: Button = hud.item_buttons.get(item_id, null) as Button
		var item_subtitle: Label = null
		if item_card != null:
			item_subtitle = item_card.find_child("Subtitle", true, false) as Label
		_check(
			item_def != null and item_subtitle != null
				and item_subtitle.text == item_def.trait_text,
			"item %s shows its trait copy as the card description" % item_id
		)

	for display_name in NEW_ITEM_ICONS:
		var matched_id: String = ""
		for item_id in item_defs:
			var candidate: ItemDef = item_defs[item_id] as ItemDef
			if candidate != null and candidate.display_name == str(display_name):
				matched_id = str(item_id)
				break
		var item_card: Button = hud.item_buttons.get(matched_id, null) as Button
		var icon: TextureRect = null
		if item_card != null:
			icon = item_card.get_node_or_null("Icon") as TextureRect
		_check(
			item_card != null and icon != null and icon.texture != null
				and icon.texture.resource_path.ends_with(str(NEW_ITEM_ICONS[display_name])),
			"%s uses its display-name CC0 icon" % display_name
		)
	_check(
		slime_stats != null
			and slime_stats.get_theme_font_size("font_size") == hud.MIN_TEXT_SIZE + 1,
		"the description runs one size above the UI floor"
	)
	if slime_card != null:
		_check(
			slime_card.get_node_or_null("Actions/DescriptionIcon") != null,
			"the title row leads with the monster icon"
		)
		_check(
			slime_card.get_node_or_null("Actions/Name") != null,
			"the title row carries the monster name"
		)
		_check(
			slime_card.get_node_or_null("Actions/PriceBox/PriceRow/Price") != null,
			"the title row carries the gold price"
		)
		_check(
			slime_card.get_node_or_null("Actions/PriceBox/PriceRow/GoldIcon") != null,
			"the price carries a gold coin icon"
		)
		_check_roster_stats(hud, slime_card, slime_def)
		_check(
			slime_card.get_node_or_null("Tags") == null,
			"a plain monster draws no keyword pills"
		)
	# Keyword pills are data-driven: pierce reads on Hyenafolk, ranged on Satan,
	# and the Seer (both) carries one of each.
	var pierce_card: Button = hud.monster_buttons.get("goblin_chief", null)
	_check(
		pierce_card != null and _pill_texts(pierce_card) == ["PIERCE"],
		"a piercing monster draws the PIERCE pill"
	)
	var ranged_card: Button = hud.monster_buttons.get("imp", null)
	_check(
		ranged_card != null and _pill_texts(ranged_card) == ["RANGED"],
		"a ranged monster draws the RANGED pill"
	)
	var both_card: Button = hud.monster_buttons.get("seer", null)
	_check(
		both_card != null and _pill_texts(both_card) == ["PIERCE", "RANGED"],
		"a pierce + ranged monster draws both pills in order"
	)
	# Gated direct stock keeps its purple Souls price in the same title row and
	# drops the coin that only belongs beside a real gold price.
	var gated_card: Button = hud.monster_buttons.get("blue_dragon", null)
	var gated_price: Label = hud.monster_price_labels.get("blue_dragon", null)
	var gate_def = null if data == null else data.get_soul_unlock("unlock_blue_dragon")
	_check(
		gated_card != null and gated_price != null and gate_def != null,
		"the Souls-gated monster card exists"
	)
	if gated_card != null and gated_price != null and gate_def != null:
		_check(
			gated_price.text == "%d SOULS" % gate_def.cost,
			"a locked monster card shows its Souls price in the title row"
		)
		var gated_coin: Control = gated_card.get_node_or_null(
			"Actions/PriceBox/PriceRow/GoldIcon"
		) as Control
		_check(
			gated_coin != null and not gated_coin.visible,
			"the gold coin hides behind a Souls price"
		)
		var gated_gold_cost: Label = gated_card.find_child("GoldCost", true, false) as Label
		_check(
			gated_gold_cost != null and gated_gold_cost.visible and gated_gold_cost.text.ends_with("g"),
			"a locked card shows its gold cost under the Souls price"
		)
	_finish("HUD contract checks passed (signals, API, nodes, selection mirrors, lock hover, console hover, monster card layout).")


func _check_selection(
	hud: Node,
	method_name: String,
	args: Array,
	kind: String,
	id_field: String,
	expected_id: Variant
) -> void:
	hud.callv(method_name, args)
	_check(str(hud.get("_selected_kind")) == kind, "%s sets the kind" % method_name)
	if not id_field.is_empty():
		_check(hud.get(id_field) == expected_id, "%s sets %s" % [method_name, id_field])


## Two dim-caption / bright-value rows, e.g. ATK 16 · HP 60 · SPD FAST on the
## first and ATK SPD 1.2s · REGEN 0/s on the second, straight from the roster.
func _check_roster_stats(hud: Node, card: Button, def: MonsterDef) -> void:
	var stats: Control = card.get_node_or_null("Stats")
	_check(stats != null, "the card carries a Stats block")
	if stats == null or def == null:
		return
	_check(stats.get_child_count() == 2, "the stats block has two lines")
	var captions: Array = _cell_texts(stats, "Caption")
	var values: Array = _cell_texts(stats, "Value")
	_check(
		captions == ["ATK", "HP", "SPD", "ATK SPD", "REGEN"],
		"stat captions match ATK/HP/SPD then ATK SPD/REGEN"
	)
	var number = hud.call("_stat_number", def.attack_interval_s)
	var regen = hud.call("_stat_number", def.regen)
	_check(
		values
			== [
				str(def.attack),
				str(def.max_hp),
				def.speed.to_upper(),
				"%ss" % number,
				"%s/s" % regen,
			],
		"stat values echo the monster roster"
	)


## Flat list of Label texts under one named node, in tree order.
func _cell_texts(root: Node, node_name: String) -> Array:
	var texts: Array = []
	for node in root.find_children(node_name, "Label", true, false):
		texts.append((node as Label).text)
	return texts


## Pill labels on a roster card, in draw order; empty when it has no Tags row.
func _pill_texts(card: Button) -> Array:
	var tags: Control = card.get_node_or_null("Tags")
	if tags == null:
		return []
	var texts: Array = []
	for pill in tags.get_children():
		texts.append((pill as Label).text)
	return texts
