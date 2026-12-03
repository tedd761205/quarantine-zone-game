extends SceneTree

func _initialize() -> void:
	var infected_script := load("res://scripts/infected.gd") as GDScript
	if infected_script == null:
		push_error("INFECTED_SCRIPT_PARSE_TEST_FAILED: infected.gd could not be compiled; inspect the parser error above")
		quit(1)
		return
	print("INFECTED_SCRIPT_PARSE_TEST_OK: infected.gd compiled independently")
	quit(0)
