class_name BoardFont
extends RefCounted

## Shared oversampling for the engine's default sans face (Open Sans SemiBold)
## used by board room labels, corridor price plates, BUILD tooltips, and hero
## labels. Pure presentation: no build, pathing, or combat rule reads it.

const OVERSAMPLING: float = 3.0


## The built-in fallback font is a FontFile with oversampling 0.0 by default.
## Raising it to 3.0 sharpens small sans labels without swapping the font face
## or changing string metrics; the setter invalidates the glyph cache.
static func oversample_default_sans() -> void:
	var font: FontFile = ThemeDB.fallback_font as FontFile
	if font == null:
		return
	if not is_equal_approx(font.oversampling, OVERSAMPLING):
		font.oversampling = OVERSAMPLING


static func default_sans_oversampling() -> float:
	var font: FontFile = ThemeDB.fallback_font as FontFile
	return 0.0 if font == null else font.oversampling
