class_name LootSystem
extends RefCounted

## Hoard economy (§6 PLAN.md). A looting hero takes `5g x hero level`; a downed
## hero pays the kill bounty back into the same pile. The bounty stays
## `10g x hero level` through L7, then `10g x 7 + 5g x (L - 7)` from L8
## (first-pass retune after a human playtest, flagged §17). The Hoard is the gold pool, so
## both are normal run spends/earns and emit `gold_changed`.

var theft_per_hero_level: int
var bounty_per_hero_level: int
var bounty_reduced_from_level: int
var late_bounty_per_hero_level: int


func _init(
	p_theft_per_hero_level: int,
	p_bounty_per_hero_level: int,
	p_bounty_reduced_from_level: int = 8,
	p_late_bounty_per_hero_level: int = 5
) -> void:
	theft_per_hero_level = maxi(0, p_theft_per_hero_level)
	bounty_per_hero_level = maxi(0, p_bounty_per_hero_level)
	bounty_reduced_from_level = maxi(1, p_bounty_reduced_from_level)
	late_bounty_per_hero_level = maxi(0, p_late_bounty_per_hero_level)


func theft_for(level: int) -> int:
	return theft_per_hero_level * maxi(0, level)


func bounty_for(level: int) -> int:
	var safe_level: int = maxi(0, level)
	var full_rate_last_level: int = bounty_reduced_from_level - 1
	var full_rate_levels: int = mini(safe_level, full_rate_last_level)
	var late_levels: int = maxi(0, safe_level - full_rate_last_level)
	return bounty_per_hero_level * full_rate_levels \
		+ late_bounty_per_hero_level * late_levels


## Takes the hero's share from [param run] and returns the amount stolen.
func steal(run: DungeonRun, level: int) -> int:
	if run == null:
		return 0
	var amount: int = theft_for(level)
	if run.endless:
		amount *= 2
	amount = mini(amount, run.gold)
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
