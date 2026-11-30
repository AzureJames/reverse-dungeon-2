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


## Owned unlock ids, for debug save snapshots. Ids this session's data no longer
## offers are dropped so a stale save cannot resurrect a removed option.
func purchased_ids() -> Array[String]:
	var ids: Array[String] = []
	for unlock_id in purchased:
		var id: String = str(unlock_id)
		if _defs.has(id):
			ids.append(id)
	ids.sort()
	return ids


## Replaces the session's owned options with a saved snapshot. Used only by the
## debug LOAD button; data-defined defs still gate every purchase.
func restore_purchased(ids: Array) -> void:
	purchased.clear()
	for unlock_id in ids:
		var id: String = str(unlock_id)
		if _defs.has(id):
			purchased[id] = true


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
