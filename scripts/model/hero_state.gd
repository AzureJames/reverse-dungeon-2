class_name HeroState
extends RefCounted

## One hero instance in a raid. The base Â§10 archetype statline lives in
## [constant ARCHETYPES]; level scaling is applied at spawn (HP and ATK only),
## never mid-raid. Non-bosses get the Â§10 level scalar times a tier multiplier;
## bosses replace the level scalar with the Â§10 table multipliers and then get
## the same tier multiplier plus a global +30% HP / +15% ATK boss buff on top
## (all first-pass numbers, flagged Â§17).

enum State { SPAWN, ADVANCE, FIGHT, FLEE, FETCH_KEY, LOOT, EXIT, DOWNED }
## Monster and egg instance ids both start at 1, so targeting carries its kind.
enum TargetKind { NONE, MONSTER, EGG }

const MAX_LEVEL: int = 20
## L1-3 are the onboarding window: base stats, no level scalar (Â§6.2).
const ONBOARDING_LAST_LEVEL: int = 3
const SCALE_PER_LEVEL: float = 0.08
## Additional HP/ATK multipliers layered on the level scalar after a human
## playtest. L10 shares L6-9's early step (flagged for confirmation Â§17); from
## L11 the multiplier ramps smoothly by 4% per level instead of jumping to a
## 50%/75% late wall. L20 lands at Ã—1.50.
const TIER_EARLY_LAST_LEVEL: int = 10
const TIER_EARLY_MULTIPLIER: float = 1.10
const TIER_RAMP_PER_LEVEL: float = 0.04
## Endless waves keep the L20 statline as their baseline, then compound by 11%
## per level above 20. Rewards never use this multiplier (Â§10, Â§11).
const ENDLESS_SCALE_PER_LEVEL: float = 1.11
## Levels 1-10 field 10% weaker enemies (HP and ATK) as a separate difficulty
## trim on top of the level scalar. Turtle Knight is exempt (and only appears at
## L12+ anyway). Flagged tuning.
const EARLY_WEAKEN_LAST_LEVEL: int = 10
const EARLY_WEAKEN_MULTIPLIER: float = 0.90
## Global boss tuning layered on every boss's final HP/ATK, after the Â§10 table
## multipliers, tier, and early weaken. A flat buff keeps the per-boss tables as
## design baselines. Flagged tuning.
const BOSS_HP_BUFF: float = 1.30
const BOSS_ATTACK_BUFF: float = 1.15

const PEASANT: String = "h1"
const FIGHTER: String = "h2"
const WIZARD: String = "h3"
const CLERIC: String = "h4"
const DWARF: String = "h5"
const TURTLE_KNIGHT: String = "h6"

## Per-archetype pathing strategy (Â§10 PLAN.md). `avoid` walks the cheap
## empty/trap route around guards, `seek` charges monster rooms, `random` takes a
## seeded random route, and `follow` copies a party member's route (falling back
## to a random route when it is alone).
const STRATEGY_AVOID: String = "avoid"
const STRATEGY_SEEK: String = "seek"
const STRATEGY_RANDOM: String = "random"
const STRATEGY_FOLLOW: String = "follow"

## Â§10 base statlines, keyed by def id. `attack_interval` is seconds between
## attacks, `speed` is tiles/second, `detect` is a probability, and `path` is
## the routing strategy above.
#hero stat archetypes are here hero.stat heroes.st
const ARCHETYPES: Dictionary = {
	"h1": {
		"name": "Peasant", "role": "fodder", "hp": 20, "attack": 2,
		"attack_interval": 1.2, "speed": 3.7, "greed": 1.0, "detect": 0.01,
		"path": STRATEGY_RANDOM,
	},
	"h2": {
		"name": "Fighter", "role": "bruiser", "hp": 45, "attack": 5,
		"attack_interval": 1.0, "speed": 3.7, "greed": 1.0, "detect": 0.01,
		"path": STRATEGY_SEEK,
	},
	"h3": {
		"name": "Wizard", "role": "glass_cannon", "hp": 18, "attack": 10,
		"attack_interval": 0.7, "speed": 3.7, "greed": 1.0, "detect": 0.10,
		"path": STRATEGY_RANDOM, "ranged": true,
	},
	"h4": {
		"name": "Cleric", "role": "healer", "hp": 30, "attack": 5,
		"attack_interval": 0.7, "speed": 3.7, "greed": 1.0, "detect": 0.01,
		"path": STRATEGY_FOLLOW,
	},
	"h5": {
		"name": "Dwarf", "role": "tank", "hp": 65, "attack": 4,
		"attack_interval": 0.8, "speed": 3.7, "greed": 1.0, "detect": 0.65,
		"path": STRATEGY_AVOID,
	},
	## Turtle Knight joins the random pool at L12. Armor is a percent (Â§16.2);
	## the first-pass HP/ATK/interval line is flagged tuning, the 65 armor is not.
	"h6": {
		"name": "Turtle Knight", "role": "tank", "hp": 80, "attack": 5,
		"attack_interval": 1.0, "speed": 3.5, "greed": 1.0, "detect": 0.05,
		"path": STRATEGY_AVOID, "armor": 65, "pierce": false,
	},
}

var id: int = 0
var def_id: String = ""
var display_name: String = ""
var role: String = ""
var level: int = 1
## Levels beyond 20 in opt-in endless mode; zero for the regular 20-level run.
var endless_depth: int = 0
var max_hp: int = 0
var hp: int = 0
var attack: int = 0
var attack_interval_s: float = 1.0
var speed_tiles: float = 3.0
var greed: float = 1.0
var detect: float = 0.0
var is_boss: bool = false
## L16-L19 seeded elite variant: +detect and an "Elite" name prefix (Â§10).
var elite: bool = false
## Base combat fields (Â§16.2). Armor is a 0-100 percent reduction and `pierce`
## ignores it; both are copied from the archetype row and always apply. The
## `base_*` copies let an optional module override restore them between raids.
var armor: int = 0
var pierce: bool = false
var base_armor: int = 0
var base_pierce: bool = false
## Ranged attackers can hit anywhere in the same room; melee need to be close.
var ranged: bool = false

## Routing strategy copied from the archetype row at spawn (Â§10).
var path_strategy: String = STRATEGY_AVOID

## Current room and room-by-room route (Entrance -> Hoard for M1/M2).
var room_id: int = -1
var prev_room_id: int = -1
var route: Array[int] = []
var route_index: int = 0
var position_px: Vector2 = Vector2.ZERO
var state: int = State.SPAWN
## True while the hero is walking back to the Key Room; [method RaidSim._fight]
## returns to FETCH_KEY after clearing a room instead of ADVANCE.
var fetching_key: bool = false
## Number of times this hero has tried the lock (wizards only, Â§4.1).
var lock_attempts: int = 0

## Fog-of-knowledge (Option B, 1-room peek): rooms this hero has seen (entered or
## peeked through an adjacent corridor) and rooms actually visited. Never grants
## global Hoard knowledge until the Hoard is peeked/entered.
var seen_rooms: Dictionary = {}
var visited_rooms: Dictionary = {}

## Combat state owned by [RaidSim]. The id is interpreted through
## [member target_kind] because guards and eggs share the id sequence.
var target_unit_id: int = 0
var target_kind: int = TargetKind.NONE
var attack_cooldown_ticks: int = 0
var kills: int = 0
## Softlock guard: after many heal actions a cleric attacks instead.
var heal_actions: int = 0
const MAX_HEAL_ACTIONS: int = 40

## Gold this hero took from the Hoard when it looted.
var theft_gold: int = 0


## Level-1 peasant statline. Kept as the small test helper used across the
## headless suites; [method archetype] is the general factory.
static func peasant(p_level: int = 1) -> HeroState:
	return archetype(PEASANT, p_level)


## Builds one hero from its Â§10 base statline. [param p_level] applies the
## onboarding scalar, tier multiplier, and the L1-10 weaken trim to HP and ATK;
## attack speed, move speed, and detect never scale (Â§10). [param apply_weaken]
## is false when building an unscaled base (the boss factory does this so the
## weaken only lands on the boss's own level, not L1's).
static func archetype(
	def_id: String, p_level: int = 1, apply_weaken: bool = true
) -> HeroState:
	var clamped_level: int = clampi(p_level, 1, MAX_LEVEL)
	var stats: Dictionary = ARCHETYPES.get(def_id, {})
	if stats.is_empty():
		push_error("HeroState: unknown archetype '%s'." % def_id)
		def_id = PEASANT
		stats = ARCHETYPES[PEASANT]
	var scale: float = scale_for(clamped_level)
	var weaken: float = early_weaken_for(clamped_level) if apply_weaken else 1.0
	if def_id == TURTLE_KNIGHT:
		weaken = 1.0
	var hero := HeroState.new()
	hero.def_id = def_id
	hero.display_name = str(stats["name"])
	hero.role = str(stats["role"])
	hero.level = clamped_level
	hero.max_hp = maxi(1, roundi(float(stats["hp"]) * scale * weaken))
	hero.hp = hero.max_hp
	hero.attack = maxi(1, roundi(float(stats["attack"]) * scale * weaken))
	hero.attack_interval_s = float(stats["attack_interval"])
	hero.speed_tiles = float(stats["speed"])
	hero.greed = float(stats["greed"])
	hero.detect = float(stats["detect"])
	hero.path_strategy = str(stats.get("path", STRATEGY_AVOID))
	hero.armor = clampi(int(stats.get("armor", 0)), 0, 100)
	hero.pierce = bool(stats.get("pierce", false))
	hero.base_armor = hero.armor
	hero.base_pierce = hero.pierce
	hero.ranged = bool(stats.get("ranged", false))
	return hero


## Builds a named boss from an archetype. Bosses use the base statline times
## their table multipliers instead of the level scalar, then take the level's
## tier multiplier and the global boss buff on top (Â§10, flagged Â§17);
## `p_level` still drives theft and bounty.
static func boss(
	def_id: String,
	p_level: int,
	hp_multiplier: float,
	attack_multiplier: float,
	title: String = ""
) -> HeroState:
	var hero := archetype(def_id, 1, false)
	hero.level = clampi(p_level, 1, MAX_LEVEL)
	hero.is_boss = true
	hero.display_name = title if not title.is_empty() else "%s Boss" % hero.display_name
	var tier: float = tier_multiplier_for(hero.level)
	var weaken: float = 1.0
	if def_id != TURTLE_KNIGHT:
		weaken = early_weaken_for(hero.level)
	hero.max_hp = maxi(1, roundi(
		float(hero.max_hp) * hp_multiplier * tier * weaken * BOSS_HP_BUFF
	))
	hero.hp = hero.max_hp
	hero.attack = maxi(1, roundi(
		float(hero.attack) * attack_multiplier * tier * weaken * BOSS_ATTACK_BUFF
	))
	return hero


## HP/ATK multiplier for a level: 1.0 through L3, then +8% per level from L4,
## times the retuned tier multiplier from L6 on (first pass, flagged Â§17).
static func scale_for(p_level: int) -> float:
	var clamped_level: int = clampi(p_level, 1, MAX_LEVEL)
	if clamped_level <= ONBOARDING_LAST_LEVEL:
		return 1.0
	var base_scale: float = 1.0 + SCALE_PER_LEVEL * float(clamped_level - ONBOARDING_LAST_LEVEL)
	return base_scale * tier_multiplier_for(clamped_level)


## Extra HP/ATK multiplier layered on the base level scalar. L1-5 stay at 1.0,
## L6-10 take the +10% step, then L11-20 ramp by 4% per level up to Ã—1.50. This
## replaces the old 1.10 / 1.50 / 1.75 step wall (flagged Â§17: the ramp replaces
## those bands, but the L10 grouping and boss-after-table application remain).
static func tier_multiplier_for(p_level: int) -> float:
	var clamped_level: int = clampi(p_level, 1, MAX_LEVEL)
	if clamped_level <= 5:
		return 1.0
	if clamped_level <= TIER_EARLY_LAST_LEVEL:
		return TIER_EARLY_MULTIPLIER
	return TIER_EARLY_MULTIPLIER + TIER_RAMP_PER_LEVEL * float(
		clamped_level - TIER_EARLY_LAST_LEVEL
	)


## HP/ATK trim applied on top of the level scalar for the early game. Levels
## 1-10 field 10% weaker enemies; L11+ are unaffected. Turtle Knight is exempt
## at the call sites because it never appears before L12.
static func early_weaken_for(p_level: int) -> float:
	var clamped_level: int = clampi(p_level, 1, MAX_LEVEL)
	if clamped_level <= EARLY_WEAKEN_LAST_LEVEL:
		return EARLY_WEAKEN_MULTIPLIER
	return 1.0


## Compounding HP/ATK multiplier for endless levels. L20 is the 1.0 baseline;
## L21 pays 1.11, L22 1.2321, and so on. Regular levels are unaffected.
static func endless_scale_for(p_level: int) -> float:
	if p_level <= MAX_LEVEL:
		return 1.0
	return pow(ENDLESS_SCALE_PER_LEVEL, float(p_level - MAX_LEVEL))


## Applies [method endless_scale_for] to a hero already built at L20. Kept as a
## separate step so the regular archetype/boss factories stay capped at 20.
static func apply_endless_scale(hero: HeroState, p_level: int) -> void:
	if hero == null or p_level <= MAX_LEVEL:
		return
	hero.level = p_level
	hero.endless_depth = p_level - MAX_LEVEL
	var multiplier: float = endless_scale_for(p_level)
	hero.max_hp = maxi(1, roundi(float(hero.max_hp) * multiplier))
	hero.hp = hero.max_hp
	hero.attack = maxi(1, roundi(float(hero.attack) * multiplier))


## Level used for bounty/theft/Souls. Endless heroes keep climbing in stats but
## all rewards stay at their L20 values (Â§6, Â§11).
func reward_level() -> int:
	return mini(level, MAX_LEVEL)


func is_alive() -> bool:
	return state != State.DOWNED and hp > 0


func is_active() -> bool:
	return state != State.EXIT and state != State.DOWNED


## Clerics swap a regular attack for a flat heal when a non-cleric ally shares
## their room (Â§10). Bosses inherit this through their archetype id.
func is_cleric() -> bool:
	return def_id == CLERIC


## Applies healing and returns the HP actually restored, capped at max HP.
## Downed heroes never heal; this mirrors [method take_damage]'s guard.
func apply_heal(amount: int) -> int:
	if not is_alive() or amount <= 0:
		return 0
	var before: int = hp
	hp = mini(max_hp, hp + amount)
	return hp - before


## Applies damage and returns true when this hit downs the hero.
func take_damage(amount: int) -> bool:
	if not is_alive() or amount <= 0:
		return false
	hp = maxi(0, hp - amount)
	if hp > 0:
		return false
	state = State.DOWNED
	return true
