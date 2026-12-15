class_name ItemDef
extends RefCounted

## Immutable monster-equipment row (§8 PLAN.md), parsed once by [DataDB].
##
## Items ride on a monster, one per monster. Hero bait bends routing; stat
## multipliers apply when equipped. `effects` supports multi-effect (cursed) items.

const EFFECT_HERO_BAIT: String = "hero_bait"
const EFFECT_ATTACK_MULT: String = "attack_mult"
const EFFECT_INTERVAL_MULT: String = "attack_interval_mult"
const EFFECT_MAX_HP_MULT: String = "max_hp_mult"
## Raises combat target priority for the wearer (heroes prefer this monster).
const EFFECT_COMBAT_LURE: String = "combat_lure"
const EFFECT_REGEN_FLAT: String = "regen_flat"
const EFFECT_REGEN_MULT: String = "regen_mult"
const EFFECT_LIFESTEAL: String = "lifesteal"
const EFFECT_AOE_BASIC: String = "aoe_basic"
const EFFECT_DOUBLE_ULT: String = "double_ult"

var id: String = ""
var display_name: String = ""
var price: int = 0
var effect: String = EFFECT_HERO_BAIT
var value: float = 0.0
var effects: Array[Dictionary] = []
var trait_text: String = ""


static func from_dict(data: Dictionary) -> ItemDef:
	var item := ItemDef.new()
	item.id = str(data.get("id", ""))
	item.display_name = str(data.get("name", ""))
	item.price = int(data.get("price", 0))
	item.trait_text = str(data.get("trait", ""))
	var raw_effects: Variant = data.get("effects", null)
	if raw_effects is Array:
		for raw in raw_effects as Array:
			if raw is Dictionary:
				var entry: Dictionary = (raw as Dictionary).duplicate(true)
				entry["effect"] = str(entry.get("effect", ""))
				entry["value"] = float(entry.get("value", 0.0))
				item.effects.append(entry)
	elif not str(data.get("effect", "")).is_empty():
		item.effects.append({
			"effect": str(data.get("effect", EFFECT_HERO_BAIT)),
			"value": float(data.get("value", 0.0)),
		})
	if item.effects.is_empty():
		item.effects.append({"effect": EFFECT_HERO_BAIT, "value": 0.0})
	var first: Dictionary = item.effects[0]
	item.effect = str(first.get("effect", EFFECT_HERO_BAIT))
	item.value = float(first.get("value", 0.0))
	return item


func has_effect(effect: String) -> bool:
	for entry in effects:
		if str(entry.get("effect", "")) == effect:
			return true
	return false


func effect_value(effect: String, default_value: float = 0.0) -> float:
	for entry in effects:
		if str(entry.get("effect", "")) == effect:
			return float(entry.get("value", default_value))
	return default_value
