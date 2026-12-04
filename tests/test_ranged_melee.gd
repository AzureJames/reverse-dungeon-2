extends TestBase

## Ranged / melee combat checks: melee attackers must close to a few pixels
## before they can hit, while ranged attackers hit anywhere in the same room and
## emit the VFX-only `ranged_attacked` fact. The shared [CombatLayout] token row
## supplies both the sim's melee points and the view's draw positions.
## Run: godot --headless --path . --script res://tests/test_ranged_melee.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

const COSTS := {"corridor": 15}
const DUMMY := "dummy"
const ARCHER := "archer"
const FAR_OFFSET: Vector2 = Vector2(120.0, 0.0)


class Capture:
	var shots: Array[Dictionary] = []
	var hero_attacks: Array[Dictionary] = []
	var unit_attacks: Array[Dictionary] = []
	var unit_damage: Array[Dictionary] = []

	func shot(
		attacker_kind: String,
		attacker_id: int,
		room_id: int,
		target_kind: String,
		target_id: int,
		style_id: String
	) -> void:
		shots.append({
			"attacker_kind": attacker_kind,
			"attacker_id": attacker_id,
			"room_id": room_id,
			"target_kind": target_kind,
			"target_id": target_id,
			"style_id": style_id,
		})

	func attack(hero_id: int, room_id: int, def_id: String, is_boss: bool) -> void:
		hero_attacks.append({
			"hero_id": hero_id, "room_id": room_id,
			"def_id": def_id, "is_boss": is_boss,
		})

	func unit_attack(unit_id: int, room_id: int, def_id: String) -> void:
		unit_attacks.append({
			"unit_id": unit_id, "room_id": room_id, "def_id": def_id,
		})

	func damaged(unit_id: int, room_id: int, damage: int, source: String) -> void:
		unit_damage.append({
			"unit_id": unit_id, "room_id": room_id,
			"damage": damage, "source": source,
		})


func _run() -> void:
	_test_range_helper()
	_test_ranged_hero_fires_without_closing()
	_test_ranged_hero_fires_before_fight()
	_test_ranged_hero_fires_entering_room()
	_test_melee_hero_waits_before_fight()
	_test_melee_hero_does_not_fire_entering_room()
	_test_melee_hero_closes_then_attacks()
	_test_ranged_monster_fires_without_closing()
	_test_ranged_monster_fires_at_approaching_hero()
	_test_melee_monster_waits_for_approaching_hero()
	_test_vfx_shot()
	_finish("Ranged / melee checks passed (range gate, approach, pre-fight shots, shot facts).")


func _test_range_helper() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.PEASANT)
	var sim = fixture.sim
	_check(
		bool(sim.call("_is_in_attack_range", false, Vector2.ZERO, Vector2(32.0, 0.0))),
		"melee reaches exactly the shared range"
	)
	_check(
		not bool(sim.call(
			"_is_in_attack_range", false, Vector2.ZERO, Vector2(32.5, 0.0)
		)),
		"melee cannot hit just beyond the shared range"
	)
	_check(
		bool(sim.call("_is_in_attack_range", true, Vector2.ZERO, Vector2(500.0, 0.0))),
		"ranged hits anywhere in the room"
	)


func _test_ranged_hero_fires_without_closing() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.WIZARD)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_position: Vector2 = hero.position_px
	var start_hp: int = monster.hp

	sim.call("_fight", hero)

	_check(
		hero.position_px.is_equal_approx(start_position),
		"a ranged hero attacks without stepping toward the target"
	)
	_check(
		monster.hp == start_hp - hero.attack,
		"the ranged hero's hit lands from across the room"
	)
	_check(
		capture.shots.size() == 1,
		"the ranged hero emits one shot fact"
	)
	if not capture.shots.is_empty():
		var shot: Dictionary = capture.shots[0]
		_check(
			str(shot["attacker_kind"]) == "hero"
				and int(shot["attacker_id"]) == hero.id
				and int(shot["room_id"]) == 1,
			"the shot names the firing hero"
		)
		_check(
			str(shot["target_kind"]) == "monster"
				and int(shot["target_id"]) == monster.instance_id
				and str(shot["style_id"]) == HeroStateScript.WIZARD,
			"the shot names the monster target and the wizard style"
		)
	_check(
		capture.hero_attacks.size() == 1,
		"the regular archetype attack fact still fires"
	)
	_check(
		capture.unit_damage.size() == 1
			and str(capture.unit_damage[0]["source"]) == "hero",
		"the damage fact is unchanged by the ranged path"
	)


func _test_ranged_hero_fires_before_fight() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.WIZARD)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_hp: int = monster.hp
	var start_position: Vector2 = hero.position_px

	hero.state = HeroStateScript.State.ADVANCE
	var route: Array[int] = [1, 5]
	hero.route = route
	hero.route_index = 0
	hero.attack_cooldown_ticks = 0

	sim.call("_step_hero", hero)

	_check(
		hero.state == HeroStateScript.State.ADVANCE,
		"a ranged hero keeps its travel state before the room-centre fight starts"
	)
	_check(
		monster.hp == start_hp - hero.attack,
		"the ranged hero lands a same-room shot before general combat"
	)
	_check(
		capture.shots.size() == 1 and capture.hero_attacks.size() == 1,
		"the pre-combat shot emits the normal ranged and archetype facts"
	)
	_check(
		not hero.position_px.is_equal_approx(start_position),
		"the ranged hero keeps advancing after the pre-combat shot"
	)


func _test_ranged_hero_fires_entering_room() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.WIZARD)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var graph = fixture.graph
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var centre: Vector2 = graph.room_center_px(room.id)
	var start_hp: int = monster.hp

	# The live path: the token has crossed the target room's doorway but the sim
	# still calls the previous room home until the centre arrival.
	hero.room_id = 0
	hero.position_px = graph.room_rect_px(room.id).position + Vector2(4.0, 48.0)
	hero.state = HeroStateScript.State.ADVANCE
	var route: Array[int] = [0, 1]
	hero.route = route
	hero.route_index = 0
	hero.attack_cooldown_ticks = 0

	sim.call("_step_hero", hero)

	_check(
		hero.state == HeroStateScript.State.ADVANCE and hero.room_id == 0,
		"the doorway shot lands before the room-centre engagement"
	)
	_check(
		hero.position_px.distance_to(centre) > 1.0,
		"the ranged hero is still short of the room centre"
	)
	_check(
		monster.hp == start_hp - hero.attack,
		"the ranged hero shoots across the room while walking in"
	)
	_check(
		capture.shots.size() == 1
			and int(capture.shots[0]["room_id"]) == room.id,
		"the doorway shot names the room being entered"
	)


func _test_melee_hero_does_not_fire_entering_room() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.PEASANT)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var graph = fixture.graph
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_hp: int = monster.hp
	var start_position: Vector2

	hero.room_id = 0
	hero.position_px = graph.room_rect_px(room.id).position + Vector2(4.0, 48.0)
	start_position = hero.position_px
	hero.state = HeroStateScript.State.ADVANCE
	var route: Array[int] = [0, 1]
	hero.route = route
	hero.route_index = 0
	hero.attack_cooldown_ticks = 0

	sim.call("_step_hero", hero)

	_check(
		monster.hp == start_hp and capture.shots.is_empty(),
		"a melee hero never shoots while walking in"
	)
	_check(
		not hero.position_px.is_equal_approx(start_position),
		"the melee hero keeps walking toward the centre"
	)


func _test_melee_hero_waits_before_fight() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.PEASANT)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var room: RoomState = fixture.room
	var graph = fixture.graph
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_hp: int = monster.hp
	var start_position: Vector2 = hero.position_px

	hero.state = HeroStateScript.State.ADVANCE
	var route: Array[int] = [1, 5]
	hero.route = route
	hero.route_index = 0
	hero.attack_cooldown_ticks = 0

	sim.call("_step_hero", hero)

	_check(
		hero.state == HeroStateScript.State.ADVANCE,
		"a melee hero does not start combat away from the room centre"
	)
	_check(
		monster.hp == start_hp,
		"a melee hero lands no pre-combat hit"
	)
	_check(
		capture.shots.is_empty() and capture.hero_attacks.is_empty(),
		"the melee approach emits neither a shot nor an attack fact"
	)
	_check(
		not hero.position_px.is_equal_approx(start_position),
		"the melee hero keeps walking toward the next room"
	)

	hero.position_px = graph.room_center_px(room.id)
	sim.call("_step_hero", hero)
	_check(
		hero.state == HeroStateScript.State.FIGHT,
		"the melee hero engages once it reaches the room centre"
	)
	_check(
		monster.hp == start_hp,
		"engaging at the centre does not land an out-of-range melee hit"
	)


func _test_melee_hero_closes_then_attacks() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.PEASANT)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_position: Vector2 = hero.position_px
	var start_gap: float = start_position.distance_to(monster.position_px)
	var start_hp: int = monster.hp

	sim.call("_fight", hero)

	_check(
		not hero.position_px.is_equal_approx(start_position),
		"a melee hero steps toward a distant target"
	)
	_check(
		hero.position_px.distance_to(monster.position_px) < start_gap,
		"the step shortens the gap"
	)
	_check(
		monster.hp == start_hp,
		"the approach tick spends the attack instead of landing a hit"
	)
	_check(
		hero.attack_cooldown_ticks >= 1,
		"the approach tick keeps the attack on cooldown"
	)
	_check(capture.shots.is_empty(), "a melee hero never emits a ranged shot")

	var calls: int = 0
	while monster.hp == start_hp and calls < 120:
		sim.call("_fight", hero)
		calls += 1
	_check(monster.hp < start_hp, "the melee hero attacks once it is in range")
	_check(
		calls > 0 and calls < 120,
		"the melee hero closes the gap in a bounded number of ticks"
	)
	_check(
		capture.hero_attacks.size() == 1,
		"the in-range melee attack emits its archetype fact"
	)
	_check(capture.shots.is_empty(), "closing the gap never turns melee into ranged")


func _test_ranged_monster_fires_without_closing() -> void:
	var fixture: Dictionary = _fixture(ARCHER, HeroStateScript.PEASANT)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_position: Vector2 = monster.position_px
	var start_hp: int = hero.hp

	sim.call("_step_monster", monster, room)

	_check(
		monster.position_px.is_equal_approx(start_position),
		"a ranged monster attacks without stepping toward the hero"
	)
	_check(
		hero.hp == start_hp - monster.attack,
		"the ranged monster's hit lands from across the room"
	)
	_check(
		capture.shots.size() == 1,
		"the ranged monster emits one shot fact"
	)
	_check(
		capture.unit_attacks.size() == 1
			and int(capture.unit_attacks[0]["unit_id"]) == monster.instance_id
			and str(capture.unit_attacks[0]["def_id"]) == ARCHER,
		"the ranged monster emits its attack-clip fact"
	)
	if not capture.shots.is_empty():
		var shot: Dictionary = capture.shots[0]
		_check(
			str(shot["attacker_kind"]) == "monster"
				and int(shot["attacker_id"]) == monster.instance_id
				and str(shot["style_id"]) == ARCHER,
			"the shot names the firing monster and its style"
		)
		_check(
			str(shot["target_kind"]) == "hero"
				and int(shot["target_id"]) == hero.id,
			"the shot names the hero target"
		)


func _test_ranged_monster_fires_at_approaching_hero() -> void:
	var fixture: Dictionary = _fixture(ARCHER, HeroStateScript.PEASANT)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var graph = fixture.graph
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_hp: int = hero.hp

	# The hero has crossed the enemy room's doorway but is still walking to its
	# centre, so `room_id` is the previous room.
	hero.room_id = 0
	hero.position_px = graph.room_rect_px(room.id).position + Vector2(4.0, 48.0)
	sim.call("_step_monster", monster, room)

	_check(
		hero.hp == start_hp - monster.attack,
		"a ranged monster shoots an approaching hero inside its room"
	)
	_check(
		capture.shots.size() == 1
			and int(capture.shots[0]["room_id"]) == room.id,
		"the monster's doorway shot names its own room"
	)


func _test_melee_monster_waits_for_approaching_hero() -> void:
	var fixture: Dictionary = _fixture(DUMMY, HeroStateScript.PEASANT)
	var hero: HeroState = fixture.hero
	var monster: MonsterState = fixture.monster
	var graph = fixture.graph
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	var start_position: Vector2 = monster.position_px

	hero.room_id = 0
	hero.position_px = graph.room_rect_px(room.id).position + Vector2(4.0, 48.0)
	sim.call("_step_monster", monster, room)

	_check(
		monster.position_px.is_equal_approx(start_position),
		"a melee guard ignores a hero before the room-centre entry"
	)
	_check(capture.shots.is_empty(), "a melee guard emits no doorway shot")


func _test_vfx_shot() -> void:
	var vfx := VfxLayer.new()
	root.add_child(vfx)
	vfx.spawn_ranged_shot(Vector2.ZERO, Vector2(120.0, 0.0), HeroStateScript.WIZARD)
	_check(
		vfx.effect_count("ranged_shot") == 1,
		"VfxLayer spawns one ranged projectile effect"
	)
	_check(
		vfx.effect_count("all") >= 1,
		"the projectile joins the bounded transient list"
	)
	vfx.queue_free()


func _fixture(monster_id: String, hero_id: String) -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 1000)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, monster_id), "ranged fixture places its defender")
	var hero = HeroStateScript.archetype(hero_id, 1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the ranged fixture raid starts")
	var capture := Capture.new()
	sim.ranged_attacked.connect(capture.shot)
	sim.hero_attacked.connect(capture.attack)
	sim.unit_attacked.connect(capture.unit_attack)
	sim.unit_damaged.connect(capture.damaged)
	var room: RoomState = graph.get_room(1)
	var monster: MonsterState = room.monsters[0]
	hero.room_id = 1
	# Both sides stand on the shared token row; the hero sits far outside melee
	# range so the range gate is the only reason a shot can land.
	hero.position_px = monster.position_px + FAR_OFFSET
	hero.state = HeroStateScript.State.FIGHT
	hero.hp = hero.max_hp
	monster.attack_cooldown_ticks = 0
	return {
		"graph": graph,
		"sim": sim,
		"hero": hero,
		"room": room,
		"monster": monster,
		"capture": capture,
	}


func _defs() -> Dictionary:
	return {
		DUMMY: MonsterDefScript.from_dict({
			"id": DUMMY, "name": "Dummy", "role": "guard", "hp": 200,
			"attack": 0, "speed": "med", "attack_interval": 1.2,
			"trait": "none", "cost": 25, "regen": 0.0,
		}),
		ARCHER: MonsterDefScript.from_dict({
			"id": ARCHER, "name": "Archer", "role": "ranged", "hp": 200,
			"attack": 6, "speed": "med", "attack_interval": 1.2,
			"trait": "ranged", "cost": 25, "regen": 0.0, "ranged": true,
		}),
	}
