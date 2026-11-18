class_name HUD
extends Control

## The contained on-screen HUD (§13 PLAN.md). One script owns every panel,
## card, and button; the controller feeds it run state through small setters
## and listens to its signals. Nothing else touches raw Label nodes.
##
## The layout is deliberately sparse — a Hoard plate, a Souls chip, a phase
## chip, a tabbed store sidebar on the right, and one short status strip
## bottom-left.
## The sidebar is the one store UI: BUILD and STORE both use it (post-raid
## shopping happens on the board, with no scene switch). Its Monsters tab
## scrolls the full roster cheapest-first; each card carries its name and price
## (plus a hotkey for the starter trio). Traps, Items, and Eggs are the other
## stock tabs; the Eggs tab also lists the reserve of hatched monsters. The
## SOULS tab is the meta tab: session-wide unlocks plus the shareable seed card.

signal monster_pressed(def_id: String)
signal trap_pressed(trap_id: String)
signal item_pressed(item_id: String)
signal egg_pressed(egg_id: String)
signal reserve_pressed(monster_id: int)
signal lock_pressed()
signal soul_unlock_pressed(unlock_id: String)
signal seed_copy_pressed()
signal action_pressed()
signal new_run_pressed()

const UI_FONT = preload("res://MedievalSharp-Regular.ttf")
const CARD_HOTKEYS: Dictionary = {
	"slime": "1",
	"bat": "2",
	"skeleton": "3",
}
const TAB_MONSTERS: String = "monsters"
const TAB_TRAPS: String = "traps"
const TAB_ITEMS: String = "items"
const TAB_EGGS: String = "eggs"
const TAB_SOULS: String = "souls"
const SELECT_MONSTER: String = "monster"
const SELECT_TRAP: String = "trap"
const SELECT_ITEM: String = "item"
const SELECT_EGG: String = "egg"
const SELECT_RESERVE: String = "reserve"
const SELECT_LOCK: String = "lock"

const INK: Color = Color(0.10, 0.07, 0.03, 1.0)
const INK_MUTED: Color = Color(0.30, 0.22, 0.12, 0.95)
const TEXT: Color = Color(0.96, 0.93, 0.85, 1.0)
const MUTED: Color = Color(0.68, 0.65, 0.58, 1.0)
const GOLD: Color = Color(1.0, 0.82, 0.30, 1.0)
const GOLD_HOVER: Color = Color(1.0, 0.90, 0.52, 1.0)
const PANEL_FILL: Color = Color(0.07, 0.055, 0.045, 0.94)
const PANEL_EDGE: Color = Color(0.42, 0.33, 0.20, 1.0)
const CARD_FILL: Color = Color(0.11, 0.085, 0.06, 0.96)
const CARD_HOVER: Color = Color(0.17, 0.13, 0.09, 0.98)
const TAB_HOVER: Color = Color(0.14, 0.11, 0.085, 1.0)
const CHIP_FILL: Color = Color(0.17, 0.13, 0.08, 1.0)
const PHASE_BUILD: Color = Color(0.32, 0.78, 0.46, 1.0)
const PHASE_RAID: Color = Color(0.94, 0.38, 0.30, 1.0)
const PHASE_RESULTS: Color = Color(0.92, 0.74, 0.26, 1.0)
const PHASE_STORE: Color = Color(0.46, 0.72, 1.0, 1.0)
const PHASE_IDLE: Color = Color(0.55, 0.55, 0.55, 1.0)
const SOULS: Color = Color(0.72, 0.60, 1.0, 1.0)
const DISABLED_FILL: Color = Color(0.14, 0.13, 0.12, 0.9)
const DISABLED_EDGE: Color = Color(0.30, 0.29, 0.27, 1.0)

const CARD_HEIGHT: float = 56.0

var gold_label: Label
var souls_label: Label
var status_label: Label
var help_label: Label
var phase_label: Label
var store_level_label: Label
var action_button: Button
var new_run_button: Button

## def_id -> Button. Each card has "Hotkey", "Name", and "Price" children.
var monster_buttons: Dictionary = {}
## trap_id / item_id -> Button. Stock cards share the "Name"/"Price"/"Subtitle"
## child layout so one style pass can highlight any selection.
var trap_buttons: Dictionary = {}
var item_buttons: Dictionary = {}
## The one lock + key card in the Traps tab.
var lock_button: Button

## Egg offer + reserve. The offer is one card refreshed each level; reserve
## cards are keyed by MonsterState.instance_id and deploy for free.
var egg_offer_card: Button
var egg_status_label: Label
var egg_list: VBoxContainer
var reserve_list: VBoxContainer
var reserve_buttons: Dictionary = {}

## The five merged store tabs, keyed by TAB_* id. [member _tab] is visible.
var tab_buttons: Dictionary = {}
var trap_list: VBoxContainer
var items_list: VBoxContainer
## Souls vault: one card per unlock plus a seed/outcome readout.
var soul_buttons: Dictionary = {}
var soul_list: VBoxContainer
var soul_status_label: Label
var seed_card_label: Label
var last_run_label: Label
var seed_copy_button: Button

var _selected_kind: String = SELECT_MONSTER
var _selected_monster_id: String = "slime"
var _selected_trap_id: String = ""
var _selected_item_id: String = ""
var _selected_egg_id: String = ""
var _selected_reserve_id: int = -1
var _phase_panel: Panel
var _sidebar: Panel
var _card_scroll: ScrollContainer
var _trap_scroll: ScrollContainer
var _items_scroll: ScrollContainer
var _egg_scroll: ScrollContainer
var _soul_scroll: ScrollContainer
var _tab: String = TAB_MONSTERS
var _soul_vault: SoulVault = null
var _soul_balance: int = 0
var _egg_only_ids: Dictionary = {}
## "kind:ref_id" -> unlock id, so gated stock cards can show their Souls price.
var _soul_gates: Dictionary = {}
var _egg_offer_id: String = ""
var _reserve_signature: String = "<unset>"
var _sidebar_visible: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hoard()
	_build_phase_chip()
	_build_souls_chip()
	_build_status_strip()
	_build_sidebar()
	set_selected_monster(_selected_monster_id)


func _exit_tree() -> void:
	# New Run is hidden on purpose (see _build_sidebar); an unparented Node
	# would leak at exit, so release it with the HUD.
	if is_instance_valid(new_run_button) and not new_run_button.is_inside_tree():
		new_run_button.free()


# --- Public API -------------------------------------------------------------


func set_hoard(gold: int) -> void:
	if gold_label != null:
		gold_label.text = "%dg" % gold


func set_souls(souls: int) -> void:
	_soul_balance = maxi(souls, 0)
	if souls_label != null:
		souls_label.text = "SOULS · %d" % _soul_balance
	_refresh_soul_cards()


## Feeds the Souls tab its session unlocks and the run's shareable seed card.
func set_soul_vault(
	vault: SoulVault, souls: int, run_seed: int, last_reason: String, last_award: int
) -> void:
	_soul_vault = vault
	_soul_balance = maxi(souls, 0)
	if soul_status_label != null:
		soul_status_label.text = "SOULS · %d (spent permanently for this session)" % _soul_balance
	if seed_card_label != null:
		seed_card_label.text = "SEED · %d" % maxi(run_seed, 0)
	if last_run_label != null:
		var outcome: String = "—"
		if last_reason == "win":
			outcome = "WIN"
		elif last_reason == "hoard_empty":
			outcome = "LOSS"
		elif last_reason == "breach":
			outcome = "LOSS"
		last_run_label.text = "LAST RUN · %s · +%d Souls" % [outcome, maxi(last_award, 0)]
	_refresh_soul_cards()


func set_phase(phase: int, level: int = 1, won: bool = false) -> void:
	if phase_label == null or _phase_panel == null:
		return
	var text: String = "BUILD"
	var color: Color = PHASE_BUILD
	match phase:
		GameState.Phase.RAID:
			text = "RAID"
			color = PHASE_RAID
		GameState.Phase.RESULTS:
			text = "RESULTS"
			color = PHASE_RESULTS
		GameState.Phase.STORE:
			text = "STORE"
			color = PHASE_STORE
		GameState.Phase.RUN_END:
			text = "VICTORY" if won else "RUN OVER"
			color = GOLD if won else PHASE_IDLE
		_:
			text = "BUILD"
			color = PHASE_BUILD
	phase_label.text = "%s · %d" % [text, maxi(level, 1)]
	phase_label.add_theme_color_override("font_color", color)
	_phase_panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, color, 2))
	# The store sidebar is the one shop UI: BUILD and STORE both show it. RAID
	# and RESULTS keep it hidden so the fight and the read-only beat stay clear.
	var building: bool = phase == GameState.Phase.BUILD
	var shopping: bool = phase == GameState.Phase.STORE
	var sidebar_visible: bool = building or shopping
	_sidebar_visible = sidebar_visible
	if _sidebar != null:
		_sidebar.visible = sidebar_visible
	for tab_id in tab_buttons:
		var tab: Button = tab_buttons[tab_id]
		tab.disabled = not sidebar_visible
	for id in monster_buttons:
		var card: Button = monster_buttons[id]
		var egg_only: bool = _egg_only_ids.has(id)
		card.disabled = egg_only or not sidebar_visible
		card.modulate = Color(1.0, 1.0, 1.0, 1.0) if not card.disabled else Color(1.0, 1.0, 1.0, 0.45)
	for id in trap_buttons:
		var trap_card: Button = trap_buttons[id]
		trap_card.disabled = not sidebar_visible
		trap_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if not trap_card.disabled else Color(1.0, 1.0, 1.0, 0.45)
	for id in item_buttons:
		var item_card: Button = item_buttons[id]
		item_card.disabled = not sidebar_visible
		item_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if not item_card.disabled else Color(1.0, 1.0, 1.0, 0.45)
	if egg_offer_card != null:
		egg_offer_card.disabled = not sidebar_visible or _egg_offer_id.is_empty()
		egg_offer_card.modulate = (
			Color(1.0, 1.0, 1.0, 1.0) if not egg_offer_card.disabled
			else Color(1.0, 1.0, 1.0, 0.45)
		)
	for id in reserve_buttons:
		var reserve_card: Button = reserve_buttons[id]
		reserve_card.disabled = not sidebar_visible
		reserve_card.modulate = (
			Color(1.0, 1.0, 1.0, 1.0) if not reserve_card.disabled
			else Color(1.0, 1.0, 1.0, 0.45)
		)
	# Re-apply the Souls gates after the generic enable pass above: locked stock
	# cards stay dim even when the sidebar itself is visible.
	_refresh_soul_cards()
	if store_level_label != null:
		store_level_label.visible = shopping
		store_level_label.text = "NEXT RAID · LEVEL %d" % maxi(level, 1)
	if action_button == null:
		return
	action_button.visible = sidebar_visible
	action_button.disabled = not sidebar_visible
	action_button.text = "BACK TO DUNGEON" if shopping else "START RAID"


func set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


func set_help(text: String) -> void:
	if help_label != null:
		help_label.text = text


func set_selected_monster(def_id: String) -> void:
	_selected_kind = SELECT_MONSTER
	_selected_monster_id = def_id
	_selected_trap_id = ""
	_selected_item_id = ""
	_selected_egg_id = ""
	_selected_reserve_id = -1
	_refresh_selection_styles()
	var card: Button = monster_buttons.get(def_id, null)
	if card != null and _card_scroll != null:
		_card_scroll.ensure_control_visible(card)


func set_selected_trap(trap_id: String) -> void:
	_selected_kind = SELECT_TRAP
	_selected_trap_id = trap_id
	_selected_monster_id = ""
	_selected_item_id = ""
	_selected_egg_id = ""
	_selected_reserve_id = -1
	_refresh_selection_styles()
	var card: Button = trap_buttons.get(trap_id, null)
	if card != null and _trap_scroll != null:
		_trap_scroll.ensure_control_visible(card)


func set_selected_item(item_id: String) -> void:
	_selected_kind = SELECT_ITEM
	_selected_item_id = item_id
	_selected_monster_id = ""
	_selected_trap_id = ""
	_selected_egg_id = ""
	_selected_reserve_id = -1
	_refresh_selection_styles()
	var card: Button = item_buttons.get(item_id, null)
	if card != null and _items_scroll != null:
		_items_scroll.ensure_control_visible(card)


func set_selected_egg(egg_id: String) -> void:
	_selected_kind = SELECT_EGG
	_selected_egg_id = egg_id
	_selected_reserve_id = -1
	_selected_monster_id = ""
	_selected_trap_id = ""
	_selected_item_id = ""
	_refresh_selection_styles()
	if _egg_scroll != null and egg_offer_card != null:
		_egg_scroll.ensure_control_visible(egg_offer_card)


func set_selected_reserve(monster_id: int) -> void:
	_selected_kind = SELECT_RESERVE
	_selected_egg_id = ""
	_selected_reserve_id = monster_id
	_selected_monster_id = ""
	_selected_trap_id = ""
	_selected_item_id = ""
	_refresh_selection_styles()
	var card: Button = reserve_buttons.get(monster_id, null)
	if card != null and _egg_scroll != null:
		_egg_scroll.ensure_control_visible(card)


## Arms the lock card; the next click on a built corridor gap places the pair.
func set_selected_lock() -> void:
	_selected_kind = SELECT_LOCK
	_selected_monster_id = ""
	_selected_trap_id = ""
	_selected_item_id = ""
	_selected_egg_id = ""
	_selected_reserve_id = -1
	_refresh_selection_styles()
	if lock_button != null and _trap_scroll != null:
		_trap_scroll.ensure_control_visible(lock_button)


## After the run's one lock is bought, the card becomes a status readout.
func set_lock_placed(placed: bool) -> void:
	if lock_button == null:
		return
	lock_button.disabled = placed
	var name_label: Label = lock_button.get_node_or_null("Name")
	var price_label: Label = lock_button.get_node_or_null("Price")
	var subtitle: Label = lock_button.get_node_or_null("Subtitle")
	if name_label != null:
		name_label.text = "LOCK PLACED" if placed else "LOCK + KEY"
	if price_label != null:
		price_label.text = "—" if placed else "%dg" % DataDB.get_cost("lock_and_key")
	if subtitle != null:
		subtitle.text = (
			"regenerates every raid"
			if placed
			else "one per dungeon · regenerates each raid\nclick a built corridor"
		)


## Highlights exactly one stock card across all four tabs.
func _refresh_selection_styles() -> void:
	for id in monster_buttons:
		_apply_card_style(
			monster_buttons[id],
			_selected_kind == SELECT_MONSTER and String(id) == _selected_monster_id
		)
	for id in trap_buttons:
		_apply_card_style(
			trap_buttons[id],
			_selected_kind == SELECT_TRAP and String(id) == _selected_trap_id
		)
	if lock_button != null:
		_apply_card_style(lock_button, _selected_kind == SELECT_LOCK)
	for id in item_buttons:
		_apply_card_style(
			item_buttons[id],
			_selected_kind == SELECT_ITEM and String(id) == _selected_item_id
		)
	if egg_offer_card != null:
		_apply_card_style(
			egg_offer_card,
			_selected_kind == SELECT_EGG and _egg_offer_id == _selected_egg_id
		)
	for id in reserve_buttons:
		_apply_card_style(
			reserve_buttons[id],
			_selected_kind == SELECT_RESERVE and int(id) == _selected_reserve_id
		)


## Switches the merged store sidebar to one of TAB_MONSTERS / TAB_TRAPS /
## TAB_ITEMS / TAB_EGGS. The controller resets it to Monsters on phase changes.
func select_tab(tab_id: String) -> void:
	_select_tab(tab_id)


# --- Build helpers ----------------------------------------------------------


func _build_hoard() -> void:
	var panel: Panel = _make_panel(
		self, Rect2(14.0, 10.0, 184.0, 62.0), PANEL_FILL, PANEL_EDGE, 2
	)
	_make_label(panel, "HOARD", Vector2(12.0, 5.0), Vector2(160.0, 16.0), 11, MUTED)
	gold_label = _make_label(
		panel, "0g", Vector2(10.0, 18.0), Vector2(164.0, 38.0), 28, GOLD
	)
	gold_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _build_phase_chip() -> void:
	_phase_panel = _make_panel(
		self, Rect2(14.0, 80.0, 184.0, 26.0), PANEL_FILL, PHASE_IDLE, 2
	)
	phase_label = _make_label(
		_phase_panel, "BUILD · 1", Vector2.ZERO, Vector2(184.0, 26.0), 14, PHASE_BUILD
	)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## Meta-currency total: carried across runs, never spent on flat power (§11).
func _build_souls_chip() -> void:
	var panel: Panel = _make_panel(
		self, Rect2(14.0, 112.0, 184.0, 24.0), PANEL_FILL, PANEL_EDGE, 2
	)
	souls_label = _make_label(
		panel, "SOULS · 0", Vector2.ZERO, Vector2(184.0, 24.0), 13, SOULS
	)
	souls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	souls_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _build_status_strip() -> void:
	var panel := Panel.new()
	panel.name = "StatusPanel"
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 14.0
	panel.offset_top = -66.0
	panel.offset_right = 474.0
	panel.offset_bottom = -16.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, PANEL_EDGE, 2))
	add_child(panel)

	var accent := ColorRect.new()
	accent.color = GOLD
	accent.position = Vector2.ZERO
	accent.size = Vector2(4.0, 50.0)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(accent)

	status_label = _make_label(
		panel, "", Vector2(16.0, 4.0), Vector2(430.0, 42.0), 14, TEXT
	)
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.clip_text = true


func _build_sidebar() -> void:
	_sidebar = Panel.new()
	var panel := _sidebar
	panel.name = "Sidebar"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -256.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.offset_bottom = -12.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, PANEL_EDGE, 2))
	add_child(panel)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	var tabs := HBoxContainer.new()
	tabs.name = "StoreTabs"
	tabs.add_theme_constant_override("separation", 4)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tabs)
	_add_tab(tabs, TAB_MONSTERS, "MONSTERS")
	_add_tab(tabs, TAB_TRAPS, "TRAPS")
	_add_tab(tabs, TAB_ITEMS, "ITEMS")
	_add_tab(tabs, TAB_EGGS, "EGGS")
	_add_tab(tabs, TAB_SOULS, "SOULS")

	store_level_label = _section_label("NEXT RAID · LEVEL 1")
	store_level_label.name = "StoreLevelLabel"
	store_level_label.visible = false
	column.add_child(store_level_label)

	_card_scroll = _make_list_scroll(column, "CardScroll")
	var card_list := _make_list(_card_scroll, "CardList", 6)
	var defs: Dictionary = DataDB.get_monster_defs()
	for id in _monster_ids_by_cost(defs):
		card_list.add_child(_make_card(id, str(CARD_HOTKEYS.get(id, ""))))

	_trap_scroll = _make_list_scroll(column, "TrapScroll")
	trap_list = _make_list(_trap_scroll, "TrapList", 4)
	_build_trap_rows()

	_items_scroll = _make_list_scroll(column, "ItemsScroll")
	items_list = _make_list(_items_scroll, "ItemsList", 4)
	_build_item_rows()

	_egg_scroll = _make_list_scroll(column, "EggScroll")
	egg_list = _make_list(_egg_scroll, "EggList", 6)
	_build_egg_rows()

	_soul_scroll = _make_list_scroll(column, "SoulScroll")
	soul_list = _make_list(_soul_scroll, "SoulList", 6)
	_build_soul_rows()

	_select_tab(TAB_MONSTERS)

	help_label = Label.new()
	help_label.name = "HelpLabel"
	help_label.custom_minimum_size = Vector2(0.0, 42.0)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	help_label.add_theme_font_override("font", UI_FONT)
	help_label.add_theme_font_size_override("font_size", 13)
	help_label.add_theme_color_override("font_color", MUTED)
	help_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(help_label)

	action_button = _make_button("START RAID", true)
	action_button.name = "ActionButton"
	action_button.custom_minimum_size = Vector2(0.0, 48.0)
	action_button.pressed.connect(func() -> void: action_pressed.emit())
	column.add_child(action_button)

	new_run_button = _make_button("NEW RUN", false)
	new_run_button.name = "NewRunButton"
	new_run_button.custom_minimum_size = Vector2(0.0, 30.0)
	new_run_button.pressed.connect(func() -> void: new_run_pressed.emit())
	#generally not a good idea
	#column.add_child(new_run_button)


func _make_list_scroll(parent: VBoxContainer, scroll_name: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(scroll)
	return scroll


func _make_list(parent: Control, list_name: String, separation: int) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.name = list_name
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", separation)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(list)
	return list


# --- Merged store tabs ------------------------------------------------------


func _add_tab(parent: HBoxContainer, tab_id: String, text: String) -> void:
	var button := Button.new()
	button.name = "%sTab" % tab_id.capitalize()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, 30.0)
	button.add_theme_font_override("font", UI_FONT)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_select_tab.bind(tab_id))
	parent.add_child(button)
	tab_buttons[tab_id] = button


func _select_tab(tab_id: String) -> void:
	if not tab_buttons.has(tab_id):
		return
	_tab = tab_id
	if _card_scroll != null:
		_card_scroll.visible = tab_id == TAB_MONSTERS
	if _trap_scroll != null:
		_trap_scroll.visible = tab_id == TAB_TRAPS
	if _items_scroll != null:
		_items_scroll.visible = tab_id == TAB_ITEMS
	if _egg_scroll != null:
		_egg_scroll.visible = tab_id == TAB_EGGS
	if _soul_scroll != null:
		_soul_scroll.visible = tab_id == TAB_SOULS
	_style_tabs()


func _style_tabs() -> void:
	for tab_id in tab_buttons:
		var button: Button = tab_buttons[tab_id]
		var selected: bool = tab_id == _tab
		var fill: Color = GOLD if selected else CARD_FILL
		var hover_fill: Color = GOLD_HOVER if selected else TAB_HOVER
		var edge: Color = INK if selected else PANEL_EDGE
		button.add_theme_color_override("font_color", INK if selected else MUTED)
		button.add_theme_color_override("font_hover_color", INK if selected else TEXT)
		button.add_theme_color_override("font_pressed_color", INK if selected else TEXT)
		button.add_theme_color_override("font_disabled_color", MUTED)
		button.add_theme_stylebox_override("normal", _style(fill, edge, 2))
		button.add_theme_stylebox_override("hover", _style(hover_fill, edge, 2))
		button.add_theme_stylebox_override("pressed", _style(fill.darkened(0.12), edge, 2))
		button.add_theme_stylebox_override(
			"disabled", _style(DISABLED_FILL, DISABLED_EDGE, 1)
		)


## Trap stock: the four cheap traps plus the two always-for-sale masterworks,
## cheapest first. The lock + key pair sits above them; it is the one board
## defense that is not a trap.
func _build_trap_rows() -> void:
	lock_button = _make_stock_card(
		"lock",
		"LOCK + KEY",
		"%dg" % DataDB.get_cost("lock_and_key"),
		"one per dungeon · regenerates each raid\nclick a built corridor",
		"choose the one locked door; the key waits in the nearest entrance-side room"
	)
	lock_button.pressed.connect(func() -> void: lock_pressed.emit())
	trap_list.add_child(lock_button)
	var defs: Dictionary = DataDB.get_trap_defs()
	var ids: Array[String] = []
	for trap_id in defs:
		ids.append(str(trap_id))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var a_cost: int = DataDB.get_trap_price(a)
		var b_cost: int = DataDB.get_trap_price(b)
		if a_cost == b_cost:
			return a < b
		return a_cost < b_cost
	)
	var rearm: Dictionary = DataDB.get_rearm_costs()
	for trap_id in ids:
		var def: TrapDef = defs[trap_id]
		var price: int = DataDB.get_trap_price(trap_id)
		var role_text: String = "room" if def.is_room_target() else "single"
		var uses_text: String = "permanent" if not def.is_limited() else "%d/raid" % def.uses_per_raid
		var subtitle: String = "%s · %s" % [role_text, uses_text]
		if rearm.has(trap_id):
			subtitle += " · re-arm %dg" % int(rearm[trap_id])
		var card: Button = _make_stock_card(
			trap_id, def.display_name, "%dg" % price, subtitle + "\n" + def.trait_text, def.trait_text
		)
		card.pressed.connect(func() -> void: trap_pressed.emit(trap_id))
		trap_list.add_child(card)
		trap_buttons[trap_id] = card


## Item stock: one card per §8 item, cheapest first.
func _build_item_rows() -> void:
	var defs: Dictionary = DataDB.get_item_defs()
	var ids: Array[String] = []
	for item_id in defs:
		ids.append(str(item_id))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var a_def: ItemDef = defs[a]
		var b_def: ItemDef = defs[b]
		if a_def.price == b_def.price:
			return a < b
		return a_def.price < b_def.price
	)
	for item_id in ids:
		var def: ItemDef = defs[item_id]
		var card: Button = _make_stock_card(
			item_id,
			def.display_name,
			"%dg" % def.price,
			_item_effect_line(def),
			def.trait_text
		)
		card.pressed.connect(func() -> void: item_pressed.emit(item_id))
		items_list.add_child(card)
		item_buttons[item_id] = card


## The SOULS tab is options only: it never sells stats. Each card spends Souls
## on an existing store row and stays owned for the session; the seed card keeps
## the replay hook visible/shareable.
func _build_soul_rows() -> void:
	soul_status_label = _section_label("SOULS · 0 · options only")
	soul_status_label.name = "SoulStatusLabel"
	soul_list.add_child(soul_status_label)

	var run_card := Panel.new()
	run_card.name = "SeedCard"
	run_card.custom_minimum_size = Vector2(0.0, 58.0)
	run_card.mouse_filter = Control.MOUSE_FILTER_PASS
	run_card.add_theme_stylebox_override("panel", _style(CARD_FILL, SOULS, 2))
	soul_list.add_child(run_card)

	seed_card_label = _small_label_at("SEED · 0", "SeedLabel", 10.0, 6.0, 210.0, 22.0, 15, GOLD)
	seed_card_label.tooltip_text = "Share this seed to replay L6+ draws and seeded events."
	run_card.add_child(seed_card_label)
	last_run_label = _small_label_at(
		"LAST RUN · — · +0 Souls", "LastRunLabel", 10.0, 31.0, 210.0, 20.0, 11, MUTED
	)
	run_card.add_child(last_run_label)

	seed_copy_button = _make_button("COPY", false)
	seed_copy_button.name = "SeedCopyButton"
	seed_copy_button.custom_minimum_size = Vector2(48.0, 22.0)
	seed_copy_button.add_theme_font_size_override("font_size", 10)
	seed_copy_button.pressed.connect(func() -> void: seed_copy_pressed.emit())
	run_card.add_child(seed_copy_button)
	seed_copy_button.position = Vector2(166.0, 18.0)

	var unlock_header := _section_label("UNLOCKS · store options, never flat power")
	unlock_header.name = "SoulUnlockHeader"
	soul_list.add_child(unlock_header)

	var defs: Dictionary = DataDB.get_soul_unlocks()
	var ids: Array[String] = []
	for unlock_id in defs:
		ids.append(str(unlock_id))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var a_def: SoulUnlockDef = defs[a]
		var b_def: SoulUnlockDef = defs[b]
		if a_def.cost == b_def.cost:
			return a < b
		return a_def.cost < b_def.cost
	)
	for unlock_id in ids:
		var def: SoulUnlockDef = defs[unlock_id]
		var kind_label: String = "monster" if def.kind == SoulUnlockDef.KIND_MONSTER else "trap"
		var card: Button = _make_stock_card(
			unlock_id,
			def.display_name,
			"%dS" % def.cost,
			def.subtitle_text,
			"Spend %d Souls to add the %s to the %s tab for this session." % [
				def.cost, def.display_name, kind_label
			]
		)
		card.name = "Soul%sCard" % unlock_id.capitalize()
		card.pressed.connect(_on_soul_unlock_pressed.bind(unlock_id))
		soul_list.add_child(card)
		soul_buttons[unlock_id] = card


func _on_soul_unlock_pressed(unlock_id: String) -> void:
	soul_unlock_pressed.emit(unlock_id)


## Keeps the Souls cards, the shareable seed, and the gated store cards in sync.
## Called from [method set_souls], [method set_soul_vault], and [method set_phase].
func _refresh_soul_cards() -> void:
	if soul_list == null:
		return
	if soul_status_label != null:
		soul_status_label.text = "SOULS · %d · options only" % _soul_balance
	if seed_card_label != null:
		seed_card_label.tooltip_text = (
			"Share this seed to replay L6+ draws and seeded events."
		)
	_soul_gates.clear()
	var defs: Dictionary = DataDB.get_soul_unlocks()
	for unlock_id in defs:
		var def: SoulUnlockDef = defs[unlock_id]
		_soul_gates["%s:%s" % [def.kind, def.ref_id]] = unlock_id

	for unlock_id in soul_buttons:
		var card: Button = soul_buttons[unlock_id]
		var def: SoulUnlockDef = DataDB.get_soul_unlock(unlock_id)
		if def == null:
			continue
		var owned: bool = _soul_vault != null and _soul_vault.is_unlocked(unlock_id)
		var affordable: bool = _soul_balance >= def.cost
		card.disabled = not _sidebar_visible or owned or not affordable
		card.modulate = (
			Color(1.0, 1.0, 1.0, 1.0) if not card.disabled
			else Color(1.0, 1.0, 1.0, 0.45)
		)
		var price_label: Label = card.get_node_or_null("Price")
		if price_label != null:
			price_label.text = "OWNED" if owned else "%dS" % def.cost
			price_label.add_theme_color_override(
				"font_color", MUTED if owned else SOULS
			)
		var kind_label: String = "monster" if def.kind == SoulUnlockDef.KIND_MONSTER else "trap"
		card.tooltip_text = (
			"%s — %s\n%s" % [
				def.display_name,
				"owned for this session" if owned else "%d Souls · %s" % [def.cost, kind_label],
				def.subtitle_text
			]
		)

	for monster_id in monster_buttons:
		var gate_id: String = str(_soul_gates.get("monster:%s" % str(monster_id), ""))
		if gate_id.is_empty():
			continue
		var monster_card: Button = monster_buttons[monster_id]
		var monster_def: MonsterDef = DataDB.get_monster_def(str(monster_id))
		var unlocked: bool = _soul_vault != null and _soul_vault.is_unlocked(gate_id)
		_apply_gate_to_card(
			monster_card,
			not unlocked,
			"EGG ONLY" if monster_def != null and monster_def.egg_only
			else "%dg" % (0 if monster_def == null else monster_def.cost),
			"" if monster_def == null else monster_def.trait_text
		)
	for trap_id in trap_buttons:
		var trap_gate_id: String = str(_soul_gates.get("trap:%s" % str(trap_id), ""))
		if trap_gate_id.is_empty():
			continue
		var trap_card: Button = trap_buttons[trap_id]
		var trap_def: TrapDef = DataDB.get_trap_def(str(trap_id))
		var trap_unlocked: bool = _soul_vault != null and _soul_vault.is_unlocked(trap_gate_id)
		_apply_gate_to_card(
			trap_card,
			not trap_unlocked,
			"%dg" % DataDB.get_trap_price(str(trap_id)),
			"" if trap_def == null else trap_def.trait_text
		)


## A Souls-locked card stays in the stock list but is dim and cannot be armed.
func _apply_gate_to_card(
	card: Button, locked: bool, unlocked_price: String, effect_text: String
) -> void:
	card.disabled = locked or not _sidebar_visible
	card.modulate = (
		Color(1.0, 1.0, 1.0, 1.0) if not card.disabled
		else Color(1.0, 1.0, 1.0, 0.45)
	)
	var price_label: Label = card.get_node_or_null("Price")
	if price_label != null:
		price_label.text = "SOUL LOCK" if locked else unlocked_price
		price_label.add_theme_color_override("font_color", SOULS if locked else GOLD)
	if locked:
		card.tooltip_text = "%s — locked; unlock it in the SOULS tab with Souls." % effect_text
	else:
		var name_label: Label = card.get_node_or_null("Name")
		card.tooltip_text = "%s — %s" % [
			name_label.text if name_label != null else card.name, effect_text
		]


func _item_effect_line(def: ItemDef) -> String:
	match def.effect:
		ItemDef.EFFECT_ATTACK_MULT:
			return "+%d%% ATK" % roundi((def.value - 1.0) * 100.0)
		ItemDef.EFFECT_INTERVAL_MULT:
			return "-%d%% interval" % roundi((1.0 - def.value) * 100.0)
		ItemDef.EFFECT_MAX_HP_MULT:
			return "+%d%% max HP" % roundi((def.value - 1.0) * 100.0)
		_:
			return "holder lures heroes"


## The Eggs tab: one deterministic offer card for the current level, an
## incubation/reserve count, and the reserve list of already-hatched monsters.
func _build_egg_rows() -> void:
	egg_offer_card = _make_stock_card(
		"egg_offer",
		"No egg offer",
		"—",
		"A fresh offer rolls each level",
		"No egg is available."
	)
	egg_offer_card.name = "EggOfferCard"
	egg_offer_card.disabled = true
	egg_offer_card.pressed.connect(_on_egg_offer_pressed)
	egg_list.add_child(egg_offer_card)

	egg_status_label = _section_label("0 incubating · 0 reserve")
	egg_status_label.name = "EggStatusLabel"
	egg_list.add_child(egg_status_label)

	var reserve_header := _section_label("RESERVE")
	reserve_header.name = "ReserveHeader"
	egg_list.add_child(reserve_header)

	reserve_list = _make_list(egg_list, "ReserveList", 4)
	var empty_label := _small_label("No monsters waiting.", 11, MUTED)
	empty_label.name = "EmptyReserve"
	reserve_list.add_child(empty_label)


## Fills the one offer card. Null clears it (bad data / no eligible row).
func set_egg_offer(def: EggDef) -> void:
	if egg_offer_card == null:
		return
	_egg_offer_id = "" if def == null else def.id
	var name_label: Label = egg_offer_card.get_node_or_null("Name")
	var price_label: Label = egg_offer_card.get_node_or_null("Price")
	var sub_label: Label = egg_offer_card.get_node_or_null("Subtitle")
	if def == null:
		if name_label != null:
			name_label.text = "No egg offer"
		if price_label != null:
			price_label.text = "—"
		if sub_label != null:
			sub_label.text = "A fresh offer rolls each level"
		egg_offer_card.tooltip_text = "No egg is available."
	else:
		if name_label != null:
			name_label.text = def.display_name
		if price_label != null:
			price_label.text = "%dg" % def.price
		if sub_label != null:
			sub_label.text = "Hatches in %s" % def.raids_text()
		egg_offer_card.tooltip_text = "%s — hatches into a %s in %s · %dg" % [
			def.display_name, def.monster_name, def.raids_text(), def.price
		]
	egg_offer_card.disabled = _egg_offer_id.is_empty() or not _sidebar_visible
	egg_offer_card.modulate = (
		Color(1.0, 1.0, 1.0, 1.0) if not egg_offer_card.disabled
		else Color(1.0, 1.0, 1.0, 0.45)
	)
	_apply_card_style(
		egg_offer_card,
		_selected_kind == SELECT_EGG and _egg_offer_id == _selected_egg_id
	)


func set_egg_status(incubating: int, reserve_count: int) -> void:
	if egg_status_label != null:
		egg_status_label.text = "%d incubating · %d reserve" % [incubating, reserve_count]


## Rebuilds the reserve cards. Placement is free, so each card is "READY" and
## the controller turns a card click into a room click.
func set_reserve(monsters: Array[MonsterState]) -> void:
	if reserve_list == null:
		return
	var signature_parts := PackedStringArray()
	for monster in monsters:
		signature_parts.append("0" if monster == null else str(monster.instance_id))
	var signature: String = ",".join(signature_parts)
	if signature == _reserve_signature:
		return
	_reserve_signature = signature
	for child in reserve_list.get_children():
		reserve_list.remove_child(child)
		child.queue_free()
	reserve_buttons.clear()
	if monsters.is_empty():
		var empty_label := _small_label("No monsters waiting.", 11, MUTED)
		empty_label.name = "EmptyReserve"
		reserve_list.add_child(empty_label)
		return
	for monster in monsters:
		if monster == null:
			continue
		var card: Button = _make_stock_card(
			"reserve_%d" % monster.instance_id,
			monster.display_name,
			"READY",
			"%s · %d HP · %d ATK" % [
				monster.role.replace("_", " "), monster.max_hp, monster.attack
			],
			"click an open room to deploy"
		)
		card.name = "Reserve%d" % monster.instance_id
		card.pressed.connect(_on_reserve_pressed.bind(monster.instance_id))
		reserve_list.add_child(card)
		reserve_buttons[monster.instance_id] = card
		card.disabled = not _sidebar_visible
		card.modulate = (
			Color(1.0, 1.0, 1.0, 1.0) if not card.disabled
			else Color(1.0, 1.0, 1.0, 0.45)
		)
		_apply_card_style(
			card,
			_selected_kind == SELECT_RESERVE and _selected_reserve_id == monster.instance_id
		)


func _on_egg_offer_pressed() -> void:
	if not _egg_offer_id.is_empty():
		egg_pressed.emit(_egg_offer_id)


func _on_reserve_pressed(monster_id: int) -> void:
	reserve_pressed.emit(monster_id)


## Shared stock card: name top-left, price top-right, effect/uses below.
func _make_stock_card(
	stock_id: String,
	display_name: String,
	price_text: String,
	subtitle: String,
	tooltip: String
) -> Button:
	var card := Button.new()
	card.name = "%sCard" % display_name.replace(" ", "")
	card.custom_minimum_size = Vector2(0.0, 65.0)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.tooltip_text = "%s — %s" % [display_name, tooltip]

	card.add_child(_small_label_at(display_name, "Name", 10.0, 4.0, 150.0, 20.0, 16, TEXT))
	var price_label: Label = _small_label_at(
		price_text, "Price", 158.0, 5.0, 58.0, 18.0, 14, GOLD
	)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.add_child(price_label)
	var sub_label: Label = _small_label_at(
		subtitle, "Subtitle", 10.0, 25.0, 206.0, 18.0, 11, MUTED
	)
	sub_label.clip_text = true
	card.add_child(sub_label)

	_apply_card_style(card, false)
	return card


func _small_label_at(
	text: String,
	node_name: String,
	x: float,
	y: float,
	width: float,
	height: float,
	font_size: int,
	color: Color
) -> Label:
	var label := _small_label(text, font_size, color)
	label.name = node_name
	label.position = Vector2(x, y)
	label.size = Vector2(width, height)
	return label


func _small_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UI_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Cheapest first, so the sidebar reads as a price ladder; id breaks cost ties.
func _monster_ids_by_cost(defs: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for def_id in defs:
		ids.append(str(def_id))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var a_def: MonsterDef = defs[a]
		var b_def: MonsterDef = defs[b]
		if a_def.cost == b_def.cost:
			return a < b
		return a_def.cost < b_def.cost
	)
	return ids


func _make_card(def_id: String, hotkey: String) -> Button:
	var def: MonsterDef = DataDB.get_monster_def(def_id)
	var display_name: String = def_id.capitalize() if def == null else def.display_name
	var cost: int = -1 if def == null else def.cost
	var egg_only: bool = def != null and def.egg_only
	if egg_only:
		_egg_only_ids[def_id] = true

	var card := Button.new()
	card.name = "%sCard" % display_name.replace(" ", "")
	card.custom_minimum_size = Vector2(0.0, CARD_HEIGHT)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.disabled = egg_only
	card.pressed.connect(func() -> void: monster_pressed.emit(def_id))
	if def != null:
		var role_text: String = def.role.replace("_", " ")
		var regen_text: String = ""
		if def.regen > 0.0:
			regen_text = " · %.1f HP/s" % def.regen
		card.tooltip_text = "%s — %s · %s%s" % [
			display_name, role_text, "egg-only" if egg_only else "%dg" % cost,
			regen_text,
		]

	var has_hotkey: bool = not hotkey.is_empty()
	var text_left: float = 46.0 if has_hotkey else 14.0
	var text_width: float = 150.0 if has_hotkey else 176.0
	if has_hotkey:
		var chip := Panel.new()
		chip.name = "Hotkey"
		chip.position = Vector2(8.0, 15.0)
		chip.size = Vector2(28.0, 26.0)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel", _style(CHIP_FILL, PANEL_EDGE, 1))
		card.add_child(chip)

		var key_label := Label.new()
		key_label.name = "Key"
		key_label.text = hotkey
		key_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key_label.add_theme_font_override("font", UI_FONT)
		key_label.add_theme_font_size_override("font_size", 15)
		key_label.add_theme_color_override("font_color", GOLD)
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(key_label)

	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = display_name
	name_label.position = Vector2(text_left, 6.0)
	name_label.size = Vector2(text_width, 24.0)
	name_label.add_theme_font_override("font", UI_FONT)
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.add_theme_color_override("font_color", TEXT)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(name_label)

	var price_label := Label.new()
	price_label.name = "Price"
	price_label.text = "EGG ONLY" if egg_only else "%dg" % cost
	price_label.position = Vector2(text_left, 29.0)
	price_label.size = Vector2(text_width, 18.0)
	price_label.add_theme_font_override("font", UI_FONT)
	price_label.add_theme_font_size_override("font_size", 13)
	price_label.add_theme_color_override("font_color", MUTED)
	price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(price_label)

	monster_buttons[def_id] = card
	return card


func _apply_card_style(card: Button, selected: bool) -> void:
	var fill: Color = GOLD if selected else CARD_FILL
	var hover: Color = GOLD_HOVER if selected else CARD_HOVER
	var edge: Color = GOLD_HOVER if selected else PANEL_EDGE
	card.add_theme_stylebox_override("normal", _style(fill, edge, 2))
	card.add_theme_stylebox_override("hover", _style(hover, edge, 2))
	card.add_theme_stylebox_override("pressed", _style(fill.darkened(0.12), edge, 2))
	card.add_theme_stylebox_override("disabled", _style(DISABLED_FILL, DISABLED_EDGE, 1))

	var name_label: Label = card.get_node_or_null("Name")
	if name_label != null:
		name_label.add_theme_color_override("font_color", INK if selected else TEXT)
	var price_label: Label = card.get_node_or_null("Price")
	if price_label != null:
		price_label.add_theme_color_override("font_color", INK_MUTED if selected else MUTED)
	var subtitle_label: Label = card.get_node_or_null("Subtitle")
	if subtitle_label != null:
		subtitle_label.add_theme_color_override("font_color", INK_MUTED if selected else MUTED)

	var chip: Panel = card.get_node_or_null("Hotkey")
	if chip == null:
		return
	chip.add_theme_stylebox_override("panel", _style(
		Color(0.0, 0.0, 0.0, 0.18) if selected else CHIP_FILL,
		INK if selected else PANEL_EDGE,
		1
	))
	var key_label: Label = chip.get_node_or_null("Key")
	if key_label != null:
		key_label.add_theme_color_override("font_color", INK if selected else GOLD)


func _make_button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", UI_FONT)
	button.add_theme_font_size_override("font_size", 18 if primary else 14)
	button.add_theme_color_override("font_color", INK if primary else TEXT)
	button.add_theme_color_override("font_hover_color", INK if primary else GOLD)
	button.add_theme_color_override("font_pressed_color", INK if primary else GOLD)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fill: Color = GOLD if primary else CARD_FILL
	var edge: Color = INK if primary else PANEL_EDGE
	button.add_theme_stylebox_override("normal", _style(fill, edge, 2))
	button.add_theme_stylebox_override(
		"hover", _style(GOLD_HOVER if primary else CARD_HOVER, edge, 2)
	)
	button.add_theme_stylebox_override("pressed", _style(fill.darkened(0.12), edge, 2))
	button.add_theme_stylebox_override(
		"disabled", _style(DISABLED_FILL, DISABLED_EDGE, 1)
	)
	return button


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UI_FONT)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", GOLD)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_panel(
	parent: Control, rect: Rect2, fill: Color, edge: Color, border: int
) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _style(fill, edge, border))
	parent.add_child(panel)
	return panel


func _make_label(
	parent: Control,
	text: String,
	position: Vector2,
	size: Vector2,
	font_size: int,
	color: Color
) -> Label:
	var label := Label.new()
	label.text = text
	label.position = position
	label.size = size
	label.add_theme_font_override("font", UI_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _style(fill: Color, edge: Color, border: int, radius: int = 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	return style
