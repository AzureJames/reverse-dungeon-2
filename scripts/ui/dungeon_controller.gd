extends Node2D

## Build-mode controller (M0/M2) plus fixed-step raid playback (M1/M2). Clicks
## buy specific room-to-room corridor gaps or place monsters/eggs in BUILD; the
## START NEXT WAVE button (or Space) launches the raid immediately. Space during
## a raid activates/taps the rhythm ultimate and R starts a fresh run. F11 or
## Alt+Enter toggles fullscreen from any phase, and F1 reveals/hides the dev
## rows. RESULTS holds until a click/Space,
## fades to black for two seconds, then returns to the same BUILD board with the
## sidebar and the next wave armed — there is no store phase, Continue button, or
## Back to Dungeon step. The overlays draw state, the HUD owns on-screen copy, and
## this script owns input, stepping, and transitions.

const DisplayModeScript = preload("res://scripts/ui/display_mode.gd")

const NEW_RUN_KEY: int = KEY_R
const RAID_KEY: int = KEY_SPACE
## Dev rows stay hidden during normal play; F1 is the only reveal path.
const DEBUG_TOGGLE_KEY: int = KEY_F1
const SIM_STEP_SECONDS: float = 1.0 / float(RaidSim.TICKS_PER_SECOND)
const MAX_STEPS_PER_FRAME: int = 8
const MAX_FRAME_DELTA: float = 0.25
## Fast-forward only changes playback pacing, never a rule: the same fixed 30 Hz
## ticks run, just more of them per real second. The rhythm ULT stays at 1x so
## its circle/bar windows remain playable.
const RAID_SPEED_NORMAL: float = 1.0
const RAID_SPEED_FAST: float = 3.5 #3.5
const RESULTS_FADE_SECONDS: float = 2.0
## Fade back in after the results fade reaches black and the build board returns.
const BOARD_REVEAL_SECONDS: float = 0.4
const MONSTER_HOTKEYS: Dictionary = {
	KEY_1: "slime",
	KEY_2: "bat",
	KEY_3: "skeleton",
}
## The Hoard lesson is shared by two moments: the first paid BUILD purchase and
## the first drop into the danger band. Both point at the one gold-is-health pool.
const HOARD_LESSON_TITLE: String = "THE HOARD IS YOUR HEALTH"
const HOARD_LESSON_BODY: String = (
	"Your gold is your health. Spend it to build monsters, traps, and rooms. "
	+ "Heroes steal if they reach it, and an empty hoard ends the run."
)
## One-shot centre-screen hints for the rules that are easy to miss. The HUD
## owns the widget/fade; this table only pairs a stable key with short copy.
const TUTORIALS: Dictionary = {
	"welcome": [
		"YOU ARE THE DUNGEONKEEPER",
		"Protect your hoard! Choose a monster on the right and click a room to place it in."
	],
	"pick_first": [
		"PICK A MONSTER FIRST",
		"Buy Monster, or check the EGGS section on the Monsters tab for a longer investment. Then click an open room to place it."
	],
	"corridor_gaps": [
		"CONNECTING ROOMS",
		"Click the gap between two rooms to bridge them. Then you'll have more room for monsters or making hard choices for heroes."
	],
	"armor": [
		"ARMOR",
		"Turtle Knights are heavily armored, make sure you have something with armor penetration..."
	],
	"level_20_warning": [
		"FINAL WAVE",
		"Prepare for the strongest heroes yet! Best of luck..."
	],
	"egg_gamble": [
		"EGGS ARE FRAGILE",
		"They incubate for 1–2 raids, but heroes can smash them first."
	],
	"egg_hatched": [
		"HATCHED MONSTERS!",
		"Your new monster is waiting at the top of the Monsters tab. Click its card, then an open room to deploy."
	],
	"lock_key": [
		"LOCK + KEY NEEDS A BUILT CORRIDOR",
		"Click a built corridor, then an entrance-side room for the key. Wizards may pick the door; everyone else backtracks."
	],
	"wizard_key": [
		"ONLY WIZARDS PICK THE LOCK",
		"Wizards have a 25% chance to bypass locked doors."
	],
	"hero_routing": [
		"HEROES",
		"There's several hero classes with different navigation and strengths, like healing, fighting, or finding traps."
	],
	"trap_detect": [
		"DWARVES MAY DETECT TRAPS",
		"Dwarves have the highest chance of detecting traps and telling their friends. Wizards are second best."
	],
	"ultimate_window": [
		"ULTIMATES",
		"-A/D or arrows to select target, space/click to start attack
		-Strong monsters have a double ult 
		-Click or space when the circle is almost full, then tap the middle of the bar."
	],
	"first_purchase": [HOARD_LESSON_TITLE, HOARD_LESSON_BODY],
	"low_hoard": [HOARD_LESSON_TITLE, HOARD_LESSON_BODY],
}

const MUSIC_BYRD_SLOW: String = "res://music/byrdslow.mp3"
const MUSIC_BYRD_SLOW_2: String = "res://music/byrdslow2.mp3"
const MUSIC_BYRD_COMPLEX: String = "res://music/byrdcomplex.mp3"
const MUSIC_SCARLATTI_FAST: String = "res://music/scarlatti fast.mp3"
const MUSIC_FRESCO_1: String = "res://music/fresco1.mp3"
const MUSIC_FRESCO_2: String = "res://music/fresco2harp.mp3"
const MUSIC_MODE_NONE: String = ""
const MUSIC_MODE_STORE: String = "store"
const MUSIC_MODE_BATTLE: String = "battle"
const MUSIC_MODE_BOSS: String = "boss"


@onready var overlay: BuildOverlay = $BuildOverlay
@onready var unit_view: UnitView = $UnitView
@onready var raid_view: RaidView = $RaidView
@onready var hud = $UI/HUD
@onready var fade_rect: ColorRect = $FadeLayer/Fade

var vfx_layer: VfxLayer = null

var hovered_room: int = -1
var hovered_edge: Vector2i = DungeonGraph.INVALID_EDGE
var selected_kind: String = HUD.SELECT_NONE
var selected_monster_id: String = ""
var selected_trap_id: String = ""
var selected_item_id: String = ""
var selected_egg_id: String = ""
var selected_reserve_id: int = -1
## First click of the lock flow stages a built corridor; the second click places
## the key on a room. Presentation/routing only: BuildSystem still owns the buy.
var pending_lock_edge: Vector2i = DungeonGraph.INVALID_EDGE
## Single value object behind the mirrored `selected_*` fields above.
var selection: BuildSelection = BuildSelection.new()
## Instance id of a placed monster picked in BUILD. A second click on an item
## buys + equips it; an armed item makes the next monster click do the same.
var selected_placed_monster: int = -1
## Instance id of a placed monster whose MOVE button was clicked. The monster is
## disabled visually and the next valid room click relocates it for free.
var pending_move_monster_id: int = -1
var _sim_accumulator: float = 0.0
## 1x or 3x raid playback, toggled by the always-visible fast-forward button.
var raid_speed: float = RAID_SPEED_NORMAL
## Presentation-only music. Battle music (fresco 1/2) resumes across raids.
var _music_player: AudioStreamPlayer = null
var _music_mode: String = MUSIC_MODE_NONE
var _music_muted: bool = false
var _battle_tracks: Array[String] = [MUSIC_FRESCO_1, MUSIC_FRESCO_2]
var _battle_track_index: int = 0
var _battle_position: float = 0.0
var _boss_tracks: Array[String] = [MUSIC_BYRD_COMPLEX, MUSIC_SCARLATTI_FAST]
var _boss_track_index: int = 0
var _boss_positions: Array[float] = [0.0, 0.0]
var _results_exiting: bool = false
var _pause_menu: bool = false
## The results panel waits for an explicit click/Space before the black fade
## starts; the flag clears on confirmation so extra clicks cannot restart it.
var _results_waiting_for_click: bool = false
## Elapsed time in the black fade, not in the pre-click results hold.
var _results_elapsed: float = 0.0
var _board_restored: bool = false
var _board_reveal_elapsed: float = 0.0
## Fade embers start when the black fade starts, never while the stats wait for
## confirmation, so a headless step can drive the wait and fade independently.
var _fade_motes_started: bool = false
## Presentation-only ULT hitstop and style snapshot. The charging monster's
## style and ATK are captured when the window opens so a later down cannot swap
## the effect mid-resolution; the freeze just skips sim steps for a couple of
## frames. ATK only sizes the particle burst; no rule reads these snapshots.
var _ult_freeze_frames: int = 0
var _ult_style_by_room: Dictionary = {}
var _ult_attack_by_room: Dictionary = {}


func _ready() -> void:
	# Transient VFX sit above the raid views but under the CanvasLayer HUD.
	vfx_layer = VfxLayer.new()
	vfx_layer.name = "VfxLayer"
	vfx_layer.z_index = 5  # above RaidView (z_index 4), below the CanvasLayer HUD
	add_child(vfx_layer)
	move_child(vfx_layer, raid_view.get_index() + 1)
	EventBus.hoard_changed.connect(_on_hoard_changed)
	EventBus.purchase_made.connect(_on_purchase_made)
	EventBus.room_unlocked.connect(_on_room_changed)
	EventBus.corridor_bought.connect(_on_corridor_bought)
	EventBus.lock_placed.connect(_on_lock_placed)
	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.raid_ended.connect(_on_raid_ended)
	EventBus.wave_spawned.connect(_on_wave_spawned)
	EventBus.hero_downed.connect(_on_hero_downed)
	EventBus.unit_downed.connect(_on_unit_downed)
	EventBus.egg_destroyed.connect(_on_egg_destroyed)
	EventBus.ultimate_ready.connect(_on_ultimate_ready)
	EventBus.ultimate_circle_resolved.connect(_on_ultimate_circle_resolved)
	EventBus.ultimate_resolved.connect(_on_ultimate_resolved)
	EventBus.trap_activated.connect(_on_trap_activated)
	EventBus.trap_triggered.connect(_on_trap_triggered)
	EventBus.trap_revealed.connect(_on_trap_revealed)
	EventBus.unit_damaged.connect(_on_unit_damaged)
	EventBus.hero_damaged.connect(_on_hero_damaged)
	EventBus.hero_healed.connect(_on_hero_healed)
	EventBus.hero_attacked.connect(_on_hero_attacked)
	EventBus.unit_attacked.connect(_on_unit_attacked)
	EventBus.ranged_attacked.connect(_on_ranged_attacked)
	EventBus.monster_regenerated.connect(_on_monster_regenerated)
	EventBus.monster_healed.connect(_on_monster_healed)
	EventBus.monsters_restored.connect(_on_monsters_restored)
	EventBus.bounty_paid.connect(_on_bounty_paid)
	EventBus.theft_taken.connect(_on_theft_taken)
	EventBus.lock_blocked.connect(_on_lock_blocked)
	EventBus.lock_picked.connect(_on_lock_picked)
	EventBus.key_retrieved.connect(_on_key_retrieved)
	hud.monster_pressed.connect(_select_monster)
	hud.trap_pressed.connect(_select_trap)
	hud.item_pressed.connect(_select_item)
	hud.egg_pressed.connect(_select_egg)
	hud.reserve_pressed.connect(_select_reserve)
	hud.lock_pressed.connect(_select_lock)
	hud.soul_unlock_pressed.connect(_buy_soul_unlock)
	hud.seed_copy_pressed.connect(_copy_seed)
	hud.action_pressed.connect(_handle_space)
	hud.new_run_pressed.connect(_start_new_run)
	hud.endless_pressed.connect(_continue_endless)
	hud.speed_pressed.connect(_toggle_raid_speed)
	hud.music_pressed.connect(_toggle_music)
	hud.debug_jump_pressed.connect(_debug_jump_to_final)
	hud.debug_endless_pressed.connect(_debug_enter_endless)
	hud.debug_save_load_pressed.connect(_debug_load_save)
	hud.debug_save_clear_pressed.connect(_debug_clear_save)
	hud.menu_continue_pressed.connect(_menu_continue)
	hud.menu_new_game_pressed.connect(_menu_new_game)
	hud.menu_quit_pressed.connect(_menu_quit)
	_setup_music()
	# No stock card is selected at startup; only an explicit Buy button, tab,
	# or 1/2/3 hotkey arms a placement.
	clear_stock_selection()
	hud.set_speed_multiplier(raid_speed)
	_reset_results_exit()
	_refresh()
	if DisplayServer.get_name() == "headless":
		# Tests/tools boot straight into the game (no start menu).
		if GameState.resumed_from_save:
			if GameState.phase == GameState.Phase.RUN_END:
				if GameState.last_souls_award > 0 or GameState.end_reason == "win":
					hud.show_souls_award(
						GameState.last_souls_award, GameState.end_reason == "win"
					)
				_set_status("Saved run loaded - the run is over.")
			else:
				_set_status("Run resumed - level %d / %dg / seed %d." % [
					GameState.run.level, GameState.run.gold, GameState.run.run_seed
				])
		else:
			_set_status("Place monsters/traps, build room connections")
			_show_tutorial("welcome")
	else:
		_play_store_music()
		hud.show_start_menu(GameState.has_saved_run())
		_set_status("Select Continue, New Game, Credits, or Quit.")


func _process(delta: float) -> void:
	if hud != null and hud.is_start_menu_visible():
		_sim_accumulator = 0.0
		return
	# The results hold/fade and the board reveal are presentation-only; they run
	# across the RESULTS -> BUILD change on the same scene.
	if _results_exiting:
		_sim_accumulator = 0.0
		_advance_results_exit(delta)
		return
	if GameState.phase != GameState.Phase.RAID:
		_sim_accumulator = 0.0
		return
	var raid: RaidSim = GameState.raid
	if raid == null:
		return
	# Perfect-timing hitstop: hold the frame before stepping the sim, without
	# touching raid state, ticks logged, or any economy/build rule.
	var holds_sim: bool = _consume_ult_freeze()
	# A visible tutorial card freezes the whole raid — movement, damage, regen,
	# traps, theft, and even the ULT ready clock. Queued cards and the gap
	# between them do not hold the sim because nothing is on screen yet.
	if hud != null and hud.is_tutorial_visible():
		_sim_accumulator = 0.0
		holds_sim = true
	if not holds_sim:
		# Fast-forward scales the wall clock only; every tick is still the same
		# deterministic 1/30 s sim step. The rhythm minigame stays at 1x, and so
		# does the boss intro so its six seconds of setup music stay real time.
		var speed: float = RAID_SPEED_NORMAL
		if not raid.is_ultimate_active() and not raid.spawn_hold_active():
			speed = raid_speed
		_sim_accumulator += minf(delta, MAX_FRAME_DELTA) * speed
		var steps: int = 0
		var max_steps: int = int(ceil(float(MAX_STEPS_PER_FRAME) * speed))
		while _sim_accumulator >= SIM_STEP_SECONDS and steps < max_steps:
			if raid.is_finished() or GameState.phase != GameState.Phase.RAID:
				break
			if hud != null and hud.is_tutorial_visible():
				# A hint can fire from a signal raised inside raid.step(); hold
				# the rest of this frame rather than stacking more sim on top.
				_sim_accumulator = 0.0
				break
			# The rhythm minigame owns screen centre: keep its deterministic
			# clock (and taps) live, but freeze movement and every other damage
			# source while the ring/preview/bar is on screen.
			if raid.is_ultimate_active():
				# If fast-forward was on when the ULT opened, drop the rest of
				# the accelerated frame so its windows keep real-time length.
				if speed > RAID_SPEED_NORMAL:
					_sim_accumulator = 0.0
				raid.step_ultimate_only()
			else:
				raid.step()
			_sim_accumulator -= SIM_STEP_SECONDS
			steps += 1
	raid_view.queue_redraw()
	unit_view.queue_redraw()
	# The hovered body's HP keeps moving while the raid runs, and the camera pans
	# the board under a still pointer, so re-resolve the console line every frame.
	_refresh_raid_hover_status()


## Consumes one frame of the presentation-only perfect-hit hold. Returns true
## when the frame was held, so `_process` skips sim stepping for that frame.
func _consume_ult_freeze() -> bool:
	if _ult_freeze_frames <= 0:
		return false
	_ult_freeze_frames -= 1
	_sim_accumulator = 0.0
	return true


## Drops any pending hitstop and captured styles/ATKs on a phase/run boundary,
## so a held frame or stale snapshot can never leak into the next raid.
func _clear_ult_presentation() -> void:
	_ult_freeze_frames = 0
	_ult_style_by_room.clear()
	_ult_attack_by_room.clear()
	# A phase/run boundary can strand the pause if no resolution event arrives.
	if hud != null:
		hud.set_tutorials_paused(false)


## Window controls and the dev-row toggle are global, so they run before the GUI
## consumes the key.
func _input(event: InputEvent) -> void:
	if DisplayModeScript.is_fullscreen_shortcut(event):
		get_viewport().set_input_as_handled()
		_toggle_fullscreen()
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_toggle_pause_menu()
			return
		if key_event.pressed and not key_event.echo and key_event.keycode == DEBUG_TOGGLE_KEY:
			get_viewport().set_input_as_handled()
			_toggle_debug_buttons()


func _toggle_debug_buttons() -> void:
	if hud == null:
		return
	var showing: bool = hud.toggle_debug_visible()
	if showing:
		hud.set_status("Dev buttons shown — F1 hides them.")
	else:
		hud.set_status("Dev buttons hidden — F1 shows them.")


## The always-visible fast-forward control flips raid playback between 1x and
## 3x. It never touches a rule: the same fixed 30 Hz ticks just run more often.
func _toggle_raid_speed() -> void:
	raid_speed = (
		RAID_SPEED_FAST if raid_speed <= RAID_SPEED_NORMAL else RAID_SPEED_NORMAL
	)
	if hud != null:
		hud.set_speed_multiplier(raid_speed)
	_set_status("Raid speed %s." % ("3x" if raid_speed > RAID_SPEED_NORMAL else "1x"))


func _toggle_music() -> void:
	_music_muted = not _music_muted
	if hud != null:
		hud.set_music_muted(_music_muted)
	if _music_muted:
		_remember_raid_music_position()
		_stop_music()
		_set_status("Music muted.")
		return
	if GameState.phase == GameState.Phase.RAID and GameState.raid != null:
		_start_raid_music()
	else:
		_play_store_music()
	_set_status("Music on.")


func _toggle_fullscreen() -> void:
	var next_mode: int = DisplayModeScript.next_window_mode(DisplayServer.window_get_mode())
	DisplayServer.window_set_mode(next_mode)
	if hud == null:
		return
	if next_mode == DisplayServer.WINDOW_MODE_WINDOWED:
		hud.set_status("Windowed — F11 or Alt+Enter toggles fullscreen.")
	else:
		hud.set_status("Fullscreen — F11 or Alt+Enter toggles.")


func _unhandled_input(event: InputEvent) -> void:
	if hud != null and hud.is_start_menu_visible():
		return
	if event is InputEventMouseMotion:
		_update_hover_at(get_global_mouse_position())
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			# Cards stay click-through: advance the hint, then let the board click
			# land normally (a click may immediately arm the next hint).
			hud.dismiss_tutorial()
			_handle_click_at(get_global_mouse_position())
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if not key_event.pressed or key_event.echo:
			return
		hud.dismiss_tutorial()
		if MONSTER_HOTKEYS.has(key_event.keycode):
			_select_monster(str(MONSTER_HOTKEYS[key_event.keycode]))
		elif key_event.keycode == RAID_KEY:
			_handle_space()
		elif key_event.keycode == NEW_RUN_KEY:
			_start_new_run()
		elif (
			key_event.keycode == KEY_LEFT
			or key_event.keycode == KEY_RIGHT
			or key_event.keycode == KEY_A
			or key_event.keycode == KEY_D
		):
			var dir: int = -1
			if key_event.keycode == KEY_RIGHT or key_event.keycode == KEY_D:
				dir = 1
			_cycle_ult_target(dir)


## Space: BUILD -> start the next wave, RAID -> ultimate, RESULTS -> confirm the
## read-only recap and start the fade. No build action runs from that confirmation.
func _handle_space() -> void:
	hud.dismiss_tutorial()
	if GameState.phase == GameState.Phase.BUILD:
		clear_pending_move()
		if GameState.start_raid():
			_sim_accumulator = 0.0
			raid_view.queue_redraw()
			unit_view.queue_redraw()
			var heroes: Array[HeroState] = [] if GameState.raid == null else GameState.raid.heroes
			_set_status("Level %d raid — %s." % [
				GameState.run.level, _party_text(heroes)
			])
			_show_tutorial("hero_routing")
		else:
			_set_status(GameState.last_error)
		return
	if GameState.phase == GameState.Phase.RESULTS:
		_confirm_results()
		return
	if GameState.phase == GameState.Phase.RAID:
		_handle_raid_space()
		return
	if GameState.phase == GameState.Phase.RUN_END:
		if GameState.end_reason == "win":
			_set_status("Victory — ENDLESS MODE continues; NEW RUN or R restarts.")
		else:
			_set_status("Game over — click NEW RUN or press R.")
		return
	_set_status("Not available.")


func _handle_click() -> void:
	_handle_click_at(get_global_mouse_position())


func _handle_click_at(mouse: Vector2) -> void:
	if GameState.phase == GameState.Phase.RAID:
		_handle_raid_click(mouse)
		return
	if GameState.phase == GameState.Phase.RESULTS:
		# Any click confirms the read-only recap; it never falls through into a
		# board placement on the BUILD screen that appears after the fade.
		_confirm_results()
		return
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	# An armed MOVE owns the next click: only a valid room places the disabled
	# monster; its own CANCEL button stops the mode.
	if pending_move_monster_id > 0:
		var cancel_move_id: int = unit_view.move_button_target_at_position(mouse)
		if cancel_move_id == pending_move_monster_id:
			_cancel_pending_move("Move cancelled.")
			return
		var target_move_room: int = _room_at_world_position(mouse)
		if target_move_room < 0:
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
			_set_status("Click a valid room to move %s." % _monster_display_name(
				pending_move_monster_id
			))
			return
		_try_move_pending_monster(target_move_room)
		return
	# The MOVE forged button sits beside SELL and arms the room-pick move flow.
	var move_target_id: int = unit_view.move_button_target_at_position(mouse)
	if move_target_id > 0:
		_begin_move_monster(move_target_id)
		return
	# The sell affordance wins over board placement so the button is reachable.
	var sell_target: Dictionary = unit_view.sell_button_target_at_position(mouse)
	if not sell_target.is_empty():
		var sell_kind: String = str(sell_target["kind"])
		if sell_kind == "trap":
			_sell_trap(int(sell_target["id"]))
		elif sell_kind == "corridor":
			_sell_corridor(sell_target["edge"])
		else:
			var monster_id: int = int(sell_target["id"])
			if str(sell_target.get("action", "sell")) == "unequip":
				_unequip_monster_item(monster_id)
			else:
				_sell_monster(monster_id)
		return
	# The forged EQUIP hint targets that exact monster, not just any empty
	# holder in the room. Price and one-item checks stay in BuildSystem.
	if selected_kind == HUD.SELECT_ITEM:
		var equip_id: int = unit_view.equip_button_target_at_position(mouse)
		if equip_id > 0:
			var equip_target: MonsterState = _placed_monster_by_id(equip_id)
			if equip_target != null:
				_equip_item_on_monster(equip_target, selected_item_id)
				return
	var placed: MonsterState = unit_view.monster_at_position(mouse)
	if placed != null:
		# Item -> monster: an armed item buys and equips on this exact token.
		if selected_kind == HUD.SELECT_ITEM:
			_equip_item_on_monster(placed, selected_item_id)
			return
		# Monster click pins its forged popups (UNEQUIP/SELL + MOVE) until one
		# of them is clicked, another token is clicked, or a stock card is picked.
		_select_placed_monster(placed)
		return
	var placed_trap: TrapState = unit_view.trap_at_position(mouse)
	if placed_trap != null:
		unit_view.set_pinned_monster(-1)
		unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
		unit_view.set_pinned_trap(placed_trap.room_id)
		_set_status("%s — SELL %dg for 50%%." % [
			placed_trap.display_name(), placed_trap.sell_refund()
		])
		return
	unit_view.set_pinned_monster(-1)
	unit_view.set_pinned_trap(-1)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	if hovered_edge != DungeonGraph.INVALID_EDGE:
		var graph: DungeonGraph = GameState.graph
		var built: bool = (
			graph != null and graph.has_corridor(hovered_edge.x, hovered_edge.y)
		)
		if selected_kind == HUD.SELECT_LOCK:
			# In key-placing mode, unbuilt gaps should still buy corridors.
			if pending_lock_edge != DungeonGraph.INVALID_EDGE and not built:
				if not GameState.build.buy_corridor(hovered_edge.x, hovered_edge.y):
					_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
					_set_status(GameState.build.last_error)
				else:
					_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin.wav", -10.0)
				return
			_stage_lock(hovered_edge, built)
			return
		if built:
			if (
				graph != null
				and graph.is_lock_edge(hovered_edge.x, hovered_edge.y)
				and GameState.build != null
			):
				unit_view.set_pinned_corridor(hovered_edge)
				_set_status("Locked door %s–%s — SELL LOCK for %dg (100%%) to re-arm LOCK + KEY." % [
					_room_name(hovered_edge.x),
					_room_name(hovered_edge.y),
					GameState.build.lock_sell_refund(),
				])
				return
			var sale_error: String = RoomValidator.corridor_sale_error(
				graph, hovered_edge.x, hovered_edge.y
			)
			if not sale_error.is_empty():
				_set_status(sale_error)
				return
			unit_view.set_pinned_corridor(hovered_edge)
			_set_status("Corridor %s–%s — SELL %dg for 50%%." % [
				_room_name(hovered_edge.x),
				_room_name(hovered_edge.y),
				GameState.build.corridor_sell_refund(),
			])
			return
		if not GameState.build.buy_corridor(hovered_edge.x, hovered_edge.y):
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
			_set_status(GameState.build.last_error)
		else:
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin.wav", -10.0)
		return
	if hovered_room < 0:
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -14.0)
		_set_status("Click a room or the gap between rooms.")
		return
	var room: RoomState = GameState.graph.get_room(hovered_room)
	if room == null:
		_set_status("No room there.")
		return
	if not room.unlocked:
		_set_status("Sealed — click the gap beside it for a %dg corridor." % [
			DataDB.get_cost("corridor")
		])
		_show_tutorial("corridor_gaps")
		return
	match selected_kind:
		HUD.SELECT_LOCK:
			if pending_lock_edge == DungeonGraph.INVALID_EDGE:
				_set_status("Click a built corridor gap to place the lock + key.")
			else:
				_place_lock(pending_lock_edge, room.id)
		HUD.SELECT_TRAP:
			_place_trap(room)
		HUD.SELECT_ITEM:
			_equip_selected_item(room)
		HUD.SELECT_EGG:
			_place_selected_egg(room)
		HUD.SELECT_RESERVE:
			_place_selected_reserve(room)
		HUD.SELECT_MONSTER:
			_place_selected_monster(room)
		HUD.SELECT_NONE:
			_set_status("Pick a monster, trap, egg, or item first.")
			_show_tutorial("pick_first")
		_:
			_set_status("Pick a stock card first.")
			_show_tutorial("pick_first")


## Buys a session-wide store option with Souls (§11). The vault is meta-only:
## no gold moves, no stats change, and the unlock survives R/new runs.
func _buy_soul_unlock(unlock_id: String) -> void:
	var def: SoulUnlockDef = DataDB.get_soul_unlock(unlock_id)
	var display_name: String = unlock_id if def == null else def.display_name
	if not GameState.buy_soul_unlock(unlock_id):
		_set_status(GameState.last_error)
		return
	var kind_label: String = "monster" if def != null and def.kind == SoulUnlockDef.KIND_MONSTER else "trap"
	_set_status(
		"%s permanently unlocked — click its %s row again to buy with gold." % [
			display_name, kind_label
		]
	)
	_refresh()


## Copies the run seed for sharing; explicit non-negative seeds replay the same
## L6+ draws and seeded events (§11). Headless runs still get the status line.
func _copy_seed() -> void:
	if GameState.run == null:
		return
	var seed_value: int = GameState.run.run_seed
	var copied: bool = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if copied:
		DisplayServer.clipboard_set(str(seed_value))
		_set_status("Seed %d copied — share it to replay this run." % seed_value)
	else:
		_set_status("Seed %d — clipboard unavailable; share it to replay this run." % seed_value)
	# Presentation only: the button/card confirm the press. The clipboard state
	# above is unchanged by this flash.
	hud.flash_seed_copy()


func _place_selected_monster(room: RoomState) -> void:
	var def: MonsterDef = DataDB.get_monster_def(selected_monster_id)
	var display_name: String = selected_monster_id if def == null else def.display_name
	if not GameState.build.place_monster(room.id, selected_monster_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		overlay.shake_room(room.id)
		return
	var cost: int = 0 if def == null else def.cost
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin.wav", -10.0)
	_set_status("%s placed in %s (%dg)." % [display_name, room.display_name(), cost])
	_refresh()
	# Presentation only: the bought token lands with a squash and a dust ring.
	if not room.monsters.is_empty():
		var placed: MonsterState = room.monsters.back()
		unit_view.stamp_placement(placed.instance_id)
		if vfx_layer != null:
			vfx_layer.spawn_placement_stamp(unit_view.monster_position(placed.instance_id))


## Arms the move flow from a placed monster's MOVE button. The monster is drawn
## disabled (BuildSystem still owns the board state) and its next click on a
## valid room relocates it for free; CANCEL or any stock pick stops the mode.
func _begin_move_monster(monster_id: int) -> void:
	if GameState.phase != GameState.Phase.BUILD:
		return
	var monster: MonsterState = _placed_monster_by_id(monster_id)
	if monster == null:
		_set_status("That monster is no longer on the board.")
		return
	if GameState.build == null or not GameState.build.can_move_monster_to_anywhere(monster_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status("No valid room to move %s into." % monster.display_name)
		return
	if selected_kind != HUD.SELECT_NONE:
		clear_stock_selection()
	clear_placed_monster_selection()
	pending_move_monster_id = monster_id
	unit_view.set_moving_monster_id(monster_id)
	unit_view.set_pinned_trap(-1)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	unit_view.set_pinned_monster(monster_id)
	unit_view.set_hovered_monster(-1)
	unit_view.set_hovered_trap(-1)
	unit_view.set_hovered_corridor(DungeonGraph.INVALID_EDGE)
	if hud != null:
		hud.set_hover_status("")
	_set_status("%s disabled — click a valid room to move it, or CANCEL." % monster.display_name)
	_refresh()


## Second click of the move flow: hands the clicked room to BuildSystem. A
## refused room shakes and keeps the move armed so another room can be picked.
func _try_move_pending_monster(room_id: int) -> void:
	var monster_id: int = pending_move_monster_id
	var monster: MonsterState = _placed_monster_by_id(monster_id)
	var room: RoomState = (
		GameState.graph.get_room(room_id) if GameState.graph != null else null
	)
	if monster == null or room == null:
		clear_pending_move()
		_set_status("That move is no longer available.")
		_refresh()
		return
	var monster_name: String = monster.display_name
	if GameState.build == null or not GameState.build.move_monster(monster_id, room_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status("" if GameState.build == null else GameState.build.last_error)
		overlay.shake_room(room_id)
		return
	# Stop disabling/armed state before the refresh paints the new token row.
	pending_move_monster_id = -1
	unit_view.set_moving_monster_id(-1)
	unit_view.set_pinned_monster(-1)
	unit_view.set_hovered_monster(-1)
	unit_view.set_pinned_trap(-1)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	if hud != null:
		hud.set_hover_status("")
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/misc/random1.wav", -12.0)
	_set_status("%s moved to %s." % [monster_name, room.display_name()])
	_refresh()
	# Reuse the placement landing stamp so the relocated token lands the same way.
	unit_view.stamp_placement(monster_id)
	if vfx_layer != null:
		vfx_layer.spawn_placement_stamp(unit_view.monster_position(monster_id))


## Stops the armed move without moving anything. Used by CANCEL and resets.
func clear_pending_move() -> void:
	pending_move_monster_id = -1
	if unit_view != null:
		unit_view.set_moving_monster_id(-1)


func _cancel_pending_move(message: String) -> void:
	var had_pending: bool = pending_move_monster_id > 0
	clear_pending_move()
	if not message.is_empty():
		_set_status(message)
	if had_pending:
		_refresh()


func _monster_display_name(monster_id: int) -> String:
	var monster: MonsterState = _placed_monster_by_id(monster_id)
	return "the monster" if monster == null else monster.display_name


func _room_at_world_position(mouse: Vector2) -> int:
	if GameState.graph == null:
		return -1
	var tile := Vector2i(
		floori(mouse.x / DungeonGraph.TILE_SIZE),
		floori(mouse.y / DungeonGraph.TILE_SIZE)
	)
	return GameState.graph.room_at_tile(tile)


## Unequips a monster's item through BuildSystem. The affordance stays on the
## monster so the next click can sell the monster itself.
func _unequip_monster_item(monster_id: int) -> void:
	var monster: MonsterState = _placed_monster_by_id(monster_id)
	var item_def: ItemDef = (
		DataDB.get_item_def(monster.item_id) if monster != null else null
	)
	var refund: int = unit_view.item_sell_refund(monster_id)
	if not GameState.build.unequip_item(monster_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		_refresh()
		return
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav", -10.0)
	var item_name: String = item_def.display_name if item_def != null else "Item"
	_set_status("%s unequipped: +%dg refunded (50%%)." % [item_name, refund])
	# Keep the affordance on the same monster so it flips to SELL.
	unit_view.set_pinned_monster(monster_id)
	unit_view.set_hovered_monster(monster_id)
	_refresh()


## Sells a placed monster through BuildSystem. The UI pin clears whether the
## refund succeeds or fails so a stale button never follows a removed token.
func _sell_monster(monster_id: int) -> void:
	var monster: MonsterState = _placed_monster_by_id(monster_id)
	var refund: int = unit_view.sell_refund(monster_id)
	var had_item: bool = monster != null and not monster.item_id.is_empty()
	if selected_placed_monster == monster_id:
		clear_placed_monster_selection()
	unit_view.set_pinned_monster(-1)
	unit_view.set_hovered_monster(-1)
	# The pointer can still be over the now-gone sell button, so no hover event
	# will clear the console stat line for us.
	if hud != null:
		hud.set_hover_status("")
	if not GameState.build.sell_monster(monster_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		_refresh()
		return
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav", -10.0)
	if had_item:
		_set_status("Monster + item sold — +%dg refunded (50%% each)." % refund)
	else:
		_set_status("Monster sold — +%dg refunded (50%%)." % refund)
	_refresh()


## Sells the room's trap through BuildSystem. One trap per room, so the room id
## is the sale identity; the pin clears whether the refund succeeds or fails.
func _sell_trap(room_id: int) -> void:
	var refund: int = unit_view.trap_sell_refund(room_id)
	var room: RoomState = (
		GameState.graph.get_room(room_id) if GameState.graph != null else null
	)
	var trap_name: String = (
		"Trap" if room == null or room.trap == null else room.trap.display_name()
	)
	unit_view.set_pinned_trap(-1)
	unit_view.set_hovered_trap(-1)
	if not GameState.build.sell_trap(room_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		_refresh()
		return
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav", -10.0)
	_set_status("%s sold — +%dg refunded (50%%)." % [trap_name, refund])
	_refresh()


## Sells a built corridor through BuildSystem. The forged button is disabled
## when the link is the only path to the Hoard, so the controller also guards
## before clearing the pin. A locked corridor's button sells the lock + key pair
## instead and keeps the link.
func _sell_corridor(edge: Vector2i) -> void:
	if GameState.graph != null and GameState.graph.is_lock_edge(edge.x, edge.y):
		_sell_lock(edge)
		return
	var link: String = "%s–%s" % [_room_name(edge.x), _room_name(edge.y)]
	var refund: int = unit_view.corridor_sell_refund(edge)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	unit_view.set_hovered_corridor(DungeonGraph.INVALID_EDGE)
	if not GameState.build.sell_corridor(edge.x, edge.y):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		_refresh()
		return
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav", -10.0)
	_set_status("Corridor %s sold — +%dg refunded (50%%)." % [link, refund])
	_refresh()


## Sells the locked door's lock + key pair at 100% refund, leaves its corridor
## built, and immediately re-arms the LOCK + KEY card so the player can place a
## new lock elsewhere. Re-arming reserves the lock price again, so the sale and
## re-arm together leave the Hoard where it was until the card is canceled or
## placed.
func _sell_lock(edge: Vector2i) -> void:
	var link: String = "%s–%s" % [_room_name(edge.x), _room_name(edge.y)]
	var refund: int = unit_view.corridor_sell_refund(edge)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	unit_view.set_hovered_corridor(DungeonGraph.INVALID_EDGE)
	if not GameState.build.sell_lock():
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		_refresh()
		return
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav", -10.0)
	_select_lock()
	if selected_kind == HUD.SELECT_LOCK:
		_set_status(
			"Locked door %s sold — +%dg refunded (100%%). LOCK + KEY re-armed — click a built corridor, then a room for the key."
			% [link, refund]
		)
	else:
		_set_status(
			"Locked door %s sold — +%dg refunded (100%%). Select LOCK + KEY to place a new one."
			% [link, refund]
		)
		_refresh()


## Buys the selected monster's egg into a monster slot (§7). It is a fragile
## defender until it either survives incubation or is destroyed by heroes.
func _place_selected_egg(room: RoomState) -> void:
	var def: EggDef = DataDB.get_egg_def(selected_egg_id)
	var egg_name: String = selected_egg_id if def == null else def.display_name
	if not GameState.build.place_egg(room.id, selected_egg_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		overlay.shake_room(room.id)
		return
	var cost: int = 0 if def == null else def.price
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/coin.wav", -10.0)
	_set_status("%s placed in %s (%dg) — hatches in %s." % [
		egg_name, room.display_name(), cost, "0 raids" if def == null else def.raids_text()
	])
	_refresh()


## Deploys a hatched reserve monster for free into a room with a free slot.
func _place_selected_reserve(room: RoomState) -> void:
	var deployed_id: int = selected_reserve_id
	var monster: MonsterState = GameState.build.find_reserve(deployed_id)
	if monster == null:
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status("That monster is no longer in the reserve.")
		clear_stock_selection()
		return
	var monster_name: String = monster.display_name
	# Capture the card's screen anchor before the deploy removes it from the list.
	var arrow_from: Vector2 = hud.reserve_card_screen_position(deployed_id)
	if not GameState.build.place_reserve(deployed_id, room.id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		overlay.shake_room(room.id)
		return
	clear_stock_selection()
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/misc/random1.wav", -12.0)
	_set_status("%s deployed to %s from the reserve." % [monster_name, room.display_name()])
	_refresh()
	# A free reserve deploy lands with the same stamp as a bought monster, and a
	# dotted arc flies from the reserve card to the room it joined.
	unit_view.stamp_placement(deployed_id)
	if vfx_layer != null:
		vfx_layer.spawn_placement_stamp(unit_view.monster_position(deployed_id))
		if arrow_from != Vector2.ZERO:
			vfx_layer.spawn_deploy_arrow(
				arrow_from, GameState.graph.room_center_px(room.id)
			)


## One trap per room; a picked trap card never stacks a second copy.
func _place_trap(room: RoomState) -> void:
	var def: TrapDef = DataDB.get_trap_def(selected_trap_id)
	var trap_name: String = selected_trap_id if def == null else def.display_name
	if room.trap != null and room.trap.def_id == selected_trap_id:
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status("%s is already armed in %s." % [trap_name, room.display_name()])
		return
	if not GameState.build.place_trap(room.id, selected_trap_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		overlay.shake_room(room.id)
		return
	var cost: int = DataDB.get_trap_price(selected_trap_id)
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/metal-small1.wav", -10.0)
	_set_status("%s placed in %s (%dg)." % [trap_name, room.display_name(), cost])
	overlay.queue_redraw()
	unit_view.queue_redraw()


## First half of the lock flow: stage a built corridor, then ask for the key
## room. No gold moves yet, so a wrong second click can be corrected freely.
func _stage_lock(edge: Vector2i, built: bool) -> void:
	if not built:
		_set_status("Buy the corridor between %s and %s first." % [
			_room_name(edge.x), _room_name(edge.y)
		])
		return
	var lock_error: String = GameState.build.can_buy_lock(edge.x, edge.y)
	if not lock_error.is_empty():
		_set_status(lock_error)
		return
	pending_lock_edge = edge
	overlay.armed_lock_edge = edge
	overlay.queue_redraw()
	_set_status("Now click an open room on the entrance side for the key.")


## Second half of the lock flow: buy the staged corridor + the clicked Key Room.
## A refused room keeps the corridor staged so the player can pick another one.
func _place_lock(edge: Vector2i, key_room_id: int) -> void:
	if not GameState.build.buy_lock(edge.x, edge.y, key_room_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		overlay.shake_room(key_room_id)
		_set_status(GameState.build.last_error)
		return
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/world/door.wav", -10.0)
	pending_lock_edge = DungeonGraph.INVALID_EDGE
	if overlay != null:
		overlay.armed_lock_edge = DungeonGraph.INVALID_EDGE
	_clear_stock_pick()
	_refresh()
	_set_status("Lock and key placed.")


## Selects a placed monster for the two-click item flow and keeps its forged
## SELL button reachable. Any other armed stock card is dropped so the pick is
## unambiguous.
func _select_placed_monster(monster: MonsterState) -> void:
	if selected_kind != HUD.SELECT_NONE:
		_clear_stock_pick()
		_update_build_ghost()
	selected_placed_monster = monster.instance_id
	unit_view.set_selected_monster_id(selected_placed_monster)
	unit_view.set_pinned_trap(-1)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	unit_view.set_pinned_monster(selected_placed_monster)
	if monster.item_id.is_empty():
		_set_status("%s selected — click an item to buy + equip, or SELL %dg." % [
			monster.display_name, monster.sell_refund()
		])
		return
	var item_def: ItemDef = DataDB.get_item_def(monster.item_id)
	var item_name: String = monster.item_id if item_def == null else item_def.display_name
	_set_status("%s selected — holds %s; SELL %dg." % [
		monster.display_name, item_name, monster.sell_refund()
	])


## Clears the placed-monster pick (and its ring). Used on phase changes, new
## runs, sales, and any other stock pick.
func clear_placed_monster_selection() -> void:
	selected_placed_monster = -1
	if unit_view != null:
		unit_view.set_selected_monster_id(-1)
		unit_view.set_pinned_monster(-1)


## Finds a placed monster by instance id; null once it has been sold.
func _placed_monster_by_id(monster_id: int) -> MonsterState:
	if GameState.graph == null or monster_id <= 0:
		return null
	for room_id in GameState.graph.room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster != null and monster.instance_id == monster_id:
				return monster
	return null


## Buys one item and equips it on a specific monster. Both click orders land
## here, so price, gold, and one-item-per-monster checks stay in BuildSystem.
func _equip_item_on_monster(monster: MonsterState, item_id: String) -> bool:
	var def: ItemDef = DataDB.get_item_def(item_id)
	var item_name: String = item_id if def == null else def.display_name
	if not GameState.build.buy_item(monster.instance_id, item_id):
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status(GameState.build.last_error)
		return false
	var cost: int = 0 if def == null else def.price
	_play_sfx("res://rpg_sound_pack/RPG Sound Pack/inventory/metal-small2.wav", -10.0)
	_set_status("%s equipped on %s (%dg)." % [item_name, monster.display_name, cost])
	# Disarm the item card and any monster pin on a successful buy so the next
	# board click can never buy a stray second copy.
	clear_stock_selection()
	overlay.queue_redraw()
	unit_view.queue_redraw()
	return true


## Equips the armed item on a room click. Prefers the selected placed monster
## when it lives in this room; otherwise picks the first empty holder (§8).
func _equip_selected_item(room: RoomState) -> void:
	if room.monsters.is_empty():
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status("%s has no monster to equip." % room.display_name())
		return
	var target: MonsterState = null
	if selected_placed_monster > 0:
		var selected: MonsterState = _placed_monster_by_id(selected_placed_monster)
		if (
			selected != null and room.monsters.has(selected)
			and selected.item_id.is_empty()
		):
			target = selected
	if target == null:
		for monster in room.monsters:
			if monster != null and monster.item_id.is_empty():
				target = monster
				break
	if target == null:
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		_set_status("Every monster in %s already holds an item." % room.display_name())
		return
	_equip_item_on_monster(target, selected_item_id)


# --- End-of-raid transition -------------------------------------------------


## RESULTS stays fully visible until a click/Space confirms it; then a
## two-second fade covers the RESULTS -> BUILD hand-off. The board and sidebar
## never unload: once the fade reaches black, cleanup runs and the same screen
## fades back in with the next wave armed. Manual stepping keeps the timing
## deterministic in headless checks.
func _advance_results_exit(delta: float) -> void:
	if not _results_exiting or _results_waiting_for_click:
		return
	if _board_restored:
		_board_reveal_elapsed += maxf(delta, 0.0)
		var reveal: float = clampf(_board_reveal_elapsed / BOARD_REVEAL_SECONDS, 0.0, 1.0)
		_set_fade_alpha(1.0 - reveal)
		# Presentation only: staggered row shutters clear top-to-bottom while the
		# intact whole-board rect keeps its linear fade (headless checks read it).
		if vfx_layer != null:
			vfx_layer.advance_board_reveal(reveal)
		if reveal >= 1.0:
			_reset_results_exit()
		return
	_results_elapsed += maxf(delta, 0.0)
	if not _fade_motes_started:
		_fade_motes_started = true
		if vfx_layer != null:
			vfx_layer.spawn_fade_motes(RESULTS_FADE_SECONDS)
	var progress: float = clampf(_results_elapsed / RESULTS_FADE_SECONDS, 0.0, 1.0)
	_set_fade_alpha(progress)
	if progress >= 1.0:
		_board_restored = true
		_board_reveal_elapsed = 0.0
		_finish_results()
		# Manual headless stepping can span the whole reveal in one tick; normal
		# frames keep `_results_exiting` set so the fade-in renders over 0.4 s.
		if _results_exiting and delta >= BOARD_REVEAL_SECONDS:
			_board_reveal_elapsed = BOARD_REVEAL_SECONDS
			_set_fade_alpha(0.0)
			_reset_results_exit()


## Arms the read-only results hold. The HUD prompt is the only affordance; there
## is still no Continue button or scene change.
func _begin_results_exit() -> void:
	_results_exiting = true
	_results_waiting_for_click = true
	_results_elapsed = 0.0
	_board_restored = false
	_board_reveal_elapsed = 0.0
	_fade_motes_started = false
	_set_fade_alpha(0.0)


## Click/Space acknowledgement: stop holding the stats and start the existing
## fade clock. Extra input during the fade is ignored, and no BUILD action runs.
func _confirm_results() -> bool:
	if not _results_exiting or not _results_waiting_for_click:
		return false
	if GameState.phase != GameState.Phase.RESULTS:
		return false
	_results_waiting_for_click = false
	_results_elapsed = 0.0
	if hud != null:
		hud.set_results_confirmed()
	return true


func _reset_results_exit() -> void:
	_results_exiting = false
	_results_waiting_for_click = false
	_results_elapsed = 0.0
	_board_restored = false
	_board_reveal_elapsed = 0.0
	_fade_motes_started = false
	_set_fade_alpha(0.0)
	if vfx_layer != null:
		vfx_layer.clear_fade_motes()
		vfx_layer.clear_board_reveal()
	if hud != null:
		hud.reset_results_fx()


## RESULTS -> BUILD in place: cleanup runs behind the black fade, the map stays
## loaded, and the sidebar returns on the Monsters tab for the next wave (it
## scrolls to the top reserve when the raid hatched something).
func _finish_results() -> void:
	if not GameState.finish_results():
		_reset_results_exit()
		_set_status("The build board could not be restored.")
		return
	if hud != null:
		hud.hide_results()
	# Presentation only: the returned BUILD board clears row-by-row under the
	# still-fading whole-board rect. Row bands come from the live graph.
	if vfx_layer != null and GameState.graph != null:
		vfx_layer.begin_board_reveal(_board_row_rects())
	if vfx_layer != null and GameState.graph != null:
		for hatch in GameState.last_hatched:
			var room_id: int = int(hatch.get("room_id", -1))
			if room_id >= 0:
				vfx_layer.spawn_egg_hatch(GameState.graph.room_center_px(room_id))
	clear_stock_selection()
	# The reserve sits at the top of the Monsters tab. A raid that hatched eggs
	# scrolls back to it so the gold-bordered card is the first thing seen.
	hud.select_tab(HUD.TAB_MONSTERS)
	_set_status("Wave %d — place guards or eggs, then START NEXT WAVE." % GameState.run.level)
	# Turtle Knights enter the draw at L12, so teach the armor counter as soon as
	# the next BUILD board is armed. The HUD keys this one-shot by "armor".
	if GameState.run != null and not GameState.run.endless and GameState.run.level == 12:
		_show_tutorial("armor")
	# Level 20 is the final regular boss wave: warn before the player starts it.
	if GameState.run != null and not GameState.run.endless and GameState.run.level == DungeonRun.MAX_LEVEL:
		_show_tutorial("level_20_warning")
	_refresh()
	# Presentation only: pulse the incubation line when this raid hatched eggs.
	if not GameState.last_hatched.is_empty():
		hud.pulse_egg_status()
		# Scroll the Monsters tab to the HATCHED MONSTERS! reserve at the top,
		# and teach where it lives once per run so a first hatch never looks lost.
		hud.scroll_monster_tab_to_reserve()
		_show_tutorial("egg_hatched")


## Clears every stock selection and the build ghost. Used on startup, new runs,
## and phase resets so a room click can never buy a silent default monster.
func clear_stock_selection() -> void:
	_clear_stock_pick()
	clear_placed_monster_selection()
	_update_build_ghost()


## Drops the sidebar pick only. The placed-monster pick is cleared separately so
## selecting a token does not wipe the card highlight mid-flow.
func _clear_stock_pick() -> void:
	_apply_selection(HUD.SELECT_NONE)


## Mirrors one BuildSelection onto the primitive fields and the HUD. Every stock
## selector goes through here so the value object cannot drift from either view.
func _apply_selection(
	kind: String, stock_id: String = "", reserve_id: int = -1
) -> void:
	clear_pending_move()
	var refunded_lock_gold: bool = false
	if kind != HUD.SELECT_LOCK:
		pending_lock_edge = DungeonGraph.INVALID_EDGE
		if overlay != null:
			overlay.armed_lock_edge = DungeonGraph.INVALID_EDGE
		if GameState.build != null and GameState.build.has_reserved_lock_gold():
			GameState.build.refund_lock_gold()
			refunded_lock_gold = true
	if kind == HUD.SELECT_RESERVE:
		selection.set_reserve(reserve_id)
	elif kind == HUD.SELECT_NONE:
		selection.clear()
	else:
		selection.set_stock(kind, stock_id)
	selected_kind = selection.kind
	selected_monster_id = selection.monster_id
	selected_trap_id = selection.trap_id
	selected_item_id = selection.item_id
	selected_egg_id = selection.egg_id
	selected_reserve_id = selection.reserve_id
	match selection.kind:
		HUD.SELECT_MONSTER:
			hud.set_selected_monster(selection.monster_id)
		HUD.SELECT_TRAP:
			hud.set_selected_trap(selection.trap_id)
		HUD.SELECT_ITEM:
			hud.set_selected_item(selection.item_id)
		HUD.SELECT_EGG:
			hud.set_selected_egg(selection.egg_id)
		HUD.SELECT_RESERVE:
			hud.set_selected_reserve(selection.reserve_id)
		HUD.SELECT_LOCK:
			hud.set_selected_lock()
		_:
			hud.clear_stock_selection()

	if refunded_lock_gold and hud != null and GameState.run != null:
		hud.gold_label.text = "GOLD %d" % GameState.run.gold


## Resets the sidebar selection without running a purchase. Used after tab /
## phase resets so no stale trap or item card stays highlighted.
func select_stock(kind: String, stock_id: String) -> void:
	clear_placed_monster_selection()
	_apply_selection(kind, stock_id, selected_reserve_id)
	_update_build_ghost()


func _set_fade_alpha(alpha: float) -> void:
	if fade_rect == null:
		return
	var color: Color = fade_rect.color
	color.a = clampf(alpha, 0.0, 1.0)
	fade_rect.color = color
	fade_rect.visible = color.a > 0.0


## World-space row bands for the staggered BUILD reveal, top row first. Room
## slots never move, so these stay stable across levels; only the shutter alpha
## animates. Presentation only — nothing here reads or writes board legality.
func _board_row_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return rects
	for row in DungeonGraph.ROWS:
		var band := Rect2()
		var found: bool = false
		for room_id in graph.room_ids():
			var room: RoomState = graph.get_room(room_id)
			if room == null or room.cell.y != row:
				continue
			var room_rect: Rect2 = graph.room_rect_px(room_id)
			if not found:
				band = room_rect
				found = true
			else:
				band = band.merge(room_rect)
		if found:
			# A little padding covers the corridor gaps between rooms in a row.
			rects.append(band.grow(DungeonGraph.TILE_SIZE * 0.5))
	return rects


## Keeps the build overlay's ghost preview in sync with the current selection and
## hovered room. Presentation-only: it mirrors placement legality but never gates
## actions (BuildSystem/RoomValidator remain authoritative).
func _update_build_ghost() -> void:
	if overlay == null:
		return
	var kind: String = ""
	var stock_id: String = ""
	var valid: bool = false
	if GameState.phase == GameState.Phase.BUILD and hovered_room >= 0:
		kind = selected_kind
		match kind:
			HUD.SELECT_MONSTER:
				stock_id = selected_monster_id
				valid = GameState.build != null and GameState.build.can_place_monster(
					hovered_room, stock_id
				).is_empty()
			HUD.SELECT_TRAP:
				stock_id = selected_trap_id
				valid = GameState.build != null and GameState.build.can_place_trap(
					hovered_room, stock_id
				).is_empty()
			HUD.SELECT_EGG:
				stock_id = selected_egg_id
				valid = GameState.build != null and GameState.build.can_place_egg(
					hovered_room, stock_id
				).is_empty()
			_:
				kind = ""
				stock_id = ""
	overlay.ghost_kind = kind
	overlay.ghost_id = stock_id
	overlay.ghost_valid = valid
	overlay.lock_selected = (
		GameState.phase == GameState.Phase.BUILD
		and selected_kind == HUD.SELECT_LOCK
	)
	if unit_view == null:
		return
	# The PLACE HERE popup mirrors Buy Monster / Buy Egg selection and validity
	# into the view that owns the forged-button style. It never gates the click.
	var place_room: int = -1
	var place_is_egg: bool = false
	if (
		(kind == HUD.SELECT_MONSTER or kind == HUD.SELECT_EGG)
		and GameState.phase == GameState.Phase.BUILD
		and hovered_room >= 0
	):
		place_room = hovered_room
		place_is_egg = kind == HUD.SELECT_EGG
	unit_view.set_place_here(place_room, valid, place_is_egg)
	# While an item card is armed the hovered monster shows only EQUIP; SELL/MOVE
	# popups step aside until another selection clears the item pick.
	unit_view.set_item_armed(
		selected_kind == HUD.SELECT_ITEM and GameState.phase == GameState.Phase.BUILD
	)
	# The EQUIP hint follows the hovered monster while an item card is armed.
	# BuildSystem owns the legality check, so a held item / low Hoard greys it.
	var equip_id: int = -1
	var equip_valid: bool = false
	if selected_kind == HUD.SELECT_ITEM and GameState.phase == GameState.Phase.BUILD:
		equip_id = unit_view.hovered_monster_id
		if equip_id <= 0 and selected_placed_monster > 0:
			equip_id = selected_placed_monster
		if equip_id > 0 and GameState.build != null:
			equip_valid = GameState.build.can_buy_item(
				equip_id, selected_item_id
			).is_empty()
	unit_view.set_equip_hint(equip_id, equip_valid)


## A/D or Left/Right during RAID cycles which living hero the active/ready ULT
## targets.
func _cycle_ult_target(direction: int) -> bool:
	if GameState.phase != GameState.Phase.RAID:
		return false
	var raid: RaidSim = GameState.raid
	if raid == null or raid.ultimate == null:
		return false
	var room_id: int = raid.ultimate.active_room()
	if room_id < 0:
		room_id = raid.ultimate.ready_room()
	if room_id < 0:
		return false
	var hero_id: int = raid.cycle_ultimate_target(room_id, direction)
	if hero_id <= 0:
		_set_status("No living hero to target in %s." % _room_name(room_id))
		return false
	raid_view.queue_redraw()
	var hero: HeroState = null
	for candidate in raid.heroes:
		if candidate != null and candidate.id == hero_id:
			hero = candidate
			break
	if hero != null:
		_set_status("ULT target: %s (Ln %d)." % [hero.display_name, hero.level])
	return true


func _ult_target_hero_at(mouse: Vector2, room_id: int) -> HeroState:
	var raid: RaidSim = GameState.raid
	if raid == null:
		return null
	var best: HeroState = null
	var best_dist: float = 24.0
	for hero in raid.heroes:
		if hero == null or not hero.is_active() or hero.room_id != room_id:
			continue
		var pos: Vector2 = _hero_world_position(hero.id, hero.room_id)
		var dist: float = pos.distance_to(mouse)
		if dist <= best_dist:
			best_dist = dist
			best = hero
	return best


func _set_ult_target(room_id: int, hero_id: int) -> bool:
	var raid: RaidSim = GameState.raid
	if raid == null:
		return false
	var selected_id: int = raid.set_ultimate_target(room_id, hero_id)
	if selected_id <= 0:
		return false
	raid_view.queue_redraw()
	for candidate in raid.heroes:
		if candidate != null and candidate.id == selected_id:
			_set_status("ULT target: %s (Ln %d)." % [candidate.display_name, candidate.level])
			return true
	return true


func _handle_raid_space() -> void:
	var raid: RaidSim = GameState.raid
	if raid == null or raid.ultimate == null:
		return
	if raid.ultimate.active_room() >= 0:
		_tap_ultimate()
		return
	var ready_room: int = raid.ultimate.ready_room()
	if ready_room >= 0:
		_activate_ultimate(ready_room)
		return
	_set_status("No ULT ready.")


func _handle_raid_click(mouse: Vector2) -> void:
	var raid: RaidSim = GameState.raid
	if raid == null or raid.ultimate == null:
		return
	var ult_room: int = raid.ultimate.active_room()
	if ult_room < 0:
		ult_room = raid.ultimate.ready_room()
	# Clicking a hero in the active/ready ULT room selects that target.
	if ult_room >= 0:
		var picked: HeroState = _ult_target_hero_at(mouse, ult_room)
		if picked != null:
			_set_ult_target(ult_room, picked.id)
			return
	if raid.ultimate.active_room() >= 0:
		_tap_ultimate()
		return
	if hovered_room >= 0 and raid.ultimate.is_ready(hovered_room):
		_activate_ultimate(hovered_room)
		return
	_set_status("No ULT ready.")


func _activate_ultimate(room_id: int) -> void:
	var raid: RaidSim = GameState.raid
	if raid == null:
		return
	if raid.activate_ultimate(room_id):
		# The ring and bar own screen centre now. Hold any queued centre-screen
		# hint so its 0.35 s inter-card gap cannot drop a banner over the text.
		if hud != null:
			hud.set_tutorials_paused(true)
		if raid.ultimate.is_assist_room(room_id):
			if raid.ultimate.uses_circle(room_id):
				_set_status("PRACTICE ULT — wide timing window.")
			else:
				_set_status("PRACTICE WEAK ULT — wide bar window.")
		elif raid.ultimate.uses_circle(room_id):
			_set_status("ULT circle — tap near the peak for x2.5.")
		else:
			_set_status("WEAK ULT — no circle, just the bar.")
		raid_view.queue_redraw()
	else:
		_set_status("No ULT there.")


func _tap_ultimate() -> void:
	var raid: RaidSim = GameState.raid
	if raid == null:
		return
	if raid.ultimate.is_circle_leading(raid.tick):
		_set_status("Watch the circle.")
		return
	if raid.ultimate.is_previewing():
		_set_status("Wait for the bar to move.")
		return
	var result: Dictionary = raid.tap_ultimate()
	if result.is_empty():
		_set_status("The meter is not running.")
		return
	raid_view.queue_redraw()


func _select_monster(def_id: String) -> void:
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	var def: MonsterDef = DataDB.get_monster_def(def_id)
	if def == null:
		_set_status("Unknown monster.")
		return
	if def.egg_only:
		_set_status("%s is egg-only." % def.display_name)
		return
	clear_placed_monster_selection()
	_apply_selection(HUD.SELECT_MONSTER, def_id)
	_update_build_ghost()
	_set_status("%s — %dg. Click a room." % [def.display_name, def.cost])


func _select_trap(trap_id: String) -> void:
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	var def: TrapDef = DataDB.get_trap_def(trap_id)
	if def == null:
		_set_status("Unknown trap.")
		return
	clear_placed_monster_selection()
	_apply_selection(HUD.SELECT_TRAP, trap_id)
	_update_build_ghost()
	_set_status("%s — %dg. Click an empty room." % [
		def.display_name, DataDB.get_trap_price(trap_id)
	])


func _select_item(item_id: String) -> void:
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	var def: ItemDef = DataDB.get_item_def(item_id)
	if def == null:
		_set_status("Unknown item.")
		return
	_apply_selection(HUD.SELECT_ITEM, item_id)
	_update_build_ghost()
	# Monster -> item: a placed monster already picked consumes the purchase
	# immediately, through the same path as item -> monster.
	if selected_placed_monster > 0:
		var target: MonsterState = _placed_monster_by_id(selected_placed_monster)
		if target != null:
			_equip_item_on_monster(target, item_id)
			return
		clear_placed_monster_selection()
	_set_status("%s — %dg. Click a monster to buy + equip (or a room)." % [
		def.display_name, def.price
	])


## Arms one monster's Buy Egg card in the Monsters tab's egg section. The
## selection is repeatable, so a player can buy several eggs of the same kind
## while the price allows it.
func _select_egg(egg_id: String) -> void:
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	var def: EggDef = DataDB.get_egg_def(egg_id)
	if def == null:
		_set_status("Unknown egg.")
		return
	clear_placed_monster_selection()
	_apply_selection(HUD.SELECT_EGG, egg_id)
	_update_build_ghost()
	_set_status("%s — %dg. Click a room with a free monster slot." % [
		def.display_name, def.price
	])
	_show_tutorial("egg_gamble")


## Arms the one lock + key card. The next click stages a built corridor gap;
## the following click places the key on an eligible room.
func _select_lock() -> void:
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	if GameState.graph == null:
		_set_status("The board is not ready.")
		return
	if GameState.graph.has_lock():
		_set_status("The dungeon already has its one lock.")
		return
	clear_placed_monster_selection()
	pending_lock_edge = DungeonGraph.INVALID_EDGE
	var reserve_error: String = GameState.build.reserve_lock_gold()
	if not reserve_error.is_empty():
		_set_status(reserve_error)
		return
	_apply_selection(HUD.SELECT_LOCK)
	unit_view.set_pinned_corridor(DungeonGraph.INVALID_EDGE)
	unit_view.set_hovered_corridor(DungeonGraph.INVALID_EDGE)
	_update_build_ghost()
	_refresh()
	_set_status("Lock + key — %dg reserved. Click a built corridor, then a room for the key." % DataDB.get_cost("lock_and_key"))
	_show_tutorial("lock_key")


func _select_reserve(monster_id: int) -> void:
	if GameState.phase != GameState.Phase.BUILD:
		_set_status("Build phase only.")
		return
	var monster: MonsterState = GameState.build.find_reserve(monster_id)
	if monster == null:
		_set_status("That monster is no longer in the reserve.")
		return
	clear_placed_monster_selection()
	_apply_selection(HUD.SELECT_RESERVE, "", monster_id)
	_update_build_ghost()
	_set_status("%s is ready — click a room with a free monster slot." % monster.display_name)


func _menu_continue() -> void:
	if _pause_menu:
		_pause_menu = false
		hud.hide_start_menu()
		_set_status("Paused - resumed.")
		return
	_sim_accumulator = 0.0
	_clear_ult_presentation()
	_reset_results_exit()
	if not GameState.try_resume_run():
		_set_status("No saved run to continue.")
		hud.show_start_menu(GameState.has_saved_run())
		return
	hud.hide_start_menu()
	clear_stock_selection()
	hud.reset_tutorials()
	hud.select_tab(HUD.TAB_MONSTERS)
	hovered_room = -1
	hovered_edge = DungeonGraph.INVALID_EDGE
	unit_view.clear_sell_target()
	overlay.hovered_room = -1
	overlay.hovered_edge = DungeonGraph.INVALID_EDGE
	overlay.queue_redraw()
	unit_view.queue_redraw()
	raid_view.queue_redraw()
	_refresh()
	if GameState.phase == GameState.Phase.RUN_END:
		if GameState.last_souls_award > 0 or GameState.end_reason == "win":
			hud.show_souls_award(GameState.last_souls_award, GameState.end_reason == "win")
		_set_status("Saved run loaded - the run is over.")
	else:
		_set_status("Run resumed - level %d / %dg / seed %d." % [
			GameState.run.level, GameState.run.gold, GameState.run.run_seed
		])


func _menu_new_game() -> void:
	_pause_menu = false
	hud.hide_start_menu()
	_start_new_run(true)
	_show_tutorial("welcome")


func _menu_quit() -> void:
	get_tree().quit()


func _toggle_pause_menu() -> void:
	if hud == null:
		return
	if hud.is_credits_visible():
		_play_sfx("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav", -12.0)
		hud.hide_credits_panel()
		return
	if hud.is_start_menu_visible():
		_pause_menu = false
		hud.hide_start_menu()
		_set_status("Paused - resumed.")
		return
	_pause_menu = true
	hud.show_start_menu(true)
	_set_status("Paused - Esc or Continue to resume.")


func _start_new_run(reset_souls: bool = false) -> void:
	_sim_accumulator = 0.0
	_clear_ult_presentation()
	# A fresh run can interrupt an in-flight fade; drop every results/transition
	# widget before rebuilding the board so no stale card or mote leaks through.
	_reset_results_exit()
	GameState.new_run(GameState.AUTO_SEED, {}, reset_souls)
	clear_stock_selection()
	hud.reset_tutorials()
	hud.select_tab(HUD.TAB_MONSTERS)
	hovered_room = -1
	hovered_edge = DungeonGraph.INVALID_EDGE
	unit_view.clear_sell_target()
	overlay.hovered_room = -1
	overlay.hovered_edge = DungeonGraph.INVALID_EDGE
	overlay.queue_redraw()
	unit_view.queue_redraw()
	raid_view.queue_redraw()
	_set_status("New run — %dg." % GameState.run.gold)


## Continues the L20 victory in the same run. No board, Hoard, Souls, vault, or
## seed reset: only the level jumps to 21 and endless waves begin. The board is
## prepared through GameState so lock/egg/monster cleanup still happens.
func _continue_endless() -> void:
	_sim_accumulator = 0.0
	_clear_ult_presentation()
	_reset_results_exit()
	if not GameState.continue_endless():
		_set_status(GameState.last_error)
		return
	clear_stock_selection()
	hovered_room = -1
	hovered_edge = DungeonGraph.INVALID_EDGE
	unit_view.clear_sell_target()
	_set_status(
		"Endless — level %d — %d heroes, rewards capped at L20." % [
			GameState.run.level, WaveSpawner.ENDLESS_PARTY_SIZE
		]
	)


## Debug-only final-wave jump. The HUD button only emits a signal; GameState
## owns the level/gold mutation and returns to BUILD from whatever beat was live.
## Clear the same transient presentation a fresh run would so no stale ULT,
## results card, or hovered sell/ghost survives the jump.
func _debug_jump_to_final() -> void:
	_debug_reset_transient_state()
	if not GameState.debug_jump_to_final():
		_set_status(GameState.last_error)
		return
	_debug_clear_selection()
	_show_tutorial("level_20_warning")
	_set_status(
		"Debug — level %d · %dg." % [
			GameState.run.level, GameState.run.gold
		]
	)


## Companion debug jump straight into endless L21. Same run identity and stipend
## as the L20 shortcut, but the endless flag stays on so waves spawn from L21.
func _debug_enter_endless() -> void:
	_debug_reset_transient_state()
	if not GameState.debug_enter_endless():
		_set_status(GameState.last_error)
		return
	_debug_clear_selection()
	_set_status(
		"Debug endless — level %d · %dg." % [
			GameState.run.level, GameState.run.gold
		]
	)


## Debug-only profile restore. There is deliberately no boot-time load and no
## start screen: the LOAD button is the sole path back from user://souls_debug.json.
## Souls/vault changes are meta-only; _refresh() repaints every HUD readout.
func _debug_load_save() -> void:
	if not GameState.load_profile():
		_set_status(GameState.last_save_error)
		return
	_debug_clear_selection()
	_refresh()
	var stats: Dictionary = GameState.lifetime_stats
	_set_status(
		"Debug save loaded — %d Souls · %d raids." % [
			GameState.run.souls, int(stats.get("raids", 0))
		]
	)


## Debug clear: erase the debug profile + run save, then start a fresh game.
func _debug_clear_save() -> void:
	if not GameState.clear_profile():
		_set_status(GameState.last_save_error)
		return
	if not GameState.clear_run_save():
		_set_status(GameState.last_run_save_error)
		return
	_start_new_run(true)
	_set_status("Save cleared — fresh game started.")


func _debug_reset_transient_state() -> void:
	_sim_accumulator = 0.0
	_clear_ult_presentation()
	_reset_results_exit()


func _debug_clear_selection() -> void:
	clear_stock_selection()
	hovered_room = -1
	hovered_edge = DungeonGraph.INVALID_EDGE
	unit_view.clear_sell_target()
	overlay.hovered_room = -1
	overlay.hovered_edge = DungeonGraph.INVALID_EDGE
	overlay.queue_redraw()
	unit_view.queue_redraw()
	raid_view.queue_redraw()


func _update_hover_at(mouse: Vector2) -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	var tile := Vector2i(
		floori(mouse.x / DungeonGraph.TILE_SIZE),
		floori(mouse.y / DungeonGraph.TILE_SIZE)
	)
	var room_id: int = graph.room_at_tile(tile)
	var edge: Vector2i = DungeonGraph.INVALID_EDGE
	if room_id < 0:
		edge = graph.edge_at_tile(tile)
	if (
		GameState.phase == GameState.Phase.BUILD
		and edge != DungeonGraph.INVALID_EDGE
		and not graph.has_corridor(edge.x, edge.y)
	):
		_show_tutorial("corridor_gaps")
	if room_id != hovered_room or edge != hovered_edge:
		hovered_room = room_id
		hovered_edge = edge
		overlay.hovered_room = room_id
		overlay.hovered_edge = edge
		overlay.armed_lock_edge = (
			pending_lock_edge if selected_kind == HUD.SELECT_LOCK
			else DungeonGraph.INVALID_EDGE
		)
		overlay.queue_redraw()
		hud.set_help(_help_text())
	# Keep the sell/move button alive while the pointer moves from the token to
	# it, then let the pinned id take over after a click. While a move is armed,
	# every other hover affordance stays hidden; only the CANCEL button is live.
	if pending_move_monster_id > 0:
		unit_view.set_hovered_monster(-1)
		unit_view.set_hovered_trap(-1)
		unit_view.set_hovered_corridor(DungeonGraph.INVALID_EDGE)
		if hud != null:
			hud.set_hover_status("")
		_update_build_ghost()
		return
	var sell_target: Dictionary = unit_view.sell_button_target_at_position(mouse)
	var sell_kind: String = str(sell_target.get("kind", ""))
	var hovered_monster: int = -1
	var hovered_trap: int = -1
	var corridor_edge: Vector2i = DungeonGraph.INVALID_EDGE
	# The EQUIP hint itself is part of its monster's hover target, so moving onto
	# the forged button must not drop the hint or its live stat line.
	var equip_hover_id: int = unit_view.equip_button_monster_at_position(mouse)
	var move_hover_id: int = unit_view.move_button_target_at_position(mouse)
	if equip_hover_id > 0:
		hovered_monster = equip_hover_id
	elif move_hover_id > 0:
		hovered_monster = move_hover_id
	elif sell_kind == "monster":
		hovered_monster = int(sell_target["id"])
	elif sell_kind == "trap":
		hovered_trap = int(sell_target["id"])
	elif sell_kind == "corridor":
		corridor_edge = sell_target["edge"]
	else:
		var monster: MonsterState = unit_view.monster_at_position(mouse)
		if monster != null:
			hovered_monster = monster.instance_id
		else:
			var trap: TrapState = unit_view.trap_at_position(mouse)
			if trap != null:
				hovered_trap = trap.room_id
			else:
				corridor_edge = unit_view.corridor_at_position(mouse)
	# While the lock card is armed, the gap click places the door; hide the
	# corridor sell button so it cannot steal that click.
	if selected_kind == HUD.SELECT_LOCK:
		corridor_edge = DungeonGraph.INVALID_EDGE
	unit_view.set_hovered_monster(hovered_monster)
	unit_view.set_hovered_trap(hovered_trap)
	unit_view.set_hovered_corridor(corridor_edge)
	# The bottom-left console mirrors a hovered body's live stats — placed
	# monsters in BUILD, monsters and heroes once the raid is running. Moving off
	# hands the strip back to its last normal status message.
	var stat_monster: MonsterState = (
		unit_view.monster_by_id(hovered_monster) if hovered_monster > 0 else null
	)
	if hud != null:
		hud.set_hover_status(_resolve_hover_stat_text(mouse, stat_monster))
	# Runs after the hovered monster is known so the EQUIP hint can target it.
	_update_build_ghost()


func _refresh() -> void:
	if GameState.run == null:
		return
	if (
		selected_kind == HUD.SELECT_RESERVE
		and GameState.build != null
		and GameState.build.find_reserve(selected_reserve_id) == null
	):
		clear_stock_selection()
	if (
		selected_placed_monster > 0
		and _placed_monster_by_id(selected_placed_monster) == null
	):
		clear_placed_monster_selection()
	var lock_placed: bool = GameState.graph != null and GameState.graph.has_lock()
	if selected_kind == HUD.SELECT_LOCK and lock_placed:
		clear_stock_selection()
	hud.set_lock_placed(lock_placed)
	hud.set_hoard(GameState.run.gold)
	hud.set_souls(GameState.run.souls)
	hud.set_soul_vault(
		GameState.soul_vault,
		GameState.run.souls,
		GameState.run.run_seed,
		GameState.end_reason,
		GameState.last_souls_award
	)
	hud.set_saved_profile(GameState.saved_profile_summary())
	hud.set_phase(
		GameState.phase, GameState.run.level, GameState.end_reason == "win"
	)
	hud.set_help(_help_text())
	if GameState.build != null:
		hud.set_egg_status(
			GameState.build.incubating_count(), GameState.build.reserve.size()
		)
		hud.set_reserve(GameState.build.reserve)
	_update_build_ghost()
	overlay.queue_redraw()
	unit_view.queue_redraw()
	raid_view.queue_redraw()


func _help_text() -> String: #usually unnecc.
	if GameState.phase == GameState.Phase.RAID:
		return " " #tidier
	if GameState.phase == GameState.Phase.RESULTS:
		return " "
	if GameState.phase == GameState.Phase.BUILD:
		if pending_move_monster_id > 0:
			return "MOVE %s — click a valid room; CANCEL stops" % _monster_display_name(
				pending_move_monster_id
			)
		if (
			hovered_edge != DungeonGraph.INVALID_EDGE
			and GameState.graph != null
			and GameState.graph.has_corridor(hovered_edge.x, hovered_edge.y)
		):
			if selected_kind == HUD.SELECT_LOCK:
				if pending_lock_edge == DungeonGraph.INVALID_EDGE:
					return "PLACE LOCK — click this corridor, then choose the key room"
				return "PLACE KEY — click a room for the key"
			if GameState.graph.is_lock_edge(hovered_edge.x, hovered_edge.y):
				if GameState.build != null:
					return "Locked door — wizards may pick · others fetch the key · SELL LOCK +%dg (100%%) re-arms LOCK + KEY" % (
						GameState.build.lock_sell_refund()
					)
				return "Locked door"
			var sale_error: String = RoomValidator.corridor_sale_error(
				GameState.graph, hovered_edge.x, hovered_edge.y
			)
			if not sale_error.is_empty():
				return sale_error
			if GameState.build != null:
				return "Corridor — click to sell for %dg (50%%)" % (
					GameState.build.corridor_sell_refund()
				)
		if selected_kind == HUD.SELECT_LOCK and hovered_room >= 0:
			if pending_lock_edge == DungeonGraph.INVALID_EDGE:
				return "Click a built corridor gap first to stage the lock"
			if GameState.build != null:
				var key_error: String = GameState.build.can_buy_lock(
					pending_lock_edge.x, pending_lock_edge.y, hovered_room
				)
				if not key_error.is_empty():
					return key_error
				return "PLACE KEY, heroes backtrack to it"
		if hovered_room >= 0 and GameState.graph != null:
			var room: RoomState = GameState.graph.get_room(hovered_room)
			var help_parts: Array[String] = []
			if GameState.graph.is_key_room(hovered_room):
				help_parts.append(
					"Key Room, heroes backtrack here when the door stays shut"
				)
			if room != null and not room.eggs.is_empty():
				help_parts.append(
					"Eggs here: fragile · incubate 1–2 raids · no refund · destroyed = no hatch"
				)
			if not help_parts.is_empty():
				return " · ".join(help_parts)
		return " "
	if GameState.phase == GameState.Phase.RUN_END:
		if GameState.end_reason == "win":
			return "Victory — ENDLESS MODE continues at L21; NEW RUN or R restarts"
		return "Game over — click NEW RUN or press R for a fresh run"
	return "New run ready"


func _set_status(message: String) -> void:
	hud.set_status(message)


func _setup_music() -> void:
	if _music_player != null:
		return
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = "Master"
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)


func _music_can_play() -> bool:
	return _music_player != null and DisplayServer.get_name() != "headless"


func _play_music_stream(path: String, from_position: float = 0.0) -> void:
	if not _music_can_play() or _music_muted:
		return
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_music_player.stream = stream
	_music_player.volume_db = -8.0
	_music_player.play(maxf(0.0, from_position))


func _stop_music() -> void:
	if _music_player != null:
		_music_player.stop()


func _store_music_path() -> String:
	if GameState.run != null and not GameState.run.endless:
		var level: int = GameState.run.level
		if WaveSpawner.is_boss_level(level):
			return MUSIC_BYRD_SLOW_2
	return MUSIC_BYRD_SLOW


func _play_store_music() -> void:
	var path: String = _store_music_path()
	if (
		_music_mode == MUSIC_MODE_STORE
		and _music_player != null
		and _music_player.playing
		and _music_player.stream != null
		and _music_player.stream.resource_path == path
	):
		return
	_music_mode = MUSIC_MODE_STORE
	_play_music_stream(path, 0.0)


func _raid_is_boss() -> bool:
	if GameState.raid == null:
		return false
	for hero in GameState.raid.heroes:
		if hero != null and hero.is_boss:
			return true
	return false


func _start_raid_music() -> void:
	if _raid_is_boss():
		_play_boss_music()
	else:
		_play_battle_music()


func _boss_track_index_for_current_raid() -> int:
	# Level 5/10 use byrdcomplex, 15/20 use scarlatti fast.
	var level: int = 0
	if GameState.run != null:
		level = GameState.run.level
	if level >= 15:
		return 1
	return 0


func _play_boss_music() -> void:
	_music_mode = MUSIC_MODE_BOSS
	if _boss_tracks.is_empty():
		return
	_boss_track_index = clampi(_boss_track_index_for_current_raid(), 0, _boss_tracks.size() - 1)
	var pos: float = 0.0
	if _boss_track_index < _boss_positions.size():
		pos = maxf(0.0, _boss_positions[_boss_track_index])
	_play_music_stream(_boss_tracks[_boss_track_index], pos)


func _play_battle_music() -> void:
	_music_mode = MUSIC_MODE_BATTLE
	if _battle_tracks.is_empty():
		return
	_battle_track_index = posmod(_battle_track_index, _battle_tracks.size())
	_play_music_stream(_battle_tracks[_battle_track_index], _battle_position)


func _remember_raid_music_position() -> void:
	if _music_player == null:
		return
	if _music_mode == MUSIC_MODE_BATTLE:
		_battle_position = maxf(0.0, _music_player.get_playback_position())
		# If we somehow captured the very end, advance to the next track.
		var stream: AudioStream = _music_player.stream
		if stream != null and _battle_position >= maxf(0.0, stream.get_length() - 0.05):
			_battle_position = 0.0
			_battle_track_index = posmod(_battle_track_index + 1, _battle_tracks.size())
		_stop_music()
		return
	if _music_mode == MUSIC_MODE_BOSS:
		var pos: float = maxf(0.0, _music_player.get_playback_position())
		var stream_b: AudioStream = _music_player.stream
		if stream_b != null and pos >= maxf(0.0, stream_b.get_length() - 0.05):
			pos = 0.0
		if _boss_track_index >= 0 and _boss_track_index < _boss_positions.size():
			_boss_positions[_boss_track_index] = pos
		_stop_music()


func _on_music_finished() -> void:
	if _music_muted:
		return
	match _music_mode:
		MUSIC_MODE_STORE:
			_play_music_stream(_store_music_path(), 0.0)
		MUSIC_MODE_BOSS:
			if _boss_track_index >= 0 and _boss_track_index < _boss_positions.size():
				_boss_positions[_boss_track_index] = 0.0
			if not _boss_tracks.is_empty():
				_boss_track_index = clampi(_boss_track_index, 0, _boss_tracks.size() - 1)
				_play_music_stream(_boss_tracks[_boss_track_index], 0.0)
		MUSIC_MODE_BATTLE:
			_battle_track_index = posmod(_battle_track_index + 1, _battle_tracks.size())
			_battle_position = 0.0
			_play_music_stream(_battle_tracks[_battle_track_index], 0.0)
		_:
			pass


func _play_sfx(path: String, volume_db: float = -10.0, pitch_scale: float = 1.0) -> void:
	var sound_node: Node = get_node_or_null("/root/Sound")
	if sound_node != null and sound_node.has_method("play"):
		sound_node.call("play", path, volume_db, pitch_scale)


## Quiet per-archetype attack cues (presentation only).
## Trap activation cues (presentation only, separate from attack SFX).
func _play_trap_sfx(trap_id: String) -> void:
	match trap_id:
		"spike_pit":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/inventory/metal-small1.wav",
				"res://rpg_sound_pack/RPG Sound Pack/inventory/metal-small2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/inventory/metal-small3.wav",
			], -14.0, 0.95, 1.08)
		"poisoned_spike_maze":
			_play_sfx_variant([
				"res://sound/kenyOGG/doorClose_1.ogg",
				"res://sound/kenyOGG/doorClose_2.ogg"
			], -14.0, 0.95, 1.08)
		"choke_vent":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/misc/random3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/misc/random4.wav",
				"res://sound/kenyOGG/creak2.ogg"
			], -16.0, 0.85, 1.0)
		"gas_vent":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/misc/random3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/misc/random5.wav",
				"res://sound/kenyOGG/creak2.ogg"
			], -15.0, 0.78, 0.95)
		"boulder":
			_play_sfx_variant([
				"res://sound/kenyOGG/doorClose_3.ogg",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav",
			], -12.0, 0.70, 0.86)
		"silent_maw":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav",
			], -14.0, 0.85, 0.98)
		"skullsplitter":
			_play_sfx_variant([
				"res://sound/RPG Sound Pack/battle/sword-unsheathe.wav",
				"res://sound/RPG Sound Pack/battle/sword-unsheathe2.wav"
			], -14.0, 0.90, 1.02)
		"mine":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/inventory/coin.wav",
				"res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/inventory/coin3.wav",
			], -12.0, 0.98, 1.08)
		_:
			pass


## Increasing impact/explosion-style ULT feedback (separate from normal attack SFX).
func _play_ult_impact_sfx(band: String) -> void:
	match band:
		RhythmUltimate.BAND_BASELINE:
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/battle/swing2.wav", -14.0, 0.78)
		RhythmUltimate.BAND_GOOD:
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/battle/swing2.wav", -11.0, 0.72)
			_play_sfx("res://sound/RPG Sound Pack/interface/interface1.wav", -14.0, 0.90)
		RhythmUltimate.BAND_PERFECT:
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav", -8.0, 0.68)
			_play_sfx("res://sound/RPG Sound Pack/interface/interface1.wav", -10.0, 0.82)
			_play_sfx("res://sound/RPG Sound Pack/interface/interface5.wav", -12.0, 0.70)
		RhythmUltimate.BAND_CRITICAL:
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav", -6.0, 0.62)
			_play_sfx("res://sound/RPG Sound Pack/interface/interface1.wav", -8.0, 0.76)
			_play_sfx("res://sound/RPG Sound Pack/interface/interface5.wav", -9.0, 0.64)
			_play_sfx("res://rpg_sound_pack/RPG Sound Pack/misc/random6.wav", -12.0, 0.80)
		_:
			pass


func _play_attack_sfx_for(def_id: String) -> void:
	match def_id:
		HeroState.FIGHTER, HeroState.TURTLE_KNIGHT, "skeleton":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/sword-unsheathe.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/sword-unsheathe2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/sword-unsheathe3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/sword-unsheathe4.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/sword-unsheathe5.wav",
			], -18.0, 0.96, 1.04)
		HeroState.WIZARD, "imp", "magician", "satan":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/inventory/cloth-heavy.wav",
			"res://sound/kenyOGG/cloth3.ogg"
		
				
			], -17.0, 0.95, 1.08)
		"shaman", HeroState.CLERIC:
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/inventory/metal-ringing.wav",
				"res://sound/UI_SFX_Set/switch5.wav",
			], -17.0, 0.95, 1.08)
			
		"golem":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/inventory/chainmail2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/spell.wav",
"res://rpg_sound_pack/RPG Sound Pack/misc/random6.wav"
			], -17.0, 0.95, 1.08)
		"goblin_chief":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/NPC/misc/wolfman.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/gutteral beast/mnstr10.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/gutteral beast/mnstr12.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav",
			], -18.0, 0.72, 0.86)
		HeroState.PEASANT, "goblin":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing2.wav",
				"res://rpg_sound_pack/RPG Sound Pack/battle/swing3.wav",
				"res://sound/UI_SFX_Set/click3.wav"
			], -18.0, 0.72, 0.86)
		"mimic", "slime":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime1.wav",
				"res://rpg_sound_pack/RPG Sound Pack/inventory/bottle.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime4.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime5.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime6.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime7.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime8.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime9.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/slime/slime10.wav",
			], -17.0, 0.92, 1.08)
		"dragon_whelp":
			# Whelp-sized roar layered under the bite so the egg-only dragon
			# reads clearly over the battle music.
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/NPC/beetle/bite-small3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/gutteral beast/mnstr3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/misc/burp.wav",
			], -15.0, 1.3, 1.55)
		"zombie":
			_play_sfx_variant([
				"res://sound/kenyOGG/dropLeather.ogg"
			], -17.0, 1.08, 1.22)			
			
		"ghost":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/NPC/beetle/bite-small3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/shade/shade3.wav",
			], -17.0, 1.08, 1.22)
			
			
		"blue_dragon":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/misc/burp.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/gutteral beast/mnstr3.wav",
				"res://rpg_sound_pack/RPG Sound Pack/NPC/gutteral beast/mnstr5.wav",
				"res://rpg_sound_pack/RPG Sound Pack/misc/random1.wav"
			], -17.0, 1.08, 1.22)
		"seer":
			_play_sfx_variant([
				"res://rpg_sound_pack/RPG Sound Pack/inventory/cloth-heavy.wav",
			], -17.0, 1.08, 1.22)
		"spider", "bat":
			_play_sfx_variant([
				"res://sound/UI_SFX_Set/switch33.wav",
				"res://rpg_sound_pack/RPG Sound Pack/misc/random3.wav",
				"res://sound/RPG Sound Pack/NPC/beetle/bite-small3.wav",
			], -17.0, 1.08, 1.22)
		_:
			pass


func _play_sfx_variant(paths: Array, volume_db: float, pitch_min: float, pitch_max: float) -> void:
	if paths.is_empty():
		return
	_play_sfx(str(paths[randi() % paths.size()]), volume_db, randf_range(pitch_min, pitch_max))


func _show_tutorial(key: String) -> void:
	var entry: Array = TUTORIALS.get(key, [])
	if entry.size() < 2:
		return
	hud.show_tutorial(key, str(entry[0]), str(entry[1]))


func _room_name(room_id: int) -> String:
	var room: RoomState = GameState.graph.get_room(room_id) if GameState.graph != null else null
	return "that room" if room == null else room.display_name()


## Bottom-left console line for a hovered placed monster. Reload is the current
## attack interval, Value is the roster gold value, and Item is the equipped
## item's display name (or "none"). Live stats include equipped-item boosts. In
## RAID the HP cell reads current/max so the fight's damage is visible; BUILD is
## always full HP, so it keeps the shorter single number.
func _monster_hover_text(monster: MonsterState) -> String:
	var reload: String = String.num(monster.attack_interval_s, 1).trim_suffix(".0")
	var item_name: String = "none"
	if not monster.item_id.is_empty():
		var item_def: ItemDef = DataDB.get_item_def(monster.item_id)
		item_name = item_def.display_name if item_def != null else monster.item_id
	var hp: String = String.num(float(monster.max_hp), 1).trim_suffix(".0")
	if GameState.phase == GameState.Phase.RAID:
		hp = "%d/%d" % [monster.hp, monster.max_hp]
	return "%s: ATK %s HP %s Reload %ss Value %sg Item: %s" % [
		monster.display_name,
		String.num(float(monster.attack), 1).trim_suffix(".0"),
		hp,
		reload,
		monster.cost,
		item_name,
	]


## Console line for a hovered hero during a raid: live ATK/HP plus the movement
## and stealth stats that decide how it walks the board. Armor, pierce, and
## ranged only appear when the archetype actually has them, so common heroes
## keep a short line.
func _hero_hover_text(hero: HeroState) -> String:
	var text: String = "%s L%d: ATK %d HP %d/%d Reload %ss Speed %s Detect %d%%" % [
		hero.display_name,
		hero.level,
		hero.attack,
		hero.hp,
		hero.max_hp,
		String.num(hero.attack_interval_s, 1).trim_suffix(".0"),
		String.num(hero.speed_tiles, 1).trim_suffix(".0"),
		roundi(hero.detect * 100.0),
	]
	if hero.armor > 0:
		text += " Armor %d%%" % hero.armor
	if hero.pierce:
		text += " Pierce"
	if hero.ranged:
		text += " Ranged"
	return text


## Picks the one body under the pointer that owns the console line. `monster_hint`
## keeps BUILD hover alive while the pointer sits on the forged SELL button above
## a token; RAID has no forged buttons, so it is null there. A hero and a settled
## defender can overlap (heroes stand at the room centre, guards just below), so
## the closer anchor wins.
func _resolve_hover_stat_text(mouse: Vector2, monster_hint: MonsterState) -> String:
	var stat_monster: MonsterState = monster_hint
	if stat_monster == null:
		stat_monster = unit_view.monster_at_position(mouse)
	var stat_hero: HeroState = raid_view.hero_at_position(mouse)
	if stat_monster != null and stat_hero != null:
		var hero_distance: float = (
			raid_view.hero_world_position(stat_hero).distance_to(mouse)
		)
		var monster_distance: float = unit_view.monster_position(
			stat_monster.instance_id
		).distance_to(mouse)
		if hero_distance < monster_distance:
			stat_monster = null
		else:
			stat_hero = null
	if stat_hero != null:
		return _hero_hover_text(stat_hero)
	if stat_monster != null:
		return _monster_hover_text(stat_monster)
	return ""


## RAID-only per-frame refresh so the hovered body's line stays live: damage and
## heals land without mouse motion, and the following camera pans the board under
## a still pointer. An explicit point lets headless checks drive the same path.
func _refresh_raid_hover_status(point: Vector2 = Vector2.INF) -> void:
	if hud == null or GameState.phase != GameState.Phase.RAID:
		return
	var mouse: Vector2 = get_global_mouse_position() if point == Vector2.INF else point
	hud.set_hover_status(_resolve_hover_stat_text(mouse, null))


func _summary_text(summary: Dictionary) -> String:
	var theft: int = int(summary.get("theft", 0))
	var bounty: int = int(summary.get("bounty", 0))
	var escaped: int = int(summary.get("escaped", 0))
	var downed: int = int(summary.get("downed", 0))
	var monsters_downed: int = int(summary.get("monsters_downed", 0))
	var eggs_destroyed: int = int(summary.get("eggs_destroyed", 0))
	var parts := PackedStringArray()
	if downed > 0:
		var kill_text: String = "%d %s downed" % [
			downed, _plural(downed, "hero", "heroes")
		]
		if bounty > 0:
			kill_text += " (+%dg)" % bounty
		parts.append(kill_text)
	if escaped > 0:
		parts.append("%d %s looted %dg" % [
			escaped, _plural(escaped, "hero", "heroes"), theft
		])
	if parts.is_empty():
		parts.append("no hero reached the hoard")
	var text: String = "Raid over — %s." % ", ".join(parts)
	if monsters_downed > 0:
		text += " %d %s down." % [
			monsters_downed, _plural(monsters_downed, "guard", "guards")
		]
	if eggs_destroyed > 0:
		text += " %d %s smashed." % [
			eggs_destroyed, _plural(eggs_destroyed, "egg", "eggs")
		]
	var trap_damage: int = int(summary.get("trap_damage", 0))
	if trap_damage > 0:
		text += " Traps dealt %d." % trap_damage
	var picks: int = int(summary.get("lock_picks", 0))
	var keys: int = int(summary.get("keys_fetched", 0))
	if picks > 0 or keys > 0:
		var opened := PackedStringArray()
		if picks > 0:
			opened.append("%d %s" % [picks, _plural(picks, "pick", "picks")])
		if keys > 0:
			opened.append("%d %s" % [keys, _plural(keys, "key run", "key runs")])
		text += " Lock opened (%s)." % ", ".join(opened)
	return text


## Run-over or victory line. The reason lives in GameState so the HUD and the
## tests read the same rule that ended the run; both outcomes pay Souls.
func _run_over_text(summary: Dictionary) -> String:
	var escaped: int = int(summary.get("escaped", 0))
	var spawned: int = int(summary.get("spawned", 0))
	var award: int = GameState.last_souls_award
	if GameState.end_reason == "win":
		return (
			"VICTORY — the level-20 boss is down! +%d Souls. "
			+ "ENDLESS MODE continues; NEW RUN or R restarts."
		) % award
	if GameState.end_reason == "hoard_empty":
		return "Game over — the hoard is empty. +%d Souls. Click NEW RUN or press R." % award
	if GameState.end_reason == "breach":
		return "Game over — %d of %d heroes breached. +%d Souls. Click NEW RUN or press R." % [
			escaped, spawned, award
		]
	return "Game over. +%d Souls. Click NEW RUN or press R." % award


func _plural(count: int, singular: String, plural: String) -> String:
	return singular if count == 1 else plural


## Compact party line for the status strip: "3× peasant" / "dwarf + peasant".
func _party_text(heroes: Array[HeroState]) -> String:
	var order: Array[String] = []
	var counts: Dictionary = {}
	for hero in heroes:
		var hero_name: String = hero.display_name.to_lower()
		if not counts.has(hero_name):
			order.append(hero_name)
			counts[hero_name] = 0
		counts[hero_name] = int(counts[hero_name]) + 1
	var parts := PackedStringArray()
	for hero_name in order:
		var count: int = int(counts[hero_name])
		parts.append(hero_name if count == 1 else "%d× %s" % [count, hero_name])
	return " + ".join(parts) if not parts.is_empty() else "no heroes"


func _on_hoard_changed(gold: int) -> void:
	if (
		GameState.run != null
		and GameState.phase == GameState.Phase.BUILD
		and gold > 0
		and gold <= HUD.HOARD_DANGER_GOLD
	):
		_show_tutorial("low_hoard")
	_refresh()


## The first paid BUILD purchase teaches the one Hoard/health pool while the
## player is actually spending it. The HUD's one-shot key makes later purchases
## silent; a purchase that drops straight into the danger band is left to
## `_on_hoard_changed`, so the same card never queues twice.
func _on_purchase_made(_kind: String, _room_id: int, _cost: int) -> void:
	if GameState.run == null or GameState.phase != GameState.Phase.BUILD:
		return
	if GameState.run.gold <= HUD.HOARD_DANGER_GOLD:
		return
	_show_tutorial("first_purchase")


func _on_room_changed(_room_id: int) -> void:
	_refresh()


func _on_phase_changed(from_phase: int, to_phase: int) -> void:
	# The RESULTS hand-off emits BUILD behind the black fade; keep the reveal
	# state alive there, but clear it on any normal BUILD/RUN_END transition.
	var preserving_reveal: bool = (
		to_phase == GameState.Phase.BUILD
		and _results_exiting
		and _board_restored
	)
	if not preserving_reveal and (
		to_phase == GameState.Phase.BUILD
		or to_phase == GameState.Phase.RAID
		or to_phase == GameState.Phase.RUN_END
	):
		_reset_results_exit()
		_clear_ult_presentation()
	if to_phase != GameState.Phase.BUILD:
		clear_pending_move()
		clear_placed_monster_selection()
		unit_view.clear_sell_target()
	# The hover console only speaks for BUILD and RAID bodies; leaving either
	# phase drops the override so RESULTS/RUN_END read their own messages.
	if to_phase != GameState.Phase.BUILD and to_phase != GameState.Phase.RAID:
		hud.set_hover_status("")
	if from_phase == GameState.Phase.RAID and to_phase != GameState.Phase.RAID:
		_remember_raid_music_position()
	if to_phase == GameState.Phase.BUILD or to_phase == GameState.Phase.RUN_END:
		_play_store_music()
	_refresh()


func _on_corridor_bought(
	room_a: int, room_b: int, unlocked_room: int, cost: int
) -> void:
	var link: String = "%s–%s" % [_room_name(room_a), _room_name(room_b)]
	if unlocked_room >= 0:
		_set_status("Corridor %s — %dg (%s open)." % [
			link, cost, _room_name(unlocked_room)
		])
		# Presentation only: the newly opened room gets a bright wipe. The room
		# was already unlocked by BuildSystem before this bus event fired.
		if vfx_layer != null and GameState.graph != null:
			vfx_layer.spawn_room_reveal(GameState.graph.room_rect_px(unlocked_room))
	else:
		_set_status("Corridor %s — %dg shortcut." % [link, cost])
	_refresh()


func _on_lock_placed(
	room_a: int, room_b: int, key_room_id: int, cost: int
) -> void:
	pending_lock_edge = DungeonGraph.INVALID_EDGE
	overlay.armed_lock_edge = DungeonGraph.INVALID_EDGE
	_set_status("Lock + key — %s–%s sealed (%dg). Key waits in %s." % [
		_room_name(room_a), _room_name(room_b), cost, _room_name(key_room_id)
	])
	_refresh()


func _on_raid_ended(summary: Dictionary) -> void:
	if GameState.phase == GameState.Phase.RUN_END:
		_reset_results_exit()
		_set_status(_run_over_text(summary))
		_refresh()
		# Presentation only: roll the Souls plate and flip the award card. The
		# award is already banked; these only animate HUD widgets.
		var award: int = GameState.last_souls_award
		var won: bool = GameState.end_reason == "win"
		if award > 0:
			hud.roll_souls(GameState.run.souls - award, GameState.run.souls)
		# Even a zero payout gets a confirmation card: an L1 loss still reports
		# its outcome without making the Souls row look stale or skipped.
		hud.show_souls_award(award, won)
		if won:
			hud.pulse_victory()
			if vfx_layer != null and GameState.graph != null:
				vfx_layer.spawn_victory_burst(
					GameState.graph.room_center_px(DungeonGraph.HOARD_ID)
				)
		return
	_set_status(_summary_text(summary))
	# Presentation only: count the final summary in, then slam the next-level
	# banner before the fade. Both are read-only mirrors of already-settled data.
	if hud != null:
		hud.show_results(summary)
		var next_level: int = (
			GameState.run.level + 1
			if GameState.run.endless else mini(GameState.run.level + 1, DungeonRun.MAX_LEVEL)
		)
		hud.show_level_banner(next_level)
	_begin_results_exit()
	_refresh()


func _on_hero_downed(hero_id: int, room_id: int) -> void:
	# Death puff + coin spray are decorative; bounty and theft were already
	# settled by their own signals. spawn_death_puff adds the coins for heroes.
	if randi()%2==1: _play_sfx_variant([
		"res://sound/michelbaradari-human/player/deathh.wav",
		"res://sound/michelbaradari-human/player/die1.wav",
		"res://sound/michelbaradari-human/player/die2.wav",
	], -12.0, 0.94, 1.04)
	if vfx_layer != null:
		vfx_layer.spawn_death_puff(_hero_world_position(hero_id, room_id), "hero")
	_set_status("Hero down - %s." % _room_name(room_id))


func _on_unit_downed(unit_id: int, room_id: int) -> void:
	if vfx_layer != null:
		vfx_layer.spawn_death_puff(
			_defender_world_position(unit_id, room_id, "monster"), "monster"
		)
	_set_status("Monster down — %s." % _room_name(room_id))


func _on_egg_destroyed(egg_id: int, room_id: int) -> void:
	if vfx_layer != null and GameState.graph != null:
		vfx_layer.spawn_egg_shatter(GameState.graph.room_center_px(room_id))
		vfx_layer.spawn_no_hatch_flash(GameState.graph.room_rect_px(room_id))
	_set_status("Egg smashed — %s. No hatch." % _room_name(room_id))


## One landed hero attack = one archetype-styled flourish, from the hero token
## toward the defender it hit. The signal is a VFX-only fact; no sim reads it.
func _on_hero_attacked(
	hero_id: int, room_id: int, def_id: String, is_boss: bool
) -> void:
	_play_attack_sfx_for(def_id)
	if vfx_layer == null:
		return
	var from: Vector2 = _hero_world_position(hero_id, room_id)
	var to: Vector2 = _hero_target_position(hero_id, room_id)
	vfx_layer.spawn_attack_arc(from, to, def_id, is_boss)


func _on_unit_attacked(_unit_id: int, _room_id: int, def_id: String) -> void:
	_play_attack_sfx_for(def_id)


## A ranged attacker's shot: one projectile from the attacker token to the
## defender/hero token it hit. The sim already applied the damage; this is pure
## feedback and never changes range, cooldowns, or targeting.
func _on_ranged_attacked(
	attacker_kind: String,
	attacker_id: int,
	room_id: int,
	target_kind: String,
	target_id: int,
	style_id: String
) -> void:
	if vfx_layer == null:
		return
	var from: Vector2
	if attacker_kind == "hero":
		from = _hero_world_position(attacker_id, room_id)
	else:
		from = _defender_world_position(attacker_id, room_id, "monster")
	var to: Vector2
	if target_kind == "hero":
		to = _hero_world_position(target_id, room_id)
	else:
		to = _defender_world_position(target_id, room_id, target_kind)
	vfx_layer.spawn_ranged_shot(from, to, style_id)


## Defender anchor for a hero's current target, falling back to the room centre.
## Uses UnitView's token layout so the arc lands on the body the reticle brackets.
func _hero_target_position(hero_id: int, room_id: int) -> Vector2:
	if GameState.raid != null and unit_view != null:
		for hero in GameState.raid.heroes:
			if hero != null and hero.id == hero_id:
				return unit_view.hero_target_position(hero, room_id)
	if GameState.graph != null:
		return GameState.graph.room_center_px(room_id)
	return Vector2.ZERO


func _defender_world_position(unit_id: int, room_id: int, kind: String) -> Vector2:
	if unit_view != null:
		return unit_view.defender_world_position(unit_id, kind, room_id)
	if GameState.graph != null:
		return GameState.graph.room_center_px(room_id)
	return Vector2.ZERO


func _on_ultimate_ready(room_id: int) -> void:
	# Snapshot the charging monster's style and ATK now, so a down between charge
	# and resolution cannot change the effect's look or particle count. The ULT
	# monster is the room's highest-ATK carrier, so its style matches the colour
	# and its ATK sizes the burst; the room fallback covers headless oddities.
	# Purely presentational.
	var monster: MonsterState = null
	if GameState.raid != null and GameState.raid.ultimate != null:
		var info: Dictionary = GameState.raid.ultimate.room_info(room_id)
		monster = info.get("monster", null) as MonsterState
	if monster != null:
		_ult_style_by_room[room_id] = UltimateFx.style_id_for_monster(monster)
		_ult_attack_by_room[room_id] = monster.attack
	else:
		_ult_style_by_room[room_id] = (
			UltimateFx.style_id_for_room(GameState.graph.get_room(room_id))
			if GameState.graph != null else UltimateFx.DEFAULT_STYLE_ID
		)
		_ult_attack_by_room[room_id] = 0
	var ult_kind: String = "WEAK ULT ready" if (
		GameState.raid != null
		and GameState.raid.ultimate != null
		and not GameState.raid.ultimate.uses_circle(room_id)
	) else "ULT ready"
	if (
		GameState.raid != null
		and GameState.raid.ultimate != null
		and GameState.raid.ultimate.has_pending_assist()
	):
		ult_kind = (
			"PRACTICE WEAK ULT ready"
			if not GameState.raid.ultimate.uses_circle(room_id)
			else "PRACTICE ULT ready"
		)
	_set_status("%s — %s!" % [ult_kind, _room_name(room_id)])
	_show_tutorial("ultimate_window")


## World-space x of the monster that owns `room_id`'s ultimate, so the circle and
## verdict stamps line up with the ring and bar hung over that token. The carrier
## reference survives a downed monster, and a missing graph falls back to NaN (the
## VfxLayer keeps the plain viewport anchor). Presentation-only.
func _ult_carrier_x(room_id: int) -> float:
	if GameState.raid != null and GameState.raid.ultimate != null:
		var info: Dictionary = GameState.raid.ultimate.room_info(room_id)
		var monster: MonsterState = info.get("monster", null) as MonsterState
		if monster != null and unit_view != null:
			var token: Vector2 = unit_view.defender_position(monster.instance_id, "monster")
			if token != Vector2.ZERO:
				return token.x
	if GameState.graph != null:
		return GameState.graph.room_center_px(room_id).x
	return NAN


func _on_ultimate_circle_resolved(
	room_id: int, circle_band: String, _circle_multiplier: float
) -> void:
	if raid_view != null:
		raid_view.queue_redraw()
	# The first tap is a result in its own right: stamp the circle multiplier over
	# the carrier token so it stays readable while the bar preview starts. The
	# later bar verdict is a separate stamp and never replaces it.
	if vfx_layer != null:
		vfx_layer.spawn_circle_result(circle_band, _ult_carrier_x(room_id))
	if circle_band == RhythmUltimate.CIRCLE_LATE:
		_set_status("Too late on the circle — x1. Watch the bar.")
	else:
		_set_status("%s circle — now watch the bar." % RhythmUltimate.circle_label(circle_band))


func _on_ultimate_resolved(room_id: int, band: String, damage: int) -> void:
	# The verdict stamp lands on the same carrier anchor after the ring and bar,
	# so any hint that waited through the ULT can resume on its normal gap.
	if hud != null:
		hud.set_tutorials_paused(false)
	var circle_mult: float = 1.0
	if GameState.raid != null:
		circle_mult = float(GameState.raid.last_ultimate.get("circle_mult", 1.0))
	_play_ult_impact_sfx(band)
	if vfx_layer != null and GameState.graph != null:
		vfx_layer.spawn_verdict(band, circle_mult, _ult_carrier_x(room_id))
		var center: Vector2 = GameState.graph.room_center_px(room_id)
		var style_id: String = str(
			_ult_style_by_room.get(room_id, UltimateFx.DEFAULT_STYLE_ID)
		)
		var attack: int = int(_ult_attack_by_room.get(room_id, 0))
		vfx_layer.spawn_ultimate(center, style_id, band, attack)
	_ult_style_by_room.erase(room_id)
	_ult_attack_by_room.erase(room_id)
	_ult_freeze_frames = UltimateFx.freeze_frames(band)
	var room_name: String = _room_name(room_id)
	var verdict: String = UltimateFx.verdict_text(band, circle_mult)
	var status: String
	if band == RhythmUltimate.BAND_MISS:
		status = "ULT lapsed in %s." % room_name
	else:
		status = "%s — %s, %d dmg." % [verdict, room_name, damage]
	if (
		GameState.raid != null
		and bool(GameState.raid.last_ultimate.get("rearmed", false))
	):
		status += " Spellbook: ULT ready again."
	_set_status(status)


func _on_lock_blocked(hero_id: int, _room_id: int) -> void:
	var hero_name: String = _hero_name(hero_id)
	if GameState.graph != null and GameState.graph.lock_open:
		return
	_set_status("%s hits the locked door — backtracking for the key." % hero_name)
	_show_tutorial("wizard_key")
	raid_view.queue_redraw()


func _on_lock_picked(hero_id: int, _room_id: int) -> void:
	_set_status("%s picks the lock — the door is open!" % _hero_name(hero_id))
	raid_view.queue_redraw()


func _on_key_retrieved(hero_id: int, _room_id: int) -> void:
	_set_status("%s grabs the key — the door is open!" % _hero_name(hero_id))
	raid_view.queue_redraw()


func _on_trap_activated(room_id: int, trap_id: String) -> void:
	_set_status("%s fires — %s." % [_trap_name(trap_id), _room_name(room_id)])
	_play_trap_sfx(trap_id)
	if vfx_layer != null and GameState.graph != null:
		var hero_id: int = -1
		if GameState.raid != null and GameState.raid.traps != null:
			hero_id = int(GameState.raid.traps.last_event.get("hero_id", -1))
		var roll_dir: Vector2 = _trap_roll_dir(room_id, hero_id)
		vfx_layer.spawn_trap_effect(GameState.graph.room_center_px(room_id), trap_id, roll_dir)
	unit_view.queue_redraw()
	raid_view.queue_redraw()


func _on_trap_triggered(
	room_id: int, trap_id: String, hero_id: int, damage: int
) -> void:
	_set_status("%s hits %s for %d dmg — %s." % [
		_trap_name(trap_id), _hero_name(hero_id), damage, _room_name(room_id)
	])
	raid_view.queue_redraw()


func _on_trap_revealed(room_id: int, trap_id: String, hero_id: int) -> void:
	_set_status("%s spots a %s in %s — avoided." % [
		_hero_name(hero_id), _trap_name(trap_id), _room_name(room_id)
	])
	_show_tutorial("trap_detect")
	if vfx_layer != null:
		vfx_layer.spawn_trap_revealed(unit_view.trap_world_position(room_id))
	overlay.queue_redraw()
	unit_view.queue_redraw()
	raid_view.queue_redraw()


func _on_unit_damaged(_unit_id: int, room_id: int, damage: int, source: String) -> void:
	if vfx_layer == null or GameState.graph == null:
		return
	vfx_layer.spawn_damage(GameState.graph.room_center_px(room_id), damage, source)


func _on_hero_damaged(hero_id: int, room_id: int, damage: int, source: String) -> void:
	if vfx_layer == null:
		return
	vfx_layer.spawn_damage(_hero_world_position(hero_id, room_id), damage, source)


## A cleric's flat heal is already applied by the sim; this only shows a green
## +N over the ally that actually gained HP (not over an overhealed ally).
func _on_hero_healed(hero_id: int, room_id: int, amount: int) -> void:
	if vfx_layer == null:
		return
	vfx_layer.spawn_regen(_hero_world_position(hero_id, room_id), amount)


func _on_bounty_paid(amount: int, room_id: int, hero_id: int) -> void:
	hud.pulse_hoard(true)
	if vfx_layer == null:
		return
	vfx_layer.spawn_coin(
		_hero_world_position(hero_id, room_id),
		amount,
		true,
		Callable(hud, "hoard_screen_position")
	)


func _on_theft_taken(amount: int, room_id: int, hero_id: int) -> void:
	hud.pulse_hoard(false)
	_play_sfx_variant([
		"res://rpg_sound_pack/RPG Sound Pack/inventory/coin.wav",
		"res://rpg_sound_pack/RPG Sound Pack/inventory/coin2.wav",
		"res://rpg_sound_pack/RPG Sound Pack/inventory/coin3.wav",
	], -10.0, 0.96, 1.08)
	if vfx_layer == null:
		return
	var anchor: Vector2 = _hero_world_position(hero_id, room_id)
	vfx_layer.spawn_loot_afterimage(anchor)
	vfx_layer.spawn_coin(
		anchor,
		amount,
		false,
		Callable(hud, "hoard_screen_position")
	)


## Entrance portal per spawned hero. The wave is already armed by GameState, so
## this only hands drawn anchors to the presentation layer.
func _on_wave_spawned(_count: int) -> void:
	_start_raid_music()
	if vfx_layer == null or GameState.raid == null:
		return
	if GameState.phase != GameState.Phase.RAID:
		return
	for hero in GameState.raid.heroes:
		if hero == null:
			continue
		vfx_layer.spawn_entrance_portal(_hero_world_position(hero.id, hero.room_id))


## Passive regen is already applied by the sim; this only shows a green +N.
func _on_monster_regenerated(unit_id: int, room_id: int, amount: int) -> void:
	if vfx_layer == null:
		return
	vfx_layer.spawn_regen(_defender_world_position(unit_id, room_id, "monster"), amount)


## Shaman heals are already applied by the sim; like regen, this only shows a
## green +N on the healed monster.
func _on_monster_healed(unit_id: int, room_id: int, amount: int) -> void:
	if vfx_layer == null:
		return
	vfx_layer.spawn_regen(_defender_world_position(unit_id, room_id, "monster"), amount)


## Every monster is already back at full HP when this fires. One green sweep per
## restored token row is pure feedback for the RESULTS -> BUILD hand-off.
func _on_monsters_restored(room_ids: Array) -> void:
	if vfx_layer == null or GameState.graph == null:
		return
	for room_id in room_ids:
		var anchor: Vector2 = (
			GameState.graph.room_center_px(int(room_id))
			+ Vector2(0.0, UnitView.TOKEN_OFFSET_Y)
		)
		vfx_layer.spawn_restore_sweep(anchor)
	if unit_view != null:
		unit_view.queue_redraw()


## Delegates to RaidView's authoritative token anchor so VFX origins match the
## drawn hero, including its stagger offset. The room centre is the fallback once
## the raid has cleared. The VFX layer shares the Dungeon Node2D's coordinate space.
func _hero_world_position(hero_id: int, room_id: int) -> Vector2:
	if raid_view != null:
		return raid_view.hero_world_position_for_id(hero_id, room_id)
	if GameState.graph != null:
		return GameState.graph.room_center_px(room_id)
	return Vector2.ZERO


## Picks a corridor direction for the boulder flourish. Uses the triggering
## hero's entry side (hero position relative to room centre, snapped to a
## cardinal corridor edge) so the roll matches how the hero entered; falls back
## to an adjacent unlocked neighbor. Presentation only.
func _trap_roll_dir(room_id: int, hero_id: int = -1) -> Vector2:
	if GameState.graph == null:
		return Vector2.RIGHT
	var origin: Vector2 = GameState.graph.room_center_px(room_id)
	if hero_id >= 0:
		var hero_pos: Vector2 = _hero_world_position(hero_id, room_id)
		var delta: Vector2 = hero_pos - origin
		if delta.length_squared() > 16.0:
			# Snap to cardinal so the boulder rolls cleanly into a corridor edge.
			if absf(delta.x) >= absf(delta.y):
				return Vector2(signf(delta.x), 0.0)
			return Vector2(0.0, signf(delta.y))
	var best: Vector2 = Vector2.ZERO
	var best_id: int = 999999
	for neighbor_id in GameState.graph.neighbors(room_id):
		var room: RoomState = GameState.graph.get_room(neighbor_id)
		if room == null or not room.unlocked:
			continue
		var delta_n: Vector2 = GameState.graph.room_center_px(neighbor_id) - origin
		if delta_n.length_squared() <= 0.001:
			continue
		var candidate: Vector2 = delta_n.normalized()
		# Prefer a horizontal corridor so the fall-then-roll reads clearly.
		var horizontal: bool = absf(candidate.x) >= absf(candidate.y)
		var best_horizontal: bool = absf(best.x) >= absf(best.y)
		if best == Vector2.ZERO or (horizontal and not best_horizontal) or (horizontal == best_horizontal and neighbor_id < best_id):
			best_id = neighbor_id
			best = candidate
	if best != Vector2.ZERO:
		return best
	return Vector2.RIGHT


func _trap_name(trap_id: String) -> String:
	var def: TrapDef = DataDB.get_trap_def(trap_id)
	return trap_id.capitalize() if def == null else def.display_name


func _hero_name(hero_id: int) -> String:
	if GameState.raid == null:
		return "a hero"
	for hero in GameState.raid.heroes:
		if hero.id == hero_id:
			return hero.display_name
	return "a hero"
