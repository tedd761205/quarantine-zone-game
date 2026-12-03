extends SceneTree

func _initialize() -> void:
	var infected_script := load("res://scripts/infected.gd") as GDScript
	if infected_script == null or not infected_script.can_instantiate():
		push_error("INFECTED_SCRIPT_PARSE_TEST_FAILED: infected.gd did not compile into an instantiable script")
		quit(1)
		return
	print("INFECTED_SCRIPT_PARSE_TEST_OK: infected.gd compiled and can be instantiated")
	quit(0)
