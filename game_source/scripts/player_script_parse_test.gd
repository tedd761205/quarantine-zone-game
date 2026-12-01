extends SceneTree

func _initialize() -> void:
	call_deferred("_check_player_script")

func _check_player_script() -> void:
	var player_script := load("res://scripts/player.gd")
	if player_script == null or not (player_script as GDScript).can_instantiate():
		push_error("PLAYER_SCRIPT_PARSE_TEST_FAILED: player.gd could not be loaded")
		quit(1)
		return
	print("PLAYER_SCRIPT_PARSE_TEST_OK: player.gd loaded as ", player_script.get_instance_base_type())
	quit(0)
