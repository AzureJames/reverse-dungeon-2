class_name CombatModules
extends RefCounted

## Per-run opt-in combat module flags (§16.2 PLAN.md).
##
## Every module is off by default. Flags can come from ProjectSettings
## (`combat.modules.<id>` and its section-style aliases) or be passed explicitly
## by a run. This object never edits base JSON tables: it only copies optional
## fields onto raid-state instances through [method attach_to_raid].

const ARMOR_PIERCE: String = "armor_pierce"
const ALL_MODULES: PackedStringArray = [ARMOR_PIERCE]
const CONFIG_PREFIX: String = "combat.modules."
const MAX_ARMOR: int = 15

var _flags: Dictionary = {}
## Validated optional-field data injected by the run owner. Never looked up
## through the scene tree, so isolated sims stay data-free unless passed data.
var _module_data: Dictionary = {}
var last_error: String = ""


## [param p_flags] overrides config for that run; pass false values to force a
## module off even when a config key is set. [param p_read_config] exists for
## isolated tests and direct sim construction, which must stay module-free.
## [param p_module_data] is keyed by module id and supplied by GameState/DataDB.
func _init(
	p_flags: Dictionary = {}, p_read_config: bool = true, p_module_data: Dictionary = {}
) -> void:
	_module_data = p_module_data.duplicate(true)
	# Accept a single module's raw table (direct sim construction) as well as the
	# id-keyed bundle GameState injects. Keep both forms immutable to the caller.
	if _module_data.has("hook"):
		var module_id: String = str(_module_data.get("id", ""))
		if ALL_MODULES.has(module_id):
			_module_data = {module_id: _module_data}
	for module_id in ALL_MODULES:
		_flags[str(module_id)] = false
	if p_read_config:
		var configured: Dictionary = configured_flags()
		for module_id in configured:
			_flags[str(module_id)] = bool(configured[module_id])
	for module_id in p_flags:
		var id: String = str(module_id)
		if ALL_MODULES.has(id):
			_flags[id] = bool(p_flags[module_id])


## Reads the three accepted config spellings for each module. `null` means the
## key is absent, so an explicit false remains distinguishable from "unset".
static func configured_flags() -> Dictionary:
	var result: Dictionary = {}
	for module_id in ALL_MODULES:
		var id: String = str(module_id)
		var keys: PackedStringArray = PackedStringArray([
			CONFIG_PREFIX + id,
			"combat/modules.%s" % id,
			"combat/modules/%s" % id,
		])
		for key in keys:
			var value: Variant = ProjectSettings.get_setting(key, null)
			if value != null:
				# First key wins: a dotted runtime flag overrides the project's
				# section-style default rather than being masked by it.
				result[id] = bool(value)
				break
	return result


func snapshot() -> Dictionary:
	return _flags.duplicate()


func is_enabled(module_id: String) -> bool:
	return bool(_flags.get(module_id, false))


func set_enabled(module_id: String, enabled: bool) -> bool:
	last_error = ""
	if not ALL_MODULES.has(module_id):
		last_error = "Unknown combat module '%s'." % module_id
		return false
	_flags[module_id] = enabled
	return true


## Copies module data onto raid instances. Base [MonsterDef]/[TrapDef] rows and
## hero archetypes are never touched.
func attach_to_raid(graph: DungeonGraph, heroes: Array[HeroState]) -> void:
	_clear_optional_fields(graph, heroes)
	if is_enabled(ARMOR_PIERCE):
		_attach_armor_pierce(graph, heroes)


## Always clear first: a module toggled off mid-run must not leave stale armor
## or pierce fields on persistent monsters/traps.
func _clear_optional_fields(graph: DungeonGraph, heroes: Array[HeroState]) -> void:
	for hero in heroes:
		if hero != null:
			hero.armor = 0
			hero.pierce = false
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster != null:
				monster.armor = 0
				monster.pierce = false
		if room.trap != null:
			room.trap.pierce = false


## The single `damage_calc` hook. A pierce keyword ignores armor entirely;
## otherwise armor is flat reduction and a positive hit always deals at least 1.
func damage_calc(
	base_damage: int,
	attacker: Variant = null,
	defender: Variant = null,
	_context: String = ""
) -> int:
	if base_damage <= 0:
		return 0
	if not is_enabled(ARMOR_PIERCE):
		return base_damage
	if _bool_field(attacker, "pierce"):
		return base_damage
	var armor: int = maxi(0, _int_field(defender, "armor"))
	return maxi(1, base_damage - armor)


func _attach_armor_pierce(graph: DungeonGraph, heroes: Array[HeroState]) -> void:
	if graph == null:
		return
	var data: Dictionary = _module_data.get(ARMOR_PIERCE, {})
	if data.is_empty():
		push_error("CombatModules: armor_pierce data did not load.")
		return
	var monster_armor: Dictionary = _section(data, "armor", "monsters")
	var hero_armor: Dictionary = _section(data, "armor", "heroes")
	var monster_pierce: Dictionary = _section(data, "pierce", "monsters")
	var hero_pierce: Dictionary = _section(data, "pierce", "heroes")
	var trap_pierce: Dictionary = _section(data, "pierce", "traps")
	for hero in heroes:
		if hero == null:
			continue
		if hero_armor.has(hero.def_id):
			hero.armor = maxi(0, mini(MAX_ARMOR, int(hero_armor[hero.def_id])))
		if hero_pierce.has(hero.def_id):
			hero.pierce = bool(hero_pierce[hero.def_id])
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster == null:
				continue
			if monster_armor.has(monster.def_id):
				var value: int = int(monster_armor[monster.def_id])
				monster.armor = maxi(0, mini(MAX_ARMOR, value))
			if monster_pierce.has(monster.def_id):
				monster.pierce = bool(monster_pierce[monster.def_id])
		if room.trap != null and trap_pierce.has(room.trap.def_id):
			room.trap.pierce = bool(trap_pierce[room.trap.def_id])


func _section(table: Dictionary, top: String, child: String) -> Dictionary:
	var top_value: Variant = table.get(top, null)
	if not top_value is Dictionary:
		return {}
	var child_value: Variant = (top_value as Dictionary).get(child, {})
	if not child_value is Dictionary:
		return {}
	return child_value as Dictionary


func _bool_field(source: Variant, key: String) -> bool:
	if source is Object:
		return bool((source as Object).get(key))
	if source is Dictionary:
		return bool((source as Dictionary).get(key, false))
	return false


func _int_field(source: Variant, key: String) -> int:
	if source is Object:
		var value: Variant = (source as Object).get(key)
		return 0 if value == null else int(value)
	if source is Dictionary:
		return int((source as Dictionary).get(key, 0))
	return 0
