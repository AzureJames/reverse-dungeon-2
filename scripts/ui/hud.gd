class_name HUD
extends Control

## The contained on-screen HUD (§13 PLAN.md). One script owns every panel,
## card, and button; the controller feeds it run state through small setters
## and listens to its signals. Nothing else touches raw Label nodes.
##
## The layout is deliberately sparse — a combined Hoard + Souls plate, a phase
## chip, a tabbed store sidebar on the right, and one short status strip
## bottom-left.
## The sidebar is the one store UI: it stays on the board in BUILD, including
## the post-raid lap (no separate store phase or scene switch). Its Monsters tab
## scrolls the full roster cheapest-first; each row offers Buy Monster and Buy
## Egg sub-buttons inline to the right of the title (Dragon Whelp is Buy Egg
## only); no numeric hotkey chips are drawn. Hovering Buy Egg expands a short
## fragile/incubation/no-refund/no-hatch warning beneath the row; the count and free reserve
## Traps and Items are the other two tabs. Souls-gated stock stays in its normal
## Monsters/Traps tab: its first click spends Souls on a permanent session unlock
## and its next click arms the ordinary gold purchase. A separate UNLOCKS layer
## (not a tab) holds the session-wide unlock cards plus the shareable seed card;
## the top-left Souls plate and run-end award stay visible either way.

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
signal endless_pressed()
signal speed_pressed()
signal music_pressed()
signal debug_jump_pressed()
signal debug_endless_pressed()
signal debug_save_load_pressed()
signal debug_save_clear_pressed()
signal menu_continue_pressed()
signal menu_new_game_pressed()
signal menu_quit_pressed()

const UI_FONT = preload("res://MedievalSharp-Regular.ttf")
## The imported MedievalSharp face renders at 2x oversampling; the HUD's
## serif body face matches it so 12px+ copy stays crisp without rescaling UI. sans 3x oversampled
const BODY_FONT_OVERSAMPLING: float = 2.0
## Every visible UI label and button uses the monster-row body text size as its
## floor. The helper is dependency-free so early-loaded views share one number;
## hidden metadata labels are exempt and no build or sim rule reads it.
const UI_TEXT := preload("res://scripts/ui/ui_text.gd")
const MIN_TEXT_SIZE: int = UI_TEXT.MIN_SIZE
const TAB_MONSTERS: String = "monsters"
const TAB_TRAPS: String = "traps"
const TAB_ITEMS: String = "items"
const SELECT_NONE: String = ""
const SELECT_MONSTER: String = "monster"
const SELECT_TRAP: String = "trap"
const SELECT_ITEM: String = "item"
const SELECT_EGG: String = "egg"
const SELECT_RESERVE: String = "reserve"
const SELECT_LOCK: String = "lock"

## Sidebar icons come from the existing CC0 34x34 pack and display at 32px with
## nearest filtering. Small tab chips sit above their labels; stock icons sit at
## the far right of trap/item cards, and a monster icon leads its row title.
## Presentation only.
const ICON_ROOT: String = "res://496_RPG_icons_cc0/"
const ICON_SIZE: float = 32.0
const UI_SFX_CLICK: String = "res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav"
const UI_SFX_TAB: String = "res://rpg_sound_pack/RPG Sound Pack/interface/interface2.wav"
const UI_SFX_CONFIRM: String = "res://rpg_sound_pack/RPG Sound Pack/interface/interface3.wav"
const UI_SFX_SOFT: String = "res://rpg_sound_pack/RPG Sound Pack/interface/interface4.wav"
## Tab chips are stacked above the 12px labels so three tabs still fit 244px.
const TAB_ICON_SIZE: float = 14.0
const TAB_ICON_TOP: float = 2.0
const TAB_HEIGHT: float = 46.0
const TAB_ICON_FILES: Dictionary = {
	TAB_MONSTERS: "Ac_Medal04.png",
	TAB_TRAPS: "I_Crystal03.png",
	TAB_ITEMS: "S_Buff12.png",
}
## Monsters-tab egg section copy. Eggs sit between direct stock and UNLOCKABLE,
## so the description stays short and reads as a section subtitle.
const EGG_SECTION_DESCRIPTION: String = (
	"Place in room and keep them safe till they hatch!"
)
## Highlighted per-card discount banner on egg rows: bright yellow fill, dark ink
## text, showing the real percent off from economy.egg_price_percent and the
## original monster price. Presentation only.
const EGG_DISCOUNT_FILL: Color = Color(1.0, 0.84, 0.16, 1.0)
const EGG_DISCOUNT_EDGE: Color = Color(0.74, 0.50, 0.05, 1.0)
const EGG_DISCOUNT_INK: Color = Color(0.16, 0.09, 0.01, 1.0)
const STOCK_ICON_INSET: float = 6.0
const STOCK_ICON_NAME_WIDTH: float = 100.0
const STOCK_ICON_PRICE_WIDTH: float = 60.0
const STOCK_ICON_TEXT_WIDTH: float = 164.0
## Gap left between icon-card copy and the 32px chip. The price is anchored to
## this column so a scrollbar taking width from the card cannot push "10 SOULS"
## under the icon.
const STOCK_ICON_TEXT_GAP: float = 4.0
## Label.TRIM_ELLIPSIS keeps long stock names inside the icon-free column; the
## full name stays in the card tooltip and in the Label's text.
const TEXT_TRIM_ELLIPSIS: int = 3
const MONSTER_ICON_GAP: float = 5.0
const STOCK_ICON_FILES: Dictionary = {
	"lock": "I_Key02.png",
	"spike_pit": "S_Earth03.png",
	"choke_vent": "S_Wind01.png",
	"boulder": "I_Rock03.png",
	"gas_vent": "S_Poison05.png",
	"silent_maw": "I_Fang.png",
	"skullsplitter": "W_Axe001.png",
	"poisoned_spike_maze": "S_Poison02.png",
	"mine": "I_GoldBar.png",
	"hero_bait": "I_C_Cheese.png",
	"combat_lure": "I_Scroll02.png",
	"whetstone": "W_Sword001.png",
	"master_whetstone": "W_Sword002.png",
	"quickening_charm": "I_Feather01.png",
	"master_quickening_charm": "I_Feather02.png",
	"vitality_totem": "P_Medicine01.png",
	"master_vitality_totem": "P_Medicine02.png",
}
## New item chips are keyed by their data display name, so a rename can pick a
## different picture without renumbering the stock id. Existing rows still fall
## back to the id-keyed table above. All files come from the credited CC0 pack.
const ITEM_ICON_FILES_BY_NAME: Dictionary = {
	"Crab Armor": "A_Armour01.png",
	"Spellbook": "W_Book07.png",
	"Brimstone Flames": "S_Fire01.png",
	"Vampire Pentagram": "S_Magic01.png",
	"Glass Cannon": "I_Cannon01.png",
	"Thirsting Collar": "Ac_Necklace01.png",
	"Light Prism": "I_Crystal02.png",
}
const MONSTER_ICON_FILES: Dictionary = {
	"slime": "P_Green03.png",
	"bat": "I_BatWing.png",
	"skeleton": "E_Bones02.png",
	"goblin": "I_Eye.png",
	"spider": "I_ScorpionClaw.png",
	"zombie": "E_Bones03.png",
	"seer": "S_Shadow07.png",
	"golem": "I_Rock05.png",
	"mimic": "I_Chest01.png",
	"dragon_whelp": "S_Fire05.png",
	"blue_dragon": "S_Ice05.png",
	"shaman": "W_Staff03.png",
	"imp": "S_Shadow12.png",
	"magician": "W_Book01.png",
	"goblin_chief": "W_Fist003.png"
}

const INK: Color = Color(0.10, 0.07, 0.03, 1.0)
const INK_MUTED: Color = Color(0.30, 0.22, 0.12, 0.95)
## Store body and body-highlight font tones, lifted two brightness steps
## (+0.10 per step, clamped) for contrast against the dark card fill.
const TEXT: Color = Color(1.0, 1.0, 1.0, 1.0)
const MUTED: Color = Color(0.88, 0.85, 0.78, 1.0)
const GOLD: Color = Color(1.0, 0.82, 0.30, 1.0)
const GOLD_HOVER: Color = Color(1.0, 0.90, 0.52, 1.0)
const PANEL_FILL: Color = Color(0.07, 0.055, 0.045, 0.94)
const PANEL_EDGE: Color = Color(0.42, 0.33, 0.20, 1.0)
const CARD_FILL: Color = Color(0.11, 0.085, 0.06, 0.96)
const CARD_HOVER: Color = Color(0.17, 0.13, 0.09, 0.98)
const TAB_HOVER: Color = Color(0.14, 0.11, 0.085, 1.0)
const PHASE_BUILD: Color = Color(0.32, 0.78, 0.46, 1.0)
const PHASE_RAID: Color = Color(0.94, 0.38, 0.30, 1.0)
const PHASE_RESULTS: Color = Color(0.92, 0.74, 0.26, 1.0)
const PHASE_IDLE: Color = Color(0.55, 0.55, 0.55, 1.0)
const SOULS: Color = Color(0.72, 0.60, 1.0, 1.0)
## Roster keyword pills are the only colour on a card besides its price: pierce
## reads warm bronze, ranged reads cool steel. Presentation only.
const PIERCE_TEXT: Color = Color(1.0, 0.74, 0.38, 1.0)
const PIERCE_FILL: Color = Color(0.22, 0.12, 0.05, 0.92)
const PIERCE_EDGE: Color = Color(0.62, 0.40, 0.18, 1.0)
const RANGED_TEXT: Color = Color(0.66, 0.84, 1.0, 1.0)
const RANGED_FILL: Color = Color(0.06, 0.12, 0.20, 0.92)
const RANGED_EDGE: Color = Color(0.28, 0.45, 0.62, 1.0)
const MULTI_TARGET_TEXT: Color = Color(0.72, 0.92, 0.62, 1.0)
const MULTI_TARGET_FILL: Color = Color(0.10, 0.18, 0.08, 0.92)
const MULTI_TARGET_EDGE: Color = Color(0.34, 0.58, 0.28, 1.0)
const UNDETECTABLE_TEXT: Color = Color(0.78, 0.72, 1.0, 1.0)
const UNDETECTABLE_FILL: Color = Color(0.12, 0.10, 0.22, 0.92)
const UNDETECTABLE_EDGE: Color = Color(0.42, 0.36, 0.68, 1.0)
const DISABLED_FILL: Color = Color(0.14, 0.13, 0.12, 0.9)
const DISABLED_EDGE: Color = Color(0.30, 0.29, 0.27, 1.0)
## One enabled/disabled tint shared by every stock card across the stock tabs.
const CARD_ENABLED_MODULATE: Color = Color(1.0, 1.0, 1.0, 1.0)
const CARD_DISABLED_MODULATE: Color = Color(1.0, 1.0, 1.0, 0.45)

const CARD_HEIGHT: float = 48.0
## Every roster card stacks a 48px title row (32px monster chip, name, gold
## price), two 12px stat lines, optional PIERCE/RANGED keyword pills, then the
## roster description at +1 text size. Heights are computed per card so the pill
## row cannot overlap the next card.
const MONSTER_STAT_TOP: float = CARD_HEIGHT + 6.0
const MONSTER_STAT_LINE_HEIGHT: float = 15.0
const MONSTER_TAG_HEIGHT: float = 18.0
## The description box keeps two 13px lines plus slack; the roster copy is short.
const MONSTER_DESCRIPTION_HEIGHT: float = 39.0
const MONSTER_CARD_BOTTOM_PAD: float = 4.0
## Egg rows keep a bright discount banner under the title row, then one stat
## line and the description. Reserved heights keep the banner off the stats.
const EGG_DISCOUNT_TOP: float = CARD_HEIGHT + 4.0
const EGG_DISCOUNT_HEIGHT: float = 20.0
const EGG_STAT_TOP: float = EGG_DISCOUNT_TOP + EGG_DISCOUNT_HEIGHT + 4.0
const EGG_DESCRIPTION_HEIGHT: float = 39.0
## The hover-expanded Buy Egg warning is three short lines; it is a list child,
## so showing it pushes the next egg card down instead of covering it.
const EGG_DETAIL_HEIGHT: float = 44.0
## The lock card gets the same hover-expanded treatment in the Traps tab.
const LOCK_DETAIL_HEIGHT: float = 56.0

## Hoard plate juice: income flashes green, theft flashes red and shakes, and a
## near-empty Hoard pulses red until it recovers. Presentation-only.
const HOARD_DANGER_GOLD: int = 20
const HOARD_FLASH_SECONDS: float = 0.35
const HOARD_PANEL_X: float = 14.0
const HOARD_SHAKE_PX: float = 3.0
const HOARD_DANGER_COLOR: Color = Color(0.95, 0.28, 0.22, 1.0)
const HOARD_GAIN_COLOR: Color = Color(0.35, 0.9, 0.45, 1.0)
const HOARD_LOSS_COLOR: Color = Color(1.0, 0.32, 0.24, 1.0)

## One-shot centre-screen onboarding cards. They are presentation-only: the
## controller picks the key/moment, the HUD owns the copy widget and fade.
const TUTORIAL_SECONDS: float = 7.0
const TUTORIAL_FADE_SECONDS: float = 0.25
## Overlapping triggers wait their turn instead of cutting off the live card.
const TUTORIAL_GAP_SECONDS: float = 0.35
const TUTORIAL_WIDTH: float = 560.0
const TUTORIAL_HEIGHT: float = 108.0
const TUTORIAL_FILL: Color = Color(0.07, 0.055, 0.045, 0.96)

## Results / transition juice. All centre-screen widgets are built once, hidden
## by default, and driven by ResultsFx helpers; no build or raid rule reads them.
const RESULTS_PANEL_WIDTH: float = 384.0
const RESULTS_PANEL_HEIGHT: float = 168.0
const RESULTS_ROW_HEIGHT: float = 26.0
const LEVEL_BANNER_SIZE: int = 34
const AWARD_CARD_WIDTH: float = 348.0
const AWARD_CARD_HEIGHT: float = 108.0
## Run-end call to action sits just below the Souls award card. NEW RUN is
## always offered; ENDLESS MODE only appears on VICTORY. The sidebar hides at
## RUN_END, so both buttons live at HUD level, not in a tab.
const RESTART_BUTTON_WIDTH: float = 220.0
const RESTART_BUTTON_HEIGHT: float = 48.0
const RESTART_BUTTON_GAP_Y: float = 70.0
const RUN_END_BUTTON_GAP_X: float = 12.0
## Tiny dev control tucked under the phase chip. It is deliberately compact;
## its label still uses the shared 12px visible-text floor. The MedievalSharp
## line box gives a 31px minimum height at that floor, so the nominal bound is 32.
const DEBUG_BUTTON_WIDTH: float = 78.0
const MUSIC_BUTTON_WIDTH: float = 30.0
const DEBUG_ENDLESS_BUTTON_WIDTH: float = 116.0
const DEBUG_SAVE_BUTTON_WIDTH: float = 56.0
const DEBUG_BUTTON_HEIGHT: float = 32.0
const DEBUG_BUTTON_ROW_GAP: float = 4.0
## The fast-forward control always sits at the top of that stack, so the dev rows
## begin one button below it. It is visible in every phase, independent of F1.
const SPEED_BUTTON_Y: float = 112.0
const DEBUG_ROW_ONE_Y: float = SPEED_BUTTON_Y + DEBUG_BUTTON_HEIGHT + DEBUG_BUTTON_ROW_GAP
const SPEED_ICON_MUTED: Color = Color(0.58, 0.54, 0.46, 1.0)

## Tab switch wipe: a thin gold band sweeps across the sidebar while the new tab
## fades up. The tab swap itself is already done; this is presentation-only.
const SIDEBAR_WIDTH: float = 244.0
const TAB_WIPE_WIDTH: float = 24.0
const TAB_WIPE_SECONDS: float = 0.18
const TAB_FADE_START: float = 0.35
const TAB_WIPE_COLOR: Color = Color(1.0, 0.86, 0.45, 0.30)

## Stock card hover: a 2px lift plus a warm gold edge/shadow. Buttons already
## have a built-in hover style; roster rows are Panels and swap their panel style.
const CARD_HOVER_LIFT_PX: float = 2.0
const CARD_LIFT_SECONDS: float = 0.12
const CARD_GLOW_COLOR: Color = Color(1.0, 0.82, 0.30, 0.45)

## Selected-card sheen: a soft gold band loops across the one selected card.
## It is a child overlay on the already-selected Button; selection rules never
## read it.
const SHEEN_WIDTH: float = 52.0
const SHEEN_SECONDS: float = 1.6
const SHEEN_ALPHA: float = 0.55

## Button press squash: a brief downward compress on Buy Monster/Buy Egg and the
## START NEXT WAVE action. The press handlers still own every rule.
const BUTTON_SQUASH_X: float = 0.96
const BUTTON_SQUASH_Y: float = 0.92
const BUTTON_SQUASH_DOWN_SECONDS: float = 0.05
const BUTTON_SQUASH_UP_SECONDS: float = 0.09

## Hatched reserve gold border: a monster in the reserve has actually hatched,
## so its card carries a gold rim to read as earned rather than purchasable.
const HATCH_BORDER_COLOR: Color = Color(1.0, 0.84, 0.32, 1.0)
const HATCH_BORDER_WIDTH: int = 3

## Hatch reveal delay: the reserve pop and HATCHED MONSTERS! entrance wait this
## long before starting, so the gold-bordered card is visible first (and the beat
## lands just after the RESULTS -> BUILD board fade). Presentation-only.
const HATCH_REVEAL_DELAY_SECONDS: float = 0.5

## Reserve pop: a newly hatched reserve card scales in with a small overshoot.
const RESERVE_POP_SECONDS: float = 0.28
const RESERVE_POP_START: Vector2 = Vector2(0.62, 0.62)

## Hatched header entrance: the HATCHED MONSTERS! label slides down from just
## above its laid-out spot and fades up when the first reserve appears.
const HATCHED_HEADER_DROP_SECONDS: float = 0.3
const HATCHED_HEADER_DROP_OFFSET: float = -12.0

## Egg status pulse: the incubation line swells briefly when a raid hatches eggs.
const EGG_STATUS_PULSE_SECONDS: float = 0.36
const EGG_STATUS_PULSE_SCALE: Vector2 = Vector2(1.14, 1.14)

## Souls count-up: a run-end award rolls the HUD total upward instead of snapping.
const SOULS_ROLL_SECONDS: float = 0.7

## Seed copy flash: the COPY button flashes and the card briefly reads COPIED.
const SEED_COPY_FLASH_SECONDS: float = 0.8
const SEED_COPY_FLASH_COLOR: Color = Color(0.72, 0.60, 1.0, 1.0)

var gold_label: Label
var hoard_panel: Panel
var hoard_style: StyleBoxFlat
var souls_label: Label
var status_label: Label
## The status strip shows the normal feed unless a live monster hover supplies a
## stat line; leaving the token restores the last regular status message.
var _base_status_text: String = ""
var _hover_status_text: String = ""
var help_label: Label
var tutorial_blocker: Control
var tutorial_panel: Panel
var tutorial_title: Label
var tutorial_body: Label
var phase_label: Label
var store_level_label: Label
var action_button: Button
var new_run_button: Button
var endless_button: Button
var speed_button: Button
var speed_multiplier: float = 1.0
var _speed_icon_polys: Array[Polygon2D] = []
var music_button: Button
var _music_muted: bool = false
var debug_button: Button
var debug_endless_button: Button
var debug_save_load_button: Button
var debug_save_clear_button: Button
## Dev rows are hidden until the controller's F1 toggle reveals them.
var debug_visible: bool = false

## RESULTS beat widgets: a four-stat ticker panel, the LEVEL slam banner, and a
## run-end Souls award card. Built once, hidden until the controller feeds them.
var results_panel: Panel
var results_value_labels: Array[Label] = []
var results_prompt_label: Label
var level_banner: Label
var award_panel: Panel
var award_label: Label

## Start menu overlay (shown on boot). Reuses the same UI styling as other panels.
var start_menu_blocker: Control
var start_menu_panel: Panel
var menu_continue_button: Button
var credits_panel: Panel

## def_id -> the visible Buy Monster card. The card itself is the purchase
## button; no separate Buy Monster control lives on the row.
var monster_rows: Dictionary = {}
var monster_buttons: Dictionary = {}
var monster_egg_buttons: Dictionary = {}
## def_id -> roster description label under the stat lines and keyword pills.
var monster_descriptions: Dictionary = {}
## def_id -> 32px CC0 icon on the left of the card title row.
var monster_icons: Dictionary = {}
## def_id -> the visible gold price label in the card title row. A Souls gate
## recolours it into the purple Souls price.
var monster_price_labels: Dictionary = {}
## def_id -> hover-only warning label beneath the Buy Egg button. It expands the
## row to spell out the fragile/incubation/no-refund/no-hatch gamble (§7 PLAN.md).
var monster_egg_details: Dictionary = {}
## trap_id / item_id -> Button. Stock cards share the "Name"/"Price"/"Subtitle"
## child layout so one style pass can highlight any selection.
var trap_buttons: Dictionary = {}
var trap_price_labels: Dictionary = {}
var item_buttons: Dictionary = {}
## The one lock + key card in the Traps tab.
var lock_button: Button
## Hover-only sibling label under the lock card: the two-click placement and the
## free-marker/wizard-pick consequences, mirroring the Buy Egg warning.
var lock_detail_label: Label

## Egg section inside the Monsters tab: a short explanation, the incubation
## line, a BUY EGGS divider, and one Buy Egg card per egg row. It sits between
## direct stock and UNLOCKABLE. The incubation/reserve status line counts eggs
## still incubating in rooms and hatched monsters waiting at the top of the tab.
var egg_description_label: Label
var egg_status_label: Label
## Hatched reserve at the top of the Monsters tab: only appears once something
## has actually hatched. Cards are keyed by MonsterState.instance_id and deploy
## for free. The section is hidden (with no layout gap) while empty.
var reserve_section: VBoxContainer
var reserve_header: Label
var reserve_list: VBoxContainer
var monsters_header: Label
var reserve_buttons: Dictionary = {}

## The three merged store tabs, keyed by TAB_* id. [member _tab] is visible.
## UNLOCKS sits on its own row below the three stock tabs.
var tab_buttons: Dictionary = {}
var trap_list: VBoxContainer
var items_list: VBoxContainer
var egg_list: VBoxContainer
## Souls vault layer: one card per unlock plus a seed/outcome readout. This is a
## drawer toggled by [member unlock_layer_button], never a fourth store tab.
var soul_buttons: Dictionary = {}
var soul_list: VBoxContainer
var soul_status_label: Label
var seed_card_label: Label
var last_run_label: Label
var seed_copy_button: Button
var saved_totals_label: Label
var unlock_layer_button: Button

var _selected_kind: String = SELECT_NONE
var _selected_monster_id: String = ""
var _selected_trap_id: String = ""
var _selected_item_id: String = ""
var _selected_egg_id: String = ""
var _selected_reserve_id: int = -1
var _phase_panel: Panel
var _sidebar: Panel
var _card_scroll: ScrollContainer
var _trap_scroll: ScrollContainer
var _items_scroll: ScrollContainer
var _soul_scroll: ScrollContainer
var _tab: String = TAB_MONSTERS
## The UNLOCKS drawer starts closed. It is presentation-only: the top-left Souls
## plate, run-end award, vault purchases and Souls-gated stock work without it.
var _soul_layer_open: bool = false
var _soul_vault: SoulVault = null
var _soul_balance: int = 0
var _level: int = 1
## "kind:ref_id" -> unlock id, so gated stock cards can show their Souls price.
var _soul_gates: Dictionary = {}
var _reserve_signature: String = "<unset>"
## instance ids already shown in the reserve; only genuinely new cards pop.
var _known_reserve_ids: Dictionary = {}
var _reserve_pop_tweens: Dictionary = {}
## Presentation-only HATCHED MONSTERS! header drop. The base y is captured when
## the first hatch arrives so a later empty/refresh reset restores the exact spot.
var _hatched_header_tween: Tween = null
var _hatched_header_base_y: float = 0.0
var _hatched_header_has_base: bool = false
var _egg_status_pulse_tween: Tween = null
var _souls_roll_tween: Tween = null
var _souls_roll_target: int = 0
## The seed shown on the card, and the one captured when COPY starts flashing.
## A fresh run mid-flash must not swap in a seed whose last-run card still shows
## the previous run's outcome.
var _seed_card_seed: int = 0
var _seed_copy_seed: int = 0
var _seed_copy_tween: Tween = null
var _seed_copy_active: bool = false
## Results/transition tween handles and the ticker targets they animate toward.
var _results_ticker_tween: Tween = null
var _results_targets: Dictionary = {}
var _level_banner_tween: Tween = null
var _award_tween: Tween = null
var _victory_pulse_tween: Tween = null
var _sidebar_visible: bool = true
var _seen_tutorials: Dictionary = {}
var _tutorial_queue: Array[Dictionary] = []
var _tutorial_active: bool = false
var _tutorial_tween: Tween = null
var _tutorial_gap_tween: Tween = null
## The ULT ring/bar owns screen centre while it is live. Queued hints wait, so
## a 0.35 s inter-card gap can never drop a banner over the circle text.
var _tutorials_paused: bool = false
var _tab_wipe: ColorRect = null
var _tab_tween: Tween = null
## instance id -> tween/base y for the presentation-only card hover lift.
var _card_lift_tweens: Dictionary = {}
var _card_lift_bases: Dictionary = {}
var _selected_sheen_card: Button = null
var _sheen_tween: Tween = null
var _button_squash_tweens: Dictionary = {}
var _hoard_tween: Tween = null
var _hoard_danger: bool = false
var _body_font: Font = null


func _ready() -> void:
	_ensure_body_font()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hoard()
	_build_phase_chip()
	_build_speed_button()
	_build_music_button()
	_build_debug_buttons()
	_build_status_strip()
	_build_sidebar()
	_build_tutorial()
	_build_results()
	_build_start_menu()


func _ensure_body_font() -> void:
	if _body_font != null:
		return
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Times New Roman", "Times New Roman MT", "Georgia", "Noto Serif", "serif"
	])
	font.oversampling = BODY_FONT_OVERSAMPLING
	_body_font = font


func _get_body_font() -> Font:
	_ensure_body_font()
	return _body_font


## Public facade for the shared floor. Views call UI_TEXT directly so they can
## compile before the HUD and its autoload-dependent methods are available.
static func text_size(size: int) -> int:
	return UI_TEXT.clamp_size(size)


# --- Public API -------------------------------------------------------------


func set_hoard(gold: int) -> void:
	if gold_label != null:
		gold_label.text = "%dg" % gold
	var danger: bool = gold <= HOARD_DANGER_GOLD
	if danger == _hoard_danger:
		return
	_hoard_danger = danger
	if danger:
		_start_hoard_danger()
	elif hoard_style != null:
		_stop_hoard_tween()
		hoard_style.border_color = PANEL_EDGE


## Screen-space anchor for coin VFX flying into the combined Hoard plate.
func hoard_screen_position() -> Vector2:
	if gold_label == null:
		return Vector2.ZERO
	return gold_label.get_global_rect().get_center()


## Screen-space anchor for the deploy arrow that flies a reserve monster to the
## room it is deployed into. ZERO when that reserve card is not on screen.
func reserve_card_screen_position(monster_id: int) -> Vector2:
	var card: Button = reserve_buttons.get(monster_id, null)
	if card == null or not is_instance_valid(card) or not card.visible:
		return Vector2.ZERO
	return card.get_global_rect().get_center()


## Income flashes the plate green; theft flashes red and gives it a tiny shake.
## The flash is set immediately so it reads even at 30 Hz, then eases back.
func pulse_hoard(positive: bool) -> void:
	if hoard_style == null:
		return
	_stop_hoard_tween()
	var flash: Color = HOARD_GAIN_COLOR if positive else HOARD_LOSS_COLOR
	hoard_style.border_color = flash
	if gold_label != null:
		gold_label.modulate = flash
	_hoard_tween = create_tween().set_parallel(true)
	_hoard_tween.tween_property(
		hoard_style, "border_color", _resting_hoard_border(), HOARD_FLASH_SECONDS
	)
	if gold_label != null:
		_hoard_tween.tween_property(
			gold_label, "modulate", Color(1.0, 1.0, 1.0, 1.0), HOARD_FLASH_SECONDS
		)
	if not positive and hoard_panel != null:
		_hoard_tween.tween_property(
			hoard_panel, "position:x", HOARD_PANEL_X + HOARD_SHAKE_PX, 0.05
		)
		_hoard_tween.tween_property(
			hoard_panel, "position:x", HOARD_PANEL_X - HOARD_SHAKE_PX, 0.05
		).set_delay(0.05)
		_hoard_tween.tween_property(
			hoard_panel, "position:x", HOARD_PANEL_X, 0.06
		).set_delay(0.10)
	# Chain the callback after the flash/shake step; in parallel it fires at t=0
	# and a danger pulse would kill the flash tween before it restores color.
	_hoard_tween.chain().tween_callback(_after_hoard_pulse)


func _resting_hoard_border() -> Color:
	return HOARD_DANGER_COLOR if _hoard_danger else PANEL_EDGE


func _start_hoard_danger() -> void:
	if hoard_style == null:
		return
	_stop_hoard_tween()
	hoard_style.border_color = HOARD_DANGER_COLOR
	_hoard_tween = create_tween().set_loops()
	_hoard_tween.tween_property(hoard_style, "border_color", PANEL_EDGE, 0.45)
	_hoard_tween.tween_property(hoard_style, "border_color", HOARD_DANGER_COLOR, 0.45)


func _after_hoard_pulse() -> void:
	if _hoard_danger and hoard_style != null:
		_start_hoard_danger()


func _stop_hoard_tween() -> void:
	if _hoard_tween != null and _hoard_tween.is_valid():
		_hoard_tween.kill()
	_hoard_tween = null
	# An interrupted shake must not become the origin of the next one.
	if hoard_panel != null:
		hoard_panel.position.x = HOARD_PANEL_X


func set_souls(souls: int) -> void:
	var next_balance: int = maxi(souls, 0)
	# A refresh during the run-end roll already knows the banked total; snapping
	# it here would only cut the count-up short. Once the phase leaves RUN_END the
	# roll is stale (a fresh run still carries the same total), so cancel it.
	if (
		GameState.phase == GameState.Phase.RUN_END
		and _souls_roll_tween != null
		and _souls_roll_tween.is_valid()
		and next_balance == _soul_balance
		and next_balance == _souls_roll_target
	):
		_refresh_soul_cards()
		return
	_soul_balance = next_balance
	# An explicit update (a purchase, a fresh run) cancels any in-flight roll so
	# a stale animation can never overwrite the real total.
	if _souls_roll_tween != null and _souls_roll_tween.is_valid():
		_souls_roll_tween.kill()
	_souls_roll_tween = null
	_set_visible_souls(float(_soul_balance))
	_refresh_soul_cards()


## Presentation-only run-end count-up. The controller supplies the pre-award and
## post-award totals from [member GameState.last_souls_award], so no rule reads
## this animation; only the HUD plate's text changes.
func roll_souls(from: int, to: int) -> void:
	if souls_label == null or to <= from:
		return
	if _souls_roll_tween != null and _souls_roll_tween.is_valid():
		_souls_roll_tween.kill()
	_souls_roll_tween = null
	_souls_roll_target = maxi(to, 0)
	# Show the starting total this frame; tween_method only steps next frame.
	_set_visible_souls(float(maxi(from, 0)))
	_souls_roll_tween = create_tween()
	_souls_roll_tween.tween_method(
		_set_visible_souls, float(maxi(from, 0)), float(_souls_roll_target), SOULS_ROLL_SECONDS
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_souls_roll_tween.tween_callback(_finish_souls_roll)


func _set_visible_souls(value: float) -> void:
	if souls_label != null:
		souls_label.text = "SOULS · %d" % roundi(value)


func _finish_souls_roll() -> void:
	_set_visible_souls(float(_souls_roll_target))
	_souls_roll_tween = null


## Feeds the UNLOCKS layer its session unlocks and the run's shareable seed card.
func set_soul_vault(
	vault: SoulVault, souls: int, run_seed: int, last_reason: String, last_award: int
) -> void:
	_soul_vault = vault
	_soul_balance = maxi(souls, 0)
	_seed_card_seed = maxi(run_seed, 0)
	if seed_card_label != null and not _seed_copy_active:
		# While COPIED is showing, the flash owns the label; a routine refresh
		# must not snap it back to the seed text mid-animation.
		seed_card_label.text = "SEED · %d" % _seed_card_seed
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


## Mirrors the controller's read-only view of the debug profile. The HUD never
## reads the file itself and never auto-loads; LOAD/CLEAR are controller signals.
func set_saved_profile(profile: Dictionary) -> void:
	if saved_totals_label == null:
		return
	var stats: Variant = profile.get("stats", {})
	if typeof(stats) != TYPE_DICTIONARY:
		stats = {}
	var values: Dictionary = stats
	var on_disk: String = "ON DISK" if bool(profile.get("has_save", false)) else "NO FILE"
	saved_totals_label.text = (
		"SAVED · %d SOULS · %d RAIDS\n"
		+ "DOWN %d · THEFT %dg · BOUNTY %dg\n"
		+ "BREACHES %d · %s"
	) % [
		maxi(0, int(profile.get("souls", 0))),
		maxi(0, int(values.get("raids", 0))),
		maxi(0, int(values.get("downed", 0))),
		maxi(0, int(values.get("theft", 0))),
		maxi(0, int(values.get("bounty", 0))),
		maxi(0, int(values.get("escaped", 0))),
		on_disk,
	]


## Presentation-only confirmation for the seed COPY button. The controller calls
## this after the clipboard write; it changes only the button flash and the card
## label. No copy, seed, or share rule reads the animation.
func flash_seed_copy() -> void:
	if seed_copy_button == null or seed_card_label == null:
		return
	if _seed_copy_tween != null and _seed_copy_tween.is_valid():
		_seed_copy_tween.kill()
	_seed_copy_tween = null
	_seed_copy_active = true
	_seed_copy_seed = _seed_card_seed
	seed_copy_button.text = "COPIED"
	seed_card_label.text = "COPIED"
	seed_copy_button.modulate = SEED_COPY_FLASH_COLOR
	_seed_copy_tween = create_tween()
	_seed_copy_tween.tween_property(
		seed_copy_button, "modulate", Color.WHITE, SEED_COPY_FLASH_SECONDS
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_seed_copy_tween.tween_callback(_finish_seed_copy_flash)


func _finish_seed_copy_flash() -> void:
	_seed_copy_active = false
	_seed_copy_tween = null
	if seed_copy_button != null:
		seed_copy_button.text = "COPY"
		seed_copy_button.modulate = Color.WHITE
	# Restore the seed captured when COPY was pressed. A fresh run during the
	# flash keeps its last-run card consistent instead of swapping in a seed the
	# old outcome text does not describe; the next refresh updates both.
	if seed_card_label != null:
		seed_card_label.text = "SEED · %d" % _seed_copy_seed


func set_phase(phase: int, level: int = 1, won: bool = false) -> void:
	if phase_label == null or _phase_panel == null:
		return
	set_hover_status("")
	_level = maxi(level, 1)
	var text: String = "BUILD"
	var color: Color = PHASE_BUILD
	match phase:
		GameState.Phase.RAID:
			text = "RAID"
			color = PHASE_RAID
		GameState.Phase.RESULTS:
			text = "RESULTS"
			color = PHASE_RESULTS
		GameState.Phase.RUN_END:
			text = "VICTORY" if won else "GAME OVER"
			color = GOLD if won else PHASE_IDLE
		_:
			text = "BUILD"
			color = PHASE_BUILD
	phase_label.text = "%s · %d" % [text, _level]
	phase_label.add_theme_color_override("font_color", color)
	_phase_panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, color, 2))
	# The sidebar lives on the build board for the whole run. RAID and RESULTS
	# hide it so the fight and the read-only beat stay clear; the post-raid fade
	# returns straight to BUILD with the same sidebar and the next wave armed.
	var sidebar_visible: bool = phase == GameState.Phase.BUILD
	var was_visible: bool = _sidebar_visible
	_sidebar_visible = sidebar_visible
	if _sidebar != null:
		_sidebar.visible = sidebar_visible
	# The store popup reopens on BUILD; start the roster at the top each time.
	if sidebar_visible and not was_visible:
		scroll_monster_tab_to_top()
	# Run-end actions stay off the build board and every in-raid beat. NEW RUN
	# appears on both outcomes; ENDLESS MODE only continues a VICTORY. set_phase()
	# runs on every transition and on fresh runs.
	if new_run_button != null:
		new_run_button.visible = phase == GameState.Phase.RUN_END
	if endless_button != null:
		endless_button.visible = (
			phase == GameState.Phase.RUN_END
			and won
			and not GameState.is_demo_mode()
		)
	if not sidebar_visible:
		_hide_egg_details()
		_set_lock_detail_visible(false)
		_clear_card_lifts()
		_stop_card_sheen()
		_clear_button_squashes()
		_clear_reserve_pops()
		_reset_hatched_header()
		_clear_egg_status_pulse()
	for tab_id in tab_buttons:
		var tab: Button = tab_buttons[tab_id]
		tab.disabled = not sidebar_visible
	_apply_soul_layer_state()
	for id in monster_buttons:
		var card: Button = monster_buttons[id]
		card.disabled = not sidebar_visible
		_apply_card_enabled(card)
	for id in monster_egg_buttons:
		var egg_button: Button = monster_egg_buttons[id]
		var egg_def: EggDef = DataDB.get_egg_def("%s_egg" % str(id))
		egg_button.disabled = not sidebar_visible
		_apply_card_enabled(egg_button)
		var monster_def: MonsterDef = DataDB.get_monster_def(str(id))
		var display_name: String = (
			str(id).capitalize() if monster_def == null else monster_def.display_name
		)
		if egg_def == null:
			egg_button.tooltip_text = display_name
		else:
			egg_button.tooltip_text = "Buy %s for %dg" % [egg_def.display_name, egg_def.price]
	for id in trap_buttons:
		var trap_card: Button = trap_buttons[id]
		trap_card.disabled = not sidebar_visible
		_apply_card_enabled(trap_card)
	for id in item_buttons:
		var item_card: Button = item_buttons[id]
		item_card.disabled = not sidebar_visible
		_apply_card_enabled(item_card)
	for id in reserve_buttons:
		var reserve_card: Button = reserve_buttons[id]
		reserve_card.disabled = not sidebar_visible
		_apply_card_enabled(reserve_card)
	# Re-apply the Souls gates after the generic style pass above so a locked
	# card's purple Souls price wins over the neutral price tint. Buy Egg is
	# never gated by Souls.
	_refresh_selection_styles()
	_refresh_soul_cards()
	if store_level_label != null:
		store_level_label.visible = sidebar_visible
		store_level_label.text = "NEXT RAID · LEVEL %d" % _level
	if action_button == null:
		return
	action_button.visible = sidebar_visible
	action_button.disabled = not sidebar_visible
	action_button.text = "START NEXT WAVE"


func set_status(text: String) -> void:
	_base_status_text = text
	if status_label != null and _hover_status_text.is_empty():
		status_label.text = text


## Presentation-only override for the bottom-left console. An empty line hands
## the strip back to the last normal status message.
func set_hover_status(text: String) -> void:
	if text == _hover_status_text:
		return
	_hover_status_text = text
	if status_label != null:
		status_label.text = text if not text.is_empty() else _base_status_text


func set_help(text: String) -> void:
	if help_label != null:
		help_label.text = text


## True while a centre-screen tutorial card is actually visible. The controller
## freezes the raid sim on this state so a hint cannot scroll past while heroes
## keep moving or fighting. Queued cards and the inter-card gap do not hold the
## sim because nothing is on screen yet.
func is_tutorial_visible() -> bool:
	return _tutorial_active


## Shows a short centre-screen onboarding card once per scene lifetime. The key
## keeps repeated triggers from nagging; `reset_tutorials()` re-arms on a fresh
## run. A trigger while a card is live waits its turn instead of replacing the
## copy mid-read. Returns false when the key was already shown so callers can
## chain hints.
func show_tutorial(
	key: String, title: String, body: String, duration: float = TUTORIAL_SECONDS
) -> bool:
	if key.is_empty() or _seen_tutorials.has(key) or tutorial_panel == null:
		return false
	_seen_tutorials[key] = true
	var card: Dictionary = {
		"title": title,
		"body": body,
		"duration": duration,
	}
	if _tutorials_paused or _tutorial_active or (
		_tutorial_gap_tween != null and _tutorial_gap_tween.is_valid()
	):
		_tutorial_queue.append(card)
	else:
		_present_tutorial(card)
	return true


## Holds every centre-screen hint while the ULT ring/bar is live. The live card
## is hidden without scheduling its successor; queued cards stay pending and
## resume after the ULT resolves. Presentation-only: no tutorial key is spent.
func set_tutorials_paused(paused: bool) -> void:
	if paused == _tutorials_paused:
		return
	_tutorials_paused = paused
	_cancel_tutorial_tweens()
	if paused:
		_hide_tutorial()
		return
	if not _tutorial_active and not _tutorial_queue.is_empty():
		_schedule_next_tutorial()


## Advances a live card early (the controller forwards board clicks / Space).
## Also drains a queued card immediately while waiting the inter-card gap.
func dismiss_tutorial() -> bool:
	# A paused queue must not be popped by the Space/click that starts the ULT.
	if _tutorials_paused:
		return false
	if _tutorial_active:
		_cancel_tutorial_tweens()
		_hide_tutorial()
		_schedule_next_tutorial()
		return true
	if not _tutorial_queue.is_empty():
		if _tutorial_gap_tween != null and _tutorial_gap_tween.is_valid():
			_tutorial_gap_tween.kill()
		_tutorial_gap_tween = null
		_pop_next_tutorial()
		return true
	return false


func reset_tutorials() -> void:
	_tutorials_paused = false
	_seen_tutorials.clear()
	_tutorial_queue.clear()
	_tutorial_active = false
	_cancel_tutorial_tweens()
	if tutorial_blocker != null:
		tutorial_blocker.visible = false
	if tutorial_panel != null:
		tutorial_panel.modulate.a = 0.0
		tutorial_panel.visible = false


func _present_tutorial(card: Dictionary) -> void:
	_cancel_tutorial_tweens()
	_tutorial_active = true
	tutorial_title.text = str(card["title"])
	tutorial_body.text = str(card["body"])
	if tutorial_blocker != null:
		tutorial_blocker.visible = true
		tutorial_blocker.move_to_front()
	tutorial_panel.visible = true
	tutorial_panel.modulate.a = 0.0
	_tutorial_tween = create_tween()
	_tutorial_tween.tween_property(
		tutorial_panel, "modulate:a", 1.0, TUTORIAL_FADE_SECONDS
	)


func _on_tutorial_blocker_input(event: InputEvent) -> void:
	if not _tutorial_active or _tutorials_paused:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			dismiss_tutorial()
			accept_event()


func _on_tutorial_timeout() -> void:
	_hide_tutorial()
	_schedule_next_tutorial()


func _hide_tutorial() -> void:
	if tutorial_blocker != null:
		tutorial_blocker.visible = false
	if tutorial_panel != null:
		tutorial_panel.visible = false
		tutorial_panel.modulate.a = 0.0
	_tutorial_active = false
	_tutorial_tween = null


func _cancel_tutorial_tweens() -> void:
	if _tutorial_tween != null and _tutorial_tween.is_valid():
		_tutorial_tween.kill()
	_tutorial_tween = null
	if _tutorial_gap_tween != null and _tutorial_gap_tween.is_valid():
		_tutorial_gap_tween.kill()
	_tutorial_gap_tween = null


func _schedule_next_tutorial() -> void:
	if _tutorial_queue.is_empty():
		return
	_tutorial_gap_tween = create_tween()
	_tutorial_gap_tween.tween_interval(TUTORIAL_GAP_SECONDS)
	_tutorial_gap_tween.tween_callback(_pop_next_tutorial)


func _pop_next_tutorial() -> void:
	_tutorial_gap_tween = null
	if _tutorials_paused or _tutorial_active or _tutorial_queue.is_empty():
		return
	_present_tutorial(_tutorial_queue.pop_front())


# --- Results / transition juice ---------------------------------------------


## Presentation-only RESULTS ticker. The raid is already over and the summary
## final; this counts its four readouts in sequence on one tween clock.
func show_results(summary: Dictionary) -> void:
	if results_panel == null:
		return
	_results_targets = ResultsFx.stats_from_summary(summary)
	for index in results_value_labels.size():
		results_value_labels[index].text = "0"
	if _results_ticker_tween != null and _results_ticker_tween.is_valid():
		_results_ticker_tween.kill()
	results_panel.visible = true
	results_panel.modulate.a = 1.0
	if results_prompt_label != null:
		results_prompt_label.visible = true
	var duration: float = ResultsFx.ticker_total_seconds()
	_results_ticker_tween = create_tween()
	_results_ticker_tween.tween_method(_advance_results_tickers, 0.0, duration, duration)
	_results_ticker_tween.tween_callback(_finish_results_tickers)


func _advance_results_tickers(elapsed: float) -> void:
	for index in ResultsFx.TICKER_STATS.size():
		if index >= results_value_labels.size():
			break
		var key: String = str(ResultsFx.TICKER_STATS[index]["key"])
		var target: int = int(_results_targets.get(key, 0))
		results_value_labels[index].text = str(ResultsFx.ticker_value(target, elapsed, index))


func _finish_results_tickers() -> void:
	for index in ResultsFx.TICKER_STATS.size():
		if index >= results_value_labels.size():
			break
		var key: String = str(ResultsFx.TICKER_STATS[index]["key"])
		results_value_labels[index].text = str(int(_results_targets.get(key, 0)))
	_results_ticker_tween = null


## Click/Space acknowledgement hides the wait prompt but leaves every final
## readout on screen while the controller's black fade takes over.
func set_results_confirmed() -> void:
	if results_prompt_label != null:
		results_prompt_label.visible = false


func hide_results() -> void:
	if _results_ticker_tween != null and _results_ticker_tween.is_valid():
		_results_ticker_tween.kill()
	_results_ticker_tween = null
	if results_panel != null:
		results_panel.visible = false
	if results_prompt_label != null:
		results_prompt_label.visible = false


## LEVEL banner slam for the next wave, shown during the RESULTS wait before the
## fade back to BUILD. The level is supplied by the controller; no rule reads it.
func show_level_banner(level: int) -> void:
	if level_banner == null:
		return
	level_banner.text = "LEVEL %d" % maxi(level, 1)
	if _level_banner_tween != null and _level_banner_tween.is_valid():
		_level_banner_tween.kill()
	level_banner.visible = true
	level_banner.modulate.a = 0.0
	level_banner.scale = Vector2(0.35, 0.35)
	_level_banner_tween = create_tween()
	_level_banner_tween.tween_method(
		_advance_level_banner, 0.0, 1.0, ResultsFx.BANNER_SECONDS
	)
	_level_banner_tween.tween_callback(_finish_level_banner)


func _advance_level_banner(progress: float) -> void:
	if level_banner == null:
		return
	level_banner.scale = Vector2.ONE * ResultsFx.banner_scale(progress)
	level_banner.modulate.a = ResultsFx.banner_alpha(progress)


func _finish_level_banner() -> void:
	if level_banner != null:
		level_banner.visible = false
		level_banner.scale = Vector2.ONE
		level_banner.modulate.a = 0.0
	_level_banner_tween = null


## Run-end Souls award card: flips in with a purple glow that settles to white.
## The award is already banked; this only animates the card.
func show_souls_award(award: int, won: bool = false) -> void:
	if award_panel == null:
		return
	award_label.text = ("VICTORY · " if won else "GAME OVER · ") + "+%d SOULS" % maxi(award, 0)
	if _award_tween != null and _award_tween.is_valid():
		_award_tween.kill()
	award_panel.visible = true
	award_panel.scale = Vector2(0.0, 1.0)
	award_panel.modulate = ResultsFx.AWARD_PURPLE
	_award_tween = create_tween()
	_award_tween.tween_property(
		award_panel, "scale", Vector2.ONE, ResultsFx.AWARD_FLIP_SECONDS
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_award_tween.tween_property(
		award_panel, "modulate", Color.WHITE, ResultsFx.AWARD_GLOW_SECONDS
	)
	_award_tween.tween_callback(_finish_award_flip)


func _finish_award_flip() -> void:
	if award_panel != null:
		award_panel.scale = Vector2.ONE
		award_panel.modulate = Color.WHITE
	_award_tween = null


## VICTORY chip pulse: the RUN_END phase chip already reads VICTORY in gold; this
## briefly swells it a few times. Only the chip's scale changes.
func pulse_victory() -> void:
	if _phase_panel == null:
		return
	_phase_panel.pivot_offset = _phase_panel.size * 0.5
	if _victory_pulse_tween != null and _victory_pulse_tween.is_valid():
		_victory_pulse_tween.kill()
	_phase_panel.scale = Vector2.ONE
	_victory_pulse_tween = create_tween()
	for _index in ResultsFx.VICTORY_PULSES:
		_victory_pulse_tween.tween_property(
			_phase_panel, "scale", Vector2(1.14, 1.14), ResultsFx.VICTORY_PULSE_SECONDS
		)
		_victory_pulse_tween.tween_property(
			_phase_panel, "scale", Vector2.ONE, ResultsFx.VICTORY_PULSE_SECONDS
		)
	_victory_pulse_tween.tween_callback(_finish_victory_pulse)


func _finish_victory_pulse() -> void:
	if _phase_panel != null:
		_phase_panel.scale = Vector2.ONE
	_victory_pulse_tween = null


## Hides every results/transition widget and cancels its tween. Called on phase
## boundaries and fresh runs so no stale card or banner leaks into the next beat.
func reset_results_fx() -> void:
	hide_results()
	if _level_banner_tween != null and _level_banner_tween.is_valid():
		_level_banner_tween.kill()
	_level_banner_tween = null
	if level_banner != null:
		level_banner.visible = false
		level_banner.scale = Vector2.ONE
		level_banner.modulate.a = 0.0
	if _award_tween != null and _award_tween.is_valid():
		_award_tween.kill()
	_award_tween = null
	if award_panel != null:
		award_panel.visible = false
		award_panel.scale = Vector2.ONE
		award_panel.modulate = Color.WHITE
	if _victory_pulse_tween != null and _victory_pulse_tween.is_valid():
		_victory_pulse_tween.kill()
	_victory_pulse_tween = null
	if _phase_panel != null:
		_phase_panel.scale = Vector2.ONE


## Leaves every stock card unselected on a fresh HUD. Only a real button/hotkey
## pick arms a placement and lights a card up.
func clear_stock_selection() -> void:
	_selected_kind = SELECT_NONE
	_selected_monster_id = ""
	_selected_trap_id = ""
	_selected_item_id = ""
	_selected_egg_id = ""
	_selected_reserve_id = -1
	_refresh_selection_styles()


func set_selected_monster(def_id: String) -> void:
	_selected_kind = SELECT_MONSTER
	_selected_monster_id = def_id
	_selected_trap_id = ""
	_selected_item_id = ""
	_selected_egg_id = ""
	_selected_reserve_id = -1
	_refresh_selection_styles()
	var row: Control = monster_rows.get(def_id, null)
	if row != null and _card_scroll != null:
		_card_scroll.ensure_control_visible(row)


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
	var card: Control = monster_egg_buttons.get(egg_id.trim_suffix("_egg"), null)
	if card != null and _card_scroll != null:
		_card_scroll.ensure_control_visible(card)


func set_selected_reserve(monster_id: int) -> void:
	_selected_kind = SELECT_RESERVE
	_selected_egg_id = ""
	_selected_reserve_id = monster_id
	_selected_monster_id = ""
	_selected_trap_id = ""
	_selected_item_id = ""
	_refresh_selection_styles()
	var card: Button = reserve_buttons.get(monster_id, null)
	if card != null and _card_scroll != null:
		_card_scroll.ensure_control_visible(card)


## Arms the lock card; the next click stages a built corridor for the key.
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
	if placed:
		_set_lock_detail_visible(false)
	var name_label: Label = lock_button.get_node_or_null("Name")
	var price_label: Label = lock_button.get_node_or_null("Price")
	var subtitle: Label = _stock_subtitle(lock_button)
	if name_label != null:
		name_label.text = "LOCK PLACED" if placed else "LOCK + KEY"
	if price_label != null:
		price_label.text = "—" if placed else "%dg" % DataDB.get_cost("lock_and_key")
	if subtitle != null:
		subtitle.text = (
			"regenerates every raid"
			if placed
			else "one per dungeon · regenerates each raid\nclick a built corridor, then a room"
		)


## Highlights exactly one stock card across the stock tabs.
func _refresh_selection_styles() -> void:
	for id in monster_buttons:
		_apply_card_style(
			monster_buttons[id],
			_selected_kind == SELECT_MONSTER and String(id) == _selected_monster_id
		)
	for id in monster_egg_buttons:
		_apply_card_style(
			monster_egg_buttons[id],
			_selected_kind == SELECT_EGG and "%s_egg" % str(id) == _selected_egg_id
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
	for id in reserve_buttons:
		_apply_card_style(
			reserve_buttons[id],
			_selected_kind == SELECT_RESERVE and int(id) == _selected_reserve_id,
			true
		)
	_set_selected_sheen(_selected_card())


## The one Button whose gold selection style is active, across the stock tabs.
func _selected_card() -> Button:
	match _selected_kind:
		SELECT_MONSTER:
			return monster_buttons.get(_selected_monster_id, null)
		SELECT_EGG:
			var monster_id: String = _selected_egg_id.trim_suffix("_egg")
			return monster_egg_buttons.get(monster_id, null)
		SELECT_TRAP:
			return trap_buttons.get(_selected_trap_id, null)
		SELECT_ITEM:
			return item_buttons.get(_selected_item_id, null)
		SELECT_RESERVE:
			return reserve_buttons.get(_selected_reserve_id, null)
		SELECT_LOCK:
			return lock_button
		_:
			return null


## Presentation-only shimmer on the selected stock card. The overlay is created
## lazily so only cards that actually get selected carry a texture.
func _set_selected_sheen(card: Button) -> void:
	if _selected_sheen_card == card and _sheen_tween != null and _sheen_tween.is_valid():
		return
	_stop_card_sheen()
	if not _sidebar_visible or card == null or not is_instance_valid(card):
		return
	var sheen: TextureRect = _ensure_card_sheen(card)
	sheen.visible = true
	sheen.offset_left = -SHEEN_WIDTH
	sheen.offset_right = 0.0
	var end_x: float = maxf(card.size.x, 1.0)
	_selected_sheen_card = card
	_sheen_tween = create_tween()
	_sheen_tween.set_loops()
	_sheen_tween.tween_property(sheen, "offset_left", end_x, SHEEN_SECONDS)
	_sheen_tween.parallel().tween_property(
		sheen, "offset_right", end_x + SHEEN_WIDTH, SHEEN_SECONDS
	)


func _ensure_card_sheen(card: Button) -> TextureRect:
	var existing: Node = card.get_node_or_null("Sheen")
	if existing is TextureRect:
		return existing
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, SHEEN_ALPHA),
		Color(1.0, 1.0, 1.0, 0.0)
	])
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(1.0, 0.0)
	texture.width = 64
	texture.height = 1
	var sheen := TextureRect.new()
	sheen.name = "Sheen"
	sheen.texture = texture
	sheen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sheen.stretch_mode = TextureRect.STRETCH_SCALE
	sheen.modulate = GOLD_HOVER
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheen.anchor_left = 0.0
	sheen.anchor_right = 0.0
	sheen.anchor_top = 0.0
	sheen.anchor_bottom = 1.0
	sheen.offset_left = -SHEEN_WIDTH
	sheen.offset_right = 0.0
	sheen.offset_top = 0.0
	sheen.offset_bottom = 0.0
	sheen.z_index = 1
	sheen.visible = false
	card.add_child(sheen)
	return sheen


func _stop_card_sheen() -> void:
	if _sheen_tween != null and _sheen_tween.is_valid():
		_sheen_tween.kill()
	_sheen_tween = null
	if _selected_sheen_card != null and is_instance_valid(_selected_sheen_card):
		var sheen: Node = _selected_sheen_card.get_node_or_null("Sheen")
		if sheen is TextureRect:
			sheen.visible = false
			sheen.offset_left = -SHEEN_WIDTH
			sheen.offset_right = 0.0
	_selected_sheen_card = null


## Presentation-only click compress for the three main action buttons. Hooking
## button_down/up keeps the existing pressed() handlers — and every rule — as-is.
func _connect_button_squash(button: Button) -> void:
	button.button_down.connect(_on_button_press_down.bind(button))
	button.button_up.connect(_on_button_press_up.bind(button))


func _on_button_press_down(button: Button) -> void:
	if not is_instance_valid(button) or button.disabled:
		return
	_tween_button_squash(button, true)


func _on_button_press_up(button: Button) -> void:
	if not is_instance_valid(button):
		return
	_tween_button_squash(button, false)


func _tween_button_squash(button: Button, pressed: bool) -> void:
	var id: int = button.get_instance_id()
	var old_tween: Tween = _button_squash_tweens.get(id, null)
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()
	# Compress toward the button's baseline so the bottom edge stays put.
	button.pivot_offset = Vector2(button.size.x * 0.5, button.size.y)
	var target: Vector2 = (
		Vector2(BUTTON_SQUASH_X, BUTTON_SQUASH_Y) if pressed else Vector2.ONE
	)
	var duration: float = (
		BUTTON_SQUASH_DOWN_SECONDS if pressed else BUTTON_SQUASH_UP_SECONDS
	)
	var tween: Tween = create_tween()
	tween.tween_property(button, "scale", target, duration)
	tween.tween_callback(_finish_button_squash.bind(id, button, tween))
	_button_squash_tweens[id] = tween


func _finish_button_squash(id: int, button: Button, tween: Tween) -> void:
	if is_instance_valid(button) and _button_squash_tweens.get(id, null) == tween:
		_button_squash_tweens.erase(id)


## Used when the sidebar hides so no button stays compressed between phases.
func _clear_button_squashes() -> void:
	for id in _button_squash_tweens:
		var tween: Tween = _button_squash_tweens[id]
		if tween != null and tween.is_valid():
			tween.kill()
	for id in _button_squash_tweens:
		var button: Button = instance_from_id(int(id)) as Button
		if button != null:
			button.scale = Vector2.ONE
	_button_squash_tweens.clear()


## Switches the merged store sidebar to one of TAB_MONSTERS / TAB_TRAPS /
## TAB_ITEMS. Opening a stock tab closes the UNLOCKS drawer; the
## controller resets the tab to Monsters on phase changes.
func select_tab(tab_id: String) -> void:
	_select_tab(tab_id)


## Opens, closes, or toggles the UNLOCKS drawer. It is a view-layer overlay, not
## a tab: no Souls, gold, vault, or phase state changes here.
func set_soul_layer_open(open: bool) -> void:
	_soul_layer_open = open
	_apply_soul_layer_state()


func open_soul_layer() -> void:
	set_soul_layer_open(true)


func close_soul_layer() -> void:
	set_soul_layer_open(false)


func toggle_soul_layer() -> void:
	_play_ui_sfx(UI_SFX_TAB)
	set_soul_layer_open(not _soul_layer_open)


func is_soul_layer_open() -> bool:
	return _soul_layer_open


# --- Build helpers ----------------------------------------------------------


func _build_hoard() -> void:
	var panel: Panel = _make_panel(
		self, Rect2(14.0, 10.0, 184.0, 62.0), PANEL_FILL, PANEL_EDGE, 2
	)
	panel.name = "HoardPanel"
	hoard_panel = panel
	hoard_style = _style(PANEL_FILL, PANEL_EDGE, 2)
	panel.add_theme_stylebox_override("panel", hoard_style)
	_make_label(panel, "HOARD", Vector2(12.0, 5.0), Vector2(80.0, 16.0), MIN_TEXT_SIZE, MUTED)
	souls_label = _make_label(
		panel, "SOULS · 0", Vector2(94.0, 5.0), Vector2(78.0, 16.0), MIN_TEXT_SIZE, SOULS
	)
	souls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	souls_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold_label = _make_label(
		panel, "0g", Vector2(10.0, 20.0), Vector2(164.0, 38.0), 28, GOLD
	)
	gold_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _build_phase_chip() -> void:
	_phase_panel = _make_panel(
		self, Rect2(14.0, 80.0, 100.0, 26.0), PANEL_FILL, PHASE_IDLE, 2
	)
	phase_label = _make_label(
		_phase_panel, "BUILD · 1", Vector2.ZERO, Vector2(100.0, 26.0), 14, PHASE_BUILD
	)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## Fast-forward control: always visible under the phase chip, in every phase and
## independent of the F1 dev toggle. The button itself carries no rule; it emits
## `speed_pressed` and the controller owns the 1x/3x multiplier.
func _build_speed_button() -> void:
	speed_button = _make_compact_button(
		"spd 1x", "Fast forward: raids run at 1x. Click for 3x.",
		14.0, DEBUG_BUTTON_WIDTH, "SpeedButton", SPEED_BUTTON_Y
	)
	speed_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CLICK)
		speed_pressed.emit())
	# Two gold chevrons read as a fast-forward glyph without another asset.
	_speed_icon_polys.clear()
	for points in [
		PackedVector2Array([
			Vector2(7.0, 9.0), Vector2(17.0, 16.0), Vector2(7.0, 23.0)
		]),
		PackedVector2Array([
			Vector2(16.0, 9.0), Vector2(26.0, 16.0), Vector2(16.0, 23.0)
		]),
	]:
		var poly := Polygon2D.new()
		poly.polygon = points
		poly.color = SPEED_ICON_MUTED
		poly.antialiased = true
		poly.show_behind_parent = false
		speed_button.add_child(poly)
		_speed_icon_polys.append(poly)
	set_speed_multiplier(speed_multiplier)


## Updates the always-visible fast-forward readout. The controller feeds the
## multiplier after a toggle; this never changes sim rules by itself.
func set_speed_multiplier(multiplier: float) -> void:
	speed_multiplier = multiplier
	if speed_button == null:
		return
	var fast: bool = multiplier > 1.0
	speed_button.text = "spd 3x" if fast else "spd 1x"
	speed_button.tooltip_text = (
		"Fast forward: raids run at 3x. Click for 1x." if fast
		else "Fast forward: raids run at 1x. Click for 3x."
	)
	var icon_color: Color = GOLD if fast else SPEED_ICON_MUTED
	for poly in _speed_icon_polys:
		if is_instance_valid(poly):
			poly.color = icon_color


func _build_music_button() -> void:
	music_button = _make_compact_button(
		"♫", "Music: on. Click to mute.",
		14.0 + DEBUG_BUTTON_WIDTH + DEBUG_BUTTON_ROW_GAP,
		MUSIC_BUTTON_WIDTH,
		"MusicButton",
		SPEED_BUTTON_Y
	)
	music_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	music_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CLICK)
		music_pressed.emit())
	set_music_muted(_music_muted)


func set_music_muted(muted: bool) -> void:
	_music_muted = muted
	if music_button == null:
		return
	music_button.text = "♫"
	music_button.tooltip_text = "Music: off. Click to unmute." if muted else "Music: on. Click to mute."
	var color: Color = MUTED if muted else GOLD
	music_button.add_theme_color_override("font_color", color)
	music_button.add_theme_color_override("font_hover_color", color.lightened(0.15))
	music_button.add_theme_color_override("font_pressed_color", color.lightened(0.25))
	music_button.add_theme_color_override("font_focus_color", color)


## Dev shortcuts kept off the play screen under the phase chip. They never live
## in the store tabs and emit signals for the controller; the HUD itself does not
## touch the run. The first row jumps to L20 or endless L21; the second row loads
## or clears the debug Souls/profile file without adding a start screen. The rows
## start hidden and F1 in the controller toggles them.
func _build_debug_buttons() -> void:
	debug_button = _make_compact_button(
		"DBG L20", "Debug: jump to level 20 with 6000g",
		14.0, DEBUG_BUTTON_WIDTH, "DebugJumpButton", DEBUG_ROW_ONE_Y
	)
	debug_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		debug_jump_pressed.emit())
	debug_endless_button = _make_compact_button(
		"DBG ENDLESS", "Debug: jump straight to endless level 21 with 6000g",
		14.0 + DEBUG_BUTTON_WIDTH + DEBUG_BUTTON_ROW_GAP,
		DEBUG_ENDLESS_BUTTON_WIDTH, "DebugEndlessButton", DEBUG_ROW_ONE_Y
	)
	debug_endless_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		debug_endless_pressed.emit())

	var save_y: float = DEBUG_ROW_ONE_Y + DEBUG_BUTTON_HEIGHT + DEBUG_BUTTON_ROW_GAP
	debug_save_load_button = _make_compact_button(
		"LOAD", "Debug: load Souls, vault, and summed post-raid stats from disk",
		14.0, DEBUG_SAVE_BUTTON_WIDTH, "DebugSaveLoadButton", save_y
	)
	debug_save_load_button.pressed.connect(
		func() -> void:
			_play_ui_sfx(UI_SFX_CONFIRM)
			debug_save_load_pressed.emit()
	)
	debug_save_clear_button = _make_compact_button(
		"CLEAR", "Debug: delete the save file and reset the in-memory profile",
		14.0 + DEBUG_SAVE_BUTTON_WIDTH + DEBUG_BUTTON_ROW_GAP,
		DEBUG_SAVE_BUTTON_WIDTH, "DebugSaveClearButton", save_y
	)
	debug_save_clear_button.pressed.connect(
		func() -> void:
			_play_ui_sfx(UI_SFX_CLICK)
			debug_save_clear_pressed.emit()
	)
	set_debug_visible(debug_visible)


## F1 in the controller toggles the dev rows. Presentation-only: hidden buttons
## keep their nodes/signals so headless tests can still emit them directly.
func set_debug_visible(visible_now: bool) -> void:
	debug_visible = visible_now
	for button in [debug_button, debug_endless_button, debug_save_load_button,
			debug_save_clear_button]:
		if button != null:
			button.visible = visible_now


func toggle_debug_visible() -> bool:
	set_debug_visible(not debug_visible)
	return debug_visible


func is_debug_visible() -> bool:
	return debug_visible


## Shared compact styling for the phase-chip stack (fast forward + dev buttons).
## The store button style has roomy padding; this keeps the same visual language
## at the 12px visible-text floor.
func _make_compact_button(
	text: String,
	tooltip: String,
	x: float,
	width: float,
	node_name: String,
	y: float = DEBUG_ROW_ONE_Y
) -> Button:
	var button := _make_button(text, false)
	button.name = node_name
	button.position = Vector2(x, y)
	button.custom_minimum_size = Vector2(width, DEBUG_BUTTON_HEIGHT)
	button.size = Vector2(width, DEBUG_BUTTON_HEIGHT)
	button.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBoxFlat = button.get_theme_stylebox(state_name) as StyleBoxFlat
		if box == null:
			continue
		box.set_border_width_all(1)
		box.content_margin_left = 3.0
		box.content_margin_right = 3.0
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
	button.tooltip_text = tooltip
	_connect_button_squash(button)
	add_child(button)
	return button


func _build_status_strip() -> void:
	var panel := Panel.new()
	panel.name = "StatusPanel"
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 14.0
	panel.offset_top = -66.0
	panel.offset_right = 474.0
	panel.offset_bottom = -16.0
	# Display-only: let room/ULT clicks through.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, PANEL_EDGE, 2))
	add_child(panel)

	var accent := ColorRect.new()
	accent.color = GOLD
	accent.position = Vector2.ZERO
	accent.size = Vector2(4.0, 50.0)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(accent)

	status_label = _make_label(
		panel, "", Vector2(16.0, 4.0), Vector2(430.0, 42.0), 16, TEXT, _get_body_font()
	)
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.clip_text = true


func _build_tutorial() -> void:
	var blocker := Control.new()
	blocker.name = "TutorialBlocker"
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Ignore mouse so the controller's unhandled click can dismiss the hint and
	# still land on the board/ULT room (the blocker used to eat the click).
	blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blocker)
	tutorial_blocker = blocker

	var panel := Panel.new()
	panel.name = "TutorialBanner"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -TUTORIAL_WIDTH * 0.5
	panel.offset_right = TUTORIAL_WIDTH * 0.5
	panel.offset_top = -TUTORIAL_HEIGHT * 0.5
	panel.offset_bottom = TUTORIAL_HEIGHT * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel", _style(TUTORIAL_FILL, GOLD, 2, 5)
	)
	blocker.add_child(panel)
	tutorial_panel = panel

	tutorial_title = _make_label(
		panel, "", Vector2(16.0, 8.0), Vector2(TUTORIAL_WIDTH - 32.0, 24.0),
		17, GOLD
	)
	tutorial_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tutorial_body = _make_label(
		panel, "", Vector2(16.0, 34.0),
		Vector2(TUTORIAL_WIDTH - 32.0, TUTORIAL_HEIGHT - 56.0),
		16, TEXT, _get_body_font()
	)
	tutorial_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tutorial_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var hint := _make_label(
		panel, "CLICK ANYWHERE TO CONTINUE", Vector2(16.0, TUTORIAL_HEIGHT - 20.0),
		Vector2(TUTORIAL_WIDTH - 32.0, 16.0),
		MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	blocker.visible = false
	panel.modulate.a = 0.0


## Builds the centre-screen RESULTS ticker, LEVEL banner, and Souls award card
## once. All are click-through and hidden until the controller feeds them.
func _build_results() -> void:
	var panel := _make_panel(self, Rect2(), PANEL_FILL, GOLD, 2)
	panel.name = "ResultsPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -RESULTS_PANEL_WIDTH * 0.5
	panel.offset_right = RESULTS_PANEL_WIDTH * 0.5
	panel.offset_top = -RESULTS_PANEL_HEIGHT * 0.5 - 24.0
	panel.offset_bottom = RESULTS_PANEL_HEIGHT * 0.5 - 24.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results_panel = panel

	var title := _make_label(
		panel, "RAID RESULTS", Vector2(12.0, 6.0),
		Vector2(RESULTS_PANEL_WIDTH - 24.0, 24.0), 16, GOLD
	)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for index in ResultsFx.TICKER_STATS.size():
		var stat: Dictionary = ResultsFx.TICKER_STATS[index]
		var row_y: float = 36.0 + float(index) * RESULTS_ROW_HEIGHT
		_make_label(
			panel, str(stat["label"]), Vector2(18.0, row_y),
			Vector2(236.0, 22.0), 13, MUTED, _get_body_font()
		)
		var value := _make_label(
			panel, "0", Vector2(RESULTS_PANEL_WIDTH - 112.0, row_y),
			Vector2(94.0, 22.0), 16, TEXT
		)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		results_value_labels.append(value)
	results_prompt_label = _make_label(
		panel, "CLICK TO CONTINUE", Vector2(12.0, 138.0),
		Vector2(RESULTS_PANEL_WIDTH - 24.0, 22.0), 13, GOLD, _get_body_font()
	)
	results_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	results_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.visible = false

	level_banner = _make_label(
		self, "LEVEL 2", Vector2.ZERO, Vector2(360.0, 52.0), LEVEL_BANNER_SIZE, GOLD
	)
	level_banner.anchor_left = 0.5
	level_banner.anchor_right = 0.5
	level_banner.anchor_top = 0.5
	level_banner.anchor_bottom = 0.5
	level_banner.offset_left = -180.0
	level_banner.offset_right = 180.0
	level_banner.offset_top = -170.0
	level_banner.offset_bottom = -118.0
	level_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_banner.pivot_offset = Vector2(180.0, 26.0)
	level_banner.visible = false

	award_panel = _make_panel(self, Rect2(), PANEL_FILL, ResultsFx.AWARD_PURPLE, 3)
	award_panel.name = "SoulsAwardCard"
	award_panel.anchor_left = 0.5
	award_panel.anchor_right = 0.5
	award_panel.anchor_top = 0.5
	award_panel.anchor_bottom = 0.5
	award_panel.offset_left = -AWARD_CARD_WIDTH * 0.5
	award_panel.offset_right = AWARD_CARD_WIDTH * 0.5
	award_panel.offset_top = -AWARD_CARD_HEIGHT * 0.5
	award_panel.offset_bottom = AWARD_CARD_HEIGHT * 0.5
	award_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	award_panel.pivot_offset = Vector2(AWARD_CARD_WIDTH * 0.5, AWARD_CARD_HEIGHT * 0.5)
	var glow := _style(PANEL_FILL, ResultsFx.AWARD_PURPLE, 3)
	glow.shadow_color = Color(
		ResultsFx.AWARD_PURPLE.r, ResultsFx.AWARD_PURPLE.g,
		ResultsFx.AWARD_PURPLE.b, 0.5
	)
	glow.shadow_size = 6
	glow.shadow_offset = Vector2.ZERO
	award_panel.add_theme_stylebox_override("panel", glow)
	award_label = _make_label(
		award_panel, "+0 SOULS", Vector2(12.0, 14.0),
		Vector2(AWARD_CARD_WIDTH - 24.0, 34.0), 22, SOULS
	)
	award_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	award_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var award_subtitle := _make_label(
		award_panel, "Buy special items in the store!", Vector2(12.0, 56.0),
		Vector2(AWARD_CARD_WIDTH - 24.0, 24.0), MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	award_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	award_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	award_panel.visible = false

	# Run-end actions. R still restarts, but a visible button makes each
	# out-of-run choice discoverable on the VICTORY / GAME OVER screen. ENDLESS
	# MODE is wired to the controller's continuation handler and victory-only.
	endless_button = _make_button("ENDLESS MODE", true)
	endless_button.name = "EndlessButton"
	endless_button.anchor_left = 0.5
	endless_button.anchor_right = 0.5
	endless_button.anchor_top = 0.5
	endless_button.anchor_bottom = 0.5
	endless_button.offset_left = -(RESTART_BUTTON_WIDTH + RUN_END_BUTTON_GAP_X * 0.5)
	endless_button.offset_right = -RUN_END_BUTTON_GAP_X * 0.5
	endless_button.offset_top = RESTART_BUTTON_GAP_Y
	endless_button.offset_bottom = RESTART_BUTTON_GAP_Y + RESTART_BUTTON_HEIGHT
	endless_button.custom_minimum_size = Vector2(RESTART_BUTTON_WIDTH, RESTART_BUTTON_HEIGHT)
	endless_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		endless_pressed.emit())
	_connect_button_squash(endless_button)
	endless_button.visible = false
	add_child(endless_button)

	new_run_button = _make_button("NEW RUN", true)
	new_run_button.name = "NewRunButton"
	new_run_button.anchor_left = 0.5
	new_run_button.anchor_right = 0.5
	new_run_button.anchor_top = 0.5
	new_run_button.anchor_bottom = 0.5
	new_run_button.offset_left = RUN_END_BUTTON_GAP_X * 0.5
	new_run_button.offset_right = RESTART_BUTTON_WIDTH + RUN_END_BUTTON_GAP_X * 0.5
	new_run_button.offset_top = RESTART_BUTTON_GAP_Y
	new_run_button.offset_bottom = RESTART_BUTTON_GAP_Y + RESTART_BUTTON_HEIGHT
	new_run_button.custom_minimum_size = Vector2(RESTART_BUTTON_WIDTH, RESTART_BUTTON_HEIGHT)
	new_run_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		new_run_pressed.emit())
	_connect_button_squash(new_run_button)
	new_run_button.visible = false
	add_child(new_run_button)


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
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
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

	# The Souls layer is a drawer, not a stock tab. It keeps the shareable seed
	# and session unlock cards reachable without competing with the stock tabs.
	var unlock_row := HBoxContainer.new()
	unlock_row.name = "UnlockRow"
	unlock_row.add_theme_constant_override("separation", 4)
	unlock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(unlock_row)
	unlock_layer_button = _make_button("UNLOCKS", false)
	unlock_layer_button.name = "UnlockLayerButton"
	unlock_layer_button.custom_minimum_size = Vector2(0.0, TAB_HEIGHT)
	unlock_layer_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlock_layer_button.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	unlock_layer_button.tooltip_text = (
		"Permanent Souls unlocks, run seed, and last-run award"
	)
	unlock_layer_button.pressed.connect(toggle_soul_layer)
	unlock_layer_button.visible = false
	unlock_row.add_child(unlock_layer_button)

	store_level_label = _section_label("NEXT RAID · LEVEL 1")
	store_level_label.name = "StoreLevelLabel"
	store_level_label.visible = false
	column.add_child(store_level_label)

	_card_scroll = _make_list_scroll(column, "CardScroll")
	var card_list := _make_list(_card_scroll, "CardList", 6)
	_build_monster_rows(card_list)

	_trap_scroll = _make_list_scroll(column, "TrapScroll")
	trap_list = _make_list(_trap_scroll, "TrapList", 4)
	_build_trap_rows()

	_items_scroll = _make_list_scroll(column, "ItemsScroll")
	items_list = _make_list(_items_scroll, "ItemsList", 4)
	_build_item_rows()

	_soul_scroll = _make_list_scroll(column, "SoulScroll")
	soul_list = _make_list(_soul_scroll, "SoulList", 6)
	_build_soul_rows()

	_apply_soul_layer_state()
	_select_tab(TAB_MONSTERS)
	scroll_monster_tab_to_top()

	help_label = Label.new()
	help_label.name = "HelpLabel"
	help_label.custom_minimum_size = Vector2(0.0, 42.0)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	help_label.add_theme_font_override("font", _get_body_font())
	help_label.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	help_label.add_theme_color_override("font_color", MUTED)
	help_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(help_label)

	action_button = _make_button("START NEXT WAVE", true)
	action_button.name = "ActionButton"
	action_button.custom_minimum_size = Vector2(0.0, 36.0)
	action_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	action_button.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	action_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		action_pressed.emit())
	_connect_button_squash(action_button)
	column.add_child(action_button)

	# A thin gold band above the cards; it ignores clicks so the tab swap stays
	# reachable while the purely visual sweep plays.
	_tab_wipe = ColorRect.new()
	_tab_wipe.name = "TabWipe"
	_tab_wipe.color = TAB_WIPE_COLOR
	_tab_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_wipe.anchor_left = 0.0
	_tab_wipe.anchor_right = 0.0
	_tab_wipe.anchor_top = 0.0
	_tab_wipe.anchor_bottom = 1.0
	_tab_wipe.offset_left = -TAB_WIPE_WIDTH
	_tab_wipe.offset_right = 0.0
	_tab_wipe.offset_top = 0.0
	_tab_wipe.offset_bottom = 0.0
	_tab_wipe.z_index = 20
	_tab_wipe.visible = false
	panel.add_child(_tab_wipe)


## Puts the monster roster back at the top when the store sidebar (re)opens.
## Deferred so the scroll container lays out its rows before it clamps.
func scroll_monster_tab_to_top() -> void:
	if _card_scroll == null:
		return
	_card_scroll.scroll_vertical = 0
	_card_scroll.set_deferred("scroll_vertical", 0)


## Scrolls the Monsters tab to the top after a hatch, where the HATCHED
## MONSTERS! reserve sits above direct stock. Deferred so the freshly shown
## sidebar settles its layout first.
func scroll_monster_tab_to_reserve() -> void:
	if _card_scroll == null:
		return
	_card_scroll.scroll_vertical = 0
	_card_scroll.set_deferred("scroll_vertical", 0)
	if reserve_section != null and reserve_section.visible:
		_card_scroll.call_deferred("ensure_control_visible", reserve_section)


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
	button.custom_minimum_size = Vector2(0.0, TAB_HEIGHT)
	button.add_theme_font_override("font", UI_FONT)
	button.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_select_tab.bind(tab_id))
	if TAB_ICON_FILES.has(tab_id):
		var icon := _make_icon(
			str(TAB_ICON_FILES[tab_id]), "TabIcon", TAB_ICON_SIZE
		)
		button.add_child(icon)
		icon.anchor_left = 0.5
		icon.anchor_right = 0.5
		icon.anchor_top = 0.0
		icon.anchor_bottom = 0.0
		icon.offset_left = -TAB_ICON_SIZE * 0.5
		icon.offset_right = TAB_ICON_SIZE * 0.5
		icon.offset_top = TAB_ICON_TOP
		icon.offset_bottom = TAB_ICON_TOP + TAB_ICON_SIZE
	parent.add_child(button)
	tab_buttons[tab_id] = button


func _select_tab(tab_id: String) -> void:
	if not tab_buttons.has(tab_id):
		return
	# Choosing stock always leaves the Souls drawer; the two surfaces never stack.
	if _soul_layer_open:
		_soul_layer_open = false
	var changed: bool = tab_id != _tab
	_tab = tab_id
	if _card_scroll != null:
		_card_scroll.visible = tab_id == TAB_MONSTERS
	if _trap_scroll != null:
		_trap_scroll.visible = tab_id == TAB_TRAPS
	if _items_scroll != null:
		_items_scroll.visible = tab_id == TAB_ITEMS
	if _soul_scroll != null:
		_soul_scroll.visible = false
	_apply_soul_layer_state()
	_style_tabs()
	if changed:
		_play_ui_sfx(UI_SFX_TAB)
		_play_tab_wipe()


func _active_tab_scroll() -> Control:
	match _tab:
		TAB_MONSTERS:
			return _card_scroll
		TAB_TRAPS:
			return _trap_scroll
		TAB_ITEMS:
			return _items_scroll
		_:
			return null


func _play_ui_sfx(path: String, volume_db: float = -10.0) -> void:
	var sound_node: Node = get_node_or_null("/root/Sound")
	if sound_node != null and sound_node.has_method("play"):
		sound_node.call("play", path, volume_db)


## The stock swap is already visible; this only animates a gold band and the
## incoming tab's alpha. Rapid re-switches kill the old tween and restore every
## scroll to full alpha before starting a fresh sweep.
func _play_tab_wipe() -> void:
	var target: Control = _active_tab_scroll()
	if target == null or _tab_wipe == null or not is_inside_tree():
		return
	if _tab_tween != null and _tab_tween.is_valid():
		_tab_tween.kill()
	_reset_tab_scrolls()
	target.modulate.a = TAB_FADE_START
	_tab_wipe.visible = true
	_tab_wipe.modulate.a = 1.0
	_tab_wipe.offset_left = -TAB_WIPE_WIDTH
	_tab_wipe.offset_right = 0.0
	_tab_tween = create_tween()
	_tab_tween.set_parallel(true)
	_tab_tween.tween_property(
		_tab_wipe, "offset_left", SIDEBAR_WIDTH, TAB_WIPE_SECONDS
	)
	_tab_tween.tween_property(
		_tab_wipe, "offset_right", SIDEBAR_WIDTH + TAB_WIPE_WIDTH, TAB_WIPE_SECONDS
	)
	_tab_tween.tween_property(_tab_wipe, "modulate:a", 0.0, TAB_WIPE_SECONDS)
	_tab_tween.tween_property(target, "modulate:a", 1.0, TAB_WIPE_SECONDS)
	_tab_tween.tween_callback(_finish_tab_wipe).set_delay(TAB_WIPE_SECONDS)


func _finish_tab_wipe() -> void:
	_reset_tab_scrolls()
	if _tab_wipe != null:
		_tab_wipe.visible = false
		_tab_wipe.modulate.a = 1.0
		_tab_wipe.offset_left = -TAB_WIPE_WIDTH
		_tab_wipe.offset_right = 0.0


func _reset_tab_scrolls() -> void:
	for scroll in [_card_scroll, _trap_scroll, _items_scroll, _soul_scroll]:
		if scroll != null:
			scroll.modulate.a = 1.0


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


## Keeps the UNLOCKS drawer in sync with the sidebar and the active stock tab.
## While it is open the three stock scrolls hide; closing it restores whichever
## stock tab was last selected. This is view-only and never touches run state.
func _apply_soul_layer_state() -> void:
	if _soul_layer_open and not _sidebar_visible:
		_soul_layer_open = false
	var open: bool = _soul_layer_open and _sidebar_visible
	if unlock_layer_button != null:
		unlock_layer_button.disabled = not _sidebar_visible
		unlock_layer_button.add_theme_color_override(
			"font_color", SOULS if open else MUTED
		)
	if _soul_scroll != null:
		_soul_scroll.visible = open
	if _card_scroll != null:
		_card_scroll.visible = not open and _tab == TAB_MONSTERS
	if _trap_scroll != null:
		_trap_scroll.visible = not open and _tab == TAB_TRAPS
	if _items_scroll != null:
		_items_scroll.visible = not open and _tab == TAB_ITEMS


## Trap stock: the four cheap traps plus the two always-for-sale masterworks,
## cheapest first. The lock + key pair sits above them; it is the one board
## defense that is not a trap.
func _build_trap_rows() -> void:
	lock_button = _make_lock_row()
	trap_list.add_child(lock_button)
	lock_detail_label = _small_label(
		_lock_detail_text(), MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	lock_detail_label.name = "LockDetail"
	lock_detail_label.custom_minimum_size = Vector2(0.0, LOCK_DETAIL_HEIGHT)
	lock_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock_detail_label.visible = false
	lock_button.mouse_entered.connect(func() -> void: _set_lock_detail_visible(true))
	lock_button.mouse_exited.connect(func() -> void: _set_lock_detail_visible(false))
	trap_list.add_child(lock_detail_label)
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
	var normal: Array[String] = []
	var unlockable: Array[String] = []
	for trap_id in ids:
		if _has_soul_gate(SoulUnlockDef.KIND_TRAP, trap_id):
			unlockable.append(trap_id)
		else:
			normal.append(trap_id)
	for trap_id in normal:
		var card: Button = _make_trap_row(trap_id)
		trap_list.add_child(card)
		trap_buttons[trap_id] = card
	if not unlockable.is_empty():
		trap_list.add_child(_section_label("UNLOCKABLE"))
		for trap_id in unlockable:
			var card: Button = _make_trap_row(trap_id)
			trap_list.add_child(card)
			trap_buttons[trap_id] = card
## Item stock: one card per §8 item, cheapest first. The card description is
## the row's `trait` copy, not a number rebuilt from the effect fields.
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
	var normal: Array[String] = []
	var unlockable: Array[String] = []
	for item_id in ids:
		if _has_soul_gate(SoulUnlockDef.KIND_ITEM, item_id):
			unlockable.append(item_id)
		else:
			normal.append(item_id)
	for item_id in normal:
		_add_item_row(item_id)
	if not unlockable.is_empty():
		items_list.add_child(_section_label("UNLOCKABLE"))
		for item_id in unlockable:
			_add_item_row(item_id)


func _add_item_row(item_id: String) -> void:
	var def: ItemDef = DataDB.get_item_def(item_id)
	if def == null:
		return
	var icon_file: String = str(
		ITEM_ICON_FILES_BY_NAME.get(def.display_name, STOCK_ICON_FILES.get(item_id, ""))
	)
	var card: Button = _make_stock_card(
		item_id,
		def.display_name,
		"%dg" % def.price,
		def.trait_text,
		def.trait_text,
		icon_file
	)
	card.pressed.connect(_on_item_stock_pressed.bind(item_id))
	items_list.add_child(card)
	item_buttons[item_id] = card


## The UNLOCKS layer is options only: it never sells stats. Each card spends
## Souls on an existing store row and stays owned for the session; the seed card
## keeps the replay hook visible/shareable. Gated stock rows also open this loop
## directly, so the layer is a readout, not a required detour.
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

	seed_card_label = _small_label_at("SEED · 0", "SeedLabel", 10.0, 6.0, 210.0, 22.0, MIN_TEXT_SIZE, GOLD)
	seed_card_label.tooltip_text = "Share this seed to replay L6+ draws and seeded events."
	run_card.add_child(seed_card_label)
	last_run_label = _small_label_at(
		"LAST RUN · — · +0 Souls", "LastRunLabel", 10.0, 31.0, 210.0, 20.0,
		MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	run_card.add_child(last_run_label)

	seed_copy_button = _make_button("COPY", false)
	seed_copy_button.name = "SeedCopyButton"
	seed_copy_button.custom_minimum_size = Vector2(48.0, 22.0)
	seed_copy_button.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	seed_copy_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CLICK)
		seed_copy_pressed.emit())
	run_card.add_child(seed_copy_button)
	seed_copy_button.position = Vector2(166.0, 18.0)

	## Debug-only readout: the profile is written silently after each post-raid
	## stat sum / Souls award, but only the LOAD button restores it. The card
	## stays inside UNLOCKS so the normal stock tabs keep their three-tab shape.
	var saved_card := Panel.new()
	saved_card.name = "SavedTotalsCard"
	saved_card.custom_minimum_size = Vector2(0.0, 74.0)
	saved_card.mouse_filter = Control.MOUSE_FILTER_PASS
	saved_card.add_theme_stylebox_override("panel", _style(CARD_FILL, SOULS, 2))
	saved_card.tooltip_text = (
		"Debug profile: Souls + lifetime sum of the four RESULTS stats. "
		+ "LOAD restores it; CLEAR deletes it."
	)
	soul_list.add_child(saved_card)
	saved_totals_label = _small_label_at(
		"SAVED PROFILE · 0 SOULS · 0 RAIDS\n"
		+ "DOWN 0 · THEFT 0g · BOUNTY 0g\nBREACHES 0 · NO AUTO LOAD",
		"SavedTotalsLabel", 8.0, 6.0, 226.0, 62.0,
		MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	saved_card.add_child(saved_totals_label)

	var unlock_header := _section_label("UNLOCKS")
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
		var kind_label: String = def.kind
		var card: Button = _make_stock_card(
			unlock_id,
			def.display_name,
			"%d SOULS" % def.cost,
			def.subtitle_text,
			"Spend %d Souls to permanently unlock %s for this session; then its %s row buys with gold." % [
				def.cost, def.display_name, kind_label
			]
		)
		card.name = "Soul%sCard" % unlock_id.capitalize()
		card.pressed.connect(_on_soul_unlock_pressed.bind(unlock_id))
		soul_list.add_child(card)
		soul_buttons[unlock_id] = card


func _on_soul_unlock_pressed(unlock_id: String) -> void:
	_play_ui_sfx(UI_SFX_CONFIRM)
	soul_unlock_pressed.emit(unlock_id)


## A gated stock row is the first click of the two-step layer. It emits the
## unlock request, never a placement; the controller spends Souls through
## GameState. Once owned, the same row emits the ordinary stock signal so its
## next click arms the normal gold purchase.
func _on_monster_stock_pressed(def_id: String) -> void:
	_play_ui_sfx(UI_SFX_CLICK)
	var gate_id: String = _locked_gate_id(SoulUnlockDef.KIND_MONSTER, def_id)
	if not gate_id.is_empty():
		soul_unlock_pressed.emit(gate_id)
		return
	monster_pressed.emit(def_id)


func _on_trap_stock_pressed(trap_id: String) -> void:
	_play_ui_sfx(UI_SFX_CLICK)
	var gate_id: String = _locked_gate_id(SoulUnlockDef.KIND_TRAP, trap_id)
	if not gate_id.is_empty():
		soul_unlock_pressed.emit(gate_id)
		return
	trap_pressed.emit(trap_id)


func _on_item_stock_pressed(item_id: String) -> void:
	_play_ui_sfx(UI_SFX_CLICK)
	var gate_id: String = _locked_gate_id(SoulUnlockDef.KIND_ITEM, item_id)
	if not gate_id.is_empty():
		soul_unlock_pressed.emit(gate_id)
		return
	item_pressed.emit(item_id)


func _locked_gate_id(kind: String, ref_id: String) -> String:
	var gate_id: String = str(_soul_gates.get("%s:%s" % [kind, ref_id], ""))
	if gate_id.is_empty() or _soul_vault == null or _soul_vault.is_unlocked(gate_id):
		return ""
	return gate_id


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
		_apply_card_enabled(card)
		var price_label: Label = card.get_node_or_null("Price")
		if price_label != null:
			price_label.text = "OWNED" if owned else "%d SOULS" % def.cost
			price_label.add_theme_color_override(
				"font_color", MUTED if owned else SOULS
			)
		var kind_label: String = def.kind
		card.tooltip_text = (
			"%s — %s\n%s" % [
				def.display_name,
				"owned for this session" if owned else (
					"%d Souls · permanently unlock %s for this session, then buy with gold" % [
						def.cost, kind_label
					]
				),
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
		var gate_def: SoulUnlockDef = DataDB.get_soul_unlock(gate_id)
		_apply_gate_to_card(
			monster_card,
			not unlocked,
			"%dg" % (0 if monster_def == null else monster_def.cost),
			"" if monster_def == null else monster_def.trait_text,
			0 if gate_def == null else gate_def.cost,
			monster_price_labels.get(monster_id, null)
		)
	for trap_id in trap_buttons:
		var trap_gate_id: String = str(_soul_gates.get("trap:%s" % str(trap_id), ""))
		if trap_gate_id.is_empty():
			continue
		var trap_card: Button = trap_buttons[trap_id]
		var trap_def: TrapDef = DataDB.get_trap_def(str(trap_id))
		var trap_unlocked: bool = _soul_vault != null and _soul_vault.is_unlocked(trap_gate_id)
		var trap_gate_def: SoulUnlockDef = DataDB.get_soul_unlock(trap_gate_id)
		_apply_gate_to_card(
			trap_card,
			not trap_unlocked,
			"%dg" % DataDB.get_trap_price(str(trap_id)),
			"" if trap_def == null else trap_def.trait_text,
			0 if trap_gate_def == null else trap_gate_def.cost,
			trap_price_labels.get(trap_id, null)
		)
	for item_id in item_buttons:
		var item_gate_id: String = str(_soul_gates.get("item:%s" % str(item_id), ""))
		if item_gate_id.is_empty():
			continue
		var item_card: Button = item_buttons[item_id]
		var item_def: ItemDef = DataDB.get_item_def(str(item_id))
		var item_unlocked: bool = _soul_vault != null and _soul_vault.is_unlocked(item_gate_id)
		var item_gate_def: SoulUnlockDef = DataDB.get_soul_unlock(item_gate_id)
		_apply_gate_to_card(
			item_card,
			not item_unlocked,
			"%dg" % (0 if item_def == null else item_def.price),
			"" if item_def == null else item_def.trait_text,
			0 if item_gate_def == null else item_gate_def.cost
		)


## A Souls-locked card stays clickable in the stock list: its first click opens
## the permanent unlock layer instead of arming stock. Its price reads as the
## Souls unlock cost in purple (e.g. "20 SOULS") until that click succeeds, then
## the normal gold price returns for the second click.
func _apply_gate_to_card(
	card: Button, locked: bool, unlocked_price: String, effect_text: String,
	soul_cost: int, visible_price: Label = null
) -> void:
	card.disabled = not _sidebar_visible
	_apply_card_enabled(card)
	# Every shared style pass reads this so a selection refresh cannot repaint a
	# locked card's purple Souls price back to its normal colour.
	card.set_meta("souls_locked", locked)
	var price_text: String = ("%d SOULS" % soul_cost) if locked else unlocked_price
	var price_color: Color = SOULS if locked else GOLD
	var price_label: Label = _stock_title_label(card, "Price")
	if price_label != null:
		price_label.text = price_text
		price_label.add_theme_color_override("font_color", price_color)
	# Monster cards keep the visible price (and its gold coin) in the card title
	# row; the coin only belongs beside a gold price, so a Souls lock replaces it.
	if visible_price != null:
		visible_price.text = price_text
		visible_price.add_theme_color_override("font_color", price_color)
		var gold_icon: Control = visible_price.get_node_or_null("../GoldIcon") as Control
		if gold_icon != null:
			gold_icon.visible = not locked
	var gold_cost: Label = card.find_child("GoldCost", true, false) as Label
	if gold_cost != null:
		gold_cost.text = unlocked_price
		gold_cost.visible = locked
		gold_cost.add_theme_color_override("font_color", GOLD)
	if locked:
		card.tooltip_text = "%s — click to unlock permanently for %d Souls; then buy with gold (%s)." % [
			effect_text, soul_cost, unlocked_price
		]
	else:
		var name_label: Label = _stock_title_label(card, "Name")
		card.tooltip_text = "%s — %s" % [
			name_label.text if name_label != null else card.name, effect_text
		]


## Monsters tab: the hatched reserve (top, while non-empty), direct stock, then
## the egg section, then Souls-locked stock. Egg-only monsters (Dragon Whelp)
## live in the egg section, so direct stock is the cheapest-first roster of Buy
## Monster cards. Each card leads with its 32px CC0 icon, name, and gold price,
## then the roster description alone at one size larger than the sidebar floor.
func _has_soul_gate(kind: String, ref_id: String) -> bool:
	var defs: Dictionary = DataDB.get_soul_unlocks()
	for unlock_id in defs:
		var unlock: SoulUnlockDef = defs[unlock_id] as SoulUnlockDef
		if unlock != null and unlock.kind == kind and unlock.ref_id == ref_id:
			return true
	return false


func _build_monster_rows(card_list: VBoxContainer) -> void:
	var defs: Dictionary = DataDB.get_monster_defs()
	var ids: Array = _monster_ids_by_cost(defs)
	var normal: Array[String] = []
	var unlockable: Array[String] = []
	for id in ids:
		var def: MonsterDef = defs.get(id, null)
		if def != null and def.egg_only:
			continue
		var sid: String = str(id)
		if _has_soul_gate(SoulUnlockDef.KIND_MONSTER, sid):
			unlockable.append(sid)
		else:
			normal.append(sid)
	_build_reserve_section(card_list)
	for id in normal:
		card_list.add_child(_make_monster_row(id))
	_build_egg_rows(card_list)
	if not unlockable.is_empty():
		card_list.add_child(_section_label("UNLOCKABLE"))
		for id in unlockable:
			card_list.add_child(_make_monster_row(id))


## Hatched reserve pinned to the top of the Monsters tab, above direct stock.
## The whole section hides while empty so the tab has no dead space, and its
## header is the first child of its own VBox so its local y is always 0 (the
## header drop never captures a stale layout position from the egg section).
func _build_reserve_section(card_list: VBoxContainer) -> void:
	reserve_section = _make_list(card_list, "ReserveSection", 4)
	reserve_section.visible = false
	reserve_header = _section_label("HATCHED MONSTERS!")
	reserve_header.name = "ReserveHeader"
	reserve_section.add_child(reserve_header)
	reserve_list = _make_list(reserve_section, "ReserveList", 4)
	var empty_label := _small_label("No monsters waiting.", MIN_TEXT_SIZE, MUTED, _get_body_font())
	empty_label.name = "EmptyReserve"
	reserve_list.add_child(empty_label)


## Egg section inside the Monsters tab: what an egg is, how many are incubating,
## then the BUY EGGS divider and one Buy Egg card per egg row. The card is the
## purchase button; there is no Buy Monster control here, and the section never
## sells the hatched monster. Lives between direct stock and UNLOCKABLE.
func _build_egg_rows(card_list: VBoxContainer) -> void:
	egg_list = _make_list(card_list, "EggList", 4)
	var section_header := _section_label("EGGS")
	section_header.name = "EggSectionHeader"
	egg_list.add_child(section_header)

	egg_description_label = _small_label(
		EGG_SECTION_DESCRIPTION, MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	egg_description_label.name = "EggDescription"
	egg_description_label.custom_minimum_size = Vector2(0.0, 40.0)
	egg_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	egg_description_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	egg_list.add_child(egg_description_label)

	egg_status_label = _section_label("0 incubating · 0 reserve")
	egg_status_label.name = "EggStatusLabel"
	egg_list.add_child(egg_status_label)

	monsters_header = _section_label("BUY EGGS")
	monsters_header.name = "MonstersHeader"
	egg_list.add_child(monsters_header)

	var defs: Dictionary = DataDB.get_egg_defs()
	for egg_id in _egg_ids_by_price(defs):
		_make_egg_row(str(egg_id))


## Lock/key copy is shared by the card tooltip and the hover-expanded label so
## the two-click flow and the free-marker consequence never drift.
func _lock_tooltip() -> String:
	return (
		"Place the one %dg lock + key: PLACE LOCK on a built corridor, then "
		+ "PLACE KEY in a room. Wizards have chance to pick the lock."
	) % DataDB.get_cost("lock_and_key")


func _lock_detail_text() -> String:
	return (
		"PLACE LOCK: CLICK BUILT CORRIDOR\n"
		+ "PLACE KEY: CLICK OPEN ROOM\n"
		+ "Wizards may open lock."
	)


func _set_lock_detail_visible(visible: bool) -> void:
	if lock_detail_label == null:
		return
	lock_detail_label.visible = visible and not (
		lock_button != null and lock_button.disabled
	)


## Tooltip copy is shared by the creation and phase-refresh paths so the
## fragile/incubation warning never drifts between them.
func _egg_tooltip(egg_def: EggDef, display_name: String) -> String:
	if egg_def == null:
		return "No egg row for %s." % display_name
	var base: String = (
		"Buy a %s — %dg, %d HP." % [
			egg_def.display_name, egg_def.price, egg_def.hatch_hp
		]
	)
	return (
		base + "\nFRAGILE. INCUBATES FOR %s.\nNO REFUND — DESTROYED = NO HATCH"
	) % egg_def.raids_text().to_upper()

## The hover-expanded label under Buy Egg: it leads with the incubation wait in
## completed raids (§7), then why an egg is a gamble instead of a normal guard.
func _egg_detail_text(egg_def: EggDef) -> String:
	if egg_def == null:
		return "NO EGG ROW"
	return ""



## The egg warning is its own list child, so toggling it pushes the next card
## down instead of overlapping it. Only one Buy Egg card stays expanded at a time.
func _set_egg_detail_visible(def_id: String, visible: bool) -> void:
	if visible:
		for other_id in monster_egg_details:
			if str(other_id) != def_id:
				_set_egg_detail_visible(str(other_id), false)
	var detail: Label = monster_egg_details.get(def_id, null)
	if detail == null:
		return
	detail.visible = visible


func _hide_egg_details() -> void:
	for def_id in monster_egg_details:
		_set_egg_detail_visible(str(def_id), false)


## Roster copy alone; the stat lines render in their own `Stats` block and the
## keyword pills in `Tags`, so this label never carries raw numbers.
func _monster_description_text(def: MonsterDef) -> String:
	if def == null:
		return "—"
	return def.desc


## One roster card: the 32px monster chip, name, and gold price share the top
## row; two stat lines and optional PIERCE/RANGED pills follow; the description
## fills the rest at one size above the UI floor. The card itself is the Buy
## Monster button; egg-only monsters never reach it.
func _make_monster_row(def_id: String) -> Button:
	var def: MonsterDef = DataDB.get_monster_def(def_id)
	var display_name: String = def_id.capitalize() if def == null else def.display_name
	var cost: int = -1 if def == null else def.cost
	var has_tags: bool = def != null and (def.ranged or def.pierce)
	var description_top: float = _monster_description_top(has_tags)

	var card := Button.new()
	card.name = "%sCard" % display_name.replace(" ", "")
	card.custom_minimum_size = Vector2(
		0.0, description_top + MONSTER_DESCRIPTION_HEIGHT + MONSTER_CARD_BOTTOM_PAD
	)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(_on_monster_stock_pressed.bind(def_id))
	_connect_button_squash(card)
	_connect_card_lift(card)
	# The shared style pass keeps this price gold instead of the muted stock price.
	card.set_meta("gold_price", true)
	card.tooltip_text = "Buy a %s for %dg" % [display_name, cost]

	# Title row: monster icon, name, then the gold coin + price. Absolutely
	# positioned like the other stock cards so a scrollbar cannot reflow it.
	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.anchor_right = 1.0
	actions.offset_left = 4.0
	actions.offset_right = -4.0
	actions.offset_top = 3.0
	actions.offset_bottom = 3.0 + CARD_HEIGHT
	actions.add_theme_constant_override("separation", MONSTER_ICON_GAP)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(actions)

	var icon := _make_monster_portrait_icon(def_id)
	if icon == null:
		var icon_file: String = str(MONSTER_ICON_FILES.get(def_id, ""))
		icon = _make_icon(icon_file, "DescriptionIcon")
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(icon)

	var title_name := _small_label(display_name, 13, TEXT)
	title_name.name = "Name"
	title_name.clip_text = true
	title_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(title_name)

	var price_box := VBoxContainer.new()
	price_box.name = "PriceBox"
	price_box.add_theme_constant_override("separation", 0)
	price_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(price_box)

	var price_row := HBoxContainer.new()
	price_row.name = "PriceRow"
	price_row.add_theme_constant_override("separation", 2)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_box.add_child(price_row)

	var coin := _make_icon("I_GoldCoin.png", "GoldIcon", 14.0)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_row.add_child(coin)

	var title_price := _small_label("%dg" % cost, MIN_TEXT_SIZE, GOLD)
	title_price.name = "Price"
	title_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price_row.add_child(title_price)
	monster_price_labels[def_id] = title_price

	var gold_cost := _small_label("%dg" % cost, MIN_TEXT_SIZE, MUTED)
	gold_cost.name = "GoldCost"
	gold_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_cost.visible = false
	price_box.add_child(gold_cost)

	# Stats: two dim-caption / bright-value rows so the numbers read as columns.
	var stats := VBoxContainer.new()
	stats.name = "Stats"
	stats.anchor_right = 1.0
	stats.offset_left = 4.0
	stats.offset_right = -4.0
	stats.offset_top = MONSTER_STAT_TOP
	stats.offset_bottom = MONSTER_STAT_TOP + MONSTER_STAT_LINE_HEIGHT * 2.0
	stats.add_theme_constant_override("separation", 0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stats)
	stats.add_child(_monster_stat_line([
		["ATK", "—" if def == null else str(def.attack)],
		["HP", "—" if def == null else str(def.max_hp)],
		["SPD", "—" if def == null else def.speed.to_upper()],
	]))
	stats.add_child(_monster_stat_line([
		["ATK SPD", "—" if def == null else "%ss" % _stat_number(def.attack_interval_s)],
		["REGEN", "—" if def == null else "%s/s" % _stat_number(def.regen)],
	]))

	# Keyword pills sit between the stats and the description: warm PIERCE,
	# cool RANGED, each only on the monsters that actually have it.
	if has_tags:
		var tags := HBoxContainer.new()
		tags.name = "Tags"
		tags.anchor_right = 1.0
		tags.offset_left = 4.0
		tags.offset_right = -4.0
		tags.offset_top = MONSTER_STAT_TOP + MONSTER_STAT_LINE_HEIGHT * 2.0 + 4.0
		tags.offset_bottom = tags.offset_top + MONSTER_TAG_HEIGHT
		tags.add_theme_constant_override("separation", 4)
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tags)
		if def.pierce:
			tags.add_child(
				_monster_keyword_pill("PIERCE", PIERCE_TEXT, PIERCE_FILL, PIERCE_EDGE)
			)
		if def.ranged:
			tags.add_child(
				_monster_keyword_pill("RANGED", RANGED_TEXT, RANGED_FILL, RANGED_EDGE)
			)

	var description := _small_label(
		_monster_description_text(def), MIN_TEXT_SIZE + 1, MUTED, _get_body_font()
	)
	description.name = "Description"
	description.anchor_right = 1.0
	description.anchor_bottom = 1.0
	description.offset_left = 4.0
	description.offset_right = -4.0
	description.offset_top = description_top
	description.offset_bottom = -MONSTER_CARD_BOTTOM_PAD
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 0)
	description.clip_text = true
	card.add_child(description)

	_apply_card_style(card, false)
	monster_rows[def_id] = card
	monster_buttons[def_id] = card
	monster_descriptions[def_id] = description
	monster_icons[def_id] = icon
	return card


## Absolute y of the description box: under the two stat lines and, for a
## keyword monster, under the pill row.
func _monster_description_top(has_tags: bool) -> float:
	var top: float = MONSTER_STAT_TOP + MONSTER_STAT_LINE_HEIGHT * 2.0 + 4.0
	if has_tags:
		top += MONSTER_TAG_HEIGHT + 2.0
	return top


## Absolute y of an egg row's description box: under the discount banner and its
## single stat line. Reserved heights keep the three blocks from overlapping.
func _egg_description_top() -> float:
	return EGG_STAT_TOP + MONSTER_STAT_LINE_HEIGHT + 4.0


## "1.2" / "1" — one decimal with the trailing ".0" trimmed so whole seconds
## read cleanly and the stat column stays narrow.
func _stat_number(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")


## One stat row of caption/value cells, e.g. "ATK 16    HP 60    SPD FAST".
func _monster_stat_line(pairs: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for pair in pairs:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var caption := _small_label(str(pair[0]), MIN_TEXT_SIZE, MUTED)
		caption.name = "Caption"
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(caption)
		var value := _small_label(str(pair[1]), MIN_TEXT_SIZE, TEXT)
		value.name = "Value"
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(value)
		row.add_child(cell)
	return row


## Keyword pill under the stat lines. A Label with a padded StyleBoxFlat keeps it
## a single node; the shared card style pass leaves pills coloured.
func _monster_keyword_pill(
	text: String, font_color: Color, fill: Color, edge: Color
) -> Label:
	var pill := _small_label(text, MIN_TEXT_SIZE, font_color)
	pill.name = "Pill"
	var style := _style(fill, edge, 1, 6)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("normal", style)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pill


## Lock + key card: same layout family as trap rows so it doesn't read like a
## different store system. Detail text is a separate hover label added by the
## trap list builder.
func _make_lock_row() -> Button:
	var display_name: String = "LOCK + KEY"
	var price: int = DataDB.get_cost("lock_and_key")
	var description_top: float = _monster_description_top(false)

	var card := Button.new()
	card.name = "LockKeyCard"
	card.custom_minimum_size = Vector2(
		0.0, description_top + MONSTER_DESCRIPTION_HEIGHT + MONSTER_CARD_BOTTOM_PAD
	)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CLICK)
		lock_pressed.emit())
	_connect_button_squash(card)
	_connect_card_lift(card)
	card.set_meta("gold_price", true)
	card.tooltip_text = _lock_tooltip()

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.anchor_right = 1.0
	actions.offset_left = 4.0
	actions.offset_right = -4.0
	actions.offset_top = 3.0
	actions.offset_bottom = 3.0 + CARD_HEIGHT
	actions.add_theme_constant_override("separation", MONSTER_ICON_GAP)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(actions)

	var icon_file: String = str(STOCK_ICON_FILES.get("lock", ""))
	if not icon_file.is_empty():
		var icon := _make_icon(icon_file, "DescriptionIcon")
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		actions.add_child(icon)

	var title_name := _small_label(display_name, MIN_TEXT_SIZE, TEXT)
	title_name.name = "Name"
	title_name.clip_text = true
	title_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(title_name)

	var price_box := VBoxContainer.new()
	price_box.name = "PriceBox"
	price_box.add_theme_constant_override("separation", 0)
	price_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(price_box)

	var price_row := HBoxContainer.new()
	price_row.name = "PriceRow"
	price_row.add_theme_constant_override("separation", 2)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_box.add_child(price_row)

	var coin := _make_icon("I_GoldCoin.png", "GoldIcon", 14.0)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_row.add_child(coin)

	var title_price := _small_label("%dg" % price, MIN_TEXT_SIZE, GOLD)
	title_price.name = "Price"
	title_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price_row.add_child(title_price)

	var gold_cost := _small_label("%dg" % price, MIN_TEXT_SIZE, MUTED)
	gold_cost.name = "GoldCost"
	gold_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_cost.visible = false
	price_box.add_child(gold_cost)

	var stats := VBoxContainer.new()
	stats.name = "Stats"
	stats.anchor_right = 1.0
	stats.offset_left = 4.0
	stats.offset_right = -4.0
	stats.offset_top = MONSTER_STAT_TOP
	stats.offset_bottom = MONSTER_STAT_TOP + MONSTER_STAT_LINE_HEIGHT * 2.0
	stats.add_theme_constant_override("separation", 0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stats)
	stats.add_child(_monster_stat_line([["TYPE", "LOCK"], ["LIMIT", "1"], ["RESET", "RAID"]]))
	stats.add_child(_monster_stat_line([["PLACE", "CORRIDOR"], ["THEN", "KEY ROOM"]]))

	var description := _small_label(
		"one per dungeon — regenerates each raid\nclick a built corridor, then a room",
		MIN_TEXT_SIZE + 1, MUTED, _get_body_font()
	)
	description.name = "Description"
	description.anchor_right = 1.0
	description.anchor_bottom = 1.0
	description.offset_left = 4.0
	description.offset_right = -4.0
	description.offset_top = description_top
	description.offset_bottom = -MONSTER_CARD_BOTTOM_PAD
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 0)
	description.clip_text = true
	card.add_child(description)

	_apply_card_style(card, false)
	return card


## One trap card: same layout as a monster roster card. Stats show DMG / DMG/S /
## CD then TARGET / DUR; keyword pills mark PIERCE / MULTI-TARGET / UNDETECTABLE.
func _make_trap_row(trap_id: String) -> Button:
	var def: TrapDef = DataDB.get_trap_def(trap_id)
	var display_name: String = trap_id.capitalize() if def == null else def.display_name
	var price: int = DataDB.get_trap_price(trap_id)
	var has_tags: bool = def != null and (def.pierce or def.is_room_target() or def.undetectable)
	var description_top: float = _monster_description_top(has_tags)

	var card := Button.new()
	card.name = "%sCard" % display_name.replace(" ", "")
	card.custom_minimum_size = Vector2(
		0.0, description_top + MONSTER_DESCRIPTION_HEIGHT + MONSTER_CARD_BOTTOM_PAD
	)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(_on_trap_stock_pressed.bind(trap_id))
	_connect_button_squash(card)
	_connect_card_lift(card)
	card.set_meta("gold_price", true)
	card.tooltip_text = "%s — %dg" % [display_name, price]

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.anchor_right = 1.0
	actions.offset_left = 4.0
	actions.offset_right = -4.0
	actions.offset_top = 3.0
	actions.offset_bottom = 3.0 + CARD_HEIGHT
	actions.add_theme_constant_override("separation", MONSTER_ICON_GAP)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(actions)

	var icon_file: String = str(STOCK_ICON_FILES.get(trap_id, ""))
	var icon := _make_icon(icon_file, "DescriptionIcon")
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(icon)

	var title_name := _small_label(display_name, 13, TEXT)
	title_name.name = "Name"
	title_name.clip_text = true
	title_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(title_name)

	var price_box := VBoxContainer.new()
	price_box.name = "PriceBox"
	price_box.add_theme_constant_override("separation", 0)
	price_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(price_box)

	var price_row := HBoxContainer.new()
	price_row.name = "PriceRow"
	price_row.add_theme_constant_override("separation", 2)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_box.add_child(price_row)

	var coin := _make_icon("I_GoldCoin.png", "GoldIcon", 14.0)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_row.add_child(coin)

	var title_price := _small_label("%dg" % price, MIN_TEXT_SIZE, GOLD)
	title_price.name = "Price"
	title_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price_row.add_child(title_price)
	trap_price_labels[trap_id] = title_price

	var gold_cost := _small_label("%dg" % price, MIN_TEXT_SIZE, MUTED)
	gold_cost.name = "GoldCost"
	gold_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_cost.visible = false
	price_box.add_child(gold_cost)

	var stats := VBoxContainer.new()
	stats.name = "Stats"
	stats.anchor_right = 1.0
	stats.offset_left = 4.0
	stats.offset_right = -4.0
	stats.offset_top = MONSTER_STAT_TOP
	stats.offset_bottom = MONSTER_STAT_TOP + MONSTER_STAT_LINE_HEIGHT * 2.0
	stats.add_theme_constant_override("separation", 0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stats)
	stats.add_child(_monster_stat_line(_trap_stat_line_one(def)))
	stats.add_child(_monster_stat_line(_trap_stat_line_two(def)))

	if has_tags:
		var tags := HBoxContainer.new()
		tags.name = "Tags"
		tags.anchor_right = 1.0
		tags.offset_left = 4.0
		tags.offset_right = -4.0
		tags.offset_top = MONSTER_STAT_TOP + MONSTER_STAT_LINE_HEIGHT * 2.0 + 4.0
		tags.offset_bottom = tags.offset_top + MONSTER_TAG_HEIGHT
		tags.add_theme_constant_override("separation", 4)
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tags)
		if def.pierce:
			tags.add_child(_monster_keyword_pill("PIERCE", PIERCE_TEXT, PIERCE_FILL, PIERCE_EDGE))
		if def.is_room_target():
			tags.add_child(
				_monster_keyword_pill("MULTI-TARGET", MULTI_TARGET_TEXT, MULTI_TARGET_FILL, MULTI_TARGET_EDGE)
			)
		if def.undetectable:
			tags.add_child(
				_monster_keyword_pill("UNDETECTABLE", UNDETECTABLE_TEXT, UNDETECTABLE_FILL, UNDETECTABLE_EDGE)
			)

	var description_text: String = "" if def == null else def.trait_text
	if def != null and def.undetectable:
		description_text += " · %d per dungeon" % RoomValidator.STEALTH_TRAP_CAP
	var description := _small_label(
		description_text, MIN_TEXT_SIZE + 1, MUTED, _get_body_font()
	)
	description.name = "Description"
	description.anchor_right = 1.0
	description.anchor_bottom = 1.0
	description.offset_left = 4.0
	description.offset_right = -4.0
	description.offset_top = description_top
	description.offset_bottom = -MONSTER_CARD_BOTTOM_PAD
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 0)
	description.clip_text = true
	card.add_child(description)

	_apply_card_style(card, false)
	return card


func _trap_stat_line_one(def: TrapDef) -> Array:
	if def == null:
		return [["DMG", "—"], ["DMG/S", "—"], ["CD", "—"]]
	var dmg: String = "—"
	if def.damage > 0:
		dmg = str(def.damage)
	elif def.damage_percent > 0.0:
		dmg = "%d%%" % roundi(def.damage_percent * 100.0)
	elif def.damage < 0:
		dmg = "+5g"
	var dps: String = "—" if def.dot_per_second <= 0 else str(def.dot_per_second)
	return [
		["DMG", dmg],
		["DMG/S", dps],
		["CD", "%ss" % _stat_number(def.cooldown_s)],
	]


func _trap_stat_line_two(def: TrapDef) -> Array:
	if def == null:
		return [["TARGET", "—"], ["DUR", "—"]]
	var target: String = "ROOM" if def.is_room_target() else "SINGLE"
	var dur: String = "—" if def.duration_s <= 0.0 else "%ss" % _stat_number(def.duration_s)
	return [
		["TARGET", target],
		["DUR", dur],
	]


## One Buy Egg stock card in the Monsters-tab egg section. The card itself is
## the purchase button, styled like monster cards: icon/name/price title row, a
## bright yellow discount banner, one stat line, and a short description.
## Hovering expands the fragile/incubation warning beneath it.
func _make_egg_row(egg_id: String) -> void:
	var egg_def: EggDef = DataDB.get_egg_def(egg_id)
	if egg_def == null:
		return
	var monster_id: String = egg_def.monster_id
	var display_name: String = egg_def.display_name
	var cost: int = egg_def.price
	var description: String = "Fragile egg. Hatches a %s." % egg_def.monster_name
	var description_top: float = _egg_description_top()

	var card := Button.new()
	card.name = "BuyEgg_%s" % monster_id
	card.custom_minimum_size = Vector2(
		0.0, description_top + EGG_DESCRIPTION_HEIGHT + MONSTER_CARD_BOTTOM_PAD
	)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CLICK)
		egg_pressed.emit(egg_id))
	_connect_button_squash(card)
	card.set_meta("gold_price", true)
	card.tooltip_text = "Buy %s for %dg" % [display_name, cost]

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.anchor_right = 1.0
	actions.offset_left = 4.0
	actions.offset_right = -4.0
	actions.offset_top = 3.0
	actions.offset_bottom = 3.0 + CARD_HEIGHT
	actions.add_theme_constant_override("separation", MONSTER_ICON_GAP)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(actions)

	var icon_file: String = str(MONSTER_ICON_FILES.get(monster_id, ""))
	var icon := _make_monster_portrait_icon(monster_id)
	if icon == null:
		icon = _make_icon(icon_file, "DescriptionIcon")
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(icon)

	var title_name := _small_label(display_name, 13, TEXT)
	title_name.name = "Name"
	title_name.clip_text = true
	title_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(title_name)

	var price_box := HBoxContainer.new()
	price_box.name = "PriceBox"
	price_box.add_theme_constant_override("separation", 2)
	price_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(price_box)

	var coin := _make_icon("I_GoldCoin.png", "GoldIcon", 14.0)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_box.add_child(coin)

	var title_price := _small_label("%dg" % cost, MIN_TEXT_SIZE, GOLD)
	title_price.name = "Price"
	title_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price_box.add_child(title_price)

	# Bright yellow discount strip: derives the real percent off from the
	# economy table and pairs it with the hatch monster's full price, so the
	# banner never drifts if egg_price_percent is retuned.
	var monster_def: MonsterDef = DataDB.get_monster_def(monster_id)
	var full_price: int = egg_def.price if monster_def == null else monster_def.cost
	var percent_off: int = maxi(0, 100 - DataDB.get_egg_price_percent())
	var discount_banner := _small_label(
		"%d%% OFF · WAS %dg" % [percent_off, full_price],
		MIN_TEXT_SIZE,
		EGG_DISCOUNT_INK
	)
	discount_banner.name = "DiscountBanner"
	discount_banner.anchor_right = 1.0
	discount_banner.offset_left = 4.0
	discount_banner.offset_right = -4.0
	discount_banner.offset_top = EGG_DISCOUNT_TOP
	discount_banner.offset_bottom = EGG_DISCOUNT_TOP + EGG_DISCOUNT_HEIGHT
	discount_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	discount_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var banner_style := _style(EGG_DISCOUNT_FILL, EGG_DISCOUNT_EDGE, 1, 6)
	banner_style.content_margin_left = 4.0
	banner_style.content_margin_right = 4.0
	banner_style.content_margin_top = 0.0
	banner_style.content_margin_bottom = 0.0
	discount_banner.add_theme_stylebox_override("normal", banner_style)
	card.add_child(discount_banner)

	var stats := VBoxContainer.new()
	stats.name = "Stats"
	stats.anchor_right = 1.0
	stats.offset_left = 4.0
	stats.offset_right = -4.0
	stats.offset_top = EGG_STAT_TOP
	stats.offset_bottom = EGG_STAT_TOP + MONSTER_STAT_LINE_HEIGHT
	stats.add_theme_constant_override("separation", 0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stats)
	stats.add_child(_monster_stat_line([
		["TIME TO HATCH", egg_def.raids_text()],
		["HP", str(egg_def.hatch_hp)],
	]))

	var description_label := _small_label(
		description, MIN_TEXT_SIZE + 1, MUTED, _get_body_font()
	)
	description_label.name = "Description"
	description_label.anchor_right = 1.0
	description_label.offset_left = 6.0
	description_label.offset_right = -4.0
	description_label.offset_top = description_top
	description_label.offset_bottom = description_top + EGG_DESCRIPTION_HEIGHT
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(description_label)

	var egg_detail := _small_label(
		_egg_detail_text(egg_def), MIN_TEXT_SIZE, MUTED, _get_body_font()
	)
	egg_detail.name = "EggDetail_%s" % monster_id
	egg_detail.custom_minimum_size = Vector2(0.0, EGG_DETAIL_HEIGHT)
	egg_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	egg_detail.visible = false
	card.mouse_entered.connect(func() -> void:
		_set_egg_detail_visible(monster_id, true)
	)
	card.mouse_exited.connect(func() -> void:
		_set_egg_detail_visible(monster_id, false)
	)
	egg_list.add_child(card)
	egg_list.add_child(egg_detail)
	monster_egg_buttons[monster_id] = card
	monster_egg_details[monster_id] = egg_detail

func set_egg_status(incubating: int, reserve_count: int) -> void:
	if egg_status_label != null:
		egg_status_label.text = "%d incubating · %d reserve" % [incubating, reserve_count]


## Rebuilds the reserve cards. Placement is free, so each card is "READY" and
## the controller turns a card click into a room click.
func set_reserve(monsters: Array[MonsterState]) -> void:
	if reserve_list == null:
		return
	# No hatched monsters means no HATCHED MONSTERS! section. The whole top
	# section hides so the tab has no dead space; incubation and the egg stock
	# stay visible via set_egg_status() / the egg section below direct stock.
	var has_reserve: bool = not monsters.is_empty()
	var was_visible: bool = reserve_section != null and reserve_section.visible
	if reserve_section != null:
		reserve_section.visible = has_reserve
	if reserve_header != null:
		reserve_header.visible = has_reserve
	reserve_list.visible = has_reserve
	# Presentation-only: the header drops in on the empty -> first-hatch edge and
	# resets on the last-hatch -> empty edge. A refresh or deploy that keeps at
	# least one reserve card never re-arms the entrance.
	if has_reserve and not was_visible:
		_play_hatched_header_drop()
	elif not has_reserve:
		_reset_hatched_header()
	var signature_parts := PackedStringArray()
	for monster in monsters:
		signature_parts.append("0" if monster == null else str(monster.instance_id))
	var signature: String = ",".join(signature_parts)
	if signature == _reserve_signature:
		return
	_reserve_signature = signature
	# Compare before the rebuild so a deploy/sort does not re-pop old cards.
	var incoming_ids: Dictionary = {}
	for monster in monsters:
		if monster != null:
			incoming_ids[monster.instance_id] = true
	var fresh_ids: Dictionary = {}
	for id in incoming_ids:
		if not _known_reserve_ids.has(id):
			fresh_ids[id] = true
	_known_reserve_ids = incoming_ids
	_clear_reserve_pops()
	for child in reserve_list.get_children():
		reserve_list.remove_child(child)
		child.queue_free()
	reserve_buttons.clear()
	if monsters.is_empty():
		var empty_label := _small_label("No monsters waiting.", MIN_TEXT_SIZE, MUTED, _get_body_font())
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
		_apply_card_enabled(card)
		_apply_card_style(
			card,
			_selected_kind == SELECT_RESERVE and _selected_reserve_id == monster.instance_id,
			true
		)
		if fresh_ids.has(monster.instance_id):
			_play_reserve_pop(card)


func _on_reserve_pressed(monster_id: int) -> void:
	_play_ui_sfx(UI_SFX_CLICK)
	reserve_pressed.emit(monster_id)


## Presentation-only pop for a freshly hatched reserve card. The card sits at
## rest for HATCH_REVEAL_DELAY_SECONDS so its gold rim reads first, then scales
## from a small overshoot back to 1 with a soft back-ease bounce. The card's
## click/pressed handler and every reserve rule stay untouched.
func _play_reserve_pop(card: Button) -> void:
	if not _sidebar_visible or card == null or not is_instance_valid(card):
		return
	var id: int = card.get_instance_id()
	var old_tween: Tween = _reserve_pop_tweens.get(id, null)
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2.ONE
	var tween: Tween = create_tween()
	tween.tween_interval(HATCH_REVEAL_DELAY_SECONDS)
	tween.tween_callback(_start_reserve_pop.bind(card))
	tween.tween_property(card, "scale", Vector2.ONE, RESERVE_POP_SECONDS) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_finish_reserve_pop.bind(id, card, tween))
	_reserve_pop_tweens[id] = tween


## Kicks the pop at the end of its delay: jump to the small scale, then the
## property tween (which starts from the value captured here) bounces back out.
func _start_reserve_pop(card: Button) -> void:
	if is_instance_valid(card):
		card.scale = RESERVE_POP_START


func _finish_reserve_pop(id: int, card: Button, tween: Tween) -> void:
	if is_instance_valid(card):
		card.scale = Vector2.ONE
	if _reserve_pop_tweens.get(id, null) == tween:
		_reserve_pop_tweens.erase(id)


## Kills any in-flight pops and restores every popped card to normal scale.
## Used before a reserve rebuild and when the sidebar hides between phases.
func _clear_reserve_pops() -> void:
	for id in _reserve_pop_tweens:
		var tween: Tween = _reserve_pop_tweens[id]
		if tween != null and tween.is_valid():
			tween.kill()
	for id in _reserve_pop_tweens:
		var card: Button = instance_from_id(int(id)) as Button
		if card != null and is_instance_valid(card):
			card.scale = Vector2.ONE
	_reserve_pop_tweens.clear()


## Presentation-only entrance for the HATCHED MONSTERS! header. It slides down
## from just above its laid-out spot and fades up; no build/raid rule reads it.
func _play_hatched_header_drop() -> void:
	if not _sidebar_visible or reserve_header == null or not is_instance_valid(reserve_header):
		return
	# If a prior drop is somehow still running, restore it to its base first so
	# the captured y is the real resting spot, not a mid-animation offset.
	if _hatched_header_tween != null and _hatched_header_tween.is_valid():
		_hatched_header_tween.kill()
		if _hatched_header_has_base:
			reserve_header.position.y = _hatched_header_base_y
	_hatched_header_tween = null
	# The header is the first child of ReserveSection, so its resting local y is
	# always 0. Never capture a pre-layout position here (that was the stale y
	# that dragged the header over the EGGS heading).
	_hatched_header_base_y = 0.0
	_hatched_header_has_base = true
	# Set the start transform before the tweens are built so Godot captures it as
	# their from-value; the delay then holds the header off-stage while the
	# gold-bordered reserve cards read first. All three tweens share one parallel
	# step, so each carries its own delay and the finish callback waits the sum.
	reserve_header.position.y = _hatched_header_base_y + HATCHED_HEADER_DROP_OFFSET
	reserve_header.modulate.a = 0.0
	_hatched_header_tween = create_tween()
	_hatched_header_tween.set_parallel(true)
	_hatched_header_tween.tween_property(
		reserve_header, "position:y", _hatched_header_base_y, HATCHED_HEADER_DROP_SECONDS
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
		.set_delay(HATCH_REVEAL_DELAY_SECONDS)
	_hatched_header_tween.tween_property(
		reserve_header, "modulate:a", 1.0, HATCHED_HEADER_DROP_SECONDS
	).set_delay(HATCH_REVEAL_DELAY_SECONDS)
	# Parallel callbacks run at t=0 unless delayed; hold this to the drop's end.
	_hatched_header_tween.tween_callback(_finish_hatched_header_drop) \
		.set_delay(HATCH_REVEAL_DELAY_SECONDS + HATCHED_HEADER_DROP_SECONDS)


func _finish_hatched_header_drop() -> void:
	if reserve_header != null and is_instance_valid(reserve_header):
		reserve_header.position.y = _hatched_header_base_y
		reserve_header.modulate.a = 1.0
	_hatched_header_tween = null


## Kills any in-flight drop and restores the header to its resting transform.
## Also used when the sidebar hides so the next first hatch starts clean.
func _reset_hatched_header() -> void:
	if _hatched_header_tween != null and _hatched_header_tween.is_valid():
		_hatched_header_tween.kill()
	_hatched_header_tween = null
	if reserve_header != null and is_instance_valid(reserve_header):
		reserve_header.modulate.a = 1.0
		reserve_header.position.y = _hatched_header_base_y if _hatched_header_has_base else 0.0


## Presentation-only pulse for the incubation line when a raid hatches eggs.
## Only the label's pivot/scale animate; the counts and every build rule are
## already updated by set_egg_status() and stay untouched here.
func pulse_egg_status() -> void:
	if not _sidebar_visible or egg_status_label == null or not is_instance_valid(egg_status_label):
		return
	if _egg_status_pulse_tween != null and _egg_status_pulse_tween.is_valid():
		_egg_status_pulse_tween.kill()
	_egg_status_pulse_tween = null
	egg_status_label.pivot_offset = Vector2(0.0, egg_status_label.size.y * 0.5)
	egg_status_label.scale = Vector2.ONE
	_egg_status_pulse_tween = create_tween()
	_egg_status_pulse_tween.tween_property(
		egg_status_label, "scale", EGG_STATUS_PULSE_SCALE, EGG_STATUS_PULSE_SECONDS * 0.4
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_egg_status_pulse_tween.tween_property(
		egg_status_label, "scale", Vector2.ONE, EGG_STATUS_PULSE_SECONDS * 0.6
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_egg_status_pulse_tween.tween_callback(_finish_egg_status_pulse)


func _finish_egg_status_pulse() -> void:
	if egg_status_label != null and is_instance_valid(egg_status_label):
		egg_status_label.scale = Vector2.ONE
	_egg_status_pulse_tween = null


## Kills any in-flight pulse and restores the incubation line to normal scale.
func _clear_egg_status_pulse() -> void:
	if _egg_status_pulse_tween != null and _egg_status_pulse_tween.is_valid():
		_egg_status_pulse_tween.kill()
	_egg_status_pulse_tween = null
	if egg_status_label != null and is_instance_valid(egg_status_label):
		egg_status_label.scale = Vector2.ONE


## Shared stock card: name top-left, price top-right, effect/subtitle below. Trap,
## lock, and item cards reserve the far-right 32px for their CC0 icon; the Souls
## and reserve cards stay full-width because they have no icon mapping.
func _make_stock_card(
	stock_id: String,
	display_name: String,
	price_text: String,
	subtitle: String,
	tooltip: String,
	icon_file: String = ""
) -> Button:
	var card := Button.new()
	card.name = "%sCard" % display_name.replace(" ", "")
	card.custom_minimum_size = Vector2(0.0, 82.0)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.tooltip_text = "%s — %s" % [display_name, tooltip]
	var resolved_icon: String = icon_file
	if resolved_icon.is_empty() and STOCK_ICON_FILES.has(stock_id):
		resolved_icon = str(STOCK_ICON_FILES[stock_id])
	var has_icon: bool = not resolved_icon.is_empty()

	# Icon cards reserve the far-right chip column and use a compact top row so
	# even the longest Souls price ("10 SOULS") fits beside the name. Iconless
	# cards keep the original wide title/price layout.
	var name_width: float = STOCK_ICON_NAME_WIDTH if has_icon else 122.0
	var name_size: int = MIN_TEXT_SIZE
	var name_label: Label = _small_label_at(
		display_name, "Name", 10.0, 4.0, name_width, 20.0, name_size, TEXT
	)
	if has_icon:
		name_label.text_overrun_behavior = TEXT_TRIM_ELLIPSIS
		# Fixed offsets hold the clipped column; a plain size is re-expanded by
		# the label's text when the stock button is laid out in its list.
		name_label.anchor_left = 0.0
		name_label.anchor_right = 0.0
		name_label.offset_left = 10.0
		name_label.offset_right = 10.0 + name_width
		name_label.offset_top = 4.0
		name_label.offset_bottom = 24.0
	card.add_child(name_label)
	var price_x: float = 128.0 if has_icon else 138.0
	var price_width: float = STOCK_ICON_PRICE_WIDTH if has_icon else 78.0
	var price_size: int = MIN_TEXT_SIZE
	var price_label: Label = _small_label_at(
		price_text, "Price", price_x, 5.0, price_width, 18.0, price_size, GOLD
	)
	if has_icon:
		# Anchor the right edge to the icon-free column. A bare fixed-x label
		# expands with the font's minimum width and can underlap the chip when
		# a visible scrollbar narrows the card.
		price_label.anchor_left = 1.0
		price_label.anchor_right = 1.0
		price_label.offset_left = -(
			STOCK_ICON_INSET + ICON_SIZE + STOCK_ICON_TEXT_GAP + price_width
		)
		price_label.offset_right = -(STOCK_ICON_INSET + ICON_SIZE + STOCK_ICON_TEXT_GAP)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.add_child(price_label)
	# Gold cost is shown when the card is Souls-locked (same layout contract as
	# locked monster/trap cards): purple Souls price on top, gold cost below.
	var gold_cost := _small_label_at(
		price_text, "GoldCost", price_x, 22.0, price_width, 16.0, MIN_TEXT_SIZE, GOLD
	)
	if has_icon:
		gold_cost.anchor_left = 1.0
		gold_cost.anchor_right = 1.0
		gold_cost.offset_left = -(
			STOCK_ICON_INSET + ICON_SIZE + STOCK_ICON_TEXT_GAP + price_width
		)
		gold_cost.offset_right = -(STOCK_ICON_INSET + ICON_SIZE + STOCK_ICON_TEXT_GAP)
	gold_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_cost.visible = false
	card.add_child(gold_cost)
	var sub_width: float = STOCK_ICON_TEXT_WIDTH if has_icon else 206.0
	var subtitle_top: float = 38.0
	if has_icon:
		# A bare Label expands its rect to the full unwrapped copy, which would
		# run under the chip. A fixed-size clip parent keeps the visible column
		# inside the icon-free width while the label keeps its full text/tooltip.
		var clip := Control.new()
		clip.name = "SubtitleClip"
		clip.position = Vector2(10.0, subtitle_top)
		clip.custom_minimum_size = Vector2(sub_width, 40.0)
		clip.size = Vector2(sub_width, 40.0)
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.clip_children = Control.CLIP_CHILDREN_ONLY
		card.add_child(clip)
		var sub_label: Label = _small_label(subtitle, MIN_TEXT_SIZE, MUTED, _get_body_font())
		sub_label.name = "Subtitle"
		sub_label.position = Vector2.ZERO
		sub_label.custom_minimum_size = Vector2(sub_width, 38.0)
		sub_label.size = Vector2(sub_width, 38.0)
		sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_label.clip_text = true
		sub_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		clip.add_child(sub_label)
	else:
		var sub_label: Label = _small_label_at(
			subtitle, "Subtitle", 10.0, subtitle_top, sub_width, 38.0, MIN_TEXT_SIZE, MUTED, _get_body_font()
		)
		sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_label.clip_text = true
		card.add_child(sub_label)
	_attach_stock_icon_file(card, resolved_icon)

	_apply_card_style(card, false)
	_connect_card_lift(card)
	return card


func _small_label_at(
	text: String,
	node_name: String,
	x: float,
	y: float,
	width: float,
	height: float,
	font_size: int,
	color: Color,
	font: Font = null
) -> Label:
	var label := _small_label(text, font_size, color, font)
	label.name = node_name
	label.position = Vector2(x, y)
	label.size = Vector2(width, height)
	return label


func _small_label(
	text: String,
	font_size: int,
	color: Color,
	font: Font = null,
	allow_below_min: bool = false
) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _get_body_font() if font == null else font)
	label.add_theme_font_size_override(
		"font_size", font_size if allow_below_min else text_size(font_size)
	)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Icon-bearing stock cards tuck the label inside a fixed-width clip; older
## iconless cards keep it as a direct child. Both expose the same Subtitle node.
func _stock_subtitle(card: Node) -> Label:
	var label: Label = card.get_node_or_null("Subtitle") as Label
	if label != null:
		return label
	return card.get_node_or_null("SubtitleClip/Subtitle") as Label


## Monster cards nest their title labels under Actions (the price under
## PriceBox); trap/item/lock/Soul cards keep Name/Price as direct children.
func _stock_title_label(card: Node, label_name: String) -> Label:
	var direct: Label = card.get_node_or_null(label_name) as Label
	if direct != null:
		return direct
	if label_name == "Price":
		return card.get_node_or_null("Actions/PriceBox/Price") as Label
	return card.get_node_or_null("Actions/%s" % label_name) as Label


func _icon_texture(file_name: String) -> Texture2D:
	if file_name.is_empty():
		return null
	# Tab icons may name a full res:// path (the bundled egg sprite); stock
	# chips name a file inside the CC0 icon pack.
	var path: String = file_name if file_name.begins_with("res://") else ICON_ROOT + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _make_icon(
	file_name: String, node_name: String, size: float = ICON_SIZE
) -> TextureRect:
	var icon := TextureRect.new()
	icon.name = node_name
	icon.texture = _icon_texture(file_name)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# The pack is 34x34; ignore its expanded rect so chips use the requested size.
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(size, size)
	icon.size = Vector2(size, size)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## Monster portrait from MonsterArt's declared atlas frame (1 frame per monster).
## Falls back to null when no sprite art/portrait is registered.
func _make_monster_portrait_icon(def_id: String, size: float = ICON_SIZE) -> TextureRect:
	var texture: Texture2D = MonsterArt.portrait_texture_for(def_id)
	var region: Rect2 = MonsterArt.portrait_region_for(def_id)
	if texture == null or region.size.x <= 0.0 or region.size.y <= 0.0:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = region
	var icon := TextureRect.new()
	icon.name = "DescriptionIcon"
	icon.texture = atlas
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(size, size)
	icon.size = Vector2(size, size)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## Pins a 32px CC0 chip to the far right of a trap/lock/item stock card. The
## price and subtitle yield width first, so the icon never covers live copy.
## Egg rows pass their hatch monster's chip through an explicit file name.
func _attach_stock_icon_file(card: Button, icon_file: String) -> void:
	if icon_file.is_empty():
		return
	var icon := _make_icon(icon_file, "Icon")
	card.add_child(icon)
	icon.anchor_left = 1.0
	icon.anchor_right = 1.0
	icon.anchor_top = 0.0
	icon.anchor_bottom = 0.0
	icon.offset_left = -(STOCK_ICON_INSET + ICON_SIZE)
	icon.offset_right = -STOCK_ICON_INSET
	icon.offset_top = (card.custom_minimum_size.y - ICON_SIZE) * 0.5
	icon.offset_bottom = icon.offset_top + ICON_SIZE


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


## EGGS section order: cheapest egg first, then id. Price follows the hatch
## monster, so this is also a rough depth ladder.
func _egg_ids_by_price(defs: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for egg_id in defs:
		ids.append(str(egg_id))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var a_def: EggDef = defs[a]
		var b_def: EggDef = defs[b]
		if a_def.price == b_def.price:
			return a < b
		return a_def.price < b_def.price
	)
	return ids


## Keeps every stock card's enabled/disabled tint in one place. Callers only
## set `disabled`; this owns the matching visual dimming.
func _apply_card_enabled(card: Button) -> void:
	card.modulate = CARD_DISABLED_MODULATE if card.disabled else CARD_ENABLED_MODULATE


## `hatched` gives reserve cards a gold rim so they stand out from the roster.
## A selected card is already fully gold, so it keeps the shared selection style.
## Souls-locked stock keeps a purple border so the gate reads before the click.
func _apply_card_style(card: Button, selected: bool, hatched: bool = false) -> void:
	var fill: Color = GOLD if selected else CARD_FILL
	var hover: Color = GOLD_HOVER if selected else CARD_HOVER
	var use_hatch: bool = hatched and not selected
	var locked: bool = bool(card.get_meta("souls_locked", false))
	var use_locked: bool = locked and not selected and not use_hatch
	var edge: Color = HATCH_BORDER_COLOR if use_hatch else (
		GOLD_HOVER if selected else (SOULS if use_locked else PANEL_EDGE)
	)
	var border: int = HATCH_BORDER_WIDTH if use_hatch else 2
	card.add_theme_stylebox_override("normal", _style(fill, edge, border))
	card.add_theme_stylebox_override("hover", _style_glow(hover, SOULS if use_locked else GOLD_HOVER, 2))
	card.add_theme_stylebox_override("pressed", _style(fill.darkened(0.12), edge, border))
	card.add_theme_stylebox_override("disabled", _style(DISABLED_FILL, DISABLED_EDGE, 1))
	var egg_action: bool = card.text.begins_with("BUY EGG")
	card.add_theme_color_override(
		"font_color", INK if selected else (GOLD if egg_action else TEXT)
	)
	card.add_theme_color_override(
		"font_hover_color", INK if selected else (GOLD_HOVER if egg_action else GOLD)
	)
	card.add_theme_color_override("font_pressed_color", INK)

	var name_label: Label = _stock_title_label(card, "Name")
	if name_label != null:
		name_label.add_theme_color_override("font_color", INK if selected else TEXT)
	var price_label: Label = _stock_title_label(card, "Price")
	if price_label != null:
		# A Souls gate owns the price colour; a rostered monster price reads gold;
		# the shared stock cards keep their muted price.
		var price_color: Color = MUTED
		if bool(card.get_meta("souls_locked", false)):
			price_color = SOULS
		elif selected:
			price_color = INK
		elif card.has_meta("gold_price"):
			price_color = GOLD
		price_label.add_theme_color_override("font_color", price_color)
	var description_label: Label = card.get_node_or_null("Description") as Label
	if description_label != null:
		description_label.add_theme_color_override("font_color", INK_MUTED if selected else MUTED)
	var stats: Control = card.get_node_or_null("Stats") as Control
	if stats != null:
		for node in stats.find_children("*", "Label", true, false):
			var stat_label := node as Label
			if stat_label.name == "Caption":
				stat_label.add_theme_color_override(
					"font_color", INK_MUTED if selected else MUTED
				)
			elif stat_label.name == "Value":
				stat_label.add_theme_color_override("font_color", INK if selected else TEXT)
	var subtitle_label: Label = _stock_subtitle(card)
	if subtitle_label != null:
		subtitle_label.add_theme_color_override("font_color", INK_MUTED if selected else MUTED)
	var action_label: Label = card.get_node_or_null("Action")
	if action_label != null:
		action_label.add_theme_color_override("font_color", INK if selected else GOLD)


## Shared presentation-only hover lift for stock buttons and roster Panels. The
## stock swap/selection is untouched; only y and the visual style are tweened.
func _connect_card_lift(card: Control) -> void:
	card.mouse_entered.connect(_on_card_hover_enter.bind(card))
	card.mouse_exited.connect(_on_card_hover_exit.bind(card))


func _on_card_hover_enter(card: Control) -> void:
	if not is_instance_valid(card) or not card.visible:
		return
	if card is Button and (card as Button).disabled:
		return
	var id: int = card.get_instance_id()
	if not _card_lift_bases.has(id):
		_card_lift_bases[id] = card.position.y
	_apply_card_hover_style(card, true)
	_tween_card_lift(card, true)


func _on_card_hover_exit(card: Control) -> void:
	if not is_instance_valid(card):
		return
	_apply_card_hover_style(card, false)
	_tween_card_lift(card, false)


## Buttons already carry a glowing hover StyleBoxFlat via _apply_card_style();
## roster rows are Panels, so swap their panel style instead.
func _apply_card_hover_style(card: Control, hovered: bool) -> void:
	if card is Panel:
		var style: StyleBoxFlat = (
			_style_glow(CARD_HOVER, GOLD_HOVER, 1) if hovered
			else _style(CARD_FILL, PANEL_EDGE, 1)
		)
		card.add_theme_stylebox_override("panel", style)


func _tween_card_lift(card: Control, lifted: bool) -> void:
	var id: int = card.get_instance_id()
	var old_tween: Tween = _card_lift_tweens.get(id, null)
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()
	var base_y: float = _card_lift_bases.get(id, card.position.y)
	var target_y: float = base_y - CARD_HOVER_LIFT_PX if lifted else base_y
	var tween: Tween = create_tween()
	tween.tween_property(card, "position:y", target_y, CARD_LIFT_SECONDS)
	tween.tween_callback(_finish_card_lift.bind(id, card, base_y, lifted))
	_card_lift_tweens[id] = tween


func _finish_card_lift(id: int, card: Control, base_y: float, lifted: bool) -> void:
	if is_instance_valid(card):
		card.position.y = base_y - CARD_HOVER_LIFT_PX if lifted else base_y
	_card_lift_tweens.erase(id)
	if not lifted:
		_card_lift_bases.erase(id)


## Used when the sidebar hides so no card stays visually lifted between phases.
func _clear_card_lifts() -> void:
	for id in _card_lift_tweens:
		var tween: Tween = _card_lift_tweens[id]
		if tween != null and tween.is_valid():
			tween.kill()
	for id in _card_lift_bases:
		var node: Control = instance_from_id(int(id)) as Control
		if node != null:
			node.position.y = float(_card_lift_bases[id])
	_card_lift_tweens.clear()
	_card_lift_bases.clear()


func _build_start_menu() -> void:
	var blocker := Control.new()
	blocker.name = "StartMenuBlocker"
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)
	start_menu_blocker = blocker

	var panel := Panel.new()
	panel.name = "StartMenuPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 32.0
	panel.offset_top = 32.0
	panel.offset_right = -32.0
	panel.offset_bottom = -32.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, GOLD, 2, 6))
	blocker.add_child(panel)
	start_menu_panel = panel

	var content := Control.new()
	content.name = "MenuContent"
	content.anchor_left = 0.5
	content.anchor_right = 0.5
	content.anchor_top = 0.5
	content.anchor_bottom = 0.5
	content.offset_left = -220.0
	content.offset_right = 220.0
	content.offset_top = -220.0
	content.offset_bottom = 220.0
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(content)

	var title := _make_label(
		content, "REVERSE DUNGEON", Vector2(20.0, 22.0), Vector2(400.0, 42.0),
		34, GOLD
	)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var subtitle := _make_label(
		content, "Rise, dungeonkeeper!", Vector2(20.0, 64.0), Vector2(400.0, 28.0),
		16, MUTED, _get_body_font()
	)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var button_top := 126.0
	var button_h := 44.0
	var button_gap := 14.0
	var button_w := 260.0
	var button_x := (440.0 - button_w) * 0.5

	menu_continue_button = _make_button("CONTINUE", false)
	menu_continue_button.position = Vector2(button_x, button_top)
	menu_continue_button.size = Vector2(button_w, button_h)
	menu_continue_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		menu_continue_pressed.emit()
	)
	content.add_child(menu_continue_button)

	var new_game_button := _make_button("NEW GAME", true)
	new_game_button.position = Vector2(button_x, button_top + (button_h + button_gap) * 1.0)
	new_game_button.size = Vector2(button_w, button_h)
	new_game_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CONFIRM)
		menu_new_game_pressed.emit()
	)
	content.add_child(new_game_button)

	var credits_button := _make_button("CREDITS", false)
	credits_button.position = Vector2(button_x, button_top + (button_h + button_gap) * 2.0)
	credits_button.size = Vector2(button_w, button_h)
	credits_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_SOFT)
		_show_credits_panel()
	)
	content.add_child(credits_button)

	var quit_button := _make_button("QUIT", false)
	quit_button.position = Vector2(button_x, button_top + (button_h + button_gap) * 3.0)
	quit_button.size = Vector2(button_w, button_h)
	quit_button.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_CLICK)
		menu_quit_pressed.emit()
	)
	content.add_child(quit_button)

	_build_credits_panel(blocker)
	blocker.visible = false


func _build_credits_panel(parent: Control) -> void:
	var panel := Panel.new()
	panel.name = "CreditsPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 32.0
	panel.offset_top = 32.0
	panel.offset_right = -32.0
	panel.offset_bottom = -32.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _style(PANEL_FILL, GOLD, 2, 6))
	panel.visible = false
	parent.add_child(panel)
	credits_panel = panel

	var content := Control.new()
	content.name = "CreditsContent"
	content.anchor_left = 0.5
	content.anchor_right = 0.5
	content.anchor_top = 0.5
	content.anchor_bottom = 0.5
	content.offset_left = -320.0
	content.offset_right = 320.0
	content.offset_top = -250.0
	content.offset_bottom = 250.0
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(content)

	var title := _make_label(
		content, "CREDITS", Vector2(20.0, 18.0), Vector2(600.0, 34.0), 28, GOLD
	)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var scroll := ScrollContainer.new()
	scroll.name = "CreditsScroll"
	scroll.position = Vector2(24.0, 62.0)
	scroll.size = Vector2(592.0, 360.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(scroll)

	var body := Label.new()
	body.name = "CreditsBody"
	body.text = _load_credits_text()
	body.custom_minimum_size = Vector2(560.0, 0.0)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_override("font", _get_body_font())
	body.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	body.add_theme_color_override("font_color", TEXT)
	body.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	body.add_theme_constant_override("outline_size", 2)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(body)

	var back := _make_button("BACK", true)
	back.position = Vector2(220.0, 438.0)
	back.size = Vector2(200.0, 42.0)
	back.pressed.connect(func() -> void:
		_play_ui_sfx(UI_SFX_SOFT)
		_hide_credits_panel()
	)
	content.add_child(back)


func _load_credits_text() -> String:
	var path: String = "res://CREDITS.md"
	if not FileAccess.file_exists(path):
		return "CREDITS.md not found."
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "CREDITS.md could not be read."
	return file.get_as_text()


func show_start_menu(can_continue: bool) -> void:
	if menu_continue_button != null:
		menu_continue_button.disabled = not can_continue
	if credits_panel != null:
		credits_panel.visible = false
	if start_menu_panel != null:
		start_menu_panel.visible = true
	if start_menu_blocker != null:
		start_menu_blocker.visible = true
		start_menu_blocker.move_to_front()


func hide_start_menu() -> void:
	if start_menu_blocker != null:
		start_menu_blocker.visible = false
	if credits_panel != null:
		credits_panel.visible = false


func is_start_menu_visible() -> bool:
	return start_menu_blocker != null and start_menu_blocker.visible


func is_credits_visible() -> bool:
	return credits_panel != null and credits_panel.visible


func hide_credits_panel() -> void:
	_hide_credits_panel()


func _show_credits_panel() -> void:
	if start_menu_panel != null:
		start_menu_panel.visible = false
	if credits_panel != null:
		credits_panel.visible = true
		credits_panel.move_to_front()


func _hide_credits_panel() -> void:
	if credits_panel != null:
		credits_panel.visible = false
	if start_menu_panel != null:
		start_menu_panel.visible = true


func _make_button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", UI_FONT)
	button.add_theme_font_size_override("font_size", 18 if primary else MIN_TEXT_SIZE)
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
	label.add_theme_font_size_override("font_size", MIN_TEXT_SIZE)
	label.add_theme_color_override("font_color", GOLD)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_panel(
	parent: Control, rect: Rect2, fill: Color, edge: Color, border: int
) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	# Display-only panel: never eat world clicks (e.g. ULT buttons under HUD).
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(fill, edge, border))
	parent.add_child(panel)
	return panel


func _make_label(
	parent: Control,
	text: String,
	position: Vector2,
	size: Vector2,
	font_size: int,
	color: Color,
	font: Font = null
) -> Label:
	var label := Label.new()
	label.text = text
	label.position = position
	label.size = size
	label.add_theme_font_override("font", UI_FONT if font == null else font)
	label.add_theme_font_size_override("font_size", text_size(font_size))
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


## Warm gold halo used only on hovered cards. The shadow is centred so it reads
## as an edge glow rather than a drop shadow; no simulation state is involved.
func _style_glow(fill: Color, edge: Color, border: int, radius: int = 3) -> StyleBoxFlat:
	var style := _style(fill, edge, border, radius)
	style.shadow_color = CARD_GLOW_COLOR
	style.shadow_size = 3
	style.shadow_offset = Vector2.ZERO
	return style
