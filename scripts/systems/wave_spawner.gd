class_name WaveSpawner
extends RefCounted

## Builds the deterministic hero party for a level (§10 PLAN.md).
##
## L1-L5 are the scripted onboarding + boss waves from the design table. L6-20
## preview the table's party sizes with fixed picks; the seeded archetype roll
## and elite variants still arrive with the run loop in M7. The wave lives here
## (not in GameState) so composition changes stay in one place.

const MIN_LEVEL: int = 1
const MAX_LEVEL: int = HeroState.MAX_LEVEL

## One array of entries per level. A normal entry picks an archetype id; a boss
## entry adds the §10 multipliers and is built without the level scalar.
const WAVES: Dictionary = {
	1: [{"id": "h1"}, {"id": "h1"}],
	2: [{"id": "h1"}, {"id": "h1"}, {"id": "h1"}],
	3: [{"id": "h5"}, {"id": "h1"}],
	4: [{"id": "h2"}, {"id": "h1"}, {"id": "h1"}],
	5: [
		{"id": "h1", "boss": true, "hp_multiplier": 3.0, "attack_multiplier": 2.0},
		{"id": "h2"}, {"id": "h2"},
	],
	6: [{"id": "h3"}, {"id": "h4"}, {"id": "h2"}],
	7: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}],
	8: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h1"}],
	9: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h2"}],
	10: [
		{"id": "h2", "boss": true, "hp_multiplier": 2.0, "attack_multiplier": 2.0},
		{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"},
	],
	11: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h1"}],
	12: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h2"}],
	13: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h1"}, {"id": "h2"}],
	14: [{"id": "h5"}, {"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h1"}],
	15: [
		{"id": "h5", "boss": true, "hp_multiplier": 4.0, "attack_multiplier": 1.0},
		{"id": "h2"}, {"id": "h3"}, {"id": "h4"}, {"id": "h5"}, {"id": "h1"},
	],
	16: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h2"}, {"id": "h1"}],
	17: [{"id": "h5"}, {"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h1"}, {"id": "h2"}],
	18: [{"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h2"}, {"id": "h1"}, {"id": "h3"}],
	19: [{"id": "h5"}, {"id": "h5"}, {"id": "h3"}, {"id": "h4"}, {"id": "h2"}, {"id": "h2"}, {"id": "h1"}],
	20: [
		{
			"id": "h3", "boss": true, "hp_multiplier": 3.0,
			"attack_multiplier": 3.0, "title": "Wizard Final Boss",
		},
		{"id": "h5"}, {"id": "h5"}, {"id": "h4"}, {"id": "h2"}, {"id": "h2"}, {"id": "h1"},
	],
}


## Returns a fresh party for [param level], clamped to the 20-level run.
static func spawn_for_level(level: int) -> Array[HeroState]:
	var clamped_level: int = clampi(level, MIN_LEVEL, MAX_LEVEL)
	var entries: Array = WAVES.get(clamped_level, WAVES[MIN_LEVEL])
	var wave: Array[HeroState] = []
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		var def_id: String = str(entry.get("id", HeroState.PEASANT))
		if bool(entry.get("boss", false)):
			wave.append(HeroState.boss(
				def_id,
				clamped_level,
				float(entry.get("hp_multiplier", 1.0)),
				float(entry.get("attack_multiplier", 1.0)),
				str(entry.get("title", ""))
			))
		else:
			wave.append(HeroState.archetype(def_id, clamped_level))
	return wave
