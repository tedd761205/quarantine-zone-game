extends SceneTree

func _initialize() -> void:
	var game_source := FileAccess.get_file_as_string("res://scripts/game.gd")
	var player_source := FileAccess.get_file_as_string("res://scripts/player.gd")
	var hud_source := FileAccess.get_file_as_string("res://scripts/mobile_hud.gd")
	if game_source.is_empty() or player_source.is_empty() or hud_source.is_empty():
		push_error("MANUAL_FIRE_INPUT_TEST_FAILED: required scripts could not be read")
		quit(1)
		return

	var checks := {
		"space routed through game manager": 'request_player_fire("keyboard_space")' in game_source,
		"mouse routed through game manager": 'request_player_fire", "mouse_left"' in player_source,
		"desktop button routed through game manager": 'request_player_fire", "desktop_fire_button"' in hud_source,
		"touch fire routed through game manager": 'request_player_fire", "touch_fire"' in hud_source,
		"duplicate player key handler removed": not 'func _input(event: InputEvent) -> void:' in player_source,
		"manual input telemetry enabled": '_telemetry_enqueue_event("MANUAL_FIRE_INPUT"' in game_source,
		"manual input remains blocked while AUTO owns controls": 'elif autopilot_enabled and not autopilot_authorized:' in game_source,
		"AUTO combat explicitly authorizes its own firing request": 'request_player_fire("autopilot_combat", true)' in game_source,
		"telemetry session starts in normal play": game_source.find("_setup_remote_telemetry()\n\t_telemetry_start_session()") >= 0,
		"AUTO does not replace the existing telemetry session": 'if telemetry_session_id.is_empty():\n\t\t_telemetry_start_session()' in game_source,
		"telemetry sends while AUTO is off": 'if not telemetry_enabled:\n\t\treturn\n\tvar now_usec' in game_source
	}
	for check_name in checks:
		if not bool(checks[check_name]):
			push_error("MANUAL_FIRE_INPUT_TEST_FAILED: %s" % check_name)
			quit(1)
			return
	print("FIRE_INPUT_ROUTING_OK: manual controls remain protected and AUTO combat has explicit fire authorization")
	quit(0)
