extends TestBase

## Silent Maw acceptance check: the masterwork buys, places, and sells against
## its data price, cannot be revealed (even by a guaranteed-detect dwarf), bursts
## for a share of max HP, re-arms each raid, and is limited to two per dungeon
## as Â§9/Â§16.1 require.
## Run: godot --headless --path . --script res://tests/test_silent_maw.gd

const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const TrapSystemScript = preload("res://scripts/systems/trap_system.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")


func _half_refund(refund: int, base_price: int) -> bool:
	return (
		base_price > 0 and refund > 0
		and absf(float(refund) - float(base_price) * 0.5) < 1.0
	)


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(17)
	var state = boot.get("state")
	var data = boot.get("data")
	var dungeon: Node = boot.get("dungeon")
	var hud = boot.get("hud")
	if state == null or data == null or dungeon == null or hud == null:
		_finish()
		return
	dungeon.set_process(false)

	# --- Data and store row --------------------------------------------------
	var def: TrapDef = data.get_trap_def("silent_maw")
	_check(def != null, "the Silent Maw row loads")
	if def == null:
		_finish()
		return
	_check(def.undetectable, "the row carries the stealth+ flag")
	_check(def.damage_percent > 0.0, "the row carries a max-HP burst share")
	_check(def.tier == TrapDef.TIER_MASTERWORK, "it is a masterwork")
	var card: Button = hud.trap_buttons.get("silent_maw", null)
	_check(card != null, "the Traps tab carries a Silent Maw card")
	if card != null:
		card.pressed.emit()
		_check(hud._selected_trap_id == "silent_maw", "the card selects the trap for placement")

	# --- Purchase and cap ---------------------------------------------------
	state.run.earn(1200)
	var gold_before: int = state.run.gold
	var trap_price: int = data.get_trap_price("silent_maw")
	_check(state.build.place_trap(1, "silent_maw"), "Silent Maw can be bought and placed")
	_check(state.run.gold == gold_before - trap_price, "placement charges its data price once")
	var trap: TrapState = state.graph.get_room(1).trap
	_check(trap != null, "room 1 holds the placed trap")
	if trap == null:
		_finish()
		return
	_check(trap.def == def, "the placed trap uses the loaded row")
	_check(_half_refund(trap.sell_refund(), trap_price), "the refund is half its data price")
	_check(RoomValidatorScript.board_errors(state.graph).is_empty(), "one Silent Maw is a legal board")

	gold_before = state.run.gold
	var second_refusal: String = state.build.can_place_trap(6, "silent_maw")
	_check(second_refusal.is_empty(), "a second Silent Maw is allowed")
	_check(state.build.place_trap(6, "silent_maw"), "the second purchase succeeds")
	_check(state.run.gold == gold_before - trap_price, "the second placement charges its data price once")
	_check(state.graph.get_room(6).trap != null, "room 6 holds the second trap")
	_check(RoomValidatorScript.board_errors(state.graph).is_empty(), "two Silent Maws are a legal board")

	gold_before = state.run.gold
	var refusal: String = state.build.can_place_trap(5, "silent_maw")
	_check(not refusal.is_empty(), "a third Silent Maw is refused")
	_check(not state.build.place_trap(5, "silent_maw"), "the third purchase fails")
	_check(state.run.gold == gold_before, "the refused purchase spends nothing")
	_check(state.graph.get_room(5).trap == null, "the refused purchase leaves room 5 empty")
	var ordinary: String = state.build.can_place_trap(5, "spike_pit")
	_check(ordinary.is_empty(), "the cap does not block ordinary traps")

	# Force a third stealth+ trap past the purchase gate and check the board
	# invariant catches it too.
	state.graph.get_room(5).trap = TrapStateScript.new(def, 5)
	var errors: PackedStringArray = RoomValidatorScript.board_errors(state.graph)
	_check(not errors.is_empty(), "three stealth+ traps trip the board check")
	state.graph.get_room(5).trap = null

	# --- Raid behaviour ------------------------------------------------------
	var hero = HeroStateScript.archetype(HeroStateScript.DWARF, 1)
	hero.detect = 1.0
	hero.max_hp = 100
	hero.hp = hero.max_hp
	hero.room_id = 1
	var burst: int = roundi(float(hero.max_hp) * def.damage_percent)
	var traps = TrapSystemScript.new()
	traps.begin_raid(state.graph, 7)
	traps.on_hero_entered(hero)
	_check(not trap.revealed, "a guaranteed detect roll cannot reveal Silent Maw")
	_check(traps.traps_revealed_total == 0, "no reveal is counted for the party")
	_check(
		traps.trap_damage_total == burst,
		"the burst scales with max HP by the row's damage share"
	)
	_check(hero.hp == hero.max_hp - burst, "the hero's HP drops by the burst")
	_check(trap.trigger_count == 1, "the masterwork fired once")
	traps.on_hero_entered(hero)
	_check(traps.trap_damage_total == burst, "the cooldown blocks a second hit in the same raid")
	_check(hero.hp == hero.max_hp - burst, "the cooldown deals no extra damage")
	var hp_before_rearm: int = hero.hp
	traps.begin_raid(state.graph, 8)
	traps.on_hero_entered(hero)
	_check(traps.trap_damage_total == burst, "the trap re-arms with a fresh raid total")
	_check(
		hero.hp == maxi(0, hp_before_rearm - burst) and trap.trigger_count == 2,
		"the re-armed trap bursts again"
	)

	_finish("Silent Maw checks passed (buy/place, cap of two, undetectable max-HP burst, cooldown, raid reset).")

