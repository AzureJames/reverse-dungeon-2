extends SceneTree

## Headless M7 wave check: L6-L20 parties are seeded from the run seed, the
## L10/L15/L20 bosses stay fixed, L16-L19 add elite variants, and Turtle Knight
## enters the random pool at L12 with 65 percent armor.
## Run: godot --headless --path . --script res://tests/test_m7.gd

const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const WaveSpawnerScript = preload("res://scripts/systems/wave_spawner.gd")

const KNOWN_IDS: Array[String] = ["h1", "h2", "h3", "h4", "h5", "h6"]

var _failures: int = 0


func _initialize() -> void:
	_test_wave_composition()
	_test_seeded_draws()
	_test_fixed_bosses()
	_test_elite_variants()
	_test_turtle_knight()
	if _failures == 0:
		print("M7 wave checks passed (seeded draws, fixed bosses, elites, Turtle Knight).")
		quit(0)
	else:
		push_error("M7 wave checks failed: %d" % _failures)
		quit(1)


func _test_wave_composition() -> void:
	for level in range(6, 21):
		var wave: Array[HeroState] = WaveSpawnerScript.spawn_for_level(level, 4242)
		_check(not wave.is_empty(), "L%d fields a party" % level)
		_check(_all_known(wave), "L%d draws only §10 archetypes" % level)
		_check(TestHelpers.all_at_level(wave, level), "L%d heroes carry the level" % level)


func _test_seeded_draws() -> void:
	for level in range(6, 21):
		var first: Array[String] = TestHelpers.ids(WaveSpawnerScript.spawn_for_level(level, 77))
		var repeat: Array[String] = TestHelpers.ids(WaveSpawnerScript.spawn_for_level(level, 77))
		_check(first == repeat, "L%d repeats for the same run seed" % level)

	var base: Array[String] = TestHelpers.ids(WaveSpawnerScript.spawn_for_level(6, 0))
	var different: bool = false
	for seed_candidate in range(1, 100):
		if TestHelpers.ids(WaveSpawnerScript.spawn_for_level(6, seed_candidate)) != base:
			different = true
			break
	_check(different, "a different run seed rerolls the L6 draw")

	var elite_base: Array[String] = TestHelpers.ids(WaveSpawnerScript.spawn_for_level(17, 0))
	var elite_different: bool = false
	for seed_candidate in range(1, 100):
		if TestHelpers.ids(WaveSpawnerScript.spawn_for_level(17, seed_candidate)) != elite_base:
			elite_different = true
			break
	_check(elite_different, "a different run seed rerolls the L17 draw")


func _test_fixed_bosses() -> void:
	for level in [10, 15, 20]:
		var boss_level: int = int(level)
		var wave: Array[HeroState] = WaveSpawnerScript.spawn_for_level(boss_level, 31337)
		if wave.is_empty():
			_check(false, "L%d fields a boss wave" % boss_level)
			continue
		_check(wave[0].is_boss, "L%d opens on its fixed boss" % boss_level)
		_check(
			HeroStateScript.ARCHETYPES.has(wave[0].def_id),
			"the L%d boss uses a known archetype" % boss_level
		)
		_check(_boss_count(wave) == 1, "L%d has exactly one boss" % boss_level)
		for seed_candidate in range(0, 12):
			var seeded: Array[HeroState] = WaveSpawnerScript.spawn_for_level(boss_level, seed_candidate)
			_check(
				not seeded.is_empty() and seeded[0].def_id == wave[0].def_id,
				"the L%d boss is seed-independent" % boss_level
			)


func _test_elite_variants() -> void:
	var elite_wave: Array[HeroState] = []
	var elite_seed: int = -1
	for seed_candidate in range(0, 1000):
		var wave: Array[HeroState] = WaveSpawnerScript.spawn_for_level(16, seed_candidate)
		if _elite_count(wave) > 0:
			elite_wave = wave
			elite_seed = seed_candidate
			break
	_check(elite_seed >= 0, "L16 can produce elite variants")

	if elite_seed >= 0:
		var repeat: Array[HeroState] = WaveSpawnerScript.spawn_for_level(16, elite_seed)
		var elite_ids: Array[int] = []
		var repeat_elite_ids: Array[int] = []
		for hero in elite_wave:
			if hero.elite:
				elite_ids.append(hero.instance_id)
		for hero in repeat:
			if hero.elite:
				repeat_elite_ids.append(hero.instance_id)
		_check(elite_ids == repeat_elite_ids, "the elite pattern is seeded")
		for hero in elite_wave:
			var base: HeroState = HeroStateScript.archetype(hero.def_id, 16)
			if hero.elite:
				_check(
					hero.detect > base.detect,
					"an elite is more perceptive than its base archetype"
				)
			else:
				_check(
					is_equal_approx(hero.detect, base.detect),
					"a normal L16 hero keeps its base detect"
				)

	for seed_candidate in range(0, 50):
		_check(
			_elite_count(WaveSpawnerScript.spawn_for_level(15, seed_candidate)) == 0,
			"L15 never rolls elites"
		)
		_check(
			_elite_count(WaveSpawnerScript.spawn_for_level(20, seed_candidate)) == 0,
			"L20 never rolls elites"
		)


func _test_turtle_knight() -> void:
	for seed_candidate in range(0, 100):
		for level in range(6, WaveSpawnerScript.TURTLE_KNIGHT_START_LEVEL):
			_check(
				not _has_id(WaveSpawnerScript.spawn_for_level(level, seed_candidate),
					HeroStateScript.TURTLE_KNIGHT),
				"L%d never rolls Turtle Knight" % level
			)
	var seen: bool = false
	for seed_candidate in range(0, 100):
		var wave: Array[HeroState] = WaveSpawnerScript.spawn_for_level(12, seed_candidate)
		var turtle: HeroState = _find_hero(wave, HeroStateScript.TURTLE_KNIGHT)
		if turtle != null:
			seen = true
			_check(int(turtle.armor) == 65, "Turtle Knight carries 65 percent armor")
			_check(
				turtle.path_strategy == HeroStateScript.STRATEGY_AVOID,
				"Turtle Knight avoids guard rooms"
			)
			break
	_check(seen, "L12 can roll Turtle Knight")
	var endless_seen: bool = false
	for seed_candidate in range(0, 100):
		var endless: Array[HeroState] = WaveSpawnerScript.spawn_endless(21, seed_candidate)
		if _find_hero(endless, HeroStateScript.TURTLE_KNIGHT) != null:
			endless_seen = true
			break
	_check(endless_seen, "endless waves inherit the Turtle Knight gate")


func _all_known(wave: Array[HeroState]) -> bool:
	for hero in wave:
		if not KNOWN_IDS.has(hero.def_id):
			return false
	return true


func _has_id(wave: Array[HeroState], def_id: String) -> bool:
	return _find_hero(wave, def_id) != null


func _find_hero(wave: Array[HeroState], def_id: String) -> HeroState:
	for hero in wave:
		if hero != null and hero.def_id == def_id:
			return hero
	return null


func _boss_count(wave: Array[HeroState]) -> int:
	var count: int = 0
	for hero in wave:
		if hero.is_boss:
			count += 1
	return count


func _elite_count(wave: Array[HeroState]) -> int:
	var count: int = 0
	for hero in wave:
		if hero.elite:
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
