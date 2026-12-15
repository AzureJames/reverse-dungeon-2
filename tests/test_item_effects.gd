extends TestBase

## Headless coverage for the seven new stock items: their data rows, the stat
## multipliers on the wearer (including cursed -HP/-regen), and the three
## runtime flags — room-wide basic attacks, basic-attack lifesteal, and the
## Spellbook's one extra ULT rep.
## Run: godot --headless --path . --script res://tests/test_item_effects.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")
const RhythmUltimateScript = preload("res://scripts/systems/rhythm_ultimate.gd")


func _run() -> void:
	var data: Node = root.get_node_or_null("DataDB")
	_check(data != null, "DataDB autoload exists")
	if data == null:
		_finish()
		return
	_test_rows(data)
	_test_stats(data)
	_test_aoe_and_lifesteal(data)
	_test_double_ult(data)
	_finish("New item data and effect checks passed.")


func _test_rows(data: Node) -> void:
	var items: Dictionary = data.get_item_defs()
	var expected_ids: Array[String] = [
		"tankmaster", "spellbook", "brimstone_flames", "vampire_pentagram",
		"glass_cannon", "thirsting_collar", "stonify",
	]
	for id in expected_ids:
		var item: ItemDef = items.get(id, null)
		_check(item != null, "%s exists in the item table" % id)
		if item == null:
			continue
		_check(item.price > 0, "%s has a positive gold price" % id)
		_check(not item.trait_text.is_empty(), "%s explains its effect" % id)
	var tankmaster: ItemDef = items.get("tankmaster", null)
	if tankmaster != null:
		_check(
			tankmaster.has_effect(ItemDef.EFFECT_MAX_HP_MULT)
				and tankmaster.has_effect(ItemDef.EFFECT_REGEN_FLAT)
				and tankmaster.has_effect(ItemDef.EFFECT_COMBAT_LURE),
			"Tankmaster stacks HP, regen, and combat bait"
		)
	var glass: ItemDef = items.get("glass_cannon", null)
	if glass != null:
		_check(
			glass.has_effect(ItemDef.EFFECT_ATTACK_MULT)
				and glass.has_effect(ItemDef.EFFECT_INTERVAL_MULT)
				and glass.has_effect(ItemDef.EFFECT_MAX_HP_MULT)
				and glass.has_effect(ItemDef.EFFECT_REGEN_MULT),
			"Glass Cannon stacks all four cursed multipliers"
		)


func _test_stats(data: Node) -> void:
	var defs: Dictionary = data.get_monster_defs()
	var skeleton_def: MonsterDef = defs.get("skeleton", null)
	_check(skeleton_def != null, "the roster has a skeleton")
	if skeleton_def == null:
		return
	var items: Dictionary = data.get_item_defs()
	var base_attack: int = skeleton_def.attack
	var base_hp: int = skeleton_def.max_hp
	var base_regen: float = skeleton_def.regen
	var base_interval: float = skeleton_def.attack_interval_s

	var glass: ItemDef = items.get("glass_cannon", null)
	if glass != null:
		var attack_mult: float = glass.effect_value(ItemDef.EFFECT_ATTACK_MULT, 1.0)
		var hp_mult: float = glass.effect_value(ItemDef.EFFECT_MAX_HP_MULT, 1.0)
		var regen_mult: float = glass.effect_value(ItemDef.EFFECT_REGEN_MULT, 1.0)
		var interval_mult: float = glass.effect_value(ItemDef.EFFECT_INTERVAL_MULT, 1.0)
		var monster: MonsterState = MonsterStateScript.new(skeleton_def, 1, 901)
		_check(monster.equip_item(glass), "Glass Cannon equips")
		_check(
			monster.attack == roundi(float(base_attack) * attack_mult),
			"Glass Cannon applies its ATK multiplier"
		)
		_check(
			monster.max_hp == roundi(float(base_hp) * hp_mult),
			"Glass Cannon applies its max HP multiplier"
		)
		_check(
			is_equal_approx(monster.regen, base_regen * regen_mult),
			"Glass Cannon applies its regen multiplier"
		)
		_check(
			is_equal_approx(monster.attack_interval_s, base_interval * interval_mult),
			"Glass Cannon applies its attack interval multiplier"
		)
		_check(monster.unequip_item(glass, skeleton_def), "Glass Cannon unequips")
		_check(monster.attack == base_attack and monster.max_hp == base_hp, "base stats return")
		_check(is_equal_approx(monster.regen, base_regen), "base regen returns")

	var stony: ItemDef = items.get("stonify", null)
	if stony != null:
		var hp_mult: float = stony.effect_value(ItemDef.EFFECT_MAX_HP_MULT, 1.0)
		var attack_mult: float = stony.effect_value(ItemDef.EFFECT_ATTACK_MULT, 1.0)
		var interval_mult: float = stony.effect_value(ItemDef.EFFECT_INTERVAL_MULT, 1.0)
		var rock: MonsterState = MonsterStateScript.new(skeleton_def, 1, 902)
		_check(rock.equip_item(stony), "Stonify equips")
		_check(
			rock.max_hp == roundi(float(base_hp) * hp_mult),
			"Stonify applies its max HP multiplier"
		)
		_check(
			rock.attack == roundi(float(base_attack) * attack_mult),
			"Stonify applies its ATK multiplier"
		)
		_check(
			is_equal_approx(rock.attack_interval_s, base_interval * interval_mult),
			"Stonify applies its attack interval multiplier"
		)

	var vampire: ItemDef = items.get("vampire_pentagram", null)
	if vampire != null:
		var regen_bonus: float = vampire.effect_value(ItemDef.EFFECT_REGEN_FLAT, 0.0)
		var thrall: MonsterState = MonsterStateScript.new(skeleton_def, 1, 903)
		thrall.regen = 0.0
		thrall.regen_milli_per_second = 0
		_check(thrall.equip_item(vampire), "Vampire Pentagram equips")
		_check(
			is_equal_approx(thrall.regen, regen_bonus),
			"Vampire Pentagram adds its data regen bonus"
		)

	var tankmaster: ItemDef = items.get("tankmaster", null)
	if tankmaster != null:
		var hp_mult: float = tankmaster.effect_value(ItemDef.EFFECT_MAX_HP_MULT, 1.0)
		var regen_bonus: float = tankmaster.effect_value(ItemDef.EFFECT_REGEN_FLAT, 0.0)
		var tank: MonsterState = MonsterStateScript.new(skeleton_def, 1, 904)
		_check(tank.equip_item(tankmaster), "the tankmaster item equips")
		_check(
			tank.max_hp == roundi(float(base_hp) * hp_mult),
			"the tankmaster item applies its max HP multiplier"
		)
		_check(
			is_equal_approx(tank.regen, base_regen + regen_bonus),
			"the tankmaster item adds its data regen bonus"
		)
		_check(tank.has_item_effect(ItemDef.EFFECT_COMBAT_LURE), "the tankmaster item baits combat")


func _sim(data: Node, monsters: Array[MonsterState], heroes: Array[HeroState]) -> RaidSim:
	var graph: DungeonGraph = DungeonGraphScript.new()
	var room: RoomState = graph.get_room(1)
	for monster in monsters:
		room.monsters.append(monster)
		monster.room_id = 1
	var run: DungeonRun = DungeonRunScript.new(11, 1000)
	var loot: LootSystem = LootSystemScript.new(6, 10, 7, 5)
	return RaidSimScript.new(graph, run, loot, heroes)


func _fixture_hero(id_offset: int) -> HeroState:
	var hero: HeroState = HeroStateScript.peasant(12)
	hero.id = id_offset
	hero.attack = 0
	hero.max_hp = 400
	hero.hp = 400
	hero.room_id = 1
	return hero


func _test_aoe_and_lifesteal(data: Node) -> void:
	var defs: Dictionary = data.get_monster_defs()
	var items: Dictionary = data.get_item_defs()
	var skeleton_def: MonsterDef = defs.get("skeleton", null)
	var brimstone: ItemDef = items.get("brimstone_flames", null)
	var collar: ItemDef = items.get("thirsting_collar", null)
	if skeleton_def == null or brimstone == null or collar == null:
		return

	var attacker: MonsterState = MonsterStateScript.new(skeleton_def, 1, 911)
	_check(attacker.equip_item(brimstone), "Brimstone Flames equips")
	var first: HeroState = _fixture_hero(1)
	var second: HeroState = _fixture_hero(2)
	var first_pos: Vector2 = Vector2(100.0, 100.0)
	var second_pos: Vector2 = Vector2(200.0, 100.0)
	first.position_px = first_pos
	second.position_px = second_pos
	attacker.position_px = first_pos
	var sim: RaidSim = _sim(data, [attacker], [first, second])
	var room: RoomState = sim.graph.get_room(1)
	sim._step_monster(attacker, room)
	_check(first.hp < 400 and second.hp < 400, "a basic attack splashes both heroes")
	_check(first.hp == 400 - attacker.attack, "the primary hero takes one hit")
	_check(second.hp == 400 - attacker.attack, "the second hero takes the same hit")

	var leecher: MonsterState = MonsterStateScript.new(skeleton_def, 1, 912)
	leecher.hp = leecher.max_hp - 20
	_check(leecher.equip_item(collar), "Thirsting Collar equips")
	_check(is_zero_approx(leecher.regen), "Thirsting Collar zeroes regen")
	var wounded_hp: int = leecher.hp
	var hero: HeroState = _fixture_hero(1)
	hero.position_px = Vector2(100.0, 100.0)
	leecher.position_px = hero.position_px
	var leech_sim: RaidSim = _sim(data, [leecher], [hero])
	leech_sim._step_monster(leecher, leech_sim.graph.get_room(1))
	var lifesteal: float = collar.effect_value(ItemDef.EFFECT_LIFESTEAL, 0.0)
	_check(
		leecher.hp == wounded_hp + roundi(float(leecher.attack) * lifesteal),
		"Thirsting Collar heals its data lifesteal share of the basic attack"
	)


func _test_double_ult(data: Node) -> void:
	var defs: Dictionary = data.get_monster_defs()
	var items: Dictionary = data.get_item_defs()
	var golem_def: MonsterDef = defs.get("golem", null)
	var spellbook: ItemDef = items.get("spellbook", null)
	if golem_def == null or spellbook == null:
		return
	var graph: DungeonGraph = DungeonGraphScript.new()
	var monster: MonsterState = MonsterStateScript.new(golem_def, 1, 921)
	_check(monster.equip_item(spellbook), "Spellbook equips")
	graph.get_room(1).monsters.append(monster)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 23
	var ult: RhythmUltimate = RhythmUltimateScript.new(graph, rng)

	_check(ult.charge(1, 0), "the room charges")
	_check(ult.activate(1, 0), "the first ULT activates")
	var circle_tick: int = RhythmUltimateScript.CIRCLE_LEAD_TICKS + 1
	_check(
		str(ult.tap(circle_tick).get("type", "")) == "circle",
		"the first circle tap resolves"
	)
	var meter_tick: int = circle_tick + RhythmUltimateScript.PREVIEW_TICKS
	ult.advance(meter_tick)
	var first_bar: Dictionary = ult.tap(
		meter_tick + RhythmUltimateScript.METER_CENTER_TICKS
	)
	_check(bool(first_bar.get("rearmed", false)), "Spellbook re-arms the room")
	_check(ult.is_ready(1), "the second ULT is ready right away")

	var second_tick: int = meter_tick + RhythmUltimateScript.METER_CENTER_TICKS
	_check(ult.activate(1, second_tick), "the second ULT activates")
	var second_circle: int = second_tick + RhythmUltimateScript.CIRCLE_LEAD_TICKS + 1
	ult.tap(second_circle)
	var second_meter: int = second_circle + RhythmUltimateScript.PREVIEW_TICKS
	ult.advance(second_meter)
	var second_bar: Dictionary = ult.tap(
		second_meter + RhythmUltimateScript.METER_CENTER_TICKS
	)
	_check(not bool(second_bar.get("rearmed", false)), "Spellbook pays out once per raid")
	_check(
		ult.state_for(1) == RhythmUltimateScript.RoomState.SPENT,
		"the room spends after the second ULT"
	)
