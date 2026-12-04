extends SceneTree

func _initialize() -> void:
	var hud_script := load("res://scripts/mobile_hud.gd") as GDScript
	if hud_script == null or not hud_script.can_instantiate():
		push_error("MOBILE_HUD_SCRIPT_PARSE_TEST_FAILED: mobile_hud.gd did not parse into an instantiable script")
		quit(1)
		return
	print("MOBILE_HUD_SCRIPT_PARSE_TEST_OK: mobile_hud.gd parsed successfully")
	quit(0)
