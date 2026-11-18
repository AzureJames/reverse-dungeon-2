class_name SoulVault
extends RefCounted

## Session-wide Souls unlock state (§11 PLAN.md). Purchases are kept outside
## [DungeonRun] so a fresh run keeps its options while resetting gold/level.

var purchased: Dictionary = {}
var _defs: Dictionary = {}


func _init(p_defs: Dictionary = {}) -> void:
	_defs = p_defs.duplicate()


## Unlock defs keyed by id, for store cards and tests.
func defs() -> Dictionary:
	return _defs


func is_unlocked(unlock_id: String) -> bool:
	return purchased.has(unlock_id)


## True when a content row needs no unlock or its Souls option is owned.
func is_content_unlocked(kind: String, ref_id: String) -> bool:
	for unlock_id in _defs:
		var def: SoulUnlockDef = _defs[unlock_id] as SoulUnlockDef
		if def == null or def.kind != kind or def.ref_id != ref_id:
			continue
		return purchased.has(unlock_id)
	return true


## Records a purchase. Caller owns the Souls spend and affordability check.
func unlock(unlock_id: String) -> bool:
	if not _defs.has(unlock_id) or purchased.has(unlock_id):
		return false
	purchased[unlock_id] = true
	return true
