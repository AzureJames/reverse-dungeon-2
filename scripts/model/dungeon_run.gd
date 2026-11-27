class_name DungeonRun
extends RefCounted

## Per-run mutable state (§5.2 CODE_PLAN.md). Gold is the Hoard: one pool for
## building and for what heroes steal (§6 PLAN.md).

signal gold_changed(gold: int)

const MAX_LEVEL: int = 20

var run_seed: int = 0
var level: int = 1
var gold: int = 0
## Meta-currency total carried across session runs by GameState.new_run().
var souls: int = 0
## Run totals reported by the balance harness; the flat Souls award ignores them.
var heroes_killed: int = 0
var monsters_spawned: int = 0


func _init(p_run_seed: int = 0, start_gold: int = 0) -> void:
	run_seed = p_run_seed
	gold = start_gold


## Moves to the next raid level after RESULTS, capped at the final boss level.
## Returns the new level.
func advance_level() -> int:
	level = mini(level + 1, MAX_LEVEL)
	return level


func can_afford(amount: int) -> bool:
	return amount >= 0 and gold >= amount


## Deducts [param amount] if affordable. Returns false and leaves gold unchanged
## otherwise.
func spend(amount: int) -> bool:
	if not can_afford(amount):
		return false
	gold -= amount
	gold_changed.emit(gold)
	return true


## Adds a positive amount (bounties, refunds). Ignores non-positive values.
func earn(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	gold_changed.emit(gold)
