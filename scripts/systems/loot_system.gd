class_name LootSystem
extends RefCounted

## Hoard economy (§6 PLAN.md). A looting hero takes `5g x hero level`; a downed
## hero pays a `10g x hero level` kill bounty back into the same pile. The Hoard
## is the gold pool, so both are normal run spends/earns and emit `gold_changed`.

var theft_per_hero_level: int
var bounty_per_hero_level: int


func _init(p_theft_per_hero_level: int, p_bounty_per_hero_level: int) -> void:
	theft_per_hero_level = maxi(0, p_theft_per_hero_level)
	bounty_per_hero_level = maxi(0, p_bounty_per_hero_level)


func theft_for(level: int) -> int:
	return theft_per_hero_level * maxi(0, level)


func bounty_for(level: int) -> int:
	return bounty_per_hero_level * maxi(0, level)


## Takes the hero's share from [param run] and returns the amount stolen.
func steal(run: DungeonRun, level: int) -> int:
	if run == null:
		return 0
	var amount: int = mini(theft_for(level), run.gold)
	if amount <= 0:
		return 0
	if not run.spend(amount):
		return 0
	return amount


## Pays the kill bounty for a downed hero and returns the amount earned.
func pay_bounty(run: DungeonRun, level: int) -> int:
	if run == null:
		return 0
	var amount: int = bounty_for(level)
	if amount <= 0:
		return 0
	run.earn(amount)
	return amount
