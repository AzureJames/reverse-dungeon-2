extends Node

## Boot-time JSON loader (§5.1 CODE_PLAN.md).
##
## Reads each file in [constant FILES] once, checks its schema version, and
## keeps the parsed tables private. Accessors return copies so systems cannot
## mutate the source data. Every problem is reported with the file and key.

const SCHEMA_VERSION: int = 1
const FILES: PackedStringArray = ["economy", "monsters", "traps", "items", "eggs"]
const REQUIRED_COSTS: PackedStringArray = ["corridor", "lock_and_key"]
const MONSTER_FIELDS: PackedStringArray = [
	"id", "name", "role", "hp", "attack", "speed", "attack_interval",
	"trait", "cost", "egg_only", "splits_when_alone", "roams_between_rooms",
	"regen",
]
const MONSTER_SPEEDS: PackedStringArray = ["slow", "med", "fast"]
const REQUIRED_MONSTER_ROLES: PackedStringArray = ["tank", "glass_cannon", "healer"]
const TRAP_FIELDS: PackedStringArray = [
	"id", "name", "target", "trigger", "damage", "damage_percent",
	"dot_per_second", "duration", "cooldown", "uses_per_raid", "undetectable",
	"double", "fog", "tier", "trait",
]
const TRAP_TARGETS: PackedStringArray = [TrapDef.TARGET_SINGLE, TrapDef.TARGET_ROOM]
const TRAP_TRIGGERS: PackedStringArray = [
	TrapDef.TRIGGER_STEP, TrapDef.TRIGGER_THRESHOLD, TrapDef.TRIGGER_PRESENCE,
]
const TRAP_TIERS: PackedStringArray = [TrapDef.TIER_CHEAP, TrapDef.TIER_MASTERWORK]
const ITEM_FIELDS: PackedStringArray = [
	"id", "name", "price", "effect", "value", "trait",
]
const ITEM_EFFECTS: PackedStringArray = [
	ItemDef.EFFECT_HERO_BAIT, ItemDef.EFFECT_ATTACK_MULT,
	ItemDef.EFFECT_INTERVAL_MULT, ItemDef.EFFECT_MAX_HP_MULT,
]
const EGG_FIELDS: PackedStringArray = [
	"monster", "min_level", "weight", "incubation_raids",
]

var _tables: Dictionary = {}
var _monster_defs: Dictionary = {}
var _trap_defs: Dictionary = {}
var _item_defs: Dictionary = {}
var _egg_defs: Dictionary = {}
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
	_errors.clear()
	for file_name in FILES:
		_load_table(file_name)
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


func _validate_economy(table: Dictionary) -> void:
	_require_number(table, "start_gold", "economy")
	_require_number(table, "theft_per_hero_level", "economy")
	_require_number(table, "bounty_per_hero_level", "economy")
	_require_number(table, "egg_price_percent", "economy")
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
	var rearm: Variant = table.get("trap_rearm", null)
	if rearm is Dictionary:
		for trap_id in (rearm as Dictionary):
			if not _is_number((rearm as Dictionary)[trap_id]):
				_errors.append("DataDB: economy.trap_rearm.%s must be a number" % str(trap_id))
	elif rearm != null:
		_errors.append("DataDB: economy.trap_rearm must be an object")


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
	for key in entry.keys():
		if not MONSTER_FIELDS.has(str(key)):
			_errors.append("DataDB: %s has unknown key '%s'" % [where, str(key)])
			valid = false
	for key in ["id", "name", "role", "speed", "trait"]:
		var value: Variant = entry.get(key, null)
		if typeof(value) != TYPE_STRING or str(value).strip_edges().is_empty():
			_errors.append("DataDB: %s.%s must be a non-empty string" % [where, key])
			valid = false
	for key in ["hp", "attack", "cost"]:
		if not _is_number(entry.get(key, null)):
			_errors.append("DataDB: %s.%s must be a number" % [where, key])
			valid = false
		elif int(entry[key]) <= 0:
			_errors.append("DataDB: %s.%s must be positive" % [where, key])
			valid = false
	if not _is_number(entry.get("attack_interval", null)):
		_errors.append("DataDB: %s.attack_interval must be a number" % where)
		valid = false
	elif float(entry["attack_interval"]) <= 0.0:
		_errors.append("DataDB: %s.attack_interval must be positive" % where)
		valid = false
	if entry.has("egg_only") and typeof(entry["egg_only"]) != TYPE_BOOL:
		_errors.append("DataDB: %s.egg_only must be a boolean" % where)
		valid = false
	if entry.has("splits_when_alone") and typeof(entry["splits_when_alone"]) != TYPE_BOOL:
		_errors.append("DataDB: %s.splits_when_alone must be a boolean" % where)
		valid = false
	if entry.has("roams_between_rooms") and typeof(entry["roams_between_rooms"]) != TYPE_BOOL:
		_errors.append("DataDB: %s.roams_between_rooms must be a boolean" % where)
		valid = false
	if entry.has("regen"):
		if not _is_number(entry["regen"]):
			_errors.append("DataDB: %s.regen must be a number" % where)
			valid = false
		elif float(entry["regen"]) < 0.0:
			_errors.append("DataDB: %s.regen must not be negative" % where)
			valid = false
	var speed: String = str(entry.get("speed", ""))
	if not speed.is_empty() and not MONSTER_SPEEDS.has(speed):
		_errors.append("DataDB: %s.speed must be slow, med, or fast" % where)
		valid = false
	return valid


## Builds typed [TrapDef]s. Cheap traps are permanent; masterworks must declare
## uses per raid so the store can sell a re-arm.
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
	for trap_id in _trap_defs:
		var def: TrapDef = _trap_defs[trap_id]
		if def.tier == TrapDef.TIER_MASTERWORK and not def.is_limited():
			_errors.append("DataDB: masterwork trap '%s' needs uses_per_raid" % trap_id)
		if def.tier == TrapDef.TIER_CHEAP and def.is_limited():
			_errors.append("DataDB: cheap trap '%s' must not declare uses_per_raid" % trap_id)


func _validate_trap_entry(entry: Dictionary, where: String) -> bool:
	var valid: bool = true
	for key in entry.keys():
		if not TRAP_FIELDS.has(str(key)):
			_errors.append("DataDB: %s has unknown key '%s'" % [where, str(key)])
			valid = false
	for key in ["id", "name", "trait"]:
		var value: Variant = entry.get(key, null)
		if typeof(value) != TYPE_STRING or str(value).strip_edges().is_empty():
			_errors.append("DataDB: %s.%s must be a non-empty string" % [where, key])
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
	if not _is_number(entry.get("cooldown", null)):
		_errors.append("DataDB: %s.cooldown must be a number" % where)
		valid = false
	elif float(entry["cooldown"]) <= 0.0:
		_errors.append("DataDB: %s.cooldown must be positive" % where)
		valid = false
	if entry.has("damage") and not _is_number(entry.get("damage", null)):
		_errors.append("DataDB: %s.damage must be a number" % where)
		valid = false
	if entry.has("damage_percent") and not _is_number(entry.get("damage_percent", null)):
		_errors.append("DataDB: %s.damage_percent must be a number" % where)
		valid = false
	if target == TrapDef.TARGET_SINGLE:
		var damage: int = int(entry.get("damage", 0))
		var percent: float = float(entry.get("damage_percent", 0.0))
		if damage <= 0 and percent <= 0.0:
			_errors.append("DataDB: %s needs damage or damage_percent" % where)
			valid = false
	elif target == TrapDef.TARGET_ROOM:
		if int(entry.get("dot_per_second", 0)) <= 0:
			_errors.append("DataDB: %s.dot_per_second must be positive" % where)
			valid = false
		if not _is_number(entry.get("duration", null)) or float(entry["duration"]) <= 0.0:
			_errors.append("DataDB: %s.duration must be positive" % where)
			valid = false
	if entry.has("uses_per_raid"):
		if not _is_number(entry.get("uses_per_raid", null)):
			_errors.append("DataDB: %s.uses_per_raid must be a number" % where)
			valid = false
		elif int(entry["uses_per_raid"]) < 0:
			_errors.append("DataDB: %s.uses_per_raid cannot be negative" % where)
			valid = false
	for flag in ["undetectable", "double", "fog"]:
		if entry.has(flag) and typeof(entry[flag]) != TYPE_BOOL:
			_errors.append("DataDB: %s.%s must be a boolean" % [where, flag])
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
	for key in entry.keys():
		if not ITEM_FIELDS.has(str(key)):
			_errors.append("DataDB: %s has unknown key '%s'" % [where, str(key)])
			valid = false
	for key in ["id", "name", "trait"]:
		var value: Variant = entry.get(key, null)
		if typeof(value) != TYPE_STRING or str(value).strip_edges().is_empty():
			_errors.append("DataDB: %s.%s must be a non-empty string" % [where, key])
			valid = false
	var effect: String = str(entry.get("effect", ""))
	if not ITEM_EFFECTS.has(effect):
		_errors.append("DataDB: %s.effect is not a known item effect" % where)
		valid = false
	if not _is_number(entry.get("price", null)):
		_errors.append("DataDB: %s.price must be a number" % where)
		valid = false
	elif int(entry["price"]) <= 0:
		_errors.append("DataDB: %s.price must be positive" % where)
		valid = false
	if not _is_number(entry.get("value", null)):
		_errors.append("DataDB: %s.value must be a number" % where)
		valid = false
	elif effect != ItemDef.EFFECT_HERO_BAIT and float(entry["value"]) <= 0.0:
		_errors.append("DataDB: %s.value must be positive for a stat item" % where)
		valid = false
	return valid


## Builds typed [EggDef]s from the single depth-weighted pool (§7). Prices are
## `economy.egg_price_percent` of the hatch monster's roster cost, rounded to
## the nearest gold with a 1g floor. Cheap rows enter the pool early and hatch
## after one raid; deep rows gate on `min_level` and take two.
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
	for key in entry.keys():
		if not EGG_FIELDS.has(str(key)):
			_errors.append("DataDB: %s has unknown key '%s'" % [where, str(key)])
			valid = false
	var monster_id: Variant = entry.get("monster", null)
	if typeof(monster_id) != TYPE_STRING or str(monster_id).strip_edges().is_empty():
		_errors.append("DataDB: %s.monster must be a non-empty string" % where)
		valid = false
	if not _is_number(entry.get("min_level", null)):
		_errors.append("DataDB: %s.min_level must be a number" % where)
		valid = false
	elif int(entry["min_level"]) < 1 or int(entry["min_level"]) > DungeonRun.MAX_LEVEL:
		_errors.append("DataDB: %s.min_level must be 1-%d" % [where, DungeonRun.MAX_LEVEL])
		valid = false
	if not _is_number(entry.get("weight", null)):
		_errors.append("DataDB: %s.weight must be a number" % where)
		valid = false
	elif int(entry["weight"]) <= 0:
		_errors.append("DataDB: %s.weight must be positive" % where)
		valid = false
	if not _is_number(entry.get("incubation_raids", null)):
		_errors.append("DataDB: %s.incubation_raids must be a number" % where)
		valid = false
	elif int(entry["incubation_raids"]) < 1 or int(entry["incubation_raids"]) > 2:
		_errors.append("DataDB: %s.incubation_raids must be 1 or 2" % where)
		valid = false
	return valid


## Every trap row needs a `trap_<id>` purchase price in economy.json.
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


func _role_present(role: String) -> bool:
	for def_id in _monster_defs:
		var def: MonsterDef = _monster_defs[def_id]
		if def != null and def.role == role:
			return true
	return false


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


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


## Re-arm prices keyed by masterwork trap id. Returns a copy.
func get_rearm_costs() -> Dictionary:
	var economy: Dictionary = _table("economy")
	var rearm: Variant = economy.get("trap_rearm", {})
	if rearm is not Dictionary:
		return {}
	return (rearm as Dictionary).duplicate(true)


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


## The share of the hatch monster's roster cost charged for an egg (§7).
func get_egg_price_percent() -> int:
	var economy: Dictionary = _table("economy")
	return int(economy.get("egg_price_percent", -1))
