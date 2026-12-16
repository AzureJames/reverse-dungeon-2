class_name SoulUnlockDef
extends RefCounted

## One Souls-vault option (§11 PLAN.md). Unlocks are session-wide choices that
## add store stock; they never change existing unit stats or prices.

const KIND_MONSTER: String = "monster"
const KIND_TRAP: String = "trap"
const KIND_ITEM: String = "item"

var id: String = ""
var kind: String = ""
var ref_id: String = ""
var display_name: String = ""
var cost: int = 0
var subtitle_text: String = ""


static func from_dict(data: Dictionary) -> SoulUnlockDef:
	var unlock := SoulUnlockDef.new()
	unlock.id = str(data.get("id", ""))
	unlock.kind = str(data.get("kind", ""))
	unlock.ref_id = str(data.get("ref_id", ""))
	unlock.display_name = str(data.get("name", ""))
	unlock.cost = int(data.get("cost", 0))
	unlock.subtitle_text = str(data.get("subtitle", ""))
	return unlock
