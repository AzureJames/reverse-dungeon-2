class_name TestHelpers
extends RefCounted

## Tiny shared assertion helpers for headless tests. The runner ignores
## `tests/support/`, so these stay out of test discovery while keeping small
## boilerplate checks in one place.

static func approx(a: float, b: float, tolerance: float) -> bool:
	return absf(a - b) <= tolerance


static func has_property(obj: Object, property_name: String) -> bool:
	for info in obj.get_property_list():
		if str(info.get("name", "")) == property_name:
			return true
	return false


static func errors_contain(errors: PackedStringArray, text: String) -> bool:
	for message in errors:
		if text in message:
			return true
	return false


static func step_raid_to_end(state: Node) -> void:
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 6000:
		state.raid.step()
		guard += 1


static func ids(wave: Array[HeroState]) -> Array[String]:
	var result: Array[String] = []
	for hero in wave:
		result.append(hero.def_id)
	return result


static func all_at_level(wave: Array[HeroState], level: int) -> bool:
	for hero in wave:
		if hero.level != level:
			return false
	return true
