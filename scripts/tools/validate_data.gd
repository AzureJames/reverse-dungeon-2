extends SceneTree

## Standalone checker for every JSON table, including optional combat modules.
## Uses the same DataDB validator the game boots with, so a bad price/row is
## caught before launching the game or running the suite.
## Run: godot --headless --path . --script res://scripts/tools/validate_data.gd

const DataDBScript = preload("res://scripts/autoload/data_db.gd")
const CombatModulesScript = preload("res://scripts/systems/combat_modules.gd")

func _initialize() -> void:
	# DataDB._init() already reloads and validates every file.
	var db: Node = DataDBScript.new()
	var errors: PackedStringArray = db.get_errors()
	db.free()
	if errors.is_empty():
		var checked: int = DataDBScript.FILES.size() + CombatModulesScript.ALL_MODULES.size()
		print("Data tables valid: %d files checked." % checked)
		quit(0)
		return
	for message in errors:
		push_error(message)
	push_error("Data validation failed: %d error(s)" % errors.size())
	quit(1)
