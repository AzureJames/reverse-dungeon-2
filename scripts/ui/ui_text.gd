extends RefCounted

## Shared visible-text floor for every UI/VFX view. Kept dependency-free so a
## view script can use it before autoloads or the main scene are compiled. Hidden
## metadata labels are exempt; no build, phase, or combat rule reads this.

const MIN_SIZE: int = 12


static func clamp_size(requested: int) -> int:
	return maxi(requested, MIN_SIZE)
