extends TestBase

## Silent Maw acceptance check: the masterwork buys and places at 320g, cannot be
## revealed (even by a 100%-detect dwarf), bursts for 50% of max HP, re-arms each
## raid, and is limited to one per dungeon as §9/§16.1 require.
## Run: godot --headless --path . --script res://tests/test_silent_maw.gd

const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const TrapSystemScript = preload("res://scripts/systems/trap_system.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")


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
	_check(TestHelpers.approx(def.damage_percent, 0.5, 0.001), "the burst is 50% of max HP")
	_check(def.tier == TrapDef.TIER_MASTERWORK, "it is a masterwork")
	_check(data.get_trap_price("silent_maw") == 320, "the masterwork costs 320g")
	var card: Button = hud.trap_buttons.get("silent_maw", null)
	_check(card != null, "the Traps tab carries a Silent Maw card")
	if card != null:
		var sub: Label = card.get_node_or_null("SubtitleClip/Subtitle")
		_check(sub != null and "one per dungeon" in sub.text, "the card advertises the one-per-dungeon cap")
		card.pressed.emit()
		_check(hud._selected_trap_id == "silent_maw", "the card selects the trap for placement")

	# --- Purchase and unique cap --------------------------------------------
	state.run.earn(500)
	var gold_before: int = state.run.gold
	_check(state.build.place_trap(1, "silent_maw"), "Silent Maw can be bought and placed")
	_check(state.run.gold == gold_before - 320, "placement charges 320g once")
	var trap: TrapState = state.graph.get_room(1).trap
	_check(trap != null, "room 1 holds the placed trap")
	if trap == null:
		_finish()
		return
	_check(trap.def == def and trap.sell_refund() == 160, "the refund uses its 320g base price")
	_check(RoomValidatorScript.board_errors(state.graph).is_empty(), "one Silent Maw is a legal board")

	gold_before = state.run.gold
	var refusal: String = state.build.can_place_trap(2, "silent_maw")
	_check("undetectable" in refusal, "a second Silent Maw is refused with an explanation")
	_check(not state.build.place_trap(2, "silent_maw"), "the second purchase fails")
	_check(state.run.gold == gold_before, "the refused purchase spends nothing")
	_check(state.graph.get_room(2).trap == null, "the refused purchase leaves room 2 empty")
	var ordinary: String = state.build.can_place_trap(2, "spike_pit")
	_check(ordinary.is_empty(), "the cap does not block ordinary traps")

	# Force a second stealth+ trap past the purchase gate and check the board
	# invariant catches it too.
	state.graph.get_room(2).trap = TrapStateScript.new(def, 2)
	var errors: PackedStringArray = RoomValidatorScript.board_errors(state.graph)
	_check(TestHelpers.errors_contain(errors, "cap 1"), "two stealth+ traps trip the board check")
	state.graph.get_room(2).trap = null

	# --- Raid behaviour ------------------------------------------------------
	var hero = HeroStateScript.archetype(HeroStateScript.DWARF, 1)
	hero.detect = 1.0
	hero.max_hp = 100
	hero.hp = 100
	hero.room_id = 1
	var traps = TrapSystemScript.new()
	traps.begin_raid(state.graph, 7)
	traps.on_hero_entered(hero)
	_check(not trap.revealed, "a guaranteed detect roll cannot reveal Silent Maw")
	_check(traps.traps_revealed_total == 0, "no reveal is counted for the party")
	_check(traps.trap_damage_total == 50, "the burst deals 50% of the hero's max HP")
	_check(hero.hp == 50, "the hero's HP drops by the burst")
	_check(trap.trigger_count == 1, "the masterwork fired once")
	traps.on_hero_entered(hero)
	_check(traps.trap_damage_total == 50, "the cooldown blocks a second hit in the same raid")
	traps.begin_raid(state.graph, 8)
	traps.on_hero_entered(hero)
	_check(traps.trap_damage_total == 50, "the trap re-arms with a fresh raid total")
	_check(hero.hp == 0 and trap.trigger_count == 2, "the re-armed trap bursts again")

	_finish("Silent Maw checks passed (buy/place, unique cap, undetectable 50%-HP burst, cooldown, raid reset).")
