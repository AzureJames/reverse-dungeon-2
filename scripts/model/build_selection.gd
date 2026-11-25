class_name BuildSelection
extends RefCounted

## One BUILD stock pick, shared by the controller and its HUD mirror. The
## controller still exposes its primitive `selected_*` fields for existing
## callers and tests; this object is the single value object behind them.

const NONE: String = ""
const MONSTER: String = "monster"
const TRAP: String = "trap"
const ITEM: String = "item"
const EGG: String = "egg"
const RESERVE: String = "reserve"
const LOCK: String = "lock"

var kind: String = NONE
var monster_id: String = ""
var trap_id: String = ""
var item_id: String = ""
var egg_id: String = ""
var reserve_id: int = -1


func clear() -> void:
	kind = NONE
	monster_id = ""
	trap_id = ""
	item_id = ""
	egg_id = ""
	reserve_id = -1


## Arms one stock card. Lock has no id; reserve id is passed as a string so a
## single call site can mirror every card kind.
func set_stock(p_kind: String, stock_id: String = "") -> void:
	clear()
	match p_kind:
		MONSTER:
			monster_id = stock_id
		TRAP:
			trap_id = stock_id
		ITEM:
			item_id = stock_id
		EGG:
			egg_id = stock_id
		LOCK:
			pass
		RESERVE:
			reserve_id = int(stock_id)
		_:
			return
	kind = p_kind


func set_reserve(monster_id: int) -> void:
	clear()
	kind = RESERVE
	reserve_id = monster_id


func stock_id() -> String:
	match kind:
		MONSTER:
			return monster_id
		TRAP:
			return trap_id
		ITEM:
			return item_id
		EGG:
			return egg_id
		RESERVE:
			return str(reserve_id)
	return ""
