class_name EggDef
extends RefCounted

## One row of the single depth-weighted egg pool (§7 PLAN.md), parsed once by
## [DataDB].
##
## The row names the monster the egg hatches into, the level at which the row
## enters the offer pool, its relative weight there, and how many completed
## raids the egg needs. Prices are derived from the monster roster at load time
## (economy.egg_price_percent of the monster's cost), so the data file never
## duplicates roster prices.

var id: String = ""
var display_name: String = ""
var monster_id: String = ""
var monster_name: String = ""
var price: int = 0
var incubation_raids: int = 1
var min_level: int = 1
var weight: int = 1
var trait_text: String = ""
## Eggs are fragile but not free: half the hatch monster's base HP, rounded to
## nearest and floored at 5 so late-game eggs still take a couple of hits.
var hatch_hp: int = 5


static func from_dict(data: Dictionary, monster: MonsterDef, p_price: int) -> EggDef:
	var egg := EggDef.new()
	egg.monster_id = str(data.get("monster", ""))
	egg.id = "%s_egg" % egg.monster_id
	egg.monster_name = monster.display_name if monster != null else egg.monster_id
	egg.display_name = "%s Egg" % egg.monster_name
	egg.price = p_price
	egg.incubation_raids = int(data.get("incubation_raids", 1))
	egg.min_level = int(data.get("min_level", 1))
	egg.weight = int(data.get("weight", 1))
	egg.trait_text = monster.trait_text if monster != null else ""
	if monster != null:
		egg.hatch_hp = maxi(5, roundi(float(monster.max_hp) * 0.5))
	return egg


## True when this row belongs to the offer pool at [param level]. Deeper waves
## widen the pool; there is no separate rare-egg table.
func is_offered_at(level: int) -> bool:
	return min_level <= level


func raids_text() -> String:
	return "%d raid" % incubation_raids if incubation_raids == 1 else "%d raids" % incubation_raids
