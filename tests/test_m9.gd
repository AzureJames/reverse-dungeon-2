extends SceneTree

## Headless M9 acceptance check: the opt-in combat module framework loads its
## data without touching base tables, defaults to off, honours config/per-run
## flags, and the armor_pierce hook reduces chip damage while pierce ignores it.
## Run: godot --headless --path . --script res://tests/test_m9.gd

const CombatModulesScript = preload("res://scripts/systems/combat_modules.gd")
const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_module_data()
	_test_config_and_per_run_flags()
	_test_damage_hook()
	_test_raid_attachment_and_chip_damage()
	if _failures == 0:
		print("M9 logic checks passed (opt-in module framework + armor_pierce).")
		quit(0)
	else:
		push_error("M9 logic checks failed: %d" % _failures)
		quit(1)


func _test_module_data() -> void:
	var db = root.get_node_or_null("DataDB")
	_check(db != null, "DataDB autoload exists")
	if db == null:
		return
	for message in db.get_errors():
		print("DataDB error: %s" % message)
	_check(not db.has_errors(), "the armor_pierce module data validates")
	var data: Dictionary = db.get_combat_module("armor_pierce")
	_check(not data.is_empty(), "armor_pierce data is available to the framework")
	_check(str(data.get("id", "")) == "armor_pierce", "module id matches its file")
	_check(str(data.get("hook", "")) == "damage_calc", "armor_pierce uses one sim hook")
	var armor: Dictionary = data.get("armor", {})
	var monsters: Dictionary = armor.get("monsters", {})
	_check(int(monsters.get("golem", -1)) == 4, "golem armor uses the confirmed module row")
	_check(int(monsters.get("mimic", -1)) == 3, "mimic armor uses the confirmed module row")
	_check(int(monsters.get("zombie", -1)) == 0, "zombie armor is confirmed at zero")
	var heroes_armor: Dictionary = armor.get("heroes", {})
	_check(int(heroes_armor.get("h2", -1)) == 2, "fighter armor uses the confirmed module row")
	_check(int(heroes_armor.get("h4", -1)) == 2, "cleric armor uses the confirmed module row")
	var pierce_map: Dictionary = data.get("pierce", {})
	var hero_pierce: Dictionary = pierce_map.get("heroes", {})
	var monster_pierce: Dictionary = pierce_map.get("monsters", {})
	var trap_pierce: Dictionary = pierce_map.get("traps", {})
	_check(bool(hero_pierce.get("h3", false)), "wizard keeps pierce")
	_check(bool(monster_pierce.get("golem", false)), "golem keeps pierce")
	_check(bool(trap_pierce.get("skullsplitter", false)), "skullsplitter keeps pierce")
	_check(db.get_combat_module("status_engine").is_empty(), "unshipped modules have no data")
	var golem_def = db.get_monster_def("golem")
	_check(golem_def != null and golem_def.max_hp == 200, "base golem statline is unchanged")
	_check(golem_def != null and golem_def.attack == 11, "base golem attack is unchanged")
	_check(golem_def.get("armor") == null, "module data never rewrites the base monster def")


func _test_config_and_per_run_flags() -> void:
	var off = CombatModulesScript.new({}, false)
	_check(not off.is_enabled("armor_pierce"), "every module is off by default")

	ProjectSettings.set_setting("combat/modules/armor_pierce", true)
	var sectioned = CombatModulesScript.new()
	_check(sectioned.is_enabled("armor_pierce"), "the ProjectSettings section alias also works")
	ProjectSettings.set_setting("combat/modules/armor_pierce", false)

	ProjectSettings.set_setting("combat.modules.armor_pierce", true)
	var dotted = CombatModulesScript.new()
	_check(dotted.is_enabled("armor_pierce"), "combat.modules.<id> enables a module")
	ProjectSettings.set_setting("combat.modules.armor_pierce", false)

	var forced_off = CombatModulesScript.new({"armor_pierce": false}, false)
	_check(not forced_off.is_enabled("armor_pierce"), "explicit per-run false wins")

	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		return
	state.new_run(12345, {"armor_pierce": true})
	_check(
		state.is_combat_module_enabled("armor_pierce"),
		"new_run accepts per-run module flags"
	)
	_check(
		state.raid == null,
		"module flags are set before any raid starts"
	)
	state.new_run(12345)
	_check(
		not state.is_combat_module_enabled("armor_pierce"),
		"a new run re-reads the default-off config"
	)
	_check(state.set_combat_module("armor_pierce", true), "a run can toggle a module")
	_check(state.is_combat_module_enabled("armor_pierce"), "the toggle is visible on the run")
	_check(not state.set_combat_module("unknown", true), "unknown module ids are refused")
	_check(state.set_combat_module("armor_pierce", false), "a run can turn the module back off")


func _test_damage_hook() -> void:
	var enabled = CombatModulesScript.new({"armor_pierce": true}, false)
	var armored = HeroStateScript.peasant(1)
	armored.armor = 4
	_check(enabled.damage_calc(2, null, armored) == 1, "chip damage floors at 1")
	_check(enabled.damage_calc(10, null, armored) == 6, "flat armor reduces a bigger hit")
	_check(enabled.damage_calc(0, null, armored) == 0, "a zero hit stays zero")
	var piercing = HeroStateScript.archetype("h3", 1)
	piercing.pierce = true
	_check(enabled.damage_calc(10, piercing, armored) == 10, "pierce ignores armor entirely")
	var off = CombatModulesScript.new({}, false)
	_check(off.damage_calc(10, piercing, armored) == 10, "the hook is inert while disabled")


func _test_raid_attachment_and_chip_damage() -> void:
	var db = root.get_node_or_null("DataDB")
	if db == null:
		return
	var base := _make_raid(false, db)
	_check(base["golem"].armor == 0, "a disabled module does not attach armor")
	_check(base["hero"].pierce == false, "a disabled module does not attach pierce")
	for _index in 3:
		_forced_attack(base["sim"], base["hero"])
	_check(base["golem"].hp == base["golem"].max_hp - 6, "base peasants deal full damage")

	var armored := _make_raid(true, db)
	_check(armored["sim"].modules.is_enabled("armor_pierce"), "the raid owns the run flags")
	_check(armored["golem"].armor == 4, "module armor attaches to the golem instance")
	for _index in 3:
		_forced_attack(armored["sim"], armored["hero"])
	_check(armored["golem"].hp == armored["golem"].max_hp - 3, "armor leaves only chip damage")
	armored["sim"].modules.set_enabled("armor_pierce", false)
	var cleared_heroes: Array[HeroState] = [armored["hero"]]
	armored["sim"].modules.attach_to_raid(armored["graph"], cleared_heroes)
	_check(armored["golem"].armor == 0, "toggling a module off clears stale fields")

	var fighter := _make_raid(true, db, "h2")
	_check(fighter["hero"].armor == 2, "confirmed fighter armor attaches to the hero instance")
	_check(
		fighter["sim"].modules.damage_calc(8, null, fighter["hero"]) == 6,
		"hero armor reduces incoming monster damage"
	)
	var cleric := _make_raid(true, db, "h4")
	_check(cleric["hero"].armor == 2, "confirmed cleric armor attaches to the hero instance")

	var pierce := _make_raid(true, db, "h3")
	_check(pierce["hero"].pierce, "module pierce attaches to the wizard instance")
	for _index in 2:
		_forced_attack(pierce["sim"], pierce["hero"])
	_check(
		pierce["golem"].hp == pierce["golem"].max_hp - 20,
		"pierce bypasses the golem's armor"
	)


func _make_raid(enabled: bool, db, hero_id: String = "h1") -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(1, 1000)
	var build = BuildSystemScript.new(
		graph, run, db.get_costs(), db.get_monster_defs(), db.get_trap_defs()
	)
	_check(build.place_monster(1, "golem"), "the armor test fields a golem in room 1")
	var golem = graph.get_room(1).monsters[0]
	golem.attack = 0
	var hero = HeroStateScript.archetype(hero_id, 1)
	var heroes: Array[HeroState] = [hero]
	var flags: Dictionary = {"armor_pierce": enabled}
	var sim = RaidSimScript.new(
		graph, run, LootSystemScript.new(7, 10), heroes, flags,
		db.get_combat_module("armor_pierce")
	)
	_check(sim.start(), "the armor test raid starts")
	# Pin the hero in the monster room and call the hero-attack branch directly;
	# movement and monster retaliation are outside this hook's acceptance case.
	hero.room_id = 1
	hero.position_px = graph.room_center_px(1)
	hero.state = HeroStateScript.State.FIGHT
	hero.target_unit_id = golem.instance_id
	return {"sim": sim, "golem": golem, "hero": hero, "graph": graph, "run": run}


func _forced_attack(sim, hero) -> void:
	hero.attack_cooldown_ticks = 0
	sim._fight(hero)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("M9 check failed: %s" % message)
