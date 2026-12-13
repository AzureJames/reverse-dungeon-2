extends SceneTree

## Headless M9 acceptance check: armor/pierce are base fields on heroes and
## monsters (percent reduction, pierce bypass, 1-damage floor), while the opt-in
## module framework only layers tuned overrides through the one damage hook.
## Run: godot --headless --path . --script res://tests/test_m9.gd

const CombatModulesScript = preload("res://scripts/systems/combat_modules.gd")
const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const TrapSystemScript = preload("res://scripts/systems/trap_system.gd")

## Big enough that a few percent of armor changes the rounded hit.
const TEST_ATTACK: int = 25
const TEST_HITS: int = 3

var _failures: int = 0


func _initialize() -> void:
	_test_module_data_and_base_fields()
	_test_config_and_per_run_flags()
	_test_damage_hook()
	_test_raid_attachment_and_chip_damage()
	_test_trap_pierce()
	if _failures == 0:
		print("M9 logic checks passed (base percent armor + opt-in overrides).")
		quit(0)
	else:
		push_error("M9 logic checks failed: %d" % _failures)
		quit(1)


func _test_module_data_and_base_fields() -> void:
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
	_check(data.has("armor") and data.has("pierce"), "the module keeps armor and pierce sections")
	var hero_armor: Dictionary = (data.get("armor", {}) as Dictionary).get("heroes", {})
	_check(int(hero_armor.get("h2", -1)) == 25, "the module gives Fighter 25 armor")
	_check(int(hero_armor.get("h4", -1)) == 2, "the module keeps Cleric 2 armor")
	_check(int(hero_armor.get("h5", -1)) == 25, "the module gives Dwarf 25 armor")
	var trap_pierce: Dictionary = (data.get("pierce", {}) as Dictionary).get("traps", {})
	_check(bool(trap_pierce.get("spike_pit", false)), "the module mirrors Spike Pit pierce")
	_check(bool(trap_pierce.get("skullsplitter", false)), "the module mirrors Skullsplitter pierce")
	_check(db.get_combat_module("status_engine").is_empty(), "unshipped modules have no data")

	var golem_def = db.get_monster_def("golem")
	_check(golem_def != null, "the base golem def still loads")
	_check(golem_def != null and int(golem_def.armor) == 0, "base golem armor defaults to 0")
	_check(golem_def != null and not bool(golem_def.pierce), "base golem pierce defaults to false")
	# The M9 +1 ATK bump is folded into the live balance table, so these are the
	# current tuned values: every non-piercing row keeps its base ATK and never
	# picks up the pierce keyword.
	var expected_attack: Dictionary = {
		"slime": 3, "bat": 6, "skeleton": 12, "goblin": 2, "spider": 8,
		"zombie": 8, "golem": 15, "mimic": 13, "shaman": 10, "imp": 20,
		"magician": 11,
	}
	for monster_id in expected_attack:
		var def = db.get_monster_def(str(monster_id))
		_check(
			def != null and int(def.attack) == int(expected_attack[monster_id])
				and not bool(def.pierce),
			"%s keeps its tuned ATK without pierce" % str(monster_id)
		)
	for monster_id in ["goblin_chief", "seer", "dragon_whelp", "ghost"]:
		var def = db.get_monster_def(str(monster_id))
		_check(def != null and bool(def.pierce), "%s keeps its pierce row" % str(monster_id))
	for trap_id in ["spike_pit", "skullsplitter"]:
		var def = db.get_trap_def(str(trap_id))
		_check(
			def != null and bool(def.pierce),
			"%s carries base trap pierce" % str(trap_id)
		)
	var turtle: HeroState = HeroStateScript.archetype(HeroStateScript.TURTLE_KNIGHT, 1)
	_check(int(turtle.armor) == 65, "Turtle Knight carries 65 percent armor")
	_check(not bool(turtle.pierce), "Turtle Knight does not pierce")
	var peasant: HeroState = HeroStateScript.peasant(1)
	_check(int(peasant.armor) == 0 and not bool(peasant.pierce), "ordinary heroes default to 0/false")


func _test_config_and_per_run_flags() -> void:
	var off = CombatModulesScript.new({}, false)
	_check(not off.is_enabled("armor_pierce"), "flags stay off when config is bypassed")
	var default_modules = CombatModulesScript.new()
	_check(
		default_modules.is_enabled("armor_pierce"),
		"the shipped project config enables armor_pierce by default"
	)

	var dotted_key := "combat.modules.armor_pierce"
	var section_key := "combat/modules/armor_pierce"
	var dotted_before: Variant = ProjectSettings.get_setting(dotted_key, null)
	var section_before: Variant = ProjectSettings.get_setting(section_key, null)

	ProjectSettings.set_setting(dotted_key, null)
	ProjectSettings.set_setting(section_key, true)
	var sectioned = CombatModulesScript.new()
	_check(sectioned.is_enabled("armor_pierce"), "the ProjectSettings section alias works")
	ProjectSettings.set_setting(section_key, false)
	var section_off = CombatModulesScript.new()
	_check(not section_off.is_enabled("armor_pierce"), "an explicit section false disables it")
	_restore_setting(section_key, section_before)

	ProjectSettings.set_setting(dotted_key, null)
	ProjectSettings.set_setting(dotted_key, true)
	var dotted = CombatModulesScript.new()
	_check(
		dotted.is_enabled("armor_pierce"),
		"combat.modules.<id> enables a module and wins over the section alias"
	)
	ProjectSettings.set_setting(dotted_key, false)
	var dotted_off = CombatModulesScript.new()
	_check(
		not dotted_off.is_enabled("armor_pierce"),
		"a dotted false overrides the shipped section default"
	)
	_restore_setting(dotted_key, dotted_before)
	_check(
		CombatModulesScript.new().is_enabled("armor_pierce"),
		"the restored config still enables the shipped module"
	)

	var forced_off = CombatModulesScript.new({"armor_pierce": false})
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
	_check(state.raid == null, "module flags are set before any raid starts")
	state.new_run(12345, {"armor_pierce": false})
	_check(not state.is_combat_module_enabled("armor_pierce"), "per-run flags can force it off")
	state.new_run(12345)
	_check(
		state.is_combat_module_enabled("armor_pierce"),
		"a new run re-reads the shipped default-on config"
	)
	_check(state.set_combat_module("armor_pierce", false), "a run can turn the module off")
	_check(not state.is_combat_module_enabled("armor_pierce"), "the toggle is visible on the run")
	_check(not state.set_combat_module("unknown", true), "unknown module ids are refused")
	_check(state.set_combat_module("armor_pierce", true), "a run can turn the module back on")


func _test_damage_hook() -> void:
	var modules = CombatModulesScript.new({}, false)
	var armored = HeroStateScript.peasant(1)
	armored.armor = 50
	_check(modules.damage_calc(10, null, armored) == 5, "armor is a percent reduction")
	_check(modules.damage_calc(1, null, armored) == 1, "chip damage floors at 1")
	_check(modules.damage_calc(0, null, armored) == 0, "a zero hit stays zero")
	armored.armor = 100
	_check(modules.damage_calc(20, null, armored) == 1, "full armor still lets 1 damage through")
	armored.armor = 500
	_check(modules.damage_calc(20, null, armored) == 1, "armor clamps to 100")
	var piercing = HeroStateScript.archetype(HeroStateScript.WIZARD, 1)
	piercing.pierce = true
	_check(modules.damage_calc(10, piercing, armored) == 10, "pierce ignores armor entirely")
	modules.set_enabled("armor_pierce", true)
	_check(
		modules.damage_calc(10, null, armored) == 1,
		"base armor applies even with the override module off or on"
	)


func _test_raid_attachment_and_chip_damage() -> void:
	var db = root.get_node_or_null("DataDB")
	if db == null:
		return
	var base := _make_raid(false, db)
	_check(int(base["golem"].armor) == 0, "a disabled module leaves the golem's base armor at 0")
	_check(not bool(base["hero"].pierce), "a disabled module leaves base pierce false")
	var base_hp: int = int(base["golem"].hp)
	for _index in TEST_HITS:
		_forced_attack(base["sim"], base["hero"])
	_check(
		int(base["golem"].hp) == base_hp - TEST_HITS * TEST_ATTACK,
		"an unarmored golem takes full damage"
	)

	var armored := _make_raid(true, db)
	_check(armored["sim"].modules.is_enabled("armor_pierce"), "the raid owns the run flags")
	_check(int(armored["golem"].armor) > 0, "the module layers armor onto the golem instance")
	var armored_hp: int = int(armored["golem"].hp)
	for _index in TEST_HITS:
		_forced_attack(armored["sim"], armored["hero"])
	var armored_damage: int = armored_hp - int(armored["golem"].hp)
	_check(armored_damage < TEST_HITS * TEST_ATTACK, "armor reduces the hit")
	_check(armored_damage >= TEST_HITS, "armor leaves chip damage instead of zero")
	armored["sim"].modules.set_enabled("armor_pierce", false)
	var cleared_heroes: Array[HeroState] = [armored["hero"]]
	armored["sim"].modules.attach_to_raid(armored["graph"], cleared_heroes)
	_check(int(armored["golem"].armor) == 0, "toggling a module off restores base fields")

	var turtle := HeroStateScript.archetype(HeroStateScript.TURTLE_KNIGHT, 1)
	CombatModulesScript.new({}, false).attach_to_raid(null, [turtle])
	_check(int(turtle.armor) == 65, "base armor survives a module-free attachment")

	var fighter := _make_raid(true, db, "h2")
	var fighter_armor: int = int(fighter["hero"].armor)
	_check(fighter_armor == 25, "the module gives the fighter 25 armor")
	var dwarf := _make_raid(true, db, "h5")
	_check(int(dwarf["hero"].armor) == 25, "the module gives the dwarf 25 armor")
	var hero_hit: int = 100
	_check(
		int(fighter["sim"].modules.damage_calc(hero_hit, null, fighter["hero"])) < hero_hit,
		"hero armor reduces incoming monster damage"
	)
	_check(
		int(fighter["sim"].modules.damage_calc(1, null, fighter["hero"])) == 1,
		"hero chip damage floors at 1"
	)

	var pierce := _make_raid(true, db, "h3")
	_check(bool(pierce["hero"].pierce), "the module layers pierce onto the wizard instance")
	var pierce_hp: int = int(pierce["golem"].hp)
	for _index in TEST_HITS:
		_forced_attack(pierce["sim"], pierce["hero"])
	var pierce_damage: int = pierce_hp - int(pierce["golem"].hp)
	_check(
		pierce_damage == TEST_HITS * TEST_ATTACK,
		"pierce bypasses the golem's armor"
	)
	_check(pierce_damage > armored_damage, "pierce deals more than an armored attacker")


func _test_trap_pierce() -> void:
	var db = root.get_node_or_null("DataDB")
	if db == null:
		return
	var modules_off = CombatModulesScript.new({}, false)
	var system = TrapSystemScript.new(modules_off)

	var spike_def = db.get_trap_def("spike_pit")
	_check(spike_def != null and bool(spike_def.pierce), "Spike Pit loads with base pierce")
	var spike := TrapStateScript.new(spike_def, 1)
	_check(spike.pierce and spike.base_pierce, "a placed Spike Pit copies base pierce")
	var spike_hero: HeroState = HeroStateScript.peasant(1)
	spike_hero.max_hp = 100
	spike_hero.hp = 100
	spike_hero.armor = 25
	system._strike(spike_hero, spike, 25)
	_check(100 - int(spike_hero.hp) == 25, "base trap pierce ignores 25 armor")

	var plain_def = db.get_trap_def("choke_vent")
	_check(plain_def != null and not bool(plain_def.pierce), "Choke Vent has no base pierce")
	var plain := TrapStateScript.new(plain_def, 1)
	var plain_hero: HeroState = HeroStateScript.peasant(1)
	plain_hero.max_hp = 100
	plain_hero.hp = 100
	plain_hero.armor = 25
	system._strike(plain_hero, plain, 20)
	_check(100 - int(plain_hero.hp) == 15, "a non-piercing trap uses percent armor")

	var override_data: Dictionary = {
		"armor_pierce": {
			"armor": {"monsters": {}, "heroes": {}},
			"pierce": {"monsters": {}, "heroes": {}, "traps": {"choke_vent": true}},
		},
	}
	var override_modules = CombatModulesScript.new(
		{"armor_pierce": true}, false, override_data
	)
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(1, 1000)
	var build = BuildSystemScript.new(
		graph, run, db.get_costs(), db.get_monster_defs(), db.get_trap_defs()
	)
	_check(build.place_trap(1, "choke_vent"), "the trap restore test places a Choke Vent")
	var vent = graph.get_room(1).trap
	override_modules.attach_to_raid(graph, [])
	_check(vent != null and bool(vent.pierce), "a module can layer trap pierce onto a raid instance")
	override_modules.set_enabled("armor_pierce", false)
	override_modules.attach_to_raid(graph, [])
	_check(vent != null and not bool(vent.pierce), "disabling the module restores base trap pierce")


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
	hero.attack = TEST_ATTACK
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
	# Pin the hero on the golem's token so melee heroes attack instead of taking
	# the approach tick; the armor hook is the subject of this test.
	hero.position_px = (
		golem.position_px if golem.position_px != Vector2.ZERO
		else graph.room_center_px(1)
	)
	hero.state = HeroStateScript.State.FIGHT
	hero.target_unit_id = golem.instance_id
	return {"sim": sim, "golem": golem, "hero": hero, "graph": graph, "run": run}


func _forced_attack(sim, hero) -> void:
	hero.attack_cooldown_ticks = 0
	sim._fight(hero)


func _restore_setting(key: String, value: Variant) -> void:
	# Godot 4.7 erases custom settings by setting them to null.
	ProjectSettings.set_setting(key, value)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("M9 check failed: %s" % message)
