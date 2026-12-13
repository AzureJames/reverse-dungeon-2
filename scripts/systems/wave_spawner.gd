class_name WaveSpawner
extends RefCounted

## Builds the deterministic hero party for a level (§10 PLAN.md).
##
## L1-L5 stay scripted onboarding + boss waves. From L6 the non-boss slots are
## drawn from the §10 rarity table, seeded from the run seed + level, so the
## same run always faces the same party and a new seed rerolls it. L16-L19 mark
## a seeded share of the non-boss heroes as elites: +10 detect and an "Elite"
## name prefix. Opt-in endless waves are separate: six seeded non-boss heroes
## with compounding +10% HP/ATK per level above 20. The wave lives here (not in
## GameState) so composition changes stay in one place.

const MIN_LEVEL: int = 1
const MAX_LEVEL: int = HeroState.MAX_LEVEL

## L1-L5 scripted: onboarding beats plus the L5 boss. A normal entry picks an
## archetype id; a boss entry adds the §10 multipliers and skips the level scalar.
const SCRIPTED_WAVES: Dictionary = {
	1: [{"id": "h1"}, {"id": "h1"}],
	2: [{"id": "h1"}, {"id": "h1"}, {"id": "h1"}],
	3: [{"id": "h5"}, {"id": "h1"}],
	4: [{"id": "h2"}, {"id": "h1"}, {"id": "h1"}],
	5: [
		{"id": "h1", "boss": true, "hp_multiplier": 3.0, "attack_multiplier": 2.0},
		{"id": "h2"}, {"id": "h2"},
	],
}

## Total party size per level, boss included (§10 party table).
const PARTY_SIZES: Dictionary = {
	6: 3, 7: 4, 8: 5, 9: 5, 10: 5,
	11: 5, 12: 5, 13: 6, 14: 6, 15: 6,
	16: 6, 17: 7, 18: 7, 19: 7, 20: 7,
}

## Bosses on 10/15/20; L5 is scripted above. Bosses replace the level scalar.
const BOSSES: Dictionary = {
	10: {"id": HeroState.WIZARD, "hp_multiplier": 2.0, "attack_multiplier": 2.0},
	15: {"id": HeroState.DWARF, "hp_multiplier": 4.0, "attack_multiplier": 1.0},
	20: {
		"id": HeroState.FIGHTER, "hp_multiplier": 4.5,
		"attack_multiplier": 4.5, "title": "Fighter Final Boss",
	},
}


## True for the regular boss waves: the scripted L5 boss plus L10/L15/L20.
## Endless levels are never boss waves.
static func is_boss_level(level: int) -> bool:
	if BOSSES.has(level):
		return true
	for entry in SCRIPTED_WAVES.get(level, []):
		if bool(entry.get("boss", false)):
			return true
	return false


## §10 archetype rarity weights for seeded draws. The five original rows sum to
## 100; Turtle Knight adds 10 eligible weight from L12 on (flagged weight).
const RARITY_TABLE: Array = [
	{"id": HeroState.PEASANT, "weight": 20},
	{"id": HeroState.FIGHTER, "weight": 30},
	{"id": HeroState.WIZARD, "weight": 20},
	{"id": HeroState.CLERIC, "weight": 20},
	{"id": HeroState.DWARF, "weight": 10},
	{
		"id": HeroState.TURTLE_KNIGHT, "weight": 10,
		"min_level": 12,
	},
]
const RARITY_TOTAL: int = 100
const TURTLE_KNIGHT_START_LEVEL: int = 12

## L16-L19 elite variants: a seeded 25% of non-boss heroes gain +10 detect.
## These numbers are the first implementation, flagged for confirmation.
const ELITE_START_LEVEL: int = 16
const ELITE_LAST_LEVEL: int = 19
const ELITE_CHANCE_PERCENT: int = 25
const ELITE_DETECT_BONUS: float = 0.10

## Endless mode: six random non-boss heroes per wave, no bosses or elites, with
## the L20 statline as the baseline and compounding +10% per level (§10).
const ENDLESS_PARTY_SIZE: int = 6
const ENDLESS_SEED_SALT: int = 0xEA5E


## Returns a fresh party for [param level], clamped to the 20-level run. The
## same [param run_seed] + level always yields the same party; L6+ ignore the
## scripted table and draw from [constant RARITY_TABLE].
static func spawn_for_level(level: int, run_seed: int = 0) -> Array[HeroState]:
	var clamped_level: int = clampi(level, MIN_LEVEL, MAX_LEVEL)
	if SCRIPTED_WAVES.has(clamped_level):
		return _scripted_wave(clamped_level)
	var rng := RandomNumberGenerator.new()
	rng.seed = (run_seed * 2654435761) ^ (clamped_level * 19349663) ^ 0x7A5E
	var wave: Array[HeroState] = []
	var party_size: int = int(PARTY_SIZES.get(clamped_level, 3))
	if BOSSES.has(clamped_level):
		var boss_data: Dictionary = BOSSES[clamped_level]
		wave.append(HeroState.boss(
			str(boss_data["id"]),
			clamped_level,
			float(boss_data.get("hp_multiplier", 1.0)),
			float(boss_data.get("attack_multiplier", 1.0)),
			str(boss_data.get("title", ""))
		))
	while wave.size() < party_size:
		var hero := HeroState.archetype(_draw_archetype(rng, clamped_level), clamped_level)
		_maybe_make_elite(hero, rng)
		wave.append(hero)
	return wave


## Endless waves start at L21 on the victory screen and keep climbing. They use
## the same §10 rarity table as L6+ but always field six heroes, never a boss or
## an elite. The seed still binds run + level, so explicit seeds replay exactly.
static func spawn_endless(level: int, run_seed: int = 0) -> Array[HeroState]:
	var endless_level: int = maxi(level, MAX_LEVEL + 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = (
		(run_seed * 2654435761)
		^ (endless_level * 19349663)
		^ ENDLESS_SEED_SALT
	)
	var wave: Array[HeroState] = []
	for _index in ENDLESS_PARTY_SIZE:
		var hero := HeroState.archetype(_draw_archetype(rng, endless_level), MAX_LEVEL)
		HeroState.apply_endless_scale(hero, endless_level)
		wave.append(hero)
	return wave


static func _scripted_wave(level: int) -> Array[HeroState]:
	var entries: Array = SCRIPTED_WAVES[level]
	var wave: Array[HeroState] = []
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		var def_id: String = str(entry.get("id", HeroState.PEASANT))
		if bool(entry.get("boss", false)):
			wave.append(HeroState.boss(
				def_id,
				level,
				float(entry.get("hp_multiplier", 1.0)),
				float(entry.get("attack_multiplier", 1.0)),
				str(entry.get("title", ""))
			))
		else:
			wave.append(HeroState.archetype(def_id, level))
	return wave


## One weighted draw from the §10 rarity table. A row's `min_level` gates it,
## so Turtle Knight only enters the pool at L12; endless waves inherit the gate.
static func _draw_archetype(rng: RandomNumberGenerator, level: int) -> String:
	var weights: Array[int] = []
	var total: int = 0
	for raw_row in RARITY_TABLE:
		var row: Dictionary = raw_row
		if level < int(row.get("min_level", MIN_LEVEL)):
			weights.append(0)
			continue
		var weight: int = int(row["weight"])
		weights.append(weight)
		total += weight
	if total <= 0:
		return HeroState.PEASANT
	var roll: int = rng.randi_range(1, total)
	var cumulative: int = 0
	for index in weights.size():
		cumulative += weights[index]
		if roll <= cumulative:
			return str((RARITY_TABLE[index] as Dictionary)["id"])
	return HeroState.PEASANT


static func _maybe_make_elite(hero: HeroState, rng: RandomNumberGenerator) -> void:
	if hero.level < ELITE_START_LEVEL or hero.level > ELITE_LAST_LEVEL:
		return
	if rng.randi_range(1, 100) > ELITE_CHANCE_PERCENT:
		return
	hero.elite = true
	hero.display_name = "Elite %s" % hero.display_name
	hero.detect = minf(1.0, hero.detect + ELITE_DETECT_BONUS)
