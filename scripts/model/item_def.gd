class_name ItemDef
extends RefCounted

## Immutable monster-equipment row (§8 PLAN.md), parsed once by [DataDB].
##
## Items ride on a monster, one per monster. Hero bait bends routing; the other
## three are stat multipliers applied when the item is equipped.

const EFFECT_HERO_BAIT: String = "hero_bait"
const EFFECT_ATTACK_MULT: String = "attack_mult"
const EFFECT_INTERVAL_MULT: String = "attack_interval_mult"
const EFFECT_MAX_HP_MULT: String = "max_hp_mult"
## Raises combat target priority for the wearer (heroes prefer this monster).
const EFFECT_COMBAT_LURE: String = "combat_lure"

var id: String = ""
var display_name: String = ""
var price: int = 0
var effect: String = EFFECT_HERO_BAIT
var value: float = 0.0
var trait_text: String = ""


static func from_dict(data: Dictionary) -> ItemDef:
	var item := ItemDef.new()
	item.id = str(data.get("id", ""))
	item.display_name = str(data.get("name", ""))
	item.price = int(data.get("price", 0))
	item.effect = str(data.get("effect", EFFECT_HERO_BAIT))
	item.value = float(data.get("value", 0.0))
	item.trait_text = str(data.get("trait", ""))
	return item
