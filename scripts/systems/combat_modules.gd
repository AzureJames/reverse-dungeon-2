class_name CombatModules
extends RefCounted

## Per-run opt-in combat module flags (§16.2 PLAN.md).
##
## Flags default to false in this class, then read ProjectSettings
## (`combat.modules.<id>` and its section-style aliases); the shipped project
## config enables `armor_pierce`, while the other modules stay off. A run can
## pass explicit flags to override config. Base `armor`/`pierce` fields always
## apply through [method damage_calc]; the `armor_pierce` module only layers
## tuned overrides onto raid instances and never edits the base JSON tables.

const ARMOR_PIERCE: String = "armor_pierce"
const ALL_MODULES: PackedStringArray = [ARMOR_PIERCE]
const CONFIG_PREFIX: String = "combat.modules."
## Armor is a percentage, so the full-reduction cap is 100.
const MAX_ARMOR: int = 100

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
## hero archetypes are never touched; disabling a module restores base fields.
func attach_to_raid(graph: DungeonGraph, heroes: Array[HeroState]) -> void:
	_restore_base_fields(graph, heroes)
	if is_enabled(ARMOR_PIERCE):
		_attach_armor_pierce(graph, heroes)


## Always restore first: a module toggled off mid-run must not leave stale armor
## or pierce fields on persistent monsters/traps, and base armor (Turtle Knight)
## must survive a run with no module enabled.
func _restore_base_fields(graph: DungeonGraph, heroes: Array[HeroState]) -> void:
	for hero in heroes:
		if hero != null:
			hero.armor = hero.base_armor
			hero.pierce = hero.base_pierce
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster != null:
				monster.armor = monster.base_armor
				monster.pierce = monster.base_pierce
		if room.trap != null:
			room.trap.pierce = room.trap.base_pierce


## The single `damage_calc` hook. Base armor always applies as a 0-100 percent
## reduction; a `pierce` attacker ignores it entirely. A positive hit still
## deals at least 1 after rounding, so full armor is never invulnerability.
func damage_calc(
	base_damage: int,
	attacker: Variant = null,
	defender: Variant = null,
	_context: String = ""
) -> int:
	if base_damage <= 0:
		return 0
	if _bool_field(attacker, "pierce"):
		return base_damage
	var armor: int = clampi(_int_field(defender, "armor"), 0, MAX_ARMOR)
	if armor <= 0:
		return base_damage
	var reduced: int = roundi(
		float(base_damage) * float(MAX_ARMOR - armor) / float(MAX_ARMOR)
	)
	return maxi(1, reduced)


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
