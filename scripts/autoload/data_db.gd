extends Node

## Boot-time JSON loader (§5.1 CODE_PLAN.md).
##
## Reads each file in [constant FILES] once, checks its schema version, and
## keeps the parsed tables private. Accessors return copies so systems cannot
## mutate the source data. Every problem is reported with the file and key.

const CombatModulesScript = preload("res://scripts/systems/combat_modules.gd")

const SCHEMA_VERSION: int = 1
const FILES: PackedStringArray = ["economy", "monsters", "traps", "items", "eggs", "souls"]
const REQUIRED_COSTS: PackedStringArray = ["corridor", "lock_and_key"]
const MONSTER_FIELDS: PackedStringArray = [
	"id", "name", "role", "hp", "attack", "speed", "attack_interval",
	"trait", "cost", "armor", "pierce", "egg_only", "splits_when_alone",
	"roams_between_rooms", "regen", "single_ult", "draws_heroes", "ranged",
	"hp_bar_offset_y", "desc"
]
const MONSTER_SPEEDS: PackedStringArray = ["slow", "med", "fast"]
const REQUIRED_MONSTER_ROLES: PackedStringArray = ["tank", "glass_cannon", "healer"]
const TRAP_FIELDS: PackedStringArray = [
	"id", "name", "target", "trigger", "damage", "damage_percent",
	"dot_per_second", "duration", "cooldown", "pierce", "undetectable",
	"double", "fog", "tier", "trait",
]
const TRAP_TARGETS: PackedStringArray = [TrapDef.TARGET_SINGLE, TrapDef.TARGET_ROOM]
const TRAP_TRIGGERS: PackedStringArray = [
	TrapDef.TRIGGER_STEP, TrapDef.TRIGGER_THRESHOLD, TrapDef.TRIGGER_PRESENCE,
]
const TRAP_TIERS: PackedStringArray = [TrapDef.TIER_CHEAP, TrapDef.TIER_MASTERWORK]
const ITEM_FIELDS: PackedStringArray = [
	"id", "name", "price", "effect", "value", "effects", "trait",
]
const ITEM_EFFECTS: PackedStringArray = [
	ItemDef.EFFECT_HERO_BAIT, ItemDef.EFFECT_ATTACK_MULT,
	ItemDef.EFFECT_INTERVAL_MULT, ItemDef.EFFECT_MAX_HP_MULT,
	ItemDef.EFFECT_COMBAT_LURE, ItemDef.EFFECT_REGEN_FLAT,
	ItemDef.EFFECT_REGEN_MULT, ItemDef.EFFECT_LIFESTEAL,
	ItemDef.EFFECT_AOE_BASIC, ItemDef.EFFECT_DOUBLE_ULT,
]
const EGG_FIELDS: PackedStringArray = [
	"monster", "incubation_raids",
]
const SOUL_FIELDS: PackedStringArray = [
	"id", "kind", "ref_id", "name", "cost", "subtitle",
]
const SOUL_KINDS: PackedStringArray = [
	SoulUnlockDef.KIND_MONSTER, SoulUnlockDef.KIND_TRAP, SoulUnlockDef.KIND_ITEM,
]
## Optional combat modules (§16.2). Data is always validated; the registry and
## armor bounds live in [CombatModules], so validation cannot drift from the
## per-run framework. Whether a module applies is still decided per run.
const COMBAT_MODULE_FIELDS: PackedStringArray = ["schema_version", "id", "hook", "armor", "pierce"]
const COMBAT_HOOKS: PackedStringArray = ["damage_calc", "speed_calc", "status_apply"]
const MIN_ARMOR: int = 0

var _tables: Dictionary = {}
var _monster_defs: Dictionary = {}
var _trap_defs: Dictionary = {}
var _item_defs: Dictionary = {}
var _egg_defs: Dictionary = {}
var _soul_unlock_defs: Dictionary = {}
var _combat_modules: Dictionary = {}
var _errors: PackedStringArray = []


func _init() -> void:
	_reload()


## Reads and validates every known data file. Safe to call again (tests).
func _reload() -> void:
	_tables.clear()
	_monster_defs.clear()
	_trap_defs.clear()
	_item_defs.clear()
	_egg_defs.clear()
	_soul_unlock_defs.clear()
	_combat_modules.clear()
	_errors.clear()
	for file_name in FILES:
		_load_table(file_name)
	for module_id in CombatModulesScript.ALL_MODULES:
		_load_combat_module(str(module_id))
	_validate_trap_costs()
	for message in _errors:
		push_error(message)


func _load_table(table_name: String) -> void:
	var path: String = "res://data/%s.json" % table_name
	if not FileAccess.file_exists(path):
		_errors.append("DataDB: missing %s" % path)
		return
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		_errors.append("DataDB: %s is empty or unreadable" % path)
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is not Dictionary:
		_errors.append("DataDB: %s is not a JSON object" % path)
		return
	var table: Dictionary = parsed
	var version: Variant = table.get("schema_version", null)
	if version == null or int(version) != SCHEMA_VERSION:
		_errors.append("DataDB: %s schema_version is %s, expected %d" % [
			path, str(version), SCHEMA_VERSION
		])
		return
	_tables[table_name] = table
	_validate_table(table_name, table)


## Optional modules live under data/combat/ and are validated even while off.
func _load_combat_module(module_id: String) -> void:
	var path: String = "res://data/combat/%s.json" % module_id
	if not FileAccess.file_exists(path):
		_errors.append("DataDB: missing %s" % path)
		return
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		_errors.append("DataDB: %s is empty or unreadable" % path)
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is not Dictionary:
		_errors.append("DataDB: %s is not a JSON object" % path)
		return
	var table: Dictionary = parsed
	var version: Variant = table.get("schema_version", null)
	if version == null or int(version) != SCHEMA_VERSION:
		_errors.append("DataDB: %s schema_version is %s, expected %d" % [
			path, str(version), SCHEMA_VERSION
		])
		return
	_reject_unknown_keys(table, COMBAT_MODULE_FIELDS, path)
	var declared_id: String = str(table.get("id", ""))
	if declared_id != module_id:
		_errors.append("DataDB: %s id is '%s', expected '%s'" % [path, declared_id, module_id])
	var hook: String = str(table.get("hook", ""))
	if not COMBAT_HOOKS.has(hook):
		_errors.append("DataDB: %s hook must be damage_calc, speed_calc, or status_apply" % path)
	_combat_modules[module_id] = table.duplicate(true)
	if module_id == "armor_pierce" and hook != "damage_calc":
		_errors.append("DataDB: armor_pierce must use the damage_calc hook")
	_validate_armor_pierce(table)


func _validate_armor_pierce(table: Dictionary) -> void:
	var armor: Variant = table.get("armor", {})
	var pierce: Variant = table.get("pierce", {})
	if not (armor is Dictionary):
		_errors.append("DataDB: armor_pierce.armor must be an object")
		armor = {}
	if not (pierce is Dictionary):
		_errors.append("DataDB: armor_pierce.pierce must be an object")
		pierce = {}
	for key in (armor as Dictionary):
		if not PackedStringArray(["monsters", "heroes"]).has(str(key)):
			_errors.append("DataDB: armor_pierce.armor has unknown key '%s'" % str(key))
	for key in (pierce as Dictionary):
		if not PackedStringArray(["heroes", "monsters", "traps"]).has(str(key)):
			_errors.append("DataDB: armor_pierce.pierce has unknown key '%s'" % str(key))
	_validate_armor_map(
		_section_of(armor as Dictionary, "monsters"),
		"armor_pierce.armor.monsters",
		_monster_defs
	)
	_validate_armor_map(
		_section_of(armor as Dictionary, "heroes"),
		"armor_pierce.armor.heroes",
		HeroState.ARCHETYPES
	)
	_validate_bool_map(
		_section_of(pierce as Dictionary, "heroes"),
		"armor_pierce.pierce.heroes",
		HeroState.ARCHETYPES
	)
	_validate_bool_map(
		_section_of(pierce as Dictionary, "monsters"),
		"armor_pierce.pierce.monsters",
		_monster_defs
	)
	_validate_bool_map(
		_section_of(pierce as Dictionary, "traps"),
		"armor_pierce.pierce.traps",
		_trap_defs
	)


func _validate_armor_map(values: Dictionary, where: String, known: Dictionary) -> void:
	for key in values:
		var id: String = str(key)
		if not known.has(id):
			_errors.append("DataDB: %s names unknown id '%s'" % [where, id])
			continue
		if not _is_number(values[key]):
			_errors.append("DataDB: %s.%s must be a number" % [where, id])
			continue
		var value: int = int(values[key])
		if value < MIN_ARMOR or value > CombatModulesScript.MAX_ARMOR:
			_errors.append("DataDB: %s.%s must be %d-%d" % [
				where, id, MIN_ARMOR, CombatModulesScript.MAX_ARMOR
			])


func _validate_bool_map(values: Dictionary, where: String, known: Dictionary) -> void:
	for key in values:
		var id: String = str(key)
		if not known.has(id):
			_errors.append("DataDB: %s names unknown id '%s'" % [where, id])
			continue
		if typeof(values[key]) != TYPE_BOOL:
			_errors.append("DataDB: %s.%s must be a boolean" % [where, id])


func _section_of(table: Dictionary, key: String) -> Dictionary:
	var value: Variant = table.get(key, {})
	if not (value is Dictionary):
		_errors.append("DataDB: combat module '%s' must be an object" % key)
		return {}
	return value as Dictionary


func _validate_table(table_name: String, table: Dictionary) -> void:
	if table_name == "economy":
		_validate_economy(table)
	elif table_name == "monsters":
		_validate_monsters(table)
	elif table_name == "traps":
		_validate_traps(table)
	elif table_name == "items":
		_validate_items(table)
	elif table_name == "eggs":
		_validate_eggs(table)
	elif table_name == "souls":
		_validate_souls(table)


func _validate_economy(table: Dictionary) -> void:
	_require_number(table, "start_gold", "economy")
	_require_number(table, "theft_per_hero_level", "economy")
	_require_number(table, "bounty_per_hero_level", "economy")
	_require_number(table, "bounty_reduced_from_level", "economy")
	_require_number(table, "late_bounty_per_hero_level", "economy")
	_require_number(table, "egg_price_percent", "economy")
	if _is_number(table.get("bounty_reduced_from_level", null)):
		if int(table["bounty_reduced_from_level"]) < 1:
			_errors.append("DataDB: economy.bounty_reduced_from_level must be at least 1")
	if _is_number(table.get("late_bounty_per_hero_level", null)):
		if int(table["late_bounty_per_hero_level"]) < 0:
			_errors.append("DataDB: economy.late_bounty_per_hero_level cannot be negative")
	if _is_number(table.get("egg_price_percent", null)):
		var egg_percent: int = int(table["egg_price_percent"])
		if egg_percent <= 0 or egg_percent > 100:
			_errors.append("DataDB: economy.egg_price_percent must be 1-100")
	var costs: Variant = table.get("costs", null)
	if costs is not Dictionary:
		_errors.append("DataDB: economy.costs must be an object")
		return
	for cost_id in REQUIRED_COSTS:
		_require_number(costs, cost_id, "economy.costs")


## Builds typed [MonsterDef]s and enforces the mandatory role coverage (§5).
func _validate_monsters(table: Dictionary) -> void:
	var entries: Variant = table.get("monsters", null)
	if entries is not Array:
		_errors.append("DataDB: monsters.monsters must be an array")
		return
	if (entries as Array).is_empty():
		_errors.append("DataDB: monsters.monsters must not be empty")
		return
	var seen_ids: Dictionary = {}
	for index in (entries as Array).size():
		var raw: Variant = entries[index]
		var where: String = "monsters.monsters[%d]" % index
		if raw is not Dictionary:
			_errors.append("DataDB: %s must be an object" % where)
			continue
		var entry: Dictionary = raw
		if not _validate_monster_entry(entry, where):
			continue
		var def_id: String = str(entry.get("id", ""))
		if seen_ids.has(def_id):
			_errors.append("DataDB: %s repeats monster id '%s'" % [where, def_id])
			continue
		seen_ids[def_id] = true
		_monster_defs[def_id] = MonsterDef.from_dict(entry)
	for role in REQUIRED_MONSTER_ROLES:
		if not _role_present(role):
			_errors.append("DataDB: monster roster is missing a '%s' role" % role)


func _validate_monster_entry(entry: Dictionary, where: String) -> bool:
	var valid: bool = true
	if not _reject_unknown_keys(entry, MONSTER_FIELDS, where):
		valid = false
	if not _require_non_empty_strings(entry, ["id", "name", "role", "speed", "trait"], where):
		valid = false
	if not _require_positive_numbers(entry, ["hp", "attack", "cost"], where):
		valid = false
	if not _require_positive_floats(entry, ["attack_interval"], where):
		valid = false
	if not _require_optional_bools(entry, [
		"pierce", "egg_only", "splits_when_alone", "roams_between_rooms",
		"single_ult", "draws_heroes", "ranged"
	], where):
		valid = false
	if entry.has("armor"):
		if not _is_number(entry["armor"]):
			_errors.append("DataDB: %s.armor must be a number" % where)
			valid = false
		else:
			var armor: int = int(entry["armor"])
			if armor < MIN_ARMOR or armor > CombatModulesScript.MAX_ARMOR:
				_errors.append("DataDB: %s.armor must be %d-%d" % [
					where, MIN_ARMOR, CombatModulesScript.MAX_ARMOR
				])
				valid = false
	if entry.has("regen"):
		if not _is_number(entry["regen"]):
			_errors.append("DataDB: %s.regen must be a number" % where)
			valid = false
		elif float(entry["regen"]) < 0.0:
			_errors.append("DataDB: %s.regen must not be negative" % where)
			valid = false
	if entry.has("hp_bar_offset_y"):
		if not _is_number(entry["hp_bar_offset_y"]):
			_errors.append("DataDB: %s.hp_bar_offset_y must be a number" % where)
			valid = false
		elif float(entry["hp_bar_offset_y"]) < 0.0:
			_errors.append("DataDB: %s.hp_bar_offset_y must not be negative" % where)
			valid = false
	var speed: String = str(entry.get("speed", ""))
	if not speed.is_empty() and not MONSTER_SPEEDS.has(speed):
		_errors.append("DataDB: %s.speed must be slow, med, or fast" % where)
		valid = false
	return valid


## Builds typed [TrapDef]s. Every trap is permanent and cooldown-gated;
## masterworks are just pricier rows.
func _validate_traps(table: Dictionary) -> void:
	var entries: Variant = table.get("traps", null)
	if entries is not Array:
		_errors.append("DataDB: traps.traps must be an array")
		return
	if (entries as Array).is_empty():
		_errors.append("DataDB: traps.traps must not be empty")
		return
	var seen_ids: Dictionary = {}
	for index in (entries as Array).size():
		var raw: Variant = entries[index]
		var where: String = "traps.traps[%d]" % index
		if raw is not Dictionary:
			_errors.append("DataDB: %s must be an object" % where)
			continue
		var entry: Dictionary = raw
		if not _validate_trap_entry(entry, where):
			continue
		var trap_id: String = str(entry.get("id", ""))
		if seen_ids.has(trap_id):
			_errors.append("DataDB: %s repeats trap id '%s'" % [where, trap_id])
			continue
		seen_ids[trap_id] = true
		_trap_defs[trap_id] = TrapDef.from_dict(entry)


func _validate_trap_entry(entry: Dictionary, where: String) -> bool:
	var valid: bool = true
	if not _reject_unknown_keys(entry, TRAP_FIELDS, where):
		valid = false
	if not _require_non_empty_strings(entry, ["id", "name", "trait"], where):
		valid = false
	var target: String = str(entry.get("target", ""))
	if not TRAP_TARGETS.has(target):
		_errors.append("DataDB: %s.target must be single or room" % where)
		valid = false
	var trigger: String = str(entry.get("trigger", ""))
	if not TRAP_TRIGGERS.has(trigger):
		_errors.append("DataDB: %s.trigger must be step, threshold, or presence" % where)
		valid = false
	var tier: String = str(entry.get("tier", ""))
	if not TRAP_TIERS.has(tier):
		_errors.append("DataDB: %s.tier must be cheap or masterwork" % where)
		valid = false
	if not _require_positive_floats(entry, ["cooldown"], where):
		valid = false
	if not _require_optional_numbers(entry, ["damage", "damage_percent"], where):
		valid = false
	if target == TrapDef.TARGET_SINGLE:
		var damage: int = int(entry.get("damage", 0))
		var percent: float = float(entry.get("damage_percent", 0.0))
		# Negative damage is the Mine sentinel: grants gold instead of dealing damage.
		var is_mine: bool = damage < 0
		if not is_mine and damage <= 0 and percent <= 0.0:
			_errors.append("DataDB: %s needs damage or damage_percent" % where)
			valid = false
	elif target == TrapDef.TARGET_ROOM:
		if int(entry.get("dot_per_second", 0)) <= 0:
			_errors.append("DataDB: %s.dot_per_second must be positive" % where)
			valid = false
		if not _is_number(entry.get("duration", null)) or float(entry["duration"]) <= 0.0:
			_errors.append("DataDB: %s.duration must be positive" % where)
			valid = false
	if not _require_optional_bools(entry, ["pierce", "undetectable", "double", "fog"], where):
		valid = false
	return valid


## Builds typed [ItemDef]s. One item per monster; prices are per copy.
func _validate_items(table: Dictionary) -> void:
	var entries: Variant = table.get("items", null)
	if entries is not Array:
		_errors.append("DataDB: items.items must be an array")
		return
	if (entries as Array).is_empty():
		_errors.append("DataDB: items.items must not be empty")
		return
	var seen_ids: Dictionary = {}
	for index in (entries as Array).size():
		var raw: Variant = entries[index]
		var where: String = "items.items[%d]" % index
		if raw is not Dictionary:
			_errors.append("DataDB: %s must be an object" % where)
			continue
		var entry: Dictionary = raw
		if not _validate_item_entry(entry, where):
			continue
		var item_id: String = str(entry.get("id", ""))
		if seen_ids.has(item_id):
			_errors.append("DataDB: %s repeats item id '%s'" % [where, item_id])
			continue
		seen_ids[item_id] = true
		_item_defs[item_id] = ItemDef.from_dict(entry)


func _validate_item_entry(entry: Dictionary, where: String) -> bool:
	var valid: bool = true
	if not _reject_unknown_keys(entry, ITEM_FIELDS, where):
		valid = false
	if not _require_non_empty_strings(entry, ["id", "name", "trait"], where):
		valid = false
	if not _require_positive_numbers(entry, ["price"], where):
		valid = false
	var has_effects: bool = entry.has("effects")
	if has_effects:
		var raw_effects: Variant = entry.get("effects", null)
		if raw_effects is not Array or (raw_effects as Array).is_empty():
			_errors.append("DataDB: %s.effects must be a non-empty array" % where)
			valid = false
		else:
			for i in (raw_effects as Array).size():
				var raw: Variant = (raw_effects as Array)[i]
				var ewhere: String = "%s.effects[%d]" % [where, i]
				if raw is not Dictionary:
					_errors.append("DataDB: %s must be an object" % ewhere)
					valid = false
					continue
				var eff: Dictionary = raw
				for key in eff.keys():
					if not ["effect", "value"].has(str(key)):
						_errors.append("DataDB: %s has unknown key '%s'" % [ewhere, str(key)])
						valid = false
				var effect: String = str(eff.get("effect", ""))
				if not ITEM_EFFECTS.has(effect):
					_errors.append("DataDB: %s.effect is not a known item effect" % ewhere)
					valid = false
				if not _is_number(eff.get("value", null)):
					_errors.append("DataDB: %s.value must be a number" % ewhere)
					valid = false
				elif not _item_effect_value_ok(effect, float(eff.get("value", 0.0))):
					_errors.append("DataDB: %s.value is invalid for effect '%s'" % [ewhere, effect])
					valid = false
	else:
		var effect: String = str(entry.get("effect", ""))
		if not ITEM_EFFECTS.has(effect):
			_errors.append("DataDB: %s.effect is not a known item effect" % where)
			valid = false
		if not _is_number(entry.get("value", null)):
			_errors.append("DataDB: %s.value must be a number" % where)
			valid = false
		elif not _item_effect_value_ok(effect, float(entry.get("value", 0.0))):
			_errors.append("DataDB: %s.value must be positive for a stat item" % where)
			valid = false
	return valid


func _item_effect_value_ok(effect: String, value: float) -> bool:
	match effect:
		ItemDef.EFFECT_HERO_BAIT, ItemDef.EFFECT_COMBAT_LURE, ItemDef.EFFECT_AOE_BASIC, ItemDef.EFFECT_DOUBLE_ULT:
			return true
		ItemDef.EFFECT_REGEN_MULT:
			return value >= 0.0
		ItemDef.EFFECT_REGEN_FLAT:
			return true
		_:
			return value > 0.0


## Builds typed [EggDef]s from the four-row per-monster pool (§7). Prices are
## `economy.egg_price_percent` of the hatch monster's roster cost, rounded to
## the nearest gold with a 1g floor. Every row is available from level 1; one-
## raid rows hatch after a single raid and two-raid rows take two.
func _validate_eggs(table: Dictionary) -> void:
	var entries: Variant = table.get("pool", null)
	if entries is not Array:
		_errors.append("DataDB: eggs.pool must be an array")
		return
	if (entries as Array).is_empty():
		_errors.append("DataDB: eggs.pool must not be empty")
		return
	var economy: Dictionary = _table("economy")
	var price_percent: int = int(economy.get("egg_price_percent", 50))
	var seen_monsters: Dictionary = {}
	for index in (entries as Array).size():
		var raw: Variant = entries[index]
		var where: String = "eggs.pool[%d]" % index
		if raw is not Dictionary:
			_errors.append("DataDB: %s must be an object" % where)
			continue
		var entry: Dictionary = raw
		if not _validate_egg_entry(entry, where):
			continue
		var monster_id: String = str(entry.get("monster", ""))
		if seen_monsters.has(monster_id):
			_errors.append("DataDB: %s repeats monster '%s'" % [where, monster_id])
			continue
		seen_monsters[monster_id] = true
		var monster: MonsterDef = _monster_defs.get(monster_id, null)
		if monster == null:
			_errors.append("DataDB: %s.monster '%s' is not in the roster" % [where, monster_id])
			continue
		var price: int = maxi(
			1, roundi(float(monster.cost) * float(price_percent) / 100.0)
		)
		var egg: EggDef = EggDef.from_dict(entry, monster, price)
		_egg_defs[egg.id] = egg
	if _egg_defs.is_empty():
		_errors.append("DataDB: eggs.pool has no valid rows")


func _validate_egg_entry(entry: Dictionary, where: String) -> bool:
	var valid: bool = true
	if not _reject_unknown_keys(entry, EGG_FIELDS, where):
		valid = false
	if not _require_non_empty_strings(entry, ["monster"], where):
		valid = false
	if not _is_number(entry.get("incubation_raids", null)):
		_errors.append("DataDB: %s.incubation_raids must be a number" % where)
		valid = false
	elif int(entry["incubation_raids"]) < 1 or int(entry["incubation_raids"]) > 2:
		_errors.append("DataDB: %s.incubation_raids must be 1 or 2" % where)
		valid = false
	return valid


## Builds the Souls-vault options (§11 PLAN.md). Unlocks point at existing
## monster/trap rows; they add store choices without changing any statline.
func _validate_souls(table: Dictionary) -> void:
	var entries: Variant = table.get("unlocks", null)
	if entries is not Array:
		_errors.append("DataDB: souls.unlocks must be an array")
		return
	var seen_ids: Dictionary = {}
	var seen_refs: Dictionary = {}
	for index in (entries as Array).size():
		var raw: Variant = entries[index]
		var where: String = "souls.unlocks[%d]" % index
		if raw is not Dictionary:
			_errors.append("DataDB: %s must be an object" % where)
			continue
		var entry: Dictionary = raw
		if not _validate_soul_entry(entry, where):
			continue
		var unlock_id: String = str(entry.get("id", ""))
		if seen_ids.has(unlock_id):
			_errors.append("DataDB: %s repeats unlock id '%s'" % [where, unlock_id])
			continue
		seen_ids[unlock_id] = true
		var def: SoulUnlockDef = SoulUnlockDef.from_dict(entry)
		var ref_id: String = def.ref_id
		if def.kind == SoulUnlockDef.KIND_MONSTER:
			if not _monster_defs.has(ref_id):
				_errors.append("DataDB: %s.ref_id '%s' is not a monster" % [where, ref_id])
				continue
		elif def.kind == SoulUnlockDef.KIND_TRAP:
			if not _trap_defs.has(ref_id):
				_errors.append("DataDB: %s.ref_id '%s' is not a trap" % [where, ref_id])
				continue
		elif def.kind == SoulUnlockDef.KIND_ITEM:
			if not _item_defs.has(ref_id):
				_errors.append("DataDB: %s.ref_id '%s' is not an item" % [where, ref_id])
				continue
		var ref_key: String = "%s:%s" % [def.kind, ref_id]
		if seen_refs.has(ref_key):
			_errors.append("DataDB: %s repeats unlock for '%s'" % [where, ref_key])
			continue
		seen_refs[ref_key] = true
		_soul_unlock_defs[unlock_id] = def


func _validate_soul_entry(entry: Dictionary, where: String) -> bool:
	var valid: bool = true
	if not _reject_unknown_keys(entry, SOUL_FIELDS, where):
		valid = false
	if not _require_non_empty_strings(entry, ["id", "kind", "ref_id", "name", "subtitle"], where):
		valid = false
	if not SOUL_KINDS.has(str(entry.get("kind", ""))):
		_errors.append("DataDB: %s.kind must be monster, trap, or item" % where)
		valid = false
	if not _require_positive_numbers(entry, ["cost"], where):
		valid = false
	return valid


## Every trap row needs a `trap_<id>` purchase price in economy.json. The
## validated price is copied onto the def so refunds never re-read the table.
func _validate_trap_costs() -> void:
	if _trap_defs.is_empty() or _tables.is_empty():
		return
	var costs: Dictionary = get_costs()
	for trap_id in _trap_defs:
		var cost_id: String = "trap_%s" % trap_id
		if not costs.has(cost_id):
			_errors.append("DataDB: economy.costs is missing '%s'" % cost_id)
		elif not _is_number(costs[cost_id]):
			_errors.append("DataDB: economy.costs.%s must be a number" % cost_id)
		else:
			var def: TrapDef = _trap_defs[trap_id]
			if def != null:
				def.cost = int(costs[cost_id])


func _role_present(role: String) -> bool:
	for def_id in _monster_defs:
		var def: MonsterDef = _monster_defs[def_id]
		if def != null and def.role == role:
			return true
	return false


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


## Shared row checks. Each helper appends in the caller's field order and
## reports whether its group passed, so callers accumulate `valid = false`
## without resetting earlier failures.
func _reject_unknown_keys(entry: Dictionary, allowed: PackedStringArray, where: String) -> bool:
	var valid: bool = true
	for key in entry.keys():
		if not allowed.has(str(key)):
			_errors.append("DataDB: %s has unknown key '%s'" % [where, str(key)])
			valid = false
	return valid


func _require_non_empty_strings(entry: Dictionary, keys: Array, where: String) -> bool:
	var valid: bool = true
	for key in keys:
		var value: Variant = entry.get(key, null)
		if typeof(value) != TYPE_STRING or str(value).strip_edges().is_empty():
			_errors.append("DataDB: %s.%s must be a non-empty string" % [where, key])
			valid = false
	return valid


func _require_optional_bools(entry: Dictionary, keys: Array, where: String) -> bool:
	var valid: bool = true
	for key in keys:
		if entry.has(key) and typeof(entry[key]) != TYPE_BOOL:
			_errors.append("DataDB: %s.%s must be a boolean" % [where, key])
			valid = false
	return valid


func _require_optional_numbers(entry: Dictionary, keys: Array, where: String) -> bool:
	var valid: bool = true
	for key in keys:
		if entry.has(key) and not _is_number(entry[key]):
			_errors.append("DataDB: %s.%s must be a number" % [where, key])
			valid = false
	return valid


func _require_positive_numbers(entry: Dictionary, keys: Array, where: String) -> bool:
	var valid: bool = true
	for key in keys:
		if not _is_number(entry.get(key, null)):
			_errors.append("DataDB: %s.%s must be a number" % [where, key])
			valid = false
		elif int(entry[key]) <= 0:
			_errors.append("DataDB: %s.%s must be positive" % [where, key])
			valid = false
	return valid


func _require_positive_floats(entry: Dictionary, keys: Array, where: String) -> bool:
	var valid: bool = true
	for key in keys:
		if not _is_number(entry.get(key, null)):
			_errors.append("DataDB: %s.%s must be a number" % [where, key])
			valid = false
		elif float(entry[key]) <= 0.0:
			_errors.append("DataDB: %s.%s must be positive" % [where, key])
			valid = false
	return valid


func _require_number(table: Dictionary, key: String, where: String) -> void:
	if not table.has(key):
		_errors.append("DataDB: %s.%s is missing" % [where, key])
		return
	if not _is_number(table[key]):
		_errors.append("DataDB: %s.%s must be a number" % [where, key])


func _table(table_name: String) -> Dictionary:
	var table: Variant = _tables.get(table_name, {})
	if table is not Dictionary:
		return {}
	return table


func has_errors() -> bool:
	return not _errors.is_empty()


func get_errors() -> PackedStringArray:
	return _errors.duplicate()


## Gold in the Hoard at the start of a run (§6.1 PLAN.md). -1 means bad data.
func get_start_gold() -> int:
	var economy: Dictionary = _table("economy")
	if economy.is_empty():
		return -1
	return int(economy.get("start_gold", -1))


## Gold a level-1 hero steals from the Hoard (§6.1 PLAN.md). -1 means bad data.
func get_theft_per_hero_level() -> int:
	var economy: Dictionary = _table("economy")
	if economy.is_empty():
		return -1
	return int(economy.get("theft_per_hero_level", -1))


## Gold a level-1 kill pays back into the Hoard (§6.1 PLAN.md). -1 means bad data.
func get_bounty_per_hero_level() -> int:
	var economy: Dictionary = _table("economy")
	if economy.is_empty():
		return -1
	return int(economy.get("bounty_per_hero_level", -1))


## First hero level whose kill bounty uses the reduced late rate. -1 means bad data.
func get_bounty_reduced_from_level() -> int:
	var economy: Dictionary = _table("economy")
	if economy.is_empty():
		return -1
	return int(economy.get("bounty_reduced_from_level", -1))


## Reduced gold per hero level from [method get_bounty_reduced_from_level] on.
## -1 means bad data.
func get_late_bounty_per_hero_level() -> int:
	var economy: Dictionary = _table("economy")
	if economy.is_empty():
		return -1
	return int(economy.get("late_bounty_per_hero_level", -1))


## Purchase prices keyed by cost id. Returns a copy.
func get_costs() -> Dictionary:
	var economy: Dictionary = _table("economy")
	var costs: Variant = economy.get("costs", {})
	if costs is not Dictionary:
		return {}
	return (costs as Dictionary).duplicate(true)


## One price by cost id; -1 when the id is not in the economy table.
func get_cost(cost_id: String) -> int:
	var costs: Dictionary = get_costs()
	if not costs.has(cost_id):
		push_error("DataDB: economy.costs has no '%s'." % cost_id)
		return -1
	return int(costs[cost_id])


## Monster definitions keyed by id. Returns a copy of the dictionary; the defs
## themselves are immutable.
func get_monster_defs() -> Dictionary:
	return _monster_defs.duplicate()


## One monster definition, or null when the id is not in the roster.
func get_monster_def(def_id: String) -> MonsterDef:
	var def: Variant = _monster_defs.get(def_id, null)
	if def is MonsterDef:
		return def
	return null


## Trap definitions keyed by id. Returns a copy of the dictionary; the defs
## themselves are immutable.
func get_trap_defs() -> Dictionary:
	return _trap_defs.duplicate()


## One trap definition, or null when the id is not in the table.
func get_trap_def(trap_id: String) -> TrapDef:
	var def: Variant = _trap_defs.get(trap_id, null)
	if def is TrapDef:
		return def
	return null


## Purchase price for a trap, using the `trap_<id>` economy row. -1 when the
## trap or its price is missing.
func get_trap_price(trap_id: String) -> int:
	var cost_id: String = "trap_%s" % trap_id
	var costs: Dictionary = get_costs()
	if not costs.has(cost_id):
		push_error("DataDB: economy.costs has no '%s'." % cost_id)
		return -1
	return int(costs[cost_id])


## Item definitions keyed by id. Returns a copy of the dictionary; the defs
## themselves are immutable.
func get_item_defs() -> Dictionary:
	return _item_defs.duplicate()


## One item definition, or null when the id is not in the table.
func get_item_def(item_id: String) -> ItemDef:
	var def: Variant = _item_defs.get(item_id, null)
	if def is ItemDef:
		return def
	return null


## Egg-pool definitions keyed by egg id (`<monster>_egg`). Returns a copy; the
## defs themselves are immutable.
func get_egg_defs() -> Dictionary:
	return _egg_defs.duplicate()


## One egg definition, or null when the id is not in the pool.
func get_egg_def(egg_id: String) -> EggDef:
	var def: Variant = _egg_defs.get(egg_id, null)
	if def is EggDef:
		return def
	return null


## Souls-vault options keyed by id. Returns a copy of the dictionary.
func get_soul_unlocks() -> Dictionary:
	return _soul_unlock_defs.duplicate()


## One Souls-vault option, or null when the id is not in the table.
func get_soul_unlock(unlock_id: String) -> SoulUnlockDef:
	var def: Variant = _soul_unlock_defs.get(unlock_id, null)
	if def is SoulUnlockDef:
		return def
	return null


## Raw optional-module data. Returns a copy; [CombatModules] decides whether it
## is attached to a raid. Empty when the module is unknown or failed validation.
func get_combat_module(module_id: String) -> Dictionary:
	var data: Variant = _combat_modules.get(module_id, {})
	if not (data is Dictionary):
		return {}
	return (data as Dictionary).duplicate(true)


## The share of the hatch monster's roster cost charged for an egg (§7).
func get_egg_price_percent() -> int:
	var economy: Dictionary = _table("economy")
	return int(economy.get("egg_price_percent", -1))
