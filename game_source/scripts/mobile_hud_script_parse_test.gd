extends SceneTree

func _initialize() -> void:
	var hud_script := load("res://scripts/mobile_hud.gd") as GDScript
	if hud_script == null:
		push_error("MOBILE_HUD_SCRIPT_PARSE_TEST_FAILED: mobile_hud.gd could not be loaded")
		quit(1)
		return
	print("MOBILE_HUD_SCRIPT_PARSE_TEST_OK: mobile_hud.gd parsed successfully")
	quit(0)
