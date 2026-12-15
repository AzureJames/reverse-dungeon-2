class_name MonsterDef
extends RefCounted

## Immutable monster roster row (§5 PLAN.md), parsed once by [DataDB].
##
## The base table is canonical: later combat modules may add optional fields,
## but they never rewrite these values (§16.2 PLAN.md).

var id: String = ""
var display_name: String = ""
var role: String = ""
var max_hp: int = 0
var attack: int = 0
var speed: String = ""
var attack_interval_s: float = 1.0
var trait_text: String = ""
var cost: int = 0
## Base combat fields (§16.2): armor is a 0-100 percent reduction and `pierce`
## ignores armor. Defaults are 0/false for every roster row that omits them.
var armor: int = 0
var pierce: bool = false
var egg_only: bool = false
var regen: float = 0.0
## Weak-ult monsters skip the circle phase; the timing bar still fires for
## every monster (§10 PLAN.md). Defaults to false (= double ult).
var single_ult: bool = false
## Innate hero lure (the Mimic's chest disguise): routes like a baited monster
## without consuming an item slot. Stronger than the bait item so Mimics are a
## real routing pull.
var draws_heroes: bool = false
## Ranged attackers can hit any target in the room; melee must be within a few px.
var ranged: bool = false
## Optional visual nudge: lowers the in-room HP bar by this many pixels.
var hp_bar_offset_y: float = 0.0
var desc: String = ""

## Slime-style growth: at the next build phase, a living instance that was
## alone in its room splits into a second copy (free, room cap permitting).
var splits_when_alone: bool = false

## Bat-style roaming: the instance leaves its lair during a raid and flies a
## random path through corridor-linked unlocked rooms (§5 PLAN.md).
var roams_between_rooms: bool = false


static func from_dict(data: Dictionary) -> MonsterDef:
	var monster := MonsterDef.new()
	monster.id = str(data.get("id", ""))
	monster.display_name = str(data.get("name", ""))
	monster.role = str(data.get("role", ""))
	monster.max_hp = int(data.get("hp", 0))
	monster.attack = int(data.get("attack", 0))
	monster.speed = str(data.get("speed", ""))
	monster.attack_interval_s = float(data.get("attack_interval", 1.0))
	monster.trait_text = str(data.get("trait", ""))
	monster.cost = int(data.get("cost", 0))
	monster.armor = clampi(int(data.get("armor", 0)), 0, 100)
	monster.pierce = bool(data.get("pierce", false))
	monster.egg_only = bool(data.get("egg_only", false))
	monster.splits_when_alone = bool(data.get("splits_when_alone", false))
	monster.roams_between_rooms = bool(data.get("roams_between_rooms", false))
	monster.regen = float(data.get("regen", 1.0))
	monster.single_ult = bool(data.get("single_ult", false))
	monster.draws_heroes = bool(data.get("draws_heroes", false))
	monster.ranged = bool(data.get("ranged", false))
	monster.hp_bar_offset_y = maxf(0.0, float(data.get("hp_bar_offset_y", 0.0)))
	monster.desc = str(data.get("desc", ""))
	return monster
