class_name HitFx
extends RefCounted

## Shared hit feedback for hero tokens and defender tokens. Each view keeps its
## own per-id hit store, but the entry shape, timing, decay, scale, and flash
## envelope live here so the two never drift. Purely presentation-only.

const FLASH_SECONDS: float = 0.1
const PUNCH_SECONDS: float = 0.14
const PUNCH_SCALE: float = 1.28


static func new_hit() -> Dictionary:
	return {"flash": FLASH_SECONDS, "punch": PUNCH_SECONDS}


## Decays one hit store in place. Returns true when the store was non-empty, so
## callers redraw for the frame that removes the final entry.
static func decay_hits(store: Dictionary, delta: float) -> bool:
	if store.is_empty():
		return false
	var step: float = maxf(delta, 0.0)
	var changed: bool = false
	for id in store.keys():
		var entry: Dictionary = store[id]
		var flash: float = maxf(0.0, float(entry.get("flash", 0.0)) - step)
		var punch: float = maxf(0.0, float(entry.get("punch", 0.0)) - step)
		if flash <= 0.0 and punch <= 0.0:
			store.erase(id)
		else:
			store[id] = {"flash": flash, "punch": punch}
		changed = true
	return changed


## Scale punch: largest at impact, easing back to 1 as the punch timer runs out.
static func scale(entry: Dictionary) -> float:
	var punch: float = float(entry.get("punch", 0.0))
	if punch <= 0.0:
		return 1.0
	var t: float = punch / PUNCH_SECONDS
	return 1.0 + (PUNCH_SCALE - 1.0) * t


## White-flash strength for the current hit entry, normalised to 0..1.
static func flash_alpha(entry: Dictionary) -> float:
	return clampf(float(entry.get("flash", 0.0)) / FLASH_SECONDS, 0.0, 1.0)
